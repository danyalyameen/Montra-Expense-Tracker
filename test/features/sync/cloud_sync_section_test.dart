import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import 'fake_cloud.dart';

void main() {
  late FakeCloud cloud;
  late Device device;
  late FakeCloudAuth auth;

  setUp(() {
    cloud = FakeCloud();
    device = Device(cloud, DateTime.now, seed: sampleLedger());
    auth = FakeCloudAuth();
  });

  CloudServices services() =>
      CloudServices(auth: auth, engine: device.engine, store: cloud);

  Future<void> openSection(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('Export data'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a build without a cloud says so', (tester) async {
    await tester.pumpApp(initialLocation: AppRoutes.profile);
    await openSection(tester);
    expect(find.text('Not set up in this build'), findsOneWidget);
  });

  testWidgets('without Pro it offers Pro', (tester) async {
    await tester.pumpApp(initialLocation: AppRoutes.profile, cloud: services());
    await openSection(tester);
    await tester.tap(find.text('Back up and sync across devices with Pro'));
    await tester.pumpAndSettle();
    expect(find.text(r'$4.99'), findsWidgets);
  });

  testWidgets('signs in with an email code and syncs', (tester) async {
    await tester.pumpApp(
      initialLocation: AppRoutes.profile,
      cloud: services(),
      subscriptions: FakeSubscriptions(pro: true),
    );
    await openSection(tester);
    await tester.tap(find.text('Turn on cloud sync'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'not an email');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email address'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'sam@example.com');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(auth.codesSentTo, ['sam@example.com']);
    expect(find.textContaining('We sent a code to sam@example.com'), findsOne);

    await tester.enterText(find.byType(TextField), '999999');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(find.text('That code is not right.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();

    expect(find.text('Cloud sync is on'), findsOneWidget);
    expect(find.text('sam@example.com'), findsOneWidget);
    expect(find.text('Synced just now'), findsOneWidget);
    expect(
      cloud.rows.containsKey((RecordKind.transaction, 't-salary')),
      isTrue,
    );
  });

  testWidgets('signing out asks first and keeps the data', (tester) async {
    auth.user = const CloudUser(id: 'user-1', email: 'sam@example.com');
    await tester.pumpApp(
      size: const Size(390, 1400),
      initialLocation: AppRoutes.profile,
      cloud: services(),
      subscriptions: FakeSubscriptions(pro: true),
    );
    await openSection(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();

    expect(auth.user, isNull);
    expect(find.text('Turn on cloud sync'), findsOneWidget);
    expect(device.data.transactions, isNotEmpty);
  });

  testWidgets('deleting the account warns about the store subscription', (
    tester,
  ) async {
    auth.user = const CloudUser(id: 'user-1', email: 'sam@example.com');
    await tester.pumpApp(
      size: const Size(390, 1400),
      initialLocation: AppRoutes.profile,
      cloud: services(),
      subscriptions: FakeSubscriptions(pro: true),
    );
    await openSection(tester);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('cancel the subscription in Google Play'),
      findsOne,
    );

    await tester.tap(find.text('Delete account').last);
    await tester.pumpAndSettle();
    expect(auth.deleted, isTrue);
    expect(find.text('Turn on cloud sync'), findsOneWidget);
  });

  testWidgets('a failed delete says so', (tester) async {
    auth
      ..user = const CloudUser(id: 'user-1', email: 'sam@example.com')
      ..failDelete = Exception('offline');
    await tester.pumpApp(
      size: const Size(390, 1400),
      initialLocation: AppRoutes.profile,
      cloud: services(),
      subscriptions: FakeSubscriptions(pro: true),
    );
    await openSection(tester);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account').last);
    await tester.pumpAndSettle();
    expect(find.text('Could not delete'), findsOneWidget);
    expect(find.text('Cloud sync is on'), findsOneWidget);
  });
}
