import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_settings_store.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../helpers/pump_app.dart';

void main() {
  final day = DateTime(2026, 11, 28, 10, 15);
  const rs = Currency.pkr;

  LedgerTransaction expense(String id, int minor) => LedgerTransaction(
    id: id,
    type: TransactionType.expense,
    amount: Money(minor, rs),
    walletId: 'cash',
    categoryId: 'food',
    note: 'Lunch',
    occurredAt: day,
  );

  late LedgerDatabase db;
  late DriftLedgerRepository repo;

  setUp(() async {
    db = LedgerDatabase(NativeDatabase.memory());
    repo = DriftLedgerRepository(db);
    await repo.load();
  });

  // A change right after someone starts watching (the app opening and
  // recording a subscription at once) must not be lost.
  for (final (name, make) in <(String, Future<LedgerRepository> Function())>[
    ('drift', () async => repo),
    ('in memory', () async => InMemoryLedgerRepository()),
  ]) {
    test('$name: watch misses no change made as it starts', () async {
      final r = await make();
      final seen = <LedgerSnapshot>[];
      // The change lands right after the first snapshot arrives.
      final sub = r.watch().listen((snapshot) {
        seen.add(snapshot);
        if (seen.length == 1) unawaited(r.saveTransaction(expense('a', 100)));
      });
      await pumpEventQueue();
      expect(r.current.transactions.map((t) => t.id), contains('a'));
      expect(seen.last, r.current);
      await sub.cancel();
    });
  }

  tearDown(() => db.close());

  test('a new database starts with the default categories', () {
    expect(
      repo.current.categories.map((c) => c.id).toSet(),
      defaultCategories.map((c) => c.id).toSet(),
    );
  });

  test('transactions round-trip exactly and saving is idempotent', () async {
    await repo.saveTransaction(expense('t1', 123456));
    await repo.saveTransaction(expense('t1', 123456)); // a retry
    final saved = repo.current.transactions.single;
    expect(saved.amount, const Money(123456, rs));
    expect(saved.type, TransactionType.expense);
    expect(saved.note, 'Lunch');
    expect(saved.occurredAt, day);

    await repo.deleteTransaction('t1');
    expect(repo.current.transactions, isEmpty);
  });

  test('watch emits every change', () async {
    final emitted = <int>[];
    final sub = repo.watch().listen((s) => emitted.add(s.transactions.length));
    await repo.saveTransaction(expense('a', 100));
    await repo.saveTransaction(expense('b', 200));
    await Future<void>.delayed(Duration.zero);
    expect(emitted, [0, 1, 2]);
    await sub.cancel();
  });

  test('recurring, goals and debts round-trip', () async {
    await repo.saveRecurring(
      RecurringRule(
        id: 'r1',
        name: 'Netflix',
        type: TransactionType.expense,
        amount: const Money(110000, rs),
        walletId: 'cash',
        categoryId: 'subscriptions',
        frequency: RecurringFrequency.monthly,
        nextDue: day,
        autoPost: true,
        trialEndsOn: day,
        previousAmount: const Money(90000, rs),
        priceChangedOn: DateTime(2026, 10, 2),
      ),
    );
    await repo.saveGoal(
      Goal(
        id: 'g1',
        name: 'Umrah',
        target: const Money(50000000, rs),
        iconKey: 'travel',
        color: CategoryColor.teal,
        createdAt: day,
        targetDate: DateTime(2027, 6),
      ),
    );
    await repo.saveGoalContribution(
      GoalContribution(
        id: 'c1',
        goalId: 'g1',
        amount: const Money(2500000, rs),
        date: day,
      ),
    );
    await repo.saveDebt(
      Debt(
        id: 'd1',
        person: 'Ali',
        direction: DebtDirection.lent,
        amount: const Money(1000000, rs),
        date: day,
      ),
    );
    await repo.saveDebtPayment(
      DebtPayment(
        id: 'p1',
        debtId: 'd1',
        amount: const Money(400000, rs),
        date: day,
      ),
    );

    final s = repo.current;
    expect(s.recurring.single.name, 'Netflix');
    expect(s.recurring.single.autoPost, isTrue);
    expect(s.recurring.single.frequency, RecurringFrequency.monthly);
    expect(s.recurring.single.trialEndsOn, day);
    expect(s.recurring.single.previousAmount, const Money(90000, rs));
    expect(s.recurring.single.priceChangedOn, DateTime(2026, 10, 2));
    expect(s.goals.single.targetDate, DateTime(2027, 6));
    expect(s.goalContributions.single.amount, const Money(2500000, rs));
    expect(s.debts.single.direction, DebtDirection.lent);
    expect(s.debtPayments.single.amount, const Money(400000, rs));

    // Deleting a parent removes its children.
    await repo.deleteGoal('g1');
    await repo.deleteDebt('d1');
    expect(repo.current.goalContributions, isEmpty);
    expect(repo.current.debtPayments, isEmpty);
  });

  test('data survives closing and reopening the database file', () async {
    final dir = await Directory.systemTemp.createTemp('ledger_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/ledger.sqlite');

    final first = LedgerDatabase(NativeDatabase(file));
    final firstRepo = DriftLedgerRepository(first);
    await firstRepo.load();
    await firstRepo.saveTransaction(expense('kept', 4999));
    final firstSettings = DriftSettingsStore(first);
    await firstSettings.load();
    await firstSettings.write(SettingsKeys.currency, 'EUR');
    await first.close();

    final second = LedgerDatabase(NativeDatabase(file));
    addTearDown(second.close);
    final secondRepo = DriftLedgerRepository(second);
    await secondRepo.load();
    final secondSettings = DriftSettingsStore(second);
    await secondSettings.load();

    expect(secondRepo.current.transactions.single.id, 'kept');
    expect(secondSettings.read(SettingsKeys.currency), 'EUR');
    // Default categories are seeded once, not again on reopen.
    expect(secondRepo.current.categories, hasLength(defaultCategories.length));
  });

  group('preferences', () {
    test('theme and currency choices are restored', () async {
      final store = InMemorySettingsStore();
      ThemeModeCubit(store).select(ThemeMode.dark);
      CurrencyCubit(FakeRegionDetector('PK'), store).select(Currency.eur);

      expect(ThemeModeCubit(store).state, ThemeMode.dark);
      final restored = CurrencyCubit(FakeRegionDetector('PK'), store);
      await restored.detect();
      expect(restored.state.currency, Currency.eur);
      expect(restored.state.source, CurrencySource.manual);
    });
  });

  test('a version 1 database upgrades without losing data', () async {
    final old = LedgerDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw
            ..execute('''
              CREATE TABLE recurring_rules (
                id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL,
                type TEXT NOT NULL, amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL, wallet_id TEXT NOT NULL,
                category_id TEXT, frequency TEXT NOT NULL,
                interval INTEGER NOT NULL DEFAULT 1,
                next_due INTEGER NOT NULL,
                auto_post INTEGER NOT NULL DEFAULT 0, ends_on INTEGER)
            ''')
            ..execute('''
              CREATE TABLE categories (
                id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL,
                type TEXT NOT NULL, icon_key TEXT NOT NULL,
                color TEXT NOT NULL)
            ''')
            ..execute(
              "INSERT INTO categories VALUES ('food', 'Food', 'expense', "
              "'food', 'amber')",
            )
            ..execute('''
              CREATE TABLE transactions (
                id TEXT NOT NULL PRIMARY KEY, type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL, currency TEXT NOT NULL,
                wallet_id TEXT NOT NULL, to_wallet_id TEXT, category_id TEXT,
                note TEXT NOT NULL DEFAULT '', occurred_at INTEGER NOT NULL)
            ''')
            ..execute(
              "INSERT INTO transactions VALUES ('t1', 'expense', 500, 'PKR', "
              "'cash', NULL, 'food', 'Lunch', 1796198400)",
            )
            ..execute(
              "INSERT INTO recurring_rules VALUES ('r1', 'Rent', 'expense', "
              "4500000, 'PKR', 'bank', 'bills', 'monthly', 1, 1796198400, "
              '0, NULL)',
            )
            ..execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(old.close);

    final rows = await old.select(old.recurringRules).get();
    expect(rows.single.name, 'Rent');
    expect(rows.single.trialEndsOn, isNull);
    expect(rows.single.previousAmountMinor, isNull);
    final columns = await old
        .customSelect('PRAGMA table_info(recurring_rules)')
        .map((r) => r.read<String>('name'))
        .get();
    expect(
      columns,
      containsAll([
        'trial_ends_on',
        'previous_amount_minor',
        'price_changed_on',
      ]),
    );
    final food = await old.select(old.categories).getSingle();
    expect(food.parentId, isNull);
    expect(food.argb, isNull);
    final lunch = await old.select(old.transactions).getSingle();
    expect(lunch.note, 'Lunch');
    expect(lunch.receiptPath, isNull);
  });
}
