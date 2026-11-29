import 'dart:async';

import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/reminders/domain/daily_review.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Whether the evening "review today" notification is on, and keeping it
/// scheduled: only on days with transactions, once a day, a little after
/// the time the user usually stops spending.
class DailyReviewCubit extends Cubit<bool> {
  DailyReviewCubit({
    required this._scheduler,
    required this._settings,
    required this._ledger,
    required this._currency,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(_settings.read(SettingsKeys.dailyReview) != 'false') {
    _subscription = _ledger.stream
        .where((s) => s.ready)
        .map((s) => s.snapshot.transactions)
        .distinct(listEquals)
        .listen((_) => unawaited(sync()));
    if (_ledger.state.ready) unawaited(sync());
  }

  final ReminderScheduler _scheduler;
  final SettingsStore _settings;
  final LedgerCubit _ledger;
  final Currency Function() _currency;
  final DateTime Function() _clock;
  late final StreamSubscription<List<LedgerTransaction>> _subscription;
  Future<void> _queue = Future.value();

  /// Turns it on (asking for notification permission) or off. Returns
  /// `false`, staying off, if permission is refused.
  Future<bool> setEnabled({required bool enabled}) async {
    if (enabled) {
      final granted = await _scheduler.requestPermission().catchError(
        (Object _) => false,
      );
      if (!granted || isClosed) return false;
    }
    emit(enabled);
    await _settings.write(SettingsKeys.dailyReview, '$enabled');
    await sync();
    return true;
  }

  /// Schedules or cancels today's review. Runs one at a time.
  Future<void> sync() => _queue = _queue.then((_) async {
    if (isClosed) return;
    final now = _clock();
    final transactions = _ledger.state.transactions;
    final lastSent = DateTime.tryParse(
      _settings.read(SettingsKeys.dailyReviewLast) ?? '',
    );
    final at = state
        ? DailyReview.nextFor(
            transactions: transactions,
            now: now,
            lastSent: lastSent,
          )
        : null;
    // Keep the record of one already sent today; otherwise remember this.
    final sentToday =
        lastSent != null &&
        !lastSent.isAfter(now) &&
        lastSent.day == now.day &&
        lastSent.month == now.month &&
        lastSent.year == now.year;
    try {
      if (at != null || !sentToday) {
        await _scheduler.scheduleDailyReview(
          at,
          body: at == null
              ? ''
              : DailyReview.body(transactions, now, _currency()),
        );
      }
      if (at != null) {
        await _settings.write(
          SettingsKeys.dailyReviewLast,
          at.toIso8601String(),
        );
      }
    } on Object catch (error, stackTrace) {
      if (!isClosed) addError(error, stackTrace);
    }
  });

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
