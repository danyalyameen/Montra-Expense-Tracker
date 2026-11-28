import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_typography.dart';
import 'package:material_ui/material_ui.dart';

/// Maps our tokens onto Material's ThemeData, so the few Material widgets we
/// still use (text fields, dialogs, pickers) match the design system.
ThemeData buildMaterialTheme(AppThemeData theme) {
  final colors = theme.colors;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colors.accent,
        brightness: theme.brightness,
      ).copyWith(
        primary: colors.accent,
        onPrimary: colors.onAccent,
        error: colors.expense,
        surface: colors.backgroundElevated,
        onSurface: colors.label,
        outlineVariant: colors.separator,
      );

  return ThemeData(
    brightness: theme.brightness,
    colorScheme: scheme,
    fontFamily: AppTypography.fontFamily,
    scaffoldBackgroundColor: colors.background,
    dividerColor: colors.separator,
    // No Material ink ripples: the glass UI uses its own press feedback.
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.backgroundElevated,
      indicatorColor: colors.accent.withValues(alpha: 0.14),
      labelTextStyle: WidgetStatePropertyAll(theme.typography.caption),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colors.backgroundElevated,
      indicatorColor: colors.accent.withValues(alpha: 0.14),
      selectedLabelTextStyle: theme.typography.caption.copyWith(
        color: colors.label,
      ),
      unselectedLabelTextStyle: theme.typography.caption,
    ),
  );
}
