import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

final class ProState extends Equatable {
  const ProState({
    this.isPro = false,
    this.offers = const [],
    this.loadingOffers = false,
    this.selected = ProPlan.yearly,
    this.purchasing = false,
    this.restoring = false,
    this.message,
  });

  final bool isPro;
  final List<ProOffer> offers;
  final bool loadingOffers;
  final ProPlan selected;
  final bool purchasing;
  final bool restoring;

  /// Something to tell the user after a purchase or restore.
  final String? message;

  bool get busy => purchasing || restoring;

  ProOffer? offerFor(ProPlan plan) =>
      offers.where((o) => o.plan == plan).firstOrNull;

  /// How much cheaper the yearly plan is than 12 months, e.g. 0.17.
  double? get yearlySaving {
    final monthly = offerFor(ProPlan.monthly)?.priceAmount;
    final yearly = offerFor(ProPlan.yearly)?.priceAmount;
    if (monthly == null || yearly == null || monthly <= 0) return null;
    return 1 - yearly / (monthly * 12);
  }

  ProState copyWith({
    bool? isPro,
    List<ProOffer>? offers,
    bool? loadingOffers,
    ProPlan? selected,
    bool? purchasing,
    bool? restoring,
    String? Function()? message,
  }) => ProState(
    isPro: isPro ?? this.isPro,
    offers: offers ?? this.offers,
    loadingOffers: loadingOffers ?? this.loadingOffers,
    selected: selected ?? this.selected,
    purchasing: purchasing ?? this.purchasing,
    restoring: restoring ?? this.restoring,
    message: message != null ? message() : this.message,
  );

  @override
  List<Object?> get props => [
    isPro,
    offers,
    loadingOffers,
    selected,
    purchasing,
    restoring,
    message,
  ];
}

/// Pro status and the paywall.
///
/// Double-tap safe: while a purchase or restore is running, further taps
/// are ignored, and the store itself refuses a second purchase of an
/// active subscription.
class ProCubit extends Cubit<ProState> {
  ProCubit({
    required this._subscriptions,
    required this._analytics,
    String? Function()? accountId,
  }) : _accountId = accountId ?? (() => null),
       super(ProState(isPro: _subscriptions.isPro)) {
    _sub = _subscriptions.proChanges.listen(
      (pro) => emit(state.copyWith(isPro: pro)),
    );
  }

  final Subscriptions _subscriptions;

  /// The signed-in cloud account, if any: purchases must belong to it.
  final String? Function() _accountId;

  /// Makes sure the store charges and credits the signed-in account, not
  /// one that was signed in before. False if that cannot be confirmed.
  Future<bool> _bindAccount() async {
    final id = _accountId();
    if (id == null) return true;
    try {
      await _subscriptions.logIn(id);
      return true;
    } on Object {
      return false;
    }
  }

  static const String _offline =
      'Could not reach the store. Check your connection and try again.';
  final Analytics _analytics;
  late final StreamSubscription<bool> _sub;

  /// Opening the paywall: loads the plans in the user's currency.
  Future<void> open({String source = 'profile'}) async {
    unawaited(
      _analytics.track(
        AnalyticsEvent.paywallViewed,
        properties: {'source': source},
      ),
    );
    if (state.offers.isNotEmpty || state.loadingOffers) return;
    emit(state.copyWith(loadingOffers: true, message: () => null));
    final offers = await _subscriptions.offers();
    if (isClosed) return;
    emit(state.copyWith(offers: offers, loadingOffers: false));
  }

  void select(ProPlan plan) => emit(state.copyWith(selected: plan));

  /// Returns `true` once Pro is active.
  Future<bool> buy() async {
    if (state.busy || state.isPro) return state.isPro;
    final plan = state.selected;
    emit(state.copyWith(purchasing: true, message: () => null));
    unawaited(
      _analytics.track(
        AnalyticsEvent.purchaseStarted,
        properties: {'plan': plan.name},
      ),
    );
    if (!await _bindAccount()) {
      if (!isClosed) {
        emit(state.copyWith(purchasing: false, message: () => _offline));
      }
      return false;
    }
    final outcome = await _subscriptions.buy(plan);
    if (isClosed) return false;
    final (event, message) = switch (outcome) {
      PurchaseSucceeded() => (AnalyticsEvent.purchaseCompleted, null),
      PurchaseCancelled() => (AnalyticsEvent.purchaseCancelled, null),
      PurchasePending() => (
        AnalyticsEvent.purchaseStarted,
        'Your payment is pending. Pro turns on as soon as it clears.',
      ),
      PurchaseFailed(:final message) => (
        AnalyticsEvent.purchaseFailed,
        message,
      ),
    };
    if (outcome is! PurchasePending) {
      unawaited(_analytics.track(event, properties: {'plan': plan.name}));
    }
    final pro = outcome is PurchaseSucceeded || _subscriptions.isPro;
    emit(state.copyWith(purchasing: false, isPro: pro, message: () => message));
    return pro;
  }

  Future<void> restore() async {
    if (state.busy) return;
    emit(state.copyWith(restoring: true, message: () => null));
    unawaited(_analytics.track(AnalyticsEvent.restoreStarted));
    if (!await _bindAccount()) {
      if (!isClosed) {
        emit(state.copyWith(restoring: false, message: () => _offline));
      }
      return;
    }
    final pro = await _subscriptions.restore();
    if (isClosed) return;
    if (pro) unawaited(_analytics.track(AnalyticsEvent.restoreCompleted));
    emit(
      state.copyWith(
        restoring: false,
        isPro: pro,
        message: () => pro
            ? 'Welcome back. Pro is active.'
            : 'No Pro purchase was found for this store account.',
      ),
    );
  }

  Future<Uri?> manageUrl() => _subscriptions.manageUrl();

  @override
  Future<void> close() async {
    await _sub.cancel();
    return super.close();
  }
}
