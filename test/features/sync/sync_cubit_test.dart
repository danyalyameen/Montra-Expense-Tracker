import 'dart:async';

import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
import 'package:expense_tracker/features/sync/presentation/sync_cubit.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'fake_cloud.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 11, 29, 10);
  late FakeCloud cloud;
  late Device device;
  late FakeCloudAuth auth;
  late FakeSubscriptions store;
  late RecordingAnalytics analytics;
  late StreamController<bool> pro;
  late StreamController<void> writes;

  setUp(() {
    cloud = FakeCloud(clock: () => now);
    device = Device(cloud, () => now, seed: sampleLedger());
    auth = FakeCloudAuth();
    store = FakeSubscriptions();
    analytics = RecordingAnalytics();
    pro = StreamController<bool>.broadcast();
    writes = StreamController<void>.broadcast();
  });

  tearDown(() async {
    await pro.close();
    await writes.close();
  });

  SyncCubit cubit({bool isPro = true, bool engine = true}) => SyncCubit(
    auth: auth,
    engine: engine ? device.engine : null,
    cloud: cloud,
    subscriptions: store,
    settings: device.settings,
    analytics: analytics,
    proChanges: pro.stream,
    isPro: isPro,
    localWrites: writes.stream,
    clock: () => now,
  );

  LedgerTransaction coffee() => LedgerTransaction(
    id: 'coffee',
    type: TransactionType.expense,
    amount: const Money(450, Currency.usd),
    walletId: 'cash',
    categoryId: 'food',
    occurredAt: now,
  );

  bool inCloud(String id) =>
      cloud.rows.containsKey((RecordKind.transaction, id));

  test('is unavailable in a build without a cloud', () async {
    final sync = cubit(engine: false);
    expect(sync.state.available, isFalse);
    await sync.sync();
    expect(cloud.pushes, 0);
    await sync.close();
  });

  test(
    'creating an account links Pro to the account and uploads everything',
    () async {
      final sync = cubit();
      expect(sync.state.user, isNull);
      expect(await sync.signUp('sam@example.com', 'correct horse 1'), isFalse);
      await sync.confirmSignUp('sam@example.com', '123456');
      await pumpEventQueue();

      expect(sync.state.user?.email, 'sam@example.com');
      expect(store.loggedIn, ['user-1']);
      expect(cloud.entitlementRefreshes, greaterThan(0));
      expect(inCloud('t-salary'), isTrue);
      expect(sync.state.lastSynced, now);
      expect(
        device.settings.read(SettingsKeys.syncLast),
        now.toIso8601String(),
      );
      expect(
        analytics.names,
        containsAll([
          AnalyticsEvent.signInStarted,
          AnalyticsEvent.signInCompleted,
          AnalyticsEvent.syncCompleted,
        ]),
      );
      await sync.close();
    },
  );

  test('a wrong code says so and stays signed out', () async {
    final sync = cubit();
    await expectLater(
      sync.confirmSignUp('sam@example.com', '000000'),
      throwsA(isA<CloudAuthException>()),
    );
    expect(sync.state.user, isNull);
    await sync.close();
  });

  test('without Pro nothing is uploaded, and Pro turning on syncs', () async {
    auth.user = const CloudUser(id: 'user-1', email: 'sam@example.com');
    final sync = cubit(isPro: false);
    await pumpEventQueue();
    expect(cloud.pushes, 0);

    pro.add(true);
    await pumpEventQueue();
    expect(sync.state.isPro, isTrue);
    expect(inCloud('t-salary'), isTrue);
    await sync.close();
  });

  test('changes sync once, a few seconds after the last one', () {
    fakeAsync((async) {
      auth.user = const CloudUser(id: 'user-1');
      final sync = cubit();
      async.flushMicrotasks();
      final before = cloud.pushes;

      unawaited(device.repo.saveTransaction(coffee()));
      writes.add(null);
      async.elapse(const Duration(seconds: 2));
      writes.add(null);
      async.elapse(const Duration(seconds: 3));
      expect(cloud.pushes, before, reason: 'still waiting');

      async.elapse(const Duration(seconds: 2));
      expect(cloud.pushes, before + 1);
      expect(inCloud('coffee'), isTrue);
      unawaited(sync.close());
      async.flushMicrotasks();
    });
  });

  test('taps in a row share one sync', () async {
    auth.user = const CloudUser(id: 'user-1');
    final sync = cubit();
    await pumpEventQueue();
    await device.repo.saveTransaction(coffee());
    final before = cloud.pushes;

    await Future.wait([sync.sync(), sync.sync(), sync.sync()]);
    expect(cloud.pushes, before + 1);
    await sync.close();
  });

  test(
    'right after buying, it asks the server to check Pro and retries',
    () async {
      auth.user = const CloudUser(id: 'user-1');
      cloud
        ..pro = false
        ..onRefresh = () => cloud.pro = cloud.entitlementRefreshes >= 2;
      final sync = cubit();
      await pumpEventQueue();

      expect(sync.state.phase, SyncPhase.idle);
      expect(inCloud('t-salary'), isTrue);
      await sync.close();
    },
  );

  test('says so when the server never confirms Pro', () async {
    auth.user = const CloudUser(id: 'user-1');
    cloud.pro = false;
    final sync = cubit();
    await pumpEventQueue();

    expect(sync.state.phase, SyncPhase.failed);
    expect(sync.state.message, contains('Pro could not be confirmed'));
    expect(analytics.names, contains(AnalyticsEvent.syncFailed));
    await sync.close();
  });

  test('signing out keeps the data and forgets the sync position', () async {
    auth.user = const CloudUser(id: 'user-1');
    final sync = cubit();
    await pumpEventQueue();
    expect(device.settings.read(SettingsKeys.syncCursor), isNotNull);

    await sync.signOut();
    expect(sync.state.user, isNull);
    expect(device.settings.read(SettingsKeys.syncCursor), isNull);
    expect(device.data.transactions, isNotEmpty);
    await sync.close();
  });

  test('deleting the account signs out and keeps this phone’s data', () async {
    auth.user = const CloudUser(id: 'user-1');
    final sync = cubit();
    await pumpEventQueue();

    await sync.deleteAccount();
    expect(auth.deleted, isTrue);
    expect(sync.state.user, isNull);
    expect(device.settings.read(SettingsKeys.syncCursor), isNull);
    expect(device.data.transactions, isNotEmpty);
    expect(analytics.names, contains(AnalyticsEvent.accountDeleted));
    await sync.close();
  });

  test('another account signing in never receives this phone\'s data '
      'unless asked', () async {
    auth.accounts
      ..['a@example.com'] = 'password a1'
      ..['b@example.com'] = 'password b1';
    final sync = cubit();
    await sync.signIn('a@example.com', 'password a1');
    await pumpEventQueue();
    expect(inCloud('t-salary'), isTrue, reason: "A's data synced");
    final pushesForA = cloud.pushes;

    await sync.signOut();
    expect(device.settings.read(SettingsKeys.receiptsUploaded), isNull);
    await sync.signIn('b@example.com', 'password b1');
    await pumpEventQueue();
    expect(sync.state.otherAccountData, isTrue);
    expect(cloud.pushes, pushesForA, reason: 'nothing pushed for B');

    // B's cloud is empty (the fake cloud is shared, unlike the real one).
    cloud.rows.clear();
    await sync.startFresh();
    await pumpEventQueue();
    expect(sync.state.otherAccountData, isFalse);
    expect(device.data.transactions, isEmpty, reason: 'phone wiped for B');
    expect(device.settings.read(SettingsKeys.syncOwner), 'user-2');
    await sync.close();
  });
}
