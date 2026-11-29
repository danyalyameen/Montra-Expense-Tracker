import 'dart:convert';
import 'dart:typed_data';

import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/import/data/shared_files.dart';
import 'package:expense_tracker/features/import/domain/import_planner.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';
import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const csv = '''
Date,Description,Amount
2026-11-05,TESCO STORES 2041,-23.40
2026-11-06,Zorblax Ltd,-9.00
2026-11-15,ACME LTD SALARY,2400.00
''';

const wallet = Wallet(
  id: 'w1',
  name: 'Barclays',
  type: WalletType.bank,
  openingBalance: Money(0, Currency.gbp),
);

void main() {
  testWidgets('a new user sees Import on the empty home screen', (
    tester,
  ) async {
    await tester.pumpApp();
    expect(find.text('Import transactions'), findsOneWidget);
  });

  testWidgets('imports a CSV with categories and lists it for review', (
    tester,
  ) async {
    const files = FakeFileSharer(null, csv);
    final ledger = await tester.pumpApp(
      initialLocation: ImportPage.route,
      ledger: const LedgerSnapshot(
        wallets: [wallet],
        categories: defaultCategories,
      ),
      fileSharer: files,
    );
    await tester.tap(find.text('Choose a statement file'));
    await tester.pumpAndSettle();
    expect(find.text('3 new from your CSV file'), findsOneWidget);
    expect(find.text('TESCO STORES'), findsOneWidget);

    await tester.tap(find.text('Import 3 transactions'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final t = ledger.current.transactions;
    expect(t, hasLength(3));
    expect(t.firstWhere((x) => x.note == 'TESCO STORES').categoryId, 'food');
    expect(
      t.firstWhere((x) => x.note == 'ACME LTD SALARY').categoryId,
      'salary',
    );
    expect(find.text('Review payments'), findsOneWidget);
  });

  testWidgets('a statement shared from another app opens Import', (
    tester,
  ) async {
    await tester.pumpApp(
      ledger: const LedgerSnapshot(
        wallets: [wallet],
        categories: defaultCategories,
      ),
      sharedFiles: _Shared(
        StatementFile(
          name: 'nov.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 new from your CSV file'), findsOneWidget);
  });

  test('importing the same file again adds nothing', () {
    final rows = StatementParser.parse(csv, Currency.gbp).rows;
    const empty = LedgerSnapshot(
      wallets: [wallet],
      categories: defaultCategories,
    );
    final first = ImportPlanner.plan(
      rows: rows,
      wallet: wallet,
      ledger: empty,
      rules: const {},
    );
    expect(first.items, hasLength(3));
    final again = ImportPlanner.plan(
      rows: rows,
      wallet: wallet,
      ledger: LedgerSnapshot(
        wallets: const [wallet],
        categories: defaultCategories,
        transactions: [for (final i in first.items) i.transaction],
      ),
      rules: const {},
    );
    expect(again.items, isEmpty);
    expect(again.duplicates, 3);
  });

  test('a line entered by hand the same day is not imported twice', () {
    final rows = StatementParser.parse(csv, Currency.gbp).rows;
    final plan = ImportPlanner.plan(
      rows: rows,
      wallet: wallet,
      ledger: LedgerSnapshot(
        wallets: const [wallet],
        categories: defaultCategories,
        transactions: [
          LedgerTransaction(
            id: 'manual',
            type: TransactionType.expense,
            amount: const Money(2340, Currency.gbp),
            walletId: 'w1',
            categoryId: 'food',
            note: 'Groceries',
            occurredAt: DateTime(2026, 11, 5, 18),
          ),
        ],
      ),
      rules: const {},
    );
    expect(plan.items, hasLength(2));
    expect(plan.duplicates, 1);
  });
}

final class _Shared implements SharedFiles {
  _Shared(this.file);
  StatementFile? file;

  @override
  Future<StatementFile?> take() async {
    final f = file;
    file = null;
    return f;
  }

  @override
  Stream<void> get incoming => const Stream.empty();
}
