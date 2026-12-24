import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pdf/pdf.dart';
// These parts of the package are not exported.
// ignore_for_file: implementation_imports
import 'package:pdf/src/pdf/format/num.dart';
import 'package:pdf/src/pdf/format/object_base.dart';
import 'package:pdf/src/pdf/format/string.dart';

/// Locks a made-up PDF with a password, using the standard 128-bit RC4 method
/// (PDF 1.7, section 7.6.3). For tests only.
class FakeLock extends PdfEncryption {
  FakeLock(PdfDocument document, String password) : super(document) {
    final user = _pad(password);
    const permissions = -4;

    var ownerKey = user;
    for (var i = 0; i < 51; i++) {
      ownerKey = _md5(ownerKey);
    }
    final owner = _rounds(ownerKey, user);

    _key = _md5([
      ...user, ...owner,
      for (var i = 0; i < 4; i++) (permissions >> (8 * i)) & 0xff,
      ...document.documentID,
    ]);
    for (var i = 0; i < 50; i++) {
      _key = _md5(_key);
    }
    final check = [
      ..._rounds(_key, _md5([..._padding, ...document.documentID])),
      ...List.filled(16, 0),
    ];

    params['/Filter'] = const PdfName('/Standard');
    params['/V'] = const PdfNum(2);
    params['/R'] = const PdfNum(3);
    params['/Length'] = const PdfNum(128);
    params['/P'] = const PdfNum(permissions);
    params['/O'] = _text(owner);
    params['/U'] = _text(check);
  }

  late List<int> _key;

  static PdfString _text(List<int> bytes) =>
      PdfString(Uint8List.fromList(bytes), format: PdfStringFormat.binary, encrypted: false);

  @override
  Uint8List encrypt(Uint8List input, PdfObjectBase object) {
    final n = object.objser, g = object.objgen;
    final key = _md5([
      ..._key, n & 0xff, (n >> 8) & 0xff, (n >> 16) & 0xff, g & 0xff, (g >> 8) & 0xff,
    ]);
    return Uint8List.fromList(_rc4(key, input));
  }

  static List<int> _md5(List<int> data) => md5.convert(data).bytes;

  static List<int> _pad(String password) =>
      [...latin1.encode(password), ..._padding].take(32).toList();

  static List<int> _rounds(List<int> key, List<int> data) {
    var result = data;
    for (var i = 0; i < 20; i++) {
      result = _rc4([for (final b in key) b ^ i], result);
    }
    return result;
  }

  static List<int> _rc4(List<int> key, List<int> data) {
    final s = List.generate(256, (i) => i);
    void swap(int a, int b) {
      final t = s[a];
      s[a] = s[b];
      s[b] = t;
    }

    for (var i = 0, j = 0; i < 256; i++) {
      j = (j + s[i] + key[i % key.length]) & 0xff;
      swap(i, j);
    }
    var i = 0, j = 0;
    return [
      for (final b in data)
        () {
          i = (i + 1) & 0xff;
          j = (j + s[i]) & 0xff;
          swap(i, j);
          return b ^ s[(s[i] + s[j]) & 0xff];
        }(),
    ];
  }

  static const _padding = [
    0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, 0xFF,
    0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80, 0x2F, 0x0C,
    0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A,
  ];
}
