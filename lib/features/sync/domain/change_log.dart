import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';

/// A local change not yet pushed to the cloud.
final class PendingChange extends Equatable {
  const PendingChange({
    required this.kind,
    required this.id,
    required this.deleted,
    required this.changedAt,
  });

  final RecordKind kind;
  final String id;
  final bool deleted;

  /// When it changed (UTC); the last write wins across devices.
  final DateTime changedAt;

  @override
  List<Object?> get props => [kind, id, deleted, changedAt];
}

/// The outbox: every local change, one entry per record (the latest wins),
/// until it is pushed.
abstract interface class ChangeLog {
  Future<void> record(
    Iterable<(RecordKind, String, {bool deleted})> changes,
    DateTime at,
  );

  /// Oldest first.
  Future<List<PendingChange>> pending({int limit = 500});

  Future<PendingChange?> find(RecordKind kind, String id);

  /// Removes [pushed] entries, unless they changed again since they were
  /// read (those stay for the next push).
  Future<void> clear(Iterable<PendingChange> pushed);

  Future<int> count();
}

final class InMemoryChangeLog implements ChangeLog {
  final Map<(RecordKind, String), PendingChange> _entries = {};

  @override
  Future<void> record(
    Iterable<(RecordKind, String, {bool deleted})> changes,
    DateTime at,
  ) async {
    for (final (kind, id, :deleted) in changes) {
      _entries[(kind, id)] = PendingChange(
        kind: kind,
        id: id,
        deleted: deleted,
        changedAt: at,
      );
    }
  }

  @override
  Future<List<PendingChange>> pending({int limit = 500}) async =>
      (_entries.values.toList()
            ..sort((a, b) => a.changedAt.compareTo(b.changedAt)))
          .take(limit)
          .toList();

  @override
  Future<PendingChange?> find(RecordKind kind, String id) async =>
      _entries[(kind, id)];

  @override
  Future<void> clear(Iterable<PendingChange> pushed) async {
    for (final change in pushed) {
      if (_entries[(change.kind, change.id)] == change) {
        _entries.remove((change.kind, change.id));
      }
    }
  }

  @override
  Future<int> count() async => _entries.length;
}
