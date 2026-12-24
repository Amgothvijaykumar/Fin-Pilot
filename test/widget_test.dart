import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/payee.dart';
import 'package:finpilot_ai/core/txn.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:finpilot_ai/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import 'fake_bob_pdf.dart';

const _csv = '''
Date,Narration,Debit,Credit,Balance
01-11-2026,NEFT SALARY DEMO LTD,,50000.00,60000.00
02-11-2026,UPI/111122223333/demo shop,250.00,,59750.00
03-11-2026,UPI/111122224444/demo shop,150.00,,59600.00
''';

Txn _txn(String key, String text, int paise,
        {bool credit = false, String bank = 'Bank A', int day = 1}) =>
    Txn(
        key: key,
        date: DateTime(2026, 11, day),
        description: text,
        amountPaise: paise,
        isCredit: credit,
        category: uncategorised,
        needsReview: true,
        bank: bank);

/// A saved user with payments in two banks and one possible transfer.
Future<MemoryStore> _savedStore() async {
  final store = MemoryStore();
  await store.saveSetting('welcomed', 'yes');
  await store.saveSetting('name', 'Demo');
  await store.addAll([
    _txn('a', 'UPI/XXXX1111/demo shop/[ID]', 123456789),
    _txn('b', 'Paid to Demo Friend UTR No. XXXX2222', 70000, day: 3),
    _txn('c', 'Received from Demo Family UTR No. XXXX2222', 70000,
        credit: true, bank: 'Bank B', day: 3),
  ]);
  return store;
}

