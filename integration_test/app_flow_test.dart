// Runs on a real Android emulator in CI (.github/workflows/emulator.yml):
// the real app, real SQLite, real plugins. Fails on any uncaught error or
// layout overflow, and saves a screenshot of each step.
import 'dart:io' show Platform;

import 'package:expense_tracker/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Lets animations run in real time. `pumpAndSettle` would never return
  /// while a loading shimmer is on screen.
  Future<void> idle(WidgetTester tester, {int ms = 1500}) async {
    for (var waited = 0; waited < ms; waited += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    debugPrint('walkthrough: $name'); // progress in the CI log
    await idle(tester, ms: 300);
    await binding.takeScreenshot(name);
  }

  Future<void> tap(WidgetTester tester, Finder finder, {int ms = 1500}) async {
    await tester.ensureVisible(finder);
    await idle(tester, ms: 300);
    await tester.tap(finder);
    await idle(tester, ms: ms);
  }

  testWidgets('a new user records money and explores every tab', (
    tester,
  ) async {
    // The app installs its own error handler (crash reporting). Put the
    // test framework's back, so a failure is reported and ends the run
    // instead of being swallowed and leaving it hanging.
    final testErrorHandler = FlutterError.onError;
    await app.main();
    FlutterError.onError = testErrorHandler;
    await idle(tester, ms: 3000);
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    // First launch asks about anonymous analytics before anything else.
    expect(find.text('We value your privacy'), findsOneWidget);
    await shot(tester, '00-analytics-question');
    await tap(tester, find.text('Deny'));
    await shot(tester, '01-home-first-launch');

    // The liquid add menu, then a first expense.
    await tap(tester, find.bySemanticsLabel('Add transaction'));
    await shot(tester, '02-add-menu');
    await tap(tester, find.bySemanticsLabel('Add expense'));
    await tester.enterText(find.byType(TextField).first, '2450');
    await tap(tester, find.text('Category'));
    await shot(tester, '03-category-picker');
    await tap(tester, find.bySemanticsLabel('Food & Drinks'));
    await tester.enterText(find.byType(TextField).last, 'Lunch with team');
    FocusManager.instance.primaryFocus?.unfocus();
    await shot(tester, '04-add-expense');
    await tap(tester, find.bySemanticsLabel('Continue'), ms: 3000);
    // The first transaction has its own success screen.
    expect(find.text('Your first one is in'), findsOneWidget);
    await tap(tester, find.text('Close'));
    expect(find.text('Dashboard'), findsOneWidget);
    // On a small phone with large text the list is below the fold.
    await tester.scrollUntilVisible(
      find.text('Lunch with team'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await shot(tester, '05-home-after-first-expense');

    // A subscription due today is recorded straight away.
    await tap(tester, find.bySemanticsLabel('Plan'));
    await tap(tester, find.bySemanticsLabel('Recurring'));
    await shot(tester, '06-recurring-empty');
    await tap(tester, find.bySemanticsLabel('Add recurring payment'));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Netflix');
    await tester.enterText(fields.at(1), '15.99');
    FocusManager.instance.primaryFocus?.unfocus();
    await tap(tester, find.text('Category'));
    await tap(tester, find.bySemanticsLabel('Subscriptions'));
    await shot(tester, '07-recurring-form');
    await tap(tester, find.bySemanticsLabel('Save'), ms: 2500);
    await shot(tester, '08-recurring');

    // Transactions, search and the report.
    await tap(tester, find.bySemanticsLabel('Transactions'));
    await shot(tester, '09-transactions');
    await tap(tester, find.bySemanticsLabel('See your financial report'));
    await shot(tester, '10-report');
    await tap(tester, find.bySemanticsLabel('Back'));
    await tester.scrollUntilVisible(
      find.text('Netflix'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Search'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, find.bySemanticsLabel('Search'));
    await tester.enterText(find.byType(TextField), 'lunch');
    FocusManager.instance.primaryFocus?.unfocus();
    await idle(tester);
    expect(find.text('1 result'), findsOneWidget);
    await shot(tester, '11-search');
    await tap(tester, find.bySemanticsLabel('Back'));

    // Friends tab, then Profile from the avatar on Home.
    await tap(tester, find.bySemanticsLabel('Friends'));
    await shot(tester, '12-friends');
    await tap(tester, find.bySemanticsLabel('Home'));
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Profile'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, find.bySemanticsLabel('Profile'));
    await shot(tester, '13-profile');
  });
}
