import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/cloud_store.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';

final class SyncReport extends Equatable {
  const SyncReport({
    required this.pushed,
    required this.pulled,
    required this.applied,
    this.receiptsToFetch = const {},
  });

  final int pushed;
  final int pulled;

  /// Pulled records that changed something on this device.
  final int applied;

  /// Transactions with a receipt photo in the cloud but not on this device.
  final Set<String> receiptsToFetch;

  @override
  List<Object> get props => [pushed, pulled, applied, receiptsToFetch];
}

/// Two-way sync between this device and the cloud.
///
/// Push: every change in the outbox, its current JSON or a tombstone. The
/// server keeps the newest version of each record (last write wins by the
/// time it was changed on its device). Pull: everything the server stored
/// since the last sync, with a few minutes' overlap so a late commit is
/// never missed; re-pulled records are no-ops. A local change newer than
/// the pulled version wins and goes up on the next push.
///
/// The first sync on a device uploads everything on it, so signing in on a
/// new phone merges both sides instead of overwriting either.
class SyncEngine {
  SyncEngine({
    required this._repository,
    required this._log,
    required this._cloud,
    required this._settings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const int pushBatch = 500;
  static const int pullPage = 1000;
  static const Duration overlap = Duration(minutes: 5);

  final TrackedLedgerRepository _repository;
  final ChangeLog _log;
  final CloudStore _cloud;
  final SettingsStore _settings;
  final DateTime Function() _clock;

  LedgerRepository get _local => _repository.untracked;

  /// Clears this phone's records and pending changes without telling the
  /// cloud, so another account can start from its own data.
  Future<void> eraseLocal() async {
    for (var batch = await _log.pending(); batch.isNotEmpty;) {
      await _log.clear(batch);
      batch = await _log.pending();
    }
    await _local.replaceAll(
      const LedgerSnapshot(categories: defaultCategories),
    );
    await _settings.write(SettingsKeys.syncCursor, null);
  }

  Future<SyncReport> sync() async {
    final cursorText = _settings.read(SettingsKeys.syncCursor);
    if (cursorText == null) {
      await _log.record([
        for (final (kind, record) in recordsOf(_local.current))
          (kind, recordId(record), deleted: false),
      ], _clock().toUtc());
    }

    final pushed = await _push();
    final receipts = <String>{};
    final (pulled, applied, newest) = await _pull(
      receipts,
      cursorText == null
          ? DateTime.utc(1970)
          : DateTime.parse(cursorText).subtract(overlap),
    );

    await _settings.write(
      SettingsKeys.syncCursor,
      (newest ?? (cursorText == null ? _clock().toUtc() : null))
              ?.toIso8601String() ??
          cursorText,
    );
    return SyncReport(
      pushed: pushed,
      pulled: pulled,
      applied: applied,
      receiptsToFetch: receipts,
    );
  }

  Future<int> _push() async {
    var pushed = 0;
    // Bounded, in case entries keep changing while being pushed.
    for (var round = 0; round < 1000; round++) {
      final batch = await _log.pending();
      if (batch.isEmpty) break;
      final snapshot = _local.current;
      await _cloud.push([for (final c in batch) _outgoing(c, snapshot)]);
      await _log.clear(batch);
      pushed += batch.length;
      if (batch.length < pushBatch) break;
    }
    return pushed;
  }

  OutgoingRecord _outgoing(PendingChange change, LedgerSnapshot snapshot) {
    final record = change.deleted
        ? null
        : _find(snapshot, change.kind, change.id);
    return OutgoingRecord(
      kind: change.kind,
      id: change.id,
      // Gone since it was recorded: it was deleted after all.
      data: record == null ? null : RecordCodec.encode(record),
      deleted: record == null,
      updatedAt: change.changedAt,
    );
  }

  Future<(int, int, DateTime?)> _pull(
    Set<String> receipts,
    DateTime since,
  ) async {
    var pulled = 0;
    var applied = 0;
    var afterSeq = 0;
    DateTime? newest;
    for (var page = 0; page < 10000; page++) {
      final rows = await _cloud.pull(since: since, afterSeq: afterSeq);
      // Wallets and categories before what refers to them.
      final ordered = [...rows]
        ..sort((a, b) => a.kind.index.compareTo(b.kind.index));
      for (final row in ordered) {
        if (await _apply(row)) applied++;
        if (row.kind == RecordKind.transaction &&
            !row.deleted &&
            row.data?['hasReceipt'] == true) {
          final local = _find(_local.current, row.kind, row.id);
          if (local is LedgerTransaction && local.receiptPath == null) {
            receipts.add(row.id);
          }
        }
        if (newest == null || row.serverUpdatedAt.isAfter(newest)) {
          newest = row.serverUpdatedAt;
        }
      }
      pulled += rows.length;
      if (rows.length < pullPage) break;
      afterSeq = rows.map((r) => r.seq).reduce((a, b) => a > b ? a : b);
    }
    return (pulled, applied, newest);
  }

  /// Applies one pulled record; returns whether it changed anything.
  Future<bool> _apply(RemoteRecord row) async {
    final pending = await _log.find(row.kind, row.id);
    if (pending != null) {
      // Ours is newer: keep it, it goes up next time.
      if (pending.changedAt.isAfter(row.updatedAt)) return false;
      await _log.clear([pending]);
    }
    final existing = _find(_local.current, row.kind, row.id);
    if (row.deleted) {
      if (existing == null) return false;
      await _delete(row.kind, row.id);
      return true;
    }
    final Object remote;
    try {
      remote = _keepLocalOnly(
        RecordCodec.decode(row.kind, row.data ?? const {}),
        existing,
      );
    } on RecordFormatException {
      return false; // A newer app version's record; skip rather than fail.
    }
    if (remote == existing) return false;
    await _save(remote);
    return true;
  }

  /// Receipt photos live on the device that took them.
  static Object _keepLocalOnly(Object remote, Object? existing) {
    if (remote is LedgerTransaction && existing is LedgerTransaction) {
      return LedgerTransaction(
        id: remote.id,
        type: remote.type,
        amount: remote.amount,
        walletId: remote.walletId,
        toWalletId: remote.toWalletId,
        categoryId: remote.categoryId,
        note: remote.note,
        occurredAt: remote.occurredAt,
        receiptPath: existing.receiptPath,
      );
    }
    return remote;
  }

  Future<void> _save(Object record) => switch (record) {
    Wallet r => _local.saveWallet(r),
    Category r => _local.saveCategory(r),
    LedgerTransaction r => _local.saveTransaction(r),
    Budget r => _local.saveBudget(r),
    RecurringRule r => _local.saveRecurring(r),
    Goal r => _local.saveGoal(r),
    GoalContribution r => _local.saveGoalContribution(r),
    Debt r => _local.saveDebt(r),
    DebtPayment r => _local.saveDebtPayment(r),
    _ => Future.value(),
  };

  Future<void> _delete(RecordKind kind, String id) => switch (kind) {
    RecordKind.transaction => _local.deleteTransaction(id),
    RecordKind.budget => _local.deleteBudget(id),
    RecordKind.recurring => _local.deleteRecurring(id),
    RecordKind.goal => _local.deleteGoal(id),
    RecordKind.debt => _local.deleteDebt(id),
    RecordKind.category => _local.deleteCategories({id}),
    // Wallets, contributions and payments go with their parents or stay.
    RecordKind.wallet ||
    RecordKind.goalContribution ||
    RecordKind.debtPayment => Future.value(),
  };

  static Object? _find(LedgerSnapshot s, RecordKind kind, String id) {
    bool match(Object r) => recordId(r) == id;
    final Iterable<Object> pool = switch (kind) {
      RecordKind.wallet => s.wallets,
      RecordKind.category => s.categories,
      RecordKind.transaction => s.transactions,
      RecordKind.budget => s.budgets,
      RecordKind.recurring => s.recurring,
      RecordKind.goal => s.goals,
      RecordKind.goalContribution => s.goalContributions,
      RecordKind.debt => s.debts,
      RecordKind.debtPayment => s.debtPayments,
    };
    return pool.where(match).firstOrNull;
  }
}
