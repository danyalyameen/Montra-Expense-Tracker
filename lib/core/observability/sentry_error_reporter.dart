import 'dart:async';

import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// [ErrorReporter] backed by Sentry, used when a DSN is configured.
///
/// Privacy: no personal data, no screenshots and no view hierarchy (both
/// could show balances), so only the error and its stack trace leave the
/// phone.
final class SentryErrorReporter implements ErrorReporter {
  const SentryErrorReporter();

  static Future<void> init(AppConfig config) => SentryFlutter.init((options) {
    options
      ..dsn = config.sentryDsn
      ..environment = config.environment.name
      ..sendDefaultPii = false
      ..attachScreenshot = false
      ..attachViewHierarchy = false
      ..tracesSampleRate = config.isProduction ? 0.1 : 1.0;
  });

  @override
  void recordError(
    Object error,
    StackTrace? stackTrace, {
    bool fatal = false,
    String? reason,
  }) {
    Sentry.captureException(
      error,
      stackTrace: stackTrace,
      withScope: (scope) {
        scope.level = fatal ? SentryLevel.fatal : SentryLevel.error;
        if (reason != null) unawaited(scope.setTag('reason', reason));
      },
    ).ignore();
  }
}
