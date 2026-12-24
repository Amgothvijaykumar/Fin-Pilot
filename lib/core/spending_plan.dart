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

enum PurchaseAnswer {
  /// The whole emergency fund is still there after paying.
  yes,

  /// At least a month of spending is left, but less than the emergency fund.
  usesReserve,

  /// Less than a month of spending is left.
  leavesLittle,

  /// The price is more than the money the user has.
  notEnough,
}

/// The answer to "Can I afford it?", with the figures behind it. Paying for the item and
/// building an emergency fund are separate questions, so they have separate figures.
class PurchaseCheck {
  const PurchaseCheck(this.usual, {required this.pricePaise, required this.balancePaise});

  final UsualMonth usual;
  final int pricePaise, balancePaise;

  /// How many months of usual spending the emergency fund should cover.
  static const reserveMonths = 3;

  PurchaseAnswer get answer => switch (leftPaise) {
        < 0 => PurchaseAnswer.notEnough,
        final left when left >= reservePaise => PurchaseAnswer.yes,
        final left when left >= usual.spentPaise => PurchaseAnswer.usesReserve,
        _ => PurchaseAnswer.leavesLittle,
      };

  /// What is left after paying. Negative if there is not enough.
  int get leftPaise => balancePaise - pricePaise;

  /// Whole days of usual spending that [leftPaise] covers.
  int get daysLeft => leftPaise <= 0 || usual.spentPaise == 0
      ? 0
      : leftPaise * 30 ~/ usual.spentPaise;

  /// What is missing for the item alone.
  int get shortPaise => math.max(0, -leftPaise);

  int get reservePaise => usual.spentPaise * reserveMonths;

  /// What is missing in the emergency fund, without buying the item.
  int get reserveShortPaise => math.max(0, reservePaise - balancePaise);

  /// The most that can be spent now without touching the emergency fund.
  int get canSpendPaise => math.max(0, balancePaise - reservePaise);

  /// What a quarter less of the largest want would free each month, if any.
  (String, int)? get cut {
    final top = usual.topWants.firstOrNull;
    return top == null || top.value < 400 ? null : (top.key, top.value ~/ 4);
  }

  /// Months to save [paise], also with [cut] if asked. Null if nothing is left to save.
  int? monthsFor(int paise, {bool withCut = false}) {
    final saving = usual.leftPaise + (withCut ? cut?.$2 ?? 0 : 0);
    return saving <= 0 ? null : (paise + saving - 1) ~/ saving;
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
