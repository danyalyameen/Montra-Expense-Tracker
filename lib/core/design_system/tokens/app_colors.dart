import 'package:flutter/widgets.dart';

/// Semantic color tokens. Widgets use these names, never raw hex values, so
/// light/dark mode and future rebrands are a one-file change.
///
/// Light-mode accent and money colors are chosen for at least 4.5:1 contrast
/// on white for text. These are Phase 0 placeholders; the final palette is
/// set in Phase 1 with the glass design system.
@immutable
final class AppColors {
  const AppColors({
    required this.background,
    required this.backgroundElevated,
    required this.label,
    required this.labelSecondary,
    required this.labelTertiary,
    required this.separator,
    required this.accent,
    required this.onAccent,
    required this.income,
    required this.expense,
    required this.transfer,
    required this.warning,
    required this.glassTint,
    required this.glassBorder,
    required this.glassHighlight,
    required this.shadow,
    required this.ambientA,
    required this.ambientB,
    required this.ambientC,
  });

  /// Base canvas behind everything.
  final Color background;

  /// Opaque cards and sheets (also the fallback when glass is disabled).
  final Color backgroundElevated;

  final Color label;
  final Color labelSecondary;
  final Color labelTertiary;
  final Color separator;

  final Color accent;
  final Color onAccent;

  final Color income;
  final Color expense;
  final Color transfer;
  final Color warning;

  /// Translucent fill of glass surfaces.
  final Color glassTint;

  /// Hairline border that gives glass its edge.
  final Color glassBorder;

  /// Specular highlight along the top edge of glass.
  final Color glassHighlight;

  final Color shadow;

  /// Soft color glows painted behind everything, so glass surfaces have
  /// something to refract.
  final Color ambientA;
  final Color ambientB;
  final Color ambientC;

  static const light = AppColors(
    background: Color(0xFFF2F3F7),
    backgroundElevated: Color(0xFFFFFFFF),
    label: Color(0xFF0B0D12),
    labelSecondary: Color(0x993C3C43),
    labelTertiary: Color(0x4D3C3C43),
    separator: Color(0x1F3C3C43),
    accent: Color(0xFF0B8574),
    onAccent: Color(0xFFFFFFFF),
    income: Color(0xFF14804A),
    expense: Color(0xFFCE2C31),
    transfer: Color(0xFF2563EB),
    warning: Color(0xFFB45309),
    glassTint: Color(0xB3FFFFFF),
    glassBorder: Color(0x99FFFFFF),
    glassHighlight: Color(0xE6FFFFFF),
    shadow: Color(0x1A0B0D12),
    ambientA: Color(0x6634D3B5),
    ambientB: Color(0x55A78BFA),
    ambientC: Color(0x44FDBA74),
  );

  static const dark = AppColors(
    background: Color(0xFF07080B),
    backgroundElevated: Color(0xFF15171C),
    label: Color(0xFFF5F6F8),
    labelSecondary: Color(0x99EBEBF5),
    labelTertiary: Color(0x4DEBEBF5),
    separator: Color(0x29EBEBF5),
    accent: Color(0xFF3DD6BE),
    onAccent: Color(0xFF04211D),
    income: Color(0xFF3CD68A),
    expense: Color(0xFFFF6369),
    transfer: Color(0xFF6AA1FF),
    warning: Color(0xFFFFC14D),
    glassTint: Color(0x1FFFFFFF),
    glassBorder: Color(0x29FFFFFF),
    glassHighlight: Color(0x3DFFFFFF),
    shadow: Color(0x66000000),
    ambientA: Color(0x4D14B8A6),
    ambientB: Color(0x4D6366F1),
    ambientC: Color(0x26F97316),
  );
}
