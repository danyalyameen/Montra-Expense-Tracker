// Renders app screens to PNG files for design review, without a device.
//
//   flutter test tool/screenshots/render_screenshots_test.dart \
//     --dart-define=SCREENSHOT_DIR=build/screenshots
//
// Not part of CI: it writes files instead of asserting.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_platform.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_page.dart';
import 'package:expense_tracker/features/engagement/presentation/rate_sheet.dart';
import 'package:expense_tracker/features/engagement/presentation/success_page.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/planning/presentation/planning_page.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/reminders/domain/reminder_plan.dart';
import 'package:expense_tracker/features/social/data/avatar_cache.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:expense_tracker/features/social/presentation/bill_page.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/features/autotrack/fake_autotrack_platform.dart'; // ignore: always_use_package_imports
import '../../test/features/social/fake_social.dart'; // ignore: always_use_package_imports
import '../../test/features/sync/fake_cloud.dart'; // ignore: always_use_package_imports
import '../../test/helpers/pump_app.dart'
    show FakeSubscriptions; // ignore: always_use_package_imports
import 'demo_ledger.dart'; // ignore: always_use_package_imports

const String _outputDir = String.fromEnvironment(
  'SCREENSHOT_DIR',
  defaultValue: 'build/screenshots',
);

class _NoReminders implements ReminderScheduler {
  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {}

  @override
  Future<void> scheduleDailyReview(DateTime? at, {String body = ''}) async {}

  @override
  Stream<String> get taps => const Stream.empty();
}

const _bankApps = [
  InstalledApp(packageName: 'com.meezanbank.app', name: 'Meezan Bank'),
  InstalledApp(packageName: 'pk.com.telenor.phoenix', name: 'Easypaisa'),
  InstalledApp(packageName: 'com.techlogix.mobilinkcustomer', name: 'JazzCash'),
];

/// Ayesha with three friends, a request, two shared bills and a challenge.
Future<CloudServices> _socialDemo() async {
  final server = FakeSocialServer();
  final names = {
    'me': 'Ayesha Khan',
    'danyal': 'Danyal Yameen',
    'sara': 'Sara Ahmed',
    'omar': 'Omar Ali',
    'lena': 'Lena Fischer',
  };
  for (final e in names.entries) {
    await server.as(e.key).setName(e.value);
  }
  final me = server.as('me');
  final myCode = (await me.me())!.code;
  for (final id in ['danyal', 'sara', 'omar']) {
    await server.as(id).addFriend(myCode);
    await me.respondFriend(id, accept: true);
  }
  await server.as('lena').addFriend(myCode);
  final now = DateTime.now();
  for (final (id, ago) in [
    ('danyal', const Duration(minutes: 2)),
    ('sara', const Duration(hours: 3)),
    ('omar', const Duration(days: 2)),
  ]) {
    final p = server.profiles[id]!;
    server.profiles[id] = SocialProfile(
      id: id,
      name: p.name,
      code: p.code,
      lastSeen: now.subtract(ago),
    );
  }
  await server
      .as('danyal')
      .createBill(
        title: 'Pizza night',
        totalMinor: 450000,
        currency: 'PKR',
        occurredAt: now,
        mode: SplitMode.equal,
        friendIds: ['me'],
      );
  final wheel = await me.createBill(
    title: 'Friday dinner',
    totalMinor: 1200000,
    currency: 'PKR',
    occurredAt: now,
    mode: SplitMode.wheel,
    friendIds: ['danyal', 'sara', 'omar'],
  );
  for (final id in ['danyal', 'sara', 'omar']) {
    await server.as(id).respondBill(wheel, accept: true);
  }
  final challenge = await me.createChallenge(
    name: 'Save 20% this month',
    targetPercent: 20,
    friendIds: ['danyal', 'sara'],
  );
  await server.as('danyal').respondChallenge(challenge, accept: true);
  await server.as('sara').respondChallenge(challenge, accept: true);
  await server.as('danyal').reportProgress(challenge, 14);
  await server.as('sara').reportProgress(challenge, 22);
  // Pictures for Ayesha, Danyal and Sara (Omar has none: initials).
  for (final id in ['me', 'danyal', 'sara']) {
    final bytes = File('tool/screenshots/avatars/$id.jpg').readAsBytesSync();
    final version = await server.as(id).setAvatar(bytes);
    File('${_pictureDir.path}/${id}_$version.jpg').writeAsBytesSync(bytes);
  }
  _wheelBill = wheel;
  return CloudServices(
    auth: FakeCloudAuth(
      user: const CloudUser(id: 'me', email: 'ayesha@example.com'),
    ),
    social: me,
  );
}

