import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/amount_text.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/ledger/presentation/widgets/transaction_widgets.dart';
import 'package:expense_tracker/features/pro/presentation/pro_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Monthly budgets per category, as in the original app: a month switcher,
/// one card per budget with what is left, and a button to create one.
class BudgetSection extends StatefulWidget {
  const BudgetSection({this.now, super.key});

  final DateTime? now;

  @override
  State<BudgetSection> createState() => _BudgetSectionState();
}

class _BudgetSectionState extends State<BudgetSection> {
  late DateTime _month = monthOf(widget.now ?? DateTime.now());

  Future<void> _create() async {
    final count = context
        .read<LedgerCubit>()
        .state
        .budgetsForMonth(_month)
        .length;
    if (!await ensurePro(
          context,
          withinFree: count < FreeLimits.budgetsPerMonth,
          source: 'budgets',
        ) ||
        !mounted) {
      return;
    }
    unawaited(context.push(AppRoutes.createBudget(_month)));
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerCubit>().state;
    final budgets = ledger.budgetsForMonth(_month);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MonthSwitcher(
          month: _month,
          now: widget.now,
          onChanged: (month) => setState(() => _month = month),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (budgets.isEmpty)
          EmptyState(
            icon: AppIcons.budgets,
            title: "You don't have a budget",
            message: "Let's make one so you're in control of your spending.",
            action: AppButton(label: 'Create a budget', onPressed: _create),
          )
        else ...[
          for (final budget in budgets) ...[
            BudgetCard(budget: budget, ledger: ledger),
            const SizedBox(height: AppSpacing.md),
          ],
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Create a budget',
            variant: AppButtonVariant.tonal,
            icon: AppIcons.add,
            expanded: true,
            onPressed: _create,
          ),
        ],
      ],
    );
  }
}

class BudgetCard extends StatelessWidget {
  const BudgetCard({required this.budget, required this.ledger, super.key});

  final Budget budget;
  final LedgerState ledger;

  Future<void> _confirmRemove(BuildContext context, String name) async {
    final cubit = context.read<LedgerCubit>();
    final remove = await showGlassSheet<bool>(
      context,
      title: 'Remove the $name budget?',
      builder: (sheetContext) => Row(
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
    );
    if (remove == true) await cubit.deleteBudget(budget.id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final category = ledger.categoryById(budget.categoryId);
    final spent = ledger.spentInCategory(
      budget.categoryId,
      budget.month,
      budget.limit.currency,
    );
    final limit = budget.limit;
    final remaining = limit - spent;
    final exceeded = remaining.isNegative;
    final ratio = limit.isZero ? 1.0 : spent.minorUnits / limit.minorUnits;
    final alertHit =
        !exceeded &&
        budget.alertPercent != null &&
        ratio * 100 >= budget.alertPercent!;
    final barColor = exceeded
        ? colors.expense
        : alertHit
        ? colors.warning
        : category?.tint ?? colors.accent;
    final name = category?.name ?? 'Budget';

    return PressableScale(
      onPressed: () => _confirmRemove(context, name),
      pressedScale: 0.985,
      haptic: false,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(AppRadii.xxl),
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (category != null)
                  CategoryTile.forCategory(category, size: 36),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(name, style: styles.headline)),
                if (exceeded)
                  Icon(AppIcons.info, color: colors.expense, size: 22),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('Remaining ', style: styles.subheadline),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: AmountText(
                      exceeded ? Money.zero(limit.currency) : remaining,
                      style: styles.title2.copyWith(
                        fontFeatures: styles.amount.fontFeatures,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _ProgressBar(value: ratio.clamp(0, 1), color: barColor),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                AmountText(spent, style: styles.footnote),
                Text(' of ', style: styles.footnote),
                AmountText(limit, style: styles.footnote),
              ],
            ),
            if (exceeded || alertHit) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                exceeded
                    ? "You've gone over this budget"
                    : "You've used ${(ratio * 100).floor()}% of this budget",
                style: styles.footnote.copyWith(
                  color: exceeded ? colors.expense : colors.warning,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      value: '${(value * 100).round()}%',
      child: Container(
        height: 10,
        decoration: BoxDecoration(
          color: context.colors.separator,
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: Motion.of(context, const Duration(milliseconds: 500)),
          curve: Motion.curve,
          builder: (context, animated, _) => FractionallySizedBox(
            widthFactor: animated,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
