import 'dart:math';

import 'csv_statement_parser.dart';

/// A word and where it sits on the page. [y] is its middle and grows downwards.
class PdfWord {
  const PdfWord(this.text, this.left, this.right, this.y, this.height);
  final String text;
  final double left, right, y, height;
}

class _Line {
  _Line(PdfWord first) : words = [first];
  final List<PdfWord> words;
  double get y => words.fold(0.0, (sum, w) => sum + w.y) / words.length;
}

/// Rebuilds statement tables from word positions. Each table starts with its
/// heading row, so the same reader handles CSV and PDF statements. [above] is
/// the text before the first table, such as the opening balance.
({List<List<List<String>>> tables, String above}) extractTables(
    List<List<PdfWord>> pages) {
  final tables = <List<List<String>>>[];
  final above = <String>[];
  _Header? header;
  for (final words in pages) {
    if (words.isEmpty) continue;
    final heights = [for (final w in words) w.height]..sort();
    final size = heights[heights.length ~/ 2];
    final lines = _lines(words, size);

    // A page can repeat the headings, start a new table, or just continue.
    var body = <_Line>[];
    void flush() {
      if (header != null) {
        tables.last.addAll(_rows(body, header, size));
      } else {
        above.addAll([for (final l in body) ...l.words.map((w) => w.text)]);
      }
      body = [];
    }

    for (var i = 0; i < lines.length; i++) {
      final (found, used) = _Header.find(lines, i, size);
      if (found == null) {
        body.add(lines[i]);
        continue;
      }
      i += used - 1;
      flush();
      if (tables.isEmpty || found.labels.join('|') != tables.last.first.join('|')) {
        tables.add([found.labels]);
      }
      header = found;
    }
    flush();
  }
  return (tables: tables, above: above.join(' '));
}

List<_Line> _lines(List<PdfWord> words, double size) {
  final lines = <_Line>[];
  for (final w in [...words]..sort((a, b) => a.y.compareTo(b.y))) {
    if (lines.isNotEmpty && (w.y - lines.last.y).abs() < size * 0.5) {
      lines.last.words.add(w);
    } else {
      lines.add(_Line(w));
    }
  }
  for (final l in lines) {
    l.words.sort((a, b) => a.left.compareTo(b.left));
  }
  return lines;
}

class _Header {
  _Header(this.cells, StatementColumns c)
      : labels = [for (final cell in cells) cell.text],
        description = c.description!,
        type = c.type,
        amounts = {c.debit, c.credit, c.amount, c.balance}..remove(null),
        dates = [
          for (final i in [c.date, c.valueDate])
            if (i != null) i
        ];

  final List<PdfWord> cells;
  final List<String> labels;
  final int description;
  final List<int> dates;
  final Set<int?> amounts;
  final int? type;

  static final _headingWord = RegExp(
      r'^(?:TRANSACTION|TXN|DATE|VALUE|POST(?:ING)?|NARRATION|DESCRIPTION|'
      r'PARTICULARS|REMARKS|DETAILS|CHQ|CHEQUE|REF|REFERENCE|NO|NUMBER|'
      r'WITHDRAWALS?|DEBITS?|DEPOSITS?|CREDITS?|DR|CR|AMOUNT|AMT|RS|INR|'
      r'CLOSING|RUNNING|BALANCE|BAL|TYPE)$');

  /// Looks for headings starting at line [i], which may take up to three
  /// lines ("TRANSACTION" above "DATE"). Returns the number of lines used.
  static (_Header?, int) find(List<_Line> lines, int i, double size) {
    final cells = _cells(lines[i], size);
    var used = 1;
    while (used < 3 && i + used < lines.length) {
      final next = lines[i + used];
      final onlyHeadings = next.words.every((w) => _headingWord
          .hasMatch(w.text.toUpperCase().replaceAll(RegExp('[^A-Z]'), '')));
      if (!onlyHeadings || next.y - lines[i + used - 1].y > size * 2.6) break;
      for (final c in _cells(next, size)) {
        final above = cells.indexWhere((a) => a.left < c.right && c.left < a.right);
        if (above < 0) {
          cells.add(c);
        } else {
          final a = cells[above];
          cells[above] = PdfWord('${a.text} ${c.text}', min(a.left, c.left),
              max(a.right, c.right), a.y, a.height);
        }
      }
      used++;
    }
    cells.sort((a, b) => a.left.compareTo(b.left));
    final columns = detectColumns([for (final c in cells) c.text]);
    return columns.usable ? (_Header(cells, columns), used) : (null, 1);
  }