Future<void> _open(WidgetTester tester, TransactionStore store,
    {String file = _csv, Uint8List? pdf}) async {
  if (tester.view.devicePixelRatio != 1) {
    tester.view
      ..physicalSize = const Size(400, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(FinPilotApp(
      store: store, pickFile: () async => pdf ?? Uint8List.fromList(utf8.encode(file))));
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// The spinner turns behind the bank list, so this cannot wait for it to settle.
Future<void> _chooseBank(WidgetTester tester, String button) async {
  await tester.tap(find.text(button));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.tap(find.text('Canara Bank'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new user is welcomed, adds a statement and sees it', (tester) async {
    final store = MemoryStore();
    await _open(tester, store);
    expect(find.textContaining('stays on this phone'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Demo ');
    await _tapText(tester, 'Get started');
    expect(find.text('Add your first statement'), findsOneWidget);

    await _tapText(tester, 'Add statement');
    await _chooseBank(tester, 'Choose file');
    expect(find.text('3 payments added'), findsOneWidget);

    await _chooseBank(tester, 'Add another statement');
    expect(find.text('Already up to date'), findsOneWidget);

    await _tapText(tester, 'See payments');
    expect(find.text('3 payments'), findsOneWidget);
    expect(find.text('demo shop'), findsNWidgets(2));
    expect((await store.settings())['name'], 'Demo');
  });

  testWidgets('a name is optional and the welcome is shown once', (tester) async {
    final store = MemoryStore();
    await _open(tester, store);
    await _tapText(tester, 'Get started');
    expect(find.text('Add your first statement'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, store);
    expect(find.text('Get started'), findsNothing);
  });

  testWidgets('a file that is not a statement explains itself', (tester) async {
    final store = MemoryStore();
    await store.saveSetting('welcomed', 'yes');
    await _open(tester, store, file: 'hello');
    await _tapText(tester, 'Add statement');
    await _tapText(tester, 'Choose file');
    expect(find.text('Nothing was added'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
  });

  testWidgets('a locked PDF asks for its password and does not save it', (tester) async {
    Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
    /// The PDF engine works outside the test's clock, so wait in real time.
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finder, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
    }

    final pdf = await tester.runAsync(() => fakeBobPdf([
          [
            ('01-08-2026', ['Opening Balance'], '', '', '40.00 Cr'),
            ('02-08-2026', ['DEMO TIFFIN CENTRE'], '15.00', '', '25.00 Cr'),
          ],
        ], password: 'DEMO0101'));
    final store = MemoryStore();
    await store.saveSetting('welcomed', 'yes');
    await _open(tester, store, pdf: pdf);
    await _tapText(tester, 'Add statement');

    // Cancelling returns to the start without an error.
    await tester.tap(find.text('Choose file'));
    await waitFor(find.text('This PDF is locked'));
    await tester.tap(find.text('Cancel'));
    await waitFor(find.text('Choose file'));
    expect(find.text('Nothing was added'), findsNothing);

    await tester.tap(find.text('Choose file'));
    await waitFor(find.text('This PDF is locked'));
    await tester.enterText(find.byType(TextField).last, 'wrong');
    await tester.tap(find.text('Open'));
    await waitFor(find.textContaining('That did not work'));
    await tester.enterText(find.byType(TextField).last, 'DEMO0101');
    await tester.tap(find.text('Open'));
    await waitFor(find.text('1 payment added'));

    final saved = '${await store.settings()} ${await store.corrections()} '
        '${[for (final t in await store.all()) t.toRow()]}';
    expect(saved, isNot(contains('DEMO0101')));
  });

  testWidgets('a category applies to every payment to the same payee', (tester) async {
    final store = await _savedStore();
    await store.addAll([_txn('d', 'UPI/XXXX3333/demo shop/[ID]', 5000, day: 2)]);
    await _open(tester, store);
    await _tapText(tester, 'Activity');
    await _tapText(tester, 'demo shop');
    await _tapText(tester, 'Groceries');
    expect(find.text('Saved 2 payments to this payee as Groceries'), findsOneWidget);
    expect((await store.all()).where((t) => t.category == 'Groceries').length, 2);
  });

  testWidgets('likely food is counted, shown as likely, and can be confirmed',
      (tester) async {
    final store = await _savedStore();
    await store.addAll([_txn('q', 'Paid to Demo Kumar', 3000).withLikely('Food')]);
    await _open(tester, store);
    expect(find.text('Food'), findsOneWidget);
    await _tapText(tester, 'Check 1 likely food payment');
    expect(find.text('1 payment'), findsOneWidget);
    await tester.tap(find.textContaining('Likely Food').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('mostly are'), findsOneWidget);
    await _tapText(tester, 'Food');
    expect(find.text('Saved as Food'), findsOneWidget);
    expect((await store.all()).where((t) => t.isLikely), isEmpty);
    expect(await store.corrections(), {'D:DEMO KUMAR': 'Food'});
  });

  testWidgets('payments can be searched and filtered', (tester) async {
    await _open(tester, await _savedStore());
    await _tapText(tester, 'Activity');
    expect(find.text('3 payments'), findsOneWidget);
    await _tapText(tester, 'Money in');
    expect(find.text('1 payment'), findsOneWidget);
    await _tapText(tester, 'All');
    await tester.enterText(find.byType(TextField).first, 'friend');
    await tester.pumpAndSettle();
    expect(find.text('1 payment'), findsOneWidget);
    expect(find.text('Demo Friend'), findsOneWidget);
  });

  testWidgets('a transfer can be confirmed from Home', (tester) async {
    final store = await _savedStore();
    await _open(tester, store);
    await _tapText(tester, 'Check 1 possible transfer');
    await _tapText(tester, 'My transfer');
    expect(find.textContaining('possible transfer'), findsNothing);
    expect((await store.all()).where((t) => t.category == selfTransfer).length, 2);
  });

  testWidgets('one bank, then everything, can be deleted', (tester) async {
    final store = await _savedStore();
    await _open(tester, store);
    await tester.tap(find.byTooltip('Profile and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Bank B'));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Cancel');
    expect((await store.all()).length, 3);
    await tester.tap(find.byTooltip('Remove Bank B'));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Remove');
    expect((await store.all()).map((t) => t.bank).toSet(), {'Bank A'});

    await _tapText(tester, 'Delete everything');
    await _tapText(tester, 'Delete everything');
    expect(await store.all(), isEmpty);
    expect((await store.settings()).keys, isNot(contains('name')));
    expect((await store.settings()).keys, isNot(contains('welcomed')));
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('every screen fits a small phone with large text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 600)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _open(tester, MemoryStore());
    expect(tester.takeException(), isNull, reason: 'welcome');
    await tester.pumpWidget(const SizedBox());

    await _open(tester, await _savedStore());
    expect(tester.takeException(), isNull, reason: 'home');
    for (final label in ['Advisor', 'Activity']) {
      await _tapText(tester, label);
      expect(tester.takeException(), isNull, reason: label);
    }
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Profile and settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'profile');
    await _tapText(tester, 'Add');
    expect(find.text('Choose your statement'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'upload');
  });

  /// Two whole months with an income, needs, wants and one very high payment.
  Future<MemoryStore> planStore() async {
    final store = MemoryStore();
    await store.saveSetting('welcomed', 'yes');
    Txn t(String key, int month, int day, int rupees, String category,
            {bool credit = false, int? balance}) =>
        Txn(
            key: key,
            date: DateTime(2026, month, day),
            description: 'Paid to Demo $category',
            amountPaise: rupees * 100,
            isCredit: credit,
            balancePaise: balance == null ? null : balance * 100,
            category: category,
            needsReview: false,
            bank: 'Bank A');
    await store.addAll([
      for (final m in [10, 11]) ...[
        t('$m-a', m, 1, 40000, 'Salary', credit: true),
        t('$m-b', m, 2, 20000, 'Rent'),
        for (var d = 10; d < 14; d++) t('$m-$d', m, d, 1000, 'Food'),
        t('$m-c', m, 29, 2000, 'Shopping', balance: 60000 + m),
      ],
      t('high', 11, 20, 8000, 'Food'),
    ]);
    return store;
  }

  testWidgets('a price is explained: what, why, how and the rules', (tester) async {
    await _open(tester, await planStore());
    await _tapText(tester, 'Can I afford a MacBook Air?');
    expect(find.text('MacBook Air'), findsOneWidget);
    // The balance comes from the statement and can be changed.
    expect(find.text('60,011.00'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '90000');
    await _tapText(tester, 'Check');
    // 90,000 - 60,011 is missing, and 10,000 is kept each month.
    expect(find.text('Not enough money yet'), findsOneWidget);
    expect(find.text('Still to save for this'), findsOneWidget);
    expect(find.text('₹29,989'), findsNWidgets(2)); // also missing in the emergency fund
    expect(find.textContaining('could pay in about 3 months'), findsOneWidget);
    expect(find.text('A separate goal, for a job loss or a hospital bill. It is not part of '
        'the price.'), findsOneWidget);
    expect(find.text('Keep 3 to 6 months of expenses for emergencies'), findsOneWidget);
    expect(find.text('A lender must show the full cost of a loan'), findsOneWidget);
    expect(find.textContaining('GST on'), findsNothing); // not an air conditioner
  });

  testWidgets('a small price that empties the account is explained', (tester) async {
    await _open(tester, await planStore());
    await _tapText(tester, 'Can I afford a MacBook Air?');
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '1500');
    await tester.enterText(find.widgetWithText(TextField, 'Money you have now'), '1600');
    await _tapText(tester, 'Check');
    expect(find.text('You can pay, but it leaves you very little'), findsOneWidget);
    expect(find.text('Left after paying'), findsOneWidget);
    expect(find.text('₹100'), findsOneWidget);
    expect(find.textContaining('₹100 lasts less than a day'), findsOneWidget);
    expect(find.textContaining('this takes about 9 months'), findsOneWidget);
    expect(find.textContaining('Still to save'), findsNothing);
    expect(find.textContaining('EMI'), findsNothing);
  });

  testWidgets('the monthly plan follows the savings goal', (tester) async {
    await _open(tester, await planStore());
    await _tapText(tester, 'Advisor');
    expect(find.text('₹12,000 a month'), findsOneWidget); // 40,000 - 20,000 - 8,000
    expect(find.textContaining('inside this plan'), findsOneWidget);
    await tester.tapAt(tester.getTopRight(find.byType(Slider)) + const Offset(-20, 24));
    await tester.pumpAndSettle();
    expect(find.text('There is nothing left for wants'), findsOneWidget);
    expect(find.textContaining('too much for this plan'), findsOneWidget);
  });

  testWidgets('questions are answered, with sources for rules', (tester) async {
    await _open(tester, await planStore());
    await tester.enterText(find.byType(TextField), 'can they charge me to close a loan early');
    await tester.tap(find.byTooltip('Ask'));
    await tester.pumpAndSettle();
    expect(find.text('No fee for repaying a floating-rate loan early'), findsOneWidget);
    expect(find.text('Open source'), findsWidgets);
    await _tapText(tester, 'See all rules');
    await tester.enterText(find.byType(TextField), 'cricket');
    await tester.pumpAndSettle();
    expect(find.textContaining('No rule in the app'), findsOneWidget);
  });

  testWidgets('a high payment can be hidden for good', (tester) async {
    final store = await planStore();
    await _open(tester, store);
    expect(find.textContaining('8.0 times your usual Food payment'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide this'));
    await tester.pumpAndSettle();
    expect(find.text('Unusually high payment'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, store);
    expect(find.text('Unusually high payment'), findsNothing);
  });

  testWidgets('chip labels can be read when chosen and when not', (tester) async {
    await _open(tester, await planStore());
    Color colour(String label) =>
        tester.renderObject<RenderParagraph>(find.text(label)).text.style!.color!;
    expect(colour('Nov 2026').computeLuminance(), greaterThan(0.8)); // chosen, on green
    expect(colour('Oct 2026').computeLuminance(), lessThan(0.1));
    expect(colour('Top spending category').computeLuminance(), lessThan(0.1));
  });

  testWidgets('months can be shown together', (tester) async {
    await _open(tester, await planStore());
    expect(find.text('November net savings'), findsOneWidget);
    await _tapText(tester, '2 months');
    expect(find.text('Net savings, 2 months'), findsOneWidget);
    expect(find.text('₹80,000.00'), findsOneWidget);
    await _tapText(tester, 'Oct 2026');
    expect(find.text('October net savings'), findsOneWidget);
  });

  test('payments get readable names', () {
    expect(payeeName('UPI/XXXX3333/09:00:00/UPI/[ID]/Paym'), 'UPI payment');
    expect(payeeName('UPI/XXXX1111/demo shop/[ID]'), 'demo shop');
    expect(payeeName('UPI/DR/XXXX1111/DEMO SHOP/SBIN/XXXX/Payment'), 'Demo Shop');
    expect(payeeName('UPI-Credit-XXXX1111-DEMO FRIEND-SBIN'), 'Demo Friend');
    expect(payeeName('Paid to Demo Friend UTR No. XXXX2222'), 'Demo Friend');
    expect(payeeName('NEFT SALARY DEMO LTD'), 'Salary Demo LTD');
    expect(payeeName('ATM CASH WDL'), 'ATM Cash WDL');
    expect(payeeName(''), '');
  });
}
