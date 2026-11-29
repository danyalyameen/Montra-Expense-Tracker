import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// The single source of truth for everything the user records.
///
/// Implementations: Drift/SQLite on the device (all users) and an
/// in-memory one for tests and screenshots. Pro cloud sync builds on top.
/// Every save is an upsert by id, so retries never create duplicates.
abstract interface class LedgerRepository {
  LedgerSnapshot get current;

  /// Emits the current snapshot, then every change.
  Stream<LedgerSnapshot> watch();

  Future<void> saveTransaction(LedgerTransaction transaction);

  /// Replaces all data at once, e.g. when restoring a backup.
  Future<void> replaceAll(LedgerSnapshot snapshot);
  Future<void> deleteTransaction(String id);

  Future<void> saveWallet(Wallet wallet);
  Future<void> saveCategory(Category category);

  /// Deletes [ids] in one go. Everything that used them (transactions,
  /// recurring payments, budgets) moves to [moveTo]; budgets that would
  /// clash with one already there are dropped.
  Future<void> deleteCategories(Set<String> ids, {String? moveTo});

  Future<void> saveBudget(Budget budget);
  Future<void> deleteBudget(String id);

  Future<void> saveRecurring(RecurringRule rule);
  Future<void> deleteRecurring(String id);

  Future<void> saveGoal(Goal goal);
  Future<void> deleteGoal(String id);
  Future<void> saveGoalContribution(GoalContribution contribution);

  Future<void> saveDebt(Debt debt);
  Future<void> deleteDebt(String id);
  Future<void> saveDebtPayment(DebtPayment payment);
}
