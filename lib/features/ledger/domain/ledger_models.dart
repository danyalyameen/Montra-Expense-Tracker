import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/money.dart';

enum TransactionType { income, expense, transfer }

/// Palette slot for a category; the design system maps it to real colors.
enum CategoryColor {
  amber,
  rose,
  sky,
  violet,
  indigo,
  coral,
  pink,
  teal,
  cyan,
  green,
  slate,
}

final class Category extends Equatable {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.iconKey,
    required this.color,
    this.parentId,
    this.argb,
  }) : assert(type != TransactionType.transfer, 'Transfers have no category.');

  final String id;
  final String name;

  /// Income or expense.
  final TransactionType type;

  /// Stable key mapped to an icon by `AppIcons.category`.
  final String iconKey;

  /// One of the app's colors; used unless [argb] is set.
  final CategoryColor color;

  /// The main category this is a subcategory of ("Groceries" under
  /// "Food & Drinks"); `null` for a main category. One level only.
  final String? parentId;

  /// A color the user picked themselves (alpha included), as 0xAARRGGBB.
  final int? argb;

  bool get isSubcategory => parentId != null;

  Category copyWith({
    String? name,
    String? iconKey,
    CategoryColor? color,
    int? Function()? argb,
    String? Function()? parentId,
  }) => Category(
    id: id,
    name: name ?? this.name,
    type: type,
    iconKey: iconKey ?? this.iconKey,
    color: color ?? this.color,
    parentId: parentId != null ? parentId() : this.parentId,
    argb: argb != null ? argb() : this.argb,
  );

  @override
  List<Object?> get props => [id, name, type, iconKey, color, parentId, argb];
}

enum WalletType { cash, bank, card }

final class Wallet extends Equatable {
  const Wallet({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalance,
  });

  final String id;
  final String name;
  final WalletType type;

  /// Balance when the wallet was added; its currency is the wallet's.
  final Money openingBalance;

  @override
  List<Object> get props => [id, name, type, openingBalance];
}

/// One money movement. [amount] is always positive; [type] gives direction.
final class LedgerTransaction extends Equatable {
  const LedgerTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.walletId,
    required this.occurredAt,
    this.categoryId,
    this.toWalletId,
    this.note = '',
    this.receiptPath,
  }) : assert(
         (type == TransactionType.transfer) == (toWalletId != null),
         'Transfers, and only transfers, have a destination wallet.',
       );

  /// Generated on the device (UUID v4), so saving twice is an upsert and can
  /// never create a duplicate, and sync can merge records safely later.
  final String id;
  final TransactionType type;
  final Money amount;
  final String walletId;
  final String? toWalletId;
  final String? categoryId;
  final String note;
  final DateTime occurredAt;

  /// A photo of the receipt, stored on this device.
  final String? receiptPath;

  @override
  List<Object?> get props => [
    id,
    type,
    amount,
    walletId,
    toWalletId,
    categoryId,
    note,
    occurredAt,
    receiptPath,
  ];
}

/// A monthly spending limit for one expense category.
final class Budget extends Equatable {
  const Budget({
    required this.id,
    required this.categoryId,
    required this.limit,
    required this.month,
    this.alertPercent,
  });

  final String id;
  final String categoryId;
  final Money limit;

  /// First day of the budget's month.
  final DateTime month;

  /// Warn when spending reaches this share of [limit]; `null` for no alert.
  final int? alertPercent;

  @override
  List<Object?> get props => [id, categoryId, limit, month, alertPercent];
}

enum RecurringFrequency { weekly, monthly, yearly }

/// A bill, subscription or salary that repeats: rent on the 1st, Netflix
/// every month, a yearly domain renewal.
final class RecurringRule extends Equatable {
  const RecurringRule({
    required this.id,
    required this.name,
    required this.type,
    required this.amount,
    required this.walletId,
    required this.frequency,
    required this.nextDue,
    this.categoryId,
    this.interval = 1,
    this.autoPost = false,
    this.endsOn,
    this.trialEndsOn,
    this.previousAmount,
    this.priceChangedOn,
  }) : assert(type != TransactionType.transfer, 'Transfers do not repeat.'),
       assert(interval >= 1, 'Interval is at least 1.');

