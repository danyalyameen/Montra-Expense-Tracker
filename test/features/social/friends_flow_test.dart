import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/bill_page.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../sync/fake_cloud.dart';
import 'fake_social.dart';

const wallet = Wallet(
  id: 'w',
  name: 'Bank',
  type: WalletType.bank,
  openingBalance: Money(0, Currency.gbp),
);

void main() {
  late FakeSocialServer server;

  setUp(() => server = FakeSocialServer());

  CloudServices cloudFor(String id) => CloudServices(
    auth: FakeCloudAuth(
      user: CloudUser(id: id, email: '$id@x.com'),
    ),
    social: server.as(id),
  );

  testWidgets('signed out, it explains and offers sign in', (tester) async {
    await tester.pumpApp(
      initialLocation: FriendsPage.route,
      cloud: CloudServices(auth: FakeCloudAuth(), social: server.as('x')),
    );
    expect(find.text('Split bills with friends'), findsOneWidget);
    expect(find.text('Sign in or create an account'), findsOneWidget);
  });

  testWidgets('choose a name, then see your code', (tester) async {
    await tester.pumpApp(
      initialLocation: FriendsPage.route,
      cloud: cloudFor('ann'),
    );
    expect(find.text('Set up your profile'), findsOneWidget);
    expect(find.text('Add a picture (optional)'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ann Lee');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your code: '), findsOneWidget);
    expect(find.text('Invite with a link'), findsOneWidget);
    expect(find.text('Split a bill'), findsOneWidget);
  });

  testWidgets('the wheel chose you: a happy card, and it is recorded', (
    tester,
  ) async {
    // Ann and Bob are friends; Ann made a wheel bill and it chose Bob.
    final ann = server.as('ann');
    final bob = server.as('bob');
    await ann.setName('Ann');
    await bob.setName('Bob');
    await ann.addFriend((await bob.me())!.code);
    await bob.respondFriend('ann', accept: true);
    final id = await ann.createBill(
      title: 'Dinner',
      totalMinor: 6000,
      currency: 'GBP',
      occurredAt: DateTime.now(),
      mode: SplitMode.wheel,
      friendIds: ['bob'],
    );
    await bob.respondBill(id, accept: true);
    server.bills[id] = SharedBill(
      id: id,
      createdBy: 'ann',
      title: 'Dinner',
      totalMinor: 6000,
      currency: 'GBP',
      occurredAt: DateTime.now(),
      mode: SplitMode.wheel,
      status: SplitStatus.spun,
      payerId: 'bob',
      members: server.bills[id]!.members,
    );

    final ledger = await tester.pumpApp(
      initialLocation: BillPage.routeFor(id),
      ledger: const LedgerSnapshot(
        wallets: [wallet],
        categories: defaultCategories,
      ),
      cloud: cloudFor('bob'),
    );
    await tester.pumpAndSettle();
    expect(find.text('You are today’s hero!'), findsOneWidget);
    await tester.ensureVisible(find.text('I’ll treat everyone'));
    await tester.tap(find.text('I’ll treat everyone'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(ledger.current.transactions.single.note, 'Dinner (my treat)');
  });

  testWidgets('the wheel turns first; the result shows when it stops', (
    tester,
  ) async {
    final ann = server.as('ann');
    final bob = server.as('bob');
    await ann.setName('Ann');
    await bob.setName('Bob');
    await ann.addFriend((await bob.me())!.code);
    await bob.respondFriend('ann', accept: true);
    final id = await ann.createBill(
      title: 'Dinner',
      totalMinor: 6000,
      currency: 'GBP',
      occurredAt: DateTime.now(),
      mode: SplitMode.wheel,
      friendIds: ['bob'],
    );
    await bob.respondBill(id, accept: true);

    await tester.pumpApp(
      initialLocation: BillPage.routeFor(id),
      ledger: const LedgerSnapshot(
        wallets: [wallet],
        categories: defaultCategories,
      ),
      cloud: cloudFor('ann'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spin the wheel'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    // Still turning: nobody knows yet.
    expect(find.text('You are today’s hero!'), findsNothing);
    expect(find.textContaining('was chosen'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    final payer = server.bills[id]!.payerId;
    expect(
      payer == 'ann'
          ? find.text('You are today’s hero!')
          : find.text('Bob was chosen! We have asked them.'),
      findsOneWidget,
    );
  });
}
