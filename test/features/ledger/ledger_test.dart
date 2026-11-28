import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/transactions_filter_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

Money usd(num dollars) => Money((dollars * 100).round(), Currency.usd);

void main() {
  final now = DateTime(2026, 11, 28, 12);
  final state = LedgerState(snapshot: sampleLedger(now: now), ready: true);

  group('LedgerState', () {
    test('balance adds openings and income, subtracts expenses', () {
      // 100 + 1000 opening, +3000 salary, -45 food.
      expect(state.balance(Currency.usd), usd(4055));
    });

    test('ignores amounts in other currencies', () {
      expect(state.balance(Currency.eur), const Money.zero(Currency.eur));
    });

    test('monthly totals only count that month', () {
      final totals = state.totalsForMonth(now, Currency.usd);
      expect(totals.income, usd(3000));
      expect(totals.expense, usd(45));
      final previous = state.totalsForMonth(DateTime(2026, 10), Currency.usd);
      expect(previous.income.isZero, isTrue);
    });

    test('wallet balances follow transfers in and out', () {
      final snapshot = sampleLedger(now: now);
      final withTransfer = LedgerState(
        ready: true,
        snapshot: LedgerSnapshot(
          wallets: snapshot.wallets,
          categories: snapshot.categories,
          transactions: [
            ...snapshot.transactions,
            LedgerTransaction(
              id: 't-transfer',
              type: TransactionType.transfer,
              amount: usd(200),
              walletId: 'bank',
              toWalletId: 'cash',
              occurredAt: now,
            ),
          ],
        ),
      );
      final cash = withTransfer.walletById('cash')!;
      final bank = withTransfer.walletById('bank')!;
      expect(withTransfer.walletBalance(cash), usd(100 - 45 + 200));
      expect(withTransfer.walletBalance(bank), usd(1000 + 3000 - 200));
      // Transfers never change the total.
      expect(withTransfer.balance(Currency.usd), usd(4055));
    });

    test('spending per category for budgets', () {
      expect(state.spentInCategory('food', now, Currency.usd), usd(45));
      expect(state.spentInCategory('travel', now, Currency.usd).isZero, isTrue);
    });
  });

  group('LedgerCubit', () {
    test('creates a Cash wallet only when none exists', () async {
      final cubit = LedgerCubit(InMemoryLedgerRepository());
      await Future<void>.delayed(Duration.zero);
      final first = await cubit.ensureDefaultWallet(Currency.pkr);
      final second = await cubit.ensureDefaultWallet(Currency.pkr);
      expect(first.name, 'Cash');
      expect(first.openingBalance.currency, Currency.pkr);
      expect(second.id, first.id);
      expect(cubit.repository.current.wallets, hasLength(1));
      await cubit.close();
    });
  });

  group('TransactionsFilter', () {
    final transactions = state.transactions;

    test('filters by type', () {
      final filter = TransactionsFilter(
        month: now,
        type: TransactionType.expense,
      );
      expect(filter.apply(transactions).map((t) => t.id), ['t-food']);
    });

    test('sorts by amount and date', () {
      List<String> ids(TransactionSort sort) => TransactionsFilter(
        month: now,
        sort: sort,
      ).apply(transactions).map((t) => t.id).toList();

      expect(ids(TransactionSort.highest), ['t-salary', 't-food']);
      expect(ids(TransactionSort.lowest), ['t-food', 't-salary']);
      expect(ids(TransactionSort.newest), ['t-food', 't-salary']);
      expect(ids(TransactionSort.oldest), ['t-salary', 't-food']);
    });
  });
}
