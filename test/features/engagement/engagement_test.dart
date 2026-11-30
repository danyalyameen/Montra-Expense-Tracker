import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/engagement/data/engagement_store.dart';
import 'package:expense_tracker/features/engagement/data/store_review.dart';
import 'package:expense_tracker/features/engagement/domain/pro_tips.dart';
import 'package:expense_tracker/features/engagement/domain/review_policy.dart';
import 'package:expense_tracker/features/engagement/presentation/engagement.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

final class CountingReview implements StoreReview {
  int asked = 0;
  @override
  Future<void> request() async => asked++;
  @override
  Future<void> openListing() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 10);

  group('review', () {
    bool ask({
      Duration installed = const Duration(days: 5),
      int transactions = 10,
      DateTime? lastAsked,
    }) => ReviewPolicy.shouldAsk(
      now: now,
      firstOpened: now.subtract(installed),
      lastAsked: lastAsked,
      transactions: transactions,
    );

    test('after 3 days and 5 transactions', () {
      expect(ask(), isTrue);
      expect(ask(installed: const Duration(days: 2)), isFalse);
      expect(ask(transactions: 4), isFalse);
    });

    test('not again for 45 days', () {
      expect(ask(lastAsked: now.subtract(const Duration(days: 30))), isFalse);
      expect(ask(lastAsked: now.subtract(const Duration(days: 46))), isTrue);
    });

    test('never after the user opened the store to rate', () {
      expect(
        ReviewPolicy.shouldAsk(
          now: now,
          firstOpened: now.subtract(const Duration(days: 50)),
          lastAsked: null,
          transactions: 50,
          rated: true,
        ),
        isFalse,
      );
    });

    test('a quick return from the store does not count as rated', () async {
      var clock = now;
      final store = EngagementStore(InMemorySettingsStore({}));
      final e = Engagement(
        store: store,
        review: CountingReview(),
        clock: () => clock,
      );
      await e.openStoreToRate();
      clock = now.add(const Duration(seconds: 20));
      await e.returnedToApp();
      expect(store.rated, isFalse);

      await e.openStoreToRate();
      clock = clock.add(const Duration(minutes: 2));
      await e.returnedToApp();
      expect(store.rated, isTrue);
    });

    test('a happy moment asks once', () async {
      final review = CountingReview();
      final settings = InMemorySettingsStore({
        'first_opened': now.subtract(const Duration(days: 5)).toIso8601String(),
      });
      final e = Engagement(
        store: EngagementStore(settings),
        review: review,
        clock: () => now,
      );
      const empty = LedgerState(ready: true);
      await e.afterHappyMoment(empty);
      expect(review.asked, 0); // no transactions yet
    });
  });

  group('pro tips', () {
    ProTip? due({
      bool isPro = false,
      Duration installed = const Duration(days: 5),
      DateTime? nextAt,
      int wallets = 1,
      int budgets = 0,
      int months = 1,
      String? last,
    }) => ProTips.due(
      isPro: isPro,
      now: now,
      firstOpened: now.subtract(installed),
      nextAt: nextAt,
      wallets: wallets,
      budgetsThisMonth: budgets,
      monthsWithData: months,
      lastShown: last,
    );

    test('never for Pro, never in the first days', () {
      expect(due(isPro: true), isNull);
      expect(due(installed: const Duration(days: 1)), isNull);
    });

    test('waits until the next date', () {
      expect(due(nextAt: now.add(const Duration(days: 1))), isNull);
      expect(due(nextAt: now.subtract(const Duration(days: 1))), isNotNull);
    });

    test('fits what the user does, and rotates', () {
      expect(due(wallets: 2)?.id, 'banks');
      expect(due(budgets: 2)?.id, 'budgets');
      expect(due(wallets: 2, last: 'banks')?.id, 'sync');
      expect(due()?.id, 'sync');
    });
  });
}
