import 'dart:typed_data';

import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// [SocialRepository] on Supabase: reads go through row level security,
/// writes through the checked functions of the social migration.
final class SupabaseSocial implements SocialRepository {
  SupabaseSocial(this._client);

  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const SocialException('Sign in first.');
    return id;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw SocialException(_friendly(e.message));
    }
  }

  static String _friendly(String m) {
    final s = m.toLowerCase();
    if (s.contains('no one has that code')) return 'No one has that code.';
    if (s.contains('your own code')) return 'That is your own code.';
    if (s.contains('set your name')) return 'Choose your name first.';
    if (s.contains('only friends')) return 'You can only add friends.';
    if (s.contains('wait until everyone')) {
      return 'Wait until everyone has answered.';
    }
    if (s.contains('at least two')) {
      return 'The wheel needs at least two people.';
    }
    if (s.contains('invite link has expired')) {
      return 'This invite link has expired. Ask for a new one.';
    }
    if (s.contains('your own invite')) return 'That is your own invite link.';
    if (s.contains('nothing to answer')) {
      return 'This has already been answered.';
    }
    return 'Something went wrong. Please try again.';
  }

  SocialProfile _profile(Map<String, dynamic> r) => SocialProfile(
    id: r['id'] as String,
    name: r['display_name'] as String,
    code: r['handle'] as String,
    lastSeen: r['last_seen_at'] == null
        ? null
        : DateTime.parse(r['last_seen_at'] as String).toLocal(),
    avatarVersion: (r['has_avatar'] ?? false) == true
        ? (r['avatar_version'] as num? ?? 1).toInt()
        : 0,
  );

  static const String _publicColumns = 'id, display_name, handle';

  Future<Map<String, SocialProfile>> _profiles(Iterable<String> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return {};
    final rows = await _client
        .from('profiles')
        .select(_publicColumns)
        .inFilter('id', list);
    return {for (final r in rows) r['id'] as String: _profile(r)};
  }

  static MemberStatus _member(String s) =>
      MemberStatus.values.firstWhere((v) => v.name == s);

  @override
  Future<void> touch() => _guard(() => _client.rpc<void>('touch_last_seen'));

  @override
  Future<void> registerPushToken(String token) => _guard(
    () => _client.rpc<void>('register_push_token', params: {'p_token': token}),
  );

  @override
  Future<void> unregisterPushToken(String token) => _guard(
    () =>
        _client.rpc<void>('unregister_push_token', params: {'p_token': token}),
  );

  @override
  Future<void> sendPush() => _guard(() async {
    await _client.functions.invoke('push');
  });

  @override
  Future<String> createInvite() =>
      _guard(() => _client.rpc<String>('create_invite'));

  @override
  Future<String> acceptInvite(String token) => _guard(
    () => _client.rpc<String>('accept_invite', params: {'p_token': token}),
  );

  @override
  Future<SocialProfile?> me() => _guard(() async {
    final r = await _client
        .from('profiles')
        .select(_publicColumns)
        .eq('id', _uid)
        .maybeSingle();
    if (r == null) return null;
    final settings = await _client.rpc<List<dynamic>>('my_settings');
    final mine = settings.isEmpty
        ? const <String, dynamic>{}
        : settings.first as Map<String, dynamic>;
    return _profile({...r, ...mine});
  });

  @override
  Future<SocialProfile> setName(String name) => _guard(() async {
    final r = await _client.rpc<Map<String, dynamic>>(
      'set_profile',
      params: {'p_name': name},
    );
    return _profile(r);
  });

  @override
  Future<String> addFriend(String code) => _guard(
    () => _client.rpc<String>('add_friend', params: {'p_handle': code}),
  );

  @override
  Future<void> respondFriend(String userId, {required bool accept}) => _guard(
    () => _client.rpc<void>(
      'respond_friend',
      params: {'p_other': userId, 'p_accept': accept},
    ),
  );

  @override
  Future<List<Friend>> friends() => _guard(() async {
    final me = _uid;
    final rows = await _client.rpc<List<dynamic>>('friend_list');
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        Friend(
          profile: _profile(r),
          status: r['status'] == 'accepted'
              ? FriendStatus.accepted
              : r['requested_by'] == me
              ? FriendStatus.sent
              : FriendStatus.received,
        ),
    ]..sort((a, b) => a.profile.name.compareTo(b.profile.name));
  });

  @override
  Future<PrivacySettings> privacy() => _guard(() async {
    final rows = await _client.rpc<List<dynamic>>('my_settings');
    if (rows.isEmpty) return const PrivacySettings();
    final r = rows.first as Map<String, dynamic>;
    return PrivacySettings(
      visibility: ShareWith.values.firstWhere(
        (v) => v.name == r['privacy'],
        orElse: () => ShareWith.everyone,
      ),
      viewers: {for (final v in (r['viewers'] as List? ?? const [])) '$v'},
    );
  });

  @override
  Future<void> setPrivacy(PrivacySettings settings) => _guard(
    () => _client.rpc<void>(
      'set_privacy',
      params: {
        'p_mode': settings.visibility.name,
        'p_viewers': settings.viewers.toList(),
      },
    ),
  );

  static const String _bucket = 'avatars';

  @override
  Future<int> setAvatar(List<int> jpeg) => _guard(() async {
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          '$_uid.jpg',
          Uint8List.fromList(jpeg),
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );
    return _client.rpc<int>('set_avatar', params: {'p_has': true});
  });

  @override
  Future<void> removeAvatar() => _guard(() async {
    await _client.storage.from(_bucket).remove(['$_uid.jpg']);
    await _client.rpc<int>('set_avatar', params: {'p_has': false});
  });

  @override
  Future<Map<String, String>> avatarUrls(Iterable<SocialProfile> profiles) =>
      _guard(() async {
        final withPictures = profiles.where((p) => p.hasAvatar).toList();
        if (withPictures.isEmpty) return const {};
        final byPath = {for (final p in withPictures) '${p.id}.jpg': p};
        final results = await _client.storage
            .from(_bucket)
            .createSignedUrlsResult(byPath.keys.toList(), 3600);
        return {
          for (final r in results)
            if (r case SignedUrlSuccess(:final path, :final signedUrl))
              if (byPath[path] case final p?)
                // The version busts the image cache when they change it.
                p.id: '$signedUrl&v=${p.avatarVersion}',
        };
      });

  @override
  Future<List<SharedBill>> bills() => _guard(() async {
    final rows = await _client
        .from('splits')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    if (rows.isEmpty) return const [];
    final ids = [for (final r in rows) r['id'] as String];
    final members = await _client
        .from('split_members')
        .select()
        .inFilter('split_id', ids);
    final names = await _profiles(members.map((m) => m['user_id'] as String));
    return [
      for (final r in rows)
        SharedBill(
          id: r['id'] as String,
          createdBy: r['created_by'] as String,
          title: r['title'] as String,
          totalMinor: (r['total_minor'] as num).toInt(),
          currency: r['currency'] as String,
          occurredAt: DateTime.parse(r['occurred_at'] as String).toLocal(),
          mode: SplitMode.values.firstWhere((m) => m.name == r['mode']),
          status: SplitStatus.values.firstWhere((s) => s.name == r['status']),
          payerId: r['payer'] as String?,
          members: [
            for (final m in members)
              if (m['split_id'] == r['id'])
                SplitMember(
                  userId: m['user_id'] as String,
                  name: names[m['user_id']]?.name ?? 'Someone',
                  shareMinor: (m['share_minor'] as num).toInt(),
                  status: _member(m['status'] as String),
                ),
          ],
        ),
    ];
  });

  @override
  Future<String> createBill({
    required String title,
    required int totalMinor,
    required String currency,
    required DateTime occurredAt,
    required SplitMode mode,
    required List<String> friendIds,
  }) => _guard(
    () => _client.rpc<String>(
      'create_split',
      params: {
        'p_title': title,
        'p_total': totalMinor,
        'p_currency': currency,
        'p_occurred_at': occurredAt.toUtc().toIso8601String(),
        'p_mode': mode.name,
        'p_members': friendIds,
      },
    ),
  );

  @override
  Future<void> respondBill(String billId, {required bool accept}) => _guard(
    () => _client.rpc<void>(
      'respond_split',
      params: {'p_split': billId, 'p_accept': accept},
    ),
  );

  @override
  Future<String> spin(String billId) => _guard(
    () => _client.rpc<String>('spin_wheel', params: {'p_split': billId}),
  );

  @override
  Future<void> respondPayer(String billId, {required bool accept}) => _guard(
    () => _client.rpc<void>(
      'respond_payer',
      params: {'p_split': billId, 'p_accept': accept},
    ),
  );

  @override
  Future<void> cancelBill(String billId) => _guard(
    () => _client.rpc<void>('cancel_split', params: {'p_split': billId}),
  );

  @override
  Future<List<SavingsChallenge>> challenges() => _guard(() async {
    final rows = await _client
        .from('challenges')
        .select()
        .order('created_at', ascending: false)
        .limit(20);
    if (rows.isEmpty) return const [];
    final ids = [for (final r in rows) r['id'] as String];
    final members = await _client
        .from('challenge_members')
        .select()
        .inFilter('challenge_id', ids);
    final names = await _profiles(members.map((m) => m['user_id'] as String));
    return [
      for (final r in rows)
        SavingsChallenge(
          id: r['id'] as String,
          name: r['name'] as String,
          targetPercent: (r['target_percent'] as num).toInt(),
          month: DateTime.parse(r['month'] as String),
          members: [
            for (final m in members)
              if (m['challenge_id'] == r['id'])
                ChallengeMember(
                  userId: m['user_id'] as String,
                  name: names[m['user_id']]?.name ?? 'Someone',
                  status: _member(m['status'] as String),
                  progress: (m['progress_percent'] as num).toDouble(),
                ),
          ],
        ),
    ];
  });

  @override
  Future<String> createChallenge({
    required String name,
    required int targetPercent,
    required List<String> friendIds,
  }) => _guard(
    () => _client.rpc<String>(
      'create_challenge',
      params: {
        'p_name': name,
        'p_target': targetPercent,
        'p_members': friendIds,
      },
    ),
  );

  @override
  Future<void> respondChallenge(String id, {required bool accept}) => _guard(
    () => _client.rpc<void>(
      'respond_challenge',
      params: {'p_challenge': id, 'p_accept': accept},
    ),
  );

  @override
  Future<void> reportProgress(String id, double percent) => _guard(
    () => _client.rpc<void>(
      'report_progress',
      params: {'p_challenge': id, 'p_percent': percent},
    ),
  );
}
