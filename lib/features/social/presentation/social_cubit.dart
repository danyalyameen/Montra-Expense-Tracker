import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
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

  /// User id → a link to their picture, for those you may see.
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
    DateTime Function()? clock,
  }) : _repo = repository,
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
      if (u != null) unawaited(refresh());
    });
  }

  final CloudAuth _auth;
  final LedgerRepository _ledger;
  final SettingsStore _settings;
  final SocialRepository? _repo;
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

  Future<void> _loadPictures() async {
    final repo = _repo;
    final me = state.me;
    if (repo == null || me == null) return;
    try {
      final privacy = await repo.privacy();
      final avatars = await repo.avatarUrls([
        me,
        for (final f in state.friends) f.profile,
      ]);
      if (!isClosed) {
        emit(state.copyWith(privacy: privacy, avatars: avatars));
      }
    } on Object {
      // Pictures are optional; names still show.
    }
  }

  Future<bool> setPrivacy(PrivacySettings settings) =>
      _run((r) => r.setPrivacy(settings));

  /// [jpeg]: already made square and small (see `avatarJpeg`).
  Future<bool> setAvatar(List<int> jpeg) => _run((r) => r.setAvatar(jpeg));

  Future<bool> removeAvatar() => _run((r) => r.removeAvatar());

  void clearNotice() => emit(state.copyWith(notice: () => null));

  /// Loads everything; quietly does nothing when signed out or offline.
  Future<void> refresh() async {
    final repo = _repo;
    if (repo == null || !state.signedIn || state.loading) return;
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
  Future<String?> spin(String id) async {
    String? payer;
    final ok = await _run((r) async => payer = await r.spin(id));
    return ok ? payer : null;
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
    return super.close();
  }
}
