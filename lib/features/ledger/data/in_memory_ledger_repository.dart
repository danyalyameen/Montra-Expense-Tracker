import 'dart:async';

import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';

/// Keeps the ledger in memory. Data is lost when the app closes; replaced by
/// the Drift implementation in Phase 2.
final class InMemoryLedgerRepository implements LedgerRepository {
  InMemoryLedgerRepository({LedgerSnapshot? seed})
    : _snapshot = _sorted(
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

  static LedgerSnapshot _sorted(LedgerSnapshot snapshot) => LedgerSnapshot(
    wallets: snapshot.wallets,
    categories: snapshot.categories,
    transactions: [...snapshot.transactions]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
    budgets: snapshot.budgets,
  );

  void _emit(LedgerSnapshot next) {
    _snapshot = _sorted(next);
    _changes.add(_snapshot);
  }

  static List<T> _upsert<T>(List<T> items, T item, String Function(T) id) => [
    for (final existing in items)
      if (id(existing) != id(item)) existing,
    item,
  ];

  @override
  Future<void> saveTransaction(LedgerTransaction transaction) async => _emit(
    LedgerSnapshot(
      wallets: _snapshot.wallets,
      categories: _snapshot.categories,
      transactions: _upsert(_snapshot.transactions, transaction, (t) => t.id),
      budgets: _snapshot.budgets,
    ),
  );

  @override
  Future<void> deleteTransaction(String id) async => _emit(
    LedgerSnapshot(
      wallets: _snapshot.wallets,
      categories: _snapshot.categories,
      transactions: [
        for (final t in _snapshot.transactions)
          if (t.id != id) t,
      ],
      budgets: _snapshot.budgets,
    ),
  );

  @override
  Future<void> saveWallet(Wallet wallet) async => _emit(
    LedgerSnapshot(
      wallets: _upsert(_snapshot.wallets, wallet, (w) => w.id),
      categories: _snapshot.categories,
      transactions: _snapshot.transactions,
      budgets: _snapshot.budgets,
    ),
  );

  @override
  Future<void> saveCategory(Category category) async => _emit(
    LedgerSnapshot(
      wallets: _snapshot.wallets,
      categories: _upsert(_snapshot.categories, category, (c) => c.id),
      transactions: _snapshot.transactions,
      budgets: _snapshot.budgets,
    ),
  );

  @override
  Future<void> saveBudget(Budget budget) async => _emit(
    LedgerSnapshot(
      wallets: _snapshot.wallets,
      categories: _snapshot.categories,
      transactions: _snapshot.transactions,
      budgets: _upsert(_snapshot.budgets, budget, (b) => b.id),
    ),
  );

  @override
  Future<void> deleteBudget(String id) async => _emit(
    LedgerSnapshot(
      wallets: _snapshot.wallets,
      categories: _snapshot.categories,
      transactions: _snapshot.transactions,
      budgets: [
        for (final b in _snapshot.budgets)
          if (b.id != id) b,
      ],
    ),
  );
}
