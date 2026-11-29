import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_store.dart';
import 'package:expense_tracker/features/sync/domain/receipt_sync.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum SyncPhase { idle, syncing, failed }

final class SyncState extends Equatable {
  const SyncState({
    required this.available,
    this.user,
    this.isPro = false,
    this.phase = SyncPhase.idle,
    this.lastSynced,
    this.message,
    this.otherAccountData = false,
  });

  /// Whether this build has a cloud at all.
  final bool available;
  final CloudUser? user;
  final bool isPro;
  final SyncPhase phase;
  final DateTime? lastSynced;
  final String? message;

  /// This phone holds another account's data: nothing syncs until the
  /// user chooses to start fresh or to add it to this account.
  final bool otherAccountData;

  bool get canSync => available && user != null && isPro && !otherAccountData;

  SyncState copyWith({
    CloudUser? Function()? user,
    bool? isPro,
    SyncPhase? phase,
    DateTime? lastSynced,
    String? Function()? message,
    bool? otherAccountData,
  }) => SyncState(
    available: available,
    user: user != null ? user() : this.user,
    isPro: isPro ?? this.isPro,
    phase: phase ?? this.phase,
    lastSynced: lastSynced ?? this.lastSynced,
    message: message != null ? message() : this.message,
    otherAccountData: otherAccountData ?? this.otherAccountData,
  );

  @override
  List<Object?> get props => [
    available,
    user,
    isPro,
    phase,
    lastSynced,
    message,
    otherAccountData,
  ];
}

