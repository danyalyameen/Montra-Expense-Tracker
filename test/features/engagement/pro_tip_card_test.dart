import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/engagement/presentation/pro_tip_card.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the tip folds away on X, with no question', (tester) async {
    final settings = InMemorySettingsStore({
      'first_opened': DateTime.now()
          .subtract(const Duration(days: 5))
          .toIso8601String(),
    });
    await tester.pumpApp(ledger: sampleLedger(), settings: settings);
    expect(find.byType(ProTipCard), findsOneWidget);
    expect(find.text('Get Pro'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Hide tip'));
    await tester.pump(const Duration(milliseconds: 160));
    // Halfway: still folding, nothing else on screen asked anything.
    expect(find.text('Get Pro'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Get Pro'), findsNothing);
    expect(settings.read('pro_tip_next'), isNotNull);
  });

  testWidgets('no tip in the first days', (tester) async {
    await tester.pumpApp(ledger: sampleLedger());
    expect(find.text('Get Pro'), findsNothing);
  });
}
