import 'dart:convert';
import 'dart:typed_data';

import 'package:finpilot_ai/app_state.dart';
import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/payee_code.dart';
import 'package:finpilot_ai/data/database_key.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:flutter_test/flutter_test.dart';

const _secret = [1, 2, 3];
String _code(String raw) => payeeCode(raw, _secret);

String _upi(int n, String id, [String note = 'Paym']) =>
    'UPI/11112222000$n/09:00:0$n/UPI/$id/$note';

/// Three payments to one shop, one to another, and one coming back from it.
String _csv() => 'Date,Narration,Debit,Credit,Balance\n'
    '01-11-2026,${_upi(1, 'paytmqr1demo@ptys')},10.00,,990.00\n'
    '02-11-2026,${_upi(2, 'paytmqr1demo@ptys')},20.00,,970.00\n'
    '03-11-2026,${_upi(3, 'paytmqr2demo@ptys')},30.00,,940.00\n'
    '04-11-2026,${_upi(4, 'paytmqr1demo@ptys')},40.00,,900.00\n'
    '05-11-2026,${_upi(5, 'paytmqr1demo@ptys')},,5.00,905.00\n';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  test('one UPI ID always gives the same code', () {
    final code = _code(_upi(1, 'paytmqr1demo@ptys'));
    expect(code, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(_code(_upi(2, 'paytmqr1demo@ptys', 'Tea')), code);
    // The bank wraps long IDs onto a new line.
    expect(_code(_upi(3, 'PAYTMQR1 demo@ptys')), code);
    expect(_code(_upi(1, 'paytmqr2demo@ptys')), isNot(code));
    expect(payeeCode(_upi(1, 'paytmqr1demo@ptys'), [9]), isNot(code));
  });

  test('text without an ID gives no code', () {
    for (final text in ['ATM CASH WDL', 'NEFT SALARY DEMO LTD', _upi(1, 'Eggs'), '']) {
      expect(_code(text), '', reason: text);
    }
    expect(_code('UPI-Debit-111122223333-DEMO-demo.shop1@ybl-Pay'), isNotEmpty);
  });

  test('the code secret is not the database key', () {
    final key = newDatabaseKey();
    expect(payeeSecretFrom(key), payeeSecretFrom(key));
    expect(payeeSecretFrom(key), hasLength(32));
    expect(utf8.encode(key), isNot(payeeSecretFrom(key)));
  });

  test('sorting one payment sorts the rest, now and in later statements', () async {
    final store = MemoryStore();
    final app = AppState(store);
    await app.load();
    await app.importStatement(_bytes(_csv()), () async => 'Demo Bank');
    final first = app.txns.firstWhere((t) => t.amountPaise == 1000);
    expect(app.samePayee(first), hasLength(2));
    expect(await app.changeCategory(first, 'Groceries'), 3);
    Map<int, String> sorted() => {
          for (final t in app.txns)
            if (!t.needsReview) t.amountPaise: t.category,
        };
    // Not the other shop, and not the money that came back.
    expect(sorted(), {1000: 'Groceries', 2000: 'Groceries', 4000: 'Groceries'});

    await app.importStatement(
        _bytes('Date,Narration,Debit,Credit,Balance\n'
            '01-12-2026,${_upi(6, 'paytmqr1demo@ptys')},60.00,,845.00\n'),
        () async => 'Demo Bank');
    expect(sorted()[6000], 'Groceries');
    // The ID itself is not saved anywhere.
    for (final t in await store.all()) {
      expect('${t.toRow()}', isNot(contains('paytmqr')));
    }
    expect('${await store.corrections()}', isNot(contains('paytmqr')));
  });

  test('a note on one payment helps with the others to that shop', () async {
    final app = AppState(MemoryStore());
    await app.load();
    await app.importStatement(
        _bytes(_csv().replaceFirst('/Paym', '/Curd')), () async => 'Demo Bank');
    expect(app.txns.where((t) => t.category == 'Groceries'), hasLength(3));
  });

  test('payments saved before codes existed get one when added again', () async {
    final store = MemoryStore();
    final app = AppState(store);
    await app.load();
    await app.importStatement(_bytes(_csv()), () async => 'Demo Bank');
    final old = [for (final t in await store.all()) t.withPayeeCode('')];
    await store.clear();
    await store.addAll(old);
    await app.load();
    final report =
        await app.importStatement(_bytes(_csv()), () async => 'Demo Bank');
    expect(report!.added, 0);
    expect(app.txns.every((t) => t.payeeCode.isNotEmpty), isTrue);
  });

  test('two shops marked only as gpay are not one payee', () {
    expect(Categorizer.merchantKey('UPI/XXXX1111/09:00:00/UPI/gpay-[ID]', false), '');
  });
}
