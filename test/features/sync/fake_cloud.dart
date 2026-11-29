import 'dart:async';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_store.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';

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

  /// Runs on each entitlement refresh, e.g. the server learning of Pro.
  void Function()? onRefresh;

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
  Future<void> refreshEntitlement() async {
    entitlementRefreshes++;
    onRefresh?.call();
  }
}

/// Email and password sign-in in memory. Every emailed code is [code].
class FakeCloudAuth implements CloudAuth {
  FakeCloudAuth({
    this.user,
    this.code = '123456',
    Map<String, String>? accounts,
  }) : accounts = accounts ?? {};

  CloudUser? user;
  final String code;

  /// Email to password, for accounts that exist.
  final Map<String, String> accounts;
  final Set<String> unconfirmed = {};
  final List<String> codesSentTo = [];
  bool deleted = false;
  Object? failDelete;
  // ignore: close_sinks, lives as long as the test.
  final StreamController<CloudUser?> _changes = StreamController.broadcast();

  @override
  bool get available => true;

  @override
  CloudUser? get currentUser => user;

  @override
  Stream<CloudUser?> get changes => _changes.stream;

  final Map<String, String> _ids = {};

  /// Each email is its own account: user-1, user-2, ...
  void _signedIn(String email) => _changes.add(
    user = CloudUser(
      id: _ids.putIfAbsent(email, () => 'user-${_ids.length + 1}'),
      email: email,
    ),
  );

  void _checkCode(String code) {
    if (code != this.code) {
      throw const CloudAuthException(
        'That code is wrong or has expired. Ask for a new one.',
      );
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (accounts[email] != password) {
      throw const CloudAuthException('Wrong email or password.');
    }
    if (unconfirmed.contains(email)) {
      codesSentTo.add(email);
      throw const CloudAuthException(
        'Confirm your email first. We have sent you a new code.',
        unconfirmed: true,
      );
    }
    _signedIn(email);
  }

  @override
  Future<bool> signUp(String email, String password) async {
    if (accounts.containsKey(email)) {
      throw const CloudAuthException(
        'An account with this email already exists. Sign in instead.',
      );
    }
    accounts[email] = password;
    unconfirmed.add(email);
    codesSentTo.add(email);
    return false;
  }

  @override
  Future<void> confirmSignUp(String email, String code) async {
    _checkCode(code);
    unconfirmed.remove(email);
    _signedIn(email);
  }

  @override
  Future<void> resendConfirmation(String email) async => codesSentTo.add(email);

  @override
  Future<void> sendPasswordReset(String email) async => codesSentTo.add(email);

  @override
  Future<void> resetPassword(
    String email,
    String code,
    String newPassword,
  ) async {
    _checkCode(code);
    accounts[email] = newPassword;
    _signedIn(email);
  }

  @override
  Future<void> signOut() async => _changes.add(user = null);

  @override
  Future<void> deleteAccount() async {
    if (failDelete case final error?) throw error;
    deleted = true;
    _changes.add(user = null);
  }
}

/// One phone: its database, outbox, settings and sync engine.
class Device {
  Device(this.cloud, this.clock, {LedgerSnapshot? seed}) {
    repo = TrackedLedgerRepository(
      InMemoryLedgerRepository(seed: seed),
      log,
      clock: clock,
    );
    engine = SyncEngine(
      repository: repo,
      log: log,
      cloud: cloud,
      settings: settings,
      clock: clock,
    );
  }

  final FakeCloud cloud;
  final DateTime Function() clock;
  final InMemoryChangeLog log = InMemoryChangeLog();
  final InMemorySettingsStore settings = InMemorySettingsStore();
  late final TrackedLedgerRepository repo;
  late final SyncEngine engine;

  LedgerSnapshot get data => repo.current;

  LedgerTransaction tx(String id) =>
      data.transactions.singleWhere((t) => t.id == id);
}
