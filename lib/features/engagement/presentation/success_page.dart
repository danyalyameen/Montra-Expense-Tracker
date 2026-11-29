import 'dart:async';

import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/engagement/presentation/engagement.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

enum SuccessKind { firstTransaction, budgetCreated, goalCreated, goalReached }

/// A full-screen "done" moment for the actions worth remembering: the first
/// transaction, a new budget or goal, a goal reached. Shows what the user
/// did today, offers the natural next step, and closes from the bottom.
/// Everyday transactions keep the small toast instead.
///
/// Push it on the root navigator after the form closes. [onMore] runs after
/// this page closes, with a context that is still mounted.
Future<void> showSuccess(
  NavigatorState navigator, {
  required SuccessKind kind,
  String? name,
  String? moreLabel,
  void Function(BuildContext context)? onMore,
}) async {
  final more = await navigator.push<bool>(
    PageRouteBuilder<bool>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) =>
          SuccessPage(kind: kind, name: name, moreLabel: moreLabel),
      transitionsBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
    ),
  );
  final context = navigator.context;
  if (!context.mounted) return;
  if (more == true) {
    onMore?.call(context);
  } else if (kind != SuccessKind.firstTransaction) {
    unawaited(
      context.read<Engagement>().afterHappyMoment(
        context.read<LedgerCubit>().state,
      ),
    );
  }
}

class SuccessPage extends StatefulWidget {
  const SuccessPage({required this.kind, this.name, this.moreLabel, super.key});

  final SuccessKind kind;
  final String? name;
  final String? moreLabel;

  @override
  State<SuccessPage> createState() => _SuccessPageState();
}

class _SuccessPageState extends State<SuccessPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _check = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    unawaited(AppHaptics.success());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Motion.isReduced(context)) {
        _check.value = 1;
      } else {
        unawaited(_check.forward());
      }
      if (widget.kind == SuccessKind.goalReached ||
          widget.kind == SuccessKind.firstTransaction) {
        Celebration.show(context);
      }
    });
  }

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  (String, String) get _text {
    final name = widget.name;
    return switch (widget.kind) {
      SuccessKind.firstTransaction => (
        'Your first one is in',
        'Every entry makes the picture clearer. Small steps add up.',
      ),
      SuccessKind.budgetCreated => (
        'Budget set',
        name == null
            ? 'Tilly will tell you before you go over.'
            : 'Tilly will watch $name for you and tell you before you go '
                  'over.',
      ),
      SuccessKind.goalCreated => (
        'Goal created',
        name == null
            ? 'You know what you are saving for. That is half the work.'
            : 'Saving for $name starts now. That is half the work.',
      ),
      SuccessKind.goalReached => (
        'Goal reached!',
        name == null
            ? 'You did it. Time to enjoy it, or set the next one.'
            : 'You saved for $name. Enjoy it, or set the next one.',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final ledger = context.watch<LedgerCubit>().state;
    final today = DateTime.now();
    final todays = ledger.transactions.where(
      (t) =>
          t.occurredAt.year == today.year &&
          t.occurredAt.month == today.month &&
          t.occurredAt.day == today.day,
    );
    final spent = todays.where((t) => t.type == TransactionType.expense).length;
    final recap = [
      if (todays.isNotEmpty)
        '${todays.length} ${todays.length == 1 ? 'transaction' : 'transactions'} recorded today',
      if (spent > 0 && spent != todays.length) '$spent of them spending',
      if (ledger.budgetsForMonth(today).isNotEmpty)
        '${ledger.budgetsForMonth(today).length} budgets this month',
      if (ledger.goals.isNotEmpty)
        '${ledger.goals.length} ${ledger.goals.length == 1 ? 'goal' : 'goals'} on the way',
    ];
    final (title, body) = _text;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        // Scrolls only when it must (very large text, small phones).
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  children: [
                    const Spacer(),
                    const SizedBox(height: AppSpacing.lg),
                    Semantics(
                      label: title,
                      child: Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.income,
                          boxShadow: [
                            BoxShadow(
                              color: colors.income.withValues(alpha: 0.35),
                              blurRadius: 32,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: AnimatedBuilder(
                          animation: _check,
                          builder: (context, _) => CustomPaint(
                            painter: _Check(
                              Curves.easeOutCubic.transform(_check.value),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: styles.title1,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: styles.subheadline,
                    ),
                    if (recap.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xxl),
                      GlassSurface(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Today so far',
                              style: styles.footnote.copyWith(
                                color: colors.labelSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            for (final line in recap)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.xs,
                                ),
                                child: Text(line, style: styles.callout),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: AppSpacing.xxl),
                    if (widget.moreLabel != null) ...[
                      AppButton(
                        label: widget.moreLabel!,
                        variant: AppButtonVariant.tonal,
                        expanded: true,
                        onPressed: () => Navigator.of(context).pop(true),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    AppButton(
                      label: 'Close',
                      expanded: true,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Check extends CustomPainter {
  const _Check(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.67)
      ..lineTo(size.width * 0.73, size.height * 0.36);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.09
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Check old) => old.progress != progress;
}
