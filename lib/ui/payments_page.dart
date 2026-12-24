import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/payee.dart';
import '../core/txn.dart';
import 'widgets.dart';

enum PaymentFilter {
  all('All'),
  moneyIn('Money in'),
  moneyOut('Money out'),
  needsCategory('Needs a category'),
  likely('Likely');

  const PaymentFilter(this.label);
  final String label;

  bool matches(Txn t) => switch (this) {
        all => true,
        moneyIn => t.isCredit,
        moneyOut => !t.isCredit,
        needsCategory => t.needsReview && !t.isLikely,
        likely => t.isLikely,
      };
}

class PaymentsPage extends StatefulWidget {
  const PaymentsPage({
    super.key,
    required this.app,
    required this.filter,
    required this.onFilter,
    required this.onAdd,
  });
  final AppState app;
  final PaymentFilter filter;
  final ValueChanged<PaymentFilter> onFilter;
  final VoidCallback onAdd;

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    if (app.txns.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Activity')),
        body: EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'No payments yet',
          text: 'Payments from your statements will be listed here.',
          onAdd: widget.onAdd,
        ),
      );
    }
    final words = _search.text.trim().toLowerCase();
    final shown = [
      for (final t in app.visible)
        if (widget.filter.matches(t) &&
            '${payeeName(t.description)} ${t.description} ${t.category}'
                .toLowerCase()
                .contains(words))
          t,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.list(children: [
              PeriodBar(app: app),
              const SizedBox(height: 12),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search these payments',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: words.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_search.clear)),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final f in PaymentFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                          label: Text(f.label),
                          selected: f == widget.filter,
                          onSelected: (_) => widget.onFilter(f)),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              Text(shown.isEmpty
                  ? 'Nothing matches. Try another month, bank or filter.'
                  : plural(shown.length, 'payment')),
            ]),
          ),
          SliverList.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) => PaymentTile(app: app, txn: shown[i])),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}
