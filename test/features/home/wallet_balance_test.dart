import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

void main() {
  final now = DateTime.now();
  LedgerTransaction tx(
    String id,
    TransactionType type,
    int minor,
    String wallet, {
    String? to,
  }) => LedgerTransaction(
    id: id,
    type: type,
    amount: Money(minor, Currency.usd),
    walletId: wallet,
    toWalletId: to,
    categoryId: type == TransactionType.income ? 'salary' : 'food',
    occurredAt: now,
  );

  final ledger = LedgerSnapshot(
    wallets: const [
      Wallet(
        id: 'cash',
        name: 'Cash',
        type: WalletType.cash,
        openingBalance: Money(5000, Currency.usd),
      ),
      Wallet(
        id: 'bank',
        name: 'Chase',
        type: WalletType.bank,
        openingBalance: Money(100000, Currency.usd),
      ),
    ],
    categories: defaultCategories,
    transactions: [
      tx('t1', TransactionType.income, 250000, 'bank'),
      tx('t2', TransactionType.expense, 1200, 'cash'),
      tx('t3', TransactionType.transfer, 2000, 'bank', to: 'cash'),
    ],
  );

  testWidgets('swipe the balance to see each wallet on its own', (
    tester,
  ) async {
    await tester.pumpApp(ledger: ledger);
    expect(find.text('All wallets'), findsOneWidget);
    expect(
      find.bySemanticsLabel(r'$3,538.00'),
      findsOneWidget,
    ); // 50 + 1000 + 2500 - 12

    await tester.drag(find.text('All wallets'), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('Cash'), findsWidgets);
    expect(find.bySemanticsLabel(r'$58.00'), findsOneWidget); // 50 - 12 + 20
    // The cards follow the wallet: only its own spending this month.
    expect(find.bySemanticsLabel(r'$12.00'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Balance of Chase'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(r'$3,480.00'),
      findsOneWidget,
    ); // 1000 + 2500 - 20
    expect(find.bySemanticsLabel(r'$2,500.00'), findsOneWidget); // its income

    await tester.tap(find.bySemanticsLabel('Balance of all wallets'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$3,538.00'), findsOneWidget);
  });

  testWidgets('choose which balance Home opens with', (tester) async {
    final settings = InMemorySettingsStore();
    await tester.pumpApp(ledger: ledger, settings: settings);
    // Long press the balance: the choice sheet.
    await tester.longPress(find.text('All wallets'));
    await tester.pumpAndSettle();
    expect(find.text('Balance on Home'), findsOneWidget);
    await tester.tap(find.text('Chase').last);
    await tester.pumpAndSettle();
    expect(settings.read(SettingsKeys.homeWallet), 'bank');
    expect(find.bySemanticsLabel(r'$3,480.00'), findsOneWidget);

    // Next launch opens on Chase; swiping still reaches the others.
    await tester.pumpApp(ledger: ledger, settings: settings);
    expect(find.bySemanticsLabel(r'$3,480.00'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Balance of all wallets'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$3,538.00'), findsOneWidget);
    expect(settings.read(SettingsKeys.homeWallet), 'bank'); // still the default
  });

  testWidgets('a deleted default wallet falls back to all wallets', (
    tester,
  ) async {
    await tester.pumpApp(
      ledger: ledger,
      settings: InMemorySettingsStore({SettingsKeys.homeWallet: 'gone'}),
    );
    expect(find.text('All wallets'), findsOneWidget);
    expect(find.bySemanticsLabel(r'$3,538.00'), findsOneWidget);
  });
}
