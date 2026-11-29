import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/planning/presentation/planning_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day, 9);

  RecurringRule rent({DateTime? due, bool autoPost = false}) => RecurringRule(
    id: 'rent',
    name: 'Rent',
    type: TransactionType.expense,
    amount: const Money(50000, Currency.usd),
    walletId: 'bank',
    categoryId: 'bills',
    frequency: RecurringFrequency.monthly,
    nextDue: due ?? today,
    autoPost: autoPost,
  );

  testWidgets('the segmented control switches sections', (tester) async {
    await tester.pumpApp(initialLocation: AppRoutes.plan);
    expect(find.text("You don't have a budget"), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Goals'));
    await tester.pumpAndSettle();
    expect(find.text('Save for something'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Recurring'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing repeats yet'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Debts'));
    await tester.pumpAndSettle();
    expect(find.text('No debts tracked'), findsOneWidget);
  });

  testWidgets('create a goal, fill it, and celebrate', (tester) async {
    final ledger = await tester.pumpApp(
      initialLocation: AppRoutes.planSection(PlanningSection.goals),
    );
    await tester.tap(find.bySemanticsLabel('Create a goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'New laptop');
    await tester.enterText(find.byType(TextField).at(1), '1000');
    await tester.tap(find.bySemanticsLabel('Create goal'));
    await tester.pumpAndSettle();
    expect(find.text('Goal created'), findsOneWidget);
    // Free plan: one goal, so the next one is offered with Pro.
    expect(find.text('Set more goals with Pro'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(ledger.current.goals.single.name, 'New laptop');
    expect(find.text('New laptop'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Add money').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1000');
    await tester.tap(find.bySemanticsLabel('Add money').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ConfettiBurst), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Goal reached!'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Goal reached. Well done.'), findsOneWidget);
  });

  testWidgets('a due bill can be marked paid', (tester) async {
    final ledger = await tester.pumpApp(
      ledger: sampleLedger().copyWith(recurring: [rent()]),
      initialLocation: AppRoutes.planSection(PlanningSection.recurring),
    );
    expect(find.text('Due'), findsOneWidget);
    expect(find.text('Due today'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Mark paid'));
    await tester.pumpAndSettle();

    expect(
      ledger.current.transactions.where((t) => t.note == 'Rent'),
      hasLength(1),
    );
    expect(find.text('Due today'), findsNothing);
    expect(ledger.current.recurring.single.nextDue.isAfter(today), isTrue);
  });

  testWidgets('auto-recorded bills are posted when the app opens', (
    tester,
  ) async {
    final ledger = await tester.pumpApp(
      ledger: sampleLedger().copyWith(
        recurring: [
          rent(due: today.subtract(const Duration(days: 3)), autoPost: true),
        ],
      ),
    );
    expect(
      ledger.current.transactions.where((t) => t.note == 'Rent'),
      hasLength(1),
    );
  });

  group('subscriptions', () {
    RecurringRule netflix({
      DateTime? due,
      DateTime? trialEndsOn,
      Money? previousAmount,
    }) => RecurringRule(
      id: 'netflix',
      name: 'Netflix',
      type: TransactionType.expense,
      amount: const Money(1400, Currency.usd),
      walletId: 'cash',
      categoryId: 'subscriptions',
      frequency: RecurringFrequency.monthly,
      nextDue: due ?? today.add(const Duration(days: 10)),
      autoPost: true,
      trialEndsOn: trialEndsOn,
      previousAmount: previousAmount,
      priceChangedOn: previousAmount == null ? null : DateTime(2026, 11, 3),
    );

    testWidgets('a renewal later today is recorded on opening', (tester) async {
      final ledger = await tester.pumpApp(
        ledger: sampleLedger().copyWith(
          recurring: [
            netflix(due: DateTime(now.year, now.month, now.day, 23, 59)),
          ],
        ),
      );
      final charge = ledger.current.transactions.singleWhere(
        (t) => t.note == 'Netflix',
      );
      expect(charge.occurredAt.day, now.day);
    });

    testWidgets('a free trial can be cancelled before it charges', (
      tester,
    ) async {
      final end = today.add(const Duration(days: 2));
      final ledger = await tester.pumpApp(
        size: const Size(390, 1400),
        ledger: sampleLedger().copyWith(
          recurring: [netflix(due: end, trialEndsOn: end)],
        ),
        initialLocation: AppRoutes.planSection(PlanningSection.recurring),
      );
      expect(find.text('Free trials'), findsOneWidget);
      expect(find.text('Free trial ends in 2 days'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Cancel trial'));
      await tester.pumpAndSettle();

      expect(ledger.current.recurring.single.endsOn, isNotNull);
      expect(find.text('Free trials'), findsNothing);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.textContaining('Cancelling these saves you'), findsOneWidget);
    });

    testWidgets('a price rise shows, and editing records one', (tester) async {
      final ledger = await tester.pumpApp(
        size: const Size(390, 1400),
        ledger: sampleLedger().copyWith(recurring: [netflix()]),
        initialLocation: AppRoutes.planSection(PlanningSection.recurring),
      );
      expect(find.textContaining('% since'), findsNothing);

      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '14'), '17.5');
      await tester.tap(find.bySemanticsLabel('Save'));
      await tester.pumpAndSettle();

      final rule = ledger.current.recurring.single;
      expect(rule.amount, const Money(1750, Currency.usd));
      expect(rule.previousAmount, const Money(1400, Currency.usd));
      expect(find.textContaining('25% since'), findsOneWidget);
    });
  });

  testWidgets('home lists payments coming up this week', (tester) async {
    await tester.pumpApp(
      ledger: sampleLedger().copyWith(
        recurring: [rent(due: today.add(const Duration(days: 2)))],
      ),
    );
    expect(find.text('Upcoming payments'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('In 2 days'), findsOneWidget);
  });

  testWidgets('track a loan and its repayments', (tester) async {
    final ledger = await tester.pumpApp(
      initialLocation: AppRoutes.planSection(PlanningSection.debts),
    );
    await tester.tap(find.bySemanticsLabel('Add a debt'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Ali');
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pumpAndSettle();

    expect(ledger.current.debts.single.person, 'Ali');
    expect(find.text('Owed to you'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$100.00'), findsWidgets);

    await tester.tap(find.text('Ali'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record money received'));
    await tester.pumpAndSettle();

    // Can't record more than is owed.
    await tester.enterText(find.byType(TextField).last, '150');
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('more than the'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '40');
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pumpAndSettle();

    expect(ledger.current.debtPayments.single.amount.minorUnits, 4000);
    expect(find.bySemanticsLabel(r'$60.00'), findsWidgets);
  });
}
