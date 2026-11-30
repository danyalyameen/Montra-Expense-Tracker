import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/social/data/avatar_cache.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/social_cubit.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sync/fake_cloud.dart';
import 'fake_social.dart';

const wallet = Wallet(
  id: 'w',
  name: 'Bank',
  type: WalletType.bank,
  openingBalance: Money(0, Currency.gbp),
);

final class Person {
  Person(FakeSocialServer server, this.id, {AvatarCache? pictures})
    : ledger = InMemoryLedgerRepository(
        seed: LedgerSnapshot(
          wallets: const [wallet],
          categories: defaultCategories,
          transactions: [
            LedgerTransaction(
              id: 'salary-$id',
              type: TransactionType.income,
              amount: const Money(100000, Currency.gbp),
              walletId: 'w',
              categoryId: 'salary',
              occurredAt: DateTime.now(),
            ),
            LedgerTransaction(
              id: 'rent-$id',
              type: TransactionType.expense,
              amount: const Money(80000, Currency.gbp),
              walletId: 'w',
              categoryId: 'bills',
              occurredAt: DateTime.now(),
            ),
          ],
        ),
      ) {
    cubit = SocialCubit(
      auth: FakeCloudAuth(
        user: CloudUser(id: id, email: '$id@x.com'),
      ),
      ledger: ledger,
      settings: InMemorySettingsStore(),
      repository: server.as(id),
      avatarCache: pictures,
    );
  }

  final String id;
  final InMemoryLedgerRepository ledger;
  late final SocialCubit cubit;
  SocialState get state => cubit.state;
}

