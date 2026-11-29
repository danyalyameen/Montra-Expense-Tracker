import 'dart:async';

import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';

typedef _Change = (RecordKind, String, {bool deleted});

/// Records every change made through the app in the [ChangeLog], so the
/// cloud sync knows what to push, cascades and moves included. Changes
/// that come from the cloud go to the inner repository directly and are
/// not recorded again.
final class TrackedLedgerRepository implements LedgerRepository {
  TrackedLedgerRepository(this._inner, this._log, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final LedgerRepository _inner;
  final ChangeLog _log;
  final DateTime Function() _clock;
  final StreamController<void> _writes = StreamController.broadcast();

  /// Fires after each change made in the app (not ones pulled from the
  /// cloud), so sync can follow shortly after.
  Stream<void> get localWrites => _writes.stream;

  Future<void> _logged(
    Iterable<(RecordKind, String, {bool deleted})> changes,
  ) async {
    await _log.record(changes, _clock().toUtc());
    _writes.add(null);
  }

  /// For the sync engine: writes without recording.
  LedgerRepository get untracked => _inner;

  @override
  LedgerSnapshot get current => _inner.current;

  @override
  Stream<LedgerSnapshot> watch() => _inner.watch();

  Future<void> _then(Future<void> write, Iterable<_Change> changes) async {
    await write;
    await _logged(changes);
  }

  static _Change _upsert(RecordKind kind, String id) =>
      (kind, id, deleted: false);
  static _Change _delete(RecordKind kind, String id) =>
      (kind, id, deleted: true);

  @override
  Future<void> saveTransaction(LedgerTransaction t) =>
      _then(_inner.saveTransaction(t), [_upsert(RecordKind.transaction, t.id)]);

  @override
  Future<void> deleteTransaction(String id) => _then(
    _inner.deleteTransaction(id),
    [_delete(RecordKind.transaction, id)],
  );

  @override
  Future<void> saveWallet(Wallet w) =>
      _then(_inner.saveWallet(w), [_upsert(RecordKind.wallet, w.id)]);

  @override
  Future<void> saveCategory(Category c) =>
      _then(_inner.saveCategory(c), [_upsert(RecordKind.category, c.id)]);

  @override
  Future<void> saveBudget(Budget b) =>
      _then(_inner.saveBudget(b), [_upsert(RecordKind.budget, b.id)]);

  @override
  Future<void> deleteBudget(String id) =>
      _then(_inner.deleteBudget(id), [_delete(RecordKind.budget, id)]);

  @override
  Future<void> saveRecurring(RecurringRule r) =>
      _then(_inner.saveRecurring(r), [_upsert(RecordKind.recurring, r.id)]);

  @override
  Future<void> deleteRecurring(String id) =>
      _then(_inner.deleteRecurring(id), [_delete(RecordKind.recurring, id)]);

  @override
  Future<void> saveGoal(Goal g) =>
      _then(_inner.saveGoal(g), [_upsert(RecordKind.goal, g.id)]);

  @override
  Future<void> deleteGoal(String id) {
    final contributions = [
      for (final c in current.goalContributions)
        if (c.goalId == id) _delete(RecordKind.goalContribution, c.id),
    ];
    return _then(_inner.deleteGoal(id), [
      _delete(RecordKind.goal, id),
      ...contributions,
    ]);
  }

  @override
  Future<void> saveGoalContribution(GoalContribution c) => _then(
    _inner.saveGoalContribution(c),
    [_upsert(RecordKind.goalContribution, c.id)],
  );

  @override
  Future<void> saveDebt(Debt d) =>
      _then(_inner.saveDebt(d), [_upsert(RecordKind.debt, d.id)]);

  @override
  Future<void> deleteDebt(String id) {
    final payments = [
      for (final p in current.debtPayments)
        if (p.debtId == id) _delete(RecordKind.debtPayment, p.id),
    ];
    return _then(_inner.deleteDebt(id), [
      _delete(RecordKind.debt, id),
      ...payments,
    ]);
  }

  @override
  Future<void> saveDebtPayment(DebtPayment p) =>
      _then(_inner.saveDebtPayment(p), [_upsert(RecordKind.debtPayment, p.id)]);

  @override
  Future<void> deleteCategories(Set<String> ids, {String? moveTo}) async {
    final before = current;
    final movedTransactions = [
      for (final t in before.transactions)
        if (ids.contains(t.categoryId)) t.id,
    ];
    final movedRecurring = [
      for (final r in before.recurring)
        if (ids.contains(r.categoryId)) r.id,
    ];
    final touchedBudgets = [
      for (final b in before.budgets)
        if (ids.contains(b.categoryId)) b.id,
    ];
    await _inner.deleteCategories(ids, moveTo: moveTo);
    final after = current;
    final remainingBudgets = {for (final b in after.budgets) b.id};
    await _logged([
      for (final id in ids) _delete(RecordKind.category, id),
      for (final id in movedTransactions) _upsert(RecordKind.transaction, id),
      for (final id in movedRecurring) _upsert(RecordKind.recurring, id),
      for (final id in touchedBudgets)
        remainingBudgets.contains(id)
            ? _upsert(RecordKind.budget, id)
            : _delete(RecordKind.budget, id),
    ]);
  }

  @override
  Future<void> replaceAll(LedgerSnapshot snapshot) async {
    final before = {
      for (final (kind, record) in recordsOf(current)) (kind, recordId(record)),
    };
    await _inner.replaceAll(snapshot);
    final after = {
      for (final (kind, record) in recordsOf(snapshot))
        (kind, recordId(record)),
    };
    await _logged([
      for (final (kind, id) in before.difference(after)) _delete(kind, id),
      for (final (kind, id) in after) _upsert(kind, id),
    ]);
  }
}
