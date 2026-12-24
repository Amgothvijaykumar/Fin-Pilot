import 'dart:math' as math;

import 'gov_rules.dart';

/// Finds the rules that best match a question, best first (BM25 ranking). Words
/// in the title count more, and rare words count more than common ones.
List<GovRule> findRules(String question, List<GovRule> rules, {int limit = 3}) {
  final asked = _terms(question).toSet();
  if (asked.isEmpty || rules.isEmpty) return const [];
  final docs = [
    for (final r in rules)
      _terms('${r.title} ${r.title} ${r.words} ${r.words} ${r.text}').toList(),
  ];
  final average = docs.fold(0, (sum, d) => sum + d.length) / docs.length;
  final scored = <(double, GovRule)>[];
  for (final (i, doc) in docs.indexed) {
    var score = 0.0;
    for (final term in asked) {
      final count = doc.where((t) => t == term).length;
      if (count == 0) continue;
      final found = docs.where((d) => d.contains(term)).length;
      final rarity = math.log(1 + (docs.length - found + 0.5) / (found + 0.5));
      score += rarity * count * 2.2 / (count + 1.2 * (0.25 + 0.75 * doc.length / average));
    }
    if (score > 0) scored.add((score, rules[i]));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  // Leaves out rules that only share a passing word with the question.
  return [
    for (final (score, rule) in scored.take(limit))
      if (score >= scored.first.$1 * 0.45) rule,
  ];
}

Iterable<String> _terms(String text) => text
    .toLowerCase()
    .split(RegExp('[^a-z0-9]+'))
    .where((w) => w.length > 1 && !_common.contains(w))
    .map((w) => w.length > 3 && w.endsWith('s') && !w.endsWith('ss')
        ? w.substring(0, w.length - 1)
        : w);

const _common = {
  'the', 'an', 'is', 'are', 'was', 'and', 'or', 'of', 'to', 'in', 'on', 'for', 'from',
  'my', 'me', 'you', 'your', 'it', 'its', 'if', 'that', 'this', 'with', 'what', 'which',
  'how', 'much', 'many', 'can', 'do', 'does', 'did', 'be', 'by', 'at', 'as', 'any', 'have',
  'has', 'will', 'not', 'no', 'about', 'there', 'when', 'who', 'why', 'should', 'get', 'got',
  'up', 'out', 'so', 'than', 'then', 'tell', 'rule', 'rules', 'government', 'india', 'now',
  'year', 'month', 'day', 'people', 'finpilot', 'want', 'need', 'afford', 'am', 'we',
  // 'MacBook Air' is not an air conditioner, which 'ac' and 'conditioner' find.
  'air',
};
