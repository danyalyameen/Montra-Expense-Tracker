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
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/pickers.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/planning/presentation/planning_ui.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// Subscriptions, bills and salary that repeat: what they cost a month and
/// a year, free trials about to turn into charges, what is due now (mark it
/// paid or skip it), what is coming up, and what cancelling has saved.
///
/// Subscriptions set to record automatically are added on the exact day
/// they renew, without the user doing anything.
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
    final ended = ledger.endedRecurring;

    if (active.isEmpty && ended.isEmpty) {
      return EmptyState(
        icon: AppIcons.recurring,
        title: 'Nothing repeats yet',
        message:
            'Add subscriptions, rent, bills or your salary once. '
            'Subscriptions are recorded on the day they renew, and you '
            'are warned before a free trial starts charging.',
        action: AppButton(
          label: 'Add recurring payment',
          onPressed: () => showRecurringForm(context),
        ),
      );
    }

    final trials = ledger.recurringInTrial(today);
    final due = [
      for (final rule in ledger.recurringDue(today))
        if (!trials.contains(rule)) rule,
    ];
    final upcoming = [
      for (final rule in ledger.recurringUpcoming(today))
        if (!trials.contains(rule)) rule,
    ];
    final later = [
      for (final rule in active)
        if (!trials.contains(rule) &&
            !due.contains(rule) &&
            !upcoming.contains(rule))
          rule,
    ];
    final styles = context.textStyles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CostSummary(
          monthly: ledger.recurringMonthlyCost(currency),
          yearly: ledger.yearlyCostOf(active, currency),
          count: active.length,
        ),
        if (trials.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text('Free trials', style: styles.headline),
          const SizedBox(height: AppSpacing.sm),
          for (final rule in trials) ...[
            _TrialCard(rule: rule, ledger: ledger, now: today),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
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
        if (ended.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          GroupedSection(
            header: 'Cancelled',
            children: [
              for (final rule in ended)
                _RecurringRow(rule: rule, ledger: ledger, now: today),
            ],
          ),
          if (ledger.yearlyCostOf(ended, currency).isPositive)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: Row(
                children: [
                  Icon(
                    AppIcons.savings,
                    size: 18,
                    color: context.colors.income,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Cancelling these saves you '
                      '${ledger.yearlyCostOf(ended, currency).format()} a '
                      'year',
                      style: styles.footnote.copyWith(
                        color: context.colors.income,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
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

class _CostSummary extends StatelessWidget {
  const _CostSummary({
    required this.monthly,
    required this.yearly,
    required this.count,
  });

  final Money monthly;
  final Money yearly;
  final int count;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return GlassSurface(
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
                  monthly,
                  style: styles.title2.copyWith(
                    fontFeatures: styles.amount.fontFeatures,
                  ),
                ),
                // Wraps onto two lines with large text instead of overflowing.
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AmountText(yearly, style: styles.footnote),
                    Text(' a year · $count active', style: styles.footnote),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _ruleIcon(RecurringRule rule, LedgerState ledger, AppThemeData theme) {
  final category = ledger.categoryById(rule.categoryId);
  return category == null
      ? CategoryTile(icon: rule.type.icon, color: rule.type.color(theme.colors))
      : CategoryTile.forCategory(category);
}

Money _signed(RecurringRule rule) =>
    rule.type == TransactionType.expense ? -rule.amount : rule.amount;

/// "▲ 17% since Nov 3" when a subscription's price changed.
class _PriceChange extends StatelessWidget {
  const _PriceChange(this.rule);

  final RecurringRule rule;

  @override
  Widget build(BuildContext context) {
    final change = rule.priceChange;
    if (change == null || change == 0) return const SizedBox.shrink();
    final up = change > 0;
    final color = up ? context.colors.expense : context.colors.income;
    final percent = NumberFormat.percentPattern().format(change.abs());
    final since = rule.priceChangedOn == null
        ? ''
        : ' since ${DateFormat.MMMd().format(rule.priceChangedOn!)}';
    return Semantics(
      label: 'Price ${up ? 'up' : 'down'} $percent$since',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? AppIcons.priceUp : AppIcons.priceDown,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              '$percent$since',
              style: context.textStyles.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrialCard extends StatelessWidget {
  const _TrialCard({
    required this.rule,
    required this.ledger,
    required this.now,
  });

  final RecurringRule rule;
  final LedgerState ledger;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    final end = rule.trialEndsOn!;
    final soon = end.difference(now).inDays < 3;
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
                    Row(
                      children: [
                        Icon(
                          AppIcons.trial,
                          size: 14,
                          color: soon ? colors.expense : colors.labelSecondary,
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Flexible(
                          child: Text(
                            trialLabel(end, now),
                            style: styles.footnote.copyWith(
                              color: soon ? colors.expense : null,
                              fontWeight: soon ? FontWeight.w600 : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('then', style: styles.caption),
                  AmountText(rule.amount),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Edit',
                  icon: AppIcons.edit,
                  variant: AppButtonVariant.tonal,
                  compact: true,
                  expanded: true,
                  onPressed: () => showRecurringForm(context, existing: rule),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'Cancel trial',
                  icon: AppIcons.cancel,
                  variant: AppButtonVariant.tonal,
                  color: colors.expense,
                  compact: true,
                  expanded: true,
                  onPressed: () async {
                    await context.read<LedgerCubit>().cancelRecurring(rule);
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
              AmountText(_signed(rule), colorBySign: true, showPlusSign: true),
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
                  compact: true,
                  expanded: true,
                  onPressed: () => cubit.skipRecurring(rule),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'Mark paid',
                  icon: AppIcons.check,
                  compact: true,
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

enum _RuleAction { paid, skip, edit, cancel, resume, delete }

Future<void> _showRuleActions(
  BuildContext context,
  RecurringRule rule,
  DateTime now,
) async {
  final cubit = context.read<LedgerCubit>();
  final ended = rule.endsOn != null && rule.nextDue.isAfter(rule.endsOn!);
  final isExpense = rule.type == TransactionType.expense;
  final action = await showGlassSheet<_RuleAction>(
    context,
    title: rule.name,
    builder: (sheetContext) {
      GroupedRow row(IconData icon, String title, _RuleAction action) =>
          GroupedRow(
            icon: icon,
            title: title,
            onTap: () => Navigator.of(sheetContext).pop(action),
          );
      return GroupedSection(
        children: [
          if (ended)
            row(AppIcons.resume, 'Resume', _RuleAction.resume)
          else ...[
            if (!rule.autoPost)
              row(AppIcons.paid, 'Mark next payment as paid', _RuleAction.paid),
            row(AppIcons.skip, 'Skip next payment', _RuleAction.skip),
            row(AppIcons.edit, 'Edit', _RuleAction.edit),
            row(
              AppIcons.cancel,
              isExpense ? 'Cancel subscription' : 'Stop',
              _RuleAction.cancel,
            ),
          ],
          row(AppIcons.delete, 'Delete', _RuleAction.delete),
        ],
      );
    },
  );
  if (!context.mounted) return;
  switch (action) {
    case _RuleAction.paid:
      await cubit.markRecurringPaid(rule, paidAt: DateTime.now());
    case _RuleAction.skip:
      await cubit.skipRecurring(rule);
    case _RuleAction.edit:
      await showRecurringForm(context, existing: rule);
    case _RuleAction.cancel:
      await cubit.cancelRecurring(rule);
    case _RuleAction.resume:
      await cubit.resumeRecurring(rule, now);
    case _RuleAction.delete:
      await cubit.deleteRecurring(rule.id);
    case null:
      return;
  }
  unawaited(AppHaptics.success());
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

  @override
  Widget build(BuildContext context) {
    final ended = rule.endsOn != null && rule.nextDue.isAfter(rule.endsOn!);
    final when = ended ? 'cancelled' : dueLabelInline(rule.nextDue, now);
    final auto = !ended && rule.autoPost ? ', recorded automatically' : '';
    return GroupedRow(
      leading: _ruleIcon(rule, ledger, context.appTheme),
      title: rule.name,
      subtitle: '${frequencyLabel(rule.frequency, rule.interval)}, $when$auto',
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AmountText(_signed(rule), colorBySign: !ended, showPlusSign: !ended),
          if (!ended) _PriceChange(rule),
        ],
      ),
      onTap: () => _showRuleActions(context, rule, now),
    );
  }
}

/// Adds a recurring payment, or edits [existing]. Changing an existing
/// one's amount is remembered as a price change.
Future<void> showRecurringForm(
  BuildContext context, {
  RecurringRule? existing,
}) => showGlassSheet<void>(
  context,
  title: existing == null ? 'Recurring payment' : 'Edit ${existing.name}',
  builder: (_) => _RecurringForm(existing: existing),
);

class _RecurringForm extends StatefulWidget {
  const _RecurringForm({this.existing});

  final RecurringRule? existing;

  @override
  State<_RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<_RecurringForm> {
  late final RecurringRule? _existing = widget.existing;
  late TransactionType _type = _existing?.type ?? TransactionType.expense;
  late RecurringFrequency _frequency =
      _existing?.frequency ?? RecurringFrequency.monthly;
  late String _name = _existing?.name ?? '';
  late String _amount = _existing?.amount.toInputString() ?? '';
  late String? _categoryId = _existing?.categoryId;
  late String? _walletId = _existing?.walletId;
  late DateTime _nextDue = _existing?.nextDue ?? DateTime.now();
  late bool _autoPost = _existing?.autoPost ?? true;
  late bool _trial = _existing?.inTrial(DateTime.now()) ?? false;
  bool _showErrors = false;
  bool _saving = false;

  Currency get _currency =>
      _existing?.amount.currency ??
      context.read<CurrencyCubit>().state.currency;

  String? get _nameError =>
      _name.trim().isEmpty ? 'Name it, e.g. Netflix or Rent' : null;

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
    final first = DateTime(_nextDue.year, _nextDue.month, _nextDue.day, 9);
    await cubit.saveRecurring(
      RecurringRule(
        id: _existing?.id ?? const Uuid().v4(),
        name: _name.trim(),
        type: _type,
        amount: Money.tryParse(_amount, _currency)!,
        walletId: walletId,
        categoryId: _categoryId,
        frequency: _frequency,
        interval: _existing?.interval ?? 1,
        nextDue: first,
        autoPost: _autoPost,
        endsOn: _existing?.endsOn,
        // The trial ends when the first payment is taken.
        trialEndsOn: _trial && _type == TransactionType.expense ? first : null,
        previousAmount: _existing?.previousAmount,
        priceChangedOn: _existing?.priceChangedOn,
      ),
    );
    // Anything already due is recorded straight away.
    await cubit.postDueRecurring(DateTime.now());
    if (mounted && _existing == null) {
      context.track(AnalyticsEvent.recurringCreated, {
        'frequency': _frequency.name,
        'auto': _autoPost,
        'trial': _trial,
      });
    }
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
    final isExpense = _type == TransactionType.expense;

    Widget toggle(
      String title,
      String subtitle,
      bool value,
      ValueChanged<bool> onChanged,
    ) => MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: styles.headline),
                Text(subtitle, style: styles.footnote),
              ],
            ),
          ),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_existing == null) ...[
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
          ],
          AppTextField(
            hint: 'Name, e.g. Netflix, Rent, Salary',
            maxLength: 40,
            initialValue: _name,
            error: _showErrors ? _nameError : null,
            onChanged: (v) => setState(() => _name = v),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Amount (${_currency.code})',
            initialValue: _amount,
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
                categories: ledger.topCategoriesFor(_type),
                selectedId: _categoryId,
                type: _type,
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
          if (isExpense) ...[
            const SizedBox(height: AppSpacing.lg),
            toggle(
              'Free trial',
              'Get a warning 3 days and 1 day before it starts charging.',
              _trial,
              (v) => setState(() => _trial = v),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          DateField(
            label: _trial && isExpense ? 'Trial ends' : 'Next payment',
            value: _nextDue,
            onChanged: (d) => setState(() => _nextDue = d),
          ),
          const SizedBox(height: AppSpacing.lg),
          toggle(
            'Record automatically',
            'Adds it on the exact day it renews, even if the app was '
                'closed. Turn off to confirm each payment yourself.',
            _autoPost,
            (v) => setState(() => _autoPost = v),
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
