import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'upi_id.dart';

/// Turns the UPI ID in raw bank text into a code that is the same every time,
/// so repeat payees can be recognised without saving the ID. Returns '' if there
/// is no ID.
///
/// The code needs [secret], which never leaves the phone. A plain hash would not
/// be enough: phone numbers are few enough to try them all.
String payeeCode(String raw, List<int> secret) {
  final id = upiId(raw);
  if (id.isEmpty) return '';
  return Hmac(sha256, secret).convert(utf8.encode(id)).toString().substring(0, 32);
}
