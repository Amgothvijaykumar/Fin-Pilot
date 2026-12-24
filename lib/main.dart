import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'core/analytics.dart';
import 'core/app_copies.dart';
import 'core/banks.dart';
import 'core/categorizer.dart';
import 'core/csv_statement_parser.dart';
import 'core/money.dart';
import 'core/transfers.dart';
import 'core/txn.dart';
import 'data/pdf_statement.dart';
import 'data/transaction_store.dart';
import 'transfers_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FinPilotApp(store: SqliteStore()));
}

class FinPilotApp extends StatelessWidget {
  const FinPilotApp({super.key, required this.store});
  final TransactionStore store;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FinPilot AI',
        theme: ThemeData(colorSchemeSeed: const Color(0xFF12355B)),
        darkTheme: ThemeData(
            colorSchemeSeed: const Color(0xFF12355B), brightness: Brightness.dark),
        home: HomePage(store: store),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store});
  final TransactionStore store;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Txn> _txns = [];
  List<PossibleTransfer> _transfers = [];
  String? _month;

  /// The bank being shown, or null for all of them.
  String? _bank;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final txns = withoutAppCopies(await widget.store.all());
      final transfers = findTransfers(txns,
          rejected: await widget.store.rejectedTransfers());
      if (!mounted) return;
      final months = monthsOf(txns);
      setState(() {
        _txns = txns;
        _transfers = transfers;
        if (!txns.any((t) => t.bank == _bank)) _bank = null;
        if (!months.contains(_month)) _month = months.isEmpty ? null : months.first;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say('Could not open your saved transactions.');
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _import() async {
    try {
      // Android labels CSV files inconsistently, so any file can be picked;
      // PDFs are recognised by their content.
      final file = await openFile();
      if (file == null || !mounted) return;
      setState(() => _busy = true);
      final bytes = await file.readAsBytes();
      final pdf = isPdf(bytes);
      final parser =
          CsvStatementParser(Categorizer(await widget.store.corrections()));
      final result = pdf
          ? parser.parsePdf(await readPdfWords(bytes))
          : parser.parse(_decode(bytes));
      final bank = result.bank ?? await _askBank();
      if (!mounted) return;
      if (bank == null) {
        setState(() => _busy = false);
        return;
      }
      final added = await widget.store
          .addAll([for (final t in result.transactions) t.withBank(bank)]);
      await _reload();
      if (!mounted) return;
      _say([
        '$bank: $added added',
        if (result.transactions.length > added)
          '${result.transactions.length - added} already imported',
        if (result.skippedRows.isNotEmpty && pdf)
          '${result.skippedRows.length} rows could not be read'
        else if (result.skippedRows.isNotEmpty)
          'could not read rows ${result.skippedRows.take(5).join(', ')}'
              '${result.skippedRows.length > 5 ? '…' : ''}',
        if (result.balanceMismatches > 0)
          '${result.balanceMismatches} balance mismatches, please check',
      ].join(' · '));
    } on StatementFormatException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say('Import failed. Please choose a PDF or CSV bank statement.');
    }
  }

  Future<String?> _askBank() => showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Which bank is this from?'),
          children: [
            for (final b in banks)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, b),
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(b)),
              ),
          ],
        ),
      );

  Future<void> _reviewTransfers() async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => TransfersPage(
                  pairs: _transfers,
                  onAnswer: (pair, isTransfer) => isTransfer
                      ? widget.store.update([
                          pair.debit.withCategory(selfTransfer),
                          pair.credit.withCategory(selfTransfer),
                        ])
                      : widget.store.rejectTransfer(pair.key),
                )));
    await _reload();
  }

  static String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  Future<void> _changeCategory(Txn txn) async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose a category'),
        children: [
          for (final c in categories.where((c) => c != uncategorised))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, c),
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8), child: Text(c)),
            ),
        ],
      ),
    );
    if (chosen == null) return;
    final key = Categorizer.merchantKey(txn.description, txn.isCredit);
    if (key.isNotEmpty) await widget.store.saveCorrection(key, chosen);
    // Apply it to this payment and every other one from the same payee.
    await widget.store.update([
      for (final t in _txns)
        if (t.key == txn.key ||
            (key.isNotEmpty &&
                Categorizer.merchantKey(t.description, t.isCredit) == key))
          t.withCategory(chosen),
    ]);
    await _reload();
  }

  Future<void> _deleteAll() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(
            'This removes every transaction and correction from this phone. '
            'It cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await widget.store.clear();
    await _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('FinPilot AI'),
          actions: [
            if (_txns.isNotEmpty) ...[
              IconButton(
                tooltip: 'Can I afford it?',
                icon: const Icon(Icons.shopping_bag_outlined),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => AffordabilityPage(txns: _txns))),
              ),
              IconButton(
                tooltip: 'Delete all data',
                icon: const Icon(Icons.delete_outline),
                onPressed: _busy ? null : _deleteAll,
              ),
            ],
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _busy ? null : _import,
          icon: const Icon(Icons.upload_file),
          label: const Text('Import statement'),
        ),
        body: _busy
            ? const Center(child: CircularProgressIndicator())
            : _txns.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                          'Import a PDF or CSV bank statement to begin.\n'
                          'Your data stays on this phone.',
                          textAlign: TextAlign.center),
                    ),
                  )
                : _dashboard(context),
      );

  Widget _dashboard(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = _bank == null
        ? _txns
        : _txns.where((t) => t.bank == _bank).toList();
    final bankNames = {for (final t in _txns) t.bank}.toList()..sort();
    final summary = summarise(shown, month: _month);
    final visible = shown.where((t) => monthKey(t.date) == _month).toList();
    final unusual = findUnusual(_txns).map((t) => t.key).toSet();
    final review = visible.where((t) => t.needsReview).length;

    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverList.list(children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Wrap(spacing: 8, children: [
              for (final m in monthsOf(_txns))
                ChoiceChip(
                    label: Text(m),
                    selected: m == _month,
                    onSelected: (_) => setState(() => _month = m)),
            ]),
          ),
          if (bankNames.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Wrap(spacing: 8, children: [
                ChoiceChip(
                    label: const Text('All banks'),
                    selected: _bank == null,
                    onSelected: (_) => setState(() => _bank = null)),
                for (final b in bankNames)
                  ChoiceChip(
                      label: Text(b.isEmpty ? 'Bank not set' : b),
                      selected: b == _bank,
                      onSelected: (_) => setState(() => _bank = b)),
              ]),
            ),
          if (_transfers.isNotEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: Text(_transfers.length == 1
                    ? '1 possible transfer between your accounts'
                    : '${_transfers.length} possible transfers between your accounts'),
                subtitle: const Text('Counted as income and spending until you check'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _reviewTransfers,
              ),
            ),
          const SizedBox(height: 16),
          Text('Saved this month', style: text.labelLarge),
          Text(formatInr(summary.savingsPaise), style: text.headlineMedium),
          const SizedBox(height: 8),
          Text('Income ${formatInr(summary.incomePaise)}'),
          Text('Spending ${formatInr(summary.expensePaise)}'),
          const SizedBox(height: 24),
          Text('Spending by category', style: text.titleMedium),
          const SizedBox(height: 8),
          for (final e in summary.byCategory.entries) ...[
            Row(children: [
              Expanded(child: Text(e.key)),
              Text(formatInr(e.value)),
            ]),
            const SizedBox(height: 4),
            LinearProgressIndicator(value: e.value / summary.expensePaise),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 12),
          Text('Transactions', style: text.titleMedium),
          Text(review == 0
              ? 'Tap one to change its category.'
              : '$review need a category. Tap one to set it.'),
        ]),
      ),
      SliverList.builder(
        itemCount: visible.length,
        itemBuilder: (context, i) {
          final t = visible[i];
          return ListTile(
            title: Text(t.description,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text([
              isoDate(t.date),
              t.category,
              if (_bank == null && bankNames.length > 1 && t.bank.isNotEmpty) t.bank,
              if (unusual.contains(t.key)) 'Unusually high',
            ].join(' · ')),
            trailing:
                Text('${t.isCredit ? '+' : '-'}${formatInr(t.amountPaise)}'),
            onTap: () => _changeCategory(t),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 96)),
    ]);
  }
}

