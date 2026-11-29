import 'dart:async';

import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/form_fields.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/components/progress_ring.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:expense_tracker/core/observability/analytics_context.dart';
import 'package:expense_tracker/features/engagement/presentation/success_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/planning/presentation/planning_ui.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:expense_tracker/features/pro/presentation/pro_gate.dart';
import 'package:expense_tracker/features/settings/presentation/cubit/currency_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

/// Savings goals: what is saved, what is left, and how much to put aside
/// each month to make the target date.
class GoalsSection extends StatelessWidget {
  const GoalsSection({this.now, super.key});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final goals = ledger.goals;
    final today = now ?? DateTime.now();

    if (goals.isEmpty) {
      return EmptyState(
        icon: AppIcons.goal,
        title: 'Save for something',
        message:
            'A trip, a new phone, an emergency fund. Set a target and '
            'see how much to put aside each month.',
        action: AppButton(
          label: 'Create a goal',
          onPressed: () => showGoalForm(context),
        ),
      );
    }

    var saved = 0;
    var target = 0;
    Currency? currency;
    for (final goal in goals) {
      currency ??= goal.target.currency;
      if (goal.target.currency != currency) continue;
      saved += ledger.goalSaved(goal).minorUnits;
      target += goal.target.minorUnits;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSurface(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Saved so far', style: context.textStyles.footnote),
                    AmountText(
                      Money(saved, currency!),
                      style: context.textStyles.title2,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Of your goals', style: context.textStyles.footnote),
                  AmountText(Money(target, currency)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final goal in goals) ...[
          GoalCard(goal: goal, ledger: ledger, now: today),
          const SizedBox(height: AppSpacing.md),
        ],
        AppButton(
          label: 'Create a goal',
          icon: AppIcons.add,
          variant: AppButtonVariant.tonal,
          expanded: true,
          onPressed: () => showGoalForm(context),
        ),
      ],
    );
  }
}

class GoalCard extends StatelessWidget {
  const GoalCard({
    required this.goal,
    required this.ledger,
    required this.now,
    super.key,
  });

  final Goal goal;
  final LedgerState ledger;
  final DateTime now;

  Future<void> _addMoney(BuildContext context) async {
    final cubit = context.read<LedgerCubit>();
    final remaining = goal.target - ledger.goalSaved(goal);
    final amount = await showAmountSheet(
      context,
      title: 'Add to ${goal.name}',
      actionLabel: 'Add money',
      currency: goal.target.currency,
    );
    if (amount == null || !context.mounted) return;
    await cubit.addToGoal(goal.id, amount);
    if (!context.mounted) return;
    // Reaching a goal is one of the app's biggest moments.
    if (amount.compareTo(remaining) >= 0 && remaining.isPositive) {
      unawaited(
        showSuccess(
          Navigator.of(context, rootNavigator: true),
          kind: SuccessKind.goalReached,
          name: goal.name,
          moreLabel: 'Set a new goal',
          onMore: (c) => unawaited(showGoalForm(c)),
        ),
      );
    } else {
      unawaited(AppHaptics.success());
    }
  }

