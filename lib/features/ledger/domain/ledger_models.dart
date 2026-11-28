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
  }) : assert(type != TransactionType.transfer, 'Transfers have no category.');

  final String id;
  final String name;

  /// Income or expense.
  final TransactionType type;

  /// Stable key mapped to an icon by `AppIcons.category`.
  final String iconKey;
  final CategoryColor color;

  @override
  List<Object> get props => [id, name, type, iconKey, color];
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

/// Everything in the ledger at one point in time.
final class LedgerSnapshot extends Equatable {
  const LedgerSnapshot({
    this.wallets = const [],
    this.categories = const [],
    this.transactions = const [],
    this.budgets = const [],
  });

  final List<Wallet> wallets;
  final List<Category> categories;

  /// Newest first.
  final List<LedgerTransaction> transactions;
  final List<Budget> budgets;

  @override
  List<Object> get props => [wallets, categories, transactions, budgets];
}

/// First day of [date]'s month, for grouping by month.
DateTime monthOf(DateTime date) => DateTime(date.year, date.month);
