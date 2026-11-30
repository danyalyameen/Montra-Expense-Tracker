import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/features/shell/presentation/add_menu.dart';
import 'package:expense_tracker/features/shell/presentation/glass_tab_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

void main() {
  group('navigation', () {
    testWidgets('phones get the floating tab bar with the add button', (
      tester,
    ) async {
      await tester.pumpApp();
      expect(find.byType(GlassTabBar), findsOneWidget);
      expect(find.bySemanticsLabel('Add transaction'), findsOneWidget);
      for (final tab in ['Home', 'Transactions', 'Plan', 'Profile']) {
        expect(find.bySemanticsLabel(tab), findsWidgets, reason: tab);
      }
    });

    testWidgets('tablets get a rail with an extended layout when wide', (
      tester,
    ) async {
      await tester.pumpApp(size: const Size(820, 1180));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(GlassTabBar), findsNothing);

      await tester.pumpApp(size: const Size(1366, 1024));
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);
    });

    testWidgets('tabs switch pages', (tester) async {
      await tester.pumpApp();
      expect(find.text('Dashboard'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Plan'));
      await tester.pumpAndSettle();
      expect(find.text("You don't have a budget"), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pumpAndSettle();
      expect(find.text('Not set up in this build'), findsOneWidget);

      // Profile opens from the avatar on Home.
      await tester.tap(find.bySemanticsLabel('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Free plan'), findsOneWidget);
    });

    testWidgets('page content starts at the leading gutter', (tester) async {
      await tester.pumpApp(initialLocation: AppRoutes.plan);
      expect(tester.getTopLeft(find.text('Planning')).dx, 16);
    });
  });

  group('home', () {
    testWidgets('a new user sees an empty state and zero balance', (
      tester,
    ) async {
      await tester.pumpApp(country: 'PK');
      expect(find.text('No transactions yet'), findsOneWidget);
      expect(find.bySemanticsLabel('Rs\u00A00.00'), findsWidgets);
    });

    testWidgets('shows balance, monthly totals and recent transactions', (
      tester,
    ) async {
      await tester.pumpApp(ledger: sampleLedger());
      expect(find.bySemanticsLabel(r'$4,055.00'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Food & Drinks'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('See all'));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('the eye button hides and shows every amount', (tester) async {
      await tester.pumpApp(ledger: sampleLedger());
      await tester.tap(find.bySemanticsLabel('Hide amounts'));
      await tester.pumpAndSettle();
      expect(find.text(AmountText.mask), findsWidgets);
      expect(find.bySemanticsLabel(r'$4,055.00'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Show amounts'));
      await tester.pumpAndSettle();
      expect(find.text(AmountText.mask), findsNothing);
    });
  });

  group('add transaction', () {
    Future<void> openAddExpense(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Add transaction'));
      await tester.pumpAndSettle();
      for (final label in ['Add income', 'Add expense', 'Add transfer']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      await tester.tap(find.bySemanticsLabel('Add expense'));
      await tester.pumpAndSettle();
    }

    testWidgets('each bubble pops out with its own haptic tick', (
      tester,
    ) async {
      final haptics = <String?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String?);
          }
          return null;
        },
      );
      await tester.pumpApp();
      await tester.tap(find.bySemanticsLabel('Add transaction'));
      await tester.pumpAndSettle();

      expect(
        haptics.where((h) => h == 'HapticFeedbackType.lightImpact'),
        hasLength(3),
      );
      expect(find.byType(GooLayer), findsOneWidget);
    });

    testWidgets('the add menu closes when tapping outside', (tester) async {
      await tester.pumpApp();
      await tester.tap(find.bySemanticsLabel('Add transaction'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 100));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Add expense'), findsNothing);
    });

    testWidgets('adds an expense and shows it on Home with confetti', (
      tester,
    ) async {
      final ledger = await tester.pumpApp(country: 'PK');
      await openAddExpense(tester);
      expect(find.text('How much?'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '12.50');
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Food & Drinks'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ConfettiBurst), findsOneWidget);
      await tester.pumpAndSettle();
      // The first transaction gets its own success screen.
      expect(find.text('Your first one is in'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(ledger.current.transactions, hasLength(1));
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Food & Drinks'), findsOneWidget);
      expect(find.bySemanticsLabel('-Rs\u00A012.50'), findsWidgets);
    });

    testWidgets('recent categories are one tap away', (tester) async {
      await tester.pumpApp(ledger: sampleLedger());
      await openAddExpense(tester);
      await tester.tap(find.bySemanticsLabel('Use Food & Drinks'));
      await tester.pumpAndSettle();
      expect(find.text('Food & Drinks'), findsWidgets); // in the picker field
      expect(find.text('Category'), findsNothing);
    });

    testWidgets('every new income is celebrated', (tester) async {
      await tester.pumpApp(ledger: sampleLedger());
      await tester.tap(find.bySemanticsLabel('Add transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add income'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '500');
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Salary'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final burst = tester.widget<ConfettiBurst>(find.byType(ConfettiBurst));
      expect(burst.colors, Celebration.incomePalette);
      await tester.pumpAndSettle();
    });

    testWidgets('explains what is missing instead of saving', (tester) async {
      final ledger = await tester.pumpApp();
      await openAddExpense(tester);
      await tester.tap(find.bySemanticsLabel('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Enter an amount'), findsOneWidget);
      expect(find.text('Choose a category'), findsOneWidget);
      expect(ledger.current.transactions, isEmpty);
    });
  });

  group('transactions', () {
    testWidgets('filter by type', (tester) async {
      await tester.pumpApp(
        ledger: sampleLedger(),
        initialLocation: AppRoutes.transactions,
      );
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Monthly salary'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Income').last);
      await tester.tap(find.bySemanticsLabel('Apply'));
      await tester.pumpAndSettle();

      expect(find.text('Groceries'), findsNothing);
      expect(find.text('Monthly salary'), findsOneWidget);
      expect(find.bySemanticsLabel('Filter, active'), findsOneWidget);
    });

    testWidgets('details show the facts and can delete', (tester) async {
      final ledger = await tester.pumpApp(ledger: sampleLedger());
      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();

      expect(find.text('Description'), findsOneWidget);
      // Regression: without a Scaffold, text falls back to Flutter's yellow
      // double-underlined debug style.
      final style = DefaultTextStyle.of(
        tester.element(find.text('Description')),
      ).style;
      expect(style.decoration, isNot(TextDecoration.underline));
      expect(find.bySemanticsLabel('Category: Food & Drinks'), findsOneWidget);
      expect(find.bySemanticsLabel('Wallet: Cash'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Delete transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Yes, remove'));
      await tester.pumpAndSettle();

      expect(ledger.current.transactions.map((t) => t.id), ['t-salary']);
      expect(find.text('Dashboard'), findsOneWidget);
    });

    testWidgets('edits a transaction from its details', (tester) async {
      final ledger = await tester.pumpApp(
        size: const Size(390, 1200),
        ledger: sampleLedger(),
      );
      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Edit expense'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
      // Prefilled with the current amount and description.
      expect(find.widgetWithText(TextField, '45'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Groceries'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, '45'), '60');
      await tester.tap(find.bySemanticsLabel('Save changes'));
      await tester.pumpAndSettle();

      final edited = ledger.current.transactions.singleWhere(
        (t) => t.id == 't-food',
      );
      expect(edited.amount.minorUnits, 6000);
      expect(ledger.current.transactions, hasLength(2));
      // Back on the details page, showing the new amount.
      expect(find.text('Description'), findsOneWidget);
    });
  });

  group('budget', () {
    testWidgets('creates a budget and shows what is left', (tester) async {
      final ledger = await tester.pumpApp(
        ledger: sampleLedger(),
        initialLocation: AppRoutes.plan,
      );
      await tester.tap(find.bySemanticsLabel('Create a budget'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '200');
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Food & Drinks'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Budget set'), findsOneWidget);
      expect(find.text('Set another budget'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(ledger.current.budgets, hasLength(1));
      expect(find.text('Food & Drinks'), findsOneWidget);
      // 200 limit, 45 spent.
      expect(find.bySemanticsLabel(r'$155.00'), findsOneWidget);
    });
  });

  group('profile', () {
    testWidgets('currency is detected and can be changed', (tester) async {
      await tester.pumpApp(country: 'PK', initialLocation: AppRoutes.profile);
      await tester.scrollUntilVisible(
        find.text('PKR'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('PKR'), findsOneWidget);
      expect(find.text('Pakistani Rupee, set for your region'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Currency'),

        200,

        scrollable: find.byType(Scrollable).first,
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      expect(find.text('Suggested for your region'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'euro');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Euro'));
      await tester.pumpAndSettle();

      expect(find.text('EUR'), findsOneWidget);
    });

    testWidgets('wallets page adds a wallet', (tester) async {
      final ledger = await tester.pumpApp(
        ledger: sampleLedger(),
        initialLocation: AppRoutes.wallets,
      );
      expect(find.text('Cash'), findsWidgets);
      expect(find.text('Bank'), findsWidgets);

      await tester.tap(find.bySemanticsLabel('Add new wallet'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Savings');
      await tester.tap(find.bySemanticsLabel('Save wallet'));
      await tester.pumpAndSettle();

      expect(ledger.current.wallets.map((w) => w.name), contains('Savings'));
    });

    testWidgets('developer tools are hidden in production', (tester) async {
      const prod = AppConfig(
        environment: AppEnvironment.prod,
        sentryDsn: '',
        posthogApiKey: '',
        posthogHost: '',
        supabaseUrl: '',
        supabaseAnonKey: '',
        revenueCatGoogleApiKey: '',
        firebaseApiKey: '',
        firebaseAppId: '',
        firebaseSenderId: '',
        firebaseProjectId: '',
      );
      await tester.pumpApp(config: prod, initialLocation: AppRoutes.profile);
      expect(find.text('Component gallery', skipOffstage: false), findsNothing);
    });

    testWidgets('appearance switches to dark', (tester) async {
      await tester.pumpApp(initialLocation: AppRoutes.profile);
      await tester.scrollUntilVisible(
        find.text('Appearance'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      final context = tester.element(find.text('Appearance').first);
      expect(Theme.of(context).brightness, Brightness.dark);
    });
  });

  testWidgets('home survives the largest text size on a small phone', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpApp(size: const Size(320, 640), ledger: sampleLedger());
    expect(tester.takeException(), isNull);
  });
}
