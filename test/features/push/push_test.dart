import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/push/presentation/push_runner.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/bill_page.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../social/fake_social.dart';
import '../sync/fake_cloud.dart';
import 'fake_push.dart';

void main() {
  test('only Friends screens open from a notification', () {
    expect(isSafeRoute('/friends'), isTrue);
    expect(
      isSafeRoute('/friends/bill/0b6f8a52-3c51-4c5e-9d55-8f7c1b0f4e21'),
      isTrue,
    );
    expect(isSafeRoute('/profile'), isFalse);
    expect(isSafeRoute('/friends/bill/../../profile'), isFalse);
    expect(isSafeRoute(null), isFalse);
  });

  group('cubit', () {
    late FakeSocialServer server;
    late FakePush push;
    late FakeCloudAuth auth;
    late SocialCubit cubit;

    setUp(() async {
      server = FakeSocialServer();
      push = FakePush();
      auth = FakeCloudAuth(
        user: const CloudUser(id: 'ann', email: 'a@x.com'),
      );
      cubit = SocialCubit(
        auth: auth,
        ledger: InMemoryLedgerRepository(),
        settings: InMemorySettingsStore(),
        repository: server.as('ann'),
        push: push,
      );
    });
    tearDown(() => cubit.close());

    test('registers this phone once the user has joined Friends', () async {
      await cubit.refresh();
      expect(server.pushTokens, isEmpty); // no profile yet
      await cubit.setName('Ann');
      expect(server.pushTokens, {'token-0000000000000000001': 'ann'});
    });

    test('delivers after each action, and a new token replaces it', () async {
      await cubit.setName('Ann');
      final before = server.pushSends;
      await server.as('bob').setName('Bob');
      await cubit.addFriend((await server.as('bob').me())!.code);
      expect(server.pushSends, greaterThan(before));

      push.refreshes.add('token-0000000000000000002');
      await Future<void>.delayed(Duration.zero);
      expect(server.pushTokens['token-0000000000000000002'], 'ann');
    });

    test('a message while open refreshes; sign-out stops delivery', () async {
      await cubit.setName('Ann');
      await server.as('bob').setName('Bob');
      await server.as('bob').addFriend((await server.as('ann').me())!.code);
      expect(cubit.state.pending, 0);
      push.arriving.add(
        const PushMessage(
          title: 'New friend request',
          body: 'Bob wants to be friends on Tilly.',
          route: '/friends',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(cubit.state.pending, 1);

      await auth.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(push.forgotten, 1);
    });
  });

  group('runner', () {
    late FakeSocialServer server;

    setUp(() => server = FakeSocialServer());

    CloudServices cloudFor(String id) => CloudServices(
      auth: FakeCloudAuth(
        user: CloudUser(id: id, email: '$id@x.com'),
      ),
      social: server.as(id),
    );

    Future<String> billFromBob() async {
      await server.as('ann').setName('Ann');
      await server.as('bob').setName('Bob');
      await server.as('bob').addFriend((await server.as('ann').me())!.code);
      await server.as('ann').respondFriend('bob', accept: true);
      return server
          .as('bob')
          .createBill(
            title: 'Pizza',
            totalMinor: 3000,
            currency: 'GBP',
            occurredAt: DateTime.now(),
            mode: SplitMode.equal,
            friendIds: ['ann'],
          );
    }

    const ledger = LedgerSnapshot(categories: defaultCategories);

    testWidgets('a tapped notification opens its bill', (tester) async {
      final id = await billFromBob();
      final push = FakePush();
      await tester.pumpApp(ledger: ledger, cloud: cloudFor('ann'), push: push);
      push.tapped.add(BillPage.routeFor(id));
      await tester.pumpAndSettle();
      expect(find.byType(BillPage), findsOneWidget);
      expect(find.text('Pizza'), findsWidgets);
    });

    testWidgets('a notification that started the app opens Friends', (
      tester,
    ) async {
      await billFromBob();
      await tester.pumpApp(
        ledger: ledger,
        cloud: cloudFor('ann'),
        push: FakePush(launch: FriendsPage.route),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FriendsPage), findsOneWidget);
    });

    testWidgets('a message while open shows briefly', (tester) async {
      await billFromBob();
      final push = FakePush();
      await tester.pumpApp(ledger: ledger, cloud: cloudFor('ann'), push: push);
      push.arriving.add(
        const PushMessage(
          title: 'Bob split a bill with you',
          body: '“Pizza”: were you there? Tap to answer.',
          route: '/friends',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Bob split a bill with you'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('permission is asked once, when joining Friends', (
      tester,
    ) async {
      final reminders = FakeReminderScheduler();
      final settings = InMemorySettingsStore();
      await tester.pumpApp(
        initialLocation: FriendsPage.route,
        cloud: cloudFor('cat'),
        push: FakePush(),
        reminderScheduler: reminders,
        settings: settings,
      );
      expect(reminders.permissionRequests, 0); // not before joining
      await tester.enterText(find.byType(TextField), 'Cat Stevens');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(reminders.permissionRequests, 1);
      expect(settings.read(PushRunner.askedKey), 'true');
    });
  });
}
