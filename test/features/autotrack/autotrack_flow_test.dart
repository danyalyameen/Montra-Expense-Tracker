import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_page.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'fake_autotrack_platform.dart';

const wallet = Wallet(
  id: 'w1',
  name: 'Monzo',
  type: WalletType.bank,
  openingBalance: Money(10000, Currency.gbp),
);

const seed = LedgerSnapshot(wallets: [wallet], categories: defaultCategories);

void main() {
  testWidgets('without access, explains and opens system settings', (
    tester,
  ) async {
    final platform = FakeAutoTrackPlatform(access: false);
    await tester.pumpApp(
      initialLocation: AppRoutes.autoTrack,
      ledger: seed,
      autoTrack: platform,
    );
    expect(find.text('How it works'), findsOneWidget);
    await tester.tap(find.text('Allow notification access'));
    expect(platform.settingsOpened, 1);
  });

  testWidgets('links a bank app to a wallet', (tester) async {
    final platform = FakeAutoTrackPlatform(
      apps: const [
        InstalledApp(packageName: 'co.uk.getmondo', name: 'Monzo'),
        InstalledApp(packageName: 'com.game', name: 'Some Game'),
      ],
    );
    await tester.pumpApp(
      initialLocation: AppRoutes.autoTrack,
      ledger: seed,
      autoTrack: platform,
    );
    await tester.tap(find.text('Link a bank app'));
    await tester.pumpAndSettle();
    expect(find.text('Banks and payments'), findsOneWidget);
    await tester.tap(find.text('Monzo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monzo').last); // the wallet
    await tester.pumpAndSettle();
    expect(platform.watched, {'co.uk.getmondo'});
    expect(find.text('Linked apps'), findsOneWidget);
  });

  testWidgets('a captured payment shows on Home and is categorised', (
    tester,
  ) async {
    final platform = FakeAutoTrackPlatform();
    final settings = {'autotrack_links': '{"co.uk.getmondo":"w1"}'};
    platform.pending.add(
      CapturedNotification(
        key: 'k1',
        packageName: 'co.uk.getmondo',
        appName: 'Monzo',
        title: '',
        text: 'Paid £4.50 at Zorblax Ltd',
        postedAt: DateTime.now(),
      ),
    );
    final ledger = await tester.pumpApp(
      ledger: seed,
      autoTrack: platform,
      settings: InMemorySettingsStore(settings),
    );
    expect(ledger.current.transactions.single.amount.minorUnits, 450);
    expect(
      find.text('1 new payment from your bank needs a category'),
      findsOneWidget,
    );
    await tester.tap(
      find.text('1 new payment from your bank needs a category'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Zorblax Ltd'), findsOneWidget);
    await tester.tap(find.text('Zorblax Ltd'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food & Drinks').last);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(ledger.current.transactions.single.categoryId, 'food');
    expect(find.text('All caught up'), findsOneWidget);
  });

  testWidgets('opened straight from the notification, it shows what needs a '
      'category', (tester) async {
    final platform = FakeAutoTrackPlatform();
    platform.pending.add(
      CapturedNotification(
        key: 'k1',
        packageName: 'co.uk.getmondo',
        appName: 'Monzo',
        title: '',
        text: 'Paid £4.50 at Zorblax Ltd',
        postedAt: DateTime.now(),
      ),
    );
    await tester.pumpApp(
      initialLocation: AutoTrackPage.reviewRoute,
      ledger: seed,
      autoTrack: platform,
      settings: InMemorySettingsStore({
        'autotrack_links': '{"co.uk.getmondo":"w1"}',
      }),
    );
    expect(find.text('Zorblax Ltd'), findsOneWidget);
  });
}
