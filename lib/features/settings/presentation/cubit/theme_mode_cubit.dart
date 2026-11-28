import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

/// Holds the user's appearance choice (system, light or dark).
///
/// In-memory for now; persisted to the local database in Phase 2.
class ThemeModeCubit extends Cubit<ThemeMode> {
  ThemeModeCubit() : super(ThemeMode.system);

  void select(ThemeMode mode) {
    if (mode != state) emit(mode);
  }
}
