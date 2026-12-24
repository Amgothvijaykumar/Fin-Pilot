import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _name = 'finpilot_database_key';

// By default this package erases its contents after an error. That would lose
// the only key to the user's data, so it is turned off.
const _storage =
    FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));

/// The random key for the database, protected by the Android Keystore.
///
/// A new key is only made when there is no encrypted database yet: a new key
/// could never open an existing one.
Future<String> databaseKey(
    {required bool mayCreate, FlutterSecureStorage storage = _storage}) async {
  final saved = await storage.read(key: _name);
  if (saved != null) return saved;
  if (!mayCreate) throw StateError('The key for the saved data is missing.');
  final key = newDatabaseKey();
  await storage.write(key: _name, value: key);
  if (await storage.read(key: _name) != key) {
    throw StateError('The database key could not be saved.');
  }
  return key;
}

/// 256 random bits, in the form SQLCipher uses directly as the key.
String newDatabaseKey() {
  final random = Random.secure();
  final hex = [
    for (var i = 0; i < 32; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  return "x'$hex'";
}

/// A separate secret for payee codes, so the database key is not used for two jobs.
List<int> payeeSecretFrom(String databaseKey) =>
    Hmac(sha256, utf8.encode(databaseKey)).convert(utf8.encode('payee codes')).bytes;
