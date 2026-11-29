import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// "Smart categories with Gemini": off until the user agrees to what is
/// sent. Hidden in builds without the server.
class AiCategoriesRow extends StatelessWidget {
  const AiCategoriesRow({super.key});

  static Future<bool> askConsent(BuildContext context) async {
    final ok = await showGlassSheet<bool>(
      context,
      title: 'Smart categories',
      builder: (sheetContext) {
        final styles = sheetContext.textStyles;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'For places Tilly does not recognise, it can ask Google '
              'Gemini to choose the category.',
              textAlign: TextAlign.center,
              style: styles.subheadline,
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final line in const [
              'Only the shop or payer name is sent, for example '
                  '"Joe’s Diner", through Tilly’s server.',
              'Amounts, dates, balances and account details never leave '
                  'your phone.',
              'You can turn it off at any time.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      AppIcons.check,
                      size: 18,
                      color: sheetContext.colors.accent,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(line, style: styles.callout)),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'Allow',
              expanded: true,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'Not now',
              variant: AppButtonVariant.tonal,
              expanded: true,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
          ],
        );
      },
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AutoTrackCubit>().state;
    if (!state.aiAvailable) return const SizedBox.shrink();
    return GroupedSection(
      children: [
        GroupedRow(
          icon: AppIcons.gallery,
          title: 'Smart categories',
          subtitle:
              'Google Gemini picks categories for places Tilly '
              'does not know. Only names are sent.',
          trailing: Switch.adaptive(
            value: state.aiEnabled,
            onChanged: (on) async {
              final cubit = context.read<AutoTrackCubit>();
              if (on && !await askConsent(context)) return;
              unawaited(cubit.setAiEnabled(enabled: on));
            },
          ),
        ),
      ],
    );
  }
}
