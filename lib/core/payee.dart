/// A short, readable title for a payment, taken from the masked bank text.
/// The full text stays available in the payment's details.
String payeeName(String description) {
  final app = RegExp(
          r'^(?:Paid to|Received from|Payment to|Transfer to|Transfer from)\s+(.+?)(?:\s+UTR No.*)?$',
          caseSensitive: false)
      .firstMatch(description);
  if (app != null) return _tidy(app[1]!);

  final text = description
      .replaceFirst(RegExp(r'^(?:TO|BY) TRANSFER[- ]*', caseSensitive: false), '')
      .trim();
  if (!RegExp(r'^(?:UPI|IMPS|NEFT|RTGS)\b', caseSensitive: false).hasMatch(text) ||
      !text.contains(RegExp('[/-]'))) {
    // 'NEFT SALARY ...' reads better without the payment type.
    final plain = text.replaceFirst(
        RegExp(r'^(?:UPI|IMPS|NEFT|RTGS) (?=\S)', caseSensitive: false), '');
    return _tidy(plain.isEmpty ? description : plain);
  }
  for (final part in text.split(RegExp('[/-]')).map((p) => p.trim())) {
    if (part.contains('XXXX') || part.contains('[ID]')) continue;
    if (RegExp('[A-Za-z]').allMatches(part).length < 3) continue;
    if (_codes.contains(part.toUpperCase())) continue;
    return _tidy(part);
  }
  return '${text.split(RegExp('[/ -]')).first.toUpperCase()} payment';
}

/// Whether [payeeName] found only the kind of payment, such as 'UPI payment'.
bool hasNoName(String name) =>
    name.contains('XXXX') ||
    RegExp(r'^(?:UPI|IMPS|NEFT|RTGS) payment$|^(?:Account|Fund) Transfer\b',
            caseSensitive: false)
        .hasMatch(name);

const _codes = {
  // Payment words, some of them cut short by the bank.
  'UPI', 'IMPS', 'NEFT', 'RTGS', 'P2A', 'P2M', 'DEBIT', 'CREDIT', 'PAY', 'PAYM',
  'PAYME', 'PAYMEN', 'PAYMENT', 'PAYMENT FROM PH', 'PAYMENT FROM PHONE', 'COLLECT',
  'GPAY', 'PAYTM', 'BHARATPE', 'PHONEPE',
  // Bank codes.
  'SBIN', 'HDFC', 'ICIC', 'YESB', 'UTIB', 'BARB', 'KKBK', 'PUNB', 'CNRB', 'UBIN',
  'JIOP', 'AIRP', 'IDIB', 'IOBA', 'INDB', 'IDFB', 'FDRL', 'BKID', 'CBIN', 'UCBA',
  'MAHB', 'PYTM', 'RATN', 'AUBL', 'NESF', 'APGV', 'TGBX', 'SURY',
};

/// Bank text is often in capitals, which is hard to read in a list.
String _tidy(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean != clean.toUpperCase()) return clean;
  return clean
      .split(' ')
      .map((w) => w.length > 3 && RegExp(r'^[A-Z]+$').hasMatch(w)
          ? w[0] + w.substring(1).toLowerCase()
          : w)
      .join(' ');
}
