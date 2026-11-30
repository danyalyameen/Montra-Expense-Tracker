import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

/// Income and expense totals for one period.
typedef PeriodTotals = ({Money income, Money expense});

final class LedgerState extends Equatable {
  const LedgerState({
    this.snapshot = const LedgerSnapshot(),
    this.ready = false,
  });

  final LedgerSnapshot snapshot;

  /// False until the first snapshot arrives; screens show skeletons.
  final bool ready;

  List<LedgerTransaction> get transactions => snapshot.transactions;
  List<Wallet> get wallets => snapshot.wallets;
  List<Category> get categories => snapshot.categories;
  List<Budget> get budgets => snapshot.budgets;
  List<RecurringRule> get recurring => snapshot.recurring;
  List<Goal> get goals => snapshot.goals;
  List<Debt> get debts => snapshot.debts;

  Category? categoryById(String? id) {
    if (id == null) return null;
    for (final category in snapshot.categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  Wallet? walletById(String? id) {
    if (id == null) return null;
    for (final wallet in snapshot.wallets) {
      if (wallet.id == id) return wallet;
    }
    return null;
  }

  LedgerTransaction? transactionById(String? id) {
    if (id == null) return null;
    for (final transaction in snapshot.transactions) {
      if (transaction.id == id) return transaction;
    }
    return null;
  }

  List<Category> categoriesFor(TransactionType type) => [
    for (final category in snapshot.categories)
      if (category.type == type) category,
  ];

  /// Main categories of [type], without subcategories.
  List<Category> topCategoriesFor(TransactionType type) => [
    for (final category in snapshot.categories)
      if (category.type == type && category.parentId == null) category,
  ];

  List<Category> subcategoriesOf(String id) => [
    for (final category in snapshot.categories)
      if (category.parentId == id) category,
  ];

  /// [id] and its subcategories.
  Set<String> categoryFamily(String id) => {
    id,
    for (final sub in subcategoriesOf(id)) sub.id,
  };

  /// The main category [id] belongs to: its parent, or itself.
  Category? mainCategoryOf(String? id) {
    final category = categoryById(id);
    if (category?.parentId == null) return category;
    return categoryById(category!.parentId) ?? category;
  }

  /// "Food & Drinks › Groceries", or just the name of a main category.
  String categoryPath(String? id) {
    final category = categoryById(id);
    if (category == null) return '';
    final parent = categoryById(category.parentId);
    return parent == null ? category.name : '${parent.name} › ${category.name}';
  }

  /// How many transactions, budgets and recurring payments use [id].
  int categoryUses(String id) =>
      snapshot.transactions.where((t) => t.categoryId == id).length +
      snapshot.budgets.where((b) => b.categoryId == id).length +
      snapshot.recurring.where((r) => r.categoryId == id).length;

  /// The [type]'s categories used most in the 60 days before [now], most
  /// used first: one-tap choices when adding a transaction.
  List<Category> frequentCategories(
    TransactionType type,
    DateTime now, {
    int limit = 4,
  }) {
    final since = now.subtract(const Duration(days: 60));
    final counts = <String, int>{};
    for (final t in snapshot.transactions) {
      final id = t.categoryId;
      if (t.type != type || id == null || t.occurredAt.isBefore(since)) {
        continue;
      }
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final ids = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [for (final id in ids.take(limit)) ?categoryById(id)];
  }

  /// The wallet the latest [type] transaction used, if it still exists.
  Wallet? lastWalletFor(TransactionType type) {
    for (final t in snapshot.transactions) {
      if (t.type == type) return walletById(t.walletId);
    }
    return null;
  }

  /// Total across all wallets in [currency]. Amounts in other currencies are
  /// left out until multi-currency conversion arrives.
  Money balance(Currency currency) {
    var total = 0;
    for (final wallet in snapshot.wallets) {
      if (wallet.openingBalance.currency == currency) {
        total += wallet.openingBalance.minorUnits;
      }
    }
    for (final t in snapshot.transactions) {
      if (t.amount.currency != currency) continue;
      switch (t.type) {
        case TransactionType.income:
          total += t.amount.minorUnits;
        case TransactionType.expense:
          total -= t.amount.minorUnits;
        case TransactionType.transfer:
          break; // Moves money between wallets; the total is unchanged.
      }
    }
    return Money(total, currency);
  }

  Money walletBalance(Wallet wallet) {
    var total = wallet.openingBalance.minorUnits;
    final currency = wallet.openingBalance.currency;
    for (final t in snapshot.transactions) {
      if (t.amount.currency != currency) continue;
      final units = t.amount.minorUnits;
      if (t.walletId == wallet.id) {
        total += t.type == TransactionType.income ? units : -units;
      } else if (t.toWalletId == wallet.id) {
        total += units;
      }
    }
    return Money(total, currency);
  }

  List<LedgerTransaction> transactionsInMonth(DateTime month) {
    final start = monthOf(month);
    return [
      for (final t in snapshot.transactions)
        if (monthOf(t.occurredAt) == start) t,
    ];
  }

  /// This month's income and expense, for one wallet when [walletId] is set.
  PeriodTotals totalsForMonth(
    DateTime month,
    Currency currency, {
    String? walletId,
  }) {
    var income = 0;
    var expense = 0;
    for (final t in transactionsInMonth(month)) {
      if (t.amount.currency != currency) continue;
      if (walletId != null && t.walletId != walletId) continue;
      if (t.type == TransactionType.income) income += t.amount.minorUnits;
      if (t.type == TransactionType.expense) expense += t.amount.minorUnits;
    }
    return (income: Money(income, currency), expense: Money(expense, currency));
  }

  /// How much was spent in [categoryId] and its subcategories during
  /// [month].
  Money spentInCategory(String categoryId, DateTime month, Currency currency) {
    final family = categoryFamily(categoryId);
    var total = 0;
    for (final t in transactionsInMonth(month)) {
      if (t.type == TransactionType.expense &&
          family.contains(t.categoryId) &&
          t.amount.currency == currency) {
        total += t.amount.minorUnits;
      }
    }
    return Money(total, currency);
  }

  List<Budget> budgetsForMonth(DateTime month) => [
    for (final budget in snapshot.budgets)
      if (budget.month == monthOf(month)) budget,
  ];

  // Goals ------------------------------------------------------------------

  Goal? goalById(String id) {
    for (final goal in snapshot.goals) {
      if (goal.id == id) return goal;
    }
    return null;
  }

  Money goalSaved(Goal goal) {
    var total = 0;
    for (final c in snapshot.goalContributions) {
      if (c.goalId == goal.id && c.amount.currency == goal.target.currency) {
        total += c.amount.minorUnits;
      }
    }
    return Money(total, goal.target.currency);
  }

  /// 0–1 share of the target saved so far.
  double goalProgress(Goal goal) {
    if (goal.target.minorUnits <= 0) return 1;
    return (goalSaved(goal).minorUnits / goal.target.minorUnits).clamp(0, 1);
  }

  /// How much to set aside each month to reach the goal on its target date,
  /// or `null` when there is no date or it is already reached.
  Money? goalMonthlyNeeded(Goal goal, DateTime now) {
    final date = goal.targetDate;
    if (date == null) return null;
    final remaining = goal.target - goalSaved(goal);
    if (!remaining.isPositive) return null;
    final months = (date.year - now.year) * 12 + date.month - now.month;
    final divisor = months < 1 ? 1 : months;
    return Money((remaining.minorUnits / divisor).ceil(), remaining.currency);
  }

  // Debts ------------------------------------------------------------------

  Debt? debtById(String id) {
    for (final debt in snapshot.debts) {
      if (debt.id == id) return debt;
    }
    return null;
  }

  Money debtPaid(Debt debt) {
    var total = 0;
    for (final p in snapshot.debtPayments) {
      if (p.debtId == debt.id && p.amount.currency == debt.amount.currency) {
        total += p.amount.minorUnits;
      }
    }
    return Money(total, debt.amount.currency);
  }

  Money debtRemaining(Debt debt) {
    final left = debt.amount - debtPaid(debt);
    return left.isNegative ? Money.zero(left.currency) : left;
  }

  bool debtSettled(Debt debt) => debtRemaining(debt).isZero;

  /// What others owe you and what you owe, in [currency].
  ({Money owedToMe, Money iOwe}) debtTotals(Currency currency) {
    var owed = 0;
    var owe = 0;
    for (final debt in snapshot.debts) {
      if (debt.amount.currency != currency) continue;
      final left = debtRemaining(debt).minorUnits;
      if (debt.direction == DebtDirection.lent) {
        owed += left;
      } else {
        owe += left;
      }
    }
    return (owedToMe: Money(owed, currency), iOwe: Money(owe, currency));
  }

  // Recurring --------------------------------------------------------------

  RecurringRule? recurringById(String id) {
    for (final rule in snapshot.recurring) {
      if (rule.id == id) return rule;
    }
    return null;
  }

  /// Rules that are still running (not past their end date).
  List<RecurringRule> get activeRecurring => [
    for (final rule in snapshot.recurring)
      if (rule.endsOn == null || !rule.nextDue.isAfter(rule.endsOn!)) rule,
  ];

  /// Due today or earlier and not yet recorded.
  List<RecurringRule> recurringDue(DateTime now) {
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    return [
      for (final rule in activeRecurring)
        if (rule.nextDue.isBefore(endOfToday)) rule,
    ];
  }

  /// Due after today and within [days].
  List<RecurringRule> recurringUpcoming(DateTime now, {int days = 30}) {
    final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);
    final horizon = startOfTomorrow.add(Duration(days: days));
    return [
      for (final rule in activeRecurring)
        if (!rule.nextDue.isBefore(startOfTomorrow) &&
            rule.nextDue.isBefore(horizon))
          rule,
    ];
  }

  /// Rules that stopped: cancelled by the user or past their end date.
  List<RecurringRule> get endedRecurring => [
    for (final rule in snapshot.recurring)
      if (rule.endsOn != null && rule.nextDue.isAfter(rule.endsOn!)) rule,
  ];

  /// Running rules still in a free trial at [now], soonest to end first.
  List<RecurringRule> recurringInTrial(DateTime now) => [
    for (final rule in activeRecurring)
      if (rule.inTrial(now)) rule,
  ]..sort((a, b) => a.trialEndsOn!.compareTo(b.trialEndsOn!));

  /// What the expenses among [rules] cost a year, in [currency].
  Money yearlyCostOf(Iterable<RecurringRule> rules, Currency currency) {
    var total = 0;
    for (final rule in rules) {
      if (rule.type == TransactionType.expense &&
          rule.amount.currency == currency) {
        total += rule.yearlyMinorUnits;
      }
    }
    return Money(total, currency);
  }

  /// Monthly cost of recurring expenses (subscriptions, bills, rent).
  Money recurringMonthlyCost(Currency currency) {
    var total = 0;
    for (final rule in activeRecurring) {
      if (rule.type == TransactionType.expense &&
          rule.amount.currency == currency) {
        total += rule.monthlyMinorUnits;
      }
    }
    return Money(total, currency);
  }

  @override
  List<Object> get props => [snapshot, ready];
}

/// App-wide view of the ledger. Screens read derived values from
/// [LedgerState]; writes go through the repository.
class LedgerCubit extends Cubit<LedgerState> {
  LedgerCubit(this._repository) : super(const LedgerState()) {
    _subscription = _repository.watch().listen(
      (snapshot) => emit(LedgerState(snapshot: snapshot, ready: true)),
    );
  }

  final LedgerRepository _repository;
  late final StreamSubscription<LedgerSnapshot> _subscription;
  static const Uuid _uuid = Uuid();

  LedgerRepository get repository => _repository;

  /// The wallet new transactions go to by default. Creates a "Cash" wallet
  /// in [currency] the first time it is needed, so a new user can add an
  /// expense immediately without any setup.
  Future<Wallet> ensureDefaultWallet(Currency currency) async {
    final wallets = _repository.current.wallets;
    if (wallets.isNotEmpty) return wallets.first;
    final wallet = Wallet(
      id: _uuid.v4(),
      name: 'Cash',
      type: WalletType.cash,
      openingBalance: Money.zero(currency),
    );
    await _repository.saveWallet(wallet);
    return wallet;
  }

  Future<void> addWallet({
    required String name,
    required WalletType type,
    required Money openingBalance,
  }) => _repository.saveWallet(
    Wallet(
      id: _uuid.v4(),
      name: name,
      type: type,
      openingBalance: openingBalance,
    ),
  );

  Future<void> deleteTransaction(String id) =>
      _repository.deleteTransaction(id);

  Future<void> deleteBudget(String id) => _repository.deleteBudget(id);

  // Recurring --------------------------------------------------------------

  /// Records one occurrence of [rule] and moves it to its next due date.
  ///
  /// The transaction id is derived from the rule and the due date, so
  /// recording the same occurrence twice (a double tap, or startup
  /// processing racing a tap) can never create two transactions.
  Future<void> markRecurringPaid(RecurringRule rule, {DateTime? paidAt}) async {
    final due = rule.nextDue;
    await _repository.saveTransaction(
      LedgerTransaction(
        id: recurringOccurrenceId(rule, due),
        type: rule.type,
        amount: rule.amount,
        walletId: rule.walletId,
        categoryId: rule.categoryId,
        note: rule.name,
        occurredAt: paidAt ?? due,
      ),
    );
    await _repository.saveRecurring(
      rule.copyWith(nextDue: rule.nextAfter(due)),
    );
  }

  /// Moves [rule] to its next due date without recording anything.
  Future<void> skipRecurring(RecurringRule rule) => _repository.saveRecurring(
    rule.copyWith(nextDue: rule.nextAfter(rule.nextDue)),
  );

  /// Records every occurrence of auto-recorded rules due today or earlier,
  /// dated on its due date. Runs at launch, when the app comes back to the
  /// foreground and at midnight, so a subscription shows up on the exact
  /// day it renews. Returns how many transactions were added.
  ///
  /// Safe to call repeatedly or concurrently: occurrence ids come from the
  /// rule and date, and overlapping calls share one run.
  Future<int> postDueRecurring(DateTime now) =>
      _posting ??= _postDue(now).whenComplete(() => _posting = null);

  Future<int>? _posting;

  Future<int> _postDue(DateTime now) async {
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    var posted = 0;
    for (final original in _repository.current.recurring) {
      if (!original.autoPost) continue;
      var rule = original;
      // Cap catch-up so a rule left for years cannot flood the ledger.
      for (var i = 0; i < 36 && rule.nextDue.isBefore(endOfToday); i++) {
        if (rule.endsOn != null && rule.nextDue.isAfter(rule.endsOn!)) break;
        await markRecurringPaid(rule);
        posted++;
        rule = rule.copyWith(nextDue: rule.nextAfter(rule.nextDue));
      }
    }
    return posted;
  }

  /// Stops [rule] from its next payment on; it stays listed as cancelled,
  /// with what cancelling saves.
  Future<void> cancelRecurring(RecurringRule rule) => _repository.saveRecurring(
    rule.copyWith(endsOn: () => rule.nextDue.subtract(const Duration(days: 1))),
  );

  /// Starts a cancelled [rule] again from its next date after [now].
  Future<void> resumeRecurring(RecurringRule rule, DateTime now) async {
    var next = rule.nextDue;
    while (next.isBefore(DateTime(now.year, now.month, now.day))) {
      next = rule.nextAfter(next);
    }
    await _repository.saveRecurring(
      rule.copyWith(endsOn: () => null, nextDue: next),
    );
  }

  static String recurringOccurrenceId(RecurringRule rule, DateTime due) =>
      '${rule.id}@${due.year}-${due.month}-${due.day}';

  /// Saves [category]. A main category's subcategories take on its color.
  Future<void> saveCategory(Category category) async {
    await _repository.saveCategory(category);
    if (category.isSubcategory) return;
    for (final sub in state.subcategoriesOf(category.id)) {
      if (sub.color != category.color || sub.argb != category.argb) {
        await _repository.saveCategory(
          sub.copyWith(color: category.color, argb: () => category.argb),
        );
      }
    }
  }

  /// Deletes [id] with its subcategories. Whatever used them moves to
  /// [moveTo]. Returns `false`, deleting nothing, when something uses them
  /// and there is nowhere to move it, or when it is the last main category
  /// of its kind.
  Future<bool> deleteCategory(String id, {String? moveTo}) async {
    final category = state.categoryById(id);
    if (category == null) return false;
    final family = state.categoryFamily(id);
    final used = family.any((c) => state.categoryUses(c) > 0);
    if ((used && moveTo == null) || family.contains(moveTo)) return false;
    if (!category.isSubcategory &&
        state.topCategoriesFor(category.type).length <= 1) {
      return false;
    }
    await _repository.deleteCategories(family, moveTo: moveTo);
    return true;
  }

  /// Replaces every record with [snapshot] (restoring a backup).
  Future<void> replaceAll(LedgerSnapshot snapshot) =>
      _repository.replaceAll(snapshot);

  /// Saves [rule]. A new amount on an existing rule is remembered as a
  /// price change, so quiet subscription price rises get noticed.
  Future<void> saveRecurring(RecurringRule rule, {DateTime? now}) {
    final existing = state.snapshot.recurring
        .where((r) => r.id == rule.id)
        .firstOrNull;
    final changed =
        existing != null &&
        existing.amount.currency == rule.amount.currency &&
        existing.amount != rule.amount;
    return _repository.saveRecurring(
      changed
          ? rule.copyWith(
              previousAmount: () => existing.amount,
              priceChangedOn: () => now ?? DateTime.now(),
            )
          : rule,
    );
  }

  Future<void> deleteRecurring(String id) => _repository.deleteRecurring(id);

  // Goals ------------------------------------------------------------------

  Future<void> saveGoal(Goal goal) => _repository.saveGoal(goal);

  Future<void> addToGoal(String goalId, Money amount, {DateTime? at}) =>
      _repository.saveGoalContribution(
        GoalContribution(
          id: _uuid.v4(),
          goalId: goalId,
          amount: amount,
          date: at ?? DateTime.now(),
        ),
      );

  Future<void> deleteGoal(String id) => _repository.deleteGoal(id);

  // Debts ------------------------------------------------------------------

  Future<void> saveDebt(Debt debt) => _repository.saveDebt(debt);

  Future<void> recordDebtPayment(String debtId, Money amount, {DateTime? at}) =>
      _repository.saveDebtPayment(
        DebtPayment(
          id: _uuid.v4(),
          debtId: debtId,
          amount: amount,
          date: at ?? DateTime.now(),
        ),
      );

  Future<void> deleteDebt(String id) => _repository.deleteDebt(id);

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
