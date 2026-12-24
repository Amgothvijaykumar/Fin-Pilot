import 'package:flutter/material.dart';
import 'package:finpilot_ai/core/analytics.dart';
import 'package:finpilot_ai/core/banks.dart';
import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/transfers.dart';
import 'package:finpilot_ai/core/txn.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:finpilot_ai/main.dart';
import 'package:flutter_test/flutter_test.dart';

Txn txn(String key, int day, int rupees, String bank,
        {bool credit = false, String text = '', String category = 'Other'}) =>
    Txn(
        key: key,
        date: DateTime(2026, 11, day),
        description: text.isEmpty ? key : text,
        amountPaise: rupees * 100,
        isCredit: credit,
        category: category,
        bank: bank);

void main() {
  List<String> pairKeys(List<Txn> txns, [Set<String> rejected = const {}]) =>
      [for (final p in findTransfers(txns, rejected: rejected)) p.key];

  test('equal amounts in two banks within two days are suggested', () {
    expect(
        pairKeys([
          txn('out', 5, 500, bankOfBaroda),
          txn('in', 7, 500, jioPaymentsBank, credit: true),
        ]),
        ['out>>in']);
  });

  test('payments that cannot be own transfers are left alone', () {
    final out = txn('out', 5, 500, bankOfBaroda);
    for (final other in [
      txn('in', 8, 500, jioPaymentsBank, credit: true), // Too late.
      txn('in', 5, 501, jioPaymentsBank, credit: true), // Other amount.
      txn('in', 5, 500, bankOfBaroda, credit: true), // Same bank.
      txn('in', 5, 500, jioPaymentsBank), // Also money out.
      txn('in', 5, 500, '', credit: true), // Bank not known.
      txn('in', 5, 500, jioPaymentsBank, credit: true, category: selfTransfer),
    ]) {
      expect(pairKeys([out, other]), isEmpty);
    }
  });

  test('a matching reference wins, and each payment is used once', () {
    final pairs = findTransfers([
      txn('out', 5, 500, bankOfBaroda, text: 'UPI/XXXX1111/[ID]'),
      txn('near', 5, 500, jioPaymentsBank, credit: true, text: 'UPI/CR/XXXX2222'),
      txn('match', 6, 500, jioPaymentsBank, credit: true, text: 'UPI/CR/XXXX1111'),
    ]);
    expect(pairs.single.key, 'out>>match');
    expect(pairs.single.sameReference, isTrue);
  });

  test('a rejected pair is not suggested again', () {
    final txns = [
      txn('out', 5, 500, bankOfBaroda),
      txn('in', 5, 500, jioPaymentsBank, credit: true),
    ];
    expect(pairKeys(txns, {'out>>in'}), isEmpty);
  });

  test('importing again fills in a missing bank but keeps corrections', () async {
    final store = MemoryStore();
    await store.addAll([txn('a', 1, 10, '', category: 'Food')]);
    expect(await store.addAll([txn('a', 1, 10, bankOfBaroda)]), 0);
    final saved = (await store.all()).single;
    expect(saved.bank, bankOfBaroda);
    expect(saved.category, 'Food');
    await store.addAll([txn('a', 1, 10, jioPaymentsBank)]);
    expect((await store.all()).single.bank, bankOfBaroda);
  });

  test('banks are recognised by their headings only', () {
    expect(
        bankFromHeadings([
          'DATE', 'NARRATION', 'CHQ.NO.', 'WITHDRAWAL (DR)', 'DEPOSIT (CR)', 'BALANCE',
        ]),
        bankOfBaroda);
    expect(bankFromHeadings(['DATE', 'NARRATION', 'DEBIT', 'CREDIT', 'BALANCE']), isNull);
  });

  /// The month's (income, spending) as shown on Dashboard.
  (String?, String?) totals(WidgetTester tester) => (
        tester.widget<Text>(find.byKey(const ValueKey('Total income'))).data,
        tester.widget<Text>(find.byKey(const ValueKey('Total spent'))).data,
      );

  Future<MemoryStore> openApp(WidgetTester tester) async {
    final store = MemoryStore();
    await store.saveSetting('welcomed', 'yes');
    await store.addAll([
      txn('salary', 1, 1000, bankOfBaroda, credit: true),
      txn('out', 5, 500, bankOfBaroda),
      txn('in', 5, 500, jioPaymentsBank, credit: true),
      txn('food', 6, 200, jioPaymentsBank),
    ]);
    tester.view
      ..physicalSize = const Size(400, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(FinPilotApp(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('confirming a transfer corrects income and spending', (tester) async {
    final store = await openApp(tester);
    expect(totals(tester), ('₹1,500.00', '₹700.00'));

    await tester.tap(find.text('Check 1 possible transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My transfer'));
    await tester.pumpAndSettle();

    expect(totals(tester), ('₹1,000.00', '₹200.00'));
    expect(find.textContaining('possible transfer'), findsNothing);
    expect(summarise(await store.all()).savingsPaise, 80000);
    // One transfer must not turn every later payment to that name into one.
    expect(await store.corrections(), isEmpty);
  });

  testWidgets('rejecting a transfer changes no totals', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Check 1 possible transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not a transfer'));
    await tester.pumpAndSettle();
    expect(totals(tester), ('₹1,500.00', '₹700.00'));
    expect(find.textContaining('possible transfer'), findsNothing);
  });

  testWidgets('totals can be shown for one bank', (tester) async {
    await openApp(tester);
    await tester.tap(find.byTooltip('Choose a bank').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(jioPaymentsBank).last);
    await tester.pumpAndSettle();
    expect(totals(tester), ('₹500.00', '₹200.00'));
    await tester.tap(find.byTooltip('Choose a bank').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All banks').last);
    await tester.pumpAndSettle();
    expect(totals(tester), ('₹1,500.00', '₹700.00'));
  });
}
