import 'dart:async';

import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Whether anonymous usage analytics are on. On unless the user turns them
/// off in Profile; remembered across launches.
class AnalyticsConsentCubit extends Cubit<bool> {
  AnalyticsConsentCubit({required this._analytics, required this._settings})
    : super(_settings.read(SettingsKeys.analytics) != 'false');

  final Analytics _analytics;
  final SettingsStore _settings;

  void set({required bool enabled}) {
    if (enabled == state) return;
    emit(enabled);
    unawaited(_settings.write(SettingsKeys.analytics, '$enabled'));
    unawaited(_analytics.setEnabled(enabled: enabled));
  }
}
