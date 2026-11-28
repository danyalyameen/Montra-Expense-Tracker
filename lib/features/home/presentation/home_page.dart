import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/feature_placeholder.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/privacy/privacy_mode_cubit.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageScaffold(
      title: 'Home',
      subtitle: 'Your money at a glance',
      children: [
        BalanceCard(),
        SizedBox(height: AppSpacing.lg),
        FeaturePlaceholder(
          icon: AppIcons.wallet,
          message: 'Spending summary and recent activity live here.',
        ),
      ],
    );
  }
}

/// Total balance with a one-tap privacy toggle. Shows zero until wallets
/// arrive in Phase 2.
class BalanceCard extends StatelessWidget {
  const BalanceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currency = context
        .select<CurrencyCubit, CurrencyState>((cubit) => cubit.state)
        .currency;
    final hidden = context.select<PrivacyModeCubit, bool>((c) => c.state);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.backgroundElevated,
        borderRadius: BorderRadius.circular(AppRadii.xxl),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Total balance',
                    style: context.textStyles.subheadline,
                  ),
                ),
                PressableScale(
                  onPressed: () => context.read<PrivacyModeCubit>().toggle(),
                  semanticLabel: hidden ? 'Show amounts' : 'Hide amounts',
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Icon(
                      hidden ? AppIcons.hideAmounts : AppIcons.showAmounts,
                      size: 22,
                      color: colors.labelSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AmountText(
                Money.zero(currency),
                style: context.textStyles.amountLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
