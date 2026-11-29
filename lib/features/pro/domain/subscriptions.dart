import 'package:equatable/equatable.dart';

enum ProPlan { monthly, yearly }

/// A plan as the store sells it to this user, in their currency.
final class ProOffer extends Equatable {
  const ProOffer({
    required this.plan,
    required this.price,
    required this.priceAmount,
    required this.currencyCode,
  });

  final ProPlan plan;

  /// Formatted by the store, e.g. "$4.99" or "Rs 1,400".
  final String price;
  final double priceAmount;
  final String currencyCode;

  @override
  List<Object?> get props => [plan, price, priceAmount, currencyCode];
}

sealed class PurchaseOutcome {
  const PurchaseOutcome();
}

final class PurchaseSucceeded extends PurchaseOutcome {
  const PurchaseSucceeded();
}

final class PurchaseCancelled extends PurchaseOutcome {
  const PurchaseCancelled();
}

/// Approved later (e.g. paying cash at a shop); Pro turns on when it clears.
final class PurchasePending extends PurchaseOutcome {
  const PurchasePending();
}

final class PurchaseFailed extends PurchaseOutcome {
  const PurchaseFailed(this.message);

  /// Written for the user.
  final String message;
}

/// The Pro subscription, sold through Google Play / the App Store via
/// RevenueCat. The store is the source of truth for who is Pro.
abstract interface class Subscriptions {
  /// Whether the user has Pro right now, as last known.
  bool get isPro;

  /// Emits whenever Pro turns on or off (purchase, renewal, expiry).
  Stream<bool> get proChanges;

  Future<void> init();

  /// The plans on sale; empty when the store cannot be reached.
  Future<List<ProOffer>> offers();

  Future<PurchaseOutcome> buy(ProPlan plan);

  /// Brings back a purchase made on another phone or before a reinstall.
  /// Returns whether Pro is active afterwards.
  Future<bool> restore();

  /// Ties purchases to the signed-in account, so Pro follows the user.
  Future<void> logIn(String userId);

  Future<void> logOut();

  /// Where the user manages or cancels their subscription in the store.
  Future<Uri?> manageUrl();
}

/// No store in this build (no RevenueCat key): nothing is for sale.
final class UnavailableSubscriptions implements Subscriptions {
  const UnavailableSubscriptions();

  @override
  bool get isPro => false;

  @override
  Stream<bool> get proChanges => const Stream.empty();

  @override
  Future<void> init() async {}

  @override
  Future<List<ProOffer>> offers() async => const [];

  @override
  Future<PurchaseOutcome> buy(ProPlan plan) async =>
      const PurchaseFailed('Purchases are not available in this build.');

  @override
  Future<bool> restore() async => false;

  @override
  Future<void> logIn(String userId) async {}

  @override
  Future<void> logOut() async {}

  @override
  Future<Uri?> manageUrl() async => null;
}
