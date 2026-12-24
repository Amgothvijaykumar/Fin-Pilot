import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/categorizer.dart';
import '../core/money.dart';
import '../core/payee.dart';
import '../core/txn.dart';
import 'widgets.dart';

/// Shows a payment's details and lets the user set its category.
Future<void> showPayment(BuildContext context, AppState app, Txn txn) async {
  final messenger = ScaffoldMessenger.of(context);
  final chosen = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _PaymentSheet(txn),
  );
  if (chosen == null || chosen == txn.category) return;
  String message;
  try {
    final changed = await app.changeCategory(txn, chosen);
    message = changed == 1
        ? 'Saved as $chosen'
        : 'Saved $changed payments to this payee as $chosen';
  } catch (_) {
    message = 'Could not save. Please try again.';
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

class _PaymentSheet extends StatelessWidget {
  const _PaymentSheet(this.txn);
  final Txn txn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 112, child: Text(label, style: text.bodySmall)),
            Expanded(child: Text(value)),
          ]),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(payeeName(txn.description), style: text.titleLarge),
        const SizedBox(height: 4),
        Text('${txn.isCredit ? '+' : '-'}${formatInr(txn.amountPaise)}',
            style: text.headlineMedium),
        row('Date', dayLabel(txn.date)),
        row('Statement', bankLabel(txn.bank)),
        if (txn.balancePaise != null)
          row('Balance after', formatInr(txn.balancePaise!)),
        row('Bank text', txn.description),
        const SizedBox(height: 24),
        Text('Category', style: text.titleMedium),
        const Text('Also used for other payments to the same payee.'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final c in categories.where((c) => c != uncategorised))
            ChoiceChip(
              avatar: Icon(categoryIcon(c), size: 18),
              label: Text(c),
              showCheckmark: false,
              selected: c == txn.category,
              onSelected: (_) => Navigator.pop(context, c),
            ),
        ]),
      ]),
    );
  }
}
