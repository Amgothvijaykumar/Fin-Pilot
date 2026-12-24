import 'dart:async';

import 'package:finpilot_ai/data/phone_lock.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:finpilot_ai/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the phone: its unlock prompt and its clock.
class _Phone {
  UnlockResult answer = UnlockResult.unlocked;
  int asked = 0;
  DateTime time = DateTime(2026, 11, 1, 9);

  Future<UnlockResult> ask() async {
    asked++;
    return answer;
  }

  Future<void> open(WidgetTester tester, TransactionStore store,
      {double textScale = 1, Future<Uint8List?> Function()? pickFile}) async {
    tester.view
      ..physicalSize = const Size(400, 1600)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(FinPilotApp(
        store: store,
        pickFile: pickFile ?? () async => null,
        askUnlock: ask,
        now: () => time));
    await tester.pumpAndSettle();
  }

  /// Leaves the app for a while, then comes back.
  Future<void> leave(WidgetTester tester, Duration away) async {
    const states = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    time = time.add(away);
    for (final s in [
      ...states.reversed.skip(1),
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
  }
}

Future<MemoryStore> _store({bool lock = true}) async {
  final store = MemoryStore();
  await store.saveSetting('welcomed', 'yes');
  await store.saveSetting('name', 'Demo');
  if (lock) await store.saveSetting('lock', 'yes');
  return store;
}

final _lockPage = find.text('FinPilot is locked');
final _home = find.text('Add your first statement');

void main() {
  testWidgets('a locked app shows nothing until it is unlocked', (tester) async {
    final phone = _Phone()..answer = UnlockResult.cancelled;
    await phone.open(tester, await _store());
    expect(phone.asked, 1); // asked without a tap
    expect(_lockPage, findsOneWidget);
    expect(_home, findsNothing);

    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(_lockPage, findsOneWidget);

    phone.answer = UnlockResult.unlocked;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(_lockPage, findsNothing);
    expect(_home, findsOneWidget);
  });

  testWidgets('it stays locked if the phone cannot check', (tester) async {
    final phone = _Phone()..answer = UnlockResult.noPhoneLock;
    await phone.open(tester, await _store(), textScale: 2);
    expect(find.textContaining('no screen lock'), findsOneWidget);
    phone.answer = UnlockResult.tooManyTries;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Too many tries'), findsOneWidget);
    expect(_home, findsNothing);
  });

  testWidgets('it locks again after 30 seconds away', (tester) async {
    final phone = _Phone();
    await phone.open(tester, await _store());
    phone.answer = UnlockResult.cancelled;
    await phone.leave(tester, const Duration(seconds: 29));
    expect(_home, findsOneWidget);
    await phone.leave(tester, const Duration(seconds: 30));
    expect(_lockPage, findsOneWidget);
  });

  testWidgets('turning the clock back does not avoid the lock', (tester) async {
    final phone = _Phone();
    await phone.open(tester, await _store());
    phone.answer = UnlockResult.cancelled;
    await phone.leave(tester, const Duration(hours: -1));
    expect(_lockPage, findsOneWidget);
  });

  testWidgets('it covers open dialogs, and Back leaves the app', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    final phone = _Phone();
    await phone.open(tester, await _store());
    await tester.tap(find.byTooltip('Profile and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    phone.answer = UnlockResult.cancelled;
    await phone.leave(tester, const Duration(minutes: 5));
    expect(find.byType(AlertDialog), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls, contains('SystemNavigator.pop'));

    phone.answer = UnlockResult.unlocked;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget); // as it was left
  });

  testWidgets('a slow file choice still imports after unlocking', (tester) async {
    final file = Completer<Uint8List?>();
    final phone = _Phone();
    await phone.open(tester, await _store(), pickFile: () => file.future);
    await tester.tap(find.text('Add statement').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose file'));
    await tester.pump();
    await phone.leave(tester, const Duration(minutes: 5));
    file.complete(null);
    await tester.pumpAndSettle();
    expect(_lockPage, findsNothing);
    expect(find.text('Choose file'), findsOneWidget);
  });

  testWidgets('the setting needs the phone lock to turn on and off', (tester) async {
    final store = await _store(lock: false);
    final phone = _Phone()..answer = UnlockResult.noPhoneLock;
    await phone.open(tester, store);
    expect(phone.asked, 0);
    await tester.tap(find.byTooltip('Profile and settings'));
    await tester.pumpAndSettle();

    Future<void> tapSwitch(UnlockResult answer) async {
      phone.answer = answer;
      await tester.tap(find.widgetWithText(SwitchListTile, 'App lock'));
      await tester.pumpAndSettle();
    }

    bool isOn() => tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'App lock')).value;
    await tapSwitch(UnlockResult.noPhoneLock);
    expect(isOn(), isFalse);
    expect(find.textContaining('no screen lock'), findsOneWidget);
    await tapSwitch(UnlockResult.unlocked);
    expect(isOn(), isTrue);
    expect((await store.settings())['lock'], 'yes');
    await tapSwitch(UnlockResult.cancelled);
    expect(isOn(), isTrue);
    await tapSwitch(UnlockResult.unlocked);
    expect(isOn(), isFalse);
    expect((await store.settings())['lock'], 'no');
  });

  testWidgets('without the setting, it never locks', (tester) async {
    final phone = _Phone();
    await phone.open(tester, await _store(lock: false));
    await phone.leave(tester, const Duration(days: 1));
    expect(_home, findsOneWidget);
    expect(phone.asked, 0);
  });
}
