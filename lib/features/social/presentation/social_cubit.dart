import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/social/data/avatar_cache.dart';
import 'package:expense_tracker/features/social/domain/bill_to_ledger.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

final class SocialState extends Equatable {
  const SocialState({
    this.available = false,
    this.userId,
    this.loading = false,
    this.loaded = false,
    this.me,
    this.friends = const [],
    this.bills = const [],
    this.challenges = const [],
    this.message,
    this.notice,
    this.invitePending = false,
    this.privacy = const PrivacySettings(),
    this.avatars = const {},
  });

  /// Who sees your last online time and picture.
  final PrivacySettings privacy;

  /// User id → their picture saved on the phone, for those you may see.
  final Map<String, String> avatars;

  /// Good news to show once ("You and Ann are now friends").
  final String? notice;

  /// An invite link is waiting for sign-up to be used.
  final bool invitePending;

  /// This build has Tilly's server.
  final bool available;

  /// The signed-in account, or null.
  final String? userId;
  final bool loading;
  final bool loaded;

  /// Null until the user chooses the name friends see.
  final SocialProfile? me;
  final List<Friend> friends;
  final List<SharedBill> bills;
  final List<SavingsChallenge> challenges;
  final String? message;

  bool get signedIn => userId != null;

  List<Friend> get accepted =>
      friends.where((f) => f.status == FriendStatus.accepted).toList();

  /// Bills waiting for you: "were you there?", or the wheel chose you.
  List<SharedBill> get billsToAnswer => [
    for (final b in bills)
      if ((b.status == SplitStatus.open &&
              b.memberOf(userId ?? '')?.status == MemberStatus.invited) ||
          (b.status == SplitStatus.spun && b.payerId == userId))
        b,
  ];

  List<SavingsChallenge> get challengesToAnswer => [
    for (final c in challenges)
      if (c.members.any(
        (m) => m.userId == userId && m.status == MemberStatus.invited,
      ))
        c,
  ];

  /// Everything that needs your answer, for the badge.
  int get pending =>
      friends.where((f) => f.status == FriendStatus.received).length +
      billsToAnswer.length +
      challengesToAnswer.length;

  SocialState copyWith({
    bool? available,
    String? Function()? userId,
    bool? loading,
    bool? loaded,
    SocialProfile? Function()? me,
    List<Friend>? friends,
    List<SharedBill>? bills,
    List<SavingsChallenge>? challenges,
    String? Function()? message,
    String? Function()? notice,
    bool? invitePending,
    PrivacySettings? privacy,
    Map<String, String>? avatars,
  }) => SocialState(
    available: available ?? this.available,
    userId: userId != null ? userId() : this.userId,
    loading: loading ?? this.loading,
    loaded: loaded ?? this.loaded,
    me: me != null ? me() : this.me,
    friends: friends ?? this.friends,
    bills: bills ?? this.bills,
    challenges: challenges ?? this.challenges,
    message: message != null ? message() : this.message,
    notice: notice != null ? notice() : this.notice,
    invitePending: invitePending ?? this.invitePending,
    privacy: privacy ?? this.privacy,
    avatars: avatars ?? this.avatars,
  );

  @override
  List<Object?> get props => [
    available,
    userId,
    loading,
    loaded,
    me,
    friends,
    bills,
    challenges,
    message,
    notice,
    invitePending,
    privacy,
    avatars,
  ];
}

/// Friends, shared bills, the wheel and savings challenges. Settled bills
/// are written to the user's own ledger once each.
class SocialCubit extends Cubit<SocialState> {
  SocialCubit({
    required this._auth,
    required this._ledger,
    required this._settings,
    SocialRepository? repository,
    AvatarCache? avatarCache,
    this._push = const NoPush(),
    DateTime Function()? clock,
  }) : _repo = repository,
       _pictures = avatarCache,
       _clock = clock ?? DateTime.now,
       super(
         SocialState(
           available: repository != null,
           userId: _auth.currentUser?.id,
           invitePending: _settings.read('social_invite') != null,
         ),
       ) {
    _sub = _auth.changes.listen((u) {
      if (isClosed) return;
      if (u?.id == state.userId) return;
      emit(SocialState(available: state.available, userId: u?.id));
      if (u != null) {
        unawaited(refresh());
      } else {
        // Signed out: the last account's friends' pictures leave the phone,
        // and its notifications stop coming here.
        unawaited(_pictures?.keepOnly(const {}).catchError((Object _) {}));
        _pushToken = null;
        unawaited(_push.forget());
      }
    });
    _pushSubs = [
      _push.tokenRefresh.listen((t) => unawaited(_registerPush(t))),
      // Something happened with a friend while the app is open.
      _push.messages.listen((_) => unawaited(refresh())),
    ];
  }

