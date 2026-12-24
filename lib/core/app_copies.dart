import 'banks.dart';
import 'transfers.dart';
import 'txn.dart';

/// PhonePe lists payments made from a bank account, so the same payment is
/// also in that bank's statement. Leaves out the PhonePe copy when both are
/// present: same amount and direction, at most a day apart, and the same last
/// four digits of the UPI reference. Nothing is deleted.
List<Txn> withoutAppCopies(List<Txn> txns) {
  final fromBanks = <(int, bool), List<Txn>>{};
  for (final t in txns) {
    if (!paymentApps.contains(t.bank)) {
      fromBanks.putIfAbsent((t.amountPaise, t.isCredit), () => []).add(t);
    }
  }
  final matched = <String>{};
  return [
    for (final t in txns)
      if (!paymentApps.contains(t.bank) ||
          !_hasCopy(t, fromBanks[(t.amountPaise, t.isCredit)] ?? const [], matched))
        t,
  ];
}

bool _hasCopy(Txn t, List<Txn> candidates, Set<String> matched) {
  final numbers = maskedNumbers(t);
  for (final c in candidates) {
    if (daysApart(t.date, c.date) <= 1 &&
        !matched.contains(c.key) &&
        numbers.intersection(maskedNumbers(c)).isNotEmpty) {
      return matched.add(c.key);
    }
  }
  return false;
}
