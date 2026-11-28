import 'package:expense_tracker/core/design_system/tokens/app_colors.dart';
import 'package:flutter/widgets.dart';

/// Type scale modelled on Apple's text styles, set in Inter.
///
/// Sizes are logical pixels and scale with the user's accessibility text
/// size; layouts must not assume fixed text heights.
@immutable
final class AppTypography {
  const AppTypography({
    required this.largeTitle,
    required this.title1,
    required this.title2,
    required this.title3,
    required this.headline,
    required this.body,
    required this.callout,
    required this.subheadline,
    required this.footnote,
    required this.caption,
    required this.amountLarge,
    required this.amount,
  });

  factory AppTypography.from(AppColors colors) {
    TextStyle style(
      double size,
      double height,
      FontWeight weight, {
      double letterSpacing = 0,
      Color? color,
    }) => TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      color: color ?? colors.label,
    );

    const tabular = [FontFeature.tabularFigures()];

    return AppTypography(
      largeTitle: style(34, 41, FontWeight.w700, letterSpacing: -0.6),
      title1: style(28, 34, FontWeight.w700, letterSpacing: -0.5),
      title2: style(22, 28, FontWeight.w700, letterSpacing: -0.3),
      title3: style(20, 25, FontWeight.w600, letterSpacing: -0.2),
      headline: style(17, 22, FontWeight.w600, letterSpacing: -0.2),
      body: style(17, 22, FontWeight.w400, letterSpacing: -0.2),
      callout: style(16, 21, FontWeight.w400, letterSpacing: -0.1),
      subheadline: style(15, 20, FontWeight.w400, color: colors.labelSecondary),
      footnote: style(13, 18, FontWeight.w400, color: colors.labelSecondary),
      caption: style(12, 16, FontWeight.w500, color: colors.labelSecondary),
      amountLarge: style(
        40,
        46,
        FontWeight.w700,
        letterSpacing: -1,
      ).copyWith(fontFeatures: tabular),
      amount: style(
        17,
        22,
        FontWeight.w600,
        letterSpacing: -0.2,
      ).copyWith(fontFeatures: tabular),
    );
  }

  static const String fontFamily = 'Inter';

  final TextStyle largeTitle;
  final TextStyle title1;
  final TextStyle title2;
  final TextStyle title3;
  final TextStyle headline;
  final TextStyle body;
  final TextStyle callout;
  final TextStyle subheadline;
  final TextStyle footnote;
  final TextStyle caption;

  /// Big balance figures. Tabular digits keep numbers from jumping around
  /// as they change.
  final TextStyle amountLarge;

  /// Amounts in lists.
  final TextStyle amount;
}
