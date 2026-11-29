import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

void main() {
  testWidgets('funnel: app opened, screens by pattern, first transaction', (
    tester,
  ) async {
    final analytics = RecordingAnalytics();
    await tester.pumpApp(analytics: analytics, country: 'PK');
    expect(analytics.names, contains(AnalyticsEvent.appOpened));

    await tester.tap(find.bySemanticsLabel('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '12');
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Food & Drinks'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pumpAndSettle();

    expect(analytics.screens, containsAll(['/home', '/add/:type']));
    final added = analytics.events.firstWhere(
      (e) => e.$1 == AnalyticsEvent.transactionAdded,
    );
    expect(added.$2, {'type': 'expense', 'receipt': false});
    expect(analytics.names, contains(AnalyticsEvent.firstTransactionAdded));
    // Never any amounts, notes or names.
    for (final (_, properties) in analytics.events) {
      expect(
        properties.values.whereType<String>().any((v) => v.contains('12')),
        isFalse,
      );
    }
  });

  group('first-launch analytics question', () {
    testWidgets('stays until answered, then Accept turns analytics on', (
      tester,
    ) async {
      final analytics = RecordingAnalytics()..enabled = false;
      final settings = InMemorySettingsStore();
      await tester.pumpApp(
        analytics: analytics,
        settings: settings,
        askAnalytics: true,
      );
      expect(find.text('Help us make Tilly better'), findsOneWidget);

      // Tapping outside does not close it.
      await tester.tapAt(const Offset(200, 120));
      await tester.pumpAndSettle();
      expect(find.text('Help us make Tilly better'), findsOneWidget);
      expect(settings.read(SettingsKeys.analytics), isNull);

      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(find.text('Help us make Tilly better'), findsNothing);
      expect(analytics.enabled, isTrue);
      expect(settings.read(SettingsKeys.analytics), 'true');
      expect(analytics.names, contains(AnalyticsEvent.appOpened));
    });

    testWidgets('Deny keeps analytics off and is not asked again', (
      tester,
    ) async {
      final analytics = RecordingAnalytics();
      final settings = InMemorySettingsStore();
      await tester.pumpApp(
        analytics: analytics,
        settings: settings,
        askAnalytics: true,
      );
      await tester.tap(find.text('Deny'));
      await tester.pumpAndSettle();
      expect(analytics.enabled, isFalse);
      expect(settings.read(SettingsKeys.analytics), 'false');

      await tester.pumpApp(analytics: analytics, settings: settings);
      expect(find.text('Help us make Tilly better'), findsNothing);
    });

    testWidgets('Profile has no analytics switch', (tester) async {
      await tester.pumpApp(
        size: const Size(390, 2000),
        initialLocation: AppRoutes.profile,
      );
      expect(find.text('Share anonymous usage'), findsNothing);
    });
  });
}
