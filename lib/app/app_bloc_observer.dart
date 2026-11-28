import 'package:bloc/bloc.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';

/// Forwards any uncaught Bloc/Cubit error to the error reporter, so state
/// management bugs show up in error tracking instead of failing silently.
class AppBlocObserver extends BlocObserver {
  const AppBlocObserver(this._reporter);

  final ErrorReporter _reporter;

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    _reporter.recordError(error, stackTrace, reason: 'Unhandled bloc error');
    super.onError(bloc, error, stackTrace);
  }
}
