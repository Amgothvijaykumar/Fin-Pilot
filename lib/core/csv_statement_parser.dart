import 'categorizer.dart';
import 'money.dart';
import 'pii_masker.dart';
import 'txn.dart';

class StatementFormatException implements Exception {
  const StatementFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ParseResult {
  const ParseResult(this.transactions, this.skippedRows, this.balanceMismatches);
  final List<Txn> transactions;

  /// Row numbers that looked like transactions but could not be read.
  final List<int> skippedRows;

  /// Places where the running balance does not match the amounts.
  final int balanceMismatches;
}

class _Columns {
  int? date, valueDate, description, debit, credit, amount, type, balance;

  bool get usable =>
      (date ?? valueDate) != null &&
      description != null &&
      ((debit != null && credit != null) || amount != null);
}

class CsvStatementParser {
  const CsvStatementParser(this.categorizer);
  final Categorizer categorizer;

  ParseResult parse(String input) {
    final text = input.startsWith('\uFEFF') ? input.substring(1) : input;
    for (final delimiter in [',', '\t', ';', '|']) {
      final rows = readDelimited(text, delimiter);
      for (var i = 0; i < rows.length && i < 60; i++) {
        final columns = _detect(rows[i]);
        if (columns.usable) return _read(rows, i + 1, columns);
      }
    }
    throw const StatementFormatException(
        'Could not find the date, description and amount columns in this file.');
  }

  _Columns _detect(List<String> row) {
    final c = _Columns();
    for (var i = 0; i < row.length; i++) {
      final h =
          row[i].toLowerCase().replaceAll(RegExp('[^a-z]+'), ' ').trim();
      if (h.isEmpty) continue;
      final words = h.split(' ');
      final debit =
          words.contains('dr') || words.contains('debit') || h.contains('withdrawal');
      final credit =
          words.contains('cr') || words.contains('credit') || h.contains('deposit');
      if ((debit && credit) || h == 'type' || h == 'transaction type') {
        c.type ??= i;
      } else if (debit) {
        c.debit ??= i;
      } else if (credit) {
        c.credit ??= i;
      } else if (h.contains('balance') || h == 'bal') {
        c.balance ??= i;
      } else if (h == 'value date' || h == 'value dt') {
        c.valueDate ??= i;
      } else if (words.contains('date')) {
        c.date ??= i;
      } else if (h.contains('narration') ||
          h.contains('description') ||
          h.contains('particulars') ||
          h.contains('remarks') ||
          h == 'details' ||
          h == 'transaction details') {
        c.description ??= i;
      } else if (words.contains('amount') || words.contains('amt')) {
        c.amount ??= i;
      }
    }
    return c;
  }

  ParseResult _read(List<List<String>> rows, int start, _Columns c) {
    final result = <Txn>[];
    final skipped = <int>[];
    final seen = <String, int>{};
    final dateColumn = (c.date ?? c.valueDate)!;

    for (var i = start; i < rows.length; i++) {
      final row = rows[i];
      String cell(int? index) =>
          index == null || index >= row.length ? '' : row[index].trim();

      final dateText = cell(dateColumn);
      final date = parseDate(dateText);
      if (date == null) {
        // Footers and blank lines have no date; a damaged date is reported.
        if (RegExp(r'^\d{1,4}[-/. ]').hasMatch(dateText)) skipped.add(i + 1);
        continue;
      }

      int? signed;
      if (c.debit != null && c.credit != null) {
        final debit = parsePaise(cell(c.debit))?.abs() ?? 0;
        final credit = parsePaise(cell(c.credit))?.abs() ?? 0;
        // Exactly one side must hold an amount, otherwise the row is unclear.
        if ((debit == 0) != (credit == 0)) signed = credit - debit;
      } else {
        final raw = cell(c.amount);
        final amount = parsePaise(raw);
        final type = cell(c.type).toUpperCase();
        if (amount != null && amount != 0) {
          if (type.startsWith('D') || type.startsWith('W')) {
            signed = -amount.abs();
          } else if (type.startsWith('C')) {
            signed = amount.abs();
          } else if (amount < 0 ||
              raw.startsWith('+') ||
              raw.toUpperCase().endsWith('CR')) {
            signed = amount;
          }
        }
      }
      if (signed == null) {
        skipped.add(i + 1);
        continue;
      }

      final raw = cell(c.description);
      final masked = maskPii(raw);
      final isCredit = signed > 0;
      final balance = parsePaise(cell(c.balance));
      final category = categorizer.categorise(raw, masked, isCredit: isCredit);
      final base = '${isoDate(date)}|$signed|${balance ?? ''}|$masked';
      final occurrence = seen.update(base, (n) => n + 1, ifAbsent: () => 0);
      result.add(Txn(
        key: '$base|$occurrence',
        date: date,
        description: masked,
        amountPaise: signed.abs(),
        isCredit: isCredit,
        balancePaise: balance,
        category: category.category,
        needsReview: category.needsReview,
      ));
    }
    if (result.isEmpty) {
      throw const StatementFormatException('No transactions were found in this file.');
    }
    return ParseResult(result, skipped, _balanceMismatches(result));
  }

  static int _balanceMismatches(List<Txn> txns) {
    int count(List<Txn> list) {
      var bad = 0;
      for (var i = 1; i < list.length; i++) {
        final before = list[i - 1].balancePaise;
        final after = list[i].balancePaise;
        if (before == null || after == null) continue;
        final change = list[i].isCredit ? list[i].amountPaise : -list[i].amountPaise;
        if (before + change != after) bad++;
      }
      return bad;
    }

    // Some banks list the newest transaction first.
    final forward = count(txns);
    final backward = count(txns.reversed.toList());
    return forward < backward ? forward : backward;
  }
}

/// Reads Indian day-first dates and ISO dates. Returns null if invalid.
DateTime? parseDate(String input) {
  final s = input.trim();
  int? year, month, day;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T].*)?$').firstMatch(s);
  final numeric =
      RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})(?: .*)?$').firstMatch(s);
  final named = RegExp(r'^(\d{1,2})[-/ ]([A-Za-z]{3})[A-Za-z]*[-/ ,]+(\d{4}|\d{2})(?: .*)?$')
      .firstMatch(s);
  if (iso != null) {
    year = int.parse(iso[1]!);
    month = int.parse(iso[2]!);
    day = int.parse(iso[3]!);
  } else if (numeric != null) {
    day = int.parse(numeric[1]!);
    month = int.parse(numeric[2]!);
    year = int.parse(numeric[3]!);
  } else if (named != null) {
    const months = [
      'jan', 'feb', 'mar', 'apr', 'may', 'jun',
      'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
    ];
    day = int.parse(named[1]!);
    month = months.indexOf(named[2]!.toLowerCase()) + 1;
    year = int.parse(named[3]!);
  } else {
    return null;
  }
  if (year < 100) year += 2000;
  final d = DateTime(year, month, day);
  return d.year == year && d.month == month && d.day == day ? d : null;
}

/// Small CSV reader that handles quoted fields and quoted line breaks.
List<List<String>> readDelimited(String text, String delimiter) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quoted) {
      if (ch != '"') {
        field.write(ch);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (ch == '"' && field.toString().trim().isEmpty) {
      field.clear();
      quoted = true;
    } else if (ch == delimiter) {
      endField();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endField();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(ch);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    endField();
    rows.add(row);
  }
  return rows;
}
