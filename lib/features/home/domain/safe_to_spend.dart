import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/reports/domain/report_data.dart';

/// How much can be spent per day for the rest of the month while still
/// paying every bill and saving for every goal:
///
/// (this month's income, received and still expected)
/// − (spent so far) − (bills still to pay) − (monthly goal savings),
/// shared over the days left, today included.
final class SafeToSpend {
  const SafeToSpend({
    required this.perDay,
    required this.leftThisMonth,
    required this.daysLeft,
    required this.bills,
    required this.goals,
  });

  final Money perDay;

  /// Negative when bills and goals need more than is left.
  final Money leftThisMonth;
  final int daysLeft;
  final Money bills;
  final Money goals;

  bool get isOver => leftThisMonth.minorUnits < 0;

  /// `null` until there is income this month to plan with.
  static SafeToSpend? compute(
    LedgerState ledger,
    DateTime now,
    Currency currency,
  ) {
    final totals = ledger.totalsForMonth(now, currency);
    final rest = recurringRestOfMonth(ledger, now, currency);
    final income = totals.income.minorUnits + rest.income.minorUnits;
    if (income <= 0) return null;

    var goals = 0;
    for (final goal in ledger.goals) {
      final needed = ledger.goalMonthlyNeeded(goal, now);
      if (needed != null && needed.currency == currency) {
        goals += needed.minorUnits;
      }
    }

    final left =
        income - totals.expense.minorUnits - rest.bills.minorUnits - goals;
    final daysLeft = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
    return SafeToSpend(
      perDay: Money(left > 0 ? left ~/ daysLeft : 0, currency),
      leftThisMonth: Money(left, currency),
      daysLeft: daysLeft,
      bills: rest.bills,
      goals: Money(goals, currency),
    );
  }
}
