import 'dart:ui';

import 'package:bloc/bloc.dart';
import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/app/app_bloc_observer.dart';
import 'package:expense_tracker/app/di.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_platform.dart';
import 'package:expense_tracker/features/engagement/data/store_review.dart';
import 'package:expense_tracker/features/import/data/shared_files.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:expense_tracker/features/reminders/data/reminder_scheduler.dart';
import 'package:expense_tracker/features/social/data/invite_links.dart';
import 'package:expense_tracker/features/sync/domain/cloud_services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Format numbers, dates and currencies the way the user's region does
  // (e.g. `en_PK`, `de_DE`). intl falls back to the language when it has no
  // data for the exact region.
  Intl.defaultLocale = Intl.canonicalizedLocale(
    PlatformDispatcher.instance.locale.toString(),
  );
  // Date names ("Monday", "November") for every locale intl knows.
  await initializeDateFormatting();

  await configureDependencies(AppConfig.fromEnvironment());
  final reporter = getIt<ErrorReporter>();

  // Errors thrown while building, laying out or painting widgets.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    reporter.recordError(
      details.exception,
      details.stack,
      reason: details.context?.toDescription(),
    );
  };

  // Uncaught async errors that escape the framework.
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    reporter.recordError(error, stackTrace, fatal: true);
    return true;
  };

  Bloc.observer = AppBlocObserver(reporter);

  runApp(
    App(
      showLogoIntro: true,
      config: getIt<AppConfig>(),
      regionDetector: getIt<RegionDetector>(),
      ledgerRepository: getIt<LedgerRepository>(),
      settings: getIt<SettingsStore>(),
      reminderScheduler: getIt<ReminderScheduler>(),
      analytics: getIt<Analytics>(),
      subscriptions: getIt<Subscriptions>(),
      cloud: getIt<CloudServices>(),
      push: getIt<PushService>(),
      autoTrack: MethodChannelAutoTrack(),
      sharedFiles: MethodChannelSharedFiles(),
      storeReview: const PlayStoreReview(),
      inviteLinks: MethodChannelInviteLinks(),
    ),
  );
}