  final String id;
  final String name;
  final TransactionType type;
  final Money amount;
  final String walletId;
  final String? categoryId;
  final RecurringFrequency frequency;

  /// Repeats every [interval] [frequency] units (e.g. every 3 months).
  final int interval;

  /// The next date this payment is expected.
  final DateTime nextDue;

  /// Record the transaction automatically when it falls due, instead of
  /// asking the user to mark it as paid.
  final bool autoPost;

  /// Last date it may occur; `null` repeats forever.
  final DateTime? endsOn;

  /// When a free trial turns into the first charge, so the user can be
  /// warned in time to cancel.
  final DateTime? trialEndsOn;

  /// What it cost before its last price change, and when that changed.
  final Money? previousAmount;
  final DateTime? priceChangedOn;

  /// Still in a free trial at [now].
  bool inTrial(DateTime now) =>
      trialEndsOn != null && now.isBefore(trialEndsOn!);

  /// The relative price change, e.g. 0.17 for 17% more; `null` if the
  /// price never changed.
  double? get priceChange {
    final before = previousAmount;
    if (before == null ||
        before.minorUnits == 0 ||
        before.currency != amount.currency) {
      return null;
    }
    return (amount.minorUnits - before.minorUnits) / before.minorUnits;
  }

  /// Rough yearly cost.
  int get yearlyMinorUnits => monthlyMinorUnits * 12;

  /// The due date after [from], following this rule's schedule. Monthly
  /// dates on the 29th–31st fall back to the month's last day.
  DateTime nextAfter(DateTime from) {
    switch (frequency) {
      case RecurringFrequency.weekly:
        return from.add(Duration(days: 7 * interval));
      case RecurringFrequency.monthly:
        return _addMonths(from, interval, nextDue.day);
      case RecurringFrequency.yearly:
        return _addMonths(from, 12 * interval, nextDue.day);
    }
  }

  /// Rough monthly cost, for "your subscriptions cost X a month".
  int get monthlyMinorUnits => switch (frequency) {
    RecurringFrequency.weekly =>
      (amount.minorUnits * 52 / 12 / interval).round(),
    RecurringFrequency.monthly => (amount.minorUnits / interval).round(),
    RecurringFrequency.yearly => (amount.minorUnits / 12 / interval).round(),
  };

  RecurringRule copyWith({
    DateTime? nextDue,
    Money? amount,
    DateTime? Function()? endsOn,
    Money? Function()? previousAmount,
    DateTime? Function()? priceChangedOn,
  }) => RecurringRule(
    id: id,
    name: name,
    type: type,
    amount: amount ?? this.amount,
    walletId: walletId,
    categoryId: categoryId,
    frequency: frequency,
    interval: interval,
    nextDue: nextDue ?? this.nextDue,
    autoPost: autoPost,
    endsOn: endsOn != null ? endsOn() : this.endsOn,
    trialEndsOn: trialEndsOn,
    previousAmount: previousAmount != null
        ? previousAmount()
        : this.previousAmount,
    priceChangedOn: priceChangedOn != null
        ? priceChangedOn()
        : this.priceChangedOn,
  );

  /// The same rule filed under [categoryId].
  RecurringRule withCategory(String? categoryId) => RecurringRule(
    id: id,
    name: name,
    type: type,
    amount: amount,
    walletId: walletId,
    categoryId: categoryId,
    frequency: frequency,
    interval: interval,
    nextDue: nextDue,
    autoPost: autoPost,
    endsOn: endsOn,
    trialEndsOn: trialEndsOn,
    previousAmount: previousAmount,
    priceChangedOn: priceChangedOn,
  );

