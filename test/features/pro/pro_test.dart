import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('ProCubit', () {
    late FakeSubscriptions store;
    late RecordingAnalytics analytics;

    Future<ProCubit> open({FakeSubscriptions? with_}) async {
      store = with_ ?? FakeSubscriptions();
      analytics = RecordingAnalytics();
      final cubit = ProCubit(subscriptions: store, analytics: analytics);
      addTearDown(cubit.close);
      await cubit.open(source: 'test');
      return cubit;
    }

    test('loads plans and works out the yearly saving', () async {
      final cubit = await open();
      expect(cubit.state.offers, hasLength(2));
      expect(cubit.state.selected, ProPlan.yearly);
      expect(cubit.state.yearlySaving, closeTo(0.165, 0.001)); // ~17%
      expect(analytics.events.first.$1, AnalyticsEvent.paywallViewed);
      expect(analytics.events.first.$2, {'source': 'test'});
    });

    test('a double tap buys once', () async {
      final cubit = await open();
      store.holdPurchase = Completer();
      final first = cubit.buy();
      final second = cubit.buy(); // ignored while the first runs
      expect(cubit.state.purchasing, isTrue);
      store.holdPurchase!.complete();
      expect(await first, isTrue);
      expect(await second, isFalse);
      expect(store.purchases, 1);
      expect(cubit.state.isPro, isTrue);
      expect(await cubit.buy(), isTrue); // already Pro: nothing bought
      expect(store.purchases, 1);
      expect(analytics.names, contains(AnalyticsEvent.purchaseCompleted));
    });

    test('cancelled, pending and failed purchases', () async {
      final cubit = await open(
        with_: FakeSubscriptions(nextOutcome: const PurchaseCancelled()),
      );
      expect(await cubit.buy(), isFalse);
      expect(cubit.state.message, isNull);
      expect(analytics.names, contains(AnalyticsEvent.purchaseCancelled));

      store.nextOutcome = const PurchasePending();
      expect(await cubit.buy(), isFalse);
      expect(cubit.state.message, contains('pending'));

      store.nextOutcome = const PurchaseFailed('No connection.');
      expect(await cubit.buy(), isFalse);
      expect(cubit.state.message, 'No connection.');
      expect(cubit.state.purchasing, isFalse);
    });

    test('restore brings Pro back, or says nothing was found', () async {
      final cubit = await open();
      await cubit.restore();
      expect(cubit.state.isPro, isFalse);
      expect(cubit.state.message, contains('No Pro purchase'));

      store.restorable = true;
      await cubit.restore();
      expect(cubit.state.isPro, isTrue);
      expect(analytics.names, contains(AnalyticsEvent.restoreCompleted));
    });

    test('follows renewals and expiry from the store', () async {
      final cubit = await open();
      store.changes.add(true);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.isPro, isTrue);
      store.changes.add(false);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.isPro, isFalse);
    });
  });

  testWidgets('Profile opens the paywall and Pro can be bought', (
    tester,
  ) async {
    final store = FakeSubscriptions();
    await tester.pumpApp(
      size: const Size(390, 1600),
      initialLocation: AppRoutes.profile,
      subscriptions: store,
    );
    await tester.tap(find.bySemanticsLabel('Get Pro'));
    await tester.pumpAndSettle();

    expect(find.text('Expense Tracker Pro'), findsOneWidget);
    expect(find.text('Save 17%'), findsOneWidget);
    expect(find.text(r'$4.17 a month'), findsOneWidget);
    expect(find.text(r'$4.99'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Monthly, ')));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pumpAndSettle();

    expect(store.purchases, 1);
    expect(find.text('You are Pro. Thank you!'), findsOneWidget);
    expect(find.bySemanticsLabel('Manage subscription'), findsOneWidget);
  });
}
