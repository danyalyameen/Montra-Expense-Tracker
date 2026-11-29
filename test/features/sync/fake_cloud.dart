import 'package:expense_tracker/features/sync/domain/cloud_store.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';

/// The server's rules (supabase/migrations/*_sync.sql) in memory: newest
/// version wins, tombstones, a server clock and a sequence for pulls.
class FakeCloud implements CloudStore {
  FakeCloud({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  final DateTime Function() _clock;
  final Map<(RecordKind, String), RemoteRecord> rows = {};
  int _seq = 0;
  int pushes = 0;
  bool pro = true;
  int entitlementRefreshes = 0;

  @override
  Future<void> push(List<OutgoingRecord> records) async {
    if (!pro) throw const CloudPermissionException();
    assert(records.length <= 500, 'batches of at most 500');
    pushes++;
    for (final r in records) {
      final existing = rows[(r.kind, r.id)];
      if (existing != null && !existing.updatedAt.isBefore(r.updatedAt)) {
        continue;
      }
      rows[(r.kind, r.id)] = RemoteRecord(
        kind: r.kind,
        id: r.id,
        data: r.deleted ? null : r.data,
        deleted: r.deleted,
        updatedAt: r.updatedAt,
        serverUpdatedAt: _clock(),
        seq: ++_seq,
      );
    }
  }

  @override
  Future<List<RemoteRecord>> pull({
    required DateTime since,
    required int afterSeq,
    int limit = 1000,
  }) async =>
      (rows.values
              .where(
                (r) => r.serverUpdatedAt.isAfter(since) && r.seq > afterSeq,
              )
              .toList()
            ..sort((a, b) => a.seq.compareTo(b.seq)))
          .take(limit)
          .toList();

  @override
  Future<void> refreshEntitlement() async => entitlementRefreshes++;
}