  static List<PdfWord> _cells(_Line line, double size) {
    final cells = <PdfWord>[];
    for (final w in line.words) {
      final last = cells.isEmpty ? null : cells.last;
      if (last != null && w.left - last.right < size * 0.8) {
        cells.last =
            PdfWord('${last.text} ${w.text}', last.left, w.right, last.y, last.height);
      } else {
        cells.add(w);
      }
    }
    return cells;
  }

  /// Dates sit under their heading.
  int? dateColumn(double left, double right) {
    int? best;
    var distance = double.infinity;
    for (final i in dates) {
      final c = cells[i];
      final d = ((c.left + c.right) - (left + right)).abs();
      if (left < c.right && c.left < right && d < distance) {
        (best, distance) = (i, d);
      }
    }
    return best;
  }

  /// Amounts line up with either the right edge or the middle of their heading.
  int column(PdfWord w, double size) {
    var best = description;
    var distance = double.infinity;
    for (var i = description + 1; i < cells.length; i++) {
      final c = cells[i];
      final d = min((c.right - w.right).abs(),
          ((c.left + c.right) - (w.left + w.right)).abs() / 2);
      if (d < distance) (best, distance) = (i, d);
    }
    if (best == description) return best;
    if (w.left >= cells[description + 1].left - size * 0.5) return best;
    // A long value can start further left than its heading.
    final text = _plainAmount(w.text);
    final isValue = amounts.contains(best)
        ? _amount.hasMatch(text) && text.contains(RegExp(r'\d'))
        : best == type && _type.hasMatch(text);
    return isValue && distance < size * 0.5 ? best : description;
  }
}

class _TextLine {
  const _TextLine(this.y, this.text);
  final double y;
  final String text;
}

/// A date, which may be several words ("1 Nov 2026") or wrap onto the next
/// line. [y] is its first line and [middle] is halfway down.
class _Date {
  const _Date(this.column, this.text, this.y, this.middle);
  final int column;
  final String text;
  final double y, middle;
}

final _dayAndMonth = RegExp(
    r'^(?:\d{1,2}[-/. ](?:[A-Za-z]{3,9}|\d{1,2})|[A-Za-z]{3,9}\.? \d{1,2})[-/., ]*$');
final _year = RegExp(r'^\d{4}$');

/// Finds the dates on line [i], and notes every word they use in [used].
List<_Date> _dates(
    List<_Line> lines, int i, _Header header, double size, Set<PdfWord> used) {
  final result = <_Date>[];
  final words = lines[i].words;
  for (var start = 0; start < words.length; start++) {
    final date = _wholeDate(words, start, header, size, used) ??
        _wrappedDate(lines, i, start, header, size, used);
    if (date != null) result.add(date);
  }
  return result;
}

/// Up to three neighbouring words under a date heading.
Iterable<(int, String, List<PdfWord>)> _dateParts(List<PdfWord> words, int start,
    _Header header, double size, Set<PdfWord> used) sync* {
  for (var count = 1; count <= 3 && start + count <= words.length; count++) {
    final part = words.sublist(start, start + count);
    if (part.any(used.contains)) return;
    if (count > 1 && part.last.left - part[count - 2].right > size * 1.2) return;
    final column = header.dateColumn(part.first.left, part.last.right);
    if (column != null) yield (column, part.map((w) => w.text).join(' '), part);
  }
}

_Date? _wholeDate(List<PdfWord> words, int start, _Header header, double size,
    Set<PdfWord> used) {
  for (final (column, text, part) in _dateParts(words, start, header, size, used)) {
    if (parseDate(text) == null) continue;
    used.addAll(part);
    return _Date(column, text, part.first.y, part.first.y);
  }
  return null;
}

