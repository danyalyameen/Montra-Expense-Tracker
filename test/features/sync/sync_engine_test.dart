import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'fake_cloud.dart';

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

void main() {
  late DateTime now;
  DateTime clock() => now;
  void later([int seconds = 60]) => now = now.add(Duration(seconds: seconds));

  late FakeCloud cloud;
  late Device a;
  late Device b;

  LedgerTransaction lunch({String note = 'Lunch', int dollars = 12}) =>
      LedgerTransaction(
        id: 'lunch',
        type: TransactionType.expense,
        amount: Money(dollars * 100, Currency.usd),
        walletId: 'cash',
        categoryId: 'food',
        note: note,
        occurredAt: DateTime(2026, 11, 20, 13),
      );

  setUp(() {
    now = DateTime.utc(2026, 11, 29, 10);
    cloud = FakeCloud(clock: clock);
    a = Device(cloud, clock, seed: sampleLedger(now: DateTime(2026, 11, 20)));
    b = Device(cloud, clock);
  });

  test('the first sync uploads everything; a new phone gets it all', () async {
    final first = await a.engine.sync();
    expect(first.pushed, greaterThan(10));
    expect(cloud.rows.keys.map((k) => k.$1).toSet(), {
      RecordKind.wallet,
      RecordKind.category,
      RecordKind.transaction,
    });

    later();
    final second = await b.engine.sync();
    // B already had the default categories, so only the rest is new.
    expect(second.pulled, first.pushed);
    expect(second.applied, 4); // 2 wallets, 2 transactions
    expect(b.data.transactions.toSet(), a.data.transactions.toSet());
    expect(b.data.wallets.toSet(), a.data.wallets.toSet());
    expect(b.data.categories.toSet(), a.data.categories.toSet());
    expect(await b.log.count(), 0);
  });

  test('edits and deletes reach the other phone', () async {
    await a.engine.sync();
    await b.engine.sync();

    later();
    await a.repo.saveTransaction(lunch());
    await a.repo.deleteTransaction('t-salary');
    await a.engine.sync();
    later();
    await b.engine.sync();

    expect(b.tx('lunch').note, 'Lunch');
    expect(b.data.transactions.any((t) => t.id == 't-salary'), isFalse);
  });

  test('the later edit wins, whichever phone syncs first', () async {
    await a.repo.saveTransaction(lunch());
    await a.engine.sync();
    await b.engine.sync();

    later();
    await b.repo.saveTransaction(lunch(note: 'B, earlier'));
    later();
    await a.repo.saveTransaction(lunch(note: 'A, later'));

    // A syncs first, then B: B's older edit must not overwrite A's.
    await a.engine.sync();
    later();
    await b.engine.sync();
    later();
    await a.engine.sync();
    expect(a.tx('lunch').note, 'A, later');
    expect(b.tx('lunch').note, 'A, later');
  });

  test('a local edit newer than the cloud survives a pull', () async {
    await a.repo.saveTransaction(lunch());
    await a.engine.sync();
    await b.engine.sync();

    later();
    await a.repo.saveTransaction(lunch(note: 'Older on A'));
    await a.engine.sync();
    later();
    await b.repo.saveTransaction(lunch(note: 'Newer on B'));
    await b.engine.sync(); // pulls A's older edit, keeps its own, pushes it
    expect(b.tx('lunch').note, 'Newer on B');
    later();
    await a.engine.sync();
    expect(a.tx('lunch').note, 'Newer on B');
  });

  test('cascades and moves travel too', () async {
    await a.repo.saveGoal(
      Goal(
        id: 'g',
        name: 'Umrah',
        target: const Money(100000, Currency.usd),
        iconKey: 'travel',
        color: CategoryColor.teal,
        createdAt: DateTime(2026),
      ),
    );
    await a.repo.saveGoalContribution(
      GoalContribution(
        id: 'c',
        goalId: 'g',
        amount: const Money(5000, Currency.usd),
        date: DateTime(2026, 11),
      ),
    );
    await a.engine.sync();
    await b.engine.sync();
    expect(b.data.goalContributions, hasLength(1));

    later();
    await a.repo.deleteGoal('g');
    await a.repo.deleteCategories({'food'}, moveTo: 'shopping');
    await a.engine.sync();
    later();
    await b.engine.sync();

    expect(b.data.goals, isEmpty);
    expect(b.data.goalContributions, isEmpty);
    expect(b.data.categories.any((c) => c.id == 'food'), isFalse);
    expect(b.tx('t-food').categoryId, 'shopping');
  });

  test('pulling again changes nothing; the overlap is harmless', () async {
    await a.engine.sync();
    later(30); // inside the overlap window
    final again = await a.engine.sync();
    expect(again.pushed, 0);
    expect(again.applied, 0);
  });

  test(
    'large ledgers go up in batches of 500 and come down in pages',
    () async {
      for (var i = 0; i < 1200; i++) {
        await a.repo.saveTransaction(
          LedgerTransaction(
            id: 'bulk-$i',
            type: TransactionType.expense,
            amount: const Money(100, Currency.usd),
            walletId: 'cash',
            categoryId: 'food',
            occurredAt: DateTime(2026, 11).add(Duration(minutes: i)),
          ),
        );
      }
      await a.engine.sync();
      expect(cloud.pushes, greaterThanOrEqualTo(3));
      later();
      await b.engine.sync();
      expect(
        b.data.transactions.where((t) => t.id.startsWith('bulk-')),
        hasLength(1200),
      );
    },
  );

  test('a receipt photo stays with the phone that has it', () async {
    await a.repo.saveTransaction(
      LedgerTransaction(
        id: 'lunch',
        type: TransactionType.expense,
        amount: const Money(1200, Currency.usd),
        walletId: 'cash',
        categoryId: 'food',
        occurredAt: DateTime(2026, 11, 20),
        receiptPath: '/a/receipts/lunch.jpg',
      ),
    );
    await a.engine.sync();
    await b.engine.sync();
    expect(b.tx('lunch').receiptPath, isNull);
    later();
    await b.repo.saveTransaction(
      b
          .tx('lunch')
          .let(
            (t) => LedgerTransaction(
              id: t.id,
              type: t.type,
              amount: t.amount,
              walletId: t.walletId,
              categoryId: t.categoryId,
              note: 'Edited on B',
              occurredAt: t.occurredAt,
            ),
          ),
    );
    await b.engine.sync();
    later();
    await a.engine.sync();
    expect(a.tx('lunch').note, 'Edited on B');
    expect(a.tx('lunch').receiptPath, '/a/receipts/lunch.jpg');
  });

  test('the cursor is remembered between syncs', () async {
    await a.engine.sync();
    expect(a.settings.read(SettingsKeys.syncCursor), isNotNull);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
