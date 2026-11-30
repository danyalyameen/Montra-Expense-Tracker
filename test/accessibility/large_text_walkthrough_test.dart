import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

void main() {
  /// The emulator walkthrough (integration_test/app_flow_test.dart) on the
  /// hardest screen: a small phone in dark mode with the largest text. Any
  /// layout overflow fails the test.
  testWidgets('small phone, dark, 2x text: the whole walkthrough fits', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpApp(size: const Size(360, 640), askAnalytics: true);
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Deny'));
    await tap(find.bySemanticsLabel('Add transaction'));
    await tap(find.bySemanticsLabel('Add expense'));
    await tester.enterText(find.byType(TextField).first, '2450');
    await tap(find.text('Category'));
    await tap(find.bySemanticsLabel('Food & Drinks'));
    await tester.enterText(find.byType(TextField).last, 'Lunch with team');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tap(find.bySemanticsLabel('Continue'));
    // The first transaction's success screen fits too, then closes.
    expect(find.text('Your first one is in'), findsOneWidget);
    await tap(find.text('Close'));
    expect(find.text('Dashboard'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lunch with team'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lunch with team'), findsWidgets);
    await tap(find.bySemanticsLabel('Plan'));
    await tap(find.bySemanticsLabel('Recurring'));
    await tap(find.bySemanticsLabel('Add recurring payment'));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Netflix');
    await tester.enterText(fields.at(1), '15.99');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tap(find.text('Category'));
    await tap(find.bySemanticsLabel('Subscriptions'));
    await tap(find.bySemanticsLabel('Save'));
    await tap(find.bySemanticsLabel('Transactions'));
    await tap(find.bySemanticsLabel('See your financial report'));
    await tap(find.bySemanticsLabel('Back'));
    await tester.scrollUntilVisible(
      find.text('Netflix'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Netflix'), findsWidgets);
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Search'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(find.bySemanticsLabel('Search'));
    await tester.enterText(find.byType(TextField), 'lunch');
    await tester.pumpAndSettle();
    expect(find.text('1 result'), findsOneWidget);
    await tap(find.bySemanticsLabel('Back'));
    await tap(find.bySemanticsLabel('Friends'));
    await tap(find.bySemanticsLabel('Home'));
    // Home kept its scroll position; the Profile avatar is at the top.
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Profile'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(find.bySemanticsLabel('Profile'));
  });
}
