import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  test('a category in use cannot be deleted', () async {
    final ledger = LedgerCubit(InMemoryLedgerRepository(seed: sampleLedger()));
    addTearDown(ledger.close);
    await Future<void>.delayed(Duration.zero);

    expect(ledger.state.categoryUses('food'), 1);
    expect(await ledger.deleteCategory('food'), isFalse);
    expect(ledger.state.categoryById('food'), isNotNull);

    expect(ledger.state.categoryUses('travel'), 0);
    expect(await ledger.deleteCategory('travel'), isTrue);
    expect(ledger.state.categoryById('travel'), isNull);
  });

  testWidgets('make your own category in Profile', (tester) async {
    final ledger = await tester.pumpApp(
      size: const Size(390, 2400),
      initialLocation: AppRoutes.categories,
    );
    await tester.tap(find.bySemanticsLabel('New category'));
    await tester.pumpAndSettle();

    // A name that is taken is refused.
    await tester.enterText(find.byType(TextField), 'shopping');
    await tester.tap(find.bySemanticsLabel('Save category'));
    await tester.pumpAndSettle();
    expect(
      find.text('You already have a category with this name'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'Groceries');
    await tester.tap(find.bySemanticsLabel('Icon groceries'));
    await tester.tap(find.bySemanticsLabel('green'));
    await tester.tap(find.bySemanticsLabel('Save category'));
    await tester.pumpAndSettle();

    final made = ledger.current.categories.singleWhere(
      (c) => c.name == 'Groceries',
    );
    expect(made.type, TransactionType.expense);
    expect(made.iconKey, 'groceries');
    expect(made.color, CategoryColor.green);
    expect(find.text('Groceries'), findsOneWidget);
  });

  testWidgets('or straight from the category picker', (tester) async {
    final ledger = await tester.pumpApp(size: const Size(390, 1400));
    await tester.tap(find.bySemanticsLabel('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('New category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Chai');
    await tester.tap(find.bySemanticsLabel('Save category'));
    await tester.pumpAndSettle();

    expect(
      ledger.current.categories.where((c) => c.name == 'Chai'),
      hasLength(1),
    );
    // It is now the selected category on the form.
    expect(find.text('Chai'), findsOneWidget);
  });
}
