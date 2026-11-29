import 'package:drift/native.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/data/drift_change_log.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_cloud.dart';

void main() {
  late LedgerDatabase db;
  late DriftChangeLog log;
  final t0 = DateTime.utc(2026, 11, 29, 10);

  setUp(() {
    db = LedgerDatabase(NativeDatabase.memory());
    log = DriftChangeLog(db);
  });
  tearDown(() => db.close());

  test('keeps the latest change per record, oldest first', () async {
    await log.record([(RecordKind.transaction, 'a', deleted: false)], t0);
    await log.record([
      (RecordKind.wallet, 'w', deleted: false),
      (RecordKind.transaction, 'a', deleted: true),
    ], t0.add(const Duration(minutes: 1)));

    final pending = await log.pending();
    expect(pending, hasLength(2));
    expect(await log.count(), 2);
    final a = await log.find(RecordKind.transaction, 'a');
    expect(a!.deleted, isTrue);
  });

  test('clearing keeps entries changed again since they were read', () async {
    await log.record([(RecordKind.transaction, 'a', deleted: false)], t0);
    final read = await log.pending();
    await log.record([
      (RecordKind.transaction, 'a', deleted: false),
    ], t0.add(const Duration(minutes: 1)));
    await log.clear(read);
    expect(await log.count(), 1, reason: 'the newer change stays');
    await log.clear(await log.pending());
    expect(await log.count(), 0);
  });

  test('a phone on SQLite syncs with another', () async {
    var now = t0;
    DateTime clock() => now;
    final cloud = FakeCloud(clock: clock);
    final repo = DriftLedgerRepository(db);
    await repo.load();
    final tracked = TrackedLedgerRepository(repo, log, clock: clock);
    final engine = SyncEngine(
      repository: tracked,
      log: log,
      cloud: cloud,
      settings: InMemorySettingsStore(),
      clock: clock,
    );
    await tracked.saveWallet(
      const Wallet(
        id: 'cash',
        name: 'Cash',
        type: WalletType.cash,
        openingBalance: Money(0, Currency.pkr),
      ),
    );
    await tracked.saveTransaction(
      LedgerTransaction(
        id: 'chai',
        type: TransactionType.expense,
        amount: const Money(15000, Currency.pkr),
        walletId: 'cash',
        categoryId: 'food',
        note: 'Chai',
        occurredAt: DateTime(2026, 11, 29, 9),
      ),
    );
    await engine.sync();
    expect(await log.count(), 0);

    now = now.add(const Duration(minutes: 1));
    final otherLog = InMemoryChangeLog();
    final other = TrackedLedgerRepository(
      InMemoryLedgerRepository(),
      otherLog,
      clock: clock,
    );
    await SyncEngine(
      repository: other,
      log: otherLog,
      cloud: cloud,
      settings: InMemorySettingsStore(),
      clock: clock,
    ).sync();
    expect(other.current.transactions.single.note, 'Chai');
  });
}
