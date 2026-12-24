import 'dart:math';
import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../core/csv_statement_parser.dart';
import '../core/pdf_table.dart';

bool isPdf(Uint8List bytes) =>
    String.fromCharCodes(bytes.take(1024)).contains('%PDF-');

/// Reads the text already inside the PDF, on the phone. This is fast and exact;
/// scanned pictures have no text and are refused.
///
/// If the PDF is locked, [askPassword] is called until the password works. Its
/// argument says whether the last one was wrong. Returns null if it gives up by
/// returning null. The password is only passed on to open the file.
Future<List<List<PdfWord>>?> readPdfWords(Uint8List bytes,
    {Future<String?> Function(bool wrong)? askPassword}) async {
  var asked = false, cancelled = false;
  await pdfrxFlutterInitialize();
  final PdfDocument document;
  try {
    document = await PdfDocument.openData(bytes,
        sourceName: 'statement',
        passwordProvider: askPassword == null
            ? null
            : () async {
                final password = await askPassword(asked);
                asked = true;
                cancelled = password == null;
                return password;
              });
  } on PdfPasswordException {
    if (cancelled) return null;
    throw const StatementFormatException(
        'This PDF is locked. Please choose an unlocked copy.');
  } on PdfException {
    throw const StatementFormatException('This PDF could not be opened.');
  }
  try {
    final pages = <List<PdfWord>>[];
    for (final page in document.pages) {
      final text = await page.loadText();
      pages.add(text == null ? [] : _words(text));
    }
    if (pages.every((p) => p.isEmpty)) {
      throw const StatementFormatException(
          'This PDF is a scanned picture. Please download the statement from your bank instead.');
    }
    return pages;
  } finally {
    await document.dispose();
  }
}

List<PdfWord> _words(PdfPageRawText page) {
  final words = <PdfWord>[];
  final text = StringBuffer();
  var left = 0.0, right = 0.0, top = 0.0, bottom = 0.0;

  void end() {
    if (text.isNotEmpty) {
      // PDF heights grow upwards, so flip them.
      words.add(PdfWord(text.toString(), left, right, -(top + bottom) / 2, top - bottom));
    }
    text.clear();
  }

  final count = min(page.fullText.length, page.charRects.length);
  for (var i = 0; i < count; i++) {
    // PDFium reports a dash at the end of a line as character 2.
    final char = page.fullText[i] == '\u0002' ? '-' : page.fullText[i];
    final box = page.charRects[i];
    if (char.trim().isEmpty || char.codeUnitAt(0) < 32) {
      end();
      continue;
    }
    final height = max(top - bottom, box.top - box.bottom);
    if (text.isNotEmpty &&
        (box.left - right > height * 0.6 ||
            box.left < left - height * 0.3 ||
            box.top < bottom - height * 0.3 ||
            box.bottom > top + height * 0.3)) {
      end();
    }
    if (text.isEmpty) {
      left = box.left;
      right = box.right;
      top = box.top;
      bottom = box.bottom;
    } else {
      right = max(right, box.right);
      top = max(top, box.top);
      bottom = min(bottom, box.bottom);
    }
    text.write(char);
  }
  end();
  return words;
}
