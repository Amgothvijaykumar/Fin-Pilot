import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'fake_lock.dart';

/// Date, description lines, withdrawal, deposit, balance.
typedef FakeRow = (String, List<String>, String, String, String);

/// Draws a made-up statement laid out like a Bank of Baroda PDF: a summary
/// page, right-aligned amounts, and wrapped text centred on its date.
Future<Uint8List> fakeBobPdf(List<List<FakeRow>> pages,
    {bool headingOnEveryPage = true, String? password}) {
  const edges = [30.0, 95.0, 325.0, 375.0, 480.0, 580.0, 690.0];
  const titles = [
    'DATE', 'NARRATION', 'CHQ.NO.', 'WITHDRAWAL (DR)', 'DEPOSIT (CR)', 'BALANCE',
  ];
  final doc = pw.Document();
  if (password != null) {
    doc.document.encryption = FakeLock(doc.document, password);
  }
  const format = PdfPageFormat(720, 900);

  pw.Widget at(double left, double right, double y, String text,
          [pw.TextAlign align = pw.TextAlign.left]) =>
      pw.Positioned(
        left: left,
        top: y - 6,
        child: pw.SizedBox(
            width: right - left,
            child: pw.Text(text,
                textAlign: align, style: const pw.TextStyle(fontSize: 9))),
      );

  doc.addPage(pw.Page(
    pageFormat: format,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Stack(children: [
      at(30, 400, 60, 'DEMO CUSTOMER'),
      at(30, 400, 90, 'TOTAL ASSETS'),
      at(400, 600, 90, '1,234.00 Cr'),
      at(30, 400, 105, 'LIABILITIES'),
      at(400, 600, 105, '0.00'),
      at(30, 400, 120, 'As on 31-08-2026'),
    ]),
  ));

  for (final (index, rows) in pages.indexed) {
    final cells = <pw.Widget>[];
    var y = 60.0;
    if (index == 0 || headingOnEveryPage) {
      cells.add(at(30, 300, 40, 'DEMO CUSTOMER'));
      cells.add(at(400, 690, 40, 'SAVINGS ACCOUNT - 00000000000000', pw.TextAlign.right));
      for (var i = 0; i < titles.length; i++) {
        cells.add(at(edges[i], edges[i + 1] - 3, y, titles[i],
            i < 3 ? pw.TextAlign.center : pw.TextAlign.right));
      }
    }
    y += 10;
    for (final (date, lines, debit, credit, balance) in rows) {
      final height = lines.length * 12.3 + 4;
      final middle = y + height / 2;
      cells.add(at(edges[0], edges[1], middle, date, pw.TextAlign.center));
      for (var i = 0; i < lines.length; i++) {
        cells.add(at(edges[1] + 4, edges[2] + 20,
            middle + (i - (lines.length - 1) / 2) * 12.3, lines[i]));
      }
      for (final (i, text) in [debit, credit, balance].indexed) {
        cells.add(at(edges[i + 3], edges[i + 4] - 3, middle, text, pw.TextAlign.right));
      }
      y += height;
    }
    cells.add(at(100, 500, 860, 'This is a computer generated statement'));
    cells.add(at(600, 690, 860, 'Page ${index + 2}', pw.TextAlign.right));
    doc.addPage(pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(children: cells)));
  }
  return doc.save();
}
