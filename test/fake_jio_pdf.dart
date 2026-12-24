import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Date, description, withdrawal, deposit, balance.
typedef JioRow = (String, String, String, String, String);

/// Draws a made-up statement laid out like a Jio Payments Bank PDF: a summary
/// box, two-line headings, centred amounts, and text cut every 35 characters.
Future<Uint8List> fakeJioPdf(List<List<JioRow>> pages) {
  final doc = pw.Document();
  const middles = [65.0, 150.0, 0.0, 460.0, 545.0, 630.0];

  pw.Widget centred(double x, double y, String text) => pw.Positioned(
      left: x - 60,
      top: y,
      child: pw.SizedBox(
          width: 120,
          child: pw.Text(text,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 9))));
  pw.Widget left(double x, double y, String text) => pw.Positioned(
      left: x, top: y, child: pw.Text(text, style: const pw.TextStyle(fontSize: 9)));

  for (final rows in pages) {
    final cells = <pw.Widget>[
      for (final (i, (a, b)) in const [
        ('OPENING', 'BALANCE'), ('TOTAL', 'WITHDRAWALS'), ('TOTAL', 'DEPOSITS'),
        ('NO. OF', 'WITHDRAWALS'), ('NO. OF', 'DEPOSITS'), ('CLOSING', 'BALANCE'),
      ].indexed) ...[
        centred(80 + i * 110, 30, a),
        centred(80 + i * 110, 41, b),
        centred(80 + i * 110, 62, '${i + 1}00.00'),
      ],
      centred(middles[0], 90, 'TRANSACTION'),
      centred(middles[0], 101, 'DATE'),
      centred(middles[1], 90, 'VALUE'),
      centred(middles[1], 101, 'DATE'),
      left(200, 90, 'NARRATION'),
      centred(middles[3], 90, 'WITHDRAWALS'),
      centred(middles[4], 90, 'DEPOSITS'),
      centred(middles[5], 90, 'CLOSING'),
      centred(middles[5], 101, 'BALANCE'),
    ];
    var y = 124.0;
    for (final (date, text, debit, credit, balance) in rows) {
      cells.addAll([
        centred(middles[0], y, date),
        centred(middles[1], y, date),
        centred(middles[3], y, debit),
        centred(middles[4], y, credit),
        centred(middles[5], y, balance),
      ]);
      var line = 0;
      for (var i = 0; i < text.length; i += 35) {
        cells.add(left(200, y + 11 * line++,
            text.substring(i, min(i + 35, text.length)).trim()));
      }
      y += 11 * line + 12;
    }
    cells.add(left(40, 800, 'This is a system generated statement'));
    doc.addPage(pw.Page(
        pageFormat: const PdfPageFormat(700, 840),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(children: cells)));
  }
  return doc.save();
}