  Future<void> _showActions(BuildContext context) async {
    final cubit = context.read<LedgerCubit>();
    final action = await showGlassSheet<String>(
      context,
      title: goal.name,
      builder: (sheetContext) => GroupedSection(
        children: [
          GroupedRow(
            icon: AppIcons.add,
            title: 'Add money',
            onTap: () => Navigator.of(sheetContext).pop('add'),
          ),
          GroupedRow(
            icon: AppIcons.delete,
            title: 'Delete goal',
            onTap: () => Navigator.of(sheetContext).pop('delete'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (action == 'add') await _addMoney(context);
    if (action == 'delete') await cubit.deleteGoal(goal.id);
  }

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final colors = context.colors;
    final saved = ledger.goalSaved(goal);
    final progress = ledger.goalProgress(goal);
    final monthly = ledger.goalMonthlyNeeded(goal, now);
    final reached = progress >= 1;
    final color = goal.color.value;

    final hint = reached
        ? 'Goal reached. Well done.'
        : monthly != null
        ? 'Save ${monthly.format()} a month to reach it by '
              '${DateFormat.yMMM().format(goal.targetDate!)}.'
        : '${(goal.target - saved).format()} to go.';

    return PressableScale(
      onPressed: () => _showActions(context),
      pressedScale: 0.985,
      haptic: false,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(AppRadii.xxl),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProgressRing(
                  value: progress,
                  color: reached ? colors.income : color,
                  child: Icon(
                    reached ? AppIcons.paid : AppIcons.category(goal.iconKey),
                    color: reached ? colors.income : color,
                    size: 24,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(goal.name, style: styles.headline),
                      const SizedBox(height: AppSpacing.xxs),
                      AmountText(
                        saved,
                        style: styles.callout.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: styles.amount.fontFeatures,
                        ),
                      ),
                      Row(
                        children: [
                          Text('of ', style: styles.footnote),
                          Flexible(
                            child: AmountText(
                              goal.target,
                              style: styles.footnote,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Text(
                  '${(progress * 100).floor()}%',
                  style: styles.headline.copyWith(color: color),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(hint, style: styles.footnote),
            if (!reached) ...[
              const SizedBox(height: AppSpacing.md),
              AppButton(
                label: 'Add money',
                icon: AppIcons.add,
                variant: AppButtonVariant.tonal,
                color: color,
                compact: true,
                expanded: true,
                onPressed: () => _addMoney(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> showGoalForm(BuildContext context) async {
  final count = context.read<LedgerCubit>().state.goals.length;
  if (!await ensurePro(
        context,
        withinFree: count < FreeLimits.goals,
        source: 'goals',
      ) ||
      !context.mounted) {
    return;
  }
  await showGlassSheet<void>(
    context,
    title: 'New goal',
    builder: (_) => const _GoalForm(),
  );
}

class _GoalForm extends StatefulWidget {
  const _GoalForm();

  @override
  State<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<_GoalForm> {
  static const List<(String, CategoryColor)> _looks = [
    ('travel', CategoryColor.cyan),
    ('freelance', CategoryColor.sky),
    ('gifts', CategoryColor.rose),
    ('education', CategoryColor.teal),
    ('health', CategoryColor.coral),
    ('shopping', CategoryColor.pink),
    ('investments', CategoryColor.violet),
    ('other', CategoryColor.slate),
  ];

  String _name = '';
  String _amount = '';
  DateTime? _targetDate;
  int _look = 0;
  bool _showErrors = false;
  bool _saving = false;

  Currency get _currency => context.read<CurrencyCubit>().state.currency;

  String? get _nameError => _name.trim().isEmpty ? 'Name your goal' : null;

  String? get _amountError {
    final amount = Money.tryParse(_amount, _currency);
    return amount == null || !amount.isPositive
        ? 'Enter a target amount'
        : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_nameError != null || _amountError != null) {
      setState(() => _showErrors = true);
      unawaited(AppHaptics.error());
      return;
    }
    setState(() => _saving = true);
    final (iconKey, color) = _looks[_look];
    await context.read<LedgerCubit>().saveGoal(
      Goal(
        id: const Uuid().v4(),
        name: _name.trim(),
        target: Money.tryParse(_amount, _currency)!,
        iconKey: iconKey,
        color: color,
        createdAt: DateTime.now(),
        targetDate: _targetDate,
      ),
    );
    if (!mounted) return;
    context.track(AnalyticsEvent.goalCreated);
    final navigator = Navigator.of(context, rootNavigator: true);
    final canMore =
        context.read<ProCubit>().state.isPro ||
        context.read<LedgerCubit>().state.goals.length < FreeLimits.goals;
    final name = _name.trim();
    Navigator.of(context).pop();
    unawaited(
      showSuccess(
        navigator,
        kind: SuccessKind.goalCreated,
        name: name,
        moreLabel: canMore ? 'Set another goal' : 'Set more goals with Pro',
        onMore: (c) => unawaited(showGoalForm(c)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < _looks.length; i++)
                Semantics(
                  selected: i == _look,
                  child: PressableScale(
                    onPressed: () => setState(() => _look = i),
                    semanticLabel: 'Icon ${i + 1}',
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _looks[i].$2.value.withValues(
                          alpha: i == _look ? 0.22 : 0.1,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: i == _look
                              ? _looks[i].$2.value
                              : const Color(0x00000000),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        AppIcons.category(_looks[i].$1),
                        color: _looks[i].$2.value,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            hint: 'Goal name, e.g. New laptop',
            maxLength: 40,
            error: _showErrors ? _nameError : null,
            onChanged: (v) => setState(() => _name = v),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            hint: 'Target amount (${_currency.code})',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textCapitalization: TextCapitalization.none,
            error: _showErrors ? _amountError : null,
            onChanged: (v) => setState(() => _amount = v),
          ),
          const SizedBox(height: AppSpacing.md),
          DateField(
            label: 'Target date (optional)',
            value: _targetDate,
            firstDate: DateTime.now(),
            onChanged: (d) => setState(() => _targetDate = d),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Create goal',
            expanded: true,
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
