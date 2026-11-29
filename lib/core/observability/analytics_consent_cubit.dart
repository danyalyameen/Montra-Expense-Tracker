import 'dart:async';

import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// The user's answer to "share anonymous usage?": `null` until they answer
/// (the app asks on first launch), then `true` or `false`, remembered.
/// Nothing is sent before they accept.
class AnalyticsConsentCubit extends Cubit<bool?> {
  AnalyticsConsentCubit({required this._analytics, required this._settings})
    : super(switch (_settings.read(SettingsKeys.analytics)) {
        'true' => true,
        'false' => false,
        _ => null,
      });

  final Analytics _analytics;
  final SettingsStore _settings;

  bool get asked => state != null;

  Future<void> answer({required bool accepted}) async {
    if (state == accepted) return;
    final firstAnswer = state == null;
    emit(accepted);
    unawaited(_settings.write(SettingsKeys.analytics, '$accepted'));
    await _analytics.setEnabled(enabled: accepted);
    // The launch before the answer was not counted.
    if (accepted && firstAnswer) {
      unawaited(_analytics.track(AnalyticsEvent.appOpened));
    }
  }
}
