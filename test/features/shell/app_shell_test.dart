import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('phones get a bottom navigation bar', (tester) async {
    await tester.pumpApp();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('tablets get a navigation rail', (tester) async {
    await tester.pumpApp(size: const Size(820, 1180));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('large screens get an extended rail', (tester) async {
    await tester.pumpApp(size: const Size(1366, 1024));

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
  });

  testWidgets('page content starts at the leading gutter', (tester) async {
    await tester.pumpApp();
    // 16dp phone gutter; regression test for titles drifting to the center.
    expect(tester.getTopLeft(find.text('Your money at a glance')).dx, 16);
  });

  testWidgets('tablet content is capped and aligned to the column', (
    tester,
  ) async {
    await tester.pumpApp(size: const Size(1366, 1024));
    final card = tester.getRect(find.text('Total balance'));
    final subtitle = tester.getRect(find.text('Your money at a glance'));
    // Title and card share the same leading edge inside the 960dp column.
    expect(subtitle.left, lessThanOrEqualTo(card.left));
    expect(subtitle.left, lessThan(1366 / 2));
  });

  testWidgets('switching tabs shows the matching page', (tester) async {
    await tester.pumpApp();
    expect(find.text('Your money at a glance'), findsOneWidget);

    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Monthly budgets per category'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
  });

  testWidgets('choosing Dark switches the app theme', (tester) async {
    await tester.pumpApp();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Appearance'));
    expect(Theme.of(context).brightness, Brightness.dark);
  });

  testWidgets('layout survives the largest allowed text size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpApp(size: const Size(320, 640), country: 'PK');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
