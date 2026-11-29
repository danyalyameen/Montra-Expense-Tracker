import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';

/// A record on its way up: its JSON, or a tombstone for a delete.
final class OutgoingRecord extends Equatable {
  const OutgoingRecord({
    required this.kind,
    required this.id,
    required this.data,
    required this.deleted,
    required this.updatedAt,
  });

  final RecordKind kind;
  final String id;
  final Map<String, Object?>? data;
  final bool deleted;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'kind': kind.wireName,
    'id': id,
    'data': data,
    'deleted': deleted,
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };

  @override
  List<Object?> get props => [kind, id, data, deleted, updatedAt];
}

/// A record as the server has it.
final class RemoteRecord extends Equatable {
  const RemoteRecord({
    required this.kind,
    required this.id,
    required this.data,
    required this.deleted,
    required this.updatedAt,
    required this.serverUpdatedAt,
    required this.seq,
  });

  final RecordKind kind;
  final String id;
  final Map<String, Object?>? data;
  final bool deleted;
  final DateTime updatedAt;
  final DateTime serverUpdatedAt;
  final int seq;

  @override
  List<Object?> get props => [kind, id, deleted, updatedAt, seq];
}

/// The server refused to store changes: the account has no Pro there yet
/// (a purchase still being confirmed) or any more.
final class CloudPermissionException implements Exception {
  const CloudPermissionException();
}

/// The user's records in the cloud (Supabase, for Pro).
abstract interface class CloudStore {
  /// Stores [records]; the server keeps whichever version is newest.
  Future<void> push(List<OutgoingRecord> records);

  /// Records stored after [since] (server time), paged by [afterSeq].
  Future<List<RemoteRecord>> pull({
    required DateTime since,
    required int afterSeq,
    int limit = 1000,
  });

  /// Asks the server to re-check Pro with the store (after a purchase).
  Future<void> refreshEntitlement();
}
