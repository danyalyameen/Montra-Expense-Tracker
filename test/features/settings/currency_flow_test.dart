import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('home shows the balance in the detected currency', (
    tester,
  ) async {
    await tester.pumpApp(country: 'PK');
    expect(find.bySemanticsLabel('Rs\u00A00.00'), findsOneWidget);
  });

  testWidgets('the eye button hides and shows amounts', (tester) async {
    await tester.pumpApp(country: 'PK');

    await tester.tap(find.bySemanticsLabel('Hide amounts'));
    await tester.pumpAndSettle();
    expect(find.text(AmountText.mask), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Show amounts'));
    await tester.pumpAndSettle();
    expect(find.text(AmountText.mask), findsNothing);
  });

  testWidgets('settings shows the detected currency and allows changing it', (
    tester,
  ) async {
    await tester.pumpApp(country: 'PK', initialLocation: AppRoutes.settings);
    expect(find.text('PKR'), findsOneWidget);
    expect(find.text('Pakistani Rupee · set for your region'), findsOneWidget);

    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    expect(find.text('SUGGESTED FOR YOUR REGION'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'euro');
    await tester.pumpAndSettle();
    expect(find.text('SUGGESTED FOR YOUR REGION'), findsNothing);
    await tester.tap(find.text('Euro'));
    await tester.pumpAndSettle();

    // Back on Settings with the manual choice.
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('EUR'), findsOneWidget);
    expect(find.text('Euro'), findsOneWidget);
  });

  testWidgets('currency search shows a message when nothing matches', (
    tester,
  ) async {
    await tester.pumpApp(initialLocation: AppRoutes.currency);
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('No currency matches "zzzz".'), findsOneWidget);
  });

  testWidgets('developer tools are hidden in production', (tester) async {
    const prodConfig = AppConfig(
      environment: AppEnvironment.prod,
      sentryDsn: '',
      posthogApiKey: '',
      posthogHost: '',
      supabaseUrl: '',
      supabaseAnonKey: '',
      revenueCatGoogleApiKey: '',
    );
    await tester.pumpApp(
      initialLocation: AppRoutes.settings,
      config: prodConfig,
    );
    expect(find.text('Component gallery'), findsNothing);
  });
}
