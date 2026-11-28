import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/add/add_transaction_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Add an expense, income or transfer, in the original app's layout: a
/// colored top with "How much?" and a big amount, and a sheet below with
/// category, description and wallet.
class AddTransactionPage extends StatelessWidget {
  const AddTransactionPage({required this.type, super.key});

  final TransactionType type;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AddTransactionCubit(
        type: type,
        ledger: context.read<LedgerCubit>(),
        currency: () => context.read<CurrencyCubit>().state.currency,
      ),
      child: const _AddTransactionView(),
    );
  }
}

class _AddTransactionView extends StatelessWidget {
  const _AddTransactionView();

  Future<void> _save(BuildContext context) async {
    final cubit = context.read<AddTransactionCubit>();
    final saved = await cubit.submit();
    if (!context.mounted) return;
    if (!saved) {
      if (cubit.state.status == SaveStatus.editing) {
        unawaited(AppHaptics.error());
      }
      return;
    }
    // The first transaction ever is a milestone worth celebrating; the
    // confetti lives in the root overlay, so it plays over Home.
    if (cubit.state.wasFirstTransaction) {
      Celebration.show(context);
    } else {
      unawaited(AppHaptics.success());
    }
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AddTransactionCubit>().state;
    final type = state.type;
    final gradient = type.headerGradient;

    return Scaffold(
      backgroundColor: gradient.last,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    GlassTopBar(
                      title: type.label,
                      foreground: const Color(0xFFFFFFFF),
                      transparent: true,
                    ),
                    // Like the original app: the amount sits right above
                    // the form, within thumb reach.
                    const Spacer(),
                    const _AmountInput(),
                    _FormSheet(onSave: () => _save(context)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmountInput extends StatelessWidget {
  const _AmountInput();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddTransactionCubit>();
    final state = context.watch<AddTransactionCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (c) => c.state.currency,
    );
    final symbol = NumberFormat.simpleCurrency(name: currency.code)
        .currencySymbol;
    final styles = context.textStyles;
    const white = Color(0xFFFFFFFF);
    final amountStyle = styles.amountLarge.copyWith(
      color: white,
      fontSize: 56,
      height: 1.1,
    );
    final error = state.showErrors ? cubit.amountError : null;

    return ResponsiveContent(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.xxl,
          AppSpacing.sm,
          AppSpacing.xxl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How much?',
              style: styles.title3.copyWith(
                color: white.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(symbol, style: amountStyle.copyWith(fontSize: 40)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    onChanged: cubit.amountChanged,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: currency.decimalDigits > 0,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                      LengthLimitingTextInputFormatter(16),
                    ],
                    cursorColor: white,
                    style: amountStyle,
                    decoration: InputDecoration.collapsed(
                      hintText: '0',
                      hintStyle: amountStyle.copyWith(
                        color: white.withValues(alpha: 0.45),
                      ),
                    ).copyWith(semanticCounterText: ''),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    error,
                    style: styles.footnote.copyWith(color: white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FormSheet extends StatelessWidget {
  const _FormSheet({required this.onSave});

  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddTransactionCubit>();
    final state = context.watch<AddTransactionCubit>().state;
    final ledger = context.watch<LedgerCubit>().state;
    final colors = context.colors;
    final showErrors = state.showErrors;
    final isTransfer = state.type == TransactionType.transfer;
    final category = ledger.categoryById(state.categoryId);
    final wallet = ledger.walletById(state.walletId);
    final toWallet = ledger.walletById(state.toWalletId);
    final bottom = MediaQuery.paddingOf(context).bottom;

    Future<void> pickWallet({required bool destination}) async {
      final id = await showWalletPicker(
        context,
        ledger: ledger,
        title: destination ? 'To' : (isTransfer ? 'From' : 'Wallet'),
        selectedId: destination ? state.toWalletId : state.walletId,
      );
      if (id == null) return;
      destination ? cubit.toWalletSelected(id) : cubit.walletSelected(id);
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: ResponsiveContent(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xxl,
            AppSpacing.xs,
            bottom + AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isTransfer) ...[
                PickerField(
                  label: 'Category',
                  value: category?.name,
                  leading: category == null
                      ? null
                      : CategoryTile.forCategory(category, size: 34),
                  error: showErrors ? cubit.categoryError : null,
                  onTap: () async {
                    final id = await showCategoryPicker(
                      context,
                      categories: ledger.categoriesFor(state.type),
                      selectedId: state.categoryId,
                    );
                    if (id != null) cubit.categorySelected(id);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                hint: 'Description',
                maxLength: 120,
                onChanged: cubit.noteChanged,
              ),
              const SizedBox(height: AppSpacing.md),
              if (isTransfer)
                _TransferWallets(
                  from: wallet?.name,
                  to: toWallet?.name,
                  error: showErrors ? cubit.walletError : null,
                  onPickFrom: () => pickWallet(destination: false),
                  onPickTo: () => pickWallet(destination: true),
                  onSwap: cubit.swapWallets,
                )
              else
                PickerField(
                  label: 'Wallet',
                  value: wallet?.name ?? 'Cash',
                  leading: CategoryTile(
                    icon: wallet?.type.icon ?? AppIcons.cash,
                    color: colors.accent,
                    size: 34,
                  ),
                  onTap: ledger.wallets.isEmpty
                      ? () {}
                      : () => pickWallet(destination: false),
                ),
              const SizedBox(height: AppSpacing.xxl),
              AppButton(
                label: 'Continue',
                expanded: true,
                loading: state.status == SaveStatus.saving,
                color: state.type.headerGradient.last,
                onPressed: onSave,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransferWallets extends StatelessWidget {
  const _TransferWallets({
    required this.from,
    required this.to,
    required this.error,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
  });

  final String? from;
  final String? to;
  final String? error;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: PickerField(label: 'From', value: from, onTap: onPickFrom),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: GlassIconButton(
                icon: AppIcons.transfer,
                semanticLabel: 'Swap wallets',
                color: context.colors.transfer,
                onPressed: onSwap,
              ),
            ),
            Expanded(
              child: PickerField(label: 'To', value: to, onTap: onPickTo),
            ),
          ],
        ),
        if (error != null) FieldError(error!),
      ],
    );
  }
}
