import 'dart:ui';

import 'package:bloc/bloc.dart';
import 'package:expense_tracker/app/app.dart';
import 'package:expense_tracker/app/app_bloc_observer.dart';
import 'package:expense_tracker/app/di.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/observability/error_reporter.dart';
import 'package:flutter/widgets.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  runApp(const App());
}
