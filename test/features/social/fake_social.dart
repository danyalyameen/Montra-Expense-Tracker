import 'dart:math';

import 'package:expense_tracker/features/social/domain/social.dart';

/// An in-memory server with the same rules as the social migration, for
/// several "users": set [as] to act as one of them.
final class FakeSocialServer {
  final Map<String, SocialProfile> profiles = {};
  final Map<String, (String a, String b, String by, String status)>
  friendships = {};
  final Map<String, SharedBill> bills = {};
  final Map<String, SavingsChallenge> challenges = {};
  final Map<String, double> reported = {};
  final Map<String, String> invites = {};
  final Map<String, PrivacySettings> privacy = {};

  /// Push token → user, and how often delivery was asked for.
  final Map<String, String> pushTokens = {};
  int pushSends = 0;
  var _n = 0;
  final Random random = Random(1);

  String _key(String a, String b) => a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';

  bool friends(String a, String b) => friendships[_key(a, b)]?.$4 == 'accepted';

  FakeSocial as(String userId) => FakeSocial(this, () => userId);
}

final class FakeSocial implements SocialRepository {
  FakeSocial(this.server, this.uid);

  final FakeSocialServer server;
  final String Function() uid;

  @override
  Future<PrivacySettings> privacy() async =>
      server.privacy[uid()] ?? const PrivacySettings();

  @override
  Future<void> setPrivacy(PrivacySettings settings) async =>
      server.privacy[uid()] = settings;

  @override
  Future<int> setAvatar(List<int> jpeg) async {
    final p = server.profiles[uid()]!;
    final v = p.avatarVersion + 1;
    server.profiles[uid()] = SocialProfile(
      id: p.id,
      name: p.name,
      code: p.code,
      lastSeen: p.lastSeen,
      avatarVersion: v,
    );
    return v;
  }

  @override
  Future<void> removeAvatar() async {
    final p = server.profiles[uid()]!;
    server.profiles[uid()] = SocialProfile(
      id: p.id,
      name: p.name,
      code: p.code,
      lastSeen: p.lastSeen,
    );
  }

  bool _shows(String owner, String viewer) {
    final s = server.privacy[owner] ?? const PrivacySettings();
    return switch (s.visibility) {
      ShareWith.everyone => true,
      ShareWith.selected => s.viewers.contains(viewer),
      ShareWith.nobody => false,
    };
  }

  bool canSee(String owner) =>
      owner == uid() ||
      (server.friends(owner, uid()) &&
          _shows(owner, uid()) &&
          _shows(uid(), owner));

  @override
  Future<Map<String, String>> avatarUrls(
    Iterable<SocialProfile> profiles,
  ) async => {
    for (final p in profiles)
      if (p.hasAvatar && canSee(p.id))
        p.id: 'https://img/${p.id}/${p.avatarVersion}',
  };

  @override
  Future<String> createInvite() async =>
      server.invites.entries
          .where((e) => e.value == uid())
          .map((e) => e.key)
          .firstOrNull ??
      (() {
        final t = 'invite${uid()}'.padRight(16, '0').substring(0, 16);
        server.invites[t] = uid();
        return t;
      })();

  @override
  Future<String> acceptInvite(String token) async {
    final inviter = server.invites[token];
    if (inviter == null) {
      throw const SocialException(
        'This invite link has expired. Ask for a new one.',
      );
    }
    if (inviter == uid()) {
      throw const SocialException('That is your own invite link.');
    }
    server.friendships[server._key(uid(), inviter)] = (
      uid(),
      inviter,
      inviter,
      'accepted',
    );
    return server.profiles[inviter]!.name;
  }

  @override
  Future<void> registerPushToken(String token) async =>
      server.pushTokens[token] = uid();

  @override
  Future<void> unregisterPushToken(String token) async {
    if (server.pushTokens[token] == uid()) server.pushTokens.remove(token);
  }

  @override
  Future<void> sendPush() async => server.pushSends++;

  @override
  Future<void> touch() async {
    final p = server.profiles[uid()];
    if (p == null) return;
    server.profiles[uid()] = SocialProfile(
      id: p.id,
      name: p.name,
      code: p.code,
      lastSeen: DateTime.now(),
      avatarVersion: p.avatarVersion,
    );
  }

