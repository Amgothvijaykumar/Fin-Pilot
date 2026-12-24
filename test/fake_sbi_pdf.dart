import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Date lines, description lines, reference lines, debit, credit, balance.
typedef SbiRow = (List<String>, List<String>, List<String>, String, String, String);

/// Draws a made-up statement in the usual SBI layout: dates with spaces that
/// may wrap, and a reference column with its own wrapped text.
Future<Uint8List> fakeSbiPdf(List<SbiRow> rows) {
  const lefts = [30.0, 85.0, 140.0, 290.0, 400.0, 470.0, 540.0];
  const rights = [80.0, 135.0, 285.0, 395.0, 465.0, 535.0, 610.0];
  const titles = [
    'Txn Date', 'Value Date', 'Description', 'Ref No./Cheque No.', 'Debit', 'Credit', 'Balance',
  ];
  final cells = <pw.Widget>[];
  void at(int column, double y, String text) => cells.add(pw.Positioned(
      left: lefts[column],
      top: y,
      child: pw.SizedBox(
          width: rights[column] - lefts[column],
          child: pw.Text(text,
              softWrap: false,
              textAlign: column < 4 ? pw.TextAlign.left : pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 8)))));

  at(0, 30, 'Account Name : DEMO CUSTOMER');
  at(0, 45, 'Balance as on 1 Nov 2026 : 1,000.00');
  for (var i = 0; i < titles.length; i++) {
    at(i, 80, titles[i]);
  }
  var y = 98.0;
  for (final (date, text, reference, debit, credit, balance) in rows) {
    for (final (i, line) in date.indexed) {
      at(0, y + i * 10, line);
      at(1, y + i * 10, line);
    }
    for (final (i, line) in text.indexed) {
      at(2, y + i * 10, line);
    }
    for (final (i, line) in reference.indexed) {
      at(3, y + i * 10, line);
    }
    at(4, y, debit);
    at(5, y, credit);
    at(6, y, balance);
    final lines = [date.length, text.length, reference.length]
        .reduce((a, b) => a > b ? a : b);
    y += lines * 10 + 6;
  }
  at(0, 760, 'This is a computer generated statement and does not need a signature.');
  final doc = pw.Document()
    ..addPage(pw.Page(
        pageFormat: const PdfPageFormat(640, 800),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(children: cells)));
  return doc.save();
}
