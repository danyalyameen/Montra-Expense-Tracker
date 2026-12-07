import 'dart:async';

import 'package:drift/drift.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';

/// The ledger stored in SQLite on the device, via Drift.
///
/// All writes go through this class, so after each write it reloads the
/// snapshot and emits it; [current] is always up to date when a write
/// returns. Call [load] once before use.
final class DriftLedgerRepository implements LedgerRepository {
  DriftLedgerRepository(this._db);

  final LedgerDatabase _db;
  LedgerSnapshot _current = const LedgerSnapshot();
  final StreamController<LedgerSnapshot> _changes =
      StreamController<LedgerSnapshot>.broadcast();

  @override
  LedgerSnapshot get current => _current;

  @override
  Stream<LedgerSnapshot> watch() =>
      snapshotThenChanges(() => _current, _changes.stream);

  Future<void> load() async => _current = await _read();

  Future<void> _write(Future<void> Function() write) async {
    await write();
    _current = await _read();
    _changes.add(_current);
  }

  /// Replaces everything with [snapshot] in one transaction, e.g. when
  /// restoring a backup: either all of it is restored or nothing changes.
  @override
  Future<void> replaceAll(LedgerSnapshot snapshot) => _write(
    () => _db.transaction(() async {
      for (final TableInfo<Table, Object?> table in [
        _db.debtPayments,
        _db.debts,
        _db.goalContributions,
        _db.goals,
        _db.recurringRules,
        _db.budgets,
        _db.transactions,
        _db.categories,
        _db.wallets,
      ]) {
        await _db.delete(table).go();
      }
      for (final w in snapshot.wallets) {
        await _insertWallet(w);
      }
      for (final c in snapshot.categories) {
        await _insertCategory(c);
      }
      for (final t in snapshot.transactions) {
        await _insertTransaction(t);
      }
      for (final b in snapshot.budgets) {
        await _insertBudget(b);
      }
      for (final r in snapshot.recurring) {
        await _insertRecurring(r);
      }
      for (final g in snapshot.goals) {
        await _insertGoal(g);
      }
      for (final c in snapshot.goalContributions) {
        await _insertGoalContribution(c);
      }
      for (final d in snapshot.debts) {
        await _insertDebt(d);
      }
      for (final p in snapshot.debtPayments) {
        await _insertDebtPayment(p);
      }
    }),
  );

  static Money _money(int minor, String code) =>
      Money(minor, Currency.tryParse(code) ?? Currency(code, decimalDigits: 2));

  Future<LedgerSnapshot> _read() async {
    final db = _db;
    return sortSnapshot(
      LedgerSnapshot(
        wallets: [
          for (final r in await db.select(db.wallets).get())
            Wallet(
              id: r.id,
              name: r.name,
              type: r.type,
              openingBalance: _money(r.openingMinor, r.currency),
            ),
        ],
        categories: [
          for (final r in await db.select(db.categories).get())
            Category(
              id: r.id,
              name: r.name,
              type: r.type,
              iconKey: r.iconKey,
              color: r.color,
              parentId: r.parentId,
              argb: r.argb,
            ),
        ],
        transactions: [
          for (final r in await db.select(db.transactions).get())
            LedgerTransaction(
              id: r.id,
              type: r.type,
              amount: _money(r.amountMinor, r.currency),
              walletId: r.walletId,
              toWalletId: r.toWalletId,
              categoryId: r.categoryId,
              note: r.note,
              occurredAt: r.occurredAt,
              receiptPath: r.receiptPath,
            ),
        ],
        budgets: [
          for (final r in await db.select(db.budgets).get())
            Budget(
              id: r.id,
              categoryId: r.categoryId,
              limit: _money(r.limitMinor, r.currency),
              month: r.month,
              alertPercent: r.alertPercent,
            ),
        ],
        recurring: [
          for (final r in await db.select(db.recurringRules).get())
            RecurringRule(
              id: r.id,
              name: r.name,
              type: r.type,
              amount: _money(r.amountMinor, r.currency),
              walletId: r.walletId,
              categoryId: r.categoryId,
              frequency: r.frequency,
              interval: r.interval,
              nextDue: r.nextDue,
              autoPost: r.autoPost,
              endsOn: r.endsOn,
              trialEndsOn: r.trialEndsOn,
              previousAmount: r.previousAmountMinor == null
                  ? null
                  : _money(r.previousAmountMinor!, r.currency),
              priceChangedOn: r.priceChangedOn,
            ),
        ],
        goals: [
          for (final r in await db.select(db.goals).get())
            Goal(
              id: r.id,
              name: r.name,
              target: _money(r.targetMinor, r.currency),
              iconKey: r.iconKey,
              color: r.color,
              createdAt: r.createdAt,
              targetDate: r.targetDate,
            ),
        ],
        goalContributions: [
          for (final r in await db.select(db.goalContributions).get())
            GoalContribution(
              id: r.id,
              goalId: r.goalId,
              amount: _money(r.amountMinor, r.currency),
              date: r.date,
            ),
        ],
        debts: [
          for (final r in await db.select(db.debts).get())
            Debt(
              id: r.id,
              person: r.person,
              direction: r.direction,
              amount: _money(r.amountMinor, r.currency),
              date: r.date,
              dueDate: r.dueDate,
              note: r.note,
            ),
        ],
        debtPayments: [
          for (final r in await db.select(db.debtPayments).get())
            DebtPayment(
              id: r.id,
              debtId: r.debtId,
              amount: _money(r.amountMinor, r.currency),
              date: r.date,
            ),
        ],
      ),
    );
  }

