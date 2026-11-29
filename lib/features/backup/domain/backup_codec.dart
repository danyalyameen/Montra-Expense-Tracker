import 'dart:convert';

import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:intl/intl.dart';

/// Thrown for a file that is not a backup this app can read. [message] is
/// written for the user.
final class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => 'BackupFormatException: $message';
}

/// A full copy of the user's data and preferences.
final class Backup {
  const Backup({
    required this.snapshot,
    required this.settings,
    required this.createdAt,
  });

  final LedgerSnapshot snapshot;
  final Map<String, String> settings;
  final DateTime createdAt;
}

/// Reads and writes backups as JSON: one file holding every wallet,
/// category, transaction, budget, recurring payment, goal and debt, plus
/// the app's preferences. Amounts stay exact (integer minor units).
abstract final class BackupCodec {
  static const String marker = 'expense-tracker-backup';
  static const int version = 1;

  /// "expense-tracker-backup-2026-11-29.json"
  static String fileName(DateTime now) =>
      '$marker-${DateFormat('yyyy-MM-dd').format(now)}.json';

  static String encode(Backup backup) {
    final s = backup.snapshot;
    return const JsonEncoder.withIndent(' ').convert({
      'app': marker,
      'version': version,
      'createdAt': backup.createdAt.toIso8601String(),
      'settings': backup.settings,
      'wallets': [
        for (final w in s.wallets)
          {
            'id': w.id,
            'name': w.name,
            'type': w.type.name,
            'openingBalance': _money(w.openingBalance),
          },
      ],
      'categories': [
        for (final c in s.categories)
          {
            'id': c.id,
            'name': c.name,
            'type': c.type.name,
            'iconKey': c.iconKey,
            'color': c.color.name,
            'parentId': c.parentId,
            'argb': c.argb,
          },
      ],
      'transactions': [
        for (final t in s.transactions)
          {
            'id': t.id,
            'type': t.type.name,
            'amount': _money(t.amount),
            'walletId': t.walletId,
            'toWalletId': t.toWalletId,
            'categoryId': t.categoryId,
            'note': t.note,
            'occurredAt': t.occurredAt.toIso8601String(),
          },
      ],
      'budgets': [
        for (final b in s.budgets)
          {
            'id': b.id,
            'categoryId': b.categoryId,
            'limit': _money(b.limit),
            'month': b.month.toIso8601String(),
            'alertPercent': b.alertPercent,
          },
      ],
      'recurring': [
        for (final r in s.recurring)
          {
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
      ],
      'goals': [
        for (final g in s.goals)
          {
            'id': g.id,
            'name': g.name,
            'target': _money(g.target),
            'iconKey': g.iconKey,
            'color': g.color.name,
            'createdAt': g.createdAt.toIso8601String(),
            'targetDate': g.targetDate?.toIso8601String(),
          },
      ],
      'goalContributions': [
        for (final c in s.goalContributions)
          {
            'id': c.id,
            'goalId': c.goalId,
            'amount': _money(c.amount),
            'date': c.date.toIso8601String(),
          },
      ],
      'debts': [
        for (final d in s.debts)
          {
            'id': d.id,
            'person': d.person,
            'direction': d.direction.name,
            'amount': _money(d.amount),
            'date': d.date.toIso8601String(),
            'dueDate': d.dueDate?.toIso8601String(),
            'note': d.note,
          },
      ],
      'debtPayments': [
        for (final p in s.debtPayments)
          {
            'id': p.id,
            'debtId': p.debtId,
            'amount': _money(p.amount),
            'date': p.date.toIso8601String(),
          },
      ],
    });
  }

  /// Reads a backup, checking everything before anything is replaced.
  static Backup decode(String text) {
    final Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException {
      throw const BackupFormatException('This file is not a backup.');
    }
    if (root is! Map<String, Object?> || root['app'] != marker) {
      throw const BackupFormatException('This file is not a backup.');
    }
    final fileVersion = root['version'];
    if (fileVersion is! int || fileVersion > version) {
      throw const BackupFormatException(
        'This backup was made by a newer version of the app. Update the app, '
        'then restore it.',
      );
    }
    try {
      final r = _Reader(root);
      return Backup(
        createdAt: r.date(root, 'createdAt'),
        settings: {
          for (final MapEntry(:key, :value)
              in (root['settings'] as Map<String, Object?>? ?? {}).entries)
            if (value is String) key: value,
        },
        snapshot: LedgerSnapshot(
          wallets: [
            for (final m in r.list('wallets'))
              Wallet(
                id: r.string(m, 'id'),
                name: r.string(m, 'name'),
                type: r.enumValue(WalletType.values, m, 'type'),
                openingBalance: r.money(m, 'openingBalance'),
              ),
          ],
          categories: [
            for (final m in r.list('categories'))
              Category(
                id: r.string(m, 'id'),
                name: r.string(m, 'name'),
                type: r.enumValue(TransactionType.values, m, 'type'),
                iconKey: r.string(m, 'iconKey'),
                color: r.enumValue(CategoryColor.values, m, 'color'),
                parentId: m['parentId'] as String?,
                argb: m['argb'] as int?,
              ),
          ],
          transactions: [
            for (final m in r.list('transactions'))
              LedgerTransaction(
                id: r.string(m, 'id'),
                type: r.enumValue(TransactionType.values, m, 'type'),
                amount: r.money(m, 'amount'),
                walletId: r.string(m, 'walletId'),
                toWalletId: m['toWalletId'] as String?,
                categoryId: m['categoryId'] as String?,
                note: m['note'] as String? ?? '',
                occurredAt: r.date(m, 'occurredAt'),
              ),
          ],
          budgets: [
            for (final m in r.list('budgets'))
              Budget(
                id: r.string(m, 'id'),
                categoryId: r.string(m, 'categoryId'),
                limit: r.money(m, 'limit'),
                month: r.date(m, 'month'),
                alertPercent: m['alertPercent'] as int?,
              ),
          ],
          recurring: [
            for (final m in r.list('recurring'))
              RecurringRule(
                id: r.string(m, 'id'),
                name: r.string(m, 'name'),
                type: r.enumValue(TransactionType.values, m, 'type'),
                amount: r.money(m, 'amount'),
                walletId: r.string(m, 'walletId'),
                categoryId: m['categoryId'] as String?,
                frequency: r.enumValue(
                  RecurringFrequency.values,
                  m,
                  'frequency',
                ),
                interval: m['interval'] as int? ?? 1,
                nextDue: r.date(m, 'nextDue'),
                autoPost: m['autoPost'] as bool? ?? false,
                endsOn: r.maybeDate(m, 'endsOn'),
                trialEndsOn: r.maybeDate(m, 'trialEndsOn'),
                previousAmount: m['previousAmount'] == null
                    ? null
                    : r.money(m, 'previousAmount'),
                priceChangedOn: r.maybeDate(m, 'priceChangedOn'),
              ),
          ],
          goals: [
            for (final m in r.list('goals'))
              Goal(
                id: r.string(m, 'id'),
                name: r.string(m, 'name'),
                target: r.money(m, 'target'),
                iconKey: r.string(m, 'iconKey'),
                color: r.enumValue(CategoryColor.values, m, 'color'),
                createdAt: r.date(m, 'createdAt'),
                targetDate: r.maybeDate(m, 'targetDate'),
              ),
          ],
          goalContributions: [
            for (final m in r.list('goalContributions'))
              GoalContribution(
                id: r.string(m, 'id'),
                goalId: r.string(m, 'goalId'),
                amount: r.money(m, 'amount'),
                date: r.date(m, 'date'),
              ),
          ],
          debts: [
            for (final m in r.list('debts'))
              Debt(
                id: r.string(m, 'id'),
                person: r.string(m, 'person'),
                direction: r.enumValue(DebtDirection.values, m, 'direction'),
                amount: r.money(m, 'amount'),
                date: r.date(m, 'date'),
                dueDate: r.maybeDate(m, 'dueDate'),
                note: m['note'] as String? ?? '',
              ),
          ],
          debtPayments: [
            for (final m in r.list('debtPayments'))
              DebtPayment(
                id: r.string(m, 'id'),
                debtId: r.string(m, 'debtId'),
                amount: r.money(m, 'amount'),
                date: r.date(m, 'date'),
              ),
          ],
        ),
      );
    } on BackupFormatException {
      rethrow;
    } on Object {
      // A wrong type anywhere (a hand-edited or damaged file).
      throw const BackupFormatException(
        'This backup is damaged and cannot be restored.',
      );
    }
  }

  static Map<String, Object> _money(Money m) => {
    'minor': m.minorUnits,
    'currency': m.currency.code,
  };
}

class _Reader {
  const _Reader(this.root);

  final Map<String, Object?> root;

  List<Map<String, Object?>> list(String key) => [
    for (final item in root[key] as List<Object?>? ?? const [])
      item! as Map<String, Object?>,
  ];

  String string(Map<String, Object?> m, String key) => m[key]! as String;

  DateTime date(Map<String, Object?> m, String key) =>
      DateTime.parse(string(m, key));

  DateTime? maybeDate(Map<String, Object?> m, String key) =>
      m[key] == null ? null : date(m, key);

  T enumValue<T extends Enum>(
    List<T> values,
    Map<String, Object?> m,
    String key,
  ) => values.byName(string(m, key));

  Money money(Map<String, Object?> m, String key) {
    final json = m[key]! as Map<String, Object?>;
    final code = json['currency']! as String;
    final currency = Currency.tryParse(code);
    if (currency == null) {
      throw BackupFormatException(
        'This backup uses an unknown currency, $code.',
      );
    }
    return Money(json['minor']! as int, currency);
  }
}
