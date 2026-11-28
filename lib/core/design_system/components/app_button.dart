import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/widgets.dart';

enum AppButtonVariant { filled, tonal }

/// Pill-shaped button with press-to-shrink feedback.
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.filled,
    this.expanded = false,
    this.loading = false,
    this.color,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;

  /// Fill the available width.
  final bool expanded;

  /// Shows "label…" and ignores taps, e.g. while saving.
  final bool loading;

  /// Overrides the accent color, e.g. red for an expense.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = color ?? colors.accent;
    final (background, foreground) = switch (variant) {
      AppButtonVariant.filled => (
        base,
        color == null ? colors.onAccent : const Color(0xFFFFFFFF),
      ),
      AppButtonVariant.tonal => (base.withValues(alpha: 0.12), base),
    };
    final textStyle = context.textStyles.headline.copyWith(color: foreground);

    return PressableScale(
      onPressed: loading ? null : onPressed,
      semanticLabel: label,
      child: Container(
        width: expanded ? double.infinity : null,
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          boxShadow: variant == AppButtonVariant.filled
              ? [
                  BoxShadow(
                    color: base.withValues(alpha: 0.3),
                    blurRadius: 18,
                    spreadRadius: -6,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: foreground),
              const SizedBox(width: AppSpacing.sm),
            ],
            Flexible(
              child: Text(
                loading ? '$label…' : label,
                style: textStyle,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
