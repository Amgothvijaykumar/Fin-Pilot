import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/phone_lock.dart';
import 'lock_page.dart';
import 'widgets.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.app, required this.onAdd});
  final AppState app;
  final VoidCallback onAdd;

  Future<void> _try(BuildContext context, Future<void> Function() action,
      [String? done]) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not save. Please try again.')));
    }
  }

  Future<void> _editName(BuildContext context) async {
    final name = await showDialog<String>(
        context: context, builder: (_) => _NameDialog(app.name));
    if (name != null && context.mounted) {
      await _try(context, () => app.saveName(name));
    }
  }

  Future<void> _setLock(BuildContext context, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    await _try(context, () async {
      final result = await app.setLock(on);
      final text = result == UnlockResult.unlocked
          ? 'App lock is ${on ? 'on' : 'off'}'
          : unlockProblem(result);
      if (text != null) messenger.showSnackBar(SnackBar(content: Text(text)));
    });
  }

  Future<bool> _confirm(
      BuildContext context, String title, String text, String action) async {
    final scheme = Theme.of(context).colorScheme;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(text),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel')),
              TextButton(
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(action)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _deleteBank(BuildContext context, BankData bank) async {
    final yes = await _confirm(
        context,
        'Remove ${bankLabel(bank.name)}?',
        'This deletes ${plural(bank.count, 'payment')} from this phone. To get '
            'them back, add the statements again.',
        'Remove');
    if (yes && context.mounted) {
      await _try(context, () => app.deleteBank(bank.name),
          '${bankLabel(bank.name)} removed');
    }
  }

  Future<void> _deleteAll(BuildContext context) async {
    final yes = await _confirm(
        context,
        'Delete everything?',
        'This removes your name, every payment and every category you set from '
            'this phone. It cannot be undone.',
        'Delete everything');
    if (!yes || !context.mounted) return;
    final navigator = Navigator.of(context);
    await _try(context, () async {
      await app.deleteEverything();
      // The welcome page is now behind this one.
      navigator.popUntil((route) => route.isFirst);
    });
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: app, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final saved = app.savedBanks;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: CircleAvatar(
              radius: 28,
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              child: app.name.isEmpty
                  ? const Icon(Icons.person)
                  : Text(app.name.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 24)),
            ),
            title: Text(app.name.isEmpty ? 'Add your name' : app.name,
                style: Theme.of(context).textTheme.titleLarge),
            subtitle: const Text('Saved only on this phone'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editName(context),
          ),
        ),
        SectionTitle('Your statements', action: 'Add', onAction: onAdd),
        Card(
          child: Column(children: [
            if (saved.isEmpty) const ListTile(title: Text('None added yet')),
            for (final b in saved)
              ListTile(
                leading: const IconBadge(Icons.account_balance_outlined),
                title: Text(bankLabel(b.name)),
                subtitle: Text('${plural(b.count, 'payment')}\n'
                    '${dayLabel(b.from)} to ${dayLabel(b.to)}'),
                isThreeLine: true,
                trailing: IconButton(
                    tooltip: 'Remove ${bankLabel(b.name)}',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteBank(context, b)),
              ),
          ]),
        ),
        const SectionTitle('Appearance'),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Phone')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {app.themeMode},
          onSelectionChanged: (s) => _try(context, () => app.saveTheme(s.first)),
        ),
        const SectionTitle('Privacy'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            SwitchListTile(
                secondary: const IconBadge(Icons.fingerprint),
                title: const Text('App lock'),
                subtitle: const Text(
                    'Ask for your fingerprint or phone PIN to open FinPilot.'),
                value: app.lockOn,
                onChanged: (on) => _setLock(context, on)),
            SwitchListTile(
                secondary: const IconBadge(Icons.gavel_outlined),
                title: const Text('Check government rules'),
                subtitle: const Text('Reads official sites in the background. Your payments '
                    'and questions are never sent.'),
                value: app.autoRules,
                onChanged: (on) => _try(context, () => app.setAutoRules(on))),
            const ListTile(
                leading: IconBadge(Icons.enhanced_encryption_outlined),
                title: Text('Encrypted on this phone'),
                subtitle: Text('Your payments are not sent anywhere.')),
            const ListTile(
                leading: IconBadge(Icons.visibility_off_outlined),
                title: Text('Account numbers hidden'),
                subtitle: Text('Long numbers and UPI IDs are masked before saving.')),
          ]),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
          onPressed: () => _deleteAll(context),
          icon: const Icon(Icons.delete_forever_outlined),
          label: const Text('Delete everything'),
        ),
      ]),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.name);
  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: _name,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (value) => Navigator.pop(context, value),
          decoration: const InputDecoration(
              labelText: 'Name',
              helperText: 'Your full name helps spot transfers to yourself.',
              helperMaxLines: 2,
              counterText: ''),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, _name.text),
              child: const Text('Save')),
        ],
      );
}
