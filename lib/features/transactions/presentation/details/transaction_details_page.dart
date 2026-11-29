import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:expense_tracker/features/transactions/presentation/receipt_widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// One transaction in full: a colored header with the amount and time, a
/// floating card with type, category and wallet, then the description.
class TransactionDetailsPage extends StatelessWidget {
  const TransactionDetailsPage({required this.id, super.key});

  final String id;

  Future<void> _confirmDelete(BuildContext context) async {
    final ledger = context.read<LedgerCubit>();
    final confirmed = await showGlassSheet<bool>(
      context,
      title: 'Remove this transaction?',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'It will be deleted from every total and budget.',
            textAlign: TextAlign.center,
            style: sheetContext.textStyles.subheadline,
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'No',
                  variant: AppButtonVariant.tonal,
                  expanded: true,
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppButton(
                  label: 'Yes, remove',
                  expanded: true,
                  color: sheetContext.colors.expense,
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final receipt = ledger.state.transactionById(id)?.receiptPath;
    final receipts = context.read<ReceiptStore>();
    await ledger.deleteTransaction(id);
    if (receipt != null) await receipts.remove(receipt);
    if (!context.mounted) return;
    AppToast.show(context, 'Transaction deleted');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final t = ledger.transactionById(id);
    if (t == null) {
      return const DetailScaffold(
        title: 'Transaction',
        children: [
          EmptyState(
            icon: AppIcons.transactions,
            title: 'Transaction not found',
            message: 'It may have been deleted.',
          ),
        ],
      );
    }

    const white = Color(0xFFFFFFFF);
    final styles = context.textStyles;
    final category = ledger.categoryById(t.categoryId);
    final wallet = ledger.walletById(t.walletId);
    final toWallet = ledger.walletById(t.toWalletId);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackground(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Colored header.
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: t.type.headerGradient,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(36),
                ),
              ),
              padding: const EdgeInsets.only(bottom: 64),
              child: Column(
                children: [
                  GlassTopBar(
                    title: 'Transaction',
                    foreground: white,
                    transparent: true,
                    actions: [
                      GlassIconButton(
                        icon: AppIcons.delete,
                        semanticLabel: 'Delete transaction',
                        color: white,
                        tint: const Color(0x33FFFFFF),
                        onPressed: () => _confirmDelete(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: AmountText(
                        t.amount,
                        style: styles.amountLarge.copyWith(
                          color: white,
                          fontSize: 48,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    TransactionRow.titleFor(t, ledger),
                    style: styles.headline.copyWith(color: white),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    DateFormat.yMMMMEEEEd().add_jm().format(t.occurredAt),
                    style: styles.footnote.copyWith(
                      color: white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            // Floating info card overlapping the header.
            Transform.translate(
              offset: const Offset(0, -40),
              child: ResponsiveContent(
                child: GlassSurface(
                  blur: true,
                  shadow: true,
                  tint: context.colors.backgroundElevated.withValues(
                    alpha: 0.85,
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.xl),
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.lg,
                    horizontal: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      _Fact(label: 'Type', value: t.type.label),
                      _Fact(
                        label: t.type == TransactionType.transfer
                            ? 'From'
                            : 'Category',
                        value: t.type == TransactionType.transfer
                            ? wallet?.name ?? '—'
                            : category == null
                            ? '—'
                            : ledger.categoryPath(category.id),
                      ),
                      _Fact(
                        label: t.type == TransactionType.transfer
                            ? 'To'
                            : 'Wallet',
                        value: t.type == TransactionType.transfer
                            ? toWallet?.name ?? '—'
                            : wallet?.name ?? '—',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ResponsiveContent(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Description', style: styles.headline),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    t.note.isEmpty ? 'No description' : t.note,
                    style: styles.body.copyWith(
                      color: t.note.isEmpty
                          ? context.colors.labelSecondary
                          : context.colors.label,
                    ),
                  ),
                  if (t.receiptPath case final receipt?) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Text('Receipt', style: styles.headline),
                    const SizedBox(height: AppSpacing.sm),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: PressableScale(
                        onPressed: () => showReceipt(context, receipt),
                        semanticLabel: 'Open receipt',
                        child: ReceiptThumbnail(path: receipt, size: 120),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xxl),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Add again',
                          icon: AppIcons.duplicate,
                          variant: AppButtonVariant.tonal,
                          expanded: true,
                          onPressed: () => context.push(
                            AppRoutes.addTransaction(t.type, from: t.id),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: AppButton(
                          label: 'Edit',
                          icon: AppIcons.edit,
                          expanded: true,
                          onPressed: () =>
                              context.push(AppRoutes.editTransaction(t.id)),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: MediaQuery.paddingOf(context).bottom + 32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return Expanded(
      child: Semantics(
        container: true,
        label: '$label: $value',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(label, style: styles.footnote),
            const SizedBox(height: AppSpacing.xs),
            Text(
              value,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: styles.callout.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
