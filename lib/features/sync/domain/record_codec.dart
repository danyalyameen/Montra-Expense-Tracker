import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// Every kind of record that is backed up and synced, with its stable
/// wire name.
enum RecordKind {
  wallet('wallet'),
  category('category'),
  transaction('transaction'),
  budget('budget'),
  recurring('recurring'),
  goal('goal'),
  goalContribution('goal_contribution'),
  debt('debt'),
  debtPayment('debt_payment');

  const RecordKind(this.wireName);

  final String wireName;

  static RecordKind? fromWire(String name) =>
      values.where((k) => k.wireName == name).firstOrNull;
}

/// Thrown for a record that cannot be read. [message] is for the user.
final class RecordFormatException implements Exception {
  const RecordFormatException(this.message);

  final String message;

  @override
  String toString() => 'RecordFormatException: $message';
}

/// Reads and writes single records as JSON maps, for backups and sync.
/// Amounts stay exact (integer minor units plus currency code).
abstract final class RecordCodec {
  static Map<String, Object?> encode(Object record) => switch (record) {
    Wallet w => {
      'id': w.id,
      'name': w.name,
      'type': w.type.name,
      'openingBalance': _money(w.openingBalance),
    },
    Category c => {
      'id': c.id,
      'name': c.name,
      'type': c.type.name,
      'iconKey': c.iconKey,
      'color': c.color.name,
      'parentId': c.parentId,
      'argb': c.argb,
    },
    LedgerTransaction t => {
      'id': t.id,
      'type': t.type.name,
      'amount': _money(t.amount),
      'walletId': t.walletId,
      'toWalletId': t.toWalletId,
      'categoryId': t.categoryId,
      'note': t.note,
      'occurredAt': t.occurredAt.toIso8601String(),
      // The photo itself stays on the device (or in cloud storage for Pro);
      // this tells other devices there is one to fetch.
      'hasReceipt': t.receiptPath != null,
    },
    Budget b => {
      'id': b.id,
      'categoryId': b.categoryId,
      'limit': _money(b.limit),
      'month': b.month.toIso8601String(),
      'alertPercent': b.alertPercent,
    },
    RecurringRule r => {
      'id': r.id,
      'name': r.name,
      'type': r.type.name,
      'amount': _money(r.amount),
      'walletId': r.walletId,
      'categoryId': r.categoryId,
      'frequency': r.frequency.name,
      'interval': r.interval,
      'nextDue': r.nextDue.toIso8601String(),
      'autoPost': r.autoPost,
      'endsOn': r.endsOn?.toIso8601String(),
      'trialEndsOn': r.trialEndsOn?.toIso8601String(),
      'previousAmount': r.previousAmount == null
          ? null
          : _money(r.previousAmount!),
      'priceChangedOn': r.priceChangedOn?.toIso8601String(),
    },
    Goal g => {
      'id': g.id,
      'name': g.name,
      'target': _money(g.target),
      'iconKey': g.iconKey,
      'color': g.color.name,
      'createdAt': g.createdAt.toIso8601String(),
      'targetDate': g.targetDate?.toIso8601String(),
    },
    GoalContribution c => {
      'id': c.id,
      'goalId': c.goalId,
      'amount': _money(c.amount),
      'date': c.date.toIso8601String(),
    },
    Debt d => {
      'id': d.id,
      'person': d.person,
      'direction': d.direction.name,
      'amount': _money(d.amount),
      'date': d.date.toIso8601String(),
      'dueDate': d.dueDate?.toIso8601String(),
      'note': d.note,
    },
    DebtPayment p => {
      'id': p.id,
      'debtId': p.debtId,
      'amount': _money(p.amount),
      'date': p.date.toIso8601String(),
    },
    _ => throw ArgumentError.value(record, 'record', 'not a ledger record'),
  };

  static RecordKind kindOf(Object record) => switch (record) {
    Wallet() => RecordKind.wallet,
    Category() => RecordKind.category,
    LedgerTransaction() => RecordKind.transaction,
    Budget() => RecordKind.budget,
    RecurringRule() => RecordKind.recurring,
    Goal() => RecordKind.goal,
    GoalContribution() => RecordKind.goalContribution,
    Debt() => RecordKind.debt,
    DebtPayment() => RecordKind.debtPayment,
    _ => throw ArgumentError.value(record, 'record', 'not a ledger record'),
  };

