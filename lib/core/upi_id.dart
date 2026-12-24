/// The UPI ID in raw bank text, in small letters, or '' if there is none.
/// It identifies someone, so it must never be saved or shown.
String upiId(String raw) {
  // Bank of Baroda: UPI/reference/time/UPI/ID/note. The bank may cut a long ID
  // short, always at the same place, and it can wrap onto a new line.
  final field = RegExp(r'^UPI/\s*\d+\s*/[\d:\s]+/\s*UPI\s*/([^/]+)', caseSensitive: false)
      .firstMatch(raw.trim());
  final id = (field?[1] ?? RegExp(r'[A-Za-z0-9._-]+@[A-Za-z0-9.]+').stringMatch(raw) ?? '')
      .replaceAll(RegExp(r'\s'), '')
      .toLowerCase();
  // Short pieces, or words without '@' or digits, are notes and not IDs.
  return id.length >= 8 && id.contains(RegExp(r'[@\d]')) ? id : '';
}

enum UpiOwner { shop, person, unknown }

/// Who a UPI ID belongs to, judging by how payment companies make them.
///
/// Shops get IDs made by the company behind their QR code, such as 'paytmqr...'
/// or 'q123456789@ybl'. People mostly use a phone number or their own name with
/// the handle of a payment app. A small shop can use a personal ID too.
UpiOwner upiOwner(String id) {
  if (id.isEmpty) return UpiOwner.unknown;
  final parts = id.split('@');
  final name = parts.first;
  final handle = parts.length > 1 ? parts[1] : null;
  if (_shopStart.hasMatch(name) ||
      _shopPart.hasMatch(name) ||
      (handle != null && _shopHandle.hasMatch(handle))) {
    return UpiOwner.shop;
  }
  if (RegExp(r'^[6-9]\d{9}(?:-\d+)?$').hasMatch(name)) return UpiOwner.person;
  if (!RegExp(r'^[a-z.]{3,}[\d.-]*$').hasMatch(name)) return UpiOwner.unknown;
  // The handle may be cut short, so a piece of one is enough.
  return handle == null || _appHandles.any((h) => h.startsWith(handle))
      ? UpiOwner.person
      : UpiOwner.unknown;
}

final _shopStart = RegExp(r'^(?:paytmqr|paytm[.-]|bharatpe|q\d{6,}|gpay-|ombk|mab\.|'
    r'vyapar|pinelabs|euronet|getepay|mswipe|ezetap|worldline|billdesk|ccavenue|'
    r'cashfree|razorpay|phonepe|eazypay|sbiepay|juspay)');
final _shopPart = RegExp(r'\.(?:rzp|payu|cf|bdpg)|merchant|shop|store|mart|trader|'
    r'enterprise|hotel|food|pvt|ltd');
final _shopHandle = RegExp(r'^(?:okbiz|razor|payu|rzp|cashfree|fbpe|yesbankltd)');

/// Handles that payment apps give to people.
/// Sources: NPCI's list of UPI apps, and github.com/zee4refer/upi-id-validator.
const _appHandles = [
  'ybl', 'ibl', 'axl', // PhonePe
  'oksbi', 'okaxis', 'okicici', 'okhdfcbank', // Google Pay
  'ptyes', 'ptaxis', 'pthdfc', 'ptsbi', 'paytm', // Paytm
  'apl', 'yapl', 'rapl', // Amazon Pay
  'waicici', 'wahdfcbank', 'waaxis', 'wasbi', // WhatsApp
  'upi', 'kotak811', 'jupiteraxis', 'freecharge',
];
