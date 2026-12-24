import 'package:finpilot_ai/data/transaction_store.dart';
import 'package:finpilot_ai/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a new user is asked to import a statement', (tester) async {
    await tester.pumpWidget(FinPilotApp(store: MemoryStore()));
    await tester.pumpAndSettle();
    expect(find.text('Import statement'), findsOneWidget);
    expect(find.textContaining('stays on this phone'), findsOneWidget);
  });
}
