import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// A believable month of data in PKR for design review screenshots.
LedgerSnapshot demoLedger(DateTime now) {
  Money rs(int rupees) => Money(rupees * 100, Currency.pkr);
  DateTime at(int daysAgo, int hour, int minute) =>
      DateTime(now.year, now.month, now.day - daysAgo, hour, minute);

  LedgerTransaction expense(
    String id,
    int amount,
    String category,
    String note,
    DateTime when, {
    String wallet = 'cash',
  }) => LedgerTransaction(
    id: id,
    type: TransactionType.expense,
    amount: rs(amount),
    walletId: wallet,
    categoryId: category,
    note: note,
    occurredAt: when,
  );

  return LedgerSnapshot(
    categories: [
      ...defaultCategories,
      const Category(
        id: 'd-groceries',
        name: 'Groceries',
        type: TransactionType.expense,
        iconKey: 'groceries',
        color: CategoryColor.amber,
        parentId: 'food',
      ),
      const Category(
        id: 'd-chai',
        name: 'Chai & snacks',
        type: TransactionType.expense,
        iconKey: 'coffee',
        color: CategoryColor.amber,
        parentId: 'food',
      ),
      const Category(
        id: 'd-electricity',
        name: 'Electricity',
        type: TransactionType.expense,
        iconKey: 'bills',
        color: CategoryColor.violet,
        parentId: 'bills',
      ),
    ],
    wallets: [
      Wallet(
        id: 'cash',
        name: 'Cash',
        type: WalletType.cash,
        openingBalance: rs(160000),
      ),
      Wallet(
        id: 'bank',
        name: 'Meezan Bank',
        type: WalletType.bank,
        openingBalance: rs(120000),
      ),
      Wallet(
        id: 'card',
        name: 'Visa card',
        type: WalletType.card,
        openingBalance: rs(0),
      ),
    ],
    transactions: [
      ..._history(now, rs),
      expense('e1', 4580, 'd-groceries', 'Groceries at Imtiaz', at(0, 10, 15)),
      expense('e2', 650, 'transport', 'Careem to office', at(0, 8, 40)),
      expense(
        'e3',
        1100,
        'subscriptions',
        'Netflix',
        at(1, 21, 5),
        wallet: 'card',
      ),
      expense(
        'e4',
        8200,
        'bills',
        'Electricity bill',
        at(3, 12, 30),
        wallet: 'bank',
      ),
      LedgerTransaction(
        id: 'i2',
        type: TransactionType.income,
        amount: rs(25000),
        walletId: 'bank',
        categoryId: 'freelance',
        note: 'Logo design client',
        occurredAt: at(4, 16, 20),
      ),
      LedgerTransaction(
        id: 't1',
        type: TransactionType.transfer,
        amount: rs(10000),
        walletId: 'bank',
        toWalletId: 'cash',
        note: 'ATM withdrawal',
        occurredAt: at(6, 18, 0),
      ),
      expense(
        'e5',
        12500,
        'shopping',
        'Winter jacket',
        at(6, 19, 45),
        wallet: 'card',
      ),
      expense('e6', 3200, 'food', 'Dinner with family', at(6, 21, 10)),
      LedgerTransaction(
        id: 'i1',
        type: TransactionType.income,
        amount: rs(150000),
        walletId: 'bank',
        categoryId: 'salary',
        note: 'Monthly salary',
        occurredAt: DateTime(now.year, now.month, 1, 9),
      ),
    ],
    recurring: [
      RecurringRule(
        id: 'r-internet',
        name: 'Internet bill',
        type: TransactionType.expense,
        amount: rs(3500),
        walletId: 'bank',
        categoryId: 'bills',
        frequency: RecurringFrequency.monthly,
        nextDue: at(0, 9, 0),
      ),
      RecurringRule(
        id: 'r-rent',
        name: 'Rent',
        type: TransactionType.expense,
        amount: rs(45000),
        walletId: 'bank',
        categoryId: 'bills',
        frequency: RecurringFrequency.monthly,
        nextDue: at(-3, 9, 0),
        autoPost: true,
      ),
      RecurringRule(
        id: 'r-spotify',
        name: 'Spotify',
        type: TransactionType.expense,
        amount: rs(349),
        walletId: 'card',
        categoryId: 'subscriptions',
        frequency: RecurringFrequency.monthly,
        nextDue: at(-6, 9, 0),
        autoPost: true,
      ),
      RecurringRule(
        id: 'r-netflix',
        name: 'Netflix',
        type: TransactionType.expense,
        amount: rs(1100),
        walletId: 'card',
        categoryId: 'subscriptions',
        frequency: RecurringFrequency.monthly,
        nextDue: at(-12, 9, 0),
        autoPost: true,
        previousAmount: rs(950),
        priceChangedOn: at(18, 9, 0),
      ),
      RecurringRule(
        id: 'r-youtube',
        name: 'YouTube Premium',
        type: TransactionType.expense,
        amount: rs(479),
        walletId: 'card',
        categoryId: 'subscriptions',
        frequency: RecurringFrequency.monthly,
        nextDue: at(-2, 9, 0),
        autoPost: true,
        trialEndsOn: at(-2, 9, 0),
      ),
      RecurringRule(
        id: 'r-prime',
        name: 'Amazon Prime',
        type: TransactionType.expense,
        amount: rs(899),
        walletId: 'card',
        categoryId: 'subscriptions',
        frequency: RecurringFrequency.monthly,
        nextDue: at(-9, 9, 0),
        endsOn: at(-8, 9, 0),
      ),
      RecurringRule(
        id: 'r-salary',
        name: 'Salary',
        type: TransactionType.income,
        amount: rs(150000),
        walletId: 'bank',
        categoryId: 'salary',
        frequency: RecurringFrequency.monthly,
        nextDue: DateTime(now.year, now.month + 1, 1, 9),
        autoPost: true,
      ),
    ],
    goals: [
      Goal(
        id: 'g-umrah',
        name: 'Umrah',
        target: rs(600000),
        iconKey: 'travel',
        color: CategoryColor.cyan,
        createdAt: DateTime(now.year, now.month - 3),
        targetDate: DateTime(now.year, now.month + 8),
      ),
      Goal(
        id: 'g-laptop',
        name: 'New laptop',
        target: rs(300000),
        iconKey: 'freelance',
        color: CategoryColor.sky,
        createdAt: DateTime(now.year, now.month - 5),
        targetDate: DateTime(now.year, now.month + 2),
      ),
      Goal(
        id: 'g-emergency',
        name: 'Emergency fund',
        target: rs(500000),
        iconKey: 'health',
        color: CategoryColor.coral,
        createdAt: DateTime(now.year, now.month - 1),
      ),
    ],
    goalContributions: [
      GoalContribution(
        id: 'gc1',
        goalId: 'g-umrah',
        amount: rs(180000),
        date: at(10, 9, 0),
      ),
      GoalContribution(
        id: 'gc2',
        goalId: 'g-laptop',
        amount: rs(240000),
        date: at(20, 9, 0),
      ),
      GoalContribution(
        id: 'gc3',
        goalId: 'g-emergency',
        amount: rs(120000),
        date: at(5, 9, 0),
      ),
    ],
    debts: [
      Debt(
        id: 'd-ali',
        person: 'Ali Raza',
        direction: DebtDirection.lent,
        amount: rs(20000),
        date: at(12, 9, 0),
        dueDate: at(-5, 9, 0),
      ),
      Debt(
        id: 'd-sana',
        person: 'Sana',
        direction: DebtDirection.borrowed,
        amount: rs(15000),
        date: at(20, 9, 0),
        dueDate: at(2, 9, 0),
      ),
      Debt(
        id: 'd-hamza',
        person: 'Hamza',
        direction: DebtDirection.lent,
        amount: rs(8000),
        date: at(40, 9, 0),
      ),
    ],
    debtPayments: [
      DebtPayment(
        id: 'dp1',
        debtId: 'd-ali',
        amount: rs(5000),
        date: at(3, 9, 0),
      ),
      DebtPayment(
        id: 'dp2',
        debtId: 'd-hamza',
        amount: rs(8000),
        date: at(30, 9, 0),
      ),
    ],
    budgets: [
      Budget(
        id: 'b1',
        categoryId: 'food',
        limit: rs(20000),
        month: monthOf(now),
        alertPercent: 80,
      ),
      Budget(
        id: 'b2',
        categoryId: 'shopping',
        limit: rs(10000),
        month: monthOf(now),
        alertPercent: 80,
      ),
      Budget(
        id: 'b3',
        categoryId: 'transport',
        limit: rs(5000),
        month: monthOf(now),
      ),
    ],
  );
}

