import 'package:drift/drift.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';

/// The outbox in SQLite, so changes made offline or before the app closes
/// are still pushed later.
final class DriftChangeLog implements ChangeLog {
  DriftChangeLog(this._db);

  final LedgerDatabase _db;

  @override
  Future<void> record(
    Iterable<(RecordKind, String, {bool deleted})> changes,
    DateTime at,
  ) => _db.batch(
    (b) => b.insertAllOnConflictUpdate(_db.pendingChanges, [
      for (final (kind, id, :deleted) in changes)
        PendingChangesCompanion.insert(
          kind: kind.wireName,
          recordId: id,
          deleted: deleted,
          changedAt: at,
        ),
    ]),
  );

  PendingChange? _from(PendingChangeRow r) {
    final kind = RecordKind.fromWire(r.kind);
    return kind == null
        ? null
        : PendingChange(
            kind: kind,
            id: r.recordId,
            deleted: r.deleted,
            changedAt: r.changedAt.toUtc(),
          );
  }

  @override
  Future<List<PendingChange>> pending({int limit = 500}) async {
    final rows =
        await (_db.select(_db.pendingChanges)
              ..orderBy([(t) => OrderingTerm(expression: t.changedAt)])
              ..limit(limit))
            .get();
    return [for (final r in rows) ?_from(r)];
  }

  @override
  Future<PendingChange?> find(RecordKind kind, String id) async {
    final row =
        await (_db.select(_db.pendingChanges)..where(
              (t) => t.kind.equals(kind.wireName) & t.recordId.equals(id),
            ))
            .getSingleOrNull();
    return row == null ? null : _from(row);
  }

  @override
  Future<void> clear(Iterable<PendingChange> pushed) =>
      _db.transaction(() async {
        for (final c in pushed) {
          await (_db.delete(_db.pendingChanges)..where(
                (t) =>
                    t.kind.equals(c.kind.wireName) &
                    t.recordId.equals(c.id) &
                    t.changedAt.equals(c.changedAt),
              ))
              .go();
        }
      });

  @override
  Future<int> count() async {
    final count = _db.pendingChanges.recordId.count();
    final row = await (_db.selectOnly(
      _db.pendingChanges,
    )..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }
}
