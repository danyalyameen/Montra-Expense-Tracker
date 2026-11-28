import 'package:expense_tracker/core/design_system/components/feature_placeholder.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/theme_mode_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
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
        const FeaturePlaceholder(
          icon: AppIcons.pro,
          message:
              'Pro (cloud sync), currency, security lock, export and account '
              'settings arrive in later phases.',
        ),
      ],
    );
  }
}
