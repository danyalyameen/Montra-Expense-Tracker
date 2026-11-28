import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// The single source of truth for wallets, categories, transactions and
/// budgets.
///
/// Phase 1 uses an in-memory implementation; Phase 2 swaps in a Drift
/// (SQLite) implementation with the same contract, and Pro sync builds on it.
abstract interface class LedgerRepository {
  LedgerSnapshot get current;

  /// Emits the current snapshot, then every change.
  Stream<LedgerSnapshot> watch();

  /// Inserts or replaces by id, so retries never create duplicates.
  Future<void> saveTransaction(LedgerTransaction transaction);

  Future<void> deleteTransaction(String id);

  Future<void> saveWallet(Wallet wallet);

  Future<void> saveCategory(Category category);

  Future<void> saveBudget(Budget budget);

  Future<void> deleteBudget(String id);
}
