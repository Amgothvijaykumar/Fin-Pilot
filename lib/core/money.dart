/// Money is held as whole paise (int) so totals never pick up rounding errors.
int? parsePaise(String raw) {
  var s = raw.trim().toUpperCase();
  if (s.isEmpty) return null;
  var negative = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    negative = true;
    s = s.substring(1, s.length - 1);
  }
  s = s
      .replaceAll(RegExp('[−–]'), '-')
      .replaceAll(RegExp(r'₹|INR|RS\.?|,|\s'), '')
      .replaceAllMapped(RegExp(r'\((DR|CR)\)$'), (m) => m[1]!);
  if (s.endsWith('DR')) {
    negative = true;
    s = s.substring(0, s.length - 2);
  } else if (s.endsWith('CR')) {
    s = s.substring(0, s.length - 2);
  }
  final m = RegExp(r'^([+-]?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  if (m.group(1) == '-') negative = true;
  final paise =
      int.parse(m.group(2)!) * 100 + int.parse((m.group(3) ?? '').padRight(2, '0'));
  return negative ? -paise : paise;
}

/// Formats with Indian digit grouping, e.g. 12345678 paise -> ₹1,23,456.78
String formatInr(int paise) {
  final abs = paise.abs();
  final rupees = (abs ~/ 100).toString();
  var grouped = rupees;
  if (rupees.length > 3) {
    final last3 = rupees.substring(rupees.length - 3);
    final head = rupees
        .substring(0, rupees.length - 3)
        .replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},');
    grouped = '$head,$last3';
  }
  final fraction = (abs % 100).toString().padLeft(2, '0');
  return '${paise < 0 ? '-' : ''}₹$grouped.$fraction';
}

/// Whole rupees, for estimates, e.g. 1234567 paise -> ₹12,346
String formatRupees(int paise) {
  final whole = formatInr((paise / 100).round() * 100);
  return whole.substring(0, whole.length - 3);
}
