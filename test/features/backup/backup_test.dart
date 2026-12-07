import 'dart:convert';

import 'package:drift/native.dart';
import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/backup/domain/backup_codec.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  const pkr = Currency.pkr;
  final created = DateTime(2026, 11, 29, 10, 30);

  LedgerSnapshot everything() => sortSnapshot(
    sampleLedger(currency: pkr, now: DateTime(2026, 11, 20)).copyWith(
      budgets: [
        Budget(
          id: 'b',
          categoryId: 'food',
          limit: const Money(2000000, pkr),
          month: DateTime(2026, 11),
          alertPercent: 80,
        ),
      ],
      recurring: [
        RecurringRule(
          id: 'netflix',
          name: 'Netflix',
          type: TransactionType.expense,
          amount: const Money(110000, pkr),
          walletId: 'cash',
          categoryId: 'subscriptions',
          frequency: RecurringFrequency.monthly,
          nextDue: DateTime(2026, 12, 5, 9),
          autoPost: true,
          trialEndsOn: DateTime(2026, 12, 5, 9),
          previousAmount: const Money(95000, pkr),
          priceChangedOn: DateTime(2026, 11, 3),
        ),
      ],
      goals: [
        Goal(
          id: 'g',
          name: 'Umrah',
          target: const Money(60000000, pkr),
          iconKey: 'travel',
          color: CategoryColor.teal,
          createdAt: DateTime(2026),
          targetDate: DateTime(2027, 6),
        ),
      ],
      goalContributions: [
        GoalContribution(
          id: 'c',
          goalId: 'g',
          amount: const Money(5000000, pkr),
          date: DateTime(2026, 11, 2),
        ),
      ],
      debts: [
        Debt(
          id: 'd',
          person: 'Ali, "the cousin"',
          direction: DebtDirection.lent,
          amount: const Money(1500000, pkr),
          date: DateTime(2026, 10),
          dueDate: DateTime(2026, 12),
          note: 'چائے اور کھانا', // non-English text survives
        ),
      ],
      debtPayments: [
        DebtPayment(
          id: 'p',
          debtId: 'd',
          amount: const Money(500000, pkr),
          date: DateTime(2026, 11, 5),
        ),
      ],
    ),
  );

  String backupOf(LedgerSnapshot snapshot) => BackupCodec.encode(
    Backup(
      snapshot: snapshot,
      settings: const {
        SettingsKeys.currency: 'PKR',
        SettingsKeys.themeMode: 'dark',
      },
      createdAt: created,
    ),
  );

  group('BackupCodec', () {
    test('everything comes back exactly', () {
      final original = everything();
      final restored = BackupCodec.decode(backupOf(original));
      expect(restored.snapshot, original);
      expect(restored.createdAt, created);
      expect(restored.settings, {'currency': 'PKR', 'theme_mode': 'dark'});
    });

    test('restores backups made before the app was named Tilly', () {
      final legacy = backupOf(everything())
          .replaceFirst('"tilly-backup"', '"expense-tracker-backup"');
      expect(legacy, contains('expense-tracker-backup'));
      expect(BackupCodec.decode(legacy).snapshot, everything());
    });

    test('names the file by date', () {
      expect(BackupCodec.fileName(created), 'tilly-backup-2026-11-29.json');
    });

    void rejects(String text, String message) => expect(
      () => BackupCodec.decode(text),
      throwsA(
        isA<BackupFormatException>().having(
          (e) => e.message,
          'message',
          contains(message),
        ),
      ),
    );

    test('refuses files that are not backups, or are damaged', () {
      rejects('not json at all', 'not a backup');
      rejects('{"hello": 1}', 'not a backup');
      rejects('[]', 'not a backup');

      final json = jsonDecode(backupOf(everything())) as Map<String, Object?>;
      rejects(jsonEncode({...json, 'version': 99}), 'newer version');
      rejects(jsonEncode({...json, 'transactions': 'oops'}), 'damaged');
      rejects(
        jsonEncode({
          ...json,
          'wallets': [
            {
              'id': 'w',
              'name': 'W',
              'type': 'cash',
              'openingBalance': {'minor': 1, 'currency': 'XYZ'},
            },
          ],
        }),
        'unknown currency, XYZ',
      );
    });
  });

  test('the database is replaced in one go', () async {
    final db = LedgerDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftLedgerRepository(db);
    await repo.load();
    await repo.saveTransaction(
      LedgerTransaction(
        id: 'old',
        type: TransactionType.expense,
        amount: const Money(100, pkr),
        walletId: 'cash',
        occurredAt: DateTime(2026),
      ),
    );

    final restored = everything();
    await repo.replaceAll(restored);
    expect(repo.current, restored);
    expect(repo.current.transactions.map((t) => t.id), isNot(contains('old')));

    // Nothing is left behind from before, even in other tables.
    final fresh = DriftLedgerRepository(db);
    await fresh.load();
    expect(fresh.current, restored);
  });

  group('in the app', () {
    testWidgets('Back up shares one file with everything', (tester) async {
      final shared = <({String fileName, String content, String mimeType})>[];
      final ledger = await tester.pumpApp(
        size: const Size(390, 1600),
        ledger: everything(),
        initialLocation: AppRoutes.profile,
        fileSharer: FakeFileSharer(shared),
      );
      await tester.scrollUntilVisible(
        find.text('Back up'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back up'));
      await tester.pumpAndSettle();

      expect(shared.single.mimeType, 'application/json');
      expect(shared.single.fileName, startsWith('tilly-backup-'));
      // What the app holds now: a subscription that came due since the
      // sample was written is recorded on opening, and is in the backup too.
      expect(
        BackupCodec.decode(shared.single.content).snapshot,
        ledger.current,
      );
      expect(
        ledger.current.transactions.map((t) => t.id),
        containsAll(everything().transactions.map((t) => t.id)),
      );
    });

    testWidgets('Restore asks first, then replaces everything', (tester) async {
      final ledger = await tester.pumpApp(
        size: const Size(390, 1600),
        initialLocation: AppRoutes.profile,
        fileSharer: FakeFileSharer(null, backupOf(everything())),
      );
      expect(ledger.current.transactions, isEmpty);

      await tester.scrollUntilVisible(
        find.text('Restore from backup'),

        200,

        scrollable: find.byType(Scrollable).first,
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsOneWidget);
      expect(find.textContaining('2 transactions'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Backup restored'), findsOneWidget);
      expect(ledger.current, everything());
    });

    testWidgets('a damaged file is explained and changes nothing', (
      tester,
    ) async {
      final ledger = await tester.pumpApp(
        size: const Size(390, 1600),
        ledger: sampleLedger(),
        initialLocation: AppRoutes.profile,
        fileSharer: const FakeFileSharer(null, '{"app": "something else"}'),
      );
      await tester.scrollUntilVisible(
        find.text('Restore from backup'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(find.text('Cannot restore this file'), findsOneWidget);
      expect(find.text('This file is not a backup.'), findsOneWidget);
      expect(ledger.current.transactions, hasLength(2));
    });
  });
}
