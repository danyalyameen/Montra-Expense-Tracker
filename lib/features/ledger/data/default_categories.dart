import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// Categories every new user starts with. Ids are stable so they can be
/// referenced across devices once sync exists.
const List<Category> defaultCategories = [
  // Expenses
  Category(
    id: 'food',
    name: 'Food & Drinks',
    type: TransactionType.expense,
    iconKey: 'food',
    color: CategoryColor.amber,
  ),
  Category(
    id: 'shopping',
    name: 'Shopping',
    type: TransactionType.expense,
    iconKey: 'shopping',
    color: CategoryColor.rose,
  ),
  Category(
    id: 'transport',
    name: 'Transport',
    type: TransactionType.expense,
    iconKey: 'transport',
    color: CategoryColor.sky,
  ),
  Category(
    id: 'bills',
    name: 'Bills & Utilities',
    type: TransactionType.expense,
    iconKey: 'bills',
    color: CategoryColor.violet,
  ),
  Category(
    id: 'subscriptions',
    name: 'Subscriptions',
    type: TransactionType.expense,
    iconKey: 'subscriptions',
    color: CategoryColor.indigo,
  ),
  Category(
    id: 'health',
    name: 'Health',
    type: TransactionType.expense,
    iconKey: 'health',
    color: CategoryColor.coral,
  ),
  Category(
    id: 'entertainment',
    name: 'Entertainment',
    type: TransactionType.expense,
    iconKey: 'entertainment',
    color: CategoryColor.pink,
  ),
  Category(
    id: 'education',
    name: 'Education',
    type: TransactionType.expense,
    iconKey: 'education',
    color: CategoryColor.teal,
  ),
  Category(
    id: 'travel',
    name: 'Travel',
    type: TransactionType.expense,
    iconKey: 'travel',
    color: CategoryColor.cyan,
  ),
  Category(
    id: 'other_expense',
    name: 'Other',
    type: TransactionType.expense,
    iconKey: 'other',
    color: CategoryColor.slate,
  ),
  // Income
  Category(
    id: 'salary',
    name: 'Salary',
    type: TransactionType.income,
    iconKey: 'salary',
    color: CategoryColor.green,
  ),
  Category(
    id: 'business',
    name: 'Business',
    type: TransactionType.income,
    iconKey: 'business',
    color: CategoryColor.teal,
  ),
  Category(
    id: 'freelance',
    name: 'Freelance',
    type: TransactionType.income,
    iconKey: 'freelance',
    color: CategoryColor.sky,
  ),
  Category(
    id: 'gifts',
    name: 'Gifts',
    type: TransactionType.income,
    iconKey: 'gifts',
    color: CategoryColor.rose,
  ),
  Category(
    id: 'investments',
    name: 'Investments',
    type: TransactionType.income,
    iconKey: 'investments',
    color: CategoryColor.violet,
  ),
  Category(
    id: 'other_income',
    name: 'Other',
    type: TransactionType.income,
    iconKey: 'other',
    color: CategoryColor.slate,
  ),
];
