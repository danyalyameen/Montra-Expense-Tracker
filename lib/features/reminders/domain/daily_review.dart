import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// The evening "review today" notification: when to send it, and whether
/// to send it at all.
abstract final class DailyReview {
  /// Used until there are enough days to learn from.
  static const Duration fallback = Duration(hours: 21);
  static const Duration earliest = Duration(hours: 19);
  static const Duration latest = Duration(hours: 23, minutes: 30);

  /// After the user's usual last transaction of the day.
  static const Duration after = Duration(minutes: 30);

  /// Days with transactions needed before the time is learned.
  static const int minDays = 5;

  /// The time of day the user has usually finished spending: a little after
  /// the 75th percentile of each day's last transaction over 30 days.
  /// Transactions Tilly recorded on its own at midnight are left out.
  static Duration usualEndOfDay(
    Iterable<LedgerTransaction> transactions,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final since = today.subtract(const Duration(days: 30));
    final lastByDay = <DateTime, Duration>{};
    for (final t in transactions) {
      final at = t.occurredAt;
      if (at.isBefore(since) || !at.isBefore(today)) continue;
      if (at.hour == 0 && at.minute == 0 && at.second == 0) continue;
      final day = DateTime(at.year, at.month, at.day);
      final time = at.difference(day);
      final previous = lastByDay[day];
      if (previous == null || time > previous) lastByDay[day] = time;
    }
    if (lastByDay.length < minDays) return fallback;
    final times = lastByDay.values.toList()..sort();
    final p75 = times[((times.length - 1) * 0.75).round()];
    final at = p75 + after;
    if (at < earliest) return earliest;
    if (at > latest) return latest;
    return at;
  }

  /// When to send today's review, or null for none: no transactions today,
  /// already sent today, or too late now.
  static DateTime? nextFor({
    required List<LedgerTransaction> transactions,
    required DateTime now,
    DateTime? lastSent,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final todays = transactions.where(
      (t) => !t.occurredAt.isBefore(today) && t.occurredAt.isBefore(tomorrow),
    );
    if (todays.isEmpty) return null;
    if (lastSent != null &&
        !lastSent.isBefore(today) &&
        !lastSent.isAfter(now)) {
      return null; // Already went out today.
    }
    var at = today.add(usualEndOfDay(transactions, now));
    // Still busy later than usual: wait until a while after the latest.
    final latestToday = todays
        .map((t) => t.occurredAt)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final afterLatest = latestToday.add(const Duration(minutes: 45));
    if (afterLatest.isAfter(at)) at = afterLatest;
    if (!at.isAfter(now) || !at.isBefore(today.add(latest + after))) {
      return null;
    }
    return at;
  }

  /// "You spent £42.10 and received £20.00 today."
  static String body(
    List<LedgerTransaction> transactions,
    DateTime now,
    Currency currency,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    var spent = 0;
    var received = 0;
    var count = 0;
    for (final t in transactions) {
      if (t.occurredAt.isBefore(today) ||
          !t.occurredAt.isBefore(today.add(const Duration(days: 1)))) {
        continue;
      }
      count++;
      if (t.amount.currency.code != currency.code) continue;
      if (t.type == TransactionType.expense) spent += t.amount.minorUnits;
      if (t.type == TransactionType.income) received += t.amount.minorUnits;
    }
    final parts = [
      if (spent > 0) 'you spent ${Money(spent, currency).format()}',
      if (received > 0) 'received ${Money(received, currency).format()}',
    ];
    final what = parts.isEmpty
        ? '$count ${count == 1 ? 'transaction' : 'transactions'} today'
        : '${parts.join(' and ')} today';
    return '${what[0].toUpperCase()}${what.substring(1)}. '
        'Take a moment to check them.';
  }
}
