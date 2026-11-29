import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/search/transaction_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  final base = sampleLedger();
  final ledger = LedgerState(
    ready: true,
    snapshot: base.copyWith(
      transactions: [
        ...base.transactions,
        LedgerTransaction(
          id: 'old-rent',
          type: TransactionType.expense,
          amount: const Money(458050, Currency.usd),
          walletId: 'bank',
          categoryId: 'bills',
          note: 'Rent for March',
          occurredAt: DateTime(2024, 3, 2),
        ),
      ],
    ),
  );

  List<String> ids(String query) =>
      searchTransactions(ledger, query).map((t) => t.id).toList();

  group('searchTransactions', () {
    test('an empty query finds nothing', () {
      expect(ids(''), isEmpty);
      expect(ids('   '), isEmpty);
    });

    test('matches description, category and wallet, ignoring case', () {
      expect(ids('groceries'), ['t-food']);
      expect(ids('FOOD'), ['t-food']);
      expect(ids('bank'), ['t-salary', 'old-rent']);
    });

    test('every word has to match', () {
      expect(ids('rent bank'), ['old-rent']);
      expect(ids('rent cash'), isEmpty);
    });

    test('numbers match amounts, with or without grouping', () {
      expect(ids('4580'), ['old-rent']);
      expect(ids('4,580.5'), ['old-rent']);
      expect(ids('45'), ['t-food', 'old-rent']);
    });

    test('searches every month, newest first', () {
      expect(ids('e'), ['t-food', 't-salary', 'old-rent']);
    });
  });

  testWidgets('search from Transactions and open a result', (tester) async {
    await tester.pumpApp(
      size: const Size(390, 1200),
      ledger: ledger.snapshot,
      initialLocation: AppRoutes.transactions,
    );
    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Search every transaction'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'rent');
    await tester.pump();
    expect(find.text('1 result'), findsOneWidget);
    // An older year says which one.
    expect(find.text('Sat, Mar 2, 2024'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('No results'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Clear search'));
    await tester.pump();
    expect(find.text('Search every transaction'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'groceries');
    await tester.pump();
    await tester.tap(find.text('Groceries'));
    await tester.pumpAndSettle();
    expect(find.text('Description'), findsOneWidget);
  });
}
