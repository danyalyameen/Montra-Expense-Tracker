import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/skeleton.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Developer-only showcase of the design system's motion and feedback
/// components. Hidden in production builds.
class ComponentGalleryPage extends StatefulWidget {
  const ComponentGalleryPage({this.initiallyLoading = true, super.key});

  final bool initiallyLoading;

  @override
  State<ComponentGalleryPage> createState() => _ComponentGalleryPageState();
}

class _ComponentGalleryPageState extends State<ComponentGalleryPage> {
  /// Balance in hundredths of the major unit (248,050 = 2,480.50).
  int _balanceHundredths = 248050;
  late bool _loading = widget.initiallyLoading;

  static const List<(String, String)> formatSamples = [
    ('USD', 'en_US'),
    ('PKR', 'en_PK'),
    ('INR', 'en_IN'),
    ('EUR', 'de_DE'),
    ('EUR', 'en_IE'),
    ('GBP', 'en_GB'),
    ('JPY', 'ja_JP'),
    ('KWD', 'ar_KW'),
    ('AED', 'en_AE'),
    ('CHF', 'de_CH'),
  ];

  /// Converts hundredths of a major unit into [currency]'s minor units.
  static Money _money(int hundredths, Currency currency) =>
      Money(hundredths * currency.minorUnitsPerMajor ~/ 100, currency);

  @override
  Widget build(BuildContext context) {
    final currency = context.select<CurrencyCubit, Currency>(
      (cubit) => cubit.state.currency,
    );
    final styles = context.textStyles;
    final colors = context.colors;

    Widget section(String title, List<Widget> children) => ResponsiveContent(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: styles.title3),
            const SizedBox(height: AppSpacing.md),
            ...children,
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Component gallery'),
        backgroundColor: colors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.huge),
        children: [
          section('Rolling numbers', [
            Text(
              'Digits roll up when the balance grows and down when it '
              'shrinks.',
              style: styles.subheadline,
            ),
            const SizedBox(height: AppSpacing.lg),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AmountText(
                _money(_balanceHundredths, currency),
                style: styles.amountLarge,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                AppButton(
                  label: 'Add 12.50',
                  icon: AppIcons.add,
                  variant: AppButtonVariant.tonal,
                  onPressed: () => setState(() => _balanceHundredths += 1250),
                ),
                AppButton(
                  label: 'Spend 7.25',
                  icon: AppIcons.subtract,
                  variant: AppButtonVariant.tonal,
                  onPressed: () => setState(() => _balanceHundredths -= 725),
                ),
              ],
            ),
          ]),
          section('Skeleton loading', [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _loading
                  ? const Skeleton(
                      key: ValueKey('loading'),
                      child: Column(
                        children: [
                          SkeletonListTile(),
                          SkeletonListTile(),
                          SkeletonListTile(),
                        ],
                      ),
                    )
                  : GroupedSection(
                      key: const ValueKey('loaded'),
                      children: [
                        GroupedRow(
                          icon: AppIcons.wallet,
                          title: 'Salary',
                          subtitle: 'Income · Today',
                          trailing: AmountText(
                            _money(320000, currency),
                            colorBySign: true,
                            showPlusSign: true,
                          ),
                        ),
                        GroupedRow(
                          icon: AppIcons.transactions,
                          title: 'Groceries',
                          subtitle: 'Food · Yesterday',
                          trailing: AmountText(
                            _money(-4580, currency),
                            colorBySign: true,
                          ),
                        ),
                        GroupedRow(
                          icon: AppIcons.budgets,
                          title: 'Internet bill',
                          subtitle: 'Utilities · Mon',
                          trailing: AmountText(
                            _money(-2999, currency),
                            colorBySign: true,
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                label: _loading ? 'Show content' : 'Show loading',
                variant: AppButtonVariant.tonal,
                onPressed: () => setState(() => _loading = !_loading),
              ),
            ),
          ]),
          section('Celebration', [
            Text(
              'Saved for the biggest moments, like upgrading to Pro.',
              style: styles.subheadline,
            ),
            const SizedBox(height: AppSpacing.lg),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                label: 'Celebrate',
                icon: AppIcons.celebrate,
                onPressed: () => Celebration.show(context),
              ),
            ),
          ]),
          section('Currency formats', [
            Text(
              'Symbol position and separators follow the region, not the '
              'currency.',
              style: styles.subheadline,
            ),
            const SizedBox(height: AppSpacing.md),
            GroupedSection(
              children: [
                for (final (code, locale) in formatSamples)
                  GroupedRow(
                    title: _money(
                      123456789,
                      Currency.tryParse(code)!,
                    ).format(locale: locale),
                    subtitle: '$code in $locale',
                  ),
              ],
            ),
          ]),
        ],
      ),
    );
  }
}
