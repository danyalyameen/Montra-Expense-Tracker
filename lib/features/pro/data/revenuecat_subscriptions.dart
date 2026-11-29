import 'dart:async';

import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// [Subscriptions] through RevenueCat, which talks to Google Play Billing
/// (and the App Store later) and validates receipts server side.
final class RevenueCatSubscriptions implements Subscriptions {
  RevenueCatSubscriptions(this._apiKey);

  /// The entitlement configured in the RevenueCat dashboard.
  static const String entitlement = 'pro';

  final String _apiKey;
  final StreamController<bool> _changes = StreamController.broadcast();
  bool _isPro = false;

  @override
  bool get isPro => _isPro;

  @override
  Stream<bool> get proChanges => _changes.stream;

  void _update(CustomerInfo info) {
    final pro = info.entitlements.active.containsKey(entitlement);
    if (pro != _isPro) {
      _isPro = pro;
      _changes.add(pro);
    }
  }

  @override
  Future<void> init() async {
    await Purchases.configure(PurchasesConfiguration(_apiKey));
    Purchases.addCustomerInfoUpdateListener(_update);
    try {
      _update(await Purchases.getCustomerInfo());
    } on PlatformException {
      // Offline: Pro shows once the store answers.
    }
  }

  @override
  Future<List<ProOffer>> offers() async {
    try {
      final current = (await Purchases.getOfferings()).current;
      if (current == null) return const [];
      return [
        if (current.monthly case final p?) _offer(ProPlan.monthly, p),
        if (current.annual case final p?) _offer(ProPlan.yearly, p),
      ];
    } on PlatformException {
      return const [];
    }
  }

  static ProOffer _offer(ProPlan plan, Package package) => ProOffer(
    plan: plan,
    price: package.storeProduct.priceString,
    priceAmount: package.storeProduct.price,
    currencyCode: package.storeProduct.currencyCode,
  );

  @override
  Future<PurchaseOutcome> buy(ProPlan plan) async {
    try {
      final current = (await Purchases.getOfferings()).current;
      final package = plan == ProPlan.monthly
          ? current?.monthly
          : current?.annual;
      if (package == null) {
        return const PurchaseFailed(
          'This plan is not available right now. Please try again later.',
        );
      }
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _update(result.customerInfo);
      return _isPro ? const PurchaseSucceeded() : const PurchasePending();
    } on PlatformException catch (e) {
      return switch (PurchasesErrorHelper.getErrorCode(e)) {
        PurchasesErrorCode.purchaseCancelledError => const PurchaseCancelled(),
        PurchasesErrorCode.paymentPendingError => const PurchasePending(),
        // Bought before (another phone, a reinstall): bring it back.
        PurchasesErrorCode.productAlreadyPurchasedError =>
          await restore()
              ? const PurchaseSucceeded()
              : const PurchaseFailed(
                  'You already own this. Use Restore purchases.',
                ),
        PurchasesErrorCode.networkError => const PurchaseFailed(
          'No connection. Check your internet and try again.',
        ),
        PurchasesErrorCode.purchaseNotAllowedError => const PurchaseFailed(
          'Purchases are not allowed on this device.',
        ),
        _ => const PurchaseFailed(
          'The purchase did not go through. You have not been charged.',
        ),
      };
    }
  }

  @override
  Future<bool> restore() async {
    try {
      _update(await Purchases.restorePurchases());
    } on PlatformException {
      return false;
    }
    return _isPro;
  }

  @override
  Future<void> logIn(String userId) async {
    _update((await Purchases.logIn(userId)).customerInfo);
  }

  @override
  Future<void> logOut() async {
    _update(await Purchases.logOut());
  }

  @override
  Future<Uri?> manageUrl() async {
    try {
      final url = (await Purchases.getCustomerInfo()).managementURL;
      return url == null ? null : Uri.tryParse(url);
    } on PlatformException {
      return null;
    }
  }
}
