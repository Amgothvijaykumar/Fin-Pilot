import 'categorizer.dart';
import 'txn.dart';

/// Money that left one of the user's banks and may have arrived in another.
class PossibleTransfer {
  const PossibleTransfer(this.debit, this.credit, this.sameReference);
  final Txn debit;
  final Txn credit;

  /// Both banks show a number with the same last four digits, such as the UPI
  /// reference. This makes a transfer much more likely.
  final bool sameReference;

  String get key => '${debit.key}>>${credit.key}';
}

/// Pairs equal amounts between different banks, at most [maxDays] apart. Each
/// payment is used once. These are suggestions: the user confirms each one.
List<PossibleTransfer> findTransfers(Iterable<Txn> txns,
    {Set<String> rejected = const {}, int maxDays = 2}) {
  final credits = <int, List<Txn>>{};
  final debits = <Txn>[];
  for (final t in txns) {
    if (t.bank.isEmpty || t.category == selfTransfer) continue;
    t.isCredit
        ? credits.putIfAbsent(t.amountPaise, () => []).add(t)
        : debits.add(t);
  }

  final candidates = <(int, PossibleTransfer)>[];
  for (final debit in debits) {
    final numbers = maskedNumbers(debit);
    for (final credit in credits[debit.amountPaise] ?? const <Txn>[]) {
      if (credit.bank == debit.bank) continue;
      final days = daysApart(debit.date, credit.date);
      if (days > maxDays) continue;
      final pair = PossibleTransfer(
          debit, credit, numbers.intersection(maskedNumbers(credit)).isNotEmpty);
      if (!rejected.contains(pair.key)) {
        candidates.add((pair.sameReference ? days : days + 100, pair));
      }
    }
  }
  candidates.sort((a, b) => a.$1.compareTo(b.$1));

  final used = <String>{};
  final result = <PossibleTransfer>[];
  for (final (_, pair) in candidates) {
    if (used.contains(pair.debit.key) || used.contains(pair.credit.key)) continue;
    used.addAll([pair.debit.key, pair.credit.key]);
    result.add(pair);
  }
  return result..sort((a, b) => b.debit.date.compareTo(a.debit.date));
}

/// The last four digits of every hidden number in a description.
Set<String> maskedNumbers(Txn t) => {
      for (final m in RegExp(r'XXXX(\d{4})').allMatches(t.description)) m[1]!,
    };

int daysApart(DateTime a, DateTime b) => DateTime.utc(a.year, a.month, a.day)
    .difference(DateTime.utc(b.year, b.month, b.day))
    .inDays
    .abs();