  @override
  Future<void> saveTransaction(LedgerTransaction t) =>
      _write(() => _insertTransaction(t));

  Future<void> _insertTransaction(LedgerTransaction t) => _db
      .into(_db.transactions)
      .insertOnConflictUpdate(
        TransactionsCompanion.insert(
          id: t.id,
          type: t.type,
          amountMinor: t.amount.minorUnits,
          currency: t.amount.currency.code,
          walletId: t.walletId,
          toWalletId: Value(t.toWalletId),
          categoryId: Value(t.categoryId),
          note: Value(t.note),
          occurredAt: t.occurredAt,
          receiptPath: Value(t.receiptPath),
        ),
      );

  @override
  Future<void> deleteTransaction(String id) => _write(
    () => (_db.delete(_db.transactions)..where((r) => r.id.equals(id))).go(),
  );

  @override
  Future<void> saveWallet(Wallet w) => _write(() => _insertWallet(w));

  Future<void> _insertWallet(Wallet w) => _db
      .into(_db.wallets)
      .insertOnConflictUpdate(
        WalletsCompanion.insert(
          id: w.id,
          name: w.name,
          type: w.type,
          openingMinor: w.openingBalance.minorUnits,
          currency: w.openingBalance.currency.code,
        ),
      );

  @override
  Future<void> saveCategory(Category c) => _write(() => _insertCategory(c));

  Future<void> _insertCategory(Category c) => _db
      .into(_db.categories)
      .insertOnConflictUpdate(
        CategoriesCompanion.insert(
          id: c.id,
          name: c.name,
          type: c.type,
          iconKey: c.iconKey,
          color: c.color,
          parentId: Value(c.parentId),
          argb: Value(c.argb),
        ),
      );

  @override
  Future<void> deleteCategories(Set<String> ids, {String? moveTo}) => _write(
    () => _db.transaction(() async {
      final from = ids.toList();
      await (_db.update(_db.transactions)
            ..where((r) => r.categoryId.isIn(from)))
          .write(TransactionsCompanion(categoryId: Value(moveTo)));
      await (_db.update(_db.recurringRules)
            ..where((r) => r.categoryId.isIn(from)))
          .write(RecurringRulesCompanion(categoryId: Value(moveTo)));
      // A budget moves too, unless the target already has one that month.
      final moving = await (_db.select(
        _db.budgets,
      )..where((r) => r.categoryId.isIn(from))).get();
      for (final budget in moving) {
        final clash =
            moveTo != null &&
            await (_db.select(_db.budgets)..where(
                      (r) =>
                          r.categoryId.equals(moveTo) &
                          r.month.equals(budget.month),
                    ))
                    .getSingleOrNull() !=
                null;
        if (moveTo == null || clash) {
          await (_db.delete(
            _db.budgets,
          )..where((r) => r.id.equals(budget.id))).go();
        } else {
          await (_db.update(_db.budgets)..where((r) => r.id.equals(budget.id)))
              .write(BudgetsCompanion(categoryId: Value(moveTo)));
        }
      }
      await (_db.delete(_db.categories)..where((r) => r.id.isIn(from))).go();
    }),
  );

  @override
  Future<void> saveBudget(Budget b) => _write(() => _insertBudget(b));

