import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/core/security/device_auth.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/core/sharing/file_sharer.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_platform.dart';
import 'package:expense_tracker/features/import/data/shared_files.dart';
import 'package:expense_tracker/features/ledger/data/default_categories.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/reminders/domain/reminder_plan.dart';
import 'package:expense_tracker/features/scan/domain/qr_payment.dart';
import 'package:expense_tracker/features/scan/presentation/qr_scanner.dart';
import 'package:expense_tracker/features/social/data/avatar_cache.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Region detector that returns a fixed country.
class FakeRegionDetector implements RegionDetector {
  FakeRegionDetector(this.countryCode);

  final String? countryCode;

  @override
  Future<String?> detectCountryCode() async => countryCode;
}

/// A small realistic ledger in [currency] for widget tests.
LedgerSnapshot sampleLedger({Currency currency = Currency.usd, DateTime? now}) {
  final today = now ?? DateTime.now();
  Money m(int major) => Money(major * currency.minorUnitsPerMajor, currency);
  return LedgerSnapshot(
    categories: defaultCategories,
    wallets: [
      Wallet(
        id: 'cash',
        name: 'Cash',
        type: WalletType.cash,
        openingBalance: m(100),
      ),
      Wallet(
        id: 'bank',
        name: 'Bank',
        type: WalletType.bank,
        openingBalance: m(1000),
      ),
    ],
    transactions: [
      LedgerTransaction(
        id: 't-salary',
        type: TransactionType.income,
        amount: m(3000),
        walletId: 'bank',
        categoryId: 'salary',
        note: 'Monthly salary',
        occurredAt: DateTime(today.year, today.month, 1, 9),
      ),
      LedgerTransaction(
        id: 't-food',
        type: TransactionType.expense,
        amount: m(45),
        walletId: 'cash',
        categoryId: 'food',
        note: 'Groceries',
        occurredAt: today.subtract(const Duration(minutes: 5)),
      ),
    ],
  );
}

extension PumpApp on WidgetTester {
  /// Pumps the whole app at [size] logical pixels and returns its ledger.
  Future<InMemoryLedgerRepository> pumpApp({
    Size size = const Size(390, 844),
    String? country = 'US',
    String initialLocation = AppRoutes.home,
    AppConfig config = const AppConfig.local(),
    LedgerSnapshot? ledger,
    FileSharer fileSharer = const FakeFileSharer(),
    ReminderScheduler? reminderScheduler,
    SettingsStore? settings,
    DeviceAuth deviceAuth = const FakeDeviceAuth(),
    ReceiptStore? receipts,
    Analytics analytics = const NoAnalytics(),
    Subscriptions? subscriptions,
    CloudServices cloud = const CloudServices.none(),
    AutoTrackPlatform autoTrack = const UnsupportedAutoTrack(),
    SharedFiles sharedFiles = const NoSharedFiles(),
    QrScanner qrScanner = const FakeQrScanner(null),
    PushService push = const NoPush(),

    /// Shows the first-launch analytics question; otherwise it counts as
    /// already answered (Deny) so it does not cover the screen under test.
    bool askAnalytics = false,

    /// Pages with endless animations (skeleton shimmer) never settle; pass
    /// `false` and pump frames manually instead.
    bool settle = true,
  }) async {
    view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(view.reset);
    final repository = InMemoryLedgerRepository(seed: ledger);
    final store = settings ?? InMemorySettingsStore();
    if (!askAnalytics && store.read(SettingsKeys.analytics) == null) {
      await store.write(SettingsKeys.analytics, 'false');
    }
    await pumpWidget(
      App(
        config: config,
        regionDetector: FakeRegionDetector(country),
        ledgerRepository: repository,
        settings: store,
        initialLocation: initialLocation,
        fileSharer: fileSharer,
        reminderScheduler: reminderScheduler ?? FakeReminderScheduler(),
        deviceAuth: deviceAuth,
        receipts: receipts ?? FakeReceiptStore(),
        analytics: analytics,
        subscriptions: subscriptions ?? FakeSubscriptions(),
        cloud: cloud,
        autoTrack: autoTrack,
        sharedFiles: sharedFiles,
        qrScanner: qrScanner,
        avatarCache: AvatarCache.none(),
        push: push,
      ),
    );
    if (settle) {
      await pumpAndSettle();
    } else {
      await pump();
      await pump(const Duration(milliseconds: 600));
    }
    return repository;
  }

