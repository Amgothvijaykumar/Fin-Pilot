import 'dart:math' as math;

import 'categorizer.dart';
import 'txn.dart';

class Summary {
  const Summary(this.incomePaise, this.expensePaise, this.byCategory);
  final int incomePaise;
  final int expensePaise;

  /// Spending per category, largest first.
  final Map<String, int> byCategory;
  int get savingsPaise => incomePaise - expensePaise;
}

/// Totals for one month ('2026-11') or everything. Self transfers are ignored.
Summary summarise(Iterable<Txn> txns, {String? month}) {
  var income = 0;
  var expense = 0;
  final totals = <String, int>{};
  for (final t in txns) {
    if (t.category == selfTransfer) continue;
    if (month != null && monthKey(t.date) != month) continue;
    if (t.isCredit) {
      income += t.amountPaise;
    } else {
      expense += t.amountPaise;
      totals[t.category] = (totals[t.category] ?? 0) + t.amountPaise;
    }
  }
  final sorted = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return Summary(income, expense, Map.fromEntries(sorted));
}

/// Months that contain transactions, newest first.
List<String> monthsOf(Iterable<Txn> txns) =>
    txns.map((t) => monthKey(t.date)).toSet().toList()
      ..sort((a, b) => b.compareTo(a));

/// Debits far above the usual amount in their category (median/MAD test).
/// Needs five or more debits in a category. Unusual does not mean fraud.
List<Txn> findUnusual(Iterable<Txn> txns) {
  final groups = <String, List<Txn>>{};
  for (final t in txns) {
    // Payments to people vary too much to call one unusual.
    if (t.isCredit ||
        const {selfTransfer, uncategorised, people}.contains(t.category)) {
      continue;
    }
    groups.putIfAbsent(t.category, () => []).add(t);
  }
  final unusual = <Txn>[];
  for (final group in groups.values) {
    if (group.length < 5) continue;
    final median = _median(group.map((t) => t.amountPaise.toDouble()));
    final mad = _median(group.map((t) => (t.amountPaise - median).abs()));
    for (final t in group) {
      final isUnusual = mad == 0
          ? t.amountPaise > 3 * median
          : t.amountPaise > 2 * median &&
              0.6745 * (t.amountPaise - median) / mad > 3.5;
      if (isUnusual) unusual.add(t);
    }
  }
  return unusual..sort((a, b) => b.date.compareTo(a.date));
}

double _median(Iterable<double> values) {
  final v = values.toList()..sort();
  final mid = v.length ~/ 2;
  return v.length.isOdd ? v[mid] : (v[mid - 1] + v[mid]) / 2;
}

/// Monthly instalment for a reducing-balance loan.
int emiPaise(int principalPaise, double annualRatePercent, int months) {
  if (principalPaise < 0 || annualRatePercent < 0 || months <= 0) {
    throw ArgumentError('Principal and rate must be >= 0 and months > 0');
  }
  final r = annualRatePercent / 1200;
  if (r == 0) return (principalPaise / months).round();
  final growth = math.pow(1 + r, months);
  return (principalPaise * r * growth / (growth - 1)).round();
}

enum Affordability { withinSavings, saveFirst, notOnCurrentPattern }

class AffordabilityResult {
  const AffordabilityResult(this.outcome, this.reservePaise, this.monthsToSave);
  final Affordability outcome;
  final int reservePaise;
  final int monthsToSave;
}

/// Can [pricePaise] be paid while still keeping an emergency reserve?
AffordabilityResult checkAffordability({
  required int pricePaise,
  required int balancePaise,
  required int monthlyIncomePaise,
  required int monthlyExpensePaise,
  int reserveMonths = 3,
}) {
  if (pricePaise <= 0) throw ArgumentError('Price must be more than zero');
  final reserve = monthlyExpensePaise * reserveMonths;
  final shortfall = pricePaise + reserve - balancePaise;
  if (shortfall <= 0) {
    return AffordabilityResult(Affordability.withinSavings, reserve, 0);
  }
  final saving = monthlyIncomePaise - monthlyExpensePaise;
  if (saving <= 0) {
    return AffordabilityResult(Affordability.notOnCurrentPattern, reserve, 0);
  }
  return AffordabilityResult(
      Affordability.saveFirst, reserve, (shortfall + saving - 1) ~/ saving);
}