  final CloudAuth _auth;
  final LedgerRepository _ledger;
  final SettingsStore _settings;
  final SocialRepository? _repo;
  final AvatarCache? _pictures;
  final PushService _push;
  late final List<StreamSubscription<Object?>> _pushSubs;

  /// The token this phone last registered, so it is sent once.
  String? _pushToken;
  final DateTime Function() _clock;
  late final StreamSubscription<CloudUser?> _sub;

  static const String _appliedKey = 'social_applied';
  static const String _inviteKey = 'social_invite';

  /// Keeps an invite token until the user has an account and a name.
  Future<void> rememberInvite(String token) async {
    await _settings.write(_inviteKey, token);
    if (!isClosed) emit(state.copyWith(invitePending: true));
    await refresh();
  }

  Future<void> _useInvite() async {
    final token = _settings.read(_inviteKey);
    final repo = _repo;
    if (token == null || repo == null || state.me == null) return;
    try {
      final name = await repo.acceptInvite(token);
      await _settings.write(_inviteKey, null);
      if (isClosed) return;
      emit(
        state.copyWith(
          invitePending: false,
          notice: () => 'You and $name are now friends',
        ),
      );
      final friends = await repo.friends();
      if (!isClosed) emit(state.copyWith(friends: friends));
    } on SocialException catch (e) {
      await _settings.write(_inviteKey, null);
      if (!isClosed) {
        emit(state.copyWith(invitePending: false, message: () => e.message));
      }
    } on Object {
      // Offline: try again on the next refresh.
    }
  }

  /// The link to send friends; null when it cannot be made now.
  Future<String?> inviteToken() async {
    final repo = _repo;
    if (repo == null) return null;
    try {
      return await repo.createInvite();
    } on SocialException catch (e) {
      if (!isClosed) emit(state.copyWith(message: () => e.message));
    } on Object {
      if (!isClosed) {
        emit(
          state.copyWith(
            message: () => 'Could not reach Tilly. Check your connection.',
          ),
        );
      }
    }
    return null;
  }

  /// Pictures come from the phone when this version is already saved;
  /// only new or changed ones are downloaded. Pictures of people you may no
  /// longer see are deleted.
  Future<void> _loadPictures() async {
    final repo = _repo;
    final me = state.me;
    final cache = _pictures;
    if (repo == null || me == null) return;
    try {
      final privacy = await repo.privacy();
      if (!isClosed) emit(state.copyWith(privacy: privacy));
      if (cache == null) return;
      final visible = [
        me,
        for (final f in state.friends) f.profile,
      ].where((p) => p.hasAvatar).toList();
      final paths = <String, String>{};
      final missing = <SocialProfile>[];
      for (final p in visible) {
        final path = await cache.cached(p.id, p.avatarVersion);
        if (path != null) {
          paths[p.id] = path;
        } else {
          missing.add(p);
        }
      }
      if (missing.isNotEmpty) {
        final urls = await repo.avatarUrls(missing);
        for (final p in missing) {
          final url = urls[p.id];
          if (url == null) continue;
          try {
            paths[p.id] = await cache.fetch(p.id, p.avatarVersion, url);
          } on Object {
            // This one shows initials until the next refresh.
          }
        }
      }
      if (!isClosed) emit(state.copyWith(avatars: paths));
      await cache.keepOnly({for (final p in visible) p.id: p.avatarVersion});
    } on Object {
      // Pictures are optional; names still show.
    }
  }

  Future<bool> setPrivacy(PrivacySettings settings) =>
      _run((r) => r.setPrivacy(settings));

