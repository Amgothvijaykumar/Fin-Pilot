import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/banks.dart';
import '../core/csv_statement_parser.dart';
import 'widgets.dart';

/// Guides the user through adding a statement and shows what was read.
/// Closes with true if the user asks to see the payments.
class UploadPage extends StatefulWidget {
  const UploadPage({super.key, required this.app});
  final AppState app;

  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  bool _reading = false;
  int _attempts = 0;
  String? _error;
  ImportReport? _report;

  Future<void> _choose() async {
    try {
      final bytes = await widget.app.pickFile();
      if (bytes == null || !mounted) return;
      setState(() {
        _reading = true;
        _attempts++;
        _error = null;
        _report = null;
      });
      final report = await widget.app.importStatement(bytes, _askBank,
          askPassword: _askPassword);
      if (mounted) setState(() => _report = report);
    } on StatementFormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'This file could not be read. Choose a PDF or CSV bank statement.');
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<String?> _askPassword(bool wrong) async {
    if (!mounted) return null;
    return showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PasswordDialog(wrong: wrong));
  }

  Future<String?> _askBank() async {
    if (!mounted) return null;
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ListView(shrinkWrap: true, children: [
        ListTile(
            title: Text('Which bank is this from?',
                style: Theme.of(context).textTheme.titleLarge)),
        for (final b in banks)
          ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: Text(b),
              onTap: () => Navigator.pop(context, b)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_reading,
        child: Scaffold(
          appBar: AppBar(title: const Text('Add statement')),
          body: SafeArea(
            child: _reading
                ? const Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 24),
                      Text('Reading your statement…'),
                    ]),
                  )
                : ListView(
                    // A new list starts at the top, where the result is.
                    key: ValueKey(_attempts),
                    padding: const EdgeInsets.all(16),
                    children: _report == null ? _start(context) : _done(context)),
          ),
        ),
      );

  List<Widget> _start(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return [
      if (_error != null) ...[
        Card(
          color: scheme.errorContainer,
          child: ListTile(
            textColor: scheme.onErrorContainer,
            iconColor: scheme.onErrorContainer,
            leading: const Icon(Icons.error_outline),
            title: const Text('Nothing was added'),
            subtitle: Text(_error!),
          ),
        ),
        const SizedBox(height: 16),
      ],
      Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: scheme.outlineVariant)),
        child: InkWell(
          onTap: _choose,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Icon(Icons.upload_file, size: 56, color: scheme.primary),
              const SizedBox(height: 12),
              Text('Choose your statement', style: text.titleLarge),
              const SizedBox(height: 4),
              const Text('PDF or CSV'),
              const SizedBox(height: 20),
              FilledButton.icon(
                  onPressed: _choose,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Choose file')),
            ]),
          ),
        ),
      ),
      const SectionTitle('How it works'),
      const _Step(1, 'Download the statement from your bank or payment app.'),
      const _Step(2, 'Choose the file here. Adding it twice will not count it twice.'),
      const _Step(3, 'If the PDF is locked, type its password. It is not saved.'),
      const SectionTitle('Which statements work'),
      const Text(
          'Bank of Baroda, slice, PhonePe and most banks whose PDF has a table of '
          'dates and amounts. Scanned or photographed statements cannot be read.'),
      const SizedBox(height: 24),
      const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.lock_outline, size: 20),
        SizedBox(width: 12),
        Expanded(
            child: Text('The file is read on this phone and never uploaded. '
                'Account numbers are hidden before anything is saved.')),
      ]),
    ];
  }

  List<Widget> _done(BuildContext context) {
    final r = _report!;
    final text = Theme.of(context).textTheme;
    final check = r.unread > 0 || r.balanceMismatches > 0;
    return [
      const SizedBox(height: 16),
      Icon(check ? Icons.info_outline : Icons.check_circle_outline,
          size: 72, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 16),
      Text(
          r.added == 0
              ? 'Already up to date'
              : '${plural(r.added, 'payment')} added',
          style: text.headlineSmall,
          textAlign: TextAlign.center),
      const SizedBox(height: 4),
      Text('${r.bank}\n${dayLabel(r.from)} to ${dayLabel(r.to)}',
          textAlign: TextAlign.center),
      const SizedBox(height: 24),
      if (r.alreadySaved > 0)
        _Note(Icons.done_all, '${plural(r.alreadySaved, 'payment')} already saved',
            'These were not added again.'),
      if (r.sorted > 0)
        _Note(Icons.label_outline, '${plural(r.sorted, 'saved payment')} sorted',
            'They now have a category.'),
      if (r.unread > 0)
        _Note(Icons.warning_amber, '${plural(r.unread, 'row')} could not be read',
            'Compare your totals with the statement.'),
      if (r.balanceMismatches > 0)
        _Note(
            Icons.warning_amber,
            r.balanceMismatches == 1
                ? '1 balance does not add up'
                : '${r.balanceMismatches} balances do not add up',
            'A payment may be missing or wrong. Compare with the statement.'),
      const SizedBox(height: 16),
      FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('See payments')),
      const SizedBox(height: 12),
      OutlinedButton(
          onPressed: _choose, child: const Text('Add another statement')),
    ];
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.wrong});
  final bool wrong;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _open() {
    if (_password.text.isNotEmpty) Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('This PDF is locked'),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Type the password for this statement. The email or page you '
              'got it from usually explains it, for example part of your name and '
              'your date of birth.'),
          const SizedBox(height: 16),
          TextField(
            controller: _password,
            autofocus: true,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            onSubmitted: (_) => _open(),
            decoration: InputDecoration(
              labelText: 'PDF password',
              helperText: 'Used once and not saved.',
              errorText: widget.wrong
                  ? 'That did not work. Check capital letters and try again.'
                  : null,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hidden = !_hidden)),
            ),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: _open, child: const Text('Open')),
        ],
      );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 13, child: Text('$number')),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ]),
      );
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.title, this.detail);
  final IconData icon;
  final String title, detail;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Card(
            child: ListTile(
                leading: Icon(icon), title: Text(title), subtitle: Text(detail))),
      );
}
