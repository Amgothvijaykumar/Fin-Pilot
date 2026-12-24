import 'package:flutter/material.dart';

import '../core/money.dart';
import '../core/payee.dart';
import '../core/transfers.dart';
import '../core/txn.dart';
import 'widgets.dart';

/// Lets the user confirm or reject possible transfers one at a time.
class TransfersPage extends StatefulWidget {
  const TransfersPage({super.key, required this.pairs, required this.onAnswer});
  final List<PossibleTransfer> pairs;
  final Future<void> Function(PossibleTransfer pair, bool isTransfer) onAnswer;

  @override
  State<TransfersPage> createState() => _TransfersPageState();
}

class _TransfersPageState extends State<TransfersPage> {
  late final _pairs = [...widget.pairs];
  bool _saving = false;

  Future<void> _answer(PossibleTransfer pair, bool isTransfer) async {
    setState(() => _saving = true);
    try {
      await widget.onAnswer(pair, isTransfer);
      if (!mounted) return;
      setState(() => _pairs.remove(pair));
      if (_pairs.isEmpty) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save. Please try again.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _side(String label, Txn t) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 48, child: Text(label)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${bankLabel(t.bank)} · ${dayLabel(t.date)}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(payeeName(t.description)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Your own transfers?')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Transfers between your own accounts are not counted as '
              'income or spending.'),
          const SizedBox(height: 8),
          for (final pair in _pairs)
            Card(
              key: ValueKey(pair.key),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formatInr(pair.debit.amountPaise),
                          style: Theme.of(context).textTheme.titleLarge),
                      _side('From', pair.debit),
                      _side('To', pair.credit),
                      if (pair.sameReference)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text('Both banks show a matching number.'),
                        ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        FilledButton(
                            onPressed: _saving ? null : () => _answer(pair, true),
                            child: const Text('My transfer')),
                        TextButton(
                            onPressed: _saving ? null : () => _answer(pair, false),
                            child: const Text('Not a transfer')),
                      ]),
                    ]),
              ),
            ),
        ]),
      );
}
