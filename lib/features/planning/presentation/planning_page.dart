import 'package:expense_tracker/core/design_system/components/glass_segmented.dart';
import 'package:expense_tracker/core/design_system/components/page_scaffold.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/planning/presentation/budget_section.dart';
import 'package:expense_tracker/features/planning/presentation/debts_section.dart';
import 'package:expense_tracker/features/planning/presentation/goals_section.dart';
import 'package:expense_tracker/features/planning/presentation/recurring_section.dart';
import 'package:flutter/widgets.dart';

enum PlanningSection { budgets, goals, recurring, debts }

/// Everything about money ahead of you, in one tab: budgets (the original
/// app's Budget screen), savings goals, recurring payments and debts.
class PlanningPage extends StatefulWidget {
  const PlanningPage({
    this.initialSection = PlanningSection.budgets,
    this.now,
    super.key,
  });

  final PlanningSection initialSection;
  final DateTime? now;

  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage> {
  late PlanningSection _section = widget.initialSection;

  @override
  void didUpdateWidget(PlanningPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      _section = widget.initialSection;
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = switch (_section) {
      PlanningSection.budgets => BudgetSection(now: widget.now),
      PlanningSection.goals => GoalsSection(now: widget.now),
      PlanningSection.recurring => RecurringSection(now: widget.now),
      PlanningSection.debts => DebtsSection(now: widget.now),
    };

    return PageScaffold(
      title: 'Planning',
      children: [
        GlassSegmentedControl<PlanningSection>(
          segments: const [
            (PlanningSection.budgets, 'Budgets'),
            (PlanningSection.goals, 'Goals'),
            (PlanningSection.recurring, 'Recurring'),
            (PlanningSection.debts, 'Debts'),
          ],
          selected: _section,
          onChanged: (s) => setState(() => _section = s),
        ),
        const SizedBox(height: AppSpacing.xl),
        AnimatedSwitcher(
          duration: Motion.of(context, const Duration(milliseconds: 260)),
          switchInCurve: Motion.curve,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.02),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: KeyedSubtree(key: ValueKey(_section), child: content),
        ),
      ],
    );
  }
}