class AffordabilityPage extends StatefulWidget {
  const AffordabilityPage({super.key, required this.txns});
  final List<Txn> txns;

  @override
  State<AffordabilityPage> createState() => _AffordabilityPageState();
}

class _AffordabilityPageState extends State<AffordabilityPage> {
  final _price = TextEditingController();
  final _balance = TextEditingController();
  String? _answer;

  @override
  void dispose() {
    _price.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _check() {
    final price = parsePaise(_price.text);
    final balance = parsePaise(_balance.text);
    if (price == null || price <= 0 || balance == null) {
      setState(() => _answer = 'Enter the price and your current balance.');
      return;
    }
    final months = monthsOf(widget.txns).length;
    final total = summarise(widget.txns);
    final expense = total.expensePaise ~/ months;
    final result = checkAffordability(
      pricePaise: price,
      balancePaise: balance,
      monthlyIncomePaise: total.incomePaise ~/ months,
      monthlyExpensePaise: expense,
    );
    final verdict = switch (result.outcome) {
      Affordability.withinSavings =>
        'You can pay for this and still keep a 3-month reserve.',
      Affordability.saveFirst =>
        'Paying now would cut into your 3-month reserve. At your usual saving '
            'rate, you would be ready in about ${result.monthsToSave} month(s).',
      Affordability.notOnCurrentPattern =>
        'This would cut into your 3-month reserve, and your spending currently '
            'equals or exceeds your income.',
    };
    setState(() => _answer = '$verdict\n\n'
        'Based on average spending of ${formatInr(expense)} over $months '
        'imported month(s), and a reserve of ${formatInr(result.reservePaise)}. '
        'Part-months make this less accurate. This is an estimate, not '
        'financial advice.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Can I afford it?')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Product price (₹)', border: OutlineInputBorder())),
          const SizedBox(height: 16),
          TextField(
              controller: _balance,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Money you have now (₹)',
                  border: OutlineInputBorder())),
          const SizedBox(height: 16),
          FilledButton(onPressed: _check, child: const Text('Check')),
          if (_answer != null) ...[
            const SizedBox(height: 24),
            Text(_answer!),
          ],
        ]),
      );
}
