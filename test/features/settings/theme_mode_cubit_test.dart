import 'package:bloc_test/bloc_test.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

void main() {
  test('starts by following the system', () {
    expect(ThemeModeCubit().state, ThemeMode.system);
  });

  blocTest<ThemeModeCubit, ThemeMode>(
    'emits the selected mode',
    build: ThemeModeCubit.new,
    act: (cubit) => cubit
      ..select(ThemeMode.dark)
      ..select(ThemeMode.light),
    expect: () => [ThemeMode.dark, ThemeMode.light],
  );

  blocTest<ThemeModeCubit, ThemeMode>(
    'does not emit when the mode is unchanged',
    build: ThemeModeCubit.new,
    act: (cubit) => cubit.select(ThemeMode.system),
    expect: () => <ThemeMode>[],
  );
}
