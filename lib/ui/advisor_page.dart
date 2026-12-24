import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/ask.dart';
import '../core/gov_rules.dart';
import '../core/money.dart';
import '../core/spending_plan.dart';
import 'home_page.dart' show AskBar;
import 'rule_card.dart';
import 'theme.dart';
import 'widgets.dart';

/// A question sent from Dashboard. Each one is a new object, so that asking the
/// same thing twice still works.
class Question {
  Question(this.text);
  final String text;
}

class AdvisorPage extends StatefulWidget {
  const AdvisorPage({super.key, required this.app, required this.onAdd, this.question});
  final AppState app;
  final VoidCallback onAdd;
  final Question? question;

  @override
  State<AdvisorPage> createState() => _AdvisorPageState();
}

class _AdvisorPageState extends State<AdvisorPage> {
  final _price = TextEditingController();
  final _balance = TextEditingController();
  final _scroll = ScrollController();
  final _checkCard = GlobalKey();
  int _savePercent = defaultSavePercent;
  String _asked = '', _item = '';
  Answer? _answer;
  String? _problem;
  PurchaseCheck? _check;

  /// The balance filled in from statements, until the user changes it.
  (int, DateTime)? _fromStatement;

  @override
  void initState() {
    super.initState();
    _fillBalance();
  }

  @override
  void didUpdateWidget(AdvisorPage old) {
    super.didUpdateWidget(old);
    _fillBalance();
    final question = widget.question;
    if (question != null && question != old.question) _ask(question.text);
  }

