import 'dart:math' as math;

import 'analytics.dart';
import 'txn.dart';

/// Spending that is hard to avoid.
const needCategories = {
  'Groceries', 'Bills', 'Rent', 'Healthcare', 'Education', 'Loans & EMI', 'Transport',
};

/// Spending that is easiest to change.
const wantCategories = {'Food', 'Shopping', 'Entertainment'};

/// The user's usual month, worked out from whole months where possible.
class UsualMonth {
  const UsualMonth({
    required this.months,
    required this.isPartial,
    required this.incomePaise,
    required this.byCategory,
  });

  /// The months used, newest first.
  final List<String> months;

  /// True if there was no whole month, so the figures are too low.
  final bool isPartial;
  final int incomePaise;

  /// Average spending per category, largest first.
  final Map<String, int> byCategory;

  int get needsPaise => _sum(needCategories.contains);
  int get wantsPaise => _sum(wantCategories.contains);

  /// People, cash and payments without a category: they could be either.
  int get otherPaise => spentPaise - needsPaise - wantsPaise;
  int get spentPaise => _sum((_) => true);
  int get leftPaise => incomePaise - spentPaise;

  /// What can go on wants after needs, other payments and [savePercent] of income.
  /// Negative if there is not enough even without any wants.
  int wantsLimitPaise(int savePercent) =>
      incomePaise - needsPaise - otherPaise - savePaise(savePercent);

  int savePaise(int percent) => incomePaise * percent ~/ 100;

  /// The wants with the most spending, largest first.
  List<MapEntry<String, int>> get topWants => [
        for (final e in byCategory.entries)
          if (wantCategories.contains(e.key)) e,
      ];

  int _sum(bool Function(String) test) => byCategory.entries
      .where((e) => test(e.key))
      .fold(0, (sum, e) => sum + e.value);
}

/// Null if there are no payments.
UsualMonth? usualMonth(List<Txn> txns) {
  final all = monthsOf(txns);
  if (all.isEmpty) return null;
  final first = txns.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
  final last = txns.map((t) => t.date).reduce((a, b) => a.isAfter(b) ? a : b);
  // Statements often start or stop in the middle of a month.
  final startsLate = first.day > 5;
  final endsEarly = last.day < DateTime(last.year, last.month + 1, 0).day - 4;
  final whole = [
    for (final m in all)
      if (!(startsLate && m == monthKey(first)) && !(endsEarly && m == monthKey(last)))
        m,
  ];
  final used = whole.isEmpty ? all : whole;
  final total = summarise(txns.where((t) => used.contains(monthKey(t.date))));
  return UsualMonth(
      months: used,
      isPartial: whole.isEmpty,
      incomePaise: total.incomePaise ~/ used.length,
      byCategory: {
        for (final e in total.byCategory.entries) e.key: e.value ~/ used.length,
      });
}

/// The answer to "Can I afford it?", with the figures behind it.
class PurchaseCheck {
  PurchaseCheck(this.usual, {required this.pricePaise, required this.balancePaise})
      : result = checkAffordability(
            pricePaise: pricePaise,
            balancePaise: balancePaise,
            monthlyIncomePaise: usual.incomePaise,
            monthlyExpensePaise: usual.spentPaise);

  final UsualMonth usual;
  final int pricePaise, balancePaise;
  final AffordabilityResult result;

  int get reservePaise => result.reservePaise;

  /// The most that can be spent now without touching the reserve.
  int get canSpendPaise => math.max(0, balancePaise - reservePaise);
  int get shortPaise => math.max(0, pricePaise - (balancePaise - reservePaise));

  /// What a quarter less of the largest want would free each month, if any.
  (String, int)? get cut {
    final top = usual.topWants.firstOrNull;
    return top == null || top.value < 400 ? null : (top.key, top.value ~/ 4);
  }

  /// Months to wait with that cut, or null if it is still not enough.
  int? get monthsWithCut {
    final saving = usual.leftPaise + (cut?.$2 ?? 0);
    return saving <= 0 ? null : (shortPaise + saving - 1) ~/ saving;
  }
}

/// The latest balance in the statements, added over banks, and its oldest date.
/// Null unless every bank with balances has one clear last payment.
(int, DateTime)? latestBalance(Iterable<Txn> txns) {
  final banks = <String, List<Txn>>{};
  for (final t in txns) {
    if (t.balancePaise != null) banks.putIfAbsent(t.bank, () => []).add(t);
  }
  if (banks.isEmpty) return null;
  var total = 0;
  DateTime? oldest;
  for (final list in banks.values) {
    final day = list.map((t) => t.date).reduce((a, b) => a.isAfter(b) ? a : b);
    final sameDay = [for (final t in list) if (t.date == day) t];
    // The last payment of the day is the one that no other payment follows.
    final before = {for (final t in sameDay) t.balancePaise! - _signed(t)};
    final ends = [
      for (final t in sameDay)
        if (sameDay.length == 1 || !before.contains(t.balancePaise)) t,
    ];
    if (ends.length != 1) return null;
    total += ends.single.balancePaise!;
    if (oldest == null || day.isBefore(oldest)) oldest = day;
  }
  return (total, oldest!);
}

int _signed(Txn t) => t.isCredit ? t.amountPaise : -t.amountPaise;

/// How many times the usual payment in its category this one is.
double timesUsual(Txn txn, Iterable<Txn> all) {
  final amounts = [
    for (final t in all)
      if (!t.isCredit && t.category == txn.category) t.amountPaise,
  ]..sort();
  if (amounts.isEmpty) return 1;
  final mid = amounts.length ~/ 2;
  final usual =
      amounts.length.isOdd ? amounts[mid] : (amounts[mid - 1] + amounts[mid]) / 2;
  return usual == 0 ? 1 : txn.amountPaise / usual;
}
