import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Round glass button holding a single icon.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
    this.size = 44,
    this.color,
    this.tint,
    this.blur = false,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final double size;
  final Color? color;
  final Color? tint;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      pressedScale: 0.92,
      child: SizedBox.square(
        dimension: size,
        child: GlassSurface(
          borderRadius: BorderRadius.circular(size / 2),
          blur: blur,
          tint: tint,
          child: Center(
            child: Icon(
              icon,
              size: size * 0.46,
              color: color ?? context.colors.label,
            ),
          ),
        ),
      ),
    );
  }
}

/// "‹ November 2026 ›" with buttons for the previous and next month.
/// Future months are not reachable.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    required this.month,
    required this.onChanged,
    this.now,
    super.key,
  });

  final DateTime month;
  final ValueChanged<DateTime> onChanged;

  /// Injectable clock for tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final current = now ?? DateTime.now();
    final isCurrentMonth =
        month.year == current.year && month.month == current.month;
    final label = DateFormat.yMMMM().format(month);
    return Row(
      children: [
        GlassIconButton(
          icon: AppIcons.back,
          semanticLabel: 'Previous month',
          size: 40,
          onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
        ),
        Expanded(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: context.textStyles.headline,
          ),
        ),
        GlassIconButton(
          icon: AppIcons.forward,
          semanticLabel: 'Next month',
          size: 40,
          onPressed: isCurrentMonth
              ? null
              : () => onChanged(DateTime(month.year, month.month + 1)),
        ),
      ],
    );
  }
}

/// Title for a section, with an optional trailing action like "See All".
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: context.textStyles.title3),
          ),
        ),
        if (actionLabel != null)
          PressableScale(
            onPressed: onAction,
            semanticLabel: actionLabel,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs + 2,
              ),
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Text(
                actionLabel!,
                style: context.textStyles.footnote.copyWith(
                  color: colors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Friendly placeholder for an empty list, with an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.xxxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassSurface(
            borderRadius: BorderRadius.circular(40),
            child: SizedBox.square(
              dimension: 80,
              child: Icon(icon, size: 34, color: colors.accent),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(title, style: styles.headline, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xs),
          Text(message, style: styles.subheadline, textAlign: TextAlign.center),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.xl),
            action!,
          ],
        ],
      ),
    );
  }
}
