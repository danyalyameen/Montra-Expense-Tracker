import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';

/// Income and expense for one month, for the cash flow chart.
typedef MonthFlow = ({DateTime month, Money income, Money expense});

/// One slice of the spending donut.
typedef CategoryShare = ({Category? category, Money amount, double share});

/// Where the balance is heading by the end of the month.
typedef CashFlowForecast = ({
  Money balanceNow,
  Money expectedIncome,
  Money upcomingBills,
  Money typicalSpending,
  Money projectedBalance,
  DateTime endOfMonth,
});

/// Everything the financial report shows for one month, computed from the
/// ledger. Pure and synchronous, so it is easy to test.
final class ReportData {
  const ReportData._({
    required this.month,
    required this.currency,
    required this.income,
    required this.expense,
    required this.cashFlow,
    required this.categories,
    required this.dailySpend,
    required this.previousDailySpend,
    required this.averageDailySpend,
    required this.transactionCount,
    required this.biggestExpense,
    required this.forecast,
  });

  factory ReportData.compute(
    LedgerState ledger, {
    required DateTime month,
    required Currency currency,
    required DateTime now,
    int historyMonths = 6,
  }) {
    final start = monthOf(month);
    final daysInMonth = DateTime(start.year, start.month + 1, 0).day;
    final isCurrent = start == monthOf(now);
    final daysElapsed = isCurrent ? now.day : daysInMonth;

    final inMonth = [
      for (final t in ledger.transactionsInMonth(start))
        if (t.amount.currency == currency) t,
    ];
    final expenses = [
      for (final t in inMonth)
        if (t.type == TransactionType.expense) t,
    ];
    final totals = ledger.totalsForMonth(start, currency);

    // Cash flow history, oldest first.
    final cashFlow = <MonthFlow>[
      for (var i = historyMonths - 1; i >= 0; i--)
        () {
          final m = DateTime(start.year, start.month - i);
          final t = ledger.totalsForMonth(m, currency);
          return (month: m, income: t.income, expense: t.expense);
        }(),
    ];

    // Spending by main category (subcategories roll up), largest first.
    final byCategory = <String?, int>{};
    for (final t in expenses) {
      final id = ledger.mainCategoryOf(t.categoryId)?.id ?? t.categoryId;
      byCategory[id] = (byCategory[id] ?? 0) + t.amount.minorUnits;
    }
    final total = totals.expense.minorUnits;
    final categories = [
      for (final MapEntry(key: id, value: amount) in byCategory.entries)
        (
          category: ledger.categoryById(id),
          amount: Money(amount, currency),
          share: total == 0 ? 0.0 : amount / total,
        ),
    ]..sort((a, b) => b.amount.minorUnits.compareTo(a.amount.minorUnits));

    LedgerTransaction? biggest;
    for (final t in expenses) {
      if (biggest == null || t.amount.minorUnits > biggest.amount.minorUnits) {
        biggest = t;
      }
    }

    return ReportData._(
      month: start,
      currency: currency,
      income: totals.income,
      expense: totals.expense,
      cashFlow: cashFlow,
      categories: categories,
      dailySpend: _cumulativeDaily(
        ledger,
        start,
        currency,
        days: isCurrent ? daysElapsed : daysInMonth,
      ),
      previousDailySpend: _cumulativeDaily(
        ledger,
        DateTime(start.year, start.month - 1),
        currency,
      ),
      averageDailySpend: Money(
        daysElapsed == 0
            ? 0
            : (totals.expense.minorUnits / daysElapsed).round(),
        currency,
      ),
      transactionCount: inMonth.length,
      biggestExpense: biggest,
      forecast: isCurrent ? _forecast(ledger, now, currency) : null,
    );
  }

  final DateTime month;
  final Currency currency;
  final Money income;
  final Money expense;

  /// Oldest month first; the last entry is [month].
  final List<MonthFlow> cashFlow;
  final List<CategoryShare> categories;

  /// Running total of spending for each day so far (index 0 = day 1).
  final List<Money> dailySpend;