_Date? _wrappedDate(List<_Line> lines, int i, int start, _Header header,
    double size, Set<PdfWord> used) {
  if (i + 1 >= lines.length || lines[i + 1].y - lines[i].y > size * 2.6) {
    return null;
  }
  for (final (column, text, part)
      in _dateParts(lines[i].words, start, header, size, used)) {
    if (!_dayAndMonth.hasMatch(text)) continue;
    for (final year in lines[i + 1].words) {
      if (!_year.hasMatch(year.text) ||
          header.dateColumn(year.left, year.right) != column) {
        continue;
      }
      final joined = RegExp(r'[-/.]$').hasMatch(text)
          ? '$text${year.text}'
          : '$text ${year.text}';
      if (parseDate(joined) == null) continue;
      used.addAll([...part, year]);
      return _Date(column, joined, part.first.y, (part.first.y + year.y) / 2);
    }
  }
  return null;
}

/// Tells amounts from other text and long reference numbers.
final _amount = RegExp(
    r'^(?:[-+(]?(?:RS\.?)?[-+]?(?:[\d,]+\.\d{1,2}|\d{1,3}(?:,\d{2,3})+|\d{1,9})\)?'
    r'(?:\(?(?:CR|DR)\)?)?|\(?(?:CR|DR)\)?)\.?$',
    caseSensitive: false);

final _type = RegExp(r'^(?:DR|CR|DEBIT|CREDIT|PAID|SENT|RECEIVED)(?:ED)?$',
    caseSensitive: false);

/// Drops the currency symbol, which some PDF fonts report as another character.
String _plainAmount(String text) => text
    .replaceAll(RegExp('[−–]'), '-')
    .replaceAll(RegExp(r'[^0-9A-Za-z.,()+\-]'), '');

List<List<String>> _rows(List<_Line> lines, _Header header, double size) {
  // The first line and the middle of each date.
  final anchors = <double>[];
  final middles = <double>[];
  final used = <PdfWord>{};
  final rows = <List<String>>[];
  final texts = <_TextLine>[];
  final others = <PdfWord>[];

  final datesByLine = [
    for (var i = 0; i < lines.length; i++) _dates(lines, i, header, size, used),
  ];
  // Anything else in the date column, such as a time, is not description.
  final dateEdge =
      used.fold(double.negativeInfinity, (edge, w) => max(edge, w.right));

  for (final (index, line) in lines.indexed) {
    final dates = datesByLine[index];
    if (dates.isNotEmpty) {
      final row = List.filled(header.cells.length, '');
      for (final d in dates) {
        row[d.column] = d.text;
      }
      rows.add(row);
      anchors.add(dates.first.y);
      middles.add(dates.first.middle);
    }
    final description = <String>[];
    for (final w in line.words) {
      if (used.contains(w) || w.right <= dateEdge) continue;
      if (header.column(w, size) == header.description) {
        description.add(w.text);
      } else {
        others.add(w);
      }
    }
    if (description.isNotEmpty) texts.add(_TextLine(line.y, description.join(' ')));
  }
  if (rows.isEmpty) return rows;

  for (final w in others) {
    double distance(int i) =>
        min((anchors[i] - w.y).abs(), (middles[i] - w.y).abs());
    var nearest = 0;
    for (var i = 1; i < anchors.length; i++) {
      if (distance(i) < distance(nearest)) nearest = i;
    }
    // Anything not level with a date is a footer or a total, not an amount.
    if (distance(nearest) > size * 0.6) continue;
    final i = header.column(w, size);
    var text = w.text;
    if (header.amounts.contains(i)) {
      text = _plainAmount(text);
      if (!_amount.hasMatch(text)) continue;
    }
    rows[nearest][i] = '${rows[nearest][i]} $text'.trim();
  }

  final groups = _assign(anchors, middles, texts, size);
  final cut = _cutLength(groups);
  for (var i = 0; i < rows.length; i++) {
    rows[i][header.description] = cut == null
        ? groups[i].fold('', joinWrapped)
        : _joinCut(groups[i], cut);
  }
  return rows;
}

