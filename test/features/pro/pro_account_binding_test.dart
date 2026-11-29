import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  test('a purchase is made for the signed-in account', () async {
    final store = FakeSubscriptions();
    final cubit = ProCubit(
      subscriptions: store,
      analytics: const NoAnalytics(),
      accountId: () => 'user-b',
    );
    expect(await cubit.buy(), isTrue);
    expect(store.loggedIn, ['user-b']);
    expect(store.purchases, 1);
    await cubit.close();
  });

  test('if the store cannot confirm the account, nothing is bought', () async {
    final store = FakeSubscriptions()..logInError = Exception('offline');
    final cubit = ProCubit(
      subscriptions: store,
      analytics: const NoAnalytics(),
      accountId: () => 'user-b',
    );
    expect(await cubit.buy(), isFalse);
    expect(store.purchases, 0);
    expect(cubit.state.message, contains('Could not reach the store'));
    await cubit.restore();
    expect(store.pro, isFalse);
    await cubit.close();
  });

  test('signed out, buying works without an account', () async {
    final store = FakeSubscriptions();
    final cubit = ProCubit(
      subscriptions: store,
      analytics: const NoAnalytics(),
    );
    expect(await cubit.buy(), isTrue);
    expect(store.loggedIn, isEmpty);
    await cubit.close();
  });
}
