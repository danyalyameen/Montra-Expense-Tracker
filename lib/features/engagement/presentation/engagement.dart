import 'dart:async';

import 'package:expense_tracker/features/engagement/data/engagement_store.dart';
import 'package:expense_tracker/features/engagement/data/store_review.dart';
import 'package:expense_tracker/features/engagement/domain/pro_tips.dart';
import 'package:expense_tracker/features/engagement/domain/review_policy.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';

/// Review prompts and Pro tips, timed so they help rather than nag.
final class Engagement {
  Engagement({
    required this.store,
    required this.review,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    unawaited(store.markFirstOpened(_clock()));
  }

  final EngagementStore store;
  final StoreReview review;
  final DateTime Function() _clock;

  /// After a happy moment: Google's review dialog, if it is time.
  Future<void> afterHappyMoment(LedgerState ledger) async {
    final now = _clock();
    if (!ReviewPolicy.shouldAsk(
      now: now,
      firstOpened: store.firstOpened,
      lastAsked: store.reviewAsked,
      transactions: ledger.transactions.length,
      rated: store.rated,
    )) {
      return;
    }
    await store.markReviewAsked(now);
    try {
      await review.request();
    } on Object {
      // No Play Store (emulators, sideloads): nothing to show.
    }
  }

  /// Opens the store page and stops review prompts for good.
  Future<void> openStoreToRate() async {
    await store.markRated();
    await review.openListing();
  }

  ProTip? tipFor(LedgerState ledger, {required bool isPro}) {
    final now = _clock();
    final months = {
      for (final t in ledger.transactions)
        DateTime(t.occurredAt.year, t.occurredAt.month),
    };
    return ProTips.due(
      isPro: isPro,
      now: now,
      firstOpened: store.firstOpened,
      nextAt: store.tipNextAt,
      wallets: ledger.wallets.length,
      budgetsThisMonth: ledger.budgetsForMonth(now).length,
      monthsWithData: months.length,
      lastShown: store.tipLast,
    );
  }

  Future<void> dismissTip(ProTip tip) =>
      store.tipSeen(tip.id, _clock().add(ProTips.afterDismiss));

  Future<void> openedTip(ProTip tip) =>
      store.tipSeen(tip.id, _clock().add(ProTips.every));
}
