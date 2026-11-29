import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  const pkr = Currency.pkr;
  Money rs(int rupees) => Money(rupees * 100, pkr);

  RecurringRule rule({
    String id = 'netflix',
    DateTime? due,
    RecurringFrequency frequency = RecurringFrequency.monthly,
    int interval = 1,
    bool autoPost = true,
    TransactionType type = TransactionType.expense,
    int amount = 1100,
  }) => RecurringRule(
    id: id,
    name: 'Netflix',
    type: type,
    amount: rs(amount),
    walletId: 'cash',
    categoryId: 'subscriptions',
    frequency: frequency,
    interval: interval,
    nextDue: due ?? DateTime(2026, 9, 5),
    autoPost: autoPost,
  );

  group('RecurringRule schedule', () {
    test('monthly keeps the day, falling back to the month end', () {
      final r = rule(due: DateTime(2026, 1, 31));
      final feb = r.nextAfter(r.nextDue);
      expect(feb, DateTime(2026, 2, 28));
      // Back to the 31st once the month has one.
      expect(r.nextAfter(feb), DateTime(2026, 3, 31));
    });

    test('weekly, every-N and yearly schedules', () {
      expect(
        rule(frequency: RecurringFrequency.weekly)
            .nextAfter(DateTime(2026, 9, 5)),
        DateTime(2026, 9, 12),
      );
      expect(
        rule(interval: 3).nextAfter(DateTime(2026, 9, 5)),
        DateTime(2026, 12, 5),
      );
      expect(
        rule(frequency: RecurringFrequency.yearly)
            .nextAfter(DateTime(2026, 9, 5)),
        DateTime(2027, 9, 5),
      );
    });

    test('monthly cost normalises every frequency', () {
      expect(rule(amount: 1200).monthlyMinorUnits, 120000);
      expect(
        rule(
          frequency: RecurringFrequency.yearly,
          amount: 1200,
        ).monthlyMinorUnits,
        10000,
      );
      expect(
        rule(
          frequency: RecurringFrequency.weekly,
          amount: 120,
        ).monthlyMinorUnits,
        52000,
      );
    });
  });

  group('recurring processing', () {
    late LedgerCubit ledger;

    Future<void> setUpWith(List<RecurringRule> rules) async {
      ledger = LedgerCubit(
        InMemoryLedgerRepository(
          seed: sampleLedger(currency: pkr).copyWith(recurring: rules),
        ),
      );
      await Future<void>.delayed(Duration.zero);
    }

    tearDown(() => ledger.close());

    test('catches up every missed auto-recorded occurrence once', () async {
      await setUpWith([rule()]);
      final now = DateTime(2026, 11, 28);

      expect(await ledger.postDueRecurring(now), 3); // Sep 5, Oct 5, Nov 5
      expect(await ledger.postDueRecurring(now), 0); // nothing new

      final posted = ledger.repository.current.transactions
          .where((t) => t.note == 'Netflix')
          .map((t) => t.occurredAt)
          .toList();
      expect(posted, hasLength(3));
      expect(ledger.state.recurring.single.nextDue, DateTime(2026, 12, 5));
    });

    test(
      'rules that need confirmation are listed as due, not posted',
      () async {
        await setUpWith([rule(autoPost: false)]);
        final now = DateTime(2026, 9, 5, 18);

        expect(await ledger.postDueRecurring(now), 0);
        expect(ledger.state.recurringDue(now), hasLength(1));
      },
    );

    test('marking the same occurrence paid twice records it once', () async {
      await setUpWith([rule(autoPost: false)]);
      final due = ledger.state.recurring.single;
      await Future.wait([
        ledger.markRecurringPaid(due),
        ledger.markRecurringPaid(due),
      ]);
      expect(
        ledger.repository.current.transactions.where(
          (t) => t.note == 'Netflix',
        ),
        hasLength(1),
      );
    });

    test('skip moves on without recording', () async {
      await setUpWith([rule(autoPost: false)]);
      await ledger.skipRecurring(ledger.state.recurring.single);
      expect(ledger.state.recurring.single.nextDue, DateTime(2026, 10, 5));
      expect(
        ledger.repository.current.transactions.where(
          (t) => t.note == 'Netflix',
        ),
        isEmpty,
      );
    });
  });

  group('goals and debts', () {
    final now = DateTime(2026, 11, 28);
    final goal = Goal(
      id: 'g',
      name: 'Laptop',
      target: rs(300000),
      iconKey: 'freelance',
      color: CategoryColor.sky,
      createdAt: now,
      targetDate: DateTime(2027, 5),
    );

    test('progress and the monthly amount needed', () {
      final state = LedgerState(
        ready: true,
        snapshot: LedgerSnapshot(
          goals: [goal],
          goalContributions: [
            GoalContribution(
              id: 'c',
              goalId: 'g',
              amount: rs(60000),
              date: now,
            ),
          ],
        ),
      );
      expect(state.goalSaved(goal), rs(60000));
      expect(state.goalProgress(goal), closeTo(0.2, 0.0001));
      // 240,000 left over 6 months.
      expect(state.goalMonthlyNeeded(goal, now), rs(40000));
    });

    test('debt totals use what is still owed', () {
      final state = LedgerState(
        ready: true,
        snapshot: LedgerSnapshot(
          debts: [
            Debt(
              id: 'a',
              person: 'Ali',
              direction: DebtDirection.lent,
              amount: rs(10000),
              date: now,
            ),
            Debt(
              id: 'b',
              person: 'Sara',
              direction: DebtDirection.borrowed,
              amount: rs(5000),
              date: now,
            ),
          ],
          debtPayments: [
            DebtPayment(id: 'p', debtId: 'a', amount: rs(4000), date: now),
            DebtPayment(id: 'q', debtId: 'b', amount: rs(5000), date: now),
          ],
        ),
      );
      final totals = state.debtTotals(pkr);
      expect(totals.owedToMe, rs(6000));
      expect(totals.iOwe.isZero, isTrue);
      expect(state.debtSettled(state.debtById('b')!), isTrue);
    });
  });
}