  @override
  Future<SocialProfile?> me() async => server.profiles[uid()];

  @override
  Future<SocialProfile> setName(String name) async {
    final old = server.profiles[uid()];
    return server.profiles[uid()] = SocialProfile(
      id: uid(),
      name: name,
      code: old?.code ?? 'code${uid().padLeft(4, '0')}'.substring(0, 8),
    );
  }

  @override
  Future<String> addFriend(String code) async {
    final me = uid();
    final other = server.profiles.values
        .where((p) => p.code == code)
        .firstOrNull;
    if (other == null) throw const SocialException('No one has that code.');
    if (other.id == me) throw const SocialException('That is your own code.');
    final k = server._key(me, other.id);
    final f = server.friendships[k];
    if (f != null) {
      if (f.$4 == 'pending' && f.$3 == other.id) {
        server.friendships[k] = (f.$1, f.$2, f.$3, 'accepted');
        return 'accepted';
      }
      return f.$4;
    }
    server.friendships[k] = (me, other.id, me, 'pending');
    return 'pending';
  }

  @override
  Future<void> respondFriend(String userId, {required bool accept}) async {
    final k = server._key(uid(), userId);
    final f = server.friendships[k];
    if (f == null) return;
    if (accept && f.$3 == userId) {
      server.friendships[k] = (f.$1, f.$2, f.$3, 'accepted');
    } else if (!accept) {
      server.friendships.remove(k);
    }
  }

  @override
  Future<List<Friend>> friends() async {
    final me = uid();
    return [
      for (final f in server.friendships.values)
        if (f.$1 == me || f.$2 == me)
          Friend(
            profile: _masked(server.profiles[f.$1 == me ? f.$2 : f.$1]!),
            status: f.$4 == 'accepted'
                ? FriendStatus.accepted
                : f.$3 == me
                ? FriendStatus.sent
                : FriendStatus.received,
          ),
    ];
  }

  SocialProfile _masked(SocialProfile p) =>
      canSee(p.id) ? p : SocialProfile(id: p.id, name: p.name, code: p.code);

  @override
  Future<List<SharedBill>> bills() async => [
    for (final b in server.bills.values)
      if (b.memberOf(uid()) != null) b,
  ];

  SharedBill _shares(SharedBill b) {
    final inn =
        b.members.where((m) => m.status != MemberStatus.declined).toList()
          ..sort((x, y) => x.userId.compareTo(y.userId));
    final n = inn.length;
    final shares = <String, int>{};
    for (var i = 0; i < n; i++) {
      shares[inn[i].userId] =
          b.totalMinor ~/ n + (i < b.totalMinor % n ? 1 : 0);
    }
    return _with(
      b,
      members: [
        for (final m in b.members)
          SplitMember(
            userId: m.userId,
            name: m.name,
            shareMinor: shares[m.userId] ?? 0,
            status: m.status,
          ),
      ],
    );
  }

  SharedBill _with(
    SharedBill b, {
    List<SplitMember>? members,
    SplitStatus? status,
    String? Function()? payer,
  }) => SharedBill(
    id: b.id,
    createdBy: b.createdBy,
    title: b.title,
    totalMinor: b.totalMinor,
    currency: b.currency,
    occurredAt: b.occurredAt,
    mode: b.mode,
    status: status ?? b.status,
    members: members ?? b.members,
    payerId: payer != null ? payer() : b.payerId,
  );

  @override
  Future<String> createBill({
    required String title,
    required int totalMinor,
    required String currency,
    required DateTime occurredAt,
    required SplitMode mode,
    required List<String> friendIds,
  }) async {
    final me = uid();
    for (final f in friendIds) {
      if (!server.friends(me, f)) {
        throw const SocialException('You can only add friends.');
      }
    }
    final id = 'bill${server._n++}';
    server.bills[id] = _shares(
      SharedBill(
        id: id,
        createdBy: me,
        title: title,
        totalMinor: totalMinor,
        currency: currency,
        occurredAt: occurredAt,
        mode: mode,
        status: SplitStatus.open,
        payerId: mode == SplitMode.equal ? me : null,
        members: [
          SplitMember(
            userId: me,
            name: server.profiles[me]!.name,
            shareMinor: 0,
            status: MemberStatus.accepted,
          ),
          for (final f in friendIds)
            SplitMember(
              userId: f,
              name: server.profiles[f]!.name,
              shareMinor: 0,
              status: MemberStatus.invited,
            ),
        ],
      ),
    );
    return id;
  }