String _wheelBill = '';

/// Friends' pictures already on the phone, so nothing downloads.
final Directory _pictureDir = Directory.systemTemp.createTempSync('avatars');

/// Decodes the pictures on screen (real file reads need real time).
Future<void> _loadPictures(WidgetTester tester) async {
  await tester.pump();
  final images = find.byWidgetPredicate(
    (w) =>
        w is Image && w.image is ResizeImage ||
        w is Image && w.image is FileImage,
  );
  await tester.runAsync(() async {
    // Loads started inside the test's fake clock never finish; start over.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    for (final e in images.evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  // Pictures already on screen asked before the decode finished; make them
  // ask again now that it has (the same thing hot reload does).
  unawaited(tester.binding.reassembleApplication());
  await tester.pump();
  await tester.pumpAndSettle();
}

class _FixedRegion implements RegionDetector {
  const _FixedRegion(this.country);

  final String country;

  @override
  Future<String?> detectCountryCode() async => country;
}

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final inter = FontLoader('Inter');
  for (final weight in [
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
    'Black',
  ]) {
    inter.addFont(file('assets/fonts/inter/Inter_28pt-$weight.ttf'));
  }
  await inter.load();

  final lucideDir =
      '${Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache'}'
      '/hosted/pub.dev/lucide_icons_flutter-4.0.5/assets';
  await (FontLoader(
    'packages/lucide_icons_flutter/Lucide',
  )..addFont(file('$lucideDir/lucide.ttf'))).load();
  await (FontLoader(
    'packages/lucide_icons_flutter/Lucide600',
  )..addFont(file('$lucideDir/build_font/LucideVariable-w600.ttf'))).load();

  // Material icons for the few Material widgets still in use (app bar back
  // button). `flutter test` sets FLUTTER_ROOT.
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    await (FontLoader('MaterialIcons')..addFont(
          file(
            '$flutterRoot/bin/cache/artifacts/material_fonts/'
            'MaterialIcons-Regular.otf',
          ),
        ))
        .load();
  }
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_outputDir/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<GlobalKey> _pumpApp(
  WidgetTester tester, {
  required Size size,
  String location = AppRoutes.home,
  String country = 'PK',
  bool settle = true,
  bool demoData = true,
  Map<String, String>? settings,
  Subscriptions subscriptions = const UnavailableSubscriptions(),
  CloudServices cloud = const CloudServices.none(),
  bool logoIntro = false,
  AutoTrackPlatform? autoTrack,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: App(
        config: const AppConfig.local(),
        regionDetector: _FixedRegion(country),
        settings: InMemorySettingsStore({
          SettingsKeys.analytics: 'false',
          ...?settings,
        }),
        reminderScheduler: _NoReminders(),
        ledgerRepository: InMemoryLedgerRepository(
          seed: demoData ? demoLedger(DateTime.now()) : null,
        ),
        initialLocation: location,
        subscriptions: subscriptions,
        cloud: cloud,
        showLogoIntro: logoIntro,
        autoTrack: autoTrack ?? FakeAutoTrackPlatform(apps: _bankApps),
        avatarCache: AvatarCache(() async => _pictureDir),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }
  return key;
}

/// Like `testWidgets`, but renders real shadows (flutter_test draws them as
/// solid shapes by default) and restores the setting before the framework's
/// end-of-test checks.
void _screenshot(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    debugDisableShadows = false;
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
    }
  });
}

