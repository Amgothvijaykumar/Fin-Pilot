import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'core/analytics.dart';
import 'core/app_copies.dart';
import 'core/categorizer.dart';
import 'core/csv_statement_parser.dart';
import 'core/gov_rules.dart';
import 'core/policy_state.dart';
import 'core/spending_plan.dart';
import 'core/transfers.dart';
import 'core/txn.dart';
import 'data/pdf_statement.dart';
import 'data/phone_lock.dart';
import 'data/policy_updates.dart';
import 'data/transaction_store.dart';

/// What one import did, for the result screen.
class ImportReport {
  const ImportReport({
    required this.bank,
    required this.added,
    required this.alreadySaved,
    required this.sorted,
    required this.unread,
    required this.balanceMismatches,
    required this.from,
    required this.to,
  });
  final String bank;
  final int added, alreadySaved, unread, balanceMismatches;

  /// Payments saved earlier that now have a category.
  final int sorted;
  final DateTime from, to;
}

enum RulesUpdate { updated, same, partly, failed }

/// Payments saved for one bank.
class BankData {
  const BankData(this.name, this.count, this.from, this.to);
  final String name;
  final int count;
  final DateTime from, to;
}

/// Everything the screens show, and every change they can make.
class AppState extends ChangeNotifier {
  AppState(this.store,
      {this.pickFile = choosePhoneFile,
      this.askUnlock = askPhoneLock,
      PolicyChecker? policies,
      this.schedule = schedulePolicyCheck,
      this.now = DateTime.now})
      : policies = policies ?? PolicyChecker(now: now);

  final TransactionStore store;

  /// Replaced in tests. Android labels CSV files inconsistently, so any file can
  /// be picked; PDFs are recognised by their content.
  final Future<Uint8List?> Function() pickFile;

  /// Replaced in tests.
  final Future<UnlockResult> Function() askUnlock;
  final PolicyChecker policies;
  final Future<void> Function(bool on) schedule;
  final DateTime Function() now;

  static Future<Uint8List?> choosePhoneFile() async => (await openFile())?.readAsBytes();

  bool loading = true;
  bool failed = false;
  String name = '';

  /// Whether the welcome screen has been completed.
  bool welcomed = false;
  ThemeMode themeMode = ThemeMode.system;

  /// Government rules, what the app has read by itself, and whether it does so.
  RuleBook rules = RuleBook.empty;
  PolicyState policy = PolicyState();
  bool autoRules = true;

  /// Whether the user turned the app lock on, and whether it is closed now.
  bool lockOn = false;
  bool locked = false;

  /// How long the user can be away, such as to pick a file, before it locks.
  static const lockAfter = Duration(seconds: 30);
  bool _opened = false;
  bool _asking = false;
  DateTime? _leftAt;

  List<Txn> _all = [];

  /// Payments to show and count: no PhonePe copies of bank payments.
  List<Txn> txns = [];
  List<PossibleTransfer> transfers = [];
  Set<String> unusual = {};
  List<String> months = [];

  /// The month shown, such as '2026-11', and the bank, or null for all banks.
  String? month;
  String? bank;

  /// Shows the latest three months together instead of [month].
  bool threeMonths = false;
  Set<String> _hiddenAlerts = {};

  Future<void> load() async {
    try {
      final settings = await store.settings();
      _setLockOn(settings['lock'] == 'yes');
      if (!_opened) {
        _opened = true;
        locked = lockOn;
      }
      if (settings['rules'] != Categorizer.rulesVersion) {
        await _sortAgain(settings['name'] ?? '');
        await store.saveSetting('rules', Categorizer.rulesVersion);
      }
      _all = await store.all();
      txns = withoutAppCopies(_all);
      transfers = findTransfers(txns, rejected: await store.rejectedTransfers());
      unusual = findUnusual(txns).map((t) => t.key).toSet();
      months = monthsOf(txns);
      if (!months.contains(month)) month = months.firstOrNull;
      if (months.length < 2) threeMonths = false;
      _hiddenAlerts = {...?settings['hidden_alerts']?.split('\n')};
      if (!txns.any((t) => t.bank == bank)) bank = null;
      name = settings['name'] ?? '';
      welcomed = settings['welcomed'] == 'yes';
      autoRules = settings['auto_rules'] != 'no';
      themeMode = ThemeMode.values.asNameMap()[settings['theme']] ?? ThemeMode.system;
      failed = false;
    } catch (_) {
      failed = true;
    }
    loading = false;
    notifyListeners();
  }

