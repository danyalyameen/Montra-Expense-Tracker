import 'dart:developer' as developer;

/// Reports errors to the crash/error tracking backend.
///
/// The debug implementation only logs. A Sentry-backed implementation is
/// registered in DI once the Sentry DSN is configured.
abstract interface class ErrorReporter {
  void recordError(
    Object error,
    StackTrace? stackTrace, {
    bool fatal = false,
    String? reason,
  });
}

final class DebugErrorReporter implements ErrorReporter {
  const DebugErrorReporter();

  @override
  void recordError(
    Object error,
    StackTrace? stackTrace, {
    bool fatal = false,
    String? reason,
  }) {
    developer.log(
      reason ?? (fatal ? 'Fatal error' : 'Error'),
      name: 'ErrorReporter',
      error: error,
      stackTrace: stackTrace,
      level: fatal ? 1200 : 1000,
    );
  }
}
