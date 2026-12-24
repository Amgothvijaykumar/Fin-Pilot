import 'package:flutter/material.dart';

import '../app_state.dart';
import 'widgets.dart';

/// The first screen of a new user. The name is optional.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, required this.app});
  final AppState app;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.app.finishWelcome(_name.text);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget point(IconData icon, String title, String detail) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(icon),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: text.titleSmall),
                Text(detail),
              ]),
            ),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 24),
          const Align(alignment: Alignment.centerLeft, child: BrandMark()),
          const SizedBox(height: 24),
          Text('Welcome to FinPilot AI', style: text.headlineMedium),
          const SizedBox(height: 8),
          Text('See where your money goes, from the statements you already have.',
              style: text.bodyLarge),
          const SizedBox(height: 32),
          point(Icons.upload_file, 'Add a bank statement',
              'Choose a PDF or CSV. There is no bank login.'),
          point(Icons.pie_chart_outline, 'See your spending',
              'Payments are read for you and sorted where possible.'),
          point(Icons.lock_outline, 'Kept private',
              'Your data stays on this phone and is encrypted.'),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _start(),
            decoration: const InputDecoration(
                labelText: 'Your name (optional)',
                helperText: 'Your full name helps spot transfers to yourself.',
                helperMaxLines: 2,
                counterText: ''),
          ),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: _saving ? null : _start, child: const Text('Get started')),
        ]),
      ),
    );
  }
}