/// Cloud sync for Pro: signed in, it syncs on launch, when the app comes
/// back, a few seconds after each change, when Pro turns on, and when
/// asked. One sync at a time.
class SyncCubit extends Cubit<SyncState> {
  SyncCubit({
    required this._auth,
    required this._engine,
    required this._cloud,
    required Subscriptions subscriptions,
    required this._settings,
    required this._analytics,
    this._receipts,
    required Stream<bool> proChanges,
    required bool isPro,
    required Stream<void> localWrites,
    this.debounce = const Duration(seconds: 4),
    DateTime Function()? clock,
  }) : _store = subscriptions,
       _clock = clock ?? DateTime.now,
       super(
         SyncState(
           available: _auth.available && _engine != null,
           user: _auth.currentUser,
           isPro: isPro,
           lastSynced: DateTime.tryParse(
             _settings.read(SettingsKeys.syncLast) ?? '',
           ),
         ),
       ) {
    _listeners.addAll([
      _auth.changes.listen(_onUser),
      proChanges.listen((pro) {
        emit(state.copyWith(isPro: pro));
        if (pro) unawaited(sync());
      }),
      localWrites.listen((_) => _soon()),
    ]);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(sync()));
    if (state.user case final user?) unawaited(_signedIn(user));
  }

  final CloudAuth _auth;
  final SyncEngine? _engine;
  final CloudStore? _cloud;
  final Subscriptions _store;
  final ReceiptSync? _receipts;
  final SettingsStore _settings;
  final Analytics _analytics;
  final DateTime Function() _clock;
  final Duration debounce;
  final List<StreamSubscription<Object?>> _listeners = [];
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  Future<void>? _running;

  void _soon() {
    if (!state.canSync) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(sync()));
  }

  Future<void> _onUser(CloudUser? user) async {
    final before = state.user;
    emit(state.copyWith(user: () => user));
    if (user != null && user.id != before?.id) await _signedIn(user);
  }

  Future<void> _signedIn(CloudUser user) async {
    // Data synced by a different account stays out of this one unless the
    // user says otherwise.
    final owner = _settings.read(SettingsKeys.syncOwner);
    if (owner != null && owner != user.id) {
      emit(state.copyWith(otherAccountData: true));
    }
    try {
      // Pro follows the account, so other phones signed in to it get it.
      await _store.logIn(user.id);
      await _cloud?.refreshEntitlement();
    } on Object catch (error, stackTrace) {
      addError(error, stackTrace);
    }
    await sync();
  }

  /// Syncs now if signed in with Pro; overlapping calls share one run.
  Future<void> sync() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<void> _sync() async {
    final engine = _engine;
    if (!state.canSync || engine == null || isClosed) return;
    // The account this run syncs for; it is only recorded as the data's
    // owner if the same account is still signed in at the end.
    final owner = state.user?.id;
    emit(state.copyWith(phase: SyncPhase.syncing, message: () => null));
    try {
      SyncReport report;
      try {
        report = await engine.sync();
      } on CloudPermissionException {
        // Pro was just bought: the server may not know yet. Ask it to
        // check with the store, then try once more.
        await _cloud?.refreshEntitlement();
        report = await engine.sync();
      }
      try {
        await _receipts?.run(report.receiptsToFetch);
      } on Object catch (error, stackTrace) {
        addError(error, stackTrace); // photos retry next time
      }
      final now = _clock();
      if (owner != null && state.user?.id == owner) {
        await _settings.write(SettingsKeys.syncOwner, owner);
      }
      unawaited(_settings.write(SettingsKeys.syncLast, now.toIso8601String()));
      unawaited(_analytics.track(AnalyticsEvent.syncCompleted));
      if (!isClosed) {
        emit(state.copyWith(phase: SyncPhase.idle, lastSynced: now));
      }
    } on CloudPermissionException {
      _failed('Pro could not be confirmed yet. Try again in a minute.');
    } on Object catch (error, stackTrace) {
      addError(error, stackTrace);
      _failed('Could not sync. It will try again when you are online.');
    }
  }

  void _failed(String message) {
    unawaited(_analytics.track(AnalyticsEvent.syncFailed));
    if (!isClosed) {
      emit(state.copyWith(phase: SyncPhase.failed, message: () => message));
    }
  }

  Future<void> signIn(String email, String password) async {
    unawaited(_analytics.track(AnalyticsEvent.signInStarted));
    await _auth.signIn(email, password);
    unawaited(_analytics.track(AnalyticsEvent.signInCompleted));
  }

  /// Returns true when signed in straight away; otherwise a code to confirm
  /// the email is on its way.
  Future<bool> signUp(String email, String password) async {
    unawaited(_analytics.track(AnalyticsEvent.signInStarted));
    final signedIn = await _auth.signUp(email, password);
    if (signedIn) unawaited(_analytics.track(AnalyticsEvent.signInCompleted));
    return signedIn;
  }

  Future<void> confirmSignUp(String email, String code) async {
    await _auth.confirmSignUp(email, code);
    unawaited(_analytics.track(AnalyticsEvent.signInCompleted));
  }

  Future<void> resendConfirmation(String email) =>
      _auth.resendConfirmation(email);

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordReset(email);

  Future<void> resetPassword(String email, String code, String password) async {
    await _auth.resetPassword(email, code, password);
    unawaited(_analytics.track(AnalyticsEvent.signInCompleted));
  }

  /// Another account's data is on this phone: start this account from
  /// its own cloud data (this phone's records are removed).
  Future<void> startFresh() async {
    await _engine?.eraseLocal();
    await _forgetReceipts();
    await _adopt();
  }

  /// Another account's data is on this phone: add it to this account.
  Future<void> keepAndAdd() => _adopt();

  Future<void> _adopt() async {
    final user = state.user;
    if (user == null) return;
    await _settings.write(SettingsKeys.syncOwner, user.id);
    if (!isClosed) emit(state.copyWith(otherAccountData: false));
    await sync();
  }

  Future<void> _forgetReceipts() async {
    await _settings.write(SettingsKeys.receiptsUploaded, null);
    await _settings.write(SettingsKeys.receiptsToFetch, null);
  }

  /// Signs out; the data stays on this phone. A different account signing
  /// in next is asked before this data goes anywhere near it.
  Future<void> signOut() async {
    // Let a running sync finish under this account first.
    await _running?.catchError((Object _) {});
    try {
      await _auth.signOut();
    } finally {
      // Local cleanup runs even if the server could not be told.
      try {
        await _store.logOut();
      } on Object catch (error, stackTrace) {
        addError(error, stackTrace);
      }
      await _settings.write(SettingsKeys.syncCursor, null);
      await _forgetReceipts();
      if (!isClosed) {
        emit(state.copyWith(user: () => null, otherAccountData: false));
      }
    }
  }

  /// Deletes the account and its cloud data; this phone keeps its data.
  Future<void> deleteAccount() async {
    await _running?.catchError((Object _) {});
    await _auth.deleteAccount();
    try {
      // Later purchases on this phone must not go to the deleted account.
      await _store.logOut();
    } on Object catch (error, stackTrace) {
      addError(error, stackTrace);
    }
    await _settings.write(SettingsKeys.syncCursor, null);
    await _forgetReceipts();
    unawaited(_analytics.track(AnalyticsEvent.accountDeleted));
    if (!isClosed) emit(state.copyWith(user: () => null));
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _lifecycle.dispose();
    for (final s in _listeners) {
      await s.cancel();
    }
    return super.close();
  }
}
