import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_store.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_autotrack_platform.dart';

const monzo = 'co.uk.getmondo';
const wallet = Wallet(
  id: 'w1',
  name: 'Monzo',
  type: WalletType.bank,
  openingBalance: Money(10000, Currency.gbp),
);

CapturedNotification note(
  String text, {
  String key = 'k1',
  String title = '',
  DateTime? at,
  String package = monzo,
}) => CapturedNotification(
  key: key,
  packageName: package,
  appName: 'Monzo',
  title: title,
  text: text,
  postedAt: at ?? DateTime(2026, 11, 29, 12),
);

void main() {
  late FakeAutoTrackPlatform platform;
  late InMemoryLedgerRepository ledger;
  late AutoTrackStore store;
  late AutoTrackCubit cubit;

  setUp(() async {
    platform = FakeAutoTrackPlatform();
    ledger = InMemoryLedgerRepository(
      seed: const LedgerSnapshot(
        wallets: [wallet],
        categories: defaultCategories,
      ),
    );
    store = AutoTrackStore(InMemorySettingsStore());
    cubit = AutoTrackCubit(platform: platform, store: store, ledger: ledger);
    await cubit.link(monzo, 'w1');
  });

  tearDown(() => cubit.close());

  test('linking watches only that app', () {
    expect(platform.watched, {monzo});
  });

  test('a captured spend is recorded in the linked wallet', () async {
    platform.pending.add(note('Paid £4.50 at Zorblax Ltd'));
    expect(await cubit.process(), 1);
    final t = ledger.current.transactions.single;
    expect(t.walletId, 'w1');
    expect(t.amount, const Money(450, Currency.gbp));
    expect(t.type, TransactionType.expense);
    expect(t.note, 'Zorblax Ltd');
    expect(t.categoryId, 'other_expense');
    expect(cubit.state.review.keys, [t.id]);
  });

  test('a known brand is guessed and listed as auto-filled', () async {
    platform.pending.add(note('Paid £4.50 at Pret A Manger'));
    await cubit.process();
    final t = ledger.current.transactions.single;
    expect(t.categoryId, 'food');
    expect(cubit.state.review, isEmpty);
    expect(cubit.state.filled[t.id], startsWith('guessed'));
  });

  test('confirming a guess makes it a learned rule', () async {
    platform.pending.add(note('Paid £4.50 at Pret A Manger'));
    await cubit.process();
    await cubit.confirmAll();
    expect(cubit.state.filled, isEmpty);
    expect(store.rules['pret a manger'], 'food');
    platform.pending.add(note('Paid £3.10 at Pret A Manger', key: 'k2'));
    await cubit.process();
    expect(cubit.state.filled.values.single, startsWith('learned'));
  });

  test('changing an auto-filled category teaches the new one', () async {
    platform.pending.add(note('Paid £30.00 at Amazon'));
    await cubit.process();
    final t = ledger.current.transactions.single;
    expect(t.categoryId, 'shopping');
    await cubit.categorize(t.id, categoryId: 'education');
    expect(cubit.state.filled, isEmpty);
    expect(store.rules['amazon'], 'education');
  });

  test('unlinked apps are ignored', () async {
    platform.pending.add(note('Paid £4.50 at Pret', package: 'other.app'));
    expect(await cubit.process(), 0);
    expect(ledger.current.transactions, isEmpty);
  });

  test('the same notification twice is recorded once', () async {
    platform.pending.add(note('Paid £4.50 at Pret'));
    await cubit.process();
    platform.pending.add(note('Paid £4.50 at Pret'));
    await cubit.process();
    expect(ledger.current.transactions, hasLength(1));
  });

  test('two real coffees are two transactions', () async {
    platform.pending
      ..add(note('Paid £3.00 at Pret'))
      ..add(
        note('Paid £3.00 at Pret', key: 'k2', at: DateTime(2026, 11, 29, 13)),
      );
    expect(await cubit.process(), 2);
  });

  test('a payment already entered by hand is not added again', () async {
    await ledger.saveTransaction(
      LedgerTransaction(
        id: 'manual',
        type: TransactionType.expense,
        amount: const Money(450, Currency.gbp),
        walletId: 'w1',
        categoryId: 'food',
        note: 'Lunch',
        occurredAt: DateTime(2026, 11, 29, 11, 30),
      ),
    );
    platform.pending.add(note('Paid £4.50 at Pret'));
    expect(await cubit.process(), 0);
    expect(ledger.current.transactions.single.id, 'manual');
  });

  test('a category picked once is used for the merchant next time', () async {
    platform.pending.add(note('Paid £4.50 at QUIBBLE STORES 2041'));
    await cubit.process();
    final first = ledger.current.transactions.single;
    await cubit.categorize(first.id, categoryId: 'food', note: 'Groceries');
    expect(ledger.current.transactions.single.categoryId, 'food');
    expect(ledger.current.transactions.single.note, 'Groceries');
    expect(cubit.state.review, isEmpty);

    platform.pending.add(note('Paid £9.10 at Quibble Stores 3310', key: 'k2'));
    await cubit.process();
    final second = ledger.current.transactions.firstWhere(
      (t) => t.id != first.id,
    );
    expect(second.categoryId, 'food');
    expect(cubit.state.review, isEmpty);
    expect(cubit.state.filled[second.id], startsWith('learned'));
  });

  test('income goes to an income category', () async {
    platform.pending.add(note('Anna sent you £20.00'));
    await cubit.process();
    final t = ledger.current.transactions.single;
    expect(t.type, TransactionType.income);
    expect(t.categoryId, 'other_income');
  });

  test('bank balance is compared and can be matched', () async {
    platform.pending.add(note('Paid £10.00 at Shell. Balance: £85.00'));
    await cubit.process();
    // Tilly: 100 - 10 = 90; the bank says 85.
    final check = cubit.balanceChecks().single;
    expect(check.matches, isFalse);
    expect(check.difference, const Money(-500, Currency.gbp));
    await cubit.matchBankBalance(check);
    expect(cubit.balanceChecks().single.matches, isTrue);
  });

  test('discard deletes a wrong one', () async {
    platform.pending.add(note('Paid £4.50 at Zorblax'));
    await cubit.process();
    final id = ledger.current.transactions.single.id;
    await cubit.discard(id);
    expect(ledger.current.transactions, isEmpty);
    expect(cubit.state.review, isEmpty);
  });

  test('unlinking stops watching', () async {
    await cubit.unlink(monzo);
    expect(platform.watched, isEmpty);
    expect(cubit.state.links, isEmpty);
  });

  test('refresh reads access and records waiting payments', () async {
    platform
      ..access = false
      ..pending.add(note('Paid £1.00 at X'));
    await cubit.refresh();
    expect(cubit.state.hasAccess, isFalse);
    expect(ledger.current.transactions, hasLength(1));
  });

  test('notifications the bank marked as marketing are skipped', () async {
    platform.pending.add(
      CapturedNotification(
        key: 'm',
        packageName: monzo,
        appName: 'Monzo',
        title: '',
        text: 'Paid £4.50 at Pret',
        postedAt: DateTime(2026, 11, 29),
        channel: 'marketing_offers',
      ),
    );
    expect(await cubit.process(), 0);
  });

  test('a subscription Tilly already recorded is not added again', () async {
    await ledger.saveRecurring(
      RecurringRule(
        id: 'r1',
        name: 'Netflix',
        type: TransactionType.expense,
        amount: const Money(1099, Currency.gbp),
        walletId: 'w1',
        categoryId: 'subscriptions',
        frequency: RecurringFrequency.monthly,
        nextDue: DateTime(2026, 12, 28),
      ),
    );
    await ledger.saveTransaction(
      LedgerTransaction(
        id: 'auto-netflix',
        type: TransactionType.expense,
        amount: const Money(1099, Currency.gbp),
        walletId: 'w1',
        categoryId: 'subscriptions',
        note: 'Netflix',
        occurredAt: DateTime(2026, 11, 28),
      ),
    );
    platform.pending.add(
      note('Paid £10.99 to NETFLIX.COM', at: DateTime(2026, 11, 29, 9)),
    );
    expect(await cubit.process(), 0);
  });

  test('merchant keys ignore store numbers and case', () {
    expect(
      AutoTrackPlanner.merchantKey('TESCO STORES 2041'),
      AutoTrackPlanner.merchantKey('Tesco Stores #3310'),
    );
  });
}
