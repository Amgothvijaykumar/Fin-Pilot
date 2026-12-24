import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'data/phone_lock.dart';
import 'data/policy_updates.dart';
import 'data/transaction_store.dart';
import 'ui/advisor_page.dart';
import 'ui/home_page.dart';
import 'ui/lock_page.dart';
import 'ui/payments_page.dart';
import 'ui/profile_page.dart';
import 'ui/theme.dart';
import 'ui/upload_page.dart';
import 'ui/welcome_page.dart';
import 'ui/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FinPilotApp(
      store: SqliteStore(), policies: PolicyChecker(store: FilePolicyStore())));
}

class FinPilotApp extends StatefulWidget {
  const FinPilotApp(
      {super.key,
      required this.store,
      this.pickFile,
      this.askUnlock = askPhoneLock,
      this.policies,
      this.schedule = schedulePolicyCheck,
      this.now = DateTime.now});
  final TransactionStore store;

  /// Replaces the phone's file picker in tests.
  final Future<Uint8List?> Function()? pickFile;

  /// Replace the phone's unlock prompt, the internet, the background check and the
  /// clock in tests.
  final Future<UnlockResult> Function() askUnlock;
  final PolicyChecker? policies;
  final Future<void> Function(bool on) schedule;
  final DateTime Function() now;

  @override
  State<FinPilotApp> createState() => _FinPilotAppState();
}

class _FinPilotAppState extends State<FinPilotApp> with WidgetsBindingObserver {
  late final _app = AppState(widget.store,
      pickFile: widget.pickFile ?? AppState.choosePhoneFile,
      askUnlock: widget.askUnlock,
      policies: widget.policies,
      schedule: widget.schedule,
      now: widget.now);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _app.load().then((_) => _app.loadRules());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _app.left();
    if (state == AppLifecycleState.resumed) _app.returned();
  }

  /// While locked, Back leaves the app and does not reach the screens behind.
  @override
  Future<bool> didPopRoute() async {
    if (!_app.locked) return false;
    await SystemNavigator.pop();
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _app,
        builder: (context, _) => MaterialApp(
          title: 'FinPilot AI',
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: _app.themeMode,
          // Covers every screen and dialog, but keeps them as they were.
          builder: (context, child) {
            final locked = _app.locked && !_app.loading;
            return Stack(children: [
              Offstage(
                  offstage: locked,
                  child: ExcludeFocus(excluding: locked, child: child!)),
              if (locked) LockPage(app: _app),
            ]);
          },
          home: _app.loading
              ? const Scaffold(body: Center(child: BrandMark()))
              : _app.failed
                  ? _OpenFailed(onRetry: _app.load)
                  : _app.welcomed
                      ? _Tabs(app: _app)
                      : WelcomePage(app: _app),
        ),
      );
}

class _OpenFailed extends StatelessWidget {
  const _OpenFailed({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Could not open your saved payments.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ]),
          ),
        ),
      );
}

class _Tabs extends StatefulWidget {
  const _Tabs({required this.app});
  final AppState app;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  int _tab = 0;
  Question? _question;
  PaymentFilter _filter = PaymentFilter.all;

  Future<void> _add() async {
    final navigator = Navigator.of(context);
    final seePayments = await navigator.push(
        MaterialPageRoute<bool>(builder: (_) => UploadPage(app: widget.app)));
    if (seePayments != true || !mounted) return;
    // It may have been opened from the profile.
    navigator.popUntil((route) => route.isFirst);
    _payments(PaymentFilter.all);
  }

  void _profile() => Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => ProfilePage(app: widget.app, onAdd: _add)));

  void _ask(String text) => setState(() {
        _question = Question(text);
        _tab = 1;
      });

  void _payments(PaymentFilter filter) => setState(() {
        _filter = filter;
        _tab = 2;
      });

  @override
  Widget build(BuildContext context) => PopScope(
        // Back returns to Home before leaving the app.
        canPop: _tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _tab = 0);
        },
        child: Scaffold(
          body: IndexedStack(index: _tab, children: [
            HomePage(
                app: widget.app,
                onAdd: _add,
                onAsk: _ask,
                onProfile: _profile,
                onSortPayments: () => _payments(PaymentFilter.needsCategory),
                onCheckLikely: () => _payments(PaymentFilter.likely)),
            AdvisorPage(app: widget.app, onAdd: _add, question: _question),
            PaymentsPage(
                app: widget.app,
                filter: _filter,
                onFilter: (f) => setState(() => _filter = f),
                onAdd: _add),
          ]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            // Import opens over the other tabs and then returns to them.
            onDestinationSelected: (i) => i == 3 ? _add() : setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Dashboard'),
              NavigationDestination(
                  icon: Icon(Icons.auto_awesome_outlined),
                  selectedIcon: Icon(Icons.auto_awesome),
                  label: 'Advisor'),
              NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Activity'),
              NavigationDestination(
                  icon: Icon(Icons.upload_file_outlined), label: 'Import'),
            ],
          ),
        ),
      );
}
