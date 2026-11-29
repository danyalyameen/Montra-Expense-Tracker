import 'dart:convert';

import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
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
  static const String marker = 'tilly-backup';

  /// Backups made before the app was named Tilly.
  static const String _legacyMarker = 'expense-tracker-backup';
  static const int version = 1;

  /// "tilly-backup-2026-11-29.json"
  static String fileName(DateTime now) =>
      '$marker-${DateFormat('yyyy-MM-dd').format(now)}.json';

  static String encode(Backup backup) {
    final s = backup.snapshot;
    List<Object?> all(Iterable<Object> records) => [
      for (final r in records) RecordCodec.encode(r),
    ];
    return const JsonEncoder.withIndent(' ').convert({
      'app': marker,
      'version': version,
      'createdAt': backup.createdAt.toIso8601String(),
      'settings': backup.settings,
      'wallets': all(s.wallets),
      'categories': all(s.categories),
      'transactions': all(s.transactions),
      'budgets': all(s.budgets),
      'recurring': all(s.recurring),
      'goals': all(s.goals),
      'goalContributions': all(s.goalContributions),
      'debts': all(s.debts),
      'debtPayments': all(s.debtPayments),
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
    if (root is! Map<String, Object?> ||
        (root['app'] != marker && root['app'] != _legacyMarker)) {
      throw const BackupFormatException('This file is not a backup.');
    }
    final fileVersion = root['version'];
    if (fileVersion is! int || fileVersion > version) {
      throw const BackupFormatException(
        'This backup was made by a newer version of the app. Update the app, '
        'then restore it.',
      );
    }
    final map = root;
    try {
      List<T> all<T>(String key, RecordKind kind) => [
        for (final item in map[key] as List<Object?>? ?? const [])
          RecordCodec.decode(kind, item! as Map<String, Object?>) as T,
      ];
      return Backup(
        createdAt: DateTime.parse(root['createdAt']! as String),
        settings: {
          for (final MapEntry(:key, :value)
              in (root['settings'] as Map<String, Object?>? ?? {}).entries)
            if (value is String) key: value,
        },
        snapshot: LedgerSnapshot(
          wallets: all('wallets', RecordKind.wallet),
          categories: all('categories', RecordKind.category),
          transactions: all('transactions', RecordKind.transaction),
          budgets: all('budgets', RecordKind.budget),
          recurring: all('recurring', RecordKind.recurring),
          goals: all('goals', RecordKind.goal),
          goalContributions: all(
            'goalContributions',
            RecordKind.goalContribution,
          ),
          debts: all('debts', RecordKind.debt),
          debtPayments: all('debtPayments', RecordKind.debtPayment),
        ),
      );
    } on RecordFormatException catch (e) {
      throw BackupFormatException(
        e.message.startsWith('An unknown currency')
            ? 'This backup uses ${e.message.substring(3)}'
            : 'This backup is damaged and cannot be restored.',
      );
    } on Object {
      // A wrong type anywhere (a hand-edited or damaged file).
      throw const BackupFormatException(
        'This backup is damaged and cannot be restored.',
      );
    }
  }
}