  /// Shows the rules on the phone, then does the checks that are due.
  Future<void> loadRules() async {
    await _showRules(await policies.load());
    // Nothing is read from the internet before the user has started using the app.
    if (!welcomed || !autoRules) return;
    unawaited(_schedule(true));
    await updateRules(all: false);
  }

  Future<void> _showRules(PolicyState state) async {
    policy = state;
    try {
      rules = await policies.rules(state);
    } catch (_) {
      // The rules already shown are kept.
    }
    notifyListeners();
  }

  /// Not waited for, so that a slow answer from Android never holds up a screen.
  Future<void> _schedule(bool on) async {
    try {
      await schedule(on);
    } catch (_) {
      // The checks still run when the app is opened.
    }
  }

  /// Reads the official pages now. Whatever cannot be read stays as it was.
  Future<RulesUpdate> updateRules({bool all = true}) async {
    final started = now();
    final before = _ruleTexts;
    try {
      await _showRules(await policies.run(all: all));
    } catch (_) {
      return RulesUpdate.failed;
    }
    final worked =
        policy.worked.values.where((time) => !time.isBefore(started)).length;
    if (worked == 0) return RulesUpdate.failed;
    if (worked < PolicyCheck.values.length) return RulesUpdate.partly;
    return before == _ruleTexts ? RulesUpdate.same : RulesUpdate.updated;
  }

  String get _ruleTexts => [
        for (final r in rules.rules) '${r.title}${r.text}${r.mayHaveChanged}',
        for (final n in policy.news) n.url,
      ].join('\n');

  Future<void> setAutoRules(bool on) async {
    await store.saveSetting('auto_rules', on ? 'yes' : 'no');
    autoRules = on;
    notifyListeners();
    unawaited(_schedule(on));
  }

  /// Applies what is known now to payments that still need a category.
  Future<void> _sortAgain([String? ownName]) async {
    final sorter = Categorizer(await store.corrections(), ownName ?? name);
    await store.update(sorter.sortAgain(await store.all()));
  }

  List<String> get bankNames => {for (final t in txns) t.bank}.toList()..sort();

