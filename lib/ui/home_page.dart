import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/analytics.dart';
import '../core/money.dart';
import '../core/payee.dart';
import '../core/spending_plan.dart';
import '../core/txn.dart';
import 'payment_sheet.dart';
import 'theme.dart';
import 'transfers_page.dart';
import 'widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.app,
    required this.onAdd,
    required this.onAsk,
    required this.onProfile,
    required this.onSortPayments,
    required this.onCheckLikely,
  });
  final AppState app;
  final VoidCallback onAdd, onProfile, onSortPayments, onCheckLikely;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    // Leaves out the label when the text is too large for it to fit.
    final width = MediaQuery.sizeOf(context).width / MediaQuery.textScalerOf(context).scale(1);
    final bar = AppBar(
      titleSpacing: 16,
      title: const Row(children: [
        BrandMark(size: 40),
        SizedBox(width: 10),
        Flexible(child: Text('FinPilot AI', overflow: TextOverflow.ellipsis)),
      ]),
      actions: [
        if (width > 340)
          const Pill('Local-only', icon: Icons.shield_outlined),
        IconButton(
            tooltip: 'Profile and settings',
            onPressed: onProfile,
            icon: const Icon(Icons.tune)),
        const SizedBox(width: 8),
      ],
    );
    if (app.txns.isEmpty) {
      return Scaffold(
        appBar: bar,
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
    final alert = app.alert;
    return Scaffold(
      appBar: bar,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        PeriodBar(app: app),
        const SizedBox(height: 12),
        _SavingsCard(app: app, summary: summary, allSorted: review + likely == 0),
        const SizedBox(height: 16),
        AskBar(onAsk: onAsk),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (icon, q) in const [
              (Icons.shopping_bag_outlined, 'Can I afford a MacBook Air?'),
              (Icons.pie_chart_outline, 'Top spending category'),
              (Icons.savings_outlined, 'How much can I spend?'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(q),
                    onPressed: () => onAsk(q)),
              ),
          ]),
        ),
        if (alert != null) ...[
          const SizedBox(height: 12),
          _AlertCard(app: app, txn: alert),
        ],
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
        if (likely > 0)
          ActionCard(
            icon: Icons.restaurant,
            title: 'Check ${plural(likely, 'likely food payment')}',
            subtitle: 'Small payments where the bank hides the shop. Counted as Food.',
            onTap: onCheckLikely,
          ),
        const SizedBox(height: 16),
        _CategoryCard(summary: summary, review: review, onReview: onSortPayments),
        const SizedBox(height: 4),
        ActionCard(
          icon: Icons.upload_file,
          title: 'Import bank statement',
          subtitle: 'PDF or CSV · Read on this phone',
          onTap: onAdd,
        ),
      ]),
    );
  }
}

/// A box to type a question in.
class AskBar extends StatefulWidget {
  const AskBar({super.key, required this.onAsk});
  final ValueChanged<String> onAsk;

  @override
  State<AskBar> createState() => _AskBarState();
}

class _AskBarState extends State<AskBar> {
  final _question = TextEditingController();

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  void _send() {
    final text = _question.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    _question.clear();
    widget.onAsk(text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: _question,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _send(),
      decoration: InputDecoration(
        fillColor: scheme.surfaceContainerLow,
        hintText: 'Ask FinPilot about your spending…',
        hintStyle: Theme.of(context).textTheme.bodyMedium,
        hintMaxLines: 2,
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        prefixIcon: Icon(Icons.auto_awesome_outlined, color: scheme.primary),
        suffixIcon: Padding(
          padding: const EdgeInsets.all(8),
          child: IconButton.filled(
              tooltip: 'Ask',
              style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))),
              onPressed: _send,
              icon: Icon(Icons.arrow_upward, color: scheme.onPrimary)),
        ),
      ),
    );
  }
}

