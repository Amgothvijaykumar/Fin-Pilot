import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'data/transaction_store.dart';
import 'ui/home_page.dart';
import 'ui/payments_page.dart';
import 'ui/plan_page.dart';
import 'ui/profile_page.dart';
import 'ui/theme.dart';
import 'ui/upload_page.dart';
import 'ui/welcome_page.dart';
import 'ui/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FinPilotApp(store: SqliteStore()));
}

class FinPilotApp extends StatefulWidget {
  const FinPilotApp({super.key, required this.store, this.pickFile});
  final TransactionStore store;

  /// Replaces the phone's file picker in tests.
  final Future<Uint8List?> Function()? pickFile;

  @override
  State<FinPilotApp> createState() => _FinPilotAppState();
}

class _FinPilotAppState extends State<FinPilotApp> {
  late final _app = widget.pickFile == null
      ? AppState(widget.store)
      : AppState(widget.store, pickFile: widget.pickFile!);

  @override
  void initState() {
    super.initState();
    _app.load();
  }

  @override
  void dispose() {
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
  PaymentFilter _filter = PaymentFilter.all;

  Future<void> _add() async {
    final seePayments = await Navigator.push(context,
        MaterialPageRoute<bool>(builder: (_) => UploadPage(app: widget.app)));
    if (seePayments == true && mounted) _payments(PaymentFilter.all);
  }

  void _payments(PaymentFilter filter) => setState(() {
        _filter = filter;
        _tab = 1;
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
                onSeePayments: () => _payments(PaymentFilter.all),
                onSortPayments: () => _payments(PaymentFilter.needsCategory),
                onCheckLikely: () => _payments(PaymentFilter.likely)),
            PaymentsPage(
                app: widget.app,
                filter: _filter,
                onFilter: (f) => setState(() => _filter = f),
                onAdd: _add),
            PlanPage(txns: widget.app.txns, onAdd: _add),
            ProfilePage(app: widget.app, onAdd: _add),
          ]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Home'),
              NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Payments'),
              NavigationDestination(
                  icon: Icon(Icons.shopping_bag_outlined),
                  selectedIcon: Icon(Icons.shopping_bag),
                  label: 'Plan'),
              NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile'),
            ],
          ),
        ),
      );
}
