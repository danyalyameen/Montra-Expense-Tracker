import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/add/add_transaction_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('receipts on the form', () {
    late LedgerCubit ledger;
    late FakeReceiptStore receipts;

    final withReceipt = LedgerTransaction(
      id: 'lunch',
      type: TransactionType.expense,
      amount: const Money(50000, Currency.pkr),
      walletId: 'cash',
      categoryId: 'food',
      occurredAt: DateTime(2026, 11, 20),
      receiptPath: '/receipts/lunch-old.jpg',
    );

    Future<AddTransactionCubit> build({LedgerTransaction? existing}) async {
      ledger = LedgerCubit(
        InMemoryLedgerRepository(
          seed: sampleLedger(currency: Currency.pkr)
              .copyWith(transactions: [?existing]),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      receipts = FakeReceiptStore();
      return AddTransactionCubit(
        type: TransactionType.expense,
        ledger: ledger,
        currency: () => Currency.pkr,
        existing: existing,
        receipts: receipts,
      );
    }

    tearDown(() => ledger.close());

    test('a picked photo is kept in the app folder', () async {
      final cubit = await build()
        ..amountChanged('20')
        ..categorySelected('food')
        ..receiptChanged('/tmp/picked.jpg');
      expect(await cubit.submit(), isTrue);
      final saved = ledger.repository.current.transactions.single;
      expect(saved.receiptPath, receipts.kept.single);
      expect(receipts.removed, isEmpty);
    });

    test('removing it on edit deletes the old photo', () async {
      final cubit = await build(existing: withReceipt)
        ..receiptChanged(null);
      expect(await cubit.submit(), isTrue);
      expect(ledger.repository.current.transactions.single.receiptPath, isNull);
      expect(receipts.removed, ['/receipts/lunch-old.jpg']);
    });

    test('replacing it keeps the new one and deletes the old', () async {
      final cubit = await build(existing: withReceipt)
        ..receiptChanged('/tmp/new.jpg');
      expect(await cubit.submit(), isTrue);
      expect(
        ledger.repository.current.transactions.single.receiptPath,
        receipts.kept.single,
      );
      expect(receipts.removed, ['/receipts/lunch-old.jpg']);
    });

    test('editing other details leaves the photo alone', () async {
      final cubit = await build(existing: withReceipt)
        ..noteChanged('Lunch');
      expect(await cubit.submit(), isTrue);
      expect(
        ledger.repository.current.transactions.single.receiptPath,
        '/receipts/lunch-old.jpg',
      );
      expect(receipts.kept, isEmpty);
      expect(receipts.removed, isEmpty);
    });
  });

  testWidgets('attach a receipt, see it, and it goes with the transaction', (
    tester,
  ) async {
    final receipts = FakeReceiptStore();
    final ledger = await tester.pumpApp(
      size: const Size(390, 1400),
      receipts: receipts,
    );
    await tester.tap(find.bySemanticsLabel('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '12');
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Food & Drinks'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add receipt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    expect(find.text('Receipt added'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pumpAndSettle();
    // The first transaction has its own success screen.
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    final saved = ledger.current.transactions.single;
    expect(saved.receiptPath, receipts.kept.single);

    // Details show it; deleting the transaction deletes the photo.
    await tester.tap(find.text('Food & Drinks').first);
    await tester.pumpAndSettle();
    expect(find.text('Receipt'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Yes, remove'));
    await tester.pumpAndSettle();
    expect(receipts.removed, [saved.receiptPath]);
  });
}