  /// Reads one record of [kind]. Throws [RecordFormatException].
  static Object decode(RecordKind kind, Map<String, Object?> m) {
    try {
      return switch (kind) {
        RecordKind.wallet => Wallet(
          id: _string(m, 'id'),
          name: _string(m, 'name'),
          type: WalletType.values.byName(_string(m, 'type')),
          openingBalance: _readMoney(m, 'openingBalance'),
        ),
        RecordKind.category => Category(
          id: _string(m, 'id'),
          name: _string(m, 'name'),
          type: TransactionType.values.byName(_string(m, 'type')),
          iconKey: _string(m, 'iconKey'),
          color: CategoryColor.values.byName(_string(m, 'color')),
          parentId: m['parentId'] as String?,
          argb: m['argb'] as int?,
        ),
        RecordKind.transaction => LedgerTransaction(
          id: _string(m, 'id'),
          type: TransactionType.values.byName(_string(m, 'type')),
          amount: _readMoney(m, 'amount'),
          walletId: _string(m, 'walletId'),
          toWalletId: m['toWalletId'] as String?,
          categoryId: m['categoryId'] as String?,
          note: m['note'] as String? ?? '',
          occurredAt: _date(m, 'occurredAt'),
        ),
        RecordKind.budget => Budget(
          id: _string(m, 'id'),
          categoryId: _string(m, 'categoryId'),
          limit: _readMoney(m, 'limit'),
          month: _date(m, 'month'),
          alertPercent: m['alertPercent'] as int?,
        ),
        RecordKind.recurring => RecurringRule(
          id: _string(m, 'id'),
          name: _string(m, 'name'),
          type: TransactionType.values.byName(_string(m, 'type')),
          amount: _readMoney(m, 'amount'),
          walletId: _string(m, 'walletId'),
          categoryId: m['categoryId'] as String?,
          frequency: RecurringFrequency.values.byName(_string(m, 'frequency')),
          interval: m['interval'] as int? ?? 1,
          nextDue: _date(m, 'nextDue'),
          autoPost: m['autoPost'] as bool? ?? false,
          endsOn: _maybeDate(m, 'endsOn'),
          trialEndsOn: _maybeDate(m, 'trialEndsOn'),
          previousAmount: m['previousAmount'] == null
              ? null
              : _readMoney(m, 'previousAmount'),
          priceChangedOn: _maybeDate(m, 'priceChangedOn'),
        ),
        RecordKind.goal => Goal(
          id: _string(m, 'id'),
          name: _string(m, 'name'),
          target: _readMoney(m, 'target'),
          iconKey: _string(m, 'iconKey'),
          color: CategoryColor.values.byName(_string(m, 'color')),
          createdAt: _date(m, 'createdAt'),
          targetDate: _maybeDate(m, 'targetDate'),
        ),
        RecordKind.goalContribution => GoalContribution(
          id: _string(m, 'id'),
          goalId: _string(m, 'goalId'),
          amount: _readMoney(m, 'amount'),
          date: _date(m, 'date'),
        ),
        RecordKind.debt => Debt(
          id: _string(m, 'id'),
          person: _string(m, 'person'),
          direction: DebtDirection.values.byName(_string(m, 'direction')),
          amount: _readMoney(m, 'amount'),
          date: _date(m, 'date'),
          dueDate: _maybeDate(m, 'dueDate'),
          note: m['note'] as String? ?? '',
        ),
        RecordKind.debtPayment => DebtPayment(
          id: _string(m, 'id'),
          debtId: _string(m, 'debtId'),
          amount: _readMoney(m, 'amount'),
          date: _date(m, 'date'),
        ),
      };
    } on RecordFormatException {
      rethrow;
    } on Object {
      throw const RecordFormatException('A record is damaged.');
    }
  }

  static Map<String, Object> _money(Money m) => {
    'minor': m.minorUnits,
    'currency': m.currency.code,
  };

  static String _string(Map<String, Object?> m, String key) =>
      m[key]! as String;

  static DateTime _date(Map<String, Object?> m, String key) =>
      DateTime.parse(_string(m, key));

  static DateTime? _maybeDate(Map<String, Object?> m, String key) =>
      m[key] == null ? null : _date(m, key);

  static Money _readMoney(Map<String, Object?> m, String key) {
    final json = m[key]! as Map<String, Object?>;
    final code = json['currency']! as String;
    final currency = Currency.tryParse(code);
    if (currency == null) {
      throw RecordFormatException('An unknown currency, $code.');
    }
    return Money(json['minor']! as int, currency);
  }
}

/// Every record in [snapshot] with its kind, in an order that keeps
/// references valid when applied front to back (wallets and categories
/// before what uses them).
Iterable<(RecordKind, Object)> recordsOf(LedgerSnapshot snapshot) sync* {
  for (final r in snapshot.wallets) {
    yield (RecordKind.wallet, r);
  }
  for (final r in snapshot.categories) {
    yield (RecordKind.category, r);
  }
  for (final r in snapshot.transactions) {
    yield (RecordKind.transaction, r);
  }
  for (final r in snapshot.budgets) {
    yield (RecordKind.budget, r);
  }
  for (final r in snapshot.recurring) {
    yield (RecordKind.recurring, r);
  }
  for (final r in snapshot.goals) {
    yield (RecordKind.goal, r);
  }
  for (final r in snapshot.goalContributions) {
    yield (RecordKind.goalContribution, r);
  }
  for (final r in snapshot.debts) {
    yield (RecordKind.debt, r);
  }
  for (final r in snapshot.debtPayments) {
    yield (RecordKind.debtPayment, r);
  }
}

/// The id of any ledger record.
String recordId(Object record) => switch (record) {
  Wallet r => r.id,
  Category r => r.id,
  LedgerTransaction r => r.id,
  Budget r => r.id,
  RecurringRule r => r.id,
  Goal r => r.id,
  GoalContribution r => r.id,
  Debt r => r.id,
  DebtPayment r => r.id,
  _ => throw ArgumentError.value(record, 'record', 'not a ledger record'),
};
