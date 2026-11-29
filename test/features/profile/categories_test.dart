import 'package:drift/native.dart';
import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/color_picker.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  final now = DateTime.now();
  final month = DateTime(now.year, now.month);

  const groceries = Category(
    id: 'groceries',
    name: 'Groceries',
    type: TransactionType.expense,
    iconKey: 'groceries',
    color: CategoryColor.amber,
    parentId: 'food',
  );

  LedgerSnapshot withSubcategory() {
    final base = sampleLedger();
    return base.copyWith(
      categories: [...base.categories, groceries],
      transactions: [
        ...base.transactions,
        LedgerTransaction(
          id: 't-veg',
          type: TransactionType.expense,
          amount: const Money(2000, Currency.usd),
          walletId: 'cash',
          categoryId: 'groceries',
          note: 'Vegetables',
          occurredAt: DateTime(now.year, now.month, 1, 12),
        ),
      ],
      budgets: [
        Budget(
          id: 'b-food',
          categoryId: 'food',
          limit: const Money(50000, Currency.usd),
          month: month,
        ),
        Budget(
          id: 'b-shop',
          categoryId: 'shopping',
          limit: const Money(10000, Currency.usd),
          month: month,
        ),
      ],
    );
  }

  group('subcategories in the ledger', () {
    late LedgerCubit ledger;

    Future<void> start(LedgerRepository repository) async {
      ledger = LedgerCubit(repository);
      await Future<void>.delayed(Duration.zero);
    }

    tearDown(() => ledger.close());

    test('roll up into their main category', () async {
      await start(InMemoryLedgerRepository(seed: withSubcategory()));
      final s = ledger.state;
      expect(
        s.topCategoriesFor(TransactionType.expense),
        isNot(contains(groceries)),
      );
      expect(s.subcategoriesOf('food'), [groceries]);
      expect(s.mainCategoryOf('groceries')?.id, 'food');
      expect(s.categoryPath('groceries'), 'Food & Drinks › Groceries');
      // $45 groceries in food itself, $20 in the subcategory.
      expect(
        s.spentInCategory('food', month, Currency.usd),
        const Money(6500, Currency.usd),
      );
    });

    test('a main category passes its color on', () async {
      await start(InMemoryLedgerRepository(seed: withSubcategory()));
      final food = ledger.state.categoryById('food')!;
      await ledger.saveCategory(food.copyWith(argb: () => 0x80123456));
      expect(ledger.state.categoryById('groceries')!.argb, 0x80123456);
    });

    test('refuses deletes that would lose data or the last one', () async {
      await start(InMemoryLedgerRepository(seed: withSubcategory()));
      expect(await ledger.deleteCategory('food'), isFalse); // used
      expect(
        await ledger.deleteCategory('food', moveTo: 'groceries'),
        isFalse, // into itself
      );
      expect(ledger.state.categoryById('food'), isNotNull);
      expect(await ledger.deleteCategory('travel'), isTrue); // unused
    });

    for (final drift in [false, true]) {
      test('deleting moves everything that used it '
          '(${drift ? 'SQLite' : 'memory'})', () async {
        if (drift) {
          final db = LedgerDatabase(NativeDatabase.memory());
          addTearDown(db.close);
          final repo = DriftLedgerRepository(db);
          await repo.load();
          await repo.replaceAll(withSubcategory());
          await start(repo);
        } else {
          await start(InMemoryLedgerRepository(seed: withSubcategory()));
        }

        // Food and its subcategory go; their uses move to Shopping, whose
        // own budget this month wins over Food's.
        expect(await ledger.deleteCategory('food', moveTo: 'shopping'), isTrue);
        await Future<void>.delayed(Duration.zero); // the new snapshot
        final s = ledger.state;
        expect(s.categoryById('food'), isNull);
        expect(s.categoryById('groceries'), isNull);
        expect(
          s.transactions
              .where((t) => t.type == TransactionType.expense)
              .map((t) => t.categoryId)
              .toSet(),
          {'shopping'},
        );
        expect(s.snapshot.budgets.map((b) => b.id), ['b-shop']);
      });
    }

    test('a subcategory goes back into its main category', () async {
      await start(InMemoryLedgerRepository(seed: withSubcategory()));
      expect(await ledger.deleteCategory('groceries', moveTo: 'food'), isTrue);
      expect(ledger.state.transactionById('t-veg')!.categoryId, 'food');
    });
  });

  test('hex colors read and write both ways', () {
    expect(colorToHex(const Color(0xFF14B8A6)), '#14B8A6');
    expect(colorToHex(const Color(0x8014B8A6)), '#8014B8A6');
    expect(colorFromHex('#14b8a6'), const Color(0xFF14B8A6));
    expect(colorFromHex('8014B8A6'), const Color(0x8014B8A6));
    expect(colorFromHex('#abc'), const Color(0xFFAABBCC));
    expect(colorFromHex('#12345'), isNull);
    expect(colorFromHex('nothex'), isNull);
  });

  group('in the app', () {
    testWidgets('a new category with a color of your own', (tester) async {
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

      // One tap opens the picker; type a color with 50% opacity.
      await tester.tap(find.bySemanticsLabel(RegExp('^Color, #')));
      await tester.pumpAndSettle();
      expect(find.text('Hue'), findsOneWidget);
      expect(find.text('Opacity'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Hex'),
        '#8022C55E',
      );
      await tester.pump();
      expect(find.text('Opacity 50%'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Use this color'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Color, #8022C55E'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Save category'));
      await tester.pumpAndSettle();
      final made = ledger.current.categories.singleWhere(
        (c) => c.name == 'Groceries',
      );
      expect(made.parentId, isNull);
      expect(made.argb, 0x8022C55E);
      expect(made.iconKey, 'groceries');
    });

    testWidgets('add a subcategory and pick it when adding an expense', (
      tester,
    ) async {
      final ledger = await tester.pumpApp(
        size: const Size(390, 2400),
        initialLocation: AppRoutes.categories,
      );
      await tester.tap(find.text('Food & Drinks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add subcategory'));
      await tester.pumpAndSettle();
      expect(find.text('New subcategory'), findsOneWidget);
      expect(find.text('Uses the color of Food & Drinks.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Chai');
      await tester.tap(find.bySemanticsLabel('Save category'));
      await tester.pumpAndSettle();

      final chai = ledger.current.categories.singleWhere(
        (c) => c.name == 'Chai',
      );
      expect(chai.parentId, 'food');
      expect(find.text('1 subcategory'), findsOneWidget);

      // The picker opens Food & Drinks to show it.
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Food & Drinks, 1 subcategories'));
      await tester.pumpAndSettle();
      expect(find.text('All Food & Drinks'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Chai'));
      await tester.pumpAndSettle();
      expect(find.text('Chai'), findsOneWidget); // in the category field
    });

    testWidgets('deleting a used category asks where its uses go', (
      tester,
    ) async {
      final ledger = await tester.pumpApp(
        size: const Size(390, 2400),
        ledger: sampleLedger(),
        initialLocation: AppRoutes.categories,
      );
      await tester.tap(find.text('Food & Drinks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Choose where those go'), findsOneWidget);

      await tester.tap(find.text('Move them to'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Move and delete'));
      await tester.pumpAndSettle();

      expect(ledger.current.categories.any((c) => c.id == 'food'), isFalse);
      expect(
        ledger.current.transactions
            .singleWhere((t) => t.id == 't-food')
            .categoryId,
        'shopping',
      );
    });
  });
}
