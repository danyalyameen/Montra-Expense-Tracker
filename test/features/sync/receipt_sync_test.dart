import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/change_log.dart';
import 'package:expense_tracker/features/sync/domain/receipt_sync.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'fake_cloud.dart';

/// R2 in memory.
class FakeReceiptCloud implements ReceiptCloud {
  final Map<String, String> photos = {};
  bool offline = false;

  @override
  Future<void> upload(String transactionId, String path) async {
    if (offline) throw Exception('offline');
    photos[transactionId] = path;
  }

  @override
  Future<String> download(String transactionId) async {
    if (offline) throw Exception('offline');
    return '/tmp/${photos[transactionId]!.split('/').last}';
  }
}

class Phone {
  Phone(FakeCloud cloud, this.photos, DateTime Function() clock) {
    repo = TrackedLedgerRepository(
      InMemoryLedgerRepository(),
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
    receipts = ReceiptSync(
      repository: repo,
      cloud: photos,
      store: store,
      settings: settings,
    );
  }

  final FakeReceiptCloud photos;
  final InMemoryChangeLog log = InMemoryChangeLog();
  final InMemorySettingsStore settings = InMemorySettingsStore();
  final FakeReceiptStore store = FakeReceiptStore();
  late final TrackedLedgerRepository repo;
  late final SyncEngine engine;
  late final ReceiptSync receipts;

  Future<(int, int)> sync() async {
    final report = await engine.sync();
    return receipts.run(report.receiptsToFetch);
  }

  LedgerTransaction get lunch =>
      repo.current.transactions.singleWhere((t) => t.id == 'lunch');
}

void main() {
  var now = DateTime.utc(2026, 11, 29, 10);
  DateTime clock() => now;

  test('a photo taken on one phone appears on the other', () async {
    final cloud = FakeCloud(clock: clock);
    final r2 = FakeReceiptCloud();
    final a = Phone(cloud, r2, clock);
    final b = Phone(cloud, r2, clock);

    await a.repo.saveWallet(
      const Wallet(
        id: 'cash',
        name: 'Cash',
        type: WalletType.cash,
        openingBalance: Money(0, Currency.usd),
      ),
    );
    await a.repo.saveTransaction(
      LedgerTransaction(
        id: 'lunch',
        type: TransactionType.expense,
        amount: const Money(1200, Currency.usd),
        walletId: 'cash',
        categoryId: 'food',
        occurredAt: DateTime(2026, 11, 29),
        receiptPath: '/a/receipts/lunch-1.jpg',
      ),
    );
    expect(await a.sync(), (1, 0));
    expect(r2.photos['lunch'], '/a/receipts/lunch-1.jpg');
    expect(await a.sync(), (0, 0), reason: 'uploaded once');

    // B is offline for the photo the first time: it is fetched next time.
    now = now.add(const Duration(minutes: 1));
    r2.offline = true;
    expect(await b.sync(), (0, 0));
    expect(b.lunch.receiptPath, isNull);
    r2.offline = false;
    now = now.add(const Duration(minutes: 10)); // past the pull overlap
    expect(await b.sync(), (0, 1));
    expect(b.lunch.receiptPath, startsWith('/receipts/lunch'));
    // Fetching a photo is not a change to push back.
    expect(await b.log.count(), 0);
    expect(await b.sync(), (0, 0));
  });
}
