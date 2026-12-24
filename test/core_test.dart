import 'dart:io';

import 'package:finpilot_ai/core/analytics.dart';
import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/csv_statement_parser.dart';
import 'package:finpilot_ai/core/money.dart';
import 'package:finpilot_ai/core/pii_masker.dart';
import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ParseResult parse(String csv) => CsvStatementParser(Categorizer()).parse(csv);
  ParseResult sample() =>
      parse(File('sample_data/sample_statement.csv').readAsStringSync());

  test('money is parsed and formatted exactly', () {
    expect(parsePaise('₹1,23,456.78'), 12345678);
    expect(parsePaise('500.5 Dr'), -50050);
    expect(parsePaise('(20.00)'), -2000);
    expect(parsePaise('-'), isNull);
    expect(parsePaise('abc'), isNull);
    expect(formatInr(12345678), '₹1,23,456.78');
    expect(formatInr(-50000), '-₹500.00');
    expect(formatInr(1000000000), '₹1,00,00,000.00');
  });

  test('dates are day-first and impossible dates are rejected', () {
    expect(parseDate('05/11/2026'), DateTime(2026, 11, 5));
    expect(parseDate('5-Nov-26'), DateTime(2026, 11, 5));
    expect(parseDate('2026-11-05'), DateTime(2026, 11, 5));
    expect(parseDate('31/02/2026'), isNull);
  });

  test('sensitive IDs are masked but the payee is kept', () {
    expect(maskPii('UPI-SWIGGY-9876543210@ybl-412345678901'),
        'UPI-SWIGGY-[ID]-XXXX8901');
  });

  test('sample statement gives the expected totals', () {
    final result = sample();
    expect(result.transactions, hasLength(22));
    expect(result.skippedRows, isEmpty);
    expect(result.balanceMismatches, 0);

    final november = summarise(result.transactions, month: '2026-11');
    expect(november.incomePaise, 4500000);
    expect(november.expensePaise, 2292925);
    expect(november.savingsPaise, 2207075);
    expect(november.byCategory['Food'], 560050);
  });

  test('unclear rows are reported, not guessed', () {
    final result = parse('Date,Description,Debit,Credit,Balance\n'
        '01/11/2026,"Cafe, Hyderabad",100.00,,900.00\n'
        '02/11/2026,Broken row,,,900.00\n'
        '03/11/2026,Wrong balance,50.00,,800.00\n');
    expect(result.transactions, hasLength(2));
    expect(result.transactions.first.category, 'Food');
    expect(result.skippedRows, [3]);
    expect(result.balanceMismatches, 1);
  });

  test('newest-first statements pass the balance check', () {
    final result = parse('Date,Description,Debit,Credit,Balance\n'
        '03/11/2026,B,50.00,,850.00\n'
        '02/11/2026,A,100.00,,900.00\n'
        '01/11/2026,Opening Balance,,,1000.00\n');
    expect(result.transactions, hasLength(2));
    expect(result.balanceMismatches, 0);
  });

  test('amount plus Dr/Cr layout works', () {
    final result = parse('Txn Date;Particulars;Amount;Dr/Cr\n'
        '01-11-2026;SALARY;1000;CR\n02-11-2026;UBER;200;DR\n');
    expect(result.transactions.map((t) => t.isCredit), [true, false]);
  });

  test('files without the needed columns are refused', () {
    expect(() => parse('a,b\n1,2\n'), throwsA(isA<StatementFormatException>()));
  });

  test('importing twice adds nothing', () async {
    final store = MemoryStore();
    expect(await store.addAll(sample().transactions), 22);
    expect(await store.addAll(sample().transactions), 0);
  });

  test('corrections are remembered for the same payee', () {
    final c = Categorizer();
    c.learn('UPI/DEMO FRIEND/[ID]/XXXX8906', false, 'Other');
    final r = c.categorise('UPI/DEMO FRIEND/x@y/412345670000',
        'UPI/DEMO FRIEND/[ID]/XXXX0000', isCredit: false);
    expect(r.category, 'Other');
    expect(r.needsReview, isFalse);
  });

  test('only the unusually large food order is flagged', () {
    final unusual = findUnusual(sample().transactions);
    expect(unusual.map((t) => t.amountPaise), [450000]);
  });

  test('EMI matches the standard formula', () {
    expect(emiPaise(5000000, 12, 12), 444244);
    expect(emiPaise(1200000, 0, 12), 100000);
  });

  test('affordability covers all three outcomes', () {
    AffordabilityResult check(int balance, int income) => checkAffordability(
        pricePaise: 5000000,
        balancePaise: balance,
        monthlyIncomePaise: income,
        monthlyExpensePaise: 2000000);
    expect(check(11000000, 4000000).outcome, Affordability.withinSavings);
    expect(check(6000000, 4000000).outcome, Affordability.saveFirst);
    expect(check(6000000, 4000000).monthsToSave, 3);
    expect(check(6000000, 2000000).outcome, Affordability.notOnCurrentPattern);
  });
}
