import 'package:finpilot_ai/core/app_copies.dart';
import 'package:finpilot_ai/core/banks.dart';
import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/csv_statement_parser.dart';
import 'package:finpilot_ai/core/pdf_table.dart';
import 'package:finpilot_ai/core/txn.dart';
import 'package:flutter_test/flutter_test.dart';

/// Places text on a made-up page: 6 units per letter, split into words.
class Page {
  final words = <PdfWord>[];

  void left(double x, double y, String text) {
    for (final word in text.split(' ')) {
      if (word.isNotEmpty) {
        words.add(PdfWord(word, x, x + word.length * 6, y, 9));
      }
      x += (word.length + 1) * 6 - 2;
    }
  }

  void right(double x, double y, String text) =>
      left(x - text.length * 6 + 2 * ' '.allMatches(text).length, y, text);
}

void main() {
  ParseResult read(Page page) =>
      CsvStatementParser(Categorizer()).parsePdf([page.words]);
  List<int> amounts(ParseResult r) => [
        for (final t in r.transactions) t.isCredit ? t.amountPaise : -t.amountPaise,
      ];

  Page phonePePage() {
    final p = Page()
      ..left(150, 20, 'Transaction Statement for 9000000000')
      ..left(150, 40, '25 Nov, 2026 - 25 Dec, 2026')
      ..left(40, 90, 'Date')
      ..left(190, 90, 'Transaction Details')
      ..left(710, 90, 'Type')
      ..left(855, 90, 'Amount');
    var y = 130.0;
    for (final (name, utr, type, amount) in [
      ('Paid to Demo Sister', '111122220001', 'DEBIT', '₹310'),
      ('Received from Demo Friend', '111122220002', 'CREDIT', '₹1,250'),
      ('Paid to SWIGGY', '111122220003', 'DEBIT', '₹249.50'),
    ]) {
      p
        ..left(40, y, 'Dec 24, 2026')
        ..left(40, y + 24, '09:32 pm')
        ..left(190, y, name)
        ..left(190, y + 24, 'Transaction ID T2612240000000000$utr')
        ..left(190, y + 46, 'UTR No. $utr')
        ..left(190, y + 70, type == 'DEBIT' ? 'Paid by' : 'Credited to')
        ..left(300, y + 70, 'XXXXXXXXXX00000')
        ..left(712, y, type)
        ..left(860, y, amount);
      y += 125;
    }
    return p;
  }

  test('PhonePe: month-first dates, times, and details over four lines', () {
    final r = read(phonePePage());
    expect(amounts(r), [-31000, 125000, -24950]);
    expect(r.transactions.every((t) => t.date == DateTime(2026, 12, 24)), isTrue);
    expect([for (final t in r.transactions) t.description], [
      'Paid to Demo Sister UTR No. XXXX0001',
      'Received from Demo Friend UTR No. XXXX0002',
      'Paid to SWIGGY UTR No. XXXX0003',
    ]);
    expect(r.transactions.last.category, 'Food');
    expect(r.skippedRows, isEmpty);
    expect(r.bank, phonePe);
    // The name is the payee, so a correction applies to every payment to them.
    expect(Categorizer.merchantKey(r.transactions.first.description, false),
        'D:DEMO SISTER');
  });

  Page slicePage(List<(String, String, String, String)> rows,
      {String opening = '₹500.00'}) {
    final p = Page()
      ..left(40, 20, 'Opening balance')
      ..left(240, 20, 'Interest earned')
      ..left(60, 40, opening)
      ..left(260, 40, '₹3.00')
      ..left(25, 120, 'DATE')
      ..left(130, 120, 'DETAILS')
      ..left(464, 120, 'REF NO.')
      ..right(783, 120, 'AMOUNT')
      ..right(950, 120, 'BALANCE');
    var y = 160.0;
    for (final (date, text, amount, balance) in rows) {
      p
        ..left(25, y, date)
        ..left(130, y, text)
        ..left(464, y, '10000000000000001')
        ..right(783, y, amount)
        ..right(950, y, balance);
      y += 40;
    }
    return p;
  }

  const sliceRows = [
    ("01 Dec '26", 'Interest Cr. for 30-Nov-2026', '₹0.25', '₹500.25'),
    ("01 Dec '26", 'Transfer from Demo atom', '₹1,200', '₹1,700.25'),
    ("02 Dec '26", 'UPI to Demo shop', '₹50.25', '₹1,650'),
    ('03 Dec ’26', 'Transfer to Demo atom', '₹900', '₹750'),
  ];

  test('slice: money in or out is worked out from the balance', () {
    final r = read(slicePage(sliceRows));
    expect(amounts(r), [25, 120000, -5025, -90000]);
    expect(r.transactions.last.date, DateTime(2026, 12, 3));
    expect(r.skippedRows, isEmpty);
    expect(r.balanceMismatches, 0);
    expect(r.bank, slice);
  });

  test('the same works when the newest payment is first', () {
    expect(amounts(read(slicePage(sliceRows.reversed.toList()))),
        [-90000, -5025, 120000, 25]);
  });

  test('direction is reported as unclear when the balance does not explain it', () {
    final r = read(slicePage([
      sliceRows[0],
      ("01 Dec '26", 'Wrong amount', '₹5', '₹700'),
    ]));
    expect(amounts(r), [25]);
    expect(r.skippedRows, hasLength(1));
    // Without an opening balance the first row cannot be known either.
    final unknown = read(slicePage(sliceRows, opening: 'hidden'));
    expect(unknown.transactions, hasLength(3));
    expect(unknown.skippedRows, hasLength(1));
  });

  test('an unusual currency symbol does not hide amounts', () {
    final p = slicePage([
      for (final (a, b, c, d) in sliceRows)
        (a, b, c.replaceAll('₹', '\uE001'), d.replaceAll('₹', '\uE001')),
    ], opening: '\uE001500.00');
    expect(amounts(read(p)), [25, 120000, -5025, -90000]);
  });

  group('other layouts', () {
    // Headings, then two rows: 100 out, then 40 in.
    final layouts = <String, (List<String>, List<String>, List<String>)>{
      'paid out and paid in': (
        ['Date', 'Particulars', 'Paid out', 'Paid in', 'Balance'],
        ['24/12/2026', 'SHOP', '100.00', '', '900.00'],
        ['25/12/2026', 'FRIEND', '', '40.00', '940.00'],
      ),
      'one amount column with (Dr) and (Cr)': (
        ['Txn Date', 'Description', 'Amount (Dr/Cr)', 'Balance'],
        ['24-Dec-2026', 'SHOP', '100.00(Dr)', '900.00(Cr)'],
        ['25-Dec-2026', 'FRIEND', '40.00(Cr)', '940.00(Cr)'],
      ),
      'combined withdrawal and deposit': (
        ['Date', 'Narration', 'Withdrawal(Dr)/Deposit(Cr)', 'Balance'],
        ['24-12-26', 'SHOP', '100.00 (Dr)', '900.00 (Cr)'],
        ['25-12-26', 'FRIEND', '40.00 (Cr)', '940.00 (Cr)'],
      ),
      'plus and minus signs, no balance': (
        ['Date', 'Transaction', 'Amount'],
        ['24 Dec 2026', 'SHOP', '-₹100.00'],
        ['25 Dec 2026', 'FRIEND', '+₹40.00'],
      ),
      'long minus sign and full month names': (
        ['Date', 'Remarks', 'Amount (INR)'],
        ['December 24, 2026', 'SHOP', '−100.00'],
        ['December 25, 2026', 'FRIEND', '+40.00'],
      ),
      'day with suffix': (
        ['Date', 'Details', 'Type', 'Amount'],
        ['24th Dec 2026', 'SHOP', 'Paid', '100'],
        ['25th Dec 2026', 'FRIEND', 'Received', '40'],
      ),
    };
    for (final MapEntry(key: name, value: (headings, first, second))
        in layouts.entries) {
      test(name, () {
        final p = Page();
        for (final (row, cells) in [headings, first, second].indexed) {
          for (final (i, text) in cells.indexed) {
            i < 2
                ? p.left(20 + i * 180, 50 + row * 25, text)
                : p.right(380 + (i - 1) * 190, 50 + row * 25, text);
          }
        }
        final r = read(p);
        expect(amounts(r), [-10000, 4000]);
        expect([for (final t in r.transactions) isoDate(t.date)],
            ['2026-12-24', '2026-12-25']);
        expect([for (final t in r.transactions) t.description], ['SHOP', 'FRIEND']);
        expect(r.skippedRows, isEmpty);
        expect(r.bank, isNull);
      });
    }
  });

  test('an unlabelled amount without a balance is never guessed', () {
    final p = Page()
      ..left(20, 50, 'Date')
      ..left(200, 50, 'Details')
      ..right(570, 50, 'Amount')
      ..left(20, 75, '24 Dec 2026')
      ..left(200, 75, 'SHOP')
      ..right(570, 75, '100.00');
    expect(() => read(p), throwsA(isA<StatementFormatException>()));
  });

  group('PhonePe and bank copies of one payment', () {
    Txn t(String key, String bank, String text,
            {int day = 24, int rupees = 300, bool credit = false}) =>
        Txn(
            key: key,
            date: DateTime(2026, 12, day),
            description: text,
            amountPaise: rupees * 100,
            isCredit: credit,
            category: 'Other',
            bank: bank);
    List<String> keys(List<Txn> list) => [for (final x in withoutAppCopies(list)) x.key];
    final app = t('app', phonePe, 'Paid to Demo UTR No. XXXX0001');

    test('are counted once, whichever was imported first', () {
      final bank = t('bank', stateBankOfIndia, 'UPI/DR/XXXX0001/DEMO', day: 25);
      expect(keys([app, bank]), ['bank']);
      expect(keys([bank, app]), ['bank']);
    });

    test('are both kept unless everything matches', () {
      for (final other in [
        t('bank', stateBankOfIndia, 'UPI/DR/XXXX0009/DEMO'),
        t('bank', stateBankOfIndia, 'UPI/DR/XXXX0001/DEMO', rupees: 301),
        t('bank', stateBankOfIndia, 'UPI/CR/XXXX0001/DEMO', credit: true),
        t('bank', stateBankOfIndia, 'UPI/DR/XXXX0001/DEMO', day: 20),
        t('app2', phonePe, 'Paid to Demo UTR No. XXXX0001'),
      ]) {
        expect(keys([app, other]), hasLength(2));
      }
    });
  });
}
