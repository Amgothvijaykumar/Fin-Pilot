/// Reads figures and titles from official pages. Everything here returns null, or
/// throws a [FormatException], if a page is not laid out as expected: a wrong rate is
/// worse than an old one.
library;

/// The visible text of a page, on one line and in small letters.
String pageText(String html) => _plain(html
        .replaceAll(RegExp(r'<(script|style)\b.*?</\1>', dotAll: true, caseSensitive: false), ' '))
    .toLowerCase();

/// Whether the text has [phrase] as a whole, so '436' is not found in '4,360' or '1436'.
bool pageSays(String text, String phrase) =>
    RegExp('(?<!\\d)(?<!\\d[.,])${RegExp.escape(phrase.toLowerCase())}(?![.,]?\\d)').hasMatch(text);

/// The policy repo rate on the home page of the Reserve Bank of India.
double readRepoRate(String html) {
  final found = RegExp(r'policy repo rate\s*:?\s*(\d{1,2}(?:\.\d{1,2})?)\s*%')
      .allMatches(pageText(html))
      .map((m) => double.parse(m[1]!))
      .toSet();
  if (found.length != 1 || found.single < 1 || found.single > 15) {
    throw const FormatException('The repo rate is not readable');
  }
  return found.single;
}

/// The savings schemes that are shown, with their names in the official table.
const savingsSchemes = {
  'PPF': 'public provident fund',
  'Sukanya Samriddhi': 'sukanya samriddhi',
  'National Savings Certificate': 'national savings certificate',
  'Senior Citizens Savings Scheme': 'senior citizens savings scheme',
  '5-year recurring deposit': '5 year recurring deposit',
  'savings account': 'savings account',
};

/// Yearly rates for one quarter, and its last day.
typedef SavingsRates = ({DateTime until, Map<String, double> rates});

/// The rates for the current quarter, or for the last one that is published.
SavingsRates readSavingsRates(String html, DateTime now) {
  SavingsRates? best;
  for (final table in _all(html, 'table')) {
    final rates = _readTable(table, now);
    if (rates != null && (best == null || rates.until.isAfter(best.until))) best = rates;
  }
  return best ?? (throw const FormatException('The savings rates are not readable'));
}

SavingsRates? _readTable(String table, DateTime now) {
  List<int>? years;
  var quarters = 0;
  final rows = <String, List<double?>>{};
  for (final row in _all(table, 'tr')) {
    final cells = [for (final c in _all(row, 't[dh]')) _plain(c).toLowerCase()];
    if (cells.isEmpty) continue;
    final inRow = [
      for (final c in cells)
        if (RegExp(r'^(20\d\d)\s*-\s*20\d\d$').firstMatch(c) case final m?) int.parse(m[1]!),
    ];
    if (years == null && inRow.isNotEmpty) {
      years = inRow;
      continue;
    }
    final names = cells.where((c) => c.isNotEmpty).toList();
    if (names.isNotEmpty && names.first.startsWith('apr')) {
      const starts = ['apr', 'jul', 'oct', 'jan'];
      for (var i = 0; i < names.length; i++) {
        if (!names[i].startsWith(starts[i % 4])) return null;
      }
      quarters = names.length;
      continue;
    }
    for (final MapEntry(key: name, value: label) in savingsSchemes.entries) {
      if (!cells.first.contains(label)) continue;
      // A cell across several columns would move the ones after it.
      if (RegExp('(col|row)span', caseSensitive: false).hasMatch(row)) return null;
      rows[name] = [
        for (final c in cells.skip(1))
          double.tryParse(RegExp(r'^\d{1,2}(\.\d{1,2})?(?=\s*%?$)').stringMatch(c) ?? ''),
      ];
    }
  }
  if (years == null || quarters != years.length * 4 || rows.length != savingsSchemes.length) {
    return null;
  }
  for (var i = quarters - 1; i >= 0; i--) {
    final start = DateTime(years[i ~/ 4], 4 + 3 * (i % 4));
    if (start.isAfter(now)) continue;
    final rates = {
      for (final name in savingsSchemes.keys)
        if (rows[name]!.elementAtOrNull(i) case final rate?) name: rate,
    };
    if (rates.isEmpty) continue;
    if (rates.length != rows.length || rates.values.any((r) => r < 2 || r > 15)) return null;
    return (until: DateTime(start.year, start.month + 3, 0), rates: rates);
  }
  return null;
}

