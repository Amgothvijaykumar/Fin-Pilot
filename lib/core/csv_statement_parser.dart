import 'banks.dart';
import 'categorizer.dart';
import 'money.dart';
import 'payee_code.dart';
import 'pdf_table.dart';
import 'pii_masker.dart';
import 'txn.dart';

class StatementFormatException implements Exception {
  const StatementFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ParseResult {
  const ParseResult(this.transactions, this.skippedRows, this.balanceMismatches,
      {this.bank});
  final List<Txn> transactions;

  /// Row numbers that looked like transactions but could not be read.
  final List<int> skippedRows;

  /// Places where the running balance does not match the amounts.
  final int balanceMismatches;

  /// Set only when the statement layout is recognised.
  final String? bank;
}

class StatementColumns {
  int? date, valueDate, description, debit, credit, amount, type, balance;

  bool get usable =>
      (date ?? valueDate) != null &&
      description != null &&
      ((debit != null && credit != null) || amount != null);
}

class CsvStatementParser {
  const CsvStatementParser(this.categorizer, {this.payeeSecret});
  final Categorizer categorizer;

  /// Used to recognise repeat payees. Without it they are not marked.
  final List<int>? payeeSecret;

  ParseResult parse(String input) {
    final text = input.startsWith('\uFEFF') ? input.substring(1) : input;
    for (final delimiter in [',', '\t', ';', '|']) {
      final rows = readDelimited(text, delimiter);
      for (var i = 0; i < rows.length && i < 60; i++) {
        final columns = detectColumns(rows[i]);
        if (columns.usable) return _finish([_read(rows, i + 1, columns, {})]);
      }
    }
    throw const StatementFormatException(
        'Could not find the date, description and amount columns in this file.');
  }

  /// Reads a PDF statement from the words on each page.
  ParseResult parsePdf(List<List<PdfWord>> pages) {
    final (:tables, :above) = extractTables(pages);
    if (tables.isEmpty) {
      throw const StatementFormatException(
          'Could not find the transaction table in this PDF.');
    }
    if (tables.every((rows) => rows.length < 2)) {
      // Headings hold no personal data, so they are safe to share for support.
      throw StatementFormatException('Found the table, but could not read its '
          'dates. Headings: ${tables.first.first.join(' | ')}');
    }
    final seen = <String, int>{};
    final opening = [
      for (final w in above.split(' '))
        parsePaise(w.replaceAll(RegExp(r'[^0-9A-Za-z.,()+\-]'), '')),
    ].whereType<int>().toList();
    return _finish([
      for (final rows in tables)
        _read(rows, 1, detectColumns(rows.first), seen, opening: opening),
    ], bank: bankFromHeadings(tables.first.first, above));
  }

  ParseResult _finish(List<ParseResult> parts, {String? bank}) {
    final all = [for (final p in parts) ...p.transactions];
    if (all.isEmpty) {
      throw const StatementFormatException('No transactions were found in this file.');
    }
    return ParseResult(all, [for (final p in parts) ...p.skippedRows],
        parts.fold(0, (sum, p) => sum + p.balanceMismatches),
        bank: bank);
  }

  static final _balanceRow = RegExp(
      r'^(?:opening|closing) bal|^(?:balance )?[bc]/f\b|(?:brought|carried) forward',
      caseSensitive: false);

  ParseResult _read(List<List<String>> rows, int start, StatementColumns c,
      Map<String, int> seen,
      {List<int> opening = const []}) {
    final skipped = <int>[];
    final drafts = <_Draft>[];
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
      int? unsigned;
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
          if (RegExp('^(?:D|W|PAID|SENT)').hasMatch(type)) {
            signed = -amount.abs();
          } else if (RegExp('^(?:C|RECEIVED)').hasMatch(type)) {
            signed = amount.abs();
          } else if (amount < 0 ||
              raw.startsWith('+') ||
              RegExp(r'CR\)?$', caseSensitive: false).hasMatch(raw)) {
            signed = amount;
          } else {
            unsigned = amount;
          }
        }
      }
      drafts.add(_Draft(i + 1, date, cell(c.description),
          parsePaise(cell(c.balance)), signed, unsigned));
    }
    _findDirections(drafts, opening);

    final result = <Txn>[];
    // Every balance in order, with the change that led to it if known.
    final balances = <(int?, int?)>[];
    for (final d in drafts) {
      final signed = d.signed;
      if (signed == null) {
        if (d.unsigned == null && _balanceRow.hasMatch(d.text)) {
          balances.add((null, d.balance));
        } else {
          skipped.add(d.row);
        }
        continue;
      }
      final masked = maskPii(removeStatementNoise(d.text));
      final isCredit = signed > 0;
      balances.add((signed, d.balance));
      final secret = payeeSecret;
      final code = secret == null ? '' : payeeCode(d.text, secret);
      final category = categorizer.categorise(d.text, masked,
          isCredit: isCredit, amountPaise: signed.abs(), payeeCode: code);
      final base = '${isoDate(d.date)}|$signed|${d.balance ?? ''}|$masked';
      final occurrence = seen.update(base, (n) => n + 1, ifAbsent: () => 0);
      result.add(Txn(
        key: '$base|$occurrence',
        date: d.date,
        description: masked,
        amountPaise: signed.abs(),
        isCredit: isCredit,
        balancePaise: d.balance,
        category: category.category,
        needsReview: category.needsReview,
        payeeCode: code,
      ));
    }
    skipped.sort();
    return ParseResult(result, skipped, _balanceMismatches(balances));
  }

  /// Some statements do not say whether an amount came in or went out. The
  /// balance shows it: it must rise or fall by exactly that amount. If it does
  /// neither, the row stays unclear and is reported.
  static void _findDirections(List<_Draft> drafts, List<int> opening) {
    if (drafts.every((d) => d.unsigned == null)) return;
    List<int?> solve(int step) => [
          for (var i = 0; i < drafts.length; i++)
            _direction(
                drafts[i],
                // The oldest row follows the opening balance above the table.
                i + step >= 0 && i + step < drafts.length
                    ? [drafts[i + step].balance]
                    : opening),
        ];
    int found(List<int?> list) => list.where((d) => d != null).length;
    final oldestFirst = solve(-1);
    final newestFirst = solve(1);
    final best =
        found(newestFirst) > found(oldestFirst) ? newestFirst : oldestFirst;
    for (var i = 0; i < drafts.length; i++) {
      drafts[i].signed ??= best[i];
    }
  }

  static int? _direction(_Draft d, List<int?> before) {
    final amount = d.unsigned;
    final after = d.balance;
    if (amount == null || after == null) return null;
    final isIn = before.contains(after - amount);
    final isOut = before.contains(after + amount);
    if (isIn == isOut) return null;
    return isIn ? amount : -amount;
  }

  static int _balanceMismatches(List<(int?, int?)> balances) {
    (int, int) count(List<(int?, int?)> list) {
      var good = 0, bad = 0;
      for (var i = 1; i < list.length; i++) {
        final before = list[i - 1].$2;
        final (change, after) = list[i];
        if (before == null || after == null || change == null) continue;
        before + change == after ? good++ : bad++;
      }
      return (good, bad);
    }

    // Some banks list the newest transaction first, so use the order that
    // explains more balances.
    final forward = count(balances);
    final backward = count(balances.reversed.toList());
    return backward.$1 > forward.$1 ? backward.$2 : forward.$2;
  }
}

