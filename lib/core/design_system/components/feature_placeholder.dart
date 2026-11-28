import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/widgets.dart';

/// Temporary card for screens that are rebuilt in later phases.
class FeaturePlaceholder extends StatelessWidget {
  const FeaturePlaceholder({
    required this.icon,
    required this.message,
    super.key,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.backgroundElevated,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        border: Border.all(color: colors.separator),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Row(
          children: [
            Icon(icon, size: 28, color: colors.accent),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: Text(message, style: context.textStyles.callout)),
          ],
        ),
      ),
    );
  }
}
