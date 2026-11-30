import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_scaffolds.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/feedback/app_toast.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/autotrack/domain/category_guesser.dart';
import 'package:expense_tracker/features/engagement/presentation/success_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/scan/domain/qr_payment.dart';
import 'package:expense_tracker/features/scan/presentation/qr_scanner.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:expense_tracker/features/transactions/presentation/add/add_transaction_cubit.dart';
import 'package:expense_tracker/features/transactions/presentation/receipt_widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Add an expense, income or transfer, in the original app's layout: a
/// colored top with "How much?" and a big amount, and a sheet below with
/// category, description, wallet and date. With [existing], the same screen
/// edits that transaction.
class AddTransactionPage extends StatelessWidget {
  const AddTransactionPage({
    required this.type,
    this.existing,
    this.template,
    super.key,
  });

  final TransactionType type;
  final LedgerTransaction? existing;

  /// "Add again": starts from this transaction's details as a new one.
  final LedgerTransaction? template;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AddTransactionCubit(
        type: type,
        ledger: context.read<LedgerCubit>(),
        currency: () => context.read<CurrencyCubit>().state.currency,
        existing: existing,
        template: template,
        receipts: context.read<ReceiptStore>(),
      ),
      child: const _AddTransactionView(),
    );
  }
}

/// Opens the transaction with [id] for editing, if it still exists.
class EditTransactionPage extends StatelessWidget {
  const EditTransactionPage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    // Opened from a link, the ledger may still be loading.
    final ready = context.select<LedgerCubit, bool>((c) => c.state.ready);
    if (!ready) return const SizedBox.shrink();
    // Read once: the form owns its state from here on.
    final t = context.read<LedgerCubit>().state.transactionById(id);
    if (t == null) {
      return const DetailScaffold(
        title: 'Edit transaction',
        children: [
          EmptyState(
            icon: AppIcons.transactions,
            title: 'Transaction not found',
            message: 'It may have been deleted.',
          ),
        ],
      );
    }
    return AddTransactionPage(type: t.type, existing: t);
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
    // Money coming in, and the first transaction ever, are worth
    // celebrating; the confetti lives in the root overlay, so it plays
    // over the screen underneath as this one closes.
    if (!cubit.isEditing) {
      context.track(AnalyticsEvent.transactionAdded, {
        'type': cubit.state.type.name,
        'receipt': cubit.state.receiptPath != null,
      });
      if (cubit.state.wasFirstTransaction) {
        context.track(AnalyticsEvent.firstTransactionAdded);
      }
    }
    final newIncome =
        !cubit.isEditing && cubit.state.type == TransactionType.income;
    if (newIncome) {
      Celebration.show(context, palette: Celebration.incomePalette);
    } else if (cubit.state.wasFirstTransaction) {
      // The first one gets its own moment, and an easy second step.
      final navigator = Navigator.of(context, rootNavigator: true);
      context.pop();
      unawaited(
        showSuccess(
          navigator,
          kind: SuccessKind.firstTransaction,
          moreLabel: 'Add another',
          onMore: (c) =>
              c.push(AppRoutes.addTransaction(TransactionType.expense)),
        ),
      );
      return;
    } else {
      AppToast.show(
        context,
        cubit.isEditing ? 'Changes saved' : '${cubit.state.type.label} saved',
      );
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
                      title: context.read<AddTransactionCubit>().isEditing
                          ? 'Edit ${type.label.toLowerCase()}'
                          : type.label,
                      foreground: const Color(0xFFFFFFFF),
                      transparent: true,
                    ),
                    // Like the original app: the amount sits right above
                    // the form, within thumb reach.
                    const Spacer(),
                    _AmountInput(key: ValueKey(state.scans)),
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

class _AmountInput extends StatefulWidget {
  const _AmountInput({super.key});

  @override
  State<_AmountInput> createState() => _AmountInputState();
}

class _AmountInputState extends State<_AmountInput> {
  // Starts with the amount being edited, if any.
  late final TextEditingController _controller = TextEditingController(
    text: context.read<AddTransactionCubit>().state.amountText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddTransactionCubit>();
    final state = context.watch<AddTransactionCubit>().state;
    // Watched so the symbol follows a currency change while adding.
    context.select<CurrencyCubit, Currency>((c) => c.state.currency);
    final currency = cubit.currency;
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
                    controller: _controller,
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
                      categories: ledger.topCategoriesFor(state.type),
                      selectedId: state.categoryId,
                      type: state.type,
                    );
                    if (id != null) cubit.categorySelected(id);
                  },
                ),
                _FrequentCategories(
                  categories: ledger.frequentCategories(
                    state.type,
                    DateTime.now(),
                  ),
                  selectedId: state.categoryId,
                  onSelected: cubit.categorySelected,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                key: ValueKey('note-${state.scans}'),
                hint: 'Description',
                maxLength: 120,
                initialValue: state.note,
                onChanged: cubit.noteChanged,
              ),
              if (state.type == TransactionType.expense) ...[
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(AppIcons.scan, size: 18),
                    label: const Text('Scan a bill or invoice QR'),
                    onPressed: () => unawaited(_scan(context)),
                  ),
                ),
              ],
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
              const SizedBox(height: AppSpacing.md),
              DateField(
                label: 'Date',
                value: state.occurredAt ?? DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
                onChanged: cubit.dateSelected,
              ),
              const SizedBox(height: AppSpacing.md),
              ReceiptField(
                path: state.receiptPath,
                onChanged: cubit.receiptChanged,
              ),
              const SizedBox(height: AppSpacing.xxl),
              AppButton(
                label: cubit.isEditing ? 'Save changes' : 'Continue',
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

/// The categories used most lately, one tap away.
class _FrequentCategories extends StatelessWidget {
  const _FrequentCategories({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<Category> categories;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final category in categories)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: Semantics(
                  selected: category.id == selectedId,
                  child: PressableScale(
                    onPressed: () => onSelected(category.id),
                    semanticLabel: 'Use ${category.name}',
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xs,
                        AppSpacing.xs,
                        AppSpacing.md,
                        AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: category.id == selectedId
                            ? colors.accent.withValues(alpha: 0.14)
                            : colors.backgroundElevated,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(
                          color: category.id == selectedId
                              ? colors.accent
                              : colors.separator,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CategoryTile.forCategory(category, size: 26),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            category.name,
                            style: context.textStyles.footnote.copyWith(
                              color: colors.label,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reads an invoice or bill QR (EPC/GiroCode, Swiss QR-bill, shop QR) and
/// fills the amount, the payee as the description and a likely category.
Future<void> _scan(BuildContext context) async {
  final cubit = context.read<AddTransactionCubit>();
  final result = await scanQr(
    context,
    hint: 'Point at the QR code on a bill or invoice',
  );
  if (!context.mounted || result == null) return;
  if (result is! ScannedPayment ||
      (result.amount == null && result.payee == null)) {
    AppToast.show(context, 'No payment found in that QR code');
    return;
  }
  final amount = result.amount;
  if (amount != null && amount.currency.code != cubit.currency.code) {
    AppToast.show(context, 'That bill is in ${amount.currency.code}');
  }
  cubit.applyScan(
    amountText: amount != null && amount.currency.code == cubit.currency.code
        ? amount.toInputString()
        : null,
    note: result.payee,
    categoryId: CategoryGuesser.guess(
      type: TransactionType.expense,
      merchant: result.payee,
      text: result.reference ?? '',
    ),
  );
}