/// Some banks cut descriptions after a fixed number of characters, even inside
/// a word ("VIJAY KU" / "MAR"). Returns that number if the page shows it.
int? _cutLength(List<List<String>> groups) {
  final lengths = [
    for (final g in groups)
      for (final line in g.take(max(0, g.length - 1))) line.length,
  ];
  if (lengths.length < 2) return null;
  final longest = lengths.reduce(max);
  // One shorter means the cut fell on a space, which the PDF does not keep.
  return lengths.every((l) => l >= longest - 1) ? longest : null;
}

String _joinCut(List<String> lines, int cut) {
  var text = lines.isEmpty ? '' : lines.first;
  for (var i = 1; i < lines.length; i++) {
    text = lines[i - 1].length == cut
        ? '$text${lines[i]}'
        : joinWrapped(text, lines[i]);
  }
  return text;
}

/// Decides which text lines belong to which row. A wrapped description is
/// either centred on its date or starts level with it, so both are tried and
/// the better overall fit is used.
List<List<String>> _assign(List<double> anchors, List<double> middles,
    List<_TextLine> lines, double size) {
  final centred = _fit(middles, lines, size, centred: true);
  final top = _fit(anchors, lines, size, centred: false);
  return centred.$1 <= top.$1 ? centred.$2 : top.$2;
}

(double, List<List<String>>) _fit(
    List<double> anchors, List<_TextLine> lines, double size,
    {required bool centred}) {
  const maxLines = 8, skipCost = 1.5, emptyCost = 1.0;
  final n = anchors.length, m = lines.length;
  final cost =
      List.generate(n + 1, (_) => List.filled(m + 1, double.infinity));
  // -1 means the line was left out; otherwise the lines taken by the row.
  final taken = List.generate(n + 1, (_) => List.filled(m + 1, -1));
  cost[0][0] = 0;
  for (var i = 0; i <= n; i++) {
    for (var j = 0; j <= m; j++) {
      if (j > 0 && cost[i][j - 1] + skipCost < cost[i][j]) {
        cost[i][j] = cost[i][j - 1] + skipCost;
        taken[i][j] = -1;
      }
      if (i == 0) continue;
      for (var k = 0; k <= maxLines && k <= j; k++) {
        // Lines of one description are close together.
        if (k > 1 && lines[j - k + 1].y - lines[j - k].y > size * 3.2) break;
        var step = emptyCost;
        if (k > 0) {
          final first = lines[j - k].y;
          final at = centred ? (first + lines[j - 1].y) / 2 : first;
          step = (at - anchors[i - 1]).abs() / size;
        }
        final total = cost[i - 1][j - k] + step;
        if (total < cost[i][j]) {
          cost[i][j] = total;
          taken[i][j] = k;
        }
      }
    }
  }
  final groups = List.generate(n, (_) => <String>[]);
  var i = n, j = m;
  while (i > 0 || j > 0) {
    final k = taken[i][j];
    if (k < 0) {
      j--;
    } else {
      groups[i - 1].addAll([for (final l in lines.sublist(j - k, j)) l.text]);
      i--;
      j -= k;
    }
  }
  return (cost[n][m], groups);
}

/// Joins wrapped text. UPI IDs and long numbers must be put back together
/// without a space, or they would not be recognised and masked.
String joinWrapped(String before, String next) {
  if (before.isEmpty) return next;
  final last = before.split(RegExp(r'[\s/]')).last;
  final first = next.split(RegExp(r'[\s/]')).first;
  final together = RegExp(r'[/@\-_.:]$').hasMatch(before) ||
      RegExp(r'^[/@\-_.:]').hasMatch(next) ||
      (RegExp(r'\d$').hasMatch(before) && RegExp(r'^\d').hasMatch(next)) ||
      last.contains('@') ||
      first.contains('@');
  return together ? '$before$next' : '$before $next';
}