  /// Pumps a single widget with the app theme and the providers that design
  /// system components need.
  Future<void> pumpComponent(
    Widget child, {
    PrivacyModeCubit? privacy,
    bool reduceMotion = false,
  }) async {
    await pumpWidget(
      BlocProvider<PrivacyModeCubit>(
        create: (_) => privacy ?? PrivacyModeCubit(),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: AppTheme(
              data: AppThemeData.light,
              child: Scaffold(body: Center(child: child)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Records what would have gone to the share sheet.
class FakeFileSharer implements FileSharer {
  const FakeFileSharer([this.shared, this.picked]);

  /// What the user "picks" when the app opens a file.
  final String? picked;

  @override
  Future<String?> pickText({required List<String> extensions}) async => picked;

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    required List<String> extensions,
  }) async {
    final text = picked;
    if (text == null) return null;
    return (
      name: 'statement.csv',
      bytes: Uint8List.fromList(utf8.encode(text)),
    );
  }

  /// Receives each shared file; `null` ignores them.
  final List<({String fileName, String content, String mimeType})>? shared;

  @override
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    Rect? origin,
  }) async {
    shared?.add((fileName: fileName, content: content, mimeType: mimeType));
  }
}

/// Keeps "scheduled" reminders in a list instead of the OS.
class FakeReminderScheduler implements ReminderScheduler {
  FakeReminderScheduler({this.grant = true});

  /// Whether the user allows notifications when asked.
  bool grant;
  int permissionRequests = 0;
  List<PlannedReminder> scheduled = const [];
  // ignore: close_sinks, lives as long as the test.
  final StreamController<String> tapController = StreamController.broadcast();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grant;
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    scheduled = reminders;
  }

  DateTime? dailyReviewAt;
  String dailyReviewBody = '';

  @override
  Future<void> scheduleDailyReview(DateTime? at, {String body = ''}) async {
    dailyReviewAt = at;
    dailyReviewBody = body;
  }

  @override
  Stream<String> get taps => tapController.stream;
}

/// A phone lock that passes or fails as told.
class FakeDeviceAuth implements DeviceAuth {
  const FakeDeviceAuth({this.available = true, this.passes = true});

  final bool available;
  final bool passes;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async => passes;
}

/// Receipts kept in memory: picking returns [nextPick].
class FakeReceiptStore implements ReceiptStore {
  FakeReceiptStore({this.nextPick = '/tmp/picked.jpg'});

  String? nextPick;
  final List<String> kept = [];
  final List<String> removed = [];

  @override
  Future<String> saveTemp(Uint8List jpeg) async => '/tmp/rendered.jpg';

  @override
  Future<String?> pick(ReceiptSource source) async => nextPick;

  @override
  Future<String> keep(String tempPath, String id) async {
    final path = '/receipts/$id-${kept.length}.jpg';
    kept.add(path);
    return path;
  }

  @override
  Future<void> remove(String path) async => removed.add(path);
}

/// Keeps every analytics call for assertions.
class RecordingAnalytics implements Analytics {
  final List<(AnalyticsEvent, Map<String, Object>)> events = [];
  final List<String> screens = [];
  bool enabled = true;

  Iterable<AnalyticsEvent> get names => events.map((e) => e.$1);

  @override
  Future<void> track(
    AnalyticsEvent event, {
    Map<String, Object> properties = const {},
  }) async => events.add((event, properties));

  @override
  Future<void> screen(String name) async => screens.add(name);

  @override
  Future<void> setEnabled({required bool enabled}) async =>
      this.enabled = enabled;
}

/// A store that sells $4.99 / $49.99 and does what [nextOutcome] says.
class FakeSubscriptions implements Subscriptions {
  FakeSubscriptions({
    this.pro = false,
    this.nextOutcome = const PurchaseSucceeded(),
    this.restorable = false,
    this.offersList = const [
      ProOffer(
        plan: ProPlan.monthly,
        price: r'$4.99',
        priceAmount: 4.99,
        currencyCode: 'USD',
      ),
      ProOffer(
        plan: ProPlan.yearly,
        price: r'$49.99',
        priceAmount: 49.99,
        currencyCode: 'USD',
      ),
    ],
  });

  bool pro;
  PurchaseOutcome nextOutcome;
  bool restorable;
  final List<ProOffer> offersList;
  int purchases = 0;
  Completer<void>? holdPurchase;
  final List<String> loggedIn = [];
  // ignore: close_sinks, lives as long as the test.
  final StreamController<bool> changes = StreamController.broadcast();

  @override
  bool get isPro => pro;

  @override
  Stream<bool> get proChanges => changes.stream;

  @override
  Future<void> init() async {}

  @override
  Future<List<ProOffer>> offers() async => offersList;

  @override
  Future<PurchaseOutcome> buy(ProPlan plan) async {
    purchases++;
    await holdPurchase?.future;
    if (nextOutcome is PurchaseSucceeded) pro = true;
    return nextOutcome;
  }

  @override
  Future<bool> restore() async {
    if (restorable) pro = true;
    return pro;
  }

  /// Set to make logIn fail (offline).
  Object? logInError;

  @override
  Future<void> logIn(String userId) async {
    if (logInError case final error?) throw error;
    loggedIn.add(userId);
  }

  @override
  Future<void> logOut() async {}

  @override
  Future<Uri?> manageUrl() async => null;
}

/// "Scans" [raw] (null: the user closed the scanner).
class FakeQrScanner implements QrScanner {
  const FakeQrScanner(this.raw);
  final String? raw;

  @override
  Future<ScanResult?> scan(
    BuildContext context, {
    required String hint,
  }) async => raw == null ? null : QrPayment.parse(raw!);
}
