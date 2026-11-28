import 'dart:developer' as developer;

/// Product analytics events, modelled as a funnel so drop-off is visible:
/// app open → onboarding → first wallet → first transaction → paywall →
/// purchase.
///
/// Privacy rule: never attach amounts, balances, category names, notes or any
/// other financial data to an event. Properties are limited to coarse,
/// non-identifying values (e.g. `source: 'settings'`, `plan: 'yearly'`).
enum AnalyticsEvent {
  appOpened('app_opened'),
  onboardingStarted('onboarding_started'),
  onboardingCompleted('onboarding_completed'),
  walletCreated('wallet_created'),
  firstTransactionAdded('first_transaction_added'),
  transactionAdded('transaction_added'),
  budgetCreated('budget_created'),
  paywallViewed('paywall_viewed'),
  purchaseStarted('purchase_started'),
  purchaseCompleted('purchase_completed'),
  purchaseCancelled('purchase_cancelled'),
  purchaseFailed('purchase_failed'),
  restoreStarted('restore_started'),
  restoreCompleted('restore_completed');

  const AnalyticsEvent(this.wireName);

  /// Stable name sent to the analytics backend. Never rename once shipped,
  /// or historical funnels break.
  final String wireName;
}

abstract interface class Analytics {
  Future<void> track(
    AnalyticsEvent event, {
    Map<String, Object> properties = const {},
  });

  Future<void> screen(String name);

  /// Users can opt out of analytics in Settings.
  Future<void> setEnabled({required bool enabled});
}

final class DebugAnalytics implements Analytics {
  bool _enabled = true;

  @override
  Future<void> track(
    AnalyticsEvent event, {
    Map<String, Object> properties = const {},
  }) async {
    if (!_enabled) return;
    developer.log('${event.wireName} $properties', name: 'Analytics');
  }

  @override
  Future<void> screen(String name) async {
    if (!_enabled) return;
    developer.log('screen: $name', name: 'Analytics');
  }

  @override
  Future<void> setEnabled({required bool enabled}) async {
    _enabled = enabled;
  }
}
