import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/phone_lock.dart';
import 'widgets.dart';

/// Why the phone did not unlock, or null if there is nothing to explain.
String? unlockProblem(UnlockResult result) => switch (result) {
      UnlockResult.noPhoneLock =>
        "Your phone has no screen lock. Set a PIN or fingerprint in the phone's "
            'settings first.',
      UnlockResult.tooManyTries =>
        'Too many tries. Lock your phone, unlock it with your PIN, then try again.',
      UnlockResult.unlocked || UnlockResult.cancelled => null,
    };

/// Covers the whole app until the user unlocks it.
class LockPage extends StatefulWidget {
  const LockPage({super.key, required this.app});
  final AppState app;

  @override
  State<LockPage> createState() => _LockPageState();
}

class _LockPageState extends State<LockPage> {
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    final result = await widget.app.unlock();
    if (mounted) setState(() => _problem = unlockProblem(result));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const BrandMark(),
              const SizedBox(height: 24),
              Text('FinPilot is locked',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(_problem ?? 'Use your fingerprint or phone PIN to open it.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton.icon(
                  onPressed: _unlock,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Unlock')),
            ]),
          ),
        ),
      );
}