  /// The same for the previous month, for comparison.
  final List<Money> previousDailySpend;
  final Money averageDailySpend;
  final int transactionCount;
  final LedgerTransaction? biggestExpense;

  /// Only for the current month.
  final CashFlowForecast? forecast;

  Money get net => income - expense;

  /// Share of income kept, or `null` without income.
  double? get savingsRate =>
      income.isPositive ? net.minorUnits / income.minorUnits : null;

  /// Spending so far versus the previous month by the same day, as a
  /// fraction (-0.2 = 20% less), or `null` without a comparison.
  double? get paceVsPreviousMonth {
    if (dailySpend.isEmpty || previousDailySpend.isEmpty) return null;
    final day = dailySpend.length - 1;
    final previous =
        previousDailySpend[day.clamp(0, previousDailySpend.length - 1)];
    if (!previous.isPositive) return null;
    return (dailySpend.last.minorUnits - previous.minorUnits) /
        previous.minorUnits;
  }

  static List<Money> _cumulativeDaily(
    LedgerState ledger,
    DateTime month,
    Currency currency, {
    int? days,
  }) {
    final count = days ?? DateTime(month.year, month.month + 1, 0).day;
    final perDay = List<int>.filled(count, 0);
    for (final t in ledger.transactionsInMonth(month)) {
      if (t.type != TransactionType.expense || t.amount.currency != currency) {
        continue;
      }
      final index = t.occurredAt.day - 1;
      if (index < count) perDay[index] += t.amount.minorUnits;
    }
    var running = 0;
    return [for (final amount in perDay) Money(running += amount, currency)];
  }

  /// Balance now, plus recurring income and minus recurring bills still due
  /// this month, minus everyday spending at this month's pace so far.
  static CashFlowForecast _forecast(
    LedgerState ledger,
    DateTime now,
    Currency currency,
  ) {
    final endOfMonth = DateTime(now.year, now.month + 1, 0, 23, 59);
    final daysInMonth = endOfMonth.day;
    final daysLeft = daysInMonth - now.day;

    final rest = recurringRestOfMonth(ledger, now, currency);
    final income = rest.income.minorUnits;
    final bills = rest.bills.minorUnits;

    // Everyday spending: this month's expenses that did not come from a
    // recurring payment (those ids contain '@').
    var everyday = 0;
    for (final t in ledger.transactionsInMonth(now)) {
      if (t.type == TransactionType.expense &&
          t.amount.currency == currency &&
          !t.id.contains('@') &&
          !t.occurredAt.isAfter(now)) {
        everyday += t.amount.minorUnits;
      }
    }
    final perDay = now.day == 0 ? 0 : everyday / now.day;
    final typical = (perDay * daysLeft).round();

    final balance = ledger.balance(currency);
    return (
      balanceNow: balance,
      expectedIncome: Money(income, currency),
      upcomingBills: Money(bills, currency),
      typicalSpending: Money(typical, currency),
      projectedBalance: Money(
        balance.minorUnits + income - bills - typical,
        currency,
      ),
      endOfMonth: endOfMonth,
    );
  }
}

/// Recurring income and bills not yet recorded from now to the end of
/// [now]'s month, including bills already due but not marked paid.
({Money income, Money bills}) recurringRestOfMonth(
  LedgerState ledger,
  DateTime now,
  Currency currency,
) {
  final endOfMonth = DateTime(now.year, now.month + 1, 0, 23, 59);
  var income = 0;
  var bills = 0;
  for (final rule in ledger.activeRecurring) {
    if (rule.amount.currency != currency) continue;
    for (var due = rule.nextDue; !due.isAfter(endOfMonth);) {
      if (rule.endsOn != null && due.isAfter(rule.endsOn!)) break;
      if (rule.type == TransactionType.income) {
        income += rule.amount.minorUnits;
      } else {
        bills += rule.amount.minorUnits;
      }
      due = rule.nextAfter(due);
    }
  }
  return (income: Money(income, currency), bills: Money(bills, currency));
}
