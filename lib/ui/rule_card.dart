import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/gov_rules.dart';
import '../core/rule_search.dart';
import 'widgets.dart';

/// One rule with its source. Only opening the source uses the internet, in the
/// phone's browser.
class RuleTile extends StatelessWidget {
  const RuleTile({super.key, required this.rule, required this.now});
  final GovRule rule;
  final DateTime now;

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(rule.url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // Explained below.
    }
    if (!opened) {
      messenger.showSnackBar(
          SnackBar(content: Text('Could not open the page. Its address is ${rule.url}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rule.title, style: text.titleSmall),
        const SizedBox(height: 4),
        Text(rule.text),
        const SizedBox(height: 8),
        Text('${rule.source} · checked ${dayLabel(DateTime.parse(rulesChecked))}',
            style: text.bodySmall),
        if (rule.isOld(now))
          Text('This may have changed since. Check the source.',
              style: text.bodySmall
                  ?.copyWith(color: scheme.error, fontWeight: FontWeight.w600)),
        TextButton.icon(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => _open(context),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Open source')),
      ]),
    );
  }
}

/// Every rule, with a search.
class RulesPage extends StatefulWidget {
  const RulesPage({super.key, required this.now});
  final DateTime now;

  @override
  State<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<RulesPage> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final shown = _search.trim().isEmpty ? govRules : findRules(_search, limit: 6);
    return Scaffold(
      appBar: AppBar(title: const Text('Government rules')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        TextField(
          onChanged: (v) => setState(() => _search = v),
          decoration: const InputDecoration(
              hintText: 'Search, such as "loan charges"', prefixIcon: Icon(Icons.search)),
        ),
        if (shown.isEmpty)
          const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('No rule in the app covers this yet.')),
        for (final r in shown) RuleTile(rule: r, now: widget.now),
      ]),
    );
  }
}