  @override
  void dispose() {
    _price.dispose();
    _balance.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _fillBalance() {
    final latest = latestBalance(widget.app.txns);
    if (latest == _fromStatement) return;
    // Never replaces something the user typed.
    final untouched = _balance.text.isEmpty ||
        _fromStatement != null && parsePaise(_balance.text) == _fromStatement!.$1;
    _fromStatement = latest;
    if (untouched) {
      _balance.text = latest == null ? '' : formatInr(latest.$1).substring(1);
    }
    _check = null;
  }

  void _ask(String text) {
    final app = widget.app;
    final result = answer(text,
        shown: app.visible, all: app.txns, period: periodLabel(app), book: app.rules);
    setState(() {
      _asked = text;
      _answer = result.wantsPrice ? null : result;
      if (result.wantsPrice) {
        _item = result.item;
        _price.text = result.pricePaise == null
            ? ''
            : formatInr(result.pricePaise!).substring(1);
        _check = null;
        _problem = null;
      }
    });
    if (result.wantsPrice && result.pricePaise != null) _work();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final card = _checkCard.currentContext;
      if (result.wantsPrice && card != null) {
        Scrollable.ensureVisible(card, duration: const Duration(milliseconds: 300));
      } else {
        _scroll.jumpTo(0);
      }
    });
  }

  void _work() {
    final price = parsePaise(_price.text), balance = parsePaise(_balance.text);
    final usual = widget.app.usual;
    setState(() {
      _check = null;
      if (price == null || price <= 0 || balance == null || usual == null) {
        _problem = 'Enter the price and the money you have now.';
      } else {
        _problem = null;
        _check = PurchaseCheck(usual, pricePaise: price, balancePaise: balance);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final usual = app.usual;
    final text = Theme.of(context).textTheme;
    final now = app.now();
    if (usual == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Advisor')),
        body: EmptyState(
            icon: Icons.auto_awesome_outlined,
            title: 'What can I spend?',
            text: 'Add a statement first. The answers are based on your usual income '
                'and spending.',
            onAdd: widget.onAdd),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Advisor')),
      // All cards are built at once, so a question can scroll to any of them.
      body: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AskBar(onAsk: _ask),
          if (_answer case final answer?) ...[
            const SizedBox(height: 12),
            Panel(children: [
              Text(_asked, style: text.labelLarge),
              const SizedBox(height: 6),
              Text(answer.text, style: text.bodyLarge),
              for (final r in answer.rules) RuleTile(rule: r, now: now),
            ]),
          ],
          const SizedBox(height: 16),
          _MonthlyPlan(
              usual: usual,
              savePercent: _savePercent,
              onSavePercent: (v) => setState(() => _savePercent = v)),
          const SizedBox(height: 16),
          Panel(key: _checkCard, children: [
            Text('Can I afford it?', style: text.titleLarge),
            if (_item.isNotEmpty) Text(_item, style: text.titleMedium),
            const SizedBox(height: 4),
            const Text('Checks a price against the money you have and your usual month.'),
            const SizedBox(height: 16),
            TextField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                decoration:
                    const InputDecoration(labelText: 'Price', prefixText: '₹ ')),
            const SizedBox(height: 12),
            TextField(
                controller: _balance,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onSubmitted: (_) => _work(),
                decoration: InputDecoration(
                    labelText: 'Money you have now',
                    prefixText: '₹ ',
                    helperMaxLines: 3,
                    helperText: _fromStatement == null
                        ? null
                        : 'Filled in from your statements up to '
                            '${dayLabel(_fromStatement!.$2)}. Change it if it is different '
                            'now.')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _work, child: const Text('Check')),
            if (_problem != null) ...[
              const SizedBox(height: 12),
              Text(_problem!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
          if (_check case final check?) ...[
            const SizedBox(height: 16),
            _Result(check: check, item: _item, now: now, book: app.rules),
          ],
          const SizedBox(height: 16),
          Panel(children: [
            Text('Government rules', style: text.titleLarge),
            const SizedBox(height: 4),
            Text('${app.rules.rules.length} rules on loans, tax, savings and insurance, '
                'last checked on ${dayLabel(app.rules.checked)}. They are searched on '
                'this phone, so your questions stay here.'),
            const SizedBox(height: 12),
            OutlinedButton(
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute<void>(builder: (_) => RulesPage(app: app))),
                child: const Text('See all rules')),
          ]),
          const SizedBox(height: 16),
          const Text(
              'These are estimates from your statements, not financial advice.',
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

/// The period shown on Dashboard, for use in a sentence.
String periodLabel(AppState app) => app.threeMonths
    ? 'the last ${app.months.length < 3 ? 2 : 3} months'
    : monthLabel(app.month!);

/// A label and an amount. The label wraps, and the amount stays whole.
class _Line extends StatelessWidget {
  const _Line(this.label, this.paise, {this.note, this.strong = false, this.minus = false});
  final String label;
  final int paise;
  final String? note;
  final bool strong, minus;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: strong ? text.titleMedium : text.bodyLarge),
            if (note != null) Text(note!, style: text.bodySmall),
          ]),
        ),
        const SizedBox(width: 12),
        Text('${minus ? '- ' : ''}${formatRupees(paise)}',
            style: amountStyle(strong ? text.titleMedium : text.bodyLarge)),
      ]),
    );
  }
}