/// Frames of the add menu opening, for reviewing the liquid animation.
void renderAddMenuFrames() {
  setUpAll(_loadFonts);
  _screenshot('add menu frames', (tester) async {
    final key = await _pumpApp(tester, size: const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Add transaction'));
    var elapsed = 0;
    for (final ms in const [70, 130, 190, 260, 340, 600]) {
      await tester.pump(Duration(milliseconds: ms - elapsed));
      elapsed = ms;
      await _capture(tester, key, 'frame_${ms.toString().padLeft(3, '0')}ms');
    }
    await tester.pumpAndSettle();
  });
}

/// The logo animation at 30 frames a second, to stitch into a video:
///   flutter test tool/screenshots/render_logo_intro_frames_test.dart \
///     --dart-define=SCREENSHOT_DIR=build/screenshots/logo_intro
///   ffmpeg -framerate 30 -i build/screenshots/logo_intro/f%03d.png \
///     -pix_fmt yuv420p build/logo_intro.mp4
void renderLogoIntroFrames() {
  setUpAll(_loadFonts);
  _screenshot('logo intro frames', (tester) async {
    final key = await _pumpApp(
      tester,
      size: const Size(390, 844),
      logoIntro: true,
      settle: false,
    );
    for (var i = 0; i <= 60; i++) {
      await _capture(tester, key, 'f${i.toString().padLeft(3, '0')}');
      await tester.pump(const Duration(microseconds: 33333));
    }
    await tester.pumpAndSettle();
  });
}

void main() {
  const phone = Size(390, 844);

  setUpAll(_loadFonts);

  _screenshot('home', (tester) async {
    final key = await _pumpApp(tester, size: phone);
    await _capture(tester, key, '01_home');
    await tester.drag(find.text('All wallets'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await _capture(tester, key, '01b_home_one_wallet');
    await tester.tap(find.bySemanticsLabel('Balance of all wallets'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('All wallets'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '01c_home_balance_choice');
    Navigator.of(tester.element(find.text('Balance on Home'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add transaction'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '02_add_menu');

    await tester.tap(find.bySemanticsLabel('Add expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2450');
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '04_category_picker');
    await tester.tap(find.bySemanticsLabel(RegExp('^Food & Drinks, ')));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Groceries'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Lunch with team');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _capture(tester, key, '03_add_expense');
  });

  _screenshot('transactions', (tester) async {
    final key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.transactions,
    );
    await _capture(tester, key, '05_transactions');

    await tester.tap(find.text('Groceries at Imtiaz'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '06_transaction_details');
  });

  _screenshot('categories and lock', (tester) async {
    var key = await _pumpApp(
      tester,
      size: const Size(390, 1500),
      location: AppRoutes.categories,
    );
    await _capture(tester, key, '17_categories');

    key = await _pumpApp(tester, size: phone, location: AppRoutes.categories);
    await tester.tap(find.bySemanticsLabel('New category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Fitness');
    await tester.tap(find.bySemanticsLabel('Icon fitness'));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _capture(tester, key, '18_new_category');

    await tester.tap(find.bySemanticsLabel(RegExp('^Color, #')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Hex'), '#CCE0457B');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _capture(tester, key, '20_color_picker');

    key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.addTransaction(TransactionType.expense),
    );
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Food & Drinks, ')));
    await tester.pumpAndSettle();
    await _capture(tester, key, '21_subcategory_picker');

    key = await _pumpApp(
      tester,
      size: phone,
      settings: {'app_lock': 'true'},
      settle: false,
    );
    await _capture(tester, key, '19_locked');
  });

  _screenshot('edit and search', (tester) async {
    var key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.editTransaction('e1'),
    );
    await _capture(tester, key, '14_edit_expense');

    key = await _pumpApp(tester, size: phone, location: AppRoutes.search);
    await tester.enterText(find.byType(TextField), 'groceries');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _capture(tester, key, '15_search');
  });

  _screenshot('planning', (tester) async {
    const tall = Size(390, 1300);
    for (final section in PlanningSection.values) {
      final key = await _pumpApp(
        tester,
        size: tall,
        location: AppRoutes.planSection(section),
      );
      await _capture(tester, key, '07_plan_${section.name}');
    }
  });

  _screenshot('report', (tester) async {
    final key = await _pumpApp(
      tester,
      size: const Size(390, 2700),
      location: AppRoutes.report(DateTime.now()),
    );
    await _capture(tester, key, '13_report');
  });

  _screenshot('profile', (tester) async {
    var key = await _pumpApp(
      tester,
      size: const Size(390, 1500),
      location: AppRoutes.profile,
    );
    await _capture(tester, key, '08_profile');

    key = await _pumpApp(tester, size: phone, location: AppRoutes.profile);
    await tester.scrollUntilVisible(
      find.text('Export data'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export data'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '16_export');

    final wallets = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.wallets,
    );
    await _capture(tester, wallets, '09_wallets');
  });

  _screenshot('cloud sync', (tester) async {
    final cloud = FakeCloud();
    final device = Device(
      cloud,
      DateTime.now,
      seed: demoLedger(DateTime.now()),
    );
    CloudServices services(CloudUser? user) => CloudServices(
      auth: FakeCloudAuth(user: user),
      engine: device.engine,
      store: cloud,
    );
    Future<void> toSection(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.text('Export data'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    var key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.profile,
      subscriptions: FakeSubscriptions(pro: true),
      cloud: services(const CloudUser(id: 'demo', email: 'ayesha@example.com')),
    );
    await toSection(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 160));
    await tester.pumpAndSettle();
    await _capture(tester, key, '22_cloud_sync');

    key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.profile,
      subscriptions: FakeSubscriptions(pro: true),
      cloud: services(null),
    );
    await toSection(tester);
    await tester.tap(find.text('Turn on cloud sync'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '23_sign_in');
  });

  _screenshot('toast', (tester) async {
    final key = await _pumpApp(tester, size: phone);
    AppToast.show(tester.element(find.text('Dashboard')), 'Expense saved');
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await _capture(tester, key, '25_toast');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  _screenshot('analytics question', (tester) async {
    final key = await _pumpApp(
      tester,
      size: phone,
      settings: const {SettingsKeys.analytics: ''},
    );
    await _capture(tester, key, '24_analytics_question');
  });

  _screenshot('dark and empty', (tester) async {
    final key = await _pumpApp(
      tester,
      size: phone,
      settings: const {SettingsKeys.themeMode: 'dark'},
    );
    await _capture(tester, key, '10_home_dark');

    final empty = await _pumpApp(tester, size: phone, demoData: false);
    await _capture(tester, empty, '11_home_new_user');
  });

  _screenshot('tablet', (tester) async {
    final key = await _pumpApp(tester, size: const Size(1194, 834));
    await _capture(tester, key, '12_tablet_home');
  });

  _screenshot('more add screens', (tester) async {
    var key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.addTransaction(TransactionType.income),
    );
    await _capture(tester, key, '30_add_income');
    key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.addTransaction(TransactionType.transfer),
    );
    await _capture(tester, key, '31_add_transfer');
    key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.createBudget(DateTime.now()),
    );
    await _capture(tester, key, '32_create_budget');
    key = await _pumpApp(tester, size: phone, location: AppRoutes.currency);
    await _capture(tester, key, '33_currency');
    key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.pro,
      subscriptions: FakeSubscriptions(),
    );
    await _capture(tester, key, '34_pro_paywall');
    key = await _pumpApp(tester, size: phone, location: ImportPage.route);
    await _capture(tester, key, '35_import');
  });

  _screenshot('auto tracking', (tester) async {
    var key = await _pumpApp(
      tester,
      size: phone,
      location: AppRoutes.autoTrack,
      settings: {'autotrack_links': '{"com.meezanbank.app":"bank"}'},
    );
    await _capture(tester, key, '36_autotrack');
    await tester.tap(find.text('Link a bank app'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '37_second_bank_needs_pro');

    final now = DateTime.now();
    FakeAutoTrackPlatform withPayments() =>
        FakeAutoTrackPlatform(apps: _bankApps)
          ..pending.addAll([
            CapturedNotification(
              key: 'k1',
              packageName: 'com.meezanbank.app',
              appName: 'Meezan Bank',
              title: 'Debit alert',
              text: 'PKR 2,350.00 debited from your account at Zorblax Store',
              postedAt: now,
            ),
            CapturedNotification(
              key: 'k2',
              packageName: 'com.meezanbank.app',
              appName: 'Meezan Bank',
              title: 'Credit alert',
              text: 'PKR 15,000.00 credited to your account from Hamza Traders',
              postedAt: now,
            ),
          ]);
    key = await _pumpApp(
      tester,
      size: phone,
      autoTrack: withPayments(),
      settings: {'autotrack_links': '{"com.meezanbank.app":"bank"}'},
    );
    await _capture(tester, key, '38_home_auto_banner');
    key = await _pumpApp(
      tester,
      size: phone,
      location: AutoTrackPage.reviewRoute,
      autoTrack: withPayments(),
      settings: {'autotrack_links': '{"com.meezanbank.app":"bank"}'},
    );
    await _capture(tester, key, '39_auto_review');
  });

  _screenshot('success and rate', (tester) async {
    final key = await _pumpApp(tester, size: phone);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    for (final kind in SuccessKind.values) {
      unawaited(showSuccess(nav, kind: kind, name: 'New laptop'));
      await tester.pumpAndSettle();
      await _capture(tester, key, '40_success_${kind.name}');
      nav.pop();
      await tester.pumpAndSettle();
    }
    unawaited(showRateSheet(tester.element(find.text('Dashboard'))));
    await tester.pumpAndSettle();
    await _capture(tester, key, '41_rate_sheet');
  });

  _screenshot('friends', (tester) async {
    var key = await _pumpApp(
      tester,
      size: phone,
      location: FriendsPage.route,
      cloud: CloudServices(
        auth: FakeCloudAuth(),
        social: FakeSocialServer().as('x'),
      ),
    );
    await _capture(tester, key, '50_friends_signed_out');

    key = await _pumpApp(
      tester,
      size: phone,
      location: FriendsPage.route,
      cloud: CloudServices(
        auth: FakeCloudAuth(
          user: const CloudUser(id: 'new', email: 'new@example.com'),
        ),
        social: FakeSocialServer().as('new'),
      ),
    );
    await _capture(tester, key, '51_friends_set_up_profile');

    final cloud = await _socialDemo();
    key = await _pumpApp(
      tester,
      size: const Size(390, 2000),
      location: FriendsPage.route,
      cloud: cloud,
    );
    await _loadPictures(tester);
    await _capture(tester, key, '52_friends');

    key = await _pumpApp(
      tester,
      size: phone,
      location: FriendsPage.route,
      cloud: cloud,
    );
    await tester.scrollUntilVisible(
      find.text('Last online and picture'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Last online and picture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selected friends'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '53_privacy');
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();

    key = await _pumpApp(
      tester,
      size: phone,
      location: FriendsPage.route,
      cloud: cloud,
    );
    await tester.tap(find.text('Split a bill'));
    await tester.pumpAndSettle();
    await _capture(tester, key, '54_split_bill');

    key = await _pumpApp(
      tester,
      size: const Size(390, 1100),
      location: BillPage.routeFor(_wheelBill),
      cloud: cloud,
    );
    await _loadPictures(tester);
    await _capture(tester, key, '55_wheel_ready');
    await tester.tap(find.text('Spin the wheel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));
    await _capture(tester, key, '56_wheel_spinning');
    await tester.pump(const Duration(milliseconds: 4000));
    await tester.pump(const Duration(milliseconds: 600));
    await _loadPictures(tester);
    await _capture(tester, key, '57_wheel_chosen');
    await tester.pumpAndSettle();
  });
}