  @override
  Future<void> respondBill(String billId, {required bool accept}) async {
    var b = server.bills[billId]!;
    if (b.memberOf(uid())?.status != MemberStatus.invited) {
      throw const SocialException('This has already been answered.');
    }
    b = _shares(
      _with(
        b,
        members: [
          for (final m in b.members)
            m.userId == uid()
                ? SplitMember(
                    userId: m.userId,
                    name: m.name,
                    shareMinor: m.shareMinor,
                    status: accept
                        ? MemberStatus.accepted
                        : MemberStatus.declined,
                  )
                : m,
        ],
      ),
    );
    if (b.mode == SplitMode.equal && b.everyoneAnswered) {
      b = _with(b, status: SplitStatus.settled);
    }
    server.bills[billId] = b;
  }

  @override
  Future<String> spin(String billId) async {
    final b = server.bills[billId]!;
    if (!b.everyoneAnswered) {
      throw const SocialException('Wait until everyone has answered.');
    }
    final inn = b.inMembers;
    final chosen = inn[server.random.nextInt(inn.length)].userId;
    server.bills[billId] = _with(
      b,
      status: SplitStatus.spun,
      payer: () => chosen,
    );
    return chosen;
  }

  @override
  Future<void> respondPayer(String billId, {required bool accept}) async {
    final b = server.bills[billId]!;
    server.bills[billId] = _with(
      b,
      status: accept ? SplitStatus.settled : SplitStatus.open,
      payer: () => accept ? uid() : null,
    );
  }

  @override
  Future<void> cancelBill(String billId) async {
    server.bills[billId] = _with(
      server.bills[billId]!,
      status: SplitStatus.cancelled,
    );
  }

  @override
  Future<List<SavingsChallenge>> challenges() async => [
    for (final c in server.challenges.values)
      if (c.members.any((m) => m.userId == uid())) c,
  ];

  @override
  Future<String> createChallenge({
    required String name,
    required int targetPercent,
    required List<String> friendIds,
  }) async {
    final id = 'ch${server._n++}';
    final now = DateTime.now();
    server.challenges[id] = SavingsChallenge(
      id: id,
      name: name,
      targetPercent: targetPercent,
      month: DateTime(now.year, now.month),
      members: [
        ChallengeMember(
          userId: uid(),
          name: server.profiles[uid()]!.name,
          status: MemberStatus.accepted,
          progress: 0,
        ),
        for (final f in friendIds)
          ChallengeMember(
            userId: f,
            name: server.profiles[f]!.name,
            status: MemberStatus.invited,
            progress: 0,
          ),
      ],
    );
    return id;
  }

  @override
  Future<void> respondChallenge(String id, {required bool accept}) async {
    final c = server.challenges[id]!;
    server.challenges[id] = SavingsChallenge(
      id: c.id,
      name: c.name,
      targetPercent: c.targetPercent,
      month: c.month,
      members: [
        for (final m in c.members)
          m.userId == uid()
              ? ChallengeMember(
                  userId: m.userId,
                  name: m.name,
                  status: accept
                      ? MemberStatus.accepted
                      : MemberStatus.declined,
                  progress: m.progress,
                )
              : m,
      ],
    );
  }

  @override
  Future<void> reportProgress(String id, double percent) async {
    server.reported['$id:${uid()}'] = percent;
    final c = server.challenges[id]!;
    server.challenges[id] = SavingsChallenge(
      id: c.id,
      name: c.name,
      targetPercent: c.targetPercent,
      month: c.month,
      members: [
        for (final m in c.members)
          m.userId == uid()
              ? ChallengeMember(
                  userId: m.userId,
                  name: m.name,
                  status: m.status,
                  progress: percent,
                )
              : m,
      ],
    );
  }
}
