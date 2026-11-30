import 'dart:async';

import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/engagement/presentation/engagement.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Profile → Rate Tilly: a few ideas for what to write, then the Play Store
/// page. It asks no question and never suggests a rating, as Google Play
/// requires; the review is the user's own.
Future<void> showRateSheet(BuildContext context) {
  final engagement = context.read<Engagement>();
  return showGlassSheet<void>(
    context,
    title: 'Rate ${Brand.appName}',
    builder: (sheetContext) {
      final styles = sheetContext.textStyles;
      final colors = sheetContext.colors;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reviews help other people find ${Brand.appName}, and tell us '
            'what to improve. A few lines are plenty. If you are not sure '
            'what to say, you could mention:',
            style: styles.subheadline,
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final idea in const [
            'What you use it for (a budget, saving for something, tracking '
                'a bank account)',
            'The feature you use most',
            'Something that changed for you, if anything did',
            'What you would like to be better',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(AppIcons.edit, size: 16, color: colors.accent),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(idea, style: styles.callout)),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Open Google Play',
            expanded: true,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              unawaited(engagement.openStoreToRate());
            },
          ),
        ],
      );
    },
  );
}
