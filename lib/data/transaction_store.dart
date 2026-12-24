import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../core/category_words.dart';
import '../core/txn.dart';
import 'database_key.dart';

abstract class TransactionStore {
  Future<List<Txn>> all();

  /// Returns how many rows were new. A payment saved earlier without a bank
  /// gets one when its statement is imported again.
  Future<int> addAll(List<Txn> txns);
  Future<void> update(List<Txn> txns);
  Future<Map<String, String>> corrections();
  Future<void> saveCorrection(String merchantKey, String category);

  /// Makes the codes for repeat payees. Always the same on one phone.
  Future<List<int>> payeeSecret();

  /// Pairs the user said are not transfers between their own accounts.
  Future<Set<String>> rejectedTransfers();
  Future<void> rejectTransfer(String pairKey);

  /// The user's name and choices.
  Future<Map<String, String>> settings();
  Future<void> saveSetting(String name, String value);

  Future<void> deleteBank(String bank);

  /// Removes everything, including the user's name.
  Future<void> clear();
}

/// Everything is kept in a database encrypted with SQLCipher (AES-256).
class SqliteStore implements TransactionStore {
  Future<Database>? _opening;

  Future<Database> get _db => _opening ??= _open().catchError((Object e) {
        _opening = null; // Allow another try.
        throw e;
      });

  Future<Database> _open() async {
    final folder = await getDatabasesPath();
    final path = p.join(folder, 'finpilot_encrypted.db');
    final key = await databaseKey(mayCreate: !await databaseExists(path));
    final db = await _openEncrypted(path, key);
    try {
      await _moveUnencrypted(p.join(folder, 'finpilot.db'), db);
    } catch (_) {
      await db.close();
      rethrow;
    }
    return db;
  }

