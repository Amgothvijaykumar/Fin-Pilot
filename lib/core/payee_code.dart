import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Turns the UPI ID in raw bank text into a code that is the same every time,
/// so repeat payees can be recognised without saving the ID. Returns '' if there
/// is no ID.
///
/// The code needs [secret], which never leaves the phone. A plain hash would not
/// be enough: phone numbers are few enough to try them all.
String payeeCode(String raw, List<int> secret) {
  final id = _upiId(raw);
  if (id.isEmpty) return '';
  return Hmac(sha256, secret).convert(utf8.encode(id)).toString().substring(0, 32);
}

String _upiId(String raw) {
  // Bank of Baroda: UPI/reference/time/UPI/ID/note. The bank may cut a long ID
  // before its '@', always at the same place, and it can wrap onto a new line.
  final field = RegExp(r'^UPI/\s*\d+\s*/[\d:\s]+/\s*UPI\s*/([^/]+)', caseSensitive: false)
      .firstMatch(raw.trim());
  final id = (field?[1] ?? RegExp(r'[A-Za-z0-9._-]+@[A-Za-z0-9.]+').stringMatch(raw) ?? '')
      .replaceAll(RegExp(r'\s'), '')
      .toLowerCase();
  // Short pieces, or words without '@' or digits, are notes and not IDs.
  return id.length >= 8 && id.contains(RegExp(r'[@\d]')) ? id : '';
}
