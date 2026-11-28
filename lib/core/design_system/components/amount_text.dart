import 'package:expense_tracker/core/design_system/components/rolling_number_text.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// The one way to show money in the UI: locale-aware formatting, rolling
/// digits when the value changes, and masking when privacy mode is on.
///
/// Requires a [PrivacyModeCubit] above it (provided by the app root).
class AmountText extends StatelessWidget {
  const AmountText(
    this.money, {
    this.style,
    this.colorBySign = false,
    this.showPlusSign = false,
    super.key,
  });

  final Money money;
  final TextStyle? style;

  /// Green for positive amounts, red for negative ones.
  final bool colorBySign;

  /// Prefix positive amounts with "+", e.g. for income rows.
  final bool showPlusSign;

  static const String mask = '•••••';

  @override
  Widget build(BuildContext context) {
    final hidden = context.select<PrivacyModeCubit, bool>((c) => c.state);
    final colors = context.colors;
    var textStyle = style ?? context.textStyles.amount;
    if (colorBySign && !money.isZero) {
      textStyle = textStyle.copyWith(
        color: money.isNegative ? colors.expense : colors.income,
      );
    }

    if (hidden) {
      return Semantics(
        container: true,
        label: 'Amount hidden',
        excludeSemantics: true,
        child: Text(mask, style: textStyle),
      );
    }

    final formatted = money.format();
    final text = showPlusSign && money.isPositive ? '+$formatted' : formatted;
    return RollingNumberText(text, style: textStyle, value: money.minorUnits);
  }
}
