import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/add/add_transaction_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  late LedgerCubit ledger;

  Future<AddTransactionCubit> build(
    TransactionType type, {
    LedgerSnapshot? seed,
  }) async {
    ledger = LedgerCubit(InMemoryLedgerRepository(seed: seed));
    await Future<void>.delayed(Duration.zero); // first snapshot
    return AddTransactionCubit(
      type: type,
      ledger: ledger,
      currency: () => Currency.pkr,
      clock: () => DateTime(2026, 11, 28, 10),
    );
  }

  tearDown(() => ledger.close());

  test('shows errors only after trying to save', () async {
    final cubit = await build(TransactionType.expense);
    expect(cubit.state.showErrors, isFalse);
    expect(await cubit.submit(), isFalse);
    expect(cubit.state.showErrors, isTrue);
    expect(cubit.amountError, 'Enter an amount');
    expect(cubit.categoryError, 'Choose a category');
  });

  test('rejects invalid and zero amounts', () async {
    final cubit = await build(TransactionType.expense)
      ..amountChanged('abc');
    expect(cubit.amountError, 'Enter a valid amount');
    cubit.amountChanged('0');
    expect(cubit.amountError, 'The amount must be more than zero');
    cubit.amountChanged('12.50');
    expect(cubit.amountError, isNull);
  });

  test('saves an expense, creating the Cash wallet on first use', () async {
    final cubit = await build(TransactionType.expense)
      ..amountChanged('12.50')
      ..categorySelected('food')
      ..noteChanged('  Lunch  ');

    expect(await cubit.submit(), isTrue);
    final saved = ledger.repository.current.transactions.single;
    expect(saved.amount, const Money(1250, Currency.pkr));
    expect(saved.categoryId, 'food');
    expect(saved.note, 'Lunch');
    expect(ledger.repository.current.wallets.single.name, 'Cash');
    expect(cubit.state.status, SaveStatus.saved);
    expect(cubit.state.wasFirstTransaction, isTrue);
  });

  test('a double tap on Continue saves exactly one transaction', () async {
    final cubit = await build(TransactionType.income)
      ..amountChanged('500')
      ..categorySelected('salary');

    final results = await Future.wait([cubit.submit(), cubit.submit()]);
    expect(results.where((ok) => ok), hasLength(1));
    expect(await cubit.submit(), isFalse); // after saving, too
    expect(ledger.repository.current.transactions, hasLength(1));
  });

  test('transfers need two different wallets', () async {
    final single = await build(TransactionType.transfer);
    expect(single.walletError, contains('second wallet'));
    await ledger.close();

    final cubit = await build(
      TransactionType.transfer,
      seed: sampleLedger(currency: Currency.pkr),
    );
    expect(cubit.state.walletId, 'cash');
    expect(cubit.state.toWalletId, 'bank');
    cubit.toWalletSelected('cash');
    expect(cubit.walletError, 'Choose two different wallets');
    cubit
      ..swapWallets()
      ..toWalletSelected('bank')
      ..amountChanged('20');
    expect(cubit.walletError, isNull);
    expect(cubit.categoryError, isNull); // transfers have no category
    expect(await cubit.submit(), isTrue);
    final transfer = ledger.repository.current.transactions.singleWhere(
      (t) => t.type == TransactionType.transfer,
    );
    expect(transfer.toWalletId, 'bank');
  });

  group('editing', () {
    final original = LedgerTransaction(
      id: 'lunch',
      type: TransactionType.expense,
      amount: const Money(125050, Currency.pkr),
      walletId: 'cash',
      categoryId: 'food',
      note: 'Lunch',
      occurredAt: DateTime(2026, 11, 20, 13, 15),
    );

    Future<AddTransactionCubit> edit({Currency current = Currency.pkr}) async {
      ledger = LedgerCubit(
        InMemoryLedgerRepository(
          seed: sampleLedger(currency: Currency.pkr)
              .copyWith(transactions: [original]),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      return AddTransactionCubit(
        type: original.type,
        ledger: ledger,
        currency: () => current,
        existing: original,
        clock: () => DateTime(2026, 11, 28, 10),
      );
    }

    test('starts filled in with the transaction', () async {
      final cubit = await edit();
      expect(cubit.isEditing, isTrue);
      expect(cubit.state.amountText, '1250.5');
      expect(cubit.state.categoryId, 'food');
      expect(cubit.state.walletId, 'cash');
      expect(cubit.state.note, 'Lunch');
      expect(cubit.state.occurredAt, original.occurredAt);
    });

    test('saving replaces the original instead of adding one', () async {
      final cubit = await edit()
        ..amountChanged('900')
        ..categorySelected('shopping');
      expect(await cubit.submit(), isTrue);

      final saved = ledger.repository.current.transactions.single;
      expect(saved.id, 'lunch');
      expect(saved.amount, const Money(90000, Currency.pkr));
      expect(saved.categoryId, 'shopping');
      expect(saved.occurredAt, original.occurredAt); // date kept
      expect(cubit.state.wasFirstTransaction, isFalse);
    });

    test('keeps the currency it was recorded in', () async {
      final cubit = await edit(current: Currency.usd)
        ..amountChanged('10.5');
      expect(cubit.currency, Currency.pkr);
      expect(await cubit.submit(), isTrue);
      expect(
        ledger.repository.current.transactions.single.amount,
        const Money(1050, Currency.pkr),
      );
    });
  });

  test('a chosen date keeps the time of day', () async {
    final cubit = await build(TransactionType.expense)
      ..amountChanged('5')
      ..categorySelected('food')
      ..dateSelected(DateTime(2026, 11, 3));
    expect(cubit.state.occurredAt, DateTime(2026, 11, 3, 10));
    expect(await cubit.submit(), isTrue);
    expect(
      ledger.repository.current.transactions.single.occurredAt,
      DateTime(2026, 11, 3, 10),
    );
  });

  test('Add again starts from a transaction, as a new one dated now', () async {
    ledger = LedgerCubit(
      InMemoryLedgerRepository(seed: sampleLedger(currency: Currency.pkr)),
    );
    await Future<void>.delayed(Duration.zero);
    final groceries = ledger.state.transactionById('t-food')!;
    final cubit = AddTransactionCubit(
      type: groceries.type,
      ledger: ledger,
      currency: () => Currency.pkr,
      template: groceries,
      clock: () => DateTime(2026, 11, 28, 10),
    );
    expect(cubit.isEditing, isFalse);
    expect(cubit.state.amountText, '45');
    expect(cubit.state.categoryId, 'food');
    expect(cubit.state.note, 'Groceries');
    expect(cubit.state.occurredAt, isNull);

    expect(await cubit.submit(), isTrue);
    final copies = ledger.repository.current.transactions.where(
      (t) => t.note == 'Groceries',
    );
    expect(copies, hasLength(2));
    expect(copies.map((t) => t.id).toSet(), hasLength(2));
  });

  test('a new transaction starts in the wallet last used for it', () async {
    final cubit = await build(
      TransactionType.income,
      seed: sampleLedger(currency: Currency.pkr),
    );
    // The sample salary went to the bank, not the first wallet (cash).
    expect(cubit.state.walletId, 'bank');
  });
}
