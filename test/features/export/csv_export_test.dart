import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/export/domain/csv_export.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  final now = DateTime(2026, 11, 29, 12);
  final base = sampleLedger(now: now);
  final ledger = LedgerState(
    ready: true,
    snapshot: base.copyWith(
      transactions: [
        ...base.transactions,
        LedgerTransaction(
          id: 'tricky',
          type: TransactionType.expense,
          amount: const Money(1250, Currency.usd),
          walletId: 'cash',
          categoryId: 'food',
          note: '=HYPERLINK("http://evil"), "chai", naan\nand more',
          occurredAt: DateTime(2026, 9, 14, 8, 5),
        ),
        LedgerTransaction(
          id: 'move',
          type: TransactionType.transfer,
          amount: const Money(20000, Currency.usd),
          walletId: 'bank',
          toWalletId: 'cash',
          occurredAt: DateTime(2025, 12, 31, 23, 59),
        ),
      ],
    ),
  );

  List<String> lines(String csv) => csv.substring(1).split('\r\n');

  test('periods pick the right transactions, oldest first', () {
    List<String> ids(ExportRange r) =>
        transactionsIn(ledger, r, now).map((t) => t.id).toList();
    expect(ids(ExportRange.thisMonth), ['t-salary', 't-food']);
    expect(ids(ExportRange.last3Months), ['tricky', 't-salary', 't-food']);
    expect(ids(ExportRange.thisYear), ['tricky', 't-salary', 't-food']);
    expect(ids(ExportRange.allTime), ['move', 'tricky', 't-salary', 't-food']);
  });

  test('a header row, signed amounts and a byte order mark', () {
    final csv = transactionsCsv(
      ledger,
      transactionsIn(ledger, ExportRange.allTime, now),
    );
    expect(csv, startsWith('﻿Date,Type,'));
    expect(csv, endsWith('\r\n'));
    final rows = lines(csv);
    expect(
      rows.first,
      'Date,Type,Category,Subcategory,Wallet,To wallet,Amount,Currency,'
      'Description',
    );
    expect(rows[1], '2025-12-31 23:59,Transfer,,,Bank,Cash,200,USD,');
    expect(rows[3], startsWith('2026-11-01 09:00,Income,Salary,,Bank,,3000,'));
    expect(rows[4], contains(',Expense,Food & Drinks,,Cash,,-45,USD,'));
  });

  test('quotes commas, quotes and newlines, and defuses formulas', () {
    final csv = transactionsCsv(ledger, [ledger.transactionById('tricky')!]);
    expect(
      csv,
      contains('"\'=HYPERLINK(""http://evil""), ""chai"", naan\nand more"'),
    );
    expect(csv, contains(',-12.5,USD,'));
  });

  test('file name carries the date', () {
    expect(exportFileName(now), 'transactions-2026-11-29.csv');
  });

  testWidgets('Profile exports a CSV through the share sheet', (tester) async {
    final shared = <({String fileName, String content, String mimeType})>[];
    await tester.pumpApp(
      size: const Size(390, 1400),
      ledger: ledger.snapshot,
      initialLocation: AppRoutes.profile,
      fileSharer: FakeFileSharer(shared),
    );
    await tester.scrollUntilVisible(
      find.text('Export data'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    expect(find.text('Export 4 transactions'), findsOneWidget);

    await tester.tap(find.text('Export 4 transactions'));
    await tester.pumpAndSettle();

    expect(shared, hasLength(1));
    expect(shared.single.mimeType, 'text/csv');
    expect(shared.single.fileName, endsWith('.csv'));
    expect(lines(shared.single.content), hasLength(6)); // header, 4, end
    expect(find.text('Export 4 transactions'), findsNothing); // closed
  });
}