/// Five earlier months of salary, rent and everyday spending, varied a
/// little each month, so the report's history charts have something to show.
List<LedgerTransaction> _history(DateTime now, Money Function(int) rs) {
  const spending = [
    // (day, rupees, category, note)
    (2, 45000, 'bills', 'Rent'),
    (3, 6200, 'food', 'Groceries'),
    (6, 3500, 'bills', 'Internet bill'),
    (9, 2400, 'transport', 'Fuel'),
    (12, 7800, 'shopping', 'Clothes'),
    (15, 5400, 'food', 'Groceries'),
    (18, 9100, 'bills', 'Electricity bill'),
    (21, 2800, 'food', 'Dinner out'),
    (25, 1100, 'subscriptions', 'Netflix'),
    (27, 4300, 'food', 'Groceries'),
  ];
  return [
    for (var back = 1; back <= 5; back++) ...[
      LedgerTransaction(
        id: 'h$back-salary',
        type: TransactionType.income,
        amount: rs(150000),
        walletId: 'bank',
        categoryId: 'salary',
        note: 'Monthly salary',
        occurredAt: DateTime(now.year, now.month - back, 1, 9),
      ),
      for (final (i, (day, rupees, category, note)) in spending.indexed)
        LedgerTransaction(
          id: 'h$back-$i',
          type: TransactionType.expense,
          amount: rs(rupees + (back * 37 + i * 53) % 9 * 250),
          walletId: i.isEven ? 'bank' : 'cash',
          categoryId: category,
          note: note,
          occurredAt: DateTime(now.year, now.month - back, day, 13),
        ),
    ],
  ];
}
