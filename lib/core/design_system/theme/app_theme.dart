import 'package:expense_tracker/core/design_system/tokens/app_colors.dart';
import 'package:expense_tracker/core/design_system/tokens/app_typography.dart';
import 'package:flutter/widgets.dart';

/// The app's own design tokens for one brightness.
///
/// The design system reads from [AppTheme] rather than Material's `Theme`, so
/// the glass UI does not depend on Material styling and works the same with
/// any third-party package.
@immutable
final class AppThemeData {
  AppThemeData._(this.brightness, this.colors)
    : typography = AppTypography.from(colors);

  final Brightness brightness;
  final AppColors colors;
  final AppTypography typography;

  bool get isDark => brightness == Brightness.dark;

  static final light = AppThemeData._(Brightness.light, AppColors.light);
  static final dark = AppThemeData._(Brightness.dark, AppColors.dark);

  static AppThemeData forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

class AppTheme extends InheritedWidget {
  const AppTheme({required this.data, required super.child, super.key});

  final AppThemeData data;

  static AppThemeData of(BuildContext context) {
    final theme = context.dependOnInheritedWidgetOfExactType<AppTheme>();
    assert(theme != null, 'No AppTheme found above this widget.');
    return theme!.data;
  }

  @override
  bool updateShouldNotify(AppTheme oldWidget) => data != oldWidget.data;
}

extension AppThemeContext on BuildContext {
  AppThemeData get appTheme => AppTheme.of(this);
  AppColors get colors => AppTheme.of(this).colors;
  AppTypography get textStyles => AppTheme.of(this).typography;
}
