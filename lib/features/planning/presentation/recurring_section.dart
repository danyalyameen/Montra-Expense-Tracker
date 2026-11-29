import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_segmented.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/planning/presentation/planning_ui.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// Bills, subscriptions and salary that repeat: what is due now (mark it
/// paid or skip it), what is coming up, and what it all costs a month.
class RecurringSection extends StatelessWidget {
  const RecurringSection({this.now, super.key});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final currency = context.select<CurrencyCubit, Currency>(
      (c) => c.state.currency,
    );
    final today = now ?? DateTime.now();
    final active = ledger.activeRecurring;

    if (active.isEmpty) {
      return EmptyState(
        icon: AppIcons.recurring,
        title: 'Nothing repeats yet',
        message:
            'Add rent, bills, subscriptions or your salary once, and '
            'they are tracked every time they come round.',
        action: AppButton(
          label: 'Add recurring payment',
          onPressed: () => showRecurringForm(context),
        ),
      );
    }

    final due = ledger.recurringDue(today);
    final upcoming = ledger.recurringUpcoming(today);
    final later = [
      for (final rule in active)
        if (!due.contains(rule) && !upcoming.contains(rule)) rule,
    ];
    final styles = context.textStyles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSurface(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              CategoryTile(
                icon: AppIcons.recurring,
                color: context.colors.accent,
                size: 44,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recurring costs a month', style: styles.footnote),
                    AmountText(
                      ledger.recurringMonthlyCost(currency),
                      style: styles.title2.copyWith(
                        fontFeatures: styles.amount.fontFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              Text('${active.length} active', style: styles.footnote),
            ],
          ),
        ),
        if (due.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text('Due', style: styles.headline),
          const SizedBox(height: AppSpacing.sm),
          for (final rule in due) ...[
            _DueCard(rule: rule, ledger: ledger, now: today),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          GroupedSection(
            header: 'Next 30 days',
            children: [
              for (final rule in upcoming)
                _RecurringRow(rule: rule, ledger: ledger, now: today),
            ],
          ),
        ],
        if (later.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          GroupedSection(
            header: 'Later',
            children: [
              for (final rule in later)
                _RecurringRow(rule: rule, ledger: ledger, now: today),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: 'Add recurring payment',
          icon: AppIcons.add,
          variant: AppButtonVariant.tonal,
          expanded: true,
          onPressed: () => showRecurringForm(context),
        ),
      ],
    );
  }
}

Widget _ruleIcon(RecurringRule rule, LedgerState ledger, AppThemeData theme) {
  final category = ledger.categoryById(rule.categoryId);
  return category == null
      ? CategoryTile(icon: rule.type.icon, color: rule.type.color(theme.colors))
      : CategoryTile.forCategory(category);
}

class _DueCard extends StatelessWidget {
  const _DueCard({required this.rule, required this.ledger, required this.now});

