import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

/// Income and expense totals for one period.
typedef PeriodTotals = ({Money income, Money expense});

final class LedgerState extends Equatable {
  const LedgerState({
    this.snapshot = const LedgerSnapshot(),
    this.ready = false,
  });

  final LedgerSnapshot snapshot;

  /// False until the first snapshot arrives; screens show skeletons.
  final bool ready;

  List<LedgerTransaction> get transactions => snapshot.transactions;
  List<Wallet> get wallets => snapshot.wallets;
  List<Category> get categories => snapshot.categories;
  List<Budget> get budgets => snapshot.budgets;

  Category? categoryById(String? id) {
    if (id == null) return null;
    for (final category in snapshot.categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  Wallet? walletById(String? id) {
    if (id == null) return null;
    for (final wallet in snapshot.wallets) {
      if (wallet.id == id) return wallet;
    }
    return null;
  }

  LedgerTransaction? transactionById(String id) {
    for (final transaction in snapshot.transactions) {
      if (transaction.id == id) return transaction;
    }
    return null;
  }

  List<Category> categoriesFor(TransactionType type) => [
    for (final category in snapshot.categories)
      if (category.type == type) category,
  ];

  /// Total across all wallets in [currency]. Amounts in other currencies are
  /// left out until multi-currency conversion arrives.
  Money balance(Currency currency) {
    var total = 0;
    for (final wallet in snapshot.wallets) {
      if (wallet.openingBalance.currency == currency) {
        total += wallet.openingBalance.minorUnits;
      }
    }
    for (final t in snapshot.transactions) {
      if (t.amount.currency != currency) continue;
      switch (t.type) {
        case TransactionType.income:
          total += t.amount.minorUnits;
        case TransactionType.expense:
          total -= t.amount.minorUnits;
        case TransactionType.transfer:
          break; // Moves money between wallets; the total is unchanged.
      }
    }
    return Money(total, currency);
  }

  Money walletBalance(Wallet wallet) {
    var total = wallet.openingBalance.minorUnits;
    final currency = wallet.openingBalance.currency;
    for (final t in snapshot.transactions) {
      if (t.amount.currency != currency) continue;
      final units = t.amount.minorUnits;
      if (t.walletId == wallet.id) {
        total += t.type == TransactionType.income ? units : -units;
      } else if (t.toWalletId == wallet.id) {
        total += units;
      }
    }
    return Money(total, currency);
  }

  List<LedgerTransaction> transactionsInMonth(DateTime month) {
    final start = monthOf(month);
    return [
      for (final t in snapshot.transactions)
        if (monthOf(t.occurredAt) == start) t,
    ];
  }

  PeriodTotals totalsForMonth(DateTime month, Currency currency) {
    var income = 0;
    var expense = 0;
    for (final t in transactionsInMonth(month)) {
      if (t.amount.currency != currency) continue;
      if (t.type == TransactionType.income) income += t.amount.minorUnits;
      if (t.type == TransactionType.expense) expense += t.amount.minorUnits;
    }
    return (income: Money(income, currency), expense: Money(expense, currency));
  }

  /// How much was spent in [categoryId] during [month].
  Money spentInCategory(String categoryId, DateTime month, Currency currency) {
    var total = 0;
    for (final t in transactionsInMonth(month)) {
      if (t.type == TransactionType.expense &&
          t.categoryId == categoryId &&
          t.amount.currency == currency) {
        total += t.amount.minorUnits;
      }
    }
    return Money(total, currency);
  }

  List<Budget> budgetsForMonth(DateTime month) => [
    for (final budget in snapshot.budgets)
      if (budget.month == monthOf(month)) budget,
  ];

  @override
  List<Object> get props => [snapshot, ready];
}

/// App-wide view of the ledger. Screens read derived values from
/// [LedgerState]; writes go through the repository.
class LedgerCubit extends Cubit<LedgerState> {
  LedgerCubit(this._repository) : super(const LedgerState()) {
    _subscription = _repository.watch().listen(
      (snapshot) => emit(LedgerState(snapshot: snapshot, ready: true)),
    );
  }

  final LedgerRepository _repository;
  late final StreamSubscription<LedgerSnapshot> _subscription;
  static const Uuid _uuid = Uuid();

  LedgerRepository get repository => _repository;

  /// The wallet new transactions go to by default. Creates a "Cash" wallet
  /// in [currency] the first time it is needed, so a new user can add an
  /// expense immediately without any setup.
  Future<Wallet> ensureDefaultWallet(Currency currency) async {
    final wallets = _repository.current.wallets;
    if (wallets.isNotEmpty) return wallets.first;
    final wallet = Wallet(
      id: _uuid.v4(),
      name: 'Cash',
      type: WalletType.cash,
      openingBalance: Money.zero(currency),
    );
    await _repository.saveWallet(wallet);
    return wallet;
  }

  Future<void> addWallet({
    required String name,
    required WalletType type,
    required Money openingBalance,
  }) => _repository.saveWallet(
    Wallet(
      id: _uuid.v4(),
      name: name,
      type: type,
      openingBalance: openingBalance,
    ),
  );

  Future<void> deleteTransaction(String id) =>
      _repository.deleteTransaction(id);

  Future<void> deleteBudget(String id) => _repository.deleteBudget(id);

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