class _SavingsCard extends StatelessWidget {
  const _SavingsCard(
      {required this.app, required this.summary, required this.allSorted});
  final AppState app;
  final Summary summary;
  final bool allSorted;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final trend = app.trend;
    final saved = summary.savingsPaise;
    final title = app.threeMonths
        ? 'Net savings, ${app.months.length < 3 ? 2 : 3} months'
        : '${monthLabel(app.month!).split(' ').first} net savings';
    return Panel(children: [
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(title, style: text.titleSmall),
            if (allSorted) const Pill('All sorted', icon: Icons.verified_outlined),
          ]),
      const SizedBox(height: 4),
      Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${saved < 0 ? '' : '+'}${formatInr(saved)}',
                style: text.headlineMedium),
          ),
          if (_change(trend) case final change?)
            Text(change,
                style: text.labelLarge?.copyWith(
                    color: change.startsWith('-') ? scheme.error : moneyIn(context))),
        ],
      ),
      const SizedBox(height: 16),
      _TrendChart(trend: trend, current: app.threeMonths ? null : app.month),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _total(context, 'Total income', summary.incomePaise)),
        const SizedBox(width: 10),
        Expanded(child: _total(context, 'Total spent', summary.expensePaise)),
      ]),
    ]);
  }

  /// Compared with the month before, when both months kept some money.
  String? _change(Map<String, Summary> trend) {
    if (app.threeMonths || trend.length < 2) return null;
    final [..., before, now] = trend.entries.toList();
    final old = before.value.savingsPaise, current = now.value.savingsPaise;
    if (old <= 0 || current < 0) return null;
    final percent = (current - old) * 100 / old;
    if (percent.abs() > 999) return null;
    return '${percent < 0 ? '-' : '+'}${percent.abs().toStringAsFixed(1)}% vs '
        '${shortMonth(before.key).substring(0, 3)}';
  }

  Widget _total(BuildContext context, String label, int paise) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label),
          const SizedBox(height: 4),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatInr(paise),
                  key: ValueKey(label),
                  style: amountStyle(Theme.of(context).textTheme.titleMedium))),
        ]),
      );
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.trend, required this.current});
  final Map<String, Summary> trend;

  /// The month to stand out, or null for all.
  final String? current;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final most = trend.values
        .expand((s) => [s.incomePaise, s.expensePaise])
        .fold(1, (a, b) => a > b ? a : b);
    Widget bar(int paise, Color color, bool strong) => Container(
          width: 18,
          height: paise == 0 ? 2 : 4 + 76 * paise / most,
          decoration: BoxDecoration(
              color: color.withValues(alpha: strong ? 1 : 0.6),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(5))),
        );
    Widget legend(Color color, String label) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(radius: 6, backgroundColor: color),
          const SizedBox(width: 6),
          Text(label),
        ]);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              const Text('Income vs. expenses'),
              Wrap(spacing: 14, children: [
                legend(scheme.primary, 'Income'),
                legend(scheme.secondary, 'Spent'),
              ]),
            ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final MapEntry(:key, :value) in trend.entries)
            Expanded(
              child: Semantics(
                label: '${monthLabel(key)}: income ${formatInr(value.incomePaise)}, '
                    'spent ${formatInr(value.expensePaise)}',
                excludeSemantics: true,
                child: Column(children: [
                  Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        bar(value.incomePaise, scheme.primary,
                            current == null || current == key),
                        const SizedBox(width: 5),
                        bar(value.expensePaise, scheme.secondary,
                            current == null || current == key),
                      ]),
                  const SizedBox(height: 6),
                  Text(shortMonth(key).substring(0, 3),
                      style: current == key
                          ? const TextStyle(fontWeight: FontWeight.w700)
                          : null),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.app, required this.txn});
  final AppState app;
  final Txn txn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final times = timesUsual(txn, app.txns).toStringAsFixed(1);
    return Panel(children: [
      Row(children: [
        CircleAvatar(
            backgroundColor: scheme.tertiaryContainer,
            foregroundColor: scheme.onTertiaryContainer,
            child: const Icon(Icons.warning_amber, size: 22)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Unusually high payment', style: text.titleMedium),
            Text('${payeeName(txn.description)} · ${dayLabel(txn.date)}',
                maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
        IconButton(
            tooltip: 'Hide this',
            onPressed: () => app.hideAlert(txn),
            icon: const Icon(Icons.close)),
      ]),
      const SizedBox(height: 12),
      Text.rich(TextSpan(children: [
        TextSpan(text: formatInr(txn.amountPaise), style: amountStyle(text.bodyMedium)),
        TextSpan(text: ' is $times times your usual ${txn.category} payment.'),
      ])),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
            onPressed: () => showPayment(context, app, txn),
            child: const Text('Review payment')),
      ),
    ]);
  }
}

class _CategoryCard extends StatefulWidget {
  const _CategoryCard(
      {required this.summary, required this.review, required this.onReview});
  final Summary summary;
  final int review;
  final VoidCallback onReview;

  @override
  State<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<_CategoryCard> {
  static const _few = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = widget.summary.byCategory.entries.toList();
    return Panel(children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text('Spending by category', style: Theme.of(context).textTheme.titleLarge),
          if (widget.review > 0)
            Pill('${widget.review} need review',
                color: scheme.tertiaryContainer,
                onColor: scheme.onTertiaryContainer,
                onTap: widget.onReview),
        ],
      ),
      const SizedBox(height: 16),
      if (rows.isEmpty) const Text('No spending here.'),
      for (final (i, e) in rows.take(_all ? rows.length : _few).indexed)
        _CategoryRow(e.key, e.value, widget.summary.expensePaise,
            i == 2 ? scheme.secondary : scheme.primary.withValues(alpha: 1 - i.clamp(0, 4) * 0.12)),
      if (rows.length > _few)
        TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Show fewer' : 'Show all ${rows.length}')),
    ]);
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow(this.category, this.paise, this.totalPaise, this.color);
  final String category;
  final int paise, totalPaise;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(children: [
          Row(children: [
            Icon(categoryIcon(category), size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
                child: Text(category, style: Theme.of(context).textTheme.bodyLarge)),
            Text(formatInr(paise),
                style: amountStyle(Theme.of(context).textTheme.bodyMedium)),
          ]),
          const SizedBox(height: 6),
          LinearProgressIndicator(
              value: totalPaise == 0 ? 0 : paise / totalPaise,
              minHeight: 8,
              color: color,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(4)),
        ]),
      );
}
