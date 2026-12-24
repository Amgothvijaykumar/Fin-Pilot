import 'dart:convert';

import 'gov_rules.dart';
import 'policy_readers.dart';

/// The things that are checked, in the order they are shown.
enum PolicyCheck {
  repo('RBI repo rate'),
  savings('Government savings rates'),
  pages('Deposit cover, insurance, pension and advice pages'),
  news('New documents from RBI'),
  book("FinPilot's rules file");

  const PolicyCheck(this.label);
  final String label;
}

/// What the app has read by itself. It is public information only.
class PolicyState {
  /// The newest downloaded rules file.
  String? bookFile;
  double? repo;
  SavingsRates? savings;

  /// Pages that did not say what a rule needs, and how many checks in a row.
  Map<String, int> misses = {};
  List<RbiNews> news = [];

  /// The sites that could not be read on the last try.
  Map<PolicyCheck, String> unread = {};

  /// When each check was last tried, and when it last worked.
  Map<PolicyCheck, DateTime> tried = {}, worked = {};

  bool failed(PolicyCheck c) =>
      tried[c] != null && (worked[c] == null || worked[c]!.isBefore(tried[c]!));

  /// The rules with what was read put in.
  RuleBook apply(RuleBook book) => book.map((rule) => switch (rule.live) {
        'repo' => _repo(rule),
        'savings' => _savings(rule),
        // One bad answer from a site is not enough to doubt a rule.
        _ => rule.copyWith(
            mayHaveChanged: rule.watch.any((w) => (misses[w.url] ?? 0) >= 2)),
      });

  GovRule _repo(GovRule rule) {
    final rate = repo, on = worked[PolicyCheck.repo], was = rule.value;
    if (rate == null || on == null || was == null || on.isBefore(rule.checked)) return rule;
    final isSame = rate == was;
    if (isSame && (rule.until == null || !on.isAfter(rule.until!))) {
      return rule.copyWith(checked: on, readByApp: true);
    }
    return rule.copyWith(
        title: "RBI's main rate is ${_percent(rate)}",
        text: isSame
            ? 'The repo rate has not changed since the last update. Ask for the current '
                'rate before borrowing.'
            : 'The repo rate was ${_percent(was)} and is now ${_percent(rate)}. '
                'Floating-rate loans can become ${rate > was ? 'costlier' : 'cheaper'}, so '
                'ask for the current rate before borrowing.',
        checked: on,
        until: () => null,
        readByApp: true);
  }

  GovRule _savings(GovRule rule) {
    final read = savings, on = worked[PolicyCheck.savings];
    if (read == null || on == null || on.isBefore(rule.checked)) return rule;
    if (rule.until != null && read.until.isBefore(rule.until!)) return rule;
    final parts = [
      for (final MapEntry(:key, :value) in read.rates.entries) '$key ${_percent(value)}',
    ];
    return rule.copyWith(
        title: 'Government savings rates until ${_months[read.until.month - 1]} '
            '${read.until.year}',
        text: '${parts.take(parts.length - 1).join(', ')} and ${parts.last}, for each year. '
            'Rates are set every three months.',
        checked: on,
        until: () => read.until,
        readByApp: true);
  }

  static String _percent(double v) =>
      '${v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%';

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', //
    'September', 'October', 'November', 'December',
  ];

  String toJson() => jsonEncode({
        'book': bookFile,
        'repo': repo,
        if (savings case final s?)
          'savings': {'until': s.until.toIso8601String(), 'rates': s.rates},
        'misses': misses,
        'news': [
          for (final n in news)
            {'title': n.title, 'url': n.url, 'date': n.date.toIso8601String()},
        ],
        'unread': {for (final e in unread.entries) e.key.name: e.value},
        'tried': {for (final e in tried.entries) e.key.name: e.value.toIso8601String()},
        'worked': {for (final e in worked.entries) e.key.name: e.value.toIso8601String()},
      });

  /// Reads what was saved. Anything unreadable is started again.
  static PolicyState parse(String? source) {
    if (source == null) return PolicyState();
    try {
      final d = jsonDecode(source) as Map<String, Object?>;
      Map<PolicyCheck, DateTime> dates(String name) => {
            for (final e in (d[name]! as Map<String, Object?>).entries)
              PolicyCheck.values.byName(e.key): DateTime.parse(e.value! as String),
          };
      final savings = d['savings'] as Map<String, Object?>?;
      return PolicyState()
        ..bookFile = d['book'] as String?
        ..repo = (d['repo'] as num?)?.toDouble()
        ..savings = savings == null
            ? null
            : (
                until: DateTime.parse(savings['until']! as String),
                rates: {
                  for (final e in (savings['rates']! as Map<String, Object?>).entries)
                    e.key: (e.value! as num).toDouble(),
                },
              )
        ..misses = (d['misses']! as Map<String, Object?>).cast<String, int>()
        ..news = [
          for (final n in (d['news']! as List<Object?>).cast<Map<String, Object?>>())
            (
              title: n['title']! as String,
              url: n['url']! as String,
              date: DateTime.parse(n['date']! as String),
            ),
        ]
        ..unread = {
          for (final e in ((d['unread'] ?? const <String, Object?>{}) as Map<String, Object?>)
              .entries)
            PolicyCheck.values.byName(e.key): e.value! as String,
        }
        ..tried = dates('tried')
        ..worked = dates('worked');
    } catch (_) {
      return PolicyState();
    }
  }
}