  final RecurringRule rule;
  final LedgerState ledger;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LedgerCubit>();
    final styles = context.textStyles;
    final overdue = rule.nextDue.isBefore(
      DateTime(now.year, now.month, now.day),
    );
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xl),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _ruleIcon(rule, ledger, context.appTheme),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rule.name, style: styles.headline),
                    Text(
                      dueLabel(rule.nextDue, now),
                      style: styles.footnote.copyWith(
                        color: overdue ? context.colors.expense : null,
                        fontWeight: overdue ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
              AmountText(
                rule.type == TransactionType.expense
                    ? -rule.amount
                    : rule.amount,
                colorBySign: true,
                showPlusSign: true,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Skip',
                  icon: AppIcons.skip,
                  variant: AppButtonVariant.tonal,
                  expanded: true,
                  onPressed: () => cubit.skipRecurring(rule),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'Mark paid',
                  icon: AppIcons.paid,
                  expanded: true,
                  onPressed: () async {
                    await cubit.markRecurringPaid(rule, paidAt: DateTime.now());
                    unawaited(AppHaptics.success());
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecurringRow extends StatelessWidget {
  const _RecurringRow({
    required this.rule,
    required this.ledger,
    required this.now,
  });

  final RecurringRule rule;
  final LedgerState ledger;
  final DateTime now;

  Future<void> _actions(BuildContext context) async {
    final cubit = context.read<LedgerCubit>();
    final action = await showGlassSheet<String>(
      context,
      title: rule.name,
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.paid,
            title: 'Mark next payment as paid',
            onTap: () => Navigator.of(sheetContext).pop('paid'),
          ),
          GroupedRow(
            icon: AppIcons.skip,
            title: 'Skip next payment',
            onTap: () => Navigator.of(sheetContext).pop('skip'),
          ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Stop and delete',
            onTap: () => Navigator.of(sheetContext).pop('delete'),
          ),
        ],
      ),
    );
    switch (action) {
      case 'paid':
        await cubit.markRecurringPaid(rule, paidAt: DateTime.now());
      case 'skip':
        await cubit.skipRecurring(rule);
      case 'delete':
        await cubit.deleteRecurring(rule.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auto = rule.autoPost ? ', recorded automatically' : '';
    return GroupedRow(
      leading: _ruleIcon(rule, ledger, context.appTheme),
      title: rule.name,
      subtitle:
          '${frequencyLabel(rule.frequency, rule.interval)}, '
          '${dueLabel(rule.nextDue, now).toLowerCase()}$auto',
      trailing: AmountText(
        rule.type == TransactionType.expense ? -rule.amount : rule.amount,
        colorBySign: true,
        showPlusSign: true,
      ),
      onTap: () => _actions(context),
    );
  }
}

Future<void> showRecurringForm(BuildContext context) => showGlassSheet<void>(
  context,
  title: 'Recurring payment',
  builder: (_) => const _RecurringForm(),
);

class _RecurringForm extends StatefulWidget {
  const _RecurringForm();

  @override
  State<_RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<_RecurringForm> {
  TransactionType _type = TransactionType.expense;
  RecurringFrequency _frequency = RecurringFrequency.monthly;
  String _name = '';
  String _amount = '';
  String? _categoryId;
  String? _walletId;
  DateTime _firstDue = DateTime.now();
  bool _autoPost = true;
  bool _showErrors = false;
  bool _saving = false;

  Currency get _currency => context.read<CurrencyCubit>().state.currency;

  String? get _nameError =>
      _name.trim().isEmpty ? 'Name it, e.g. Rent or Netflix' : null;

  String? get _amountError {
    final amount = Money.tryParse(_amount, _currency);
    return amount == null || !amount.isPositive ? 'Enter an amount' : null;
  }

  String? get _categoryError =>
      _categoryId == null ? 'Choose a category' : null;

  Future<void> _save() async {
    if (_saving) return;
    if (_nameError != null || _amountError != null || _categoryError != null) {
      setState(() => _showErrors = true);
      unawaited(AppHaptics.error());
      return;
    }
    setState(() => _saving = true);
    final cubit = context.read<LedgerCubit>();
    final walletId =
        _walletId ?? (await cubit.ensureDefaultWallet(_currency)).id;
    await cubit.saveRecurring(
      RecurringRule(
        id: const Uuid().v4(),
        name: _name.trim(),
        type: _type,
        amount: Money.tryParse(_amount, _currency)!,
        walletId: walletId,
        categoryId: _categoryId,
        frequency: _frequency,
        nextDue: DateTime(_firstDue.year, _firstDue.month, _firstDue.day, 9),
        autoPost: _autoPost,
      ),
    );
    // Anything already due is recorded straight away.
    await cubit.postDueRecurring(DateTime.now());
    unawaited(AppHaptics.success());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final category = ledger.categoryById(_categoryId);
    final wallet =
        ledger.walletById(_walletId) ??
        (ledger.wallets.isEmpty ? null : ledger.wallets.first);
    final styles = context.textStyles;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSegmentedControl<TransactionType>(
            segments: const [
              (TransactionType.expense, 'Expense'),
              (TransactionType.income, 'Income'),
            ],
            selected: _type,
            onChanged: (t) => setState(() {
              _type = t;
              _categoryId = null;
            }),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Name, e.g. Rent, Netflix, Salary',
            maxLength: 40,
            error: _showErrors ? _nameError : null,
            onChanged: (v) => setState(() => _name = v),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Amount (${_currency.code})',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textCapitalization: TextCapitalization.none,
            error: _showErrors ? _amountError : null,
            onChanged: (v) => setState(() => _amount = v),
          ),
          const SizedBox(height: AppSpacing.md),
          PickerField(
            label: 'Category',
            value: category?.name,
            leading: category == null
                ? null
                : CategoryTile.forCategory(category, size: 34),
            error: _showErrors ? _categoryError : null,
            onTap: () async {
              final id = await showCategoryPicker(
                context,
                categories: ledger.categoriesFor(_type),
                selectedId: _categoryId,
              );
              if (id != null) setState(() => _categoryId = id);
            },
          ),
          if (ledger.wallets.length > 1) ...[
            const SizedBox(height: AppSpacing.md),
            PickerField(
              label: 'Wallet',
              value: wallet?.name,
              onTap: () async {
                final id = await showWalletPicker(
                  context,
                  ledger: ledger,
                  selectedId: wallet?.id,
                );
                if (id != null) setState(() => _walletId = id);
              },
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text('Repeats', style: styles.headline),
          const SizedBox(height: AppSpacing.sm),
          GlassSegmentedControl<RecurringFrequency>(
            segments: const [
              (RecurringFrequency.weekly, 'Weekly'),
              (RecurringFrequency.monthly, 'Monthly'),
              (RecurringFrequency.yearly, 'Yearly'),
            ],
            selected: _frequency,
            onChanged: (f) => setState(() => _frequency = f),
          ),
          const SizedBox(height: AppSpacing.md),
          DateField(
            label: 'Next payment',
            value: _firstDue,
            onChanged: (d) => setState(() => _firstDue = d),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Record automatically', style: styles.headline),
                    Text(
                      'Adds the transaction on its date. Turn off to '
                      'confirm each payment yourself.',
                      style: styles.footnote,
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _autoPost,
                onChanged: (v) => setState(() => _autoPost = v),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Save',
            expanded: true,
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
