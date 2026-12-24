import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/money.dart';
import '../core/txn.dart';
import 'widgets.dart';

class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.txns, required this.onAdd});
  final List<Txn> txns;
  final VoidCallback onAdd;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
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
        appBar: AppBar(title: const Text('Plan')),
        body: widget.txns.isEmpty
            ? EmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'Can I afford it?',
                text: 'Add a statement first. The answer is based on your usual '
                    'income and spending.',
                onAdd: widget.onAdd)
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text('Can I afford it?',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 4),
                const Text('Checks a price against your usual income and spending, '
                    'keeping three months of spending in reserve.'),
                const SizedBox(height: 24),
                TextField(
                    controller: _price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                        labelText: 'Price', prefixText: '₹ ')),
                const SizedBox(height: 12),
                TextField(
                    controller: _balance,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onSubmitted: (_) => _check(),
                    decoration: const InputDecoration(
                        labelText: 'Money you have now', prefixText: '₹ ')),
                const SizedBox(height: 16),
                FilledButton(onPressed: _check, child: const Text('Check')),
                if (_answer != null) ...[
                  const SizedBox(height: 24),
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(_answer!))),
                ],
              ]),
      );
}
