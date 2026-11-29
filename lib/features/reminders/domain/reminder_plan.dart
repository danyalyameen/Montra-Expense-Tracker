import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// One notification to show at [at].
final class PlannedReminder extends Equatable {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.ruleId,
  });

  /// Stable for the same bill, day and kind, so rescheduling replaces it.
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final String ruleId;

  @override
  List<Object?> get props => [id, at, title, body, ruleId];
}

/// What to tell the user about their recurring expenses, within [horizon]
/// and never in the past:
///
/// - bills they pay by hand: the evening before (6 PM) and the morning
///   they are due (9 AM);
/// - subscriptions recorded automatically: the morning they renew;
/// - free trials: three days before and the evening before they turn into
///   a charge, while there is still time to cancel.
///
/// Capped at [limit] soonest, since iOS keeps at most 64 pending
/// notifications per app. Rescheduled on every launch and every change, so
/// the window keeps rolling forward.
List<PlannedReminder> planReminders(
  Iterable<RecurringRule> rules, {
  required DateTime now,
  required String Function(RecurringRule rule) amountLabel,
  Duration horizon = const Duration(days: 45),
  int limit = 60,
}) {
  final until = now.add(horizon);
  final reminders = <PlannedReminder>[];

  void add(
    RecurringRule rule,
    DateTime day,
    String kind,
    DateTime at,
    String title,
    String body,
  ) {
    if (!at.isAfter(now) || at.isAfter(until)) return;
    reminders.add(
      PlannedReminder(
        id: _id(rule.id, day, kind),
        at: at,
        title: title,
        body: body,
        ruleId: rule.id,
      ),
    );
  }

  for (final rule in rules) {
    if (rule.type != TransactionType.expense) continue;
    final amount = amountLabel(rule);

    final trialEnd = rule.trialEndsOn;
    final trialDay = trialEnd == null
        ? null
        : DateTime(trialEnd.year, trialEnd.month, trialEnd.day);
    if (trialDay != null) {
      add(
        rule,
        trialDay,
        'trial3',
        _at(trialDay, -3, 10),
        '${rule.name} free trial ends in 3 days',
        'Then $amount. Cancel before then if you do not want to pay.',
      );
      add(
        rule,
        trialDay,
        'trial1',
        _at(trialDay, -1, 18),
        '${rule.name} free trial ends tomorrow',
        'Cancel today to avoid being charged $amount.',
      );
    }

    for (var due = rule.nextDue; !due.isAfter(until);) {
      if (rule.endsOn != null && due.isAfter(rule.endsOn!)) break;
      final day = DateTime(due.year, due.month, due.day);
      if (rule.autoPost) {
        add(
          rule,
          day,
          'renews',
          _at(day, 0, 9),
          '${rule.name} renews today',
          '$amount, recorded automatically.',
        );
      } else {
        // The trial warning already covers the evening before.
        if (day != trialDay) {
          add(
            rule,
            day,
            'before',
            _at(day, -1, 18),
            '${rule.name} is due tomorrow',
            '$amount. Tap to see your upcoming payments.',
          );
        }
        add(
          rule,
          day,
          'due',
          _at(day, 0, 9),
          '${rule.name} is due today',
          '$amount. Tap to mark it paid.',
        );
      }
      due = rule.nextAfter(due);
    }
  }

  reminders.sort((a, b) => a.at.compareTo(b.at));
  return reminders.take(limit).toList();
}

/// [hour] o'clock, [days] from [day].
DateTime _at(DateTime day, int days, int hour) =>
    DateTime(day.year, day.month, day.day + days, hour);

/// FNV-1a, folded to a positive 31-bit int (notification ids are Java
/// ints). Unlike `String.hashCode`, it is the same on every run.
int _id(String ruleId, DateTime day, String kind) {
  var hash = 0x811c9dc5;
  for (final unit
      in '$ruleId|${day.year}-${day.month}-${day.day}|$kind'.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}
