import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/planning/presentation/planning_page.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final seed = LedgerSnapshot(
  categories: defaultCategories,
  goals: [
    Goal(
      id: 'g',
      name: 'Laptop',
      target: const Money(300000, Currency.usd),
      iconKey: 'freelance',
      color: CategoryColor.sky,
      createdAt: DateTime(2026, 11),
    ),
  ],
);

void main() {
  testWidgets('a second goal on the free plan opens the paywall', (
    tester,
  ) async {
    await tester.pumpApp(
      initialLocation: AppRoutes.planSection(PlanningSection.goals),
      ledger: seed,
    );
    await tester.tap(find.text('Create a goal'));
    await tester.pumpAndSettle();
    expect(find.text('New goal'), findsNothing);
    expect(find.textContaining('Pro'), findsWidgets);
    expect(find.text('Unlimited budgets, goals and debts'), findsOneWidget);
  });

  testWidgets('Pro has no limit', (tester) async {
    await tester.pumpApp(
      initialLocation: AppRoutes.planSection(PlanningSection.goals),
      ledger: seed,
      subscriptions: FakeSubscriptions(pro: true),
    );
    await tester.tap(find.text('Create a goal'));
    await tester.pumpAndSettle();
    expect(find.text('New goal'), findsOneWidget);
  });
}
