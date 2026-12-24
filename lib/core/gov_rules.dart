import 'dart:convert';

import 'rule_search.dart' as search;

/// One official rule or fact, in our own words, with where it came from.
class GovRule {
  const GovRule(
      {required this.title,
      required this.text,
      required this.words,
      required this.source,
      required this.url,
      required this.checked,
      this.until,
      this.live,
      this.value,
      this.watch = const [],
      this.readByApp = false,
      this.mayHaveChanged = false});
  final String title, text, source, url;

  /// Other words people use when asking about this.
  final String words;

  /// When the rule was last compared with its source.
  final DateTime checked;

  /// The last day this is known to hold, such as the end of a rate period.
  final DateTime? until;

  /// 'repo' or 'savings' if the app reads the figures itself, and the repo rate that
  /// [text] is about.
  final String? live;
  final double? value;

  /// Pages that are kept current, and what they must say for this rule to hold.
  final List<PageWatch> watch;

  /// True if the app, not a person, read this from the source on [checked].
  final bool readByApp;

  /// True if a page in [watch] no longer says what it should.
  final bool mayHaveChanged;

  GovRule copyWith(
          {String? title,
          String? text,
          DateTime? checked,
          DateTime? Function()? until,
          bool? readByApp,
          bool? mayHaveChanged}) =>
      GovRule(
          title: title ?? this.title,
          text: text ?? this.text,
          words: words,
          source: source,
          url: url,
          checked: checked ?? this.checked,
          until: until == null ? this.until : until(),
          live: live,
          value: value,
          watch: watch,
          readByApp: readByApp ?? this.readByApp,
          mayHaveChanged: mayHaveChanged ?? this.mayHaveChanged);

  /// True if the rule should be checked again at its source.
  bool isOld(DateTime now) => mayHaveChanged || !now.isBefore(until == null
      ? checked.add(const Duration(days: 120))
      : until!.add(const Duration(days: 1)));
}

class PageWatch {
  const PageWatch(this.url, this.has);
  final String url;
  final List<String> has;
}

/// The rules in `rules/gov_rules.json`. The app contains one copy, and can download a
/// newer one.
class RuleBook {
  const RuleBook._(this.version, this.checked, this.rules);

  static final empty = RuleBook._(0, DateTime(2026), const []);

  /// Goes up with every change to the file.
  final int version;
  final DateTime checked;
  final List<GovRule> rules;

  /// The rules that best match a question, best first.
  List<GovRule> find(String question, {int limit = 3}) =>
      search.findRules(question, rules, limit: limit);

  /// The same book with some rules replaced.
  RuleBook map(GovRule Function(GovRule) change) =>
      RuleBook._(version, checked, [for (final r in rules) change(r)]);

  /// Reads the file, or throws a [FormatException]. A download is refused as a whole if
  /// any part of it is wrong, so a damaged or changed file cannot be shown.
  static RuleBook parse(String source) {
    final Object? data = jsonDecode(source);
    if (data is! Map<String, Object?> || data['format'] != 1) {
      throw const FormatException('Not a rules file for this version of the app');
    }
    final version = data['version'], list = data['rules'];
    if (source.length > 200000 || version is! int || version < 1 || list is! List || list.isEmpty || list.length > 200) {
      throw const FormatException('The rules file is incomplete');
    }
    final checked = _date(data['checked']);
    return RuleBook._(version, checked, [
      for (final Object? r in list)
        if (r is Map<String, Object?>)
          GovRule(
              title: _text(r['title'], 120),
              text: _text(r['text'], 600),
              words: _text(r['words'], 300),
              source: _text(r['source'], 100),
              url: _officialUrl(r['url']),
              checked: checked,
              until: r['until'] == null ? null : _date(r['until']),
              live: r['live'] == null ? null : _text(r['live'], 20),
              value: r['value'] == null ? null : _number(r['value']),
              watch: _watch(r['watch']))
        else
          throw const FormatException('A rule is not readable'),
    ]);
  }

  static String _text(Object? value, int most) {
    if (value is! String || value.trim().isEmpty || value.length > most) {
      throw const FormatException('A rule has a missing or very long text');
    }
    return value;
  }

  static double _number(Object? value) => value is num
      ? value.toDouble()
      : throw const FormatException('A number is not readable');

  static List<PageWatch> _watch(Object? value) {
    if (value == null) return const [];
    if (value is! List || value.length > 5) {
      throw const FormatException('A watched page is not readable');
    }
    return [
      for (final Object? w in value)
        if (w case {'url': final Object? url, 'has': final List<Object?> has}
            when has.isNotEmpty)
          PageWatch(_officialUrl(url), [for (final h in has) _text(h, 80)])
        else
          throw const FormatException('A watched page is not readable'),
    ];
  }

  static DateTime _date(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(value)) {
      throw const FormatException('A date is not readable');
    }
    return DateTime.parse(value);
  }

  /// Only official sites, so a changed file cannot send the user somewhere else.
  static String _officialUrl(Object? value) => value is String && isOfficialUrl(value)
      ? value
      : throw const FormatException('A source is not an official site');

  static bool isOfficialUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
    return uri.host.endsWith('.gov.in') ||
        _otherHosts.any((h) => uri.host == h || uri.host.endsWith('.$h'));
  }

  /// Anyone can register a '.org.in' name, so these are listed one by one.
  static const _otherHosts = ['rbi.org.in', 'npci.org.in', 'ncfe.org.in', 'dicgc.org.in'];
}
