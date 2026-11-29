import 'dart:async';

import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';

/// Keeps the ledger in memory, for tests and screenshots.
final class InMemoryLedgerRepository implements LedgerRepository {
  InMemoryLedgerRepository({LedgerSnapshot? seed})
    : _snapshot = sortSnapshot(
        seed ?? const LedgerSnapshot(categories: defaultCategories),
      );

  LedgerSnapshot _snapshot;
  final StreamController<LedgerSnapshot> _changes =
      StreamController<LedgerSnapshot>.broadcast();

  @override
  LedgerSnapshot get current => _snapshot;

  @override
  Stream<LedgerSnapshot> watch() async* {
    yield _snapshot;
    yield* _changes.stream;
  }

  void _emit(LedgerSnapshot next) {
    _snapshot = sortSnapshot(next);
    _changes.add(_snapshot);
  }

  static List<T> _upsert<T>(List<T> items, T item, String Function(T) id) => [
    for (final existing in items)
      if (id(existing) != id(item)) existing,
    item,
  ];

  static List<T> _without<T>(List<T> items, bool Function(T) remove) => [
    for (final item in items)
      if (!remove(item)) item,
  ];

  @override
  Future<void> replaceAll(LedgerSnapshot snapshot) async => _emit(snapshot);

  @override
  Future<void> deleteCategory(String id) async => _emit(
    _snapshot.copyWith(
      categories: _without(_snapshot.categories, (c) => c.id == id),
    ),
  );

  @override
  Future<void> saveTransaction(LedgerTransaction t) async => _emit(
    _snapshot.copyWith(
      transactions: _upsert(_snapshot.transactions, t, (x) => x.id),
    ),
  );

  @override
  Future<void> deleteTransaction(String id) async => _emit(
    _snapshot.copyWith(
      transactions: _without(_snapshot.transactions, (x) => x.id == id),
    ),
  );

  @override
  Future<void> saveWallet(Wallet wallet) async => _emit(
    _snapshot.copyWith(
      wallets: _upsert(_snapshot.wallets, wallet, (x) => x.id),
    ),
  );

  @override
  Future<void> saveCategory(Category category) async => _emit(
    _snapshot.copyWith(
      categories: _upsert(_snapshot.categories, category, (x) => x.id),
    ),
  );

  @override
  Future<void> saveBudget(Budget budget) async => _emit(
    _snapshot.copyWith(
      budgets: _upsert(_snapshot.budgets, budget, (x) => x.id),
    ),
  );

  @override
  Future<void> deleteBudget(String id) async => _emit(
    _snapshot.copyWith(budgets: _without(_snapshot.budgets, (x) => x.id == id)),
  );

  @override
  Future<void> saveRecurring(RecurringRule rule) async => _emit(
    _snapshot.copyWith(
      recurring: _upsert(_snapshot.recurring, rule, (x) => x.id),
    ),
  );

  @override
  Future<void> deleteRecurring(String id) async => _emit(
    _snapshot.copyWith(
      recurring: _without(_snapshot.recurring, (x) => x.id == id),
    ),
  );

  @override
  Future<void> saveGoal(Goal goal) async => _emit(
    _snapshot.copyWith(goals: _upsert(_snapshot.goals, goal, (x) => x.id)),
  );

  @override
  Future<void> deleteGoal(String id) async => _emit(
    _snapshot.copyWith(
      goals: _without(_snapshot.goals, (x) => x.id == id),
      goalContributions: _without(
        _snapshot.goalContributions,
        (x) => x.goalId == id,
      ),
    ),
  );

  @override
  Future<void> saveGoalContribution(GoalContribution contribution) async =>
      _emit(
        _snapshot.copyWith(
          goalContributions: _upsert(
            _snapshot.goalContributions,
            contribution,
            (x) => x.id,
          ),
        ),
      );

  @override
  Future<void> saveDebt(Debt debt) async => _emit(
    _snapshot.copyWith(debts: _upsert(_snapshot.debts, debt, (x) => x.id)),
  );

  @override
  Future<void> deleteDebt(String id) async => _emit(
    _snapshot.copyWith(
      debts: _without(_snapshot.debts, (x) => x.id == id),
      debtPayments: _without(_snapshot.debtPayments, (x) => x.debtId == id),
    ),
  );

  @override
  Future<void> saveDebtPayment(DebtPayment payment) async => _emit(
    _snapshot.copyWith(
      debtPayments: _upsert(_snapshot.debtPayments, payment, (x) => x.id),
    ),
  );
}

/// Canonical ordering shared by every repository: transactions newest
/// first, recurring payments soonest due first.
LedgerSnapshot sortSnapshot(LedgerSnapshot s) => s.copyWith(
  transactions: [...s.transactions]
    ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
  recurring: [...s.recurring]..sort((a, b) => a.nextDue.compareTo(b.nextDue)),
);
