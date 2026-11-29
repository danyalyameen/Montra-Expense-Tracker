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

/// Reminders for the bills the user pays by hand (auto-recorded ones need
/// nothing from them): the evening before at 6 PM and the morning it is
/// due at 9 AM, within [horizon] and never in the past.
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

  for (final rule in rules) {
    if (rule.type != TransactionType.expense || rule.autoPost) continue;
    final amount = amountLabel(rule);
    for (var due = rule.nextDue; !due.isAfter(until);) {
      if (rule.endsOn != null && due.isAfter(rule.endsOn!)) break;
      final day = DateTime(due.year, due.month, due.day);
      final eveningBefore = DateTime(day.year, day.month, day.day - 1, 18);
      final morning = DateTime(day.year, day.month, day.day, 9);
      if (eveningBefore.isAfter(now)) {
        reminders.add(
          PlannedReminder(
            id: _id(rule.id, day, 'before'),
            at: eveningBefore,
            title: '${rule.name} is due tomorrow',
            body: '$amount. Tap to see your upcoming payments.',
            ruleId: rule.id,
          ),
        );
      }
      if (morning.isAfter(now)) {
        reminders.add(
          PlannedReminder(
            id: _id(rule.id, day, 'due'),
            at: morning,
            title: '${rule.name} is due today',
            body: '$amount. Tap to mark it paid.',
            ruleId: rule.id,
          ),
        );
      }
      due = rule.nextAfter(due);
    }
  }

  reminders.sort((a, b) => a.at.compareTo(b.at));
  return reminders.take(limit).toList();
}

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