class _MonthlyPlan extends StatelessWidget {
  const _MonthlyPlan(
      {required this.usual, required this.savePercent, required this.onSavePercent});
  final UsualMonth usual;
  final int savePercent;
  final ValueChanged<int> onSavePercent;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final limit = usual.wantsLimitPaise(savePercent);
    final over = usual.wantsPaise - limit;
    final top = usual.topWants.firstOrNull;
    return Panel(children: [
      Text('Your monthly plan', style: text.titleLarge),
      const SizedBox(height: 4),
      Text(usual.isPartial
          ? 'Based on part of a month, so it may be far off. Add a full month for a '
              'better plan.'
          : 'Based on your average for ${[
              for (final m in usual.months.take(3)) shortMonth(m),
            ].join(', ')}${usual.months.length > 3 ? ' and earlier' : ''}.'),
      const SizedBox(height: 16),
      Text(limit > 0 ? 'You can spend up to' : 'There is nothing left for wants',
          style: text.titleSmall),
      if (limit > 0)
        Text('${formatRupees(limit)} a month', style: text.headlineMedium),
      Text(limit > 0
          ? 'on wants: food outside, shopping and entertainment.'
          : 'Your needs, other payments and savings come to '
              '${formatRupees(-limit)} more than you receive.'),
      const SizedBox(height: 16),
      Text('Why', style: text.titleMedium),
      _Line('You receive', usual.incomePaise),
      _Line('Needs', usual.needsPaise,
          minus: true, note: 'Groceries, bills, rent, health, education, loans, transport'),
      _Line('Other payments', usual.otherPaise,
          minus: true, note: 'People, cash and payments without a category'),
      _Line('Savings ($savePercent%)', usual.savePaise(savePercent), minus: true),
      const Divider(),
      _Line(limit >= 0 ? 'Left for wants' : 'Missing each month', limit.abs(), strong: true),
      const SizedBox(height: 12),
      Text('How much do you want to save? $savePercent%', style: text.titleSmall),
      Slider(
          value: savePercent.toDouble(),
          max: 50,
          divisions: 10,
          label: '$savePercent%',
          onChanged: (v) => onSavePercent(v.round())),
      const SizedBox(height: 4),
      Text('How to get there', style: text.titleMedium),
      const SizedBox(height: 6),
      if (usual.incomePaise == 0)
        const _Point('No income was found. Add the statement of the account you are '
            'paid into.')
      else if (over <= 0)
        _Point('You usually spend ${formatRupees(usual.wantsPaise)} on wants, so you are '
            'inside this plan.')
      else ...[
        _Point('You usually spend ${formatRupees(usual.wantsPaise)} on wants. That is '
            '${formatRupees(over)} too much for this plan.'),
        if (top != null)
          _Point('Start with ${top.key}, your largest want at ${formatRupees(top.value)} a '
              'month. ${over <= top.value ? 'Bring it down to '
                  '${formatRupees(top.value - over)}.' : 'Cutting it is not enough by '
                  'itself, so also lower your savings goal or your needs.'}'),
        if (limit <= 0)
          const _Point('Move the slider to a smaller savings goal to see what is possible '
              'now.'),
      ],
      if (usual.incomePaise > 0 && usual.otherPaise * 5 > usual.spentPaise)
        const _Point('Many payments are to people or have no category. Sort them in '
            'Activity to make this more accurate.'),
    ]);
  }
}

class _Point extends StatelessWidget {
  const _Point(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.check_circle_outline,
              size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );
}

