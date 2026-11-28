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
    categories: defaultCategories,
    wallets: [
      Wallet(
        id: 'cash',
        name: 'Cash',
        type: WalletType.cash,
        openingBalance: rs(8000),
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
      expense('e1', 4580, 'food', 'Groceries at Imtiaz', at(0, 10, 15)),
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
