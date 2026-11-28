import 'dart:async';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

/// The user's appearance choice (system, light or dark), remembered across
/// launches.
class ThemeModeCubit extends Cubit<ThemeMode> {
  ThemeModeCubit([SettingsStore? settings])
    : _settings = settings ?? InMemorySettingsStore(),
      super(_restore(settings));

  final SettingsStore _settings;

  static ThemeMode _restore(SettingsStore? settings) {
    final saved = settings?.read(SettingsKeys.themeMode);
    return ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
  }

  void select(ThemeMode mode) {
    if (mode == state) return;
    emit(mode);
    unawaited(_settings.write(SettingsKeys.themeMode, mode.name));
  }
}