  Future<void> _insertBudget(Budget b) => _db
      .into(_db.budgets)
      .insertOnConflictUpdate(
        BudgetsCompanion.insert(
          id: b.id,
          categoryId: b.categoryId,
          limitMinor: b.limit.minorUnits,
          currency: b.limit.currency.code,
          month: b.month,
          alertPercent: Value(b.alertPercent),
        ),
      );

  @override
  Future<void> deleteBudget(String id) => _write(
    () => (_db.delete(_db.budgets)..where((r) => r.id.equals(id))).go(),
  );

  @override
  Future<void> saveRecurring(RecurringRule r) =>
      _write(() => _insertRecurring(r));

  Future<void> _insertRecurring(RecurringRule r) => _db
      .into(_db.recurringRules)
      .insertOnConflictUpdate(
        RecurringRulesCompanion.insert(
          id: r.id,
          name: r.name,
          type: r.type,
          amountMinor: r.amount.minorUnits,
          currency: r.amount.currency.code,
          walletId: r.walletId,
          categoryId: Value(r.categoryId),
          frequency: r.frequency,
          interval: Value(r.interval),
          nextDue: r.nextDue,
          autoPost: Value(r.autoPost),
          endsOn: Value(r.endsOn),
          trialEndsOn: Value(r.trialEndsOn),
          // Stored in the rule's currency; a different one is dropped.
          previousAmountMinor: Value(
            r.previousAmount?.currency == r.amount.currency
                ? r.previousAmount!.minorUnits
                : null,
          ),
          priceChangedOn: Value(r.priceChangedOn),
        ),
      );

  @override
  Future<void> deleteRecurring(String id) => _write(
    () => (_db.delete(_db.recurringRules)..where((r) => r.id.equals(id))).go(),
  );

  @override
  Future<void> saveGoal(Goal g) => _write(() => _insertGoal(g));

  Future<void> _insertGoal(Goal g) => _db
      .into(_db.goals)
      .insertOnConflictUpdate(
        GoalsCompanion.insert(
          id: g.id,
          name: g.name,
          targetMinor: g.target.minorUnits,
          currency: g.target.currency.code,
          iconKey: g.iconKey,
          color: g.color,
          createdAt: g.createdAt,
          targetDate: Value(g.targetDate),
        ),
      );

  @override
  Future<void> deleteGoal(String id) => _write(
    () => _db.transaction(() async {
      await (_db.delete(
        _db.goalContributions,
      )..where((r) => r.goalId.equals(id))).go();
      await (_db.delete(_db.goals)..where((r) => r.id.equals(id))).go();
    }),
  );

  @override
  Future<void> saveGoalContribution(GoalContribution c) =>
      _write(() => _insertGoalContribution(c));

  Future<void> _insertGoalContribution(GoalContribution c) => _db
      .into(_db.goalContributions)
      .insertOnConflictUpdate(
        GoalContributionsCompanion.insert(
          id: c.id,
          goalId: c.goalId,
          amountMinor: c.amount.minorUnits,
          currency: c.amount.currency.code,
          date: c.date,
        ),
      );

  @override
  Future<void> saveDebt(Debt d) => _write(() => _insertDebt(d));

  Future<void> _insertDebt(Debt d) => _db
      .into(_db.debts)
      .insertOnConflictUpdate(
        DebtsCompanion.insert(
          id: d.id,
          person: d.person,
          direction: d.direction,
          amountMinor: d.amount.minorUnits,
          currency: d.amount.currency.code,
          date: d.date,
          dueDate: Value(d.dueDate),
          note: Value(d.note),
        ),
      );

  @override
  Future<void> deleteDebt(String id) => _write(
    () => _db.transaction(() async {
      await (_db.delete(
        _db.debtPayments,
      )..where((r) => r.debtId.equals(id))).go();
      await (_db.delete(_db.debts)..where((r) => r.id.equals(id))).go();
    }),
  );

  @override
  Future<void> saveDebtPayment(DebtPayment p) =>
      _write(() => _insertDebtPayment(p));

  Future<void> _insertDebtPayment(DebtPayment p) => _db
      .into(_db.debtPayments)
      .insertOnConflictUpdate(
        DebtPaymentsCompanion.insert(
          id: p.id,
          debtId: p.debtId,
          amountMinor: p.amount.minorUnits,
          currency: p.amount.currency.code,
          date: p.date,
        ),
      );
}
