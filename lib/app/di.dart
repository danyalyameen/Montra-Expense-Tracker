import 'dart:async';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';
import 'package:expense_tracker/core/observability/posthog_analytics.dart';
import 'package:expense_tracker/core/observability/sentry_error_reporter.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/autotrack/data/gemini_categorizer.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_settings_store.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/pro/data/revenuecat_subscriptions.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/push/data/firebase_push.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/social/data/supabase_social.dart';
import 'package:expense_tracker/features/sync/data/drift_change_log.dart';
import 'package:expense_tracker/features/sync/data/supabase_cloud.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:expense_tracker/features/sync/domain/receipt_sync.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service locator for app-wide singletons (config, database, repositories,
/// SDK clients). Blocs and Cubits are not registered here; they are created
/// by `BlocProvider` in the widget tree so their lifetime follows the screen.
final GetIt getIt = GetIt.instance;

Future<void> configureDependencies(AppConfig config) async {
  // Everything the user records lives in one SQLite database on the device.
  final database = LedgerDatabase(driftDatabase(name: 'ledger'));
  final drift = DriftLedgerRepository(database);
  final settings = DriftSettingsStore(database);
  await Future.wait([drift.load(), settings.load()]);
  // Every change is noted in an outbox, so Pro can sync it later.
  final changeLog = DriftChangeLog(database);
  final ledger = TrackedLedgerRepository(drift, changeLog);

  // Error tracing and product analytics, only when their keys are set
  // (env/*.json). Without them nothing leaves the phone.
  ErrorReporter reporter = const DebugErrorReporter();
  if (config.sentryDsn.isNotEmpty) {
    await SentryErrorReporter.init(config);
    reporter = const SentryErrorReporter();
  }
  Analytics analytics = DebugAnalytics();
  if (config.posthogApiKey.isNotEmpty) {
    analytics = await PostHogAnalytics.init(
      config,
      enabled: settings.read(SettingsKeys.analytics) == 'true',
    );
  }

  // Started now so a reminder that launched the app is not missed. A
  // failure only means no reminders; it must never stop the app opening.
  final reminders = LocalNotificationScheduler();
  unawaited(
    reminders.init().catchError((Object error, StackTrace stackTrace) {
      reporter.recordError(error, stackTrace);
    }),
  );

  // Pro is sold through Google Play via RevenueCat, when its key is set.
  // The App Store needs its own key, added with the iOS launch.
  Subscriptions subscriptions = const UnavailableSubscriptions();
  if (config.revenueCatGoogleApiKey.isNotEmpty &&
      defaultTargetPlatform == TargetPlatform.android) {
    subscriptions = RevenueCatSubscriptions(config.revenueCatGoogleApiKey);
    unawaited(
      subscriptions.init().catchError((Object error, StackTrace stackTrace) {
        reporter.recordError(error, stackTrace, reason: 'RevenueCat init');
      }),
    );
  }

  // Cloud sync (Pro) when the Supabase project is configured.
  var cloud = const CloudServices.none();
  if (config.supabaseUrl.isNotEmpty && config.supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      // The publishable (anon) key: safe in the app, row level security
      // decides what each user can touch.
      publishableKey: config.supabaseAnonKey,
    );
    final client = Supabase.instance.client;
    final store = SupabaseCloudStore(client);
    cloud = CloudServices(
      auth: SupabaseCloudAuth(client),
      store: store,
      engine: SyncEngine(
        repository: ledger,
        log: changeLog,
        cloud: store,
        settings: settings,
      ),
      receipts: ReceiptSync(
        repository: ledger,
        cloud: R2ReceiptCloud(client),
        store: const DeviceReceiptStore(),
        settings: settings,
      ),
      localWrites: ledger.localWrites,
      ai: GeminiCategorizer(client),
      social: SupabaseSocial(client),
    );
  }

  // Friends' push notifications, when Firebase is set up for this build
  // and there is a server to send them. A slow start never holds the app.
  PushService push = const NoPush();
  if (cloud.social != null && config.hasPush) {
    push =
        await FirebasePush.init(config)
            .timeout(const Duration(seconds: 3), onTimeout: () => null) ??
        const NoPush();
  }

  getIt
    ..registerSingleton<AppConfig>(config)
    ..registerSingleton<CloudServices>(cloud)
    ..registerSingleton<Subscriptions>(subscriptions)
    ..registerSingleton<ErrorReporter>(reporter)
    ..registerSingleton<Analytics>(analytics)
    ..registerSingleton<RegionDetector>(const PlatformRegionDetector())
    ..registerSingleton<LedgerDatabase>(database)
    ..registerSingleton<LedgerRepository>(ledger)
    ..registerSingleton<SettingsStore>(settings)
    ..registerSingleton<ReminderScheduler>(reminders)
    ..registerSingleton<PushService>(push);
}
