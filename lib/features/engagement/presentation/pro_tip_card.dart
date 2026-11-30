import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/engagement/domain/pro_tips.dart';
import 'package:expense_tracker/features/engagement/presentation/engagement.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// A Pro tip on Home, picked from how the user uses Tilly, at most every
/// ten days and never in the first three. One tap opens the paywall; the
/// close button hides tips for two weeks.
class ProTipCard extends StatefulWidget {
  const ProTipCard({super.key});

  @override
  State<ProTipCard> createState() => _ProTipCardState();
}

class _ProTipCardState extends State<ProTipCard>
    with SingleTickerProviderStateMixin {
  bool _hidden = false;

  /// 1 while shown; runs to 0 as the card fades and folds away, so what is
  /// below slides up smoothly instead of jumping.
  late final AnimationController _shown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );

  Future<void> _hide() async {
    if (Motion.isReduced(context)) {
      _shown.value = 0;
    } else {
      await _shown.animateTo(0, curve: Curves.easeInOutCubic);
    }
    if (mounted) setState(() => _hidden = true);
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final isPro = context.select<ProCubit, bool>((c) => c.state.isPro);
    final ledger = context.watch<LedgerCubit>().state;
    if (!ledger.ready) return const SizedBox.shrink();
    final engagement = context.read<Engagement>();
    final ProTip? tip = engagement.tipFor(ledger, isPro: isPro);
    if (tip == null) return const SizedBox.shrink();
    final colors = context.colors;
    final styles = context.textStyles;

    return SizeTransition(
      sizeFactor: _shown,
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: _shown,
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          child: GlassSurface(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(AppIcons.pro, size: 18, color: colors.warning),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        tip.title,
                        style: styles.headline.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    GlassIconButton(
                      icon: AppIcons.close,
                      semanticLabel: 'Hide tip',
                      onPressed: () {
                        // No confirmation: it simply folds away.
                        unawaited(engagement.dismissTip(tip));
                        unawaited(_hide());
                      },
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.md),
                  child: Text(tip.body, style: styles.subheadline),
                ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  label: 'Get Pro',
                  icon: AppIcons.pro,
                  compact: true,
                  onPressed: () {
                    unawaited(engagement.openedTip(tip));
                    setState(() => _hidden = true);
                    unawaited(
                      context.push('${AppRoutes.pro}?from=tip_${tip.id}'),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
