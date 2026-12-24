import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/categorizer.dart';
import '../core/money.dart';
import '../core/payee.dart';
import '../core/txn.dart';
import 'payment_sheet.dart';
import 'theme.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December',
];

/// '2026-11' as 'November 2026'.
String monthLabel(String key) =>
    '${_months[int.parse(key.substring(5)) - 1]} ${key.substring(0, 4)}';

/// '2026-11' as 'Nov 2026'.
String shortMonth(String key) =>
    '${monthLabel(key).substring(0, 3)} ${key.substring(0, 4)}';

/// '24 Dec 2026'.
String dayLabel(DateTime d) =>
    '${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}';

String bankLabel(String bank) => bank.isEmpty ? 'Bank not set' : bank;

String plural(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';

IconData categoryIcon(String category) => switch (category) {
      'Food' => Icons.restaurant,
      'Groceries' => Icons.local_grocery_store_outlined,
      'Shopping' => Icons.shopping_bag_outlined,
      'Transport' => Icons.directions_car_outlined,
      'Bills' => Icons.receipt_long_outlined,
      'Rent' => Icons.home_outlined,
      'Healthcare' => Icons.medical_services_outlined,
      'Education' => Icons.school_outlined,
      'Entertainment' => Icons.movie_outlined,
      'Loans & EMI' => Icons.account_balance_outlined,
      people => Icons.people_outline,
      'Cash' => Icons.payments_outlined,
      'Salary' => Icons.work_outline,
      'Interest' => Icons.savings_outlined,
      'Refund' => Icons.undo,
      selfTransfer => Icons.swap_horiz,
      uncategorised => Icons.help_outline,
      _ => Icons.label_outline,
    };

class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        child: Icon(icon, size: 20));
  }
}

/// The app's mark, the same shape as the launcher icon.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: brandGreen,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Icon(Icons.account_balance_wallet_outlined,
            color: Colors.white, size: size * 0.55),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Row(children: [
          Expanded(
              child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// A tappable card that asks the user to do something.
class ActionCard extends StatelessWidget {
  const ActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: IconBadge(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        ),
      );
}

/// Shown on a tab that has nothing to show yet.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.onAdd,
  });
  final IconData icon;
  final String title, text;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(title,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.upload_file),
                label: const Text('Add statement')),
          ]),
        ),
      );
}

/// Month and bank choices that filter Dashboard and Activity.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final recent = app.months.take(2).toList();
    final older = app.months.skip(2).toList();
    final olderShown = !app.threeMonths && older.contains(app.month);
    return Wrap(spacing: 8, children: [
      for (final m in recent)
        ChoiceChip(
            label: Text(shortMonth(m)),
            selected: !app.threeMonths && app.month == m,
            onSelected: (_) => app.showMonth(m)),
      if (app.months.length > 1)
        ChoiceChip(
            label: Text(app.months.length == 2 ? '2 months' : '3 months'),
            selected: app.threeMonths,
            onSelected: (_) => app.showThreeMonths()),
      if (older.isNotEmpty)
        _Menu(
          tooltip: 'Choose an older month',
          label: olderShown ? shortMonth(app.month!) : 'Older',
          options: {for (final m in older) m: monthLabel(m)},
          selected: olderShown ? app.month! : '',
          isActive: olderShown,
          onSelected: app.showMonth,
        ),
      if (app.bankNames.length > 1)
        _Menu(
          tooltip: 'Choose a bank',
          label: app.bank == null ? 'All banks' : bankLabel(app.bank!),
          // A bank name can be empty, so "all" needs a value of its own.
          options: {
            _allBanks: 'All banks',
            for (final b in app.bankNames) b: bankLabel(b),
          },
          selected: app.bank ?? _allBanks,
          isActive: app.bank != null,
          onSelected: (b) => app.showBank(b == _allBanks ? null : b),
        ),
    ]);
  }

  static const _allBanks = '*';
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.tooltip,
    required this.label,
    required this.options,
    required this.selected,
    required this.isActive,
    required this.onSelected,
  });
  final String tooltip, label, selected;
  final bool isActive;
  final Map<String, String> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: tooltip,
        initialValue: selected,
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final e in options.entries)
            CheckedPopupMenuItem(
                value: e.key, checked: e.key == selected, child: Text(e.value)),
        ],
        child: Builder(builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          final color = isActive ? scheme.onPrimary : scheme.onSurface;
          return Container(
            // Lines up with the chips, which have 48 pixels to tap.
            constraints: const BoxConstraints(minHeight: 32),
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.only(left: 16, right: 8),
            decoration: BoxDecoration(
                color: isActive ? scheme.primary : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(24)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: color))),
              Icon(Icons.arrow_drop_down, color: color),
            ]),
          );
        }),
      );
}

/// A small rounded label.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.icon, this.color, this.onColor, this.onTap});
  final String text;
  final IconData? icon;
  final Color? color, onColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = onColor ?? scheme.onSecondaryContainer;
    return Material(
      color: color ?? scheme.secondaryContainer,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: onTap == null ? 4 : 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: ink),
              const SizedBox(width: 4),
            ],
            Flexible(
                child: Text(text,
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: ink))),
          ]),
        ),
      ),
    );
  }
}

/// A card with the usual space inside.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.color});
  final List<Widget> children;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

/// One payment. Tapping it opens the details.
class PaymentTile extends StatelessWidget {
  const PaymentTile({super.key, required this.app, required this.txn});
  final AppState app;
  final Txn txn;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        leading: IconBadge(categoryIcon(txn.category)),
        title: Text(payeeName(txn.description),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            [
              dayLabel(txn.date),
              if (txn.isLikely)
                'Likely ${txn.category}'
              else
                txn.needsReview ? 'Needs a category' : txn.category,
              if (app.unusual.contains(txn.key)) 'Unusually high',
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis),
        // Large amounts shrink instead of pushing the name off the row.
        trailing: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.32),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${txn.isCredit ? '+' : '-'}${formatInr(txn.amountPaise)}',
              style: amountStyle(Theme.of(context).textTheme.titleSmall)
                  ?.copyWith(color: txn.isCredit ? moneyIn(context) : null),
            ),
          ),
        ),
        onTap: () => showPayment(context, app, txn),
      );
}
