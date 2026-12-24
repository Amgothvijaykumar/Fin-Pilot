/// Hides UPI/e-mail IDs and long numbers (accounts, phones, references).
/// People's names are NOT detected; that needs a later model-based step.
String maskPii(String text) => text
    .replaceAll(RegExp(r'[A-Za-z0-9._]+@[A-Za-z0-9.]+'), '[ID]')
    .replaceAllMapped(RegExp(r'\d{9,}'), (m) {
      final digits = m[0]!;
      return 'XXXX${digits.substring(digits.length - 4)}';
    })
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