void main() {
  late FakeSocialServer server;
  late Person ann, bob, cat;

  setUp(() async {
    server = FakeSocialServer();
    ann = Person(server, 'ann');
    bob = Person(server, 'bob');
    cat = Person(server, 'cat');
    await ann.cubit.setName('Ann');
    await bob.cubit.setName('Bob');
    await cat.cubit.setName('Cat');
    await ann.cubit.addFriend(bob.state.me!.code);
    await bob.cubit.refresh();
    expect(bob.state.pending, 1);
    await bob.cubit.respondFriend('ann', accept: true);
    await ann.cubit.addFriend(cat.state.me!.code);
    await cat.cubit.addFriend(ann.state.me!.code);
    await ann.cubit.refresh();
  });

  tearDown(() async {
    for (final p in [ann, bob, cat]) {
      await p.cubit.close();
    }
  });

  test('friends by code, with when they were last active', () {
    expect(ann.state.accepted.map((f) => f.profile.name), ['Bob', 'Cat']);
    final bobSeen = ann.state.accepted.first.profile.lastSeen;
    expect(lastSeenLabel(bobSeen, DateTime.now()), 'Online now');
    expect(
      lastSeenLabel(
        DateTime.now().subtract(const Duration(hours: 3)),
        DateTime.now(),
      ),
      'Active 3 h ago',
    );
  });

  test('privacy works both ways: everyone, selected, nobody', () async {
    await ann.cubit.setAvatar(Uint8List.fromList([1, 2, 3]));
    await bob.cubit.refresh();
    Friend annFor(Person p) =>
        p.state.accepted.firstWhere((f) => f.profile.id == 'ann');
    expect(annFor(bob).profile.lastSeen, isNotNull);

    // Ann shows only Cat: Bob loses her time and picture, Cat keeps them.
    await ann.cubit.setPrivacy(
      const PrivacySettings(visibility: ShareWith.selected, viewers: {'cat'}),
    );
    await bob.cubit.refresh();
    await cat.cubit.refresh();
    expect(annFor(bob).profile.lastSeen, isNull);
    expect(bob.state.avatars['ann'], isNull);
    expect(annFor(cat).profile.lastSeen, isNotNull);
    // And Ann sees only Cat's time, not Bob's.
    await ann.cubit.refresh();
    final seen = {
      for (final f in ann.state.accepted) f.profile.id: f.profile.lastSeen,
    };
    expect(seen['bob'], isNull);
    expect(seen['cat'], isNotNull);

    // Nobody: Ann sees no one and no one sees her.
    await ann.cubit.setPrivacy(
      const PrivacySettings(visibility: ShareWith.nobody),
    );
    await ann.cubit.refresh();
    await cat.cubit.refresh();
    expect(ann.state.accepted.every((f) => f.profile.lastSeen == null), isTrue);
    expect(annFor(cat).profile.lastSeen, isNull);
    expect(ann.state.privacy.visibility, ShareWith.nobody);
  });

  test('pictures: saved once, replaced at once, removed when hidden', () async {
    final downloads = <String>[];
    AvatarCache cacheFor(String who) => AvatarCache(
      () async => Directory.systemTemp.createTempSync('avatars_$who'),
      download: (url) async {
        downloads.add('$who ${url.path}');
        return [9, 9, 9];
      },
    );
    final ann2 = Person(server, 'ann', pictures: cacheFor('ann'));
    final bob2 = Person(server, 'bob', pictures: cacheFor('bob'));
    addTearDown(ann2.cubit.close);
    addTearDown(bob2.cubit.close);

    // Your own new picture shows at once, without downloading it back.
    await ann2.cubit.setAvatar([1, 2, 3]);
    final mine = ann2.state.avatars['ann']!;
    expect(File(mine).readAsBytesSync(), [1, 2, 3]);
    expect(downloads, isEmpty);

    // A friend downloads it once; later refreshes use the saved file.
    await bob2.cubit.refresh();
    final first = bob2.state.avatars['ann']!;
    expect(File(first).existsSync(), isTrue);
    await bob2.cubit.refresh();
    expect(downloads, ['bob /ann/1']);

    // A new picture replaces the old file straight away.
    await ann2.cubit.setAvatar([4, 5, 6]);
    expect(ann2.state.avatars['ann'], isNot(mine));
    expect(File(mine).existsSync(), isFalse);
    await bob2.cubit.refresh();
    expect(downloads, ['bob /ann/1', 'bob /ann/2']);
    expect(File(first).existsSync(), isFalse);

    // Hidden from Bob: the copy on his phone goes too.
    final second = bob2.state.avatars['ann']!;
    await ann2.cubit.setPrivacy(
      const PrivacySettings(visibility: ShareWith.nobody),
    );
    await bob2.cubit.refresh();
    expect(bob2.state.avatars['ann'], isNull);
    expect(File(second).existsSync(), isFalse);
  });

  test(
    'an equal bill: the payer records it, friends owe their share',
    () async {
      await ann.cubit.createBill(
        title: 'Pizza',
        total: const Money(3000, Currency.gbp),
        occurredAt: DateTime.now(),
        mode: SplitMode.equal,
        friendIds: ['bob', 'cat'],
      );
      final id = ann.state.bills.single.id;
      await bob.cubit.refresh();
      expect(bob.state.billsToAnswer, hasLength(1));
      await bob.cubit.respondBill(id, accept: true);
      await cat.cubit.refresh();
      await cat.cubit.respondBill(id, accept: true);
      await ann.cubit.refresh();
      await bob.cubit.refresh();

      final pizza = ann.ledger.current.transactions.firstWhere(
        (t) => t.note == 'Pizza',
      );
      expect(pizza.amount.minorUnits, 3000);
      expect(
        ann.ledger.current.debts.map((d) => (d.person, d.amount.minorUnits)),
        unorderedEquals([('Bob', 1000), ('Cat', 1000)]),
      );
      final owed = bob.ledger.current.debts.single;
      expect(owed.direction, DebtDirection.borrowed);
      expect(owed.person, 'Ann');
      expect(owed.amount.minorUnits, 1000);

      // Refreshing again adds nothing twice.
      await ann.cubit.refresh();
      expect(ann.ledger.current.debts, hasLength(2));
    },
  );

  test('the wheel: the chosen one treats everyone, nobody owes', () async {
    await ann.cubit.createBill(
      title: 'Dinner',
      total: const Money(6000, Currency.gbp),
      occurredAt: DateTime.now(),
      mode: SplitMode.wheel,
      friendIds: ['bob', 'cat'],
    );
    final id = ann.state.bills.single.id;
    expect(await ann.cubit.spin(id), isNull); // not everyone answered
    for (final p in [bob, cat]) {
      await p.cubit.refresh();
      await p.cubit.respondBill(id, accept: true);
    }
    final payer = await ann.cubit.spin(id);
    expect(['ann', 'bob', 'cat'], contains(payer));
    final chosen = [ann, bob, cat].firstWhere((p) => p.id == payer);
    await chosen.cubit.refresh();
    expect(chosen.state.billsToAnswer, hasLength(1));
    await chosen.cubit.respondPayer(id, accept: true);
    expect(
      chosen.ledger.current.transactions
          .where((t) => t.note == 'Dinner (my treat)')
          .single
          .amount
          .minorUnits,
      6000,
    );
    for (final p in [ann, bob, cat]) {
      await p.cubit.refresh();
      expect(p.ledger.current.debts, isEmpty);
    }
  });

  test('billing someone who is not a friend fails with a message', () async {
    final ok = await bob.cubit.createBill(
      title: 'x',
      total: const Money(100, Currency.gbp),
      occurredAt: DateTime.now(),
      mode: SplitMode.equal,
      friendIds: ['cat'],
    );
    expect(ok, isFalse);
    expect(bob.state.message, 'You can only add friends.');
  });

  test('challenges share the savings rate, not amounts', () async {
    await ann.cubit.createChallenge(
      name: 'Save 10%',
      targetPercent: 10,
      friendIds: ['bob'],
    );
    final id = ann.state.challenges.single.id;
    await bob.cubit.refresh();
    expect(bob.state.challengesToAnswer, hasLength(1));
    await bob.cubit.respondChallenge(id, accept: true);
    await ann.cubit.refresh();
    // 1000 in, 800 out: 20 %.
    expect(server.reported['$id:ann'], closeTo(20, 0.01));
    expect(server.reported['$id:bob'], closeTo(20, 0.01));
  });

  test('an invite link makes friends once the new user has a name', () async {
    final token = (await ann.cubit.inviteToken())!;
    final dee = Person(server, 'dee');
    await dee.cubit.rememberInvite(token);
    expect(dee.state.invitePending, isTrue);
    expect(dee.state.accepted, isEmpty);
    await dee.cubit.setName('Dee');
    expect(dee.state.invitePending, isFalse);
    expect(dee.state.notice, 'You and Ann are now friends');
    expect(dee.state.accepted.single.profile.name, 'Ann');
    await dee.cubit.close();
  });
}