  static DateTime _addMonths(DateTime from, int months, int preferredDay) {
    final firstOfTarget = DateTime(from.year, from.month + months);
    final lastDay = DateTime(
      firstOfTarget.year,
      firstOfTarget.month + 1,
      0,
    ).day;
    return DateTime(
      firstOfTarget.year,
      firstOfTarget.month,
      preferredDay > lastDay ? lastDay : preferredDay,
      from.hour,
      from.minute,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    type,
    amount,
    walletId,
    categoryId,
    frequency,
    interval,
    nextDue,
    autoPost,
    endsOn,
    trialEndsOn,
    previousAmount,
    priceChangedOn,
  ];
}

/// Money being set aside for something: a trip, an emergency fund, a phone.
final class Goal extends Equatable {
  const Goal({
    required this.id,
    required this.name,
    required this.target,
    required this.iconKey,
    required this.color,
    required this.createdAt,
    this.targetDate,
  });

  final String id;
  final String name;
  final Money target;
  final String iconKey;
  final CategoryColor color;
  final DateTime createdAt;
  final DateTime? targetDate;

  @override
  List<Object?> get props => [
    id,
    name,
    target,
    iconKey,
    color,
    createdAt,
    targetDate,
  ];
}

/// Money added to (or, if negative, taken from) a [Goal].
final class GoalContribution extends Equatable {
  const GoalContribution({
    required this.id,
    required this.goalId,
    required this.amount,
    required this.date,
  });

  final String id;
  final String goalId;
  final Money amount;
  final DateTime date;

  @override
  List<Object> get props => [id, goalId, amount, date];
}

enum DebtDirection {
  /// I lent money; they owe me.
  lent,

  /// I borrowed money; I owe them.
  borrowed,
}

/// Money lent to or borrowed from a person.
final class Debt extends Equatable {
  const Debt({
    required this.id,
    required this.person,
    required this.direction,
    required this.amount,
    required this.date,
    this.dueDate,
    this.note = '',
  });

  final String id;
  final String person;
  final DebtDirection direction;
  final Money amount;
  final DateTime date;
  final DateTime? dueDate;
  final String note;

  @override
  List<Object?> get props => [
    id,
    person,
    direction,
    amount,
    date,
    dueDate,
    note,
  ];
}

/// A (partial) repayment of a [Debt].
final class DebtPayment extends Equatable {
  const DebtPayment({
    required this.id,
    required this.debtId,
    required this.amount,
    required this.date,
  });

  final String id;
  final String debtId;
  final Money amount;
  final DateTime date;

  @override
  List<Object> get props => [id, debtId, amount, date];
}

/// Everything in the ledger at one point in time.
final class LedgerSnapshot extends Equatable {
  const LedgerSnapshot({
    this.wallets = const [],
    this.categories = const [],
    this.transactions = const [],
    this.budgets = const [],
    this.recurring = const [],
    this.goals = const [],
    this.goalContributions = const [],
    this.debts = const [],
    this.debtPayments = const [],
  });

  final List<Wallet> wallets;
  final List<Category> categories;

  /// Newest first.
  final List<LedgerTransaction> transactions;
  final List<Budget> budgets;

  /// Soonest due first.
  final List<RecurringRule> recurring;
  final List<Goal> goals;
  final List<GoalContribution> goalContributions;
  final List<Debt> debts;
  final List<DebtPayment> debtPayments;

  LedgerSnapshot copyWith({
    List<Wallet>? wallets,
    List<Category>? categories,
    List<LedgerTransaction>? transactions,
    List<Budget>? budgets,
    List<RecurringRule>? recurring,
    List<Goal>? goals,
    List<GoalContribution>? goalContributions,
    List<Debt>? debts,
    List<DebtPayment>? debtPayments,
  }) => LedgerSnapshot(
    wallets: wallets ?? this.wallets,
    categories: categories ?? this.categories,
    transactions: transactions ?? this.transactions,
    budgets: budgets ?? this.budgets,
    recurring: recurring ?? this.recurring,
    goals: goals ?? this.goals,
    goalContributions: goalContributions ?? this.goalContributions,
    debts: debts ?? this.debts,
    debtPayments: debtPayments ?? this.debtPayments,
  );

  @override
  List<Object> get props => [
    wallets,
    categories,
    transactions,
    budgets,
    recurring,
    goals,
    goalContributions,
    debts,
    debtPayments,
  ];
}

/// First day of [date]'s month, for grouping by month.
DateTime monthOf(DateTime date) => DateTime(date.year, date.month);