  List<BankData> get savedBanks {
    final groups = <String, List<Txn>>{};
    for (final t in _all) {
      groups.putIfAbsent(t.bank, () => []).add(t);
    }
    return [
      for (final MapEntry(:key, :value) in groups.entries)
        BankData(key, value.length, _first(value), _last(value)),
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  /// Payments for the chosen bank and month, newest first.
  List<Txn> get visible => [
        for (final t in txns)
          if ((bank == null || t.bank == bank) && _shownMonths.contains(monthKey(t.date)))
            t,
      ];

  List<String> get _shownMonths =>
      threeMonths ? months.take(3).toList() : [if (month != null) month!];

  /// Income and spending for the chosen month and the two before it, oldest first.
  Map<String, Summary> get trend {
    final start = threeMonths ? 0 : months.indexOf(month ?? '');
    final shown = months.skip(start < 0 ? 0 : start).take(3).toList().reversed;
    final list = txns.where((t) => bank == null || t.bank == bank).toList();
    return {for (final m in shown) m: summarise(list, month: m)};
  }

  /// The user's usual month, over all banks.
  UsualMonth? get usual => usualMonth(txns);

  /// The latest unusually high payment shown that the user has not hidden.
  Txn? get alert => visible
      .where((t) => unusual.contains(t.key) && !_hiddenAlerts.contains(t.key))
      .firstOrNull;

  Future<void> hideAlert(Txn txn) async {
    final hidden = {..._hiddenAlerts, txn.key};
    await store.saveSetting('hidden_alerts', hidden.join('\n'));
    _hiddenAlerts = hidden;
    notifyListeners();
  }

  Summary get summary => summarise(visible);

  void showThreeMonths() {
    threeMonths = true;
    notifyListeners();
  }

  void showMonth(String value) {
    threeMonths = false;
    month = value;
    notifyListeners();
  }

  void showBank(String? value) {
    bank = value;
    notifyListeners();
  }

  Future<void> saveName(String value) async {
    await store.saveSetting('name', value.trim());
    name = value.trim();
    // Payments to the user's own name can now be recognised.
    await _sortAgain();
    await load();
  }

  Future<void> finishWelcome(String value) async {
    await store.saveSetting('welcomed', 'yes');
    welcomed = true;
    await saveName(value);
  }

  Future<void> saveTheme(ThemeMode value) async {
    await store.saveSetting('theme', value.name);
    themeMode = value;
    notifyListeners();
  }

  Future<UnlockResult> unlock() async {
    if (_asking) return UnlockResult.cancelled;
    _asking = true;
    try {
      final result = await askUnlock();
      if (result == UnlockResult.unlocked) {
        locked = false;
        // The phone's PIN screen can count as leaving the app.
        _leftAt = null;
        notifyListeners();
      }
      return result;
    } finally {
      _asking = false;
    }
  }

  /// Turns the app lock on or off, once the user has proved who they are.
  Future<UnlockResult> setLock(bool on) async {
    final result = await unlock();
    if (result == UnlockResult.unlocked) {
      await store.saveSetting('lock', on ? 'yes' : 'no');
      _setLockOn(on);
      notifyListeners();
    }
    return result;
  }

  void _setLockOn(bool on) {
    // Not awaited: the screens must not wait for the phone here.
    if (on != lockOn) unawaited(hideFromRecents(on));
    lockOn = on;
  }

  void left() => _leftAt ??= now();

  void returned() {
    final leftAt = _leftAt;
    _leftAt = null;
    if (leftAt == null || !lockOn) return;
    final away = now().difference(leftAt);
    // Negative if the phone's clock was turned back.
    if (away.isNegative || away >= lockAfter) {
      locked = true;
      notifyListeners();
    }
  }

  /// Reads and saves a statement. [askBank] is used only if the bank is not
  /// recognised, and [askPassword] only if the PDF is locked. Returns null if the
  /// user cancels either one. The password is never saved.
  Future<ImportReport?> importStatement(
      Uint8List bytes, Future<String?> Function() askBank,
      {Future<String?> Function(bool wrong)? askPassword}) async {
    final pages = isPdf(bytes)
        ? await readPdfWords(bytes, askPassword: askPassword)
        : null;
    if (isPdf(bytes) && pages == null) return null;
    final parser = CsvStatementParser(Categorizer(await store.corrections(), name),
        payeeSecret: await store.payeeSecret());
    final result = pages == null
        ? parser.parse(_decode(bytes))
        : parser.parsePdf(pages);
    final from = result.bank ?? await askBank();
    if (from == null) return null;
    final read = result.transactions;
    final unsorted = {
      for (final t in _all)
        if (t.category == uncategorised) t.key,
    };
    final added = await store.addAll([for (final t in read) t.withBank(from)]);
    await _sortAgain();
    threeMonths = false;
    month = monthKey(_last(read));
    bank = null;
    await load();
    return ImportReport(
        bank: from,
        added: added,
        alreadySaved: read.length - added,
        sorted: _all
            .where((t) => t.category != uncategorised && unsorted.contains(t.key))
            .length,
        unread: result.skippedRows.length,
        balanceMismatches: result.balanceMismatches,
        from: _first(read),
        to: _last(read));
  }

  /// Other saved payments in the same direction with the same UPI ID or name.
  List<Txn> samePayee(Txn txn) {
    final keys = Categorizer.payeeKeys(txn).toSet();
    return [
      for (final t in _all)
        if (t.key != txn.key && Categorizer.payeeKeys(t).any(keys.contains)) t,
    ];
  }

  /// Sets the category of this payment and every other one to the same payee.
  /// Returns how many payments changed.
  Future<int> changeCategory(Txn txn, String category) async {
    for (final key in Categorizer.payeeKeys(txn)) {
      await store.saveCorrection(key, category);
    }
    final changed = [
      for (final t in [txn, ...samePayee(txn)]) t.withCategory(category),
    ];
    await store.update(changed);
    await load();
    return changed.length;
  }

  Future<void> answerTransfer(PossibleTransfer pair, bool isTransfer) async {
    if (isTransfer) {
      await store.update([
        pair.debit.withCategory(selfTransfer),
        pair.credit.withCategory(selfTransfer),
      ]);
    } else {
      await store.rejectTransfer(pair.key);
    }
    await load();
  }

  Future<void> deleteBank(String value) async {
    await store.deleteBank(value);
    await load();
  }

  Future<void> deleteEverything() async {
    await store.clear();
    unawaited(_schedule(false));
    try {
      await policies.store.write(null);
    } catch (_) {
      // It holds public information only.
    }
    await load();
    await _showRules(PolicyState());
  }

  static String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  static DateTime _first(List<Txn> list) =>
      list.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
  static DateTime _last(List<Txn> list) =>
      list.map((t) => t.date).reduce((a, b) => a.isAfter(b) ? a : b);
}
