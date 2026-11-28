import 'dart:async';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// One-tap privacy mode: when on, every amount in the app is masked, so the
/// app can be opened in public without showing balances. Remembered across
/// launches.
class PrivacyModeCubit extends Cubit<bool> {
  PrivacyModeCubit([SettingsStore? settings])
    : _settings = settings ?? InMemorySettingsStore(),
      super(settings?.read(SettingsKeys.privacyMode) == 'true');

  final SettingsStore _settings;

  void toggle() => set(hidden: !state);

  void set({required bool hidden}) {
    if (hidden == state) return;
    emit(hidden);
    unawaited(_settings.write(SettingsKeys.privacyMode, '$hidden'));
  }
}
