import 'package:drift/drift.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

part 'ledger_database.g.dart';

// Money is stored as an integer number of minor units plus an ISO 4217
// currency code, never as a floating point number. Enums are stored by
// name so reordering them can never corrupt data.

@DataClassName('WalletRow')
class Wallets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<WalletType>()();
  IntColumn get openingMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<TransactionType>()();
  TextColumn get iconKey => text()();
  TextColumn get color => textEnum<CategoryColor>()();
  // Added in schema 4.
  TextColumn get parentId => text().nullable()();
  IntColumn get argb => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionRow')
@TableIndex(name: 'transactions_by_date', columns: {#occurredAt})
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get walletId => text()();
  TextColumn get toWalletId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get occurredAt => dateTime()();
  // Added in schema 3.
  TextColumn get receiptPath => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text()();
  IntColumn get limitMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  DateTimeColumn get month => dateTime()();
  IntColumn get alertPercent => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('RecurringRow')
class RecurringRules extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<TransactionType>()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get walletId => text()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get frequency => textEnum<RecurringFrequency>()();
  IntColumn get interval => integer().withDefault(const Constant(1))();
  DateTimeColumn get nextDue => dateTime()();
  BoolColumn get autoPost => boolean().withDefault(const Constant(false))();
  DateTimeColumn get endsOn => dateTime().nullable()();
  // Added in schema 2.
  DateTimeColumn get trialEndsOn => dateTime().nullable()();
  IntColumn get previousAmountMinor => integer().nullable()();
  DateTimeColumn get priceChangedOn => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get targetMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  TextColumn get iconKey => text()();
  TextColumn get color => textEnum<CategoryColor>()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get targetDate => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('GoalContributionRow')
class GoalContributions extends Table {
  TextColumn get id => text()();
  TextColumn get goalId => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  DateTimeColumn get date => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DebtRow')
class Debts extends Table {
  TextColumn get id => text()();
  TextColumn get person => text()();
  TextColumn get direction => textEnum<DebtDirection>()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DebtPaymentRow')
class DebtPayments extends Table {
  TextColumn get id => text()();
  TextColumn get debtId => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  DateTimeColumn get date => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// App preferences (theme, currency, privacy mode) as key/value pairs.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// The sync outbox: one row per record changed on this device and not
/// yet pushed (added in schema 5).
@DataClassName('PendingChangeRow')
class PendingChanges extends Table {
  TextColumn get kind => text()();
  TextColumn get recordId => text()();
  BoolColumn get deleted => boolean()();
  DateTimeColumn get changedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {kind, recordId};
}

@DriftDatabase(
  tables: [
    Wallets,
    Categories,
    Transactions,
    Budgets,
    RecurringRules,
    Goals,
    GoalContributions,
    Debts,
    DebtPayments,
    Settings,
    PendingChanges,
  ],
)
class LedgerDatabase extends _$LedgerDatabase {
  LedgerDatabase(super.executor);

  /// Bump on every schema change and add a step to [migration].
  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await batch(
        (b) => b.insertAll(categories, [
          for (final c in defaultCategories)
            CategoriesCompanion.insert(
              id: c.id,
              name: c.name,
              type: c.type,
              iconKey: c.iconKey,
              color: c.color,
            ),
        ]),
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // Free trials and price changes on subscriptions.
        await m.addColumn(recurringRules, recurringRules.trialEndsOn);
        await m.addColumn(recurringRules, recurringRules.previousAmountMinor);
        await m.addColumn(recurringRules, recurringRules.priceChangedOn);
      }
      if (from < 3) {
        // Receipt photos on transactions.
        await m.addColumn(transactions, transactions.receiptPath);
      }
      if (from < 4) {
        // Subcategories and custom colors.
        await m.addColumn(categories, categories.parentId);
        await m.addColumn(categories, categories.argb);
      }
      if (from < 5) {
        // The cloud sync outbox.
        await m.createTable(pendingChanges);
      }
    },
  );
}