/// The answer to "Can I afford it?": first the item, then the emergency fund.
class _Result extends StatelessWidget {
  const _Result(
      {required this.check, required this.item, required this.now, required this.book});
  final RuleBook book;
  final PurchaseCheck check;
  final String item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final usual = check.usual;
    final answer = check.answer;
    final yes = answer == PurchaseAnswer.yes;
    final notEnough = answer == PurchaseAnswer.notEnough;
    final rules = {
      // Only a tax on this kind of item, not any rule that shares a word.
      ...book.find(item, limit: 1).where((r) => r.title.startsWith('GST on')),
      ...book.find('emergency reserve', limit: 1),
      if (notEnough) ...book.find('loan full cost charges apr', limit: 1),
      if (notEnough) ...book.find('repo rate loan increase', limit: 1),
    };
    return Panel(children: [
      Row(children: [
        CircleAvatar(
            backgroundColor: yes ? scheme.secondaryContainer : scheme.tertiaryContainer,
            foregroundColor:
                yes ? scheme.onSecondaryContainer : scheme.onTertiaryContainer,
            child: Icon(switch (answer) {
              PurchaseAnswer.yes => Icons.check,
              PurchaseAnswer.notEnough => Icons.hourglass_empty,
              _ => Icons.warning_amber,
            })),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
              switch (answer) {
                PurchaseAnswer.yes => 'Yes, you can pay for this now',
                PurchaseAnswer.usesReserve => 'You can pay, but it uses emergency money',
                PurchaseAnswer.leavesLittle => 'You can pay, but it leaves you very little',
                PurchaseAnswer.notEnough => 'Not enough money yet',
              },
              style: text.titleLarge),
        ),
      ]),
      const SizedBox(height: 16),
      _Line('Money you have', check.balancePaise),
      _Line('Price', check.pricePaise, minus: true),
      const Divider(),
      _Line(notEnough ? 'Still to save for this' : 'Left after paying', check.leftPaise.abs(),
          strong: true),
      const SizedBox(height: 8),
      Text('What this means', style: text.titleMedium),
      const SizedBox(height: 6),
      ...switch (answer) {
        PurchaseAnswer.yes => [
            const _Point('Your emergency money is still complete after paying.'),
          ],
        PurchaseAnswer.usesReserve => [
            _Point('${_covers()} It is safer to wait if you do not need this now.'),
          ],
        PurchaseAnswer.leavesLittle => [
            _Point('${_covers()} Wait until your next income, unless you need this now.'),
          ],
        PurchaseAnswer.notEnough => _howToPay(),
      },
      if (usual.isPartial)
        const _Point('This uses only part of a month, so treat it as a rough guess.'),
      const SizedBox(height: 8),
      ..._emergencyMoney(text),
      const SizedBox(height: 8),
      Text('Official guidance behind this', style: text.titleMedium),
      for (final r in rules) RuleTile(rule: r, now: now),
    ]);
  }

  String _covers() {
    final days = check.daysLeft;
    return 'You usually spend ${formatRupees(check.usual.spentPaise)} a month, so '
        '${formatRupees(check.leftPaise)} lasts '
        '${days == 0 ? 'less than a day' : 'about ${plural(days, 'day')}'}.';
  }

  List<Widget> _howToPay() {
    final months = check.monthsFor(check.shortPaise);
    final faster = check.monthsFor(check.shortPaise, withCut: true);
    final cut = check.cut;
    return [
      if (months != null)
        _Point('You usually keep ${formatRupees(check.usual.leftPaise)} a month, so you '
            'could pay in about ${plural(months, 'month')}. That would use all your money.')
      else
        const _Point('You spend as much as you receive or more, so there is nothing to '
            'save yet. Lower your spending first.'),
      if (cut != null && faster != null && (months == null || faster < months))
        _Point('Spend a quarter less on ${cut.$1} to keep ${formatRupees(cut.$2)} more a '
            'month. You could pay in about ${plural(faster, 'month')}.'),
      const _Point('A cheaper model or a used one lowers the price you need.'),
      const _Point('With an EMI you pay later but often pay more in total. Compare the '
          'full cost first.'),
    ];
  }

  /// A goal of its own, so that it is not mistaken for the cost of the item.
  List<Widget> _emergencyMoney(TextTheme text) {
    final short = check.reserveShortPaise;
    final months = check.monthsFor(short);
    return [
      Text('Your emergency money', style: text.titleMedium),
      const SizedBox(height: 4),
      const Text('A separate goal, for a job loss or a hospital bill. It is not part of the '
          'price.'),
      _Line('Goal', check.reservePaise,
          note: '${PurchaseCheck.reserveMonths} months × '
              '${formatRupees(check.usual.spentPaise)} usual spending'),
      _Line('You have now', check.balancePaise),
      _Line(short > 0 ? 'Still to build' : 'Free to spend above the goal',
          short > 0 ? short : check.canSpendPaise,
          strong: true),
      if (short > 0) ...[
        const SizedBox(height: 6),
        _Point(months == null
            ? 'You spend as much as you receive or more, so this cannot grow yet. Lower '
                'your spending first.'
            : 'At ${formatRupees(check.usual.leftPaise)} a month this takes about '
                '${plural(months, 'month')}. Start with one month of spending, '
                '${formatRupees(check.usual.spentPaise)}.'),
      ],
    ];
  }
}
