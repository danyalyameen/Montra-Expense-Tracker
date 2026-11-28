import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/design_system/components/feature_placeholder.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.read<AppConfig>();
    return PageScaffold(
      title: 'Settings',
      children: [
        Text('Appearance', style: context.textStyles.headline),
        const SizedBox(height: AppSpacing.sm),
        BlocBuilder<ThemeModeCubit, ThemeMode>(
          builder: (context, mode) => SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System')),
              ButtonSegment(value: ThemeMode.light, label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
            ],
            selected: {mode},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                context.read<ThemeModeCubit>().select(selection.single),
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        GroupedSection(
          header: 'Money',
          children: [
            BlocBuilder<CurrencyCubit, CurrencyState>(
              builder: (context, state) => GroupedRow(
                icon: AppIcons.currency,
                title: 'Currency',
                subtitle: currencySubtitle(state),
                trailing: Text(
                  state.currency.code,
                  style: context.textStyles.callout.copyWith(
                    color: context.colors.labelSecondary,
                  ),
                ),
                showChevron: true,
                onTap: () => context.push(AppRoutes.currency),
              ),
            ),
            BlocBuilder<PrivacyModeCubit, bool>(
              builder: (context, hidden) => GroupedRow(
                icon: hidden ? AppIcons.hideAmounts : AppIcons.showAmounts,
                title: 'Hide amounts',
                subtitle: 'Mask balances when using the app in public',
                trailing: Switch.adaptive(
                  value: hidden,
                  onChanged: (value) =>
                      context.read<PrivacyModeCubit>().set(hidden: value),
                ),
              ),
            ),
          ],
        ),
        if (!config.isProduction) ...[
          const SizedBox(height: AppSpacing.xxl),
          GroupedSection(
            header: 'Developer',
            children: [
              GroupedRow(
                icon: AppIcons.gallery,
                title: 'Component gallery',
                subtitle: 'Motion, loading states and celebration',
                showChevron: true,
                onTap: () => context.push(AppRoutes.componentGallery),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xxl),
        const FeaturePlaceholder(
          icon: AppIcons.pro,
          message:
              'Pro (cloud sync), app lock, export and account settings '
              'arrive in later phases.',
        ),
      ],
    );
  }

  @visibleForTesting
  static String currencySubtitle(CurrencyState state) => switch (state.source) {
    CurrencySource.detected => '${state.currency.name} · set for your region',
    CurrencySource.manual || CurrencySource.fallback => state.currency.name,
  };
}
