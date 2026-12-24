import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../core/gov_rules.dart';
import '../core/policy_state.dart';
import 'widgets.dart';

/// Opens an official page, or shows its address if that is not possible.
Future<void> openOfficial(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    // Explained below.
  }
  if (!opened) {
    messenger.showSnackBar(
        SnackBar(content: Text('Could not open the page. Its address is $url')));
  }
}

/// One rule with its source. Opening the source uses the internet, in the
/// phone's browser.
class RuleTile extends StatelessWidget {
  const RuleTile({super.key, required this.rule, required this.now});
  final GovRule rule;
  final DateTime now;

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
        Text(
            '${rule.source} · ${rule.readByApp ? 'read by the app' : 'checked'} '
            '${dayLabel(rule.checked)}',
            style: text.bodySmall),
        if (rule.isOld(now))
          Text('This may have changed since. Check the source.',
              style: text.bodySmall
                  ?.copyWith(color: scheme.error, fontWeight: FontWeight.w600)),
        TextButton.icon(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => openOfficial(context, rule.url),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Open source')),
      ]),
    );
  }
}

/// Every rule, with a search, the checks of official sites, and new RBI documents.
class RulesPage extends StatefulWidget {
  const RulesPage({super.key, required this.app});
  final AppState app;

  @override
  State<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<RulesPage> {
  String _search = '';
  bool _looking = false;

  Future<void> _update() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _looking = true);
    final result = await widget.app.updateRules();
    if (mounted) setState(() => _looking = false);
    messenger.showSnackBar(SnackBar(
        content: Text(switch (result) {
      RulesUpdate.updated => 'Checked. Something new was found',
      RulesUpdate.same => 'Checked. Nothing has changed',
      RulesUpdate.partly => 'Checked, but not every site could be read',
      RulesUpdate.failed =>
        'Could not read the sites. The rules on this phone still work.',
    })));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.app,
        builder: (context, _) {
          final app = widget.app;
          final book = app.rules;
          final shown = _search.trim().isEmpty ? book.rules : book.find(_search, limit: 6);
          final searching = _search.trim().isNotEmpty;
          return Scaffold(
            appBar: AppBar(title: const Text('Government rules')),
            body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(
                    hintText: 'Search, such as "loan charges"',
                    prefixIcon: Icon(Icons.search)),
              ),
              const SizedBox(height: 12),
              if (!searching) ...[
                _Checks(app: app, looking: _looking, onCheck: _update),
                if (app.policy.news.isNotEmpty) _News(app: app),
                const SizedBox(height: 20),
                Text('All rules', style: Theme.of(context).textTheme.titleMedium),
              ],
              if (shown.isEmpty)
                const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text('No rule in the app covers this yet.')),
              for (final r in shown) RuleTile(rule: r, now: app.now()),
            ]),
          );
        },
      );
}

/// What the app reads by itself, and whether it worked.
class _Checks extends StatelessWidget {
  const _Checks({required this.app, required this.looking, required this.onCheck});
  final AppState app;
  final bool looking;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      children: [
        Text('Checks of official sites', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(app.autoRules
            ? 'The app looks for new RBI documents about once a day, and at the rest about '
                'once a week.'
            : 'Automatic checks are off. You can turn them on in your profile.'),
        for (final c in PolicyCheck.values)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(
                  app.policy.failed(c)
                      ? Icons.error_outline
                      : app.policy.worked[c] == null
                          ? Icons.schedule
                          : Icons.check_circle_outline,
                  size: 20,
                  color: app.policy.failed(c) ? scheme.error : scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.label),
                Text(_status(c), style: text.bodySmall),
              ])),
            ]),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
            onPressed: looking ? null : onCheck,
            icon: const Icon(Icons.refresh),
            label: Text(looking ? 'Checking…' : 'Check now')),
      ],
    );
  }

  String _status(PolicyCheck c) {
    final worked = app.policy.worked[c];
    final last = worked == null ? 'Not read yet' : 'Last read ${dayLabel(worked)}';
    return app.policy.failed(c)
        ? 'Could not read ${app.policy.unread[c] ?? 'the site'} on the last try. $last'
        : last;
  }
}

class _News extends StatefulWidget {
  const _News({required this.app});
  final AppState app;

  @override
  State<_News> createState() => _NewsState();
}

class _NewsState extends State<_News> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final news = widget.app.policy.news;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Panel(
        children: [
          Text('New from RBI', style: text.titleMedium),
          const SizedBox(height: 4),
          const Text('Titles only. The app has not read or explained these documents, and '
              'some may be missing.'),
          for (final n in _all ? news : news.take(3))
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(n.title, style: text.bodyMedium),
                subtitle: Text(dayLabel(n.date)),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => openOfficial(context, n.url)),
          if (news.length > 3 && !_all)
            TextButton(
                onPressed: () => setState(() => _all = true),
                child: Text('Show all ${news.length}')),
        ],
      ),
    );
  }
}