  /// [jpeg]: already made square and small (see `avatarJpeg`).
  /// The new picture is saved on the phone straight away, so it shows at
  /// once without downloading it back.
  Future<bool> setAvatar(List<int> jpeg) => _run((r) async {
    final version = await r.setAvatar(jpeg);
    final id = state.userId;
    final cache = _pictures;
    if (id == null || cache == null) return;
    try {
      final path = await cache.save(id, version, jpeg);
      if (!isClosed) {
        emit(state.copyWith(avatars: {...state.avatars, id: path}));
      }
    } on Object {
      // It downloads on the next refresh instead.
    }
  });

  Future<bool> removeAvatar() => _run((r) async {
    await r.removeAvatar();
    final id = state.userId;
    if (id == null) return;
    if (!isClosed) {
      emit(state.copyWith(avatars: {...state.avatars}..remove(id)));
    }
    try {
      await _pictures?.forget(id);
    } on Object {
      // Removed on the next refresh instead.
    }
  });

  void clearNotice() => emit(state.copyWith(notice: () => null));

  /// Tells the server to send friends' notifications to this phone.
  Future<void> _registerPush([String? fresh]) async {
    final repo = _repo;
    if (repo == null || !_push.available || state.me == null) return;
    try {
      final token = fresh ?? await _push.token();
      if (token == null || token == _pushToken) return;
      await repo.registerPushToken(token);
      _pushToken = token;
    } on Object {
      // Tried again on the next refresh.
    }
  }

  Future<void>? _refreshing;
  bool _refreshAgain = false;

  /// Loads everything; quietly does nothing when signed out or offline.
  /// If a load is already running, it runs once more afterwards (so a
  /// change made meanwhile is not missed) and this waits for that.
  Future<void> refresh() {
    if (_refreshing case final running?) {
      _refreshAgain = true;
      return running;
    }
    return _refreshing = () async {
      do {
        _refreshAgain = false;
        await _load();
      } while (_refreshAgain && !isClosed);
    }().whenComplete(() => _refreshing = null);
  }

