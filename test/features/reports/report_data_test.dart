import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/reports/domain/report_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const usd = Currency.usd;
  Money d(int dollars) => Money(dollars * 100, usd);
  final now = DateTime(2026, 11, 10, 12);

  LedgerTransaction tx(
    String id,
    TransactionType type,
    int dollars,
    DateTime at, {
    String? category,
  }) => LedgerTransaction(
    id: id,
    type: type,
    amount: d(dollars),
    walletId: 'w',
    categoryId: category,
    occurredAt: at,
  );

  final ledger = LedgerState(
    ready: true,
    snapshot: LedgerSnapshot(
      categories: defaultCategories,
      wallets: [
        Wallet(
          id: 'w',
          name: 'Cash',
          type: WalletType.cash,
          openingBalance: d(1000),
        ),
      ],
      transactions: [
        tx(
          'i1',
          TransactionType.income,
          2000,
          DateTime(2026, 11),
          category: 'salary',
        ),
        tx(
          'e1',
          TransactionType.expense,
          300,
          DateTime(2026, 11, 2),
          category: 'food',
        ),
        tx(
          'e2',
          TransactionType.expense,
          100,
          DateTime(2026, 11, 5),
          category: 'transport',
        ),
        tx(
          'e3',
          TransactionType.expense,
          100,
          DateTime(2026, 11, 9),
          category: 'food',
        ),
        // Previous month, for pace and history.
        tx(
          'o1',
          TransactionType.expense,
          800,
          DateTime(2026, 10, 3),
          category: 'food',
        ),
        tx(
          'o2',
          TransactionType.income,
          2000,
          DateTime(2026, 10),
          category: 'salary',
        ),
      ],
      recurring: [
        RecurringRule(
          id: 'rent',
          name: 'Rent',
          type: TransactionType.expense,
          amount: d(700),
          walletId: 'w',
          frequency: RecurringFrequency.monthly,
          nextDue: DateTime(2026, 11, 20),
        ),
        RecurringRule(
          id: 'gym',
          name: 'Gym',
          type: TransactionType.expense,
          amount: d(10),
          walletId: 'w',
          frequency: RecurringFrequency.weekly,
          nextDue: DateTime(2026, 11, 12),
        ),
      ],
    ),
  );

  final report = ReportData.compute(
    ledger,
    month: now,
    currency: usd,
    now: now,
  );

  test('cash flow summary and savings rate', () {
    expect(report.income, d(2000));
    expect(report.expense, d(500));
    expect(report.net, d(1500));
    expect(report.savingsRate, closeTo(0.75, 1e-9));
    expect(report.transactionCount, 4);
  });

  test('six months of history ending with the report month', () {
    expect(report.cashFlow, hasLength(6));
    expect(report.cashFlow.last.month, DateTime(2026, 11));
    expect(report.cashFlow[4].expense, d(800)); // October
    expect(report.cashFlow.first.month, DateTime(2026, 6));
  });

  test('spending by category with share of total, largest first', () {
    expect(report.categories.first.category?.id, 'food');
    expect(report.categories.first.amount, d(400));
    expect(report.categories.first.share, closeTo(0.8, 1e-9));
    expect(report.categories.last.share, closeTo(0.2, 1e-9));
  });

  test('daily running total and pace against last month', () {
    expect(report.dailySpend, hasLength(10)); // up to today
    expect(report.dailySpend[1], d(300));
    expect(report.dailySpend.last, d(500));
    // Last month had spent 800 by the 10th, so 500 is 37.5% less.
    expect(report.paceVsPreviousMonth, closeTo(-0.375, 1e-9));
    expect(report.averageDailySpend, d(50));
    expect(report.biggestExpense?.id, 'e1');
  });

  test('forecasts the end-of-month balance from bills and pace', () {
    final f = report.forecast!;
    expect(f.balanceNow, d(1000 + 2000 - 500 + 2000 - 800));
    // Rent once, gym on the 12th, 19th and 26th.
    expect(f.upcomingBills, d(700 + 30));
    expect(f.expectedIncome.isZero, isTrue);
    // $500 over 10 days = $50/day for 20 more days.
    expect(f.typicalSpending, d(1000));
    expect(f.projectedBalance, d(3700 - 730 - 1000));
  });

  test('unpaid bills that are already due still count against the month', () {
    final overdue = LedgerState(
      ready: true,
      snapshot: ledger.snapshot.copyWith(
        recurring: [
          RecurringRule(
            id: 'internet',
            name: 'Internet',
            type: TransactionType.expense,
            amount: d(40),
            walletId: 'w',
            frequency: RecurringFrequency.monthly,
            nextDue: DateTime(2026, 11, 8),
          ),
        ],
      ),
    );
    final f = ReportData.compute(
      overdue,
      month: now,
      currency: usd,
      now: now,
    ).forecast!;
    expect(f.upcomingBills, d(40));
  });

  test('subcategory spending counts under its main category', () {
    final withSub = LedgerState(
      ready: true,
      snapshot: ledger.snapshot.copyWith(
        categories: [
          ...ledger.snapshot.categories,
          const Category(
            id: 'groceries',
            name: 'Groceries',
            type: TransactionType.expense,
            iconKey: 'groceries',
            color: CategoryColor.amber,
            parentId: 'food',
          ),
        ],
        transactions: [
          ...ledger.snapshot.transactions,
          tx(
            'g1',
            TransactionType.expense,
            100,
            DateTime(2026, 11, 6),
            category: 'groceries',
          ),
        ],
      ),
    );
    final r = ReportData.compute(withSub, month: now, currency: usd, now: now);
    expect(r.categories.first.category?.id, 'food');
    expect(r.categories.first.amount, d(500)); // 300 + 100 + 100
    expect(
      r.categories.map((c) => c.category?.id),
      isNot(contains('groceries')),
    );
  });

  test('past months have no forecast', () {
    final october = ReportData.compute(
      ledger,
      month: DateTime(2026, 10),
      currency: usd,
      now: now,
    );
    expect(october.forecast, isNull);
    expect(october.dailySpend, hasLength(31));
  });
}
