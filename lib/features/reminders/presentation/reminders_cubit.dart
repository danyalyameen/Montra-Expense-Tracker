import 'dart:async';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/reminders/domain/reminder_plan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Whether bill reminders are on, and keeping the scheduled notifications
/// in step with the user's recurring bills: on launch, whenever a bill is
/// added, changed, paid or skipped, and when the setting changes.
class RemindersCubit extends Cubit<bool> {
  RemindersCubit({
    required this._scheduler,
    required this._settings,
    required this._ledger,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(_settings.read(SettingsKeys.billReminders) == 'true') {
    _subscription = _ledger.stream
        .where((s) => s.ready)
        .map((s) => s.snapshot.recurring)
        .distinct(listEquals)
        .listen((_) => unawaited(_sync()));
    // Time has moved on since the last launch: roll the window forward.
    if (state && _ledger.state.ready) unawaited(_sync());
  }

  final ReminderScheduler _scheduler;
  final SettingsStore _settings;
  final LedgerCubit _ledger;
  final DateTime Function() _clock;
  late final StreamSubscription<List<RecurringRule>> _subscription;
  Future<void> _queue = Future.value();

  /// Turns reminders on or off. Turning on asks for permission first and
  /// returns `false`, staying off, if it is refused.
  Future<bool> setEnabled({required bool enabled}) async {
    if (enabled == state) return true;
    if (enabled) {
      final granted = await _scheduler.requestPermission().catchError(
        (Object _) => false,
      );
      if (!granted || isClosed) return false;
    }
    emit(enabled);
    unawaited(_settings.write(SettingsKeys.billReminders, '$enabled'));
    await _sync();
    return true;
  }

  /// Runs one at a time, so a burst of changes never interleaves the
  /// cancel-and-schedule steps.
  Future<void> _sync() => _queue = _queue.then((_) async {
    if (isClosed) return;
    final reminders = state
        ? planReminders(
            _ledger.state.activeRecurring,
            now: _clock(),
            amountLabel: (rule) => rule.amount.format(),
          )
        : const <PlannedReminder>[];
    try {
      await _scheduler.replaceAll(reminders);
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