  Future<void> _load() async {
    final repo = _repo;
    if (repo == null || !state.signedIn || isClosed) return;
    emit(state.copyWith(loading: true));
    try {
      final me = await repo.me();
      if (me != null) {
        try {
          await repo.touch();
        } on Object {
          // Last seen is a nicety; the rest still loads.
        }
      }
      final results = me == null
          ? (const <Friend>[], const <SharedBill>[], const <SavingsChallenge>[])
          : (await repo.friends(), await repo.bills(), await repo.challenges());
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          loaded: true,
          me: () => me,
          friends: results.$1,
          bills: results.$2,
          challenges: results.$3,
          message: () => null,
        ),
      );
      await _useInvite();
      if (me != null) {
        unawaited(_registerPush());
        // Deliver what this user's recent actions queued for friends.
        unawaited(repo.sendPush().catchError((Object _) {}));
      }
      await _loadPictures();
      await _applySettled();
      await _reportProgress();
    } on Object catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          message: () => e is SocialException
              ? e.message
              : 'Could not reach Tilly. Check your connection.',
        ),
      );
    }
  }

  Future<bool> _run(Future<void> Function(SocialRepository repo) action) async {
    final repo = _repo;
    if (repo == null) return false;
    try {
      await action(repo);
      await refresh();
      return true;
    } on SocialException catch (e) {
      if (!isClosed) emit(state.copyWith(message: () => e.message));
      return false;
    } on Object {
      if (!isClosed) {
        emit(
          state.copyWith(
            message: () => 'Could not reach Tilly. Check your connection.',
          ),
        );
      }
      return false;
    }
  }

  void clearMessage() => emit(state.copyWith(message: () => null));

  Future<bool> setName(String name) => _run((r) => r.setName(name.trim()));

  /// Returns "accepted", "pending", or null on failure.
  Future<String?> addFriend(String code) async {
    String? result;
    final ok = await _run((r) async => result = await r.addFriend(code.trim()));
    return ok ? result : null;
  }

  Future<bool> respondFriend(String userId, {required bool accept}) =>
      _run((r) => r.respondFriend(userId, accept: accept));

  Future<bool> createBill({
    required String title,
    required Money total,
    required DateTime occurredAt,
    required SplitMode mode,
    required List<String> friendIds,
  }) => _run(
    (r) => r.createBill(
      title: title.trim(),
      totalMinor: total.minorUnits,
      currency: total.currency.code,
      occurredAt: occurredAt,
      mode: mode,
      friendIds: friendIds,
    ),
  );

  Future<bool> respondBill(String id, {required bool accept}) =>
      _run((r) => r.respondBill(id, accept: accept));

  /// Spins on the server; returns the chosen person's id.
  /// Returns who the server chose as soon as it answers, so the wheel can
  /// start at once; the rest refreshes in the background.
  Future<String?> spin(String id) async {
    final repo = _repo;
    if (repo == null) return null;
    try {
      final payer = await repo.spin(id);
      unawaited(refresh());
      return payer;
    } on SocialException catch (e) {
      if (!isClosed) emit(state.copyWith(message: () => e.message));
    } on Object {
      if (!isClosed) {
        emit(
          state.copyWith(
            message: () => 'Could not reach Tilly. Check your connection.',
          ),
        );
      }
    }
    return null;
  }

  Future<bool> respondPayer(String id, {required bool accept}) =>
      _run((r) => r.respondPayer(id, accept: accept));

  Future<bool> cancelBill(String id) => _run((r) => r.cancelBill(id));

  Future<bool> createChallenge({
    required String name,
    required int targetPercent,
    required List<String> friendIds,
  }) => _run(
    (r) => r.createChallenge(
      name: name.trim(),
      targetPercent: targetPercent,
      friendIds: friendIds,
    ),
  );

  Future<bool> respondChallenge(String id, {required bool accept}) =>
      _run((r) => r.respondChallenge(id, accept: accept));

  /// Settled bills go into the ledger: the payer's expense, and who owes
  /// whom as debts. Each bill once, even across refreshes.
  Future<void> _applySettled() async {
    final me = state.userId;
    if (me == null) return;
    final applied = (_settings.read(_appliedKey) ?? '')
        .split(',')
        .where((s) => s.isNotEmpty)
        .toSet();
    final ledger = _ledger.current;
    final wallet = ledger.wallets.firstOrNull;
    if (wallet == null) return;
    final food = ledger.categories.any((c) => c.id == 'food')
        ? 'food'
        : ledger.categories
              .where((c) => c.type == TransactionType.expense)
              .firstOrNull
              ?.id;
    var changed = false;
    for (final bill in state.bills) {
      if (applied.contains(bill.id) || bill.status != SplitStatus.settled) {
        continue;
      }
      final entries = BillToLedger.entries(
        bill: bill,
        me: me,
        walletId: wallet.id,
        categoryId: food,
      );
      if (entries.expense case final t?) await _ledger.saveTransaction(t);
      for (final d in entries.debts) {
        await _ledger.saveDebt(d);
      }
      applied.add(bill.id);
      changed = true;
    }
    if (changed) await _settings.write(_appliedKey, applied.join(','));
  }

  /// Shares this month's savings rate (never amounts) with joined
  /// challenges for this month.
  Future<void> _reportProgress() async {
    final repo = _repo;
    final me = state.userId;
    if (repo == null || me == null) return;
    final now = _clock();
    final month = DateTime(now.year, now.month);
    var income = 0;
    var spent = 0;
    for (final t in _ledger.current.transactions) {
      if (t.occurredAt.year != month.year ||
          t.occurredAt.month != month.month) {
        continue;
      }
      if (t.type == TransactionType.income) income += t.amount.minorUnits;
      if (t.type == TransactionType.expense) spent += t.amount.minorUnits;
    }
    final percent = income <= 0 ? 0.0 : (income - spent) * 100 / income;
    for (final c in state.challenges) {
      final mine = c.members.where((m) => m.userId == me).firstOrNull;
      if (mine?.status != MemberStatus.accepted) continue;
      if (c.month.year != month.year || c.month.month != month.month) continue;
      try {
        await repo.reportProgress(c.id, percent.clamp(-100, 100).toDouble());
      } on Object {
        // Next refresh tries again.
      }
    }
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    for (final sub in _pushSubs) {
      await sub.cancel();
    }
    return super.close();
  }
}
