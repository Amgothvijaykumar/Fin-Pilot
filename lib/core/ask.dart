import 'analytics.dart';
import 'gov_rules.dart';
import 'money.dart';
import 'payee.dart';
import 'spending_plan.dart';
import 'txn.dart';

/// What to show for a question. The app calculates every figure itself.
class Answer {
  const Answer(this.text,
      {this.rules = const [], this.wantsPrice = false, this.item = '', this.pricePaise});
  final String text;
  final List<GovRule> rules;

  /// True if "Can I afford it?" should be filled in with these.
  final bool wantsPrice;
  final String item;
  final int? pricePaise;
}

/// Answers a question from the payments shown, or from the rules in [book].
/// It looks for known kinds of question, and says so if it finds none.
Answer answer(String question,
    {required List<Txn> shown,
    required List<Txn> all,
    required String period,
    required RuleBook book}) {
  final q = question.toLowerCase().trim();
  bool has(String pattern) => RegExp('\\b(?:$pattern)').hasMatch(q);
  final total = summarise(shown);

  final about = RegExp(r'\b(?:spen[dt]|spending|paid|pay)\b.*?\b(?:on|to|for|at)\s+(.+?)[?.! ]*$')
      .firstMatch(q)?[1]
      ?.replaceAll(RegExp(r'\b(?:my|the|this|last|month|in)\b'), '')
      .trim();
  if (about != null && about.length > 2 && !has('can i|should i')) {
    final found = [
      for (final t in shown)
        if (!t.isCredit &&
            (t.category.toLowerCase().contains(about) ||
                payeeName(t.description).toLowerCase().contains(about)))
          t,
    ];
    if (found.isNotEmpty) {
      final sum = found.fold(0, (s, t) => s + t.amountPaise);
      return Answer('In $period you spent ${formatInr(sum)} on "$about", in '
          '${found.length == 1 ? '1 payment' : '${found.length} payments'}.');
    }
  }

  if (has('afford|buy|purchase')) {
    final item = RegExp(r'\b(?:afford|buy|purchase)\s+(?:to buy\s+)?(?:an?\s+|the\s+|it\b)?'
                r'(.*?)(?:\s+(?:for|of|at|worth)\s+(?:₹|rs\.?|inr)?\s*[\d,.]+.*)?[?.! ]*$',
            caseSensitive: false)
        .firstMatch(question.trim())?[1]
        ?.trim();
    return Answer('',
        wantsPrice: true, item: item ?? '', pricePaise: _price(q));
  }

  if (has(r'tax|gst|repo|loans?\b|emi|insur|scheme|rbi|polic|charge|fees?\b|ppf|pension|'
      r'interest|rate|rules?\b|government|deposit|mdr|emergency')) {
    final rules = book.find(q);
    if (rules.isNotEmpty) {
      return Answer('This is what the official sources say.', rules: rules);
    }
  }

  if (has('how much (?:can|should) i spend|spend(?:ing)? limit|safe to spend|budget')) {
    final usual = usualMonth(all);
    if (usual != null) {
      final limit = usual.wantsLimitPaise(defaultSavePercent);
      return Answer(
          limit <= 0
              ? 'Your usual needs and other payments leave nothing for wants if you save '
                  '$defaultSavePercent%. See your monthly plan below.'
              : 'About ${formatRupees(limit)} a month on wants such as eating out and '
                  'shopping, if you save $defaultSavePercent%. Your monthly plan below '
                  'shows how this is worked out.',
          rules: book.find('budget essentials spending', limit: 1));
    }
  }

  if (has('top|most|biggest|highest|largest|where')) {
    final top = total.byCategory.entries.take(3).toList();
    if (top.isEmpty) return Answer('There is no spending in $period.');
    final share = top.first.value * 100 ~/ total.expensePaise;
    return Answer('In $period you spent the most on ${top.first.key}: '
        '${formatInr(top.first.value)}, or $share% of your spending.'
        '${top.length < 2 ? '' : ' Next: ${[
            for (final e in top.skip(1)) '${e.key} ${formatInr(e.value)}',
          ].join(', ')}.'}');
  }
  if (has('unusual|strange|odd|suspicious')) {
    final keys = findUnusual(all).map((t) => t.key).toSet();
    final found = [for (final t in shown) if (keys.contains(t.key)) t];
    return Answer(found.isEmpty
        ? 'Nothing looks unusually high in $period.'
        : 'Much higher than usual in $period: ${[
            for (final t in found.take(3))
              '${payeeName(t.description)} ${formatInr(t.amountPaise)}',
          ].join(', ')}.');
  }
  if (has('sav(?:e|ed|ing)')) {
    final saved = total.savingsPaise;
    return Answer(saved < 0
        ? 'In $period you spent ${formatInr(-saved)} more than you received.'
        : 'In $period you kept ${formatInr(saved)} of the '
            '${formatInr(total.incomePaise)} you received.');
  }
  if (has('spen[dt]|expense')) {
    return Answer('In $period you spent ${formatInr(total.expensePaise)}.');
  }
  if (has('income|earn|received|money in')) {
    return Answer('In $period you received ${formatInr(total.incomePaise)}.');
  }

  final rules = book.find(q);
  return Answer(
      rules.isEmpty
          ? 'I cannot answer that yet. Ask about your spending, savings, a price you '
              'want to check, or a rule such as loan charges or income tax.'
          : 'I am not sure this is what you meant. These official rules are the closest.',
      rules: rules);
}

/// The share of income to save, until the user moves the slider.
const defaultSavePercent = 20;

/// '₹80,000', '80k' or '1.2 lakh' in a question.
int? _price(String q) {
  final m = RegExp(r'(?:₹|rs\.?|inr)?\s*(\d[\d,]*(?:\.\d+)?)\s*(k|thousand|lakhs?|lacs?)?\b')
      .allMatches(q)
      .where((m) => m[2] != null || m[1]!.replaceAll(',', '').length >= 3)
      .firstOrNull;
  if (m == null) return null;
  final n = double.tryParse(m[1]!.replaceAll(',', ''));
  if (n == null) return null;
  final times = switch (m[2]?[0]) { 'k' || 't' => 1000, 'l' => 100000, _ => 1 };
  return (n * times * 100).round();
}
