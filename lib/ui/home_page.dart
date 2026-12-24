import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/analytics.dart';
import '../core/money.dart';
import 'theme.dart';
import 'transfers_page.dart';
import 'widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.app,
    required this.onAdd,
    required this.onSeePayments,
    required this.onSortPayments,
    required this.onCheckLikely,
  });
  final AppState app;
  final VoidCallback onAdd, onSeePayments, onSortPayments, onCheckLikely;

  @override
  Widget build(BuildContext context) {
    final title = app.name.isEmpty ? 'Hello' : 'Hello, ${app.name}';
    if (app.txns.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: EmptyState(
          icon: Icons.upload_file,
          title: 'Add your first statement',
          text: 'Choose a PDF or CSV from your bank to see where your money goes. '
              'Your data stays on this phone.',
          onAdd: onAdd,
        ),
      );
    }
    final visible = app.visible;
    final summary = app.summary;
    final likely = visible.where((t) => t.isLikely).length;
    final review = visible.where((t) => t.needsReview).length - likely;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton: FloatingActionButton.extended(
          heroTag: null,
          onPressed: onAdd,
          icon: const Icon(Icons.upload_file),
          label: const Text('Add statement')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
        PeriodBar(app: app),
        const SizedBox(height: 16),
        _MonthCard(summary),
        if (app.transfers.isNotEmpty)
          ActionCard(
            icon: Icons.swap_horiz,
            title: 'Check ${plural(app.transfers.length, 'possible transfer')}',
            subtitle: 'Between your accounts. Counted as income and spending '
                'until you check.',
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => TransfersPage(
                        pairs: app.transfers, onAnswer: app.answerTransfer))),
          ),
        if (review > 0)
          ActionCard(
            icon: Icons.label_outline,
            title: 'Sort ${plural(review, 'payment')}',
            subtitle: 'Give each a category for a clearer picture.',
            onTap: onSortPayments,
          ),
        if (likely > 0)
          ActionCard(
            icon: Icons.restaurant,
            title: 'Check ${plural(likely, 'likely food payment')}',
            subtitle: 'Small payments where the bank hides the shop. Counted as Food.',
            onTap: onCheckLikely,
          ),
        if (summary.byCategory.isNotEmpty) ...[
          const SectionTitle('Where your money went'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Column(children: [
                for (final e in summary.byCategory.entries)
                  _CategoryRow(e.key, e.value, summary.expensePaise),
              ]),
            ),
          ),
        ],
        SectionTitle('Latest payments',
            action: visible.isEmpty ? null : 'See all', onAction: onSeePayments),
        if (visible.isEmpty)
          const Text('No payments from this bank in this month.')
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final t in visible.take(5)) PaymentTile(app: app, txn: t),
            ]),
          ),
      ]),
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard(this.summary);
  final Summary summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.apply(
        bodyColor: Colors.white, displayColor: Colors.white);
    final saved = summary.savingsPaise;
    Widget side(IconData icon, String label, int paise) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 4),
              Flexible(child: Text(label, style: text.bodyMedium)),
            ]),
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(formatInr(paise),
                    key: ValueKey(label), style: text.titleMedium)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [brandDark, brandLight],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(saved < 0 ? 'Spent more than you received' : 'Saved this month',
            style: text.bodyLarge),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(formatInr(saved.abs()),
                style: text.displaySmall?.copyWith(fontWeight: FontWeight.w600))),
        const SizedBox(height: 16),
        Row(children: [
          side(Icons.south_west, 'Money in', summary.incomePaise),
          const SizedBox(width: 16),
          side(Icons.north_east, 'Money out', summary.expensePaise),
        ]),
      ]),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow(this.category, this.paise, this.totalPaise);
  final String category;
  final int paise, totalPaise;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          IconBadge(categoryIcon(category)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(children: [
              Row(children: [
                Expanded(child: Text(category)),
                Text(formatInr(paise),
                    style: Theme.of(context).textTheme.titleSmall),
              ]),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                  value: totalPaise == 0 ? 0 : paise / totalPaise,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3)),
            ]),
          ),
        ]),
      );
}