  /// Early versions had no encryption. Copy that data across, and remove the
  /// old file only once every row is known to be in the encrypted database.
  static Future<void> _moveUnencrypted(String oldPath, Database db) async {
    if (!await databaseExists(oldPath)) return;
    final old = await openDatabase(oldPath);
    try {
      await db.transaction((tx) async {
        for (final (table, id) in [
          ('transactions', 'txn_key'),
          ('corrections', 'merchant'),
        ]) {
          final rows = await old.query(table);
          final batch = tx.batch();
          for (final row in rows) {
            batch.insert(table, row, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
          await batch.commit(noResult: true);
          final saved = {
            for (final r in await tx.query(table, columns: [id])) r[id],
          };
          if (!rows.every((r) => saved.contains(r[id]))) {
            throw StateError('Not every saved row could be encrypted.');
          }
        }
      });
    } finally {
      await old.close();
    }
    await deleteDatabase(oldPath);
  }

  static Future<Database> _openEncrypted(String path, String key) => openDatabase(
        path,
        password: key,
        version: 4,
        onUpgrade: (db, from, _) async {
          if (from < 2) {
            await db.execute(
                "ALTER TABLE transactions ADD COLUMN bank TEXT NOT NULL DEFAULT ''");
            await db.execute(_rejectedTable);
          }
          if (from < 3) await db.execute(_settingsTable);
          if (from < 4) {
            await db.execute('ALTER TABLE transactions '
                "ADD COLUMN payee_code TEXT NOT NULL DEFAULT ''");
          }
        },
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE transactions(
              txn_key TEXT PRIMARY KEY, date TEXT NOT NULL,
              description TEXT NOT NULL, amount_paise INTEGER NOT NULL,
              is_credit INTEGER NOT NULL, balance_paise INTEGER,
              category TEXT NOT NULL, needs_review INTEGER NOT NULL,
              bank TEXT NOT NULL DEFAULT '',
              payee_code TEXT NOT NULL DEFAULT '')''');
          await db.execute('''
            CREATE TABLE corrections(
              merchant TEXT PRIMARY KEY, category TEXT NOT NULL)''');
          await db.execute(_rejectedTable);
          await db.execute(_settingsTable);
        },
      );

  static const _rejectedTable =
      'CREATE TABLE rejected_transfers(pair TEXT PRIMARY KEY)';
  static const _settingsTable =
      'CREATE TABLE settings(name TEXT PRIMARY KEY, value TEXT NOT NULL)';

  @override
  Future<List<Txn>> all() async {
    final rows = await (await _db).query('transactions', orderBy: 'date DESC');
    return rows.map(Txn.fromRow).toList();
  }

  @override
  Future<int> addAll(List<Txn> txns) async {
    final db = await _db;
    return db.transaction((tx) async {
      Future<int> count() async =>
          Sqflite.firstIntValue(
              await tx.rawQuery('SELECT COUNT(*) FROM transactions')) ??
          0;
      final before = await count();
      final batch = tx.batch();
      for (final t in txns) {
        batch.insert('transactions', t.toRow(),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        if (t.bank.isNotEmpty) {
          batch.update('transactions', {'bank': t.bank},
              where: "txn_key = ? AND bank = ''", whereArgs: [t.key]);
        }
        if (t.payeeCode.isNotEmpty) {
          batch.update('transactions', {'payee_code': t.payeeCode},
              where: "txn_key = ? AND payee_code = ''", whereArgs: [t.key]);
        }
        // Better rules may know the category now. Choices already made stay.
        if (t.category != uncategorised) {
          batch.update('transactions',
              {'category': t.category, 'needs_review': t.needsReview ? 1 : 0},
              where: 'txn_key = ? AND needs_review = 1', whereArgs: [t.key]);
        }
      }
      await batch.commit(noResult: true);
      return await count() - before;
    });
  }

  @override
  Future<void> update(List<Txn> txns) async {
    final db = await _db;
    // All or nothing, so a transfer is never half saved.
    await db.transaction((tx) async {
      final batch = tx.batch();
      for (final t in txns) {
        batch.update('transactions', t.toRow(),
            where: 'txn_key = ?', whereArgs: [t.key]);
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<Map<String, String>> corrections() async {
    final rows = await (await _db).query('corrections');
    return {
      for (final r in rows) r['merchant']! as String: r['category']! as String,
    };
  }

  @override
  Future<void> saveCorrection(String merchantKey, String category) async {
    await (await _db).insert(
        'corrections', {'merchant': merchantKey, 'category': category},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<int>> payeeSecret() async =>
      payeeSecretFrom(await databaseKey(mayCreate: false));

  @override
  Future<Set<String>> rejectedTransfers() async => {
        for (final r in await (await _db).query('rejected_transfers'))
          r['pair']! as String,
      };

  @override
  Future<void> rejectTransfer(String pairKey) async {
    await (await _db).insert('rejected_transfers', {'pair': pairKey},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  @override
  Future<Map<String, String>> settings() async => {
        for (final r in await (await _db).query('settings'))
          r['name']! as String: r['value']! as String,
      };

  @override
  Future<void> saveSetting(String name, String value) async {
    await (await _db).insert('settings', {'name': name, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> deleteBank(String bank) async {
    await (await _db)
        .delete('transactions', where: 'bank = ?', whereArgs: [bank]);
  }

  @override
  Future<void> clear() async {
    final db = await _db;
    await db.transaction((tx) async {
      for (final table in [
        'transactions', 'corrections', 'rejected_transfers', 'settings',
      ]) {
        await tx.delete(table);
      }
    });
  }
}

/// Used by tests, so they need no phone or database.
class MemoryStore implements TransactionStore {
  final _txns = <String, Txn>{};
  final _corrections = <String, String>{};
  final _rejected = <String>{};
  final _settings = <String, String>{};

  @override
  Future<List<Txn>> all() async =>
      _txns.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  @override
  Future<int> addAll(List<Txn> txns) async {
    final before = _txns.length;
    for (final t in txns) {
      final saved = _txns.putIfAbsent(t.key, () => t);
      if (saved.bank.isEmpty) _txns[t.key] = saved.withBank(t.bank);
      if (saved.payeeCode.isEmpty) {
        _txns[t.key] = _txns[t.key]!.withPayeeCode(t.payeeCode);
      }
      if (saved.needsReview && t.category != uncategorised) {
        _txns[t.key] = t.needsReview
            ? _txns[t.key]!.withLikely(t.category)
            : _txns[t.key]!.withCategory(t.category);
      }
    }
    return _txns.length - before;
  }

  @override
  Future<void> update(List<Txn> txns) async {
    for (final t in txns) {
      _txns[t.key] = t;
    }
  }

  @override
  Future<Map<String, String>> corrections() async => {..._corrections};

  @override
  Future<void> saveCorrection(String merchantKey, String category) async {
    _corrections[merchantKey] = category;
  }

  @override
  Future<List<int>> payeeSecret() async => const [1, 2, 3];

  @override
  Future<Set<String>> rejectedTransfers() async => {..._rejected};

  @override
  Future<void> rejectTransfer(String pairKey) async => _rejected.add(pairKey);

  @override
  Future<Map<String, String>> settings() async => {..._settings};

  @override
  Future<void> saveSetting(String name, String value) async {
    _settings[name] = value;
  }

  @override
  Future<void> deleteBank(String bank) async =>
      _txns.removeWhere((_, t) => t.bank == bank);

  @override
  Future<void> clear() async {
    _settings.clear();
    _txns.clear();
    _corrections.clear();
    _rejected.clear();
  }
}
