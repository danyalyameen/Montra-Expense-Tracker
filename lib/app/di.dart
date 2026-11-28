import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';
import 'package:expense_tracker/features/ledger/data/in_memory_ledger_repository.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:get_it/get_it.dart';

/// Service locator for app-wide singletons (config, database, repositories,
/// SDK clients). Blocs and Cubits are not registered here; they are created
/// by `BlocProvider` in the widget tree so their lifetime follows the screen.
final GetIt getIt = GetIt.instance;

Future<void> configureDependencies(AppConfig config) async {
  getIt
    ..registerSingleton<AppConfig>(config)
    // Swapped for Sentry / PostHog implementations once their keys are set.
    ..registerSingleton<ErrorReporter>(const DebugErrorReporter())
    ..registerSingleton<Analytics>(DebugAnalytics())
    ..registerSingleton<RegionDetector>(const PlatformRegionDetector())
    // In memory until the Drift (SQLite) repository lands in Phase 2.
    ..registerSingleton<LedgerRepository>(InMemoryLedgerRepository());
}
