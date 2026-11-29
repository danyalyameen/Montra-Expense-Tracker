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
    this.compact = false,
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

  /// A small pill for actions inside a card (Skip, Mark paid), so the card's
  /// content stays the focus. Full-size buttons are for screens and sheets.
  final bool compact;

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
    final styles = context.textStyles;
    final textStyle = compact
        ? styles.subheadline.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
          )
        : styles.headline.copyWith(color: foreground);

    return PressableScale(
      onPressed: loading ? null : onPressed,
      semanticLabel: label,
      child: Container(
        width: expanded ? double.infinity : null,
        // 40 keeps a comfortable touch target while looking small.
        constraints: BoxConstraints(minHeight: compact ? 40 : 54),
        padding: compact
            ? const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              )
            : const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.md,
              ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          boxShadow: variant == AppButtonVariant.filled && !compact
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
              Icon(icon, size: compact ? 16 : 20, color: foreground),
              SizedBox(width: compact ? AppSpacing.xs + 2 : AppSpacing.sm),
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
