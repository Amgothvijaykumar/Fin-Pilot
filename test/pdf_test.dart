import 'dart:io';
import 'dart:typed_data';

import 'package:finpilot_ai/core/categorizer.dart';
import 'package:finpilot_ai/core/csv_statement_parser.dart';
import 'package:finpilot_ai/core/money.dart';
import 'package:finpilot_ai/core/pdf_table.dart';
import 'package:finpilot_ai/data/pdf_statement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import 'fake_bob_pdf.dart';
import 'fake_jio_pdf.dart';

const _first = <FakeRow>[
  ('01-08-2026', ['Opening Balance'], '', '', '28.78 Cr'),
  ('01-08-2026', ['UPI/111122223333/09:10:50/UPI/9000000001@', 'axl/Paym'], '', '150.00', '178.78 Cr'),
  ('02-08-2026', ['UPI/111122224444/10:00:00/UPI/swiggy@axl/', 'Payment from Ph'], '120.50', '', '58.28 Cr'),
  ('03-08-2026', ['NEFT SALARY DEMO TECH LTD'], '', '1,45,000.00', '1,45,058.28 Cr'),
  ('04-08-2026', ['UPI/111122225555/11:00:00/UPI/', 'a.very.long.demo.shop.name.900000', '0002@oksbi/groceries for the', 'whole month/Paym'], '2,000.00', '', '1,43,058.28 Cr'),
  ('04-08-2026', ['ATM CASH WDL'], '3,000.00', '', '1,40,058.28 Cr'),
];
const _second = <FakeRow>[
  ('05-08-2026', ['UPI/111122226666/12:00:00/UPI/uber@ybl/Paym'], '58.28', '', '1,40,000.00 Cr'),
  ('31-08-2026', ['Closing Balance'], '', '', '1,40,000.00 Cr'),
];

void main() {
  setUpAll(() => Pdfrx.cacheDirectoryPath = Directory.systemTemp.path);

  Future<ParseResult> read(Uint8List bytes) async =>
      CsvStatementParser(Categorizer()).parsePdf(await readPdfWords(bytes));

  for (final repeated in [true, false]) {
    test('Bank of Baroda PDF, headings on every page: $repeated', () async {
      final bytes =
          await fakeBobPdf([_first, _second], headingOnEveryPage: repeated);
      expect(isPdf(bytes), isTrue);
      final result = await read(bytes);
      final t = result.transactions;
      expect([for (final x in t) x.isCredit ? x.amountPaise : -x.amountPaise],
          [15000, -12050, 14500000, -200000, -300000, -5828]);
      expect(t.last.balancePaise, 14000000);
      expect(result.skippedRows, isEmpty);
      expect(result.balanceMismatches, 0);
      expect([for (final x in t) x.category],
          [uncategorised, 'Food', 'Salary', uncategorised, 'Cash', 'Transport']);
      expect(t.first.description, 'UPI/XXXX3333/09:10:50/UPI/[ID]/Paym');
      expect(t[3].description,
          'UPI/XXXX5555/11:00:00/UPI/[ID]/groceries for the whole month/Paym');
    });
  }

  test('Jio Payments Bank PDF', () async {
    final result = await read(await fakeJioPdf([
      const [
        ('03-Nov-2026', 'UPI/DR/111122223333/DEMO CUSTOMER FRIENDLY/SBIN/9000000001/Payment', '250.00', '0.00', '1,00,250.72'),
        ('05-Nov-2026', 'UPI/DR/111122224444/ZOMATO LIMITED PRIVATE/HDFC/9000000002/UPI', '60.00', '0.00', '1,00,190.72'),
        ('06-Nov-2026', 'INTEREST', '0.00', '12,34,567.10', '13,34,757.82'),
      ],
      const [
        // The cut falls on a space, then inside a UPI ID.
        ('07-Nov-2026', 'UPI/DR/111122225555/DEMO SHOP NAME ONE/YESB/9000000003/Payment', '757.82', '0.00', '13,34,000.00'),
        ('08-Nov-2026', 'UPI/CR/111122226666/demo.shop.90000@okaxis/Payment', '0.00', '1.00', '13,34,001.00'),
      ],
    ]));
    final t = result.transactions;
    expect([for (final x in t) x.isCredit ? x.amountPaise : -x.amountPaise],
        [-25000, -6000, 123456710, -75782, 100]);
    expect(t.first.date, DateTime(2026, 11, 3));
    expect(result.skippedRows, isEmpty);
    expect(result.balanceMismatches, 0);
    expect([for (final x in t) x.description], [
      'UPI/DR/XXXX3333/DEMO CUSTOMER FRIENDLY/SBIN/XXXX0001/Payment',
      'UPI/DR/XXXX4444/ZOMATO LIMITED PRIVATE/HDFC/XXXX0002/UPI',
      'INTEREST',
      'UPI/DR/XXXX5555/DEMO SHOP NAME ONE/YESB/XXXX0003/Payment',
      'UPI/CR/XXXX6666/[ID]/Payment',
    ]);
    expect(t[1].category, 'Food');
    expect(t[2].category, 'Interest');
  });

  test('a wrong balance in a PDF is reported', () async {
    final result = await read(await fakeBobPdf([
      [_first[0], ('01-08-2026', ['TEST'], '', '150.00', '999.00 Cr')],
    ]));
    expect(result.balanceMismatches, 1);
  });

  test('a long statement is read completely and quickly', () async {
    var balance = 10000000;
    final pages = [
      for (var p = 0; p < 25; p++)
        [
          for (var i = 0; i < 28; i++)
            (
              '${(p + 1).toString().padLeft(2, '0')}-08-2026',
              ['UPI/${100000000000 + p * 28 + i}/UPI/shop$i@axl/', if (i.isEven) 'Paym'],
              '100.00',
              '',
              '${formatInr(balance -= 10000).substring(1)} Cr',
            ),
        ],
    ];
    final bytes = await fakeBobPdf(pages);
    final watch = Stopwatch()..start();
    final result = await read(bytes);
    // ignore: avoid_print
    print('700 payments, 26 pages: ${watch.elapsedMilliseconds} ms');
    expect(result.transactions, hasLength(700));
    expect(result.balanceMismatches, 0);
    expect(result.transactions.every((t) => t.description.contains('[ID]')), isTrue);
  });

  test('a PDF without a transaction table is refused', () async {
    await expectLater(
        read(await fakeBobPdf([])), throwsA(isA<StatementFormatException>()));
  });

  test('damaged PDFs are refused with a clear message', () async {
    await expectLater(readPdfWords(Uint8List.fromList('%PDF-1.7 broken'.codeUnits)),
        throwsA(isA<StatementFormatException>()));
  });

  test('wrapped text keeps IDs whole and words apart', () {
    expect(joinWrapped('UPI/9000000001@', 'axl/Paym'), 'UPI/9000000001@axl/Paym');
    expect(joinWrapped('UPI/90000', '00001@axl'), 'UPI/9000000001@axl');
    expect(joinWrapped('CASH', 'DEPOSIT'), 'CASH DEPOSIT');
  });

  test('a shortened "Paym" is not treated as a payee', () {
    expect(Categorizer.merchantKey('UPI/XXXX3333/09:10:50/UPI/[ID]/Paym', false), '');
  });
}
