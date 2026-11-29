import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The original app's Account screen: total balance, each wallet with its
/// balance, and "Add new wallet".
class WalletsPage extends StatelessWidget {
  const WalletsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (c) => c.state.currency,
    );
    final styles = context.textStyles;

    return DetailScaffold(
      title: 'Wallets',
      bottom: AppButton(
        label: 'Add new wallet',
        icon: AppIcons.add,
        expanded: true,
        onPressed: () => showAddWalletSheet(context),
      ),
      children: [
        Column(
          children: [
            Text('Account balance', style: styles.subheadline),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: AmountText(
                ledger.balance(currency),
                style: styles.amountLarge,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (ledger.wallets.isEmpty)
          const EmptyState(
            icon: AppIcons.cash,
            title: 'No wallets yet',
            message:
                'A Cash wallet is created with your first transaction. '
                'Add your bank or card here.',
          )
        else
          GlassList(
            children: [
              for (final wallet in ledger.wallets)
                Padding(
                  key: ValueKey(wallet.id),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      CategoryTile(
                        icon: wallet.type.icon,
                        color: context.colors.accent,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              wallet.name,
                              style: styles.callout.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(wallet.type.label, style: styles.footnote),
                          ],
                        ),
                      ),
                      AmountText(ledger.walletBalance(wallet)),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

Future<void> showAddWalletSheet(BuildContext context) {
  return showGlassSheet<void>(
    context,
    title: 'Add new wallet',
    builder: (_) => const _AddWalletForm(),
  );
}

class _AddWalletForm extends StatefulWidget {
  const _AddWalletForm();

  @override
  State<_AddWalletForm> createState() => _AddWalletFormState();
}

class _AddWalletFormState extends State<_AddWalletForm> {
  String _name = '';
  String _balance = '';
  WalletType _type = WalletType.bank;
  bool _showErrors = false;
  bool _saving = false;

  Currency get _currency => context.read<CurrencyCubit>().state.currency;

  String? get _nameError =>
      _name.trim().isEmpty ? 'Give the wallet a name' : null;

  String? get _balanceError {
    if (_balance.trim().isEmpty) return null;
    return Money.tryParse(_balance, _currency) == null
        ? 'Enter a valid amount'
        : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_nameError != null || _balanceError != null) {
      setState(() => _showErrors = true);
      unawaited(AppHaptics.error());
      return;
    }
    setState(() => _saving = true);
    final opening = _balance.trim().isEmpty
        ? Money.zero(_currency)
        : Money.tryParse(_balance, _currency)!;
    await context.read<LedgerCubit>().addWallet(
      name: _name.trim(),
      type: _type,
      openingBalance: opening,
    );
    if (mounted) context.track(AnalyticsEvent.walletCreated);
    unawaited(AppHaptics.success());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            hint: 'Name, e.g. Meezan Bank',
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            error: _showErrors ? _nameError : null,
            onChanged: (v) => setState(() => _name = v),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              for (final type in WalletType.values) ...[
                Expanded(
                  child: Semantics(
                    selected: _type == type,
                    child: PressableScale(
                      onPressed: () => setState(() => _type = type),
                      semanticLabel: type.label,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.md,
                        ),
                        decoration: BoxDecoration(
                          color: _type == type
                              ? colors.accent.withValues(alpha: 0.14)
                              : colors.backgroundElevated,
                          borderRadius: BorderRadius.circular(AppRadii.lg),
                          border: Border.all(
                            color: _type == type
                                ? colors.accent
                                : colors.separator,
                          ),
                        ),
                        child: ExcludeSemantics(
                          child: Column(
                            children: [
                              Icon(
                                type.icon,
                                color: _type == type
                                    ? colors.accent
                                    : colors.labelSecondary,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                type.label,
                                style: context.textStyles.footnote,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (type != WalletType.values.last)
                  const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Current balance (optional)',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textCapitalization: TextCapitalization.none,
            error: _showErrors ? _balanceError : null,
            onChanged: (v) => setState(() => _balance = v),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Save wallet',
            expanded: true,
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
