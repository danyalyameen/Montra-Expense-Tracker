import 'dart:async';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';
import 'package:expense_tracker/core/observability/posthog_analytics.dart';
import 'package:expense_tracker/core/observability/sentry_error_reporter.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/data/drift/drift_settings_store.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/pro/data/revenuecat_subscriptions.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:get_it/get_it.dart';

/// Service locator for app-wide singletons (config, database, repositories,
/// SDK clients). Blocs and Cubits are not registered here; they are created
/// by `BlocProvider` in the widget tree so their lifetime follows the screen.
final GetIt getIt = GetIt.instance;

Future<void> configureDependencies(AppConfig config) async {
  // Everything the user records lives in one SQLite database on the device.
  final database = LedgerDatabase(driftDatabase(name: 'ledger'));
  final ledger = DriftLedgerRepository(database);
  final settings = DriftSettingsStore(database);
  await Future.wait([ledger.load(), settings.load()]);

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
      enabled: settings.read(SettingsKeys.analytics) != 'false',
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

  // Pro is sold through the store via RevenueCat, when its key is set.
  Subscriptions subscriptions = const UnavailableSubscriptions();
  if (config.revenueCatGoogleApiKey.isNotEmpty) {
    subscriptions = RevenueCatSubscriptions(config.revenueCatGoogleApiKey);
    unawaited(
      subscriptions.init().catchError((Object error, StackTrace stackTrace) {
        reporter.recordError(error, stackTrace, reason: 'RevenueCat init');
      }),
    );
  }

  getIt
    ..registerSingleton<AppConfig>(config)
    ..registerSingleton<Subscriptions>(subscriptions)
    ..registerSingleton<ErrorReporter>(reporter)
    ..registerSingleton<Analytics>(analytics)
    ..registerSingleton<RegionDetector>(const PlatformRegionDetector())
    ..registerSingleton<LedgerDatabase>(database)
    ..registerSingleton<LedgerRepository>(ledger)
    ..registerSingleton<SettingsStore>(settings)
    ..registerSingleton<ReminderScheduler>(reminders);
}