/// A new document from the Reserve Bank of India. Only its title is known.
typedef RbiNews = ({String title, String url, DateTime date});

final _aboutPeople = RegExp(
    r'\b(loans?|lending|upi|digital payments?|payment systems?|prepaid|cards?|deposits?|'
    r'customers?|kyc|know your customer|frauds?|monetary policy|repo rate|credit information|'
    r'interest rate|ombudsman|unclaimed)\b',
    caseSensitive: false);
final _notForPeople = RegExp(
    r'auction|treasury|money market|reserve money|certificates? of deposit|governance|'
    r'minutes of|money supply|standing deposit|penalty on|survey',
    caseSensitive: false);

/// Titles in an RBI feed that can matter to a bank customer.
List<RbiNews> readRbiFeed(String xml) {
  final items = _all(xml, 'item');
  if (items.isEmpty) throw const FormatException('The feed is not readable');
  final news = <RbiNews>[];
  for (final item in items) {
    final title = _plain(_unwrap(_all(item, 'title').firstOrNull ?? ''));
    final url = _plain(_unwrap(_all(item, 'link').firstOrNull ?? ''));
    final date = _feedDate(_plain(_unwrap(_all(item, 'pubDate').firstOrNull ?? '')));
    final uri = Uri.tryParse(url);
    if (title.isEmpty || date == null || uri == null) continue;
    if (uri.scheme != 'https' || uri.host != 'www.rbi.org.in' || uri.userInfo.isNotEmpty) {
      continue;
    }
    if (!_aboutPeople.hasMatch(title) || _notForPeople.hasMatch(title)) continue;
    news.add((
      title: title.length > 200 ? '${title.substring(0, 199)}…' : title,
      url: url,
      date: date,
    ));
  }
  return news;
}

DateTime? _feedDate(String text) {
  const months = 'janfebmaraprmayjunjulaugsepoctnovdec';
  final m = RegExp(r'(\d{1,2}) ([A-Za-z]{3})[a-z]* (20\d\d)').firstMatch(text);
  if (m == null) return null;
  final at = months.indexOf(m[2]!.toLowerCase());
  return at < 0 || at % 3 != 0
      ? null
      : DateTime(int.parse(m[3]!), at ~/ 3 + 1, int.parse(m[1]!));
}

String _unwrap(String s) => s.replaceAll('<![CDATA[', '').replaceAll(']]>', '');

/// The contents of every [tag], which can be a pattern.
List<String> _all(String html, String tag) => [
      for (final m in RegExp('<($tag)(?:\\s[^>]*)?>(.*?)</\\1>',
              dotAll: true, caseSensitive: false)
          .allMatches(html))
        // Rows keep their cells' attributes, which are needed to see joined cells.
        m[2]!,
    ];

String _plain(String html) => html
    .replaceAll(RegExp('<[^>]*>'), ' ')
    .replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|[a-zA-Z]+);'), (m) {
      final name = m[1]!;
      if (!name.startsWith('#')) return _entities[name] ?? ' ';
      final code = name.startsWith('#x') || name.startsWith('#X')
          ? int.tryParse(name.substring(2), radix: 16)
          : int.tryParse(name.substring(1));
      return code == null || code < 32 || code > 0xFFFF ? ' ' : String.fromCharCode(code);
    })
    .replaceAll(RegExp(r'[\s\u00a0\u200b]+'), ' ')
    .trim();

const _entities = {
  'amp': '&', 'quot': '"', 'apos': "'", 'lt': '<', 'gt': '>', //
  'ndash': '–', 'mdash': '–', 'lsquo': '‘', 'rsquo': '’', 'ldquo': '“', 'rdquo': '”',
};
