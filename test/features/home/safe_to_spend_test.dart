import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/home/domain/safe_to_spend.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const usd = Currency.usd;
  Money d(int dollars) => Money(dollars * 100, usd);
  final now = DateTime(2026, 11, 10, 12);

  LedgerState ledger({
    int income = 3000,
    int rent = 700,
    List<Goal> goals = const [],
  }) => LedgerState(
    ready: true,
    snapshot: LedgerSnapshot(
      categories: defaultCategories,
      wallets: [
        Wallet(
          id: 'w',
          name: 'Cash',
          type: WalletType.cash,
          openingBalance: d(0),
        ),
      ],
      transactions: [
        if (income > 0)
          LedgerTransaction(
            id: 'salary',
            type: TransactionType.income,
            amount: d(income),
            walletId: 'w',
            occurredAt: DateTime(2026, 11),
          ),
        LedgerTransaction(
          id: 'food',
          type: TransactionType.expense,
          amount: d(500),
          walletId: 'w',
          occurredAt: DateTime(2026, 11, 5),
        ),
      ],
      recurring: [
        RecurringRule(
          id: 'rent',
          name: 'Rent',
          type: TransactionType.expense,
          amount: d(rent),
          walletId: 'w',
          frequency: RecurringFrequency.monthly,
          nextDue: DateTime(2026, 11, 20),
        ),
      ],
      goals: goals,
    ),
  );

  test('nothing to plan with before any income', () {
    expect(SafeToSpend.compute(ledger(income: 0), now, usd), isNull);
  });

  test('what is left after bills and goals, per day left', () {
    final safe = SafeToSpend.compute(
      ledger(
        goals: [
          Goal(
            id: 'g',
            name: 'Laptop',
            target: d(1200),
            iconKey: 'shopping',
            color: CategoryColor.teal,
            createdAt: DateTime(2026, 10),
            targetDate: DateTime(2027, 5),
          ),
        ],
      ),
      now,
      usd,
    )!;
    // 3000 income - 500 spent - 700 rent - 200 a month for the laptop.
    expect(safe.leftThisMonth, d(1600));
    expect(safe.bills, d(700));
    expect(safe.goals, d(200));
    expect(safe.daysLeft, 21); // the 10th to the 30th
    expect(safe.perDay, const Money(7619, usd)); // 1600 / 21
    expect(safe.isOver, isFalse);
  });

  test('says when bills need more than is left', () {
    final safe = SafeToSpend.compute(ledger(rent: 3000), now, usd)!;
    expect(safe.isOver, isTrue);
    expect(safe.leftThisMonth, d(-500));
    expect(safe.perDay, d(0));
  });
}