/// A row that has been read but may not have a direction yet.
class _Draft {
  _Draft(this.row, this.date, this.text, this.balance, this.signed, this.unsigned);
  final int row;
  final DateTime date;
  final String text;
  final int? balance;
  int? signed;
  final int? unsigned;
}

/// Removes details that are the same on every payment or only identify the
/// receipt. The UPI reference (UTR) is kept.
String removeStatementNoise(String text) => text
    .replaceAll(RegExp(r'\s*Transaction ID:?\s+\S+', caseSensitive: false), '')
    .replaceAll(
        RegExp(r'\s*(?:Paid by|Credited to|Debited from)\s+[X*]+\d+',
            caseSensitive: false),
        '');

/// Finds which heading is in which column.
StatementColumns detectColumns(List<String> row) {
  final c = StatementColumns();
  for (var i = 0; i < row.length; i++) {
    final h =
        row[i].toLowerCase().replaceAll(RegExp('[^a-z]+'), ' ').trim();
    if (h.isEmpty) continue;
    final words = h.split(' ');
    bool any(List<String> options) => options.any(words.contains);
    final debit = any(['dr', 'debit', 'debits', 'spent']) ||
        h.contains('withdrawal') ||
        h == 'paid out' ||
        h == 'money out';
    final credit = any(['cr', 'credit', 'credits', 'received']) ||
        h.contains('deposit') ||
        h == 'paid in' ||
        h == 'money in';
    if (debit &&
        credit &&
        (any(['amount', 'amt']) ||
            (h.contains('withdrawal') && h.contains('deposit')))) {
      c.amount ??= i; // One column, with Dr or Cr after each amount.
    } else if ((debit && credit) || h == 'type' || h == 'transaction type') {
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
        h == 'transaction details' ||
        const {
          'transaction reference', 'transaction', 'transactions', 'payee', 'merchant',
        }.contains(h)) {
      c.description ??= i;
    } else if (words.contains('amount') || words.contains('amt')) {
      c.amount ??= i;
    }
  }
  return c;
}

/// Reads Indian day-first dates and ISO dates. Returns null if invalid.
DateTime? parseDate(String input) {
  final s = input.trim();
  int? year, month, day;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T].*)?$').firstMatch(s);
  final numeric =
      RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})(?: .*)?$').firstMatch(s);
  // "5-Nov-26", "1 Nov 2026", "01 Dec '26"
  final named = RegExp(
          "^(\\d{1,2})(?:st|nd|rd|th)?[-/ ]([A-Za-z]{3})[A-Za-z]*[-/ ,.]+['’‘]?(\\d{4}|\\d{2})(?: .*)?\$")
      .firstMatch(s);
  // "Dec 24, 2026"
  final monthFirst = RegExp(
          "^([A-Za-z]{3})[A-Za-z]*[- .]+(\\d{1,2})(?:st|nd|rd|th)?[-, ]+['’‘]?(\\d{4}|\\d{2})(?: .*)?\$")
      .firstMatch(s);
  if (iso != null) {
    year = int.parse(iso[1]!);
    month = int.parse(iso[2]!);
    day = int.parse(iso[3]!);
  } else if (numeric != null) {
    day = int.parse(numeric[1]!);
    month = int.parse(numeric[2]!);
    year = int.parse(numeric[3]!);
  } else if (named != null || monthFirst != null) {
    const months = [
      'jan', 'feb', 'mar', 'apr', 'may', 'jun',
      'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
    ];
    final (d, m, y) = named != null
        ? (named[1]!, named[2]!, named[3]!)
        : (monthFirst![2]!, monthFirst[1]!, monthFirst[3]!);
    day = int.parse(d);
    month = months.indexOf(m.toLowerCase()) + 1;
    if (month == 0) return null;
    year = int.parse(y);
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
