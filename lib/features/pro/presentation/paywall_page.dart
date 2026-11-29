import 'dart:async';

import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/celebration.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:expense_tracker/features/pro/domain/subscriptions.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pro: what it adds, the two plans in the user's own currency, and an
/// honest note on renewals. Free stays free; nothing here is needed to use
/// the app.
class PaywallPage extends StatefulWidget {
  const PaywallPage({this.source = 'profile', super.key});

  /// Where the paywall was opened from, for the funnel.
  final String source;

  @override
  State<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends State<PaywallPage> {
  @override
  void initState() {
    super.initState();
    unawaited(context.read<ProCubit>().open(source: widget.source));
  }

  Future<void> _buy() async {
    final pro = await context.read<ProCubit>().buy();
    if (pro && mounted) Celebration.show(context);
  }

  Future<void> _manage() async {
    final url = await context.read<ProCubit>().manageUrl();
    if (url != null) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProCubit>().state;
    final colors = context.colors;
    final styles = context.textStyles;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: GlassIconButton(
                    icon: AppIcons.clear,
                    semanticLabel: 'Close',
                    onPressed: () => context.pop(),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                  children: [
                    ResponsiveContent(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _Hero(),
                          const SizedBox(height: AppSpacing.xl),
                          const _Benefits(),
                          const SizedBox(height: AppSpacing.xl),
                          if (state.isPro)
                            _YouArePro(onManage: _manage)
                          else ...[
                            _Plans(state: state),
                            const SizedBox(height: AppSpacing.lg),
                            AppButton(
                              label: state.purchasing
                                  ? 'Purchasing'
                                  : 'Continue',
                              expanded: true,
                              loading: state.purchasing,
                              onPressed:
                                  state.offerFor(state.selected) == null ||
                                      state.busy
                                  ? null
                                  : _buy,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Renews automatically until you cancel. Cancel '
                              'anytime in Google Play; Pro stays on until '
                              'the end of the period you paid for.',
                              textAlign: TextAlign.center,
                              style: styles.caption.copyWith(
                                color: colors.labelSecondary,
                              ),
                            ),
                          ],
                          if (state.message case final message?) ...[
                            const SizedBox(height: AppSpacing.md),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                message,
                                textAlign: TextAlign.center,
                                style: styles.footnote.copyWith(
                                  color: colors.label,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          _Links(
                            restoring: state.restoring,
                            onRestore: state.busy
                                ? null
                                : context.read<ProCubit>().restore,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2DD4BF), Color(0xFF0B6E61)],
            ),
            boxShadow: [
              BoxShadow(
                color: colors.accent.withValues(alpha: 0.4),
                blurRadius: 30,
                spreadRadius: -4,
              ),
            ],
          ),
          child: const Icon(AppIcons.pro, color: Color(0xFFFFFFFF), size: 40),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          '${Brand.appName} Pro',
          textAlign: TextAlign.center,
          style: styles.title1,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Track every bank automatically and plan without limits.',
          textAlign: TextAlign.center,
          style: styles.subheadline,
        ),
      ],
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits();

  static const _items = [
    (
      AppIcons.sync,
      'Every bank, tracked for you',
      'Link all your bank and card apps; payments record themselves.',
    ),
    (
      AppIcons.budgets,
      'Unlimited budgets, goals and debts',
      'Plan every category and every goal, not just a few.',
    ),
    (
      AppIcons.report,
      'Reports for any month',
      'Look back at past months and compare how you are doing.',
    ),
    (
      AppIcons.cloud,
      'Sync and backup',
      'Phone, tablet or a new phone: always the same, safely backed up.',
    ),
    (
      AppIcons.attachment,
      'Receipts in the cloud',
      'Receipt photos follow you to every device.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xl),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          for (final (icon, title, body) in _items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Icon(icon, size: 18, color: colors.accent),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: styles.headline),
                        Text(body, style: styles.footnote),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Plans extends StatelessWidget {
  const _Plans({required this.state});

  final ProState state;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    if (state.loadingOffers) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: CircularProgressIndicator.adaptive(),
        ),
      );
    }
    if (state.offers.isEmpty) {
      return GlassSurface(
        borderRadius: BorderRadius.circular(AppRadii.xl),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          'Plans could not be loaded. Check your connection, and that you '
          'are signed in to Google Play.',
          textAlign: TextAlign.center,
          style: styles.subheadline,
        ),
      );
    }
    final saving = state.yearlySaving;
    return Column(
      children: [
        for (final plan in const [ProPlan.yearly, ProPlan.monthly])
          if (state.offerFor(plan) case final offer?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _PlanCard(
                offer: offer,
                selected: state.selected == plan,
                badge: plan == ProPlan.yearly && saving != null && saving > 0
                    ? 'Save ${(saving * 100).round()}%'
                    : null,
                onTap: () => context.read<ProCubit>().select(plan),
              ),
            ),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.offer,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final ProOffer offer;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final yearly = offer.plan == ProPlan.yearly;
    final perMonth = yearly
        ? NumberFormat.simpleCurrency(name: offer.currencyCode)
              .format(offer.priceAmount / 12)
        : null;
    final title = yearly ? 'Yearly' : 'Monthly';
    final period = yearly ? 'a year' : 'a month';

    return Semantics(
      selected: selected,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: '$title, ${offer.price} $period',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: selected
                ? colors.accent.withValues(alpha: 0.10)
                : colors.backgroundElevated,
            borderRadius: BorderRadius.circular(AppRadii.xl),
            border: Border.all(
              color: selected ? colors.accent : colors.separator,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? AppIcons.paid : AppIcons.unselected,
                color: selected ? colors.accent : colors.labelTertiary,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title, style: styles.headline),
                        if (badge case final badge?) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.income,
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                            ),
                            child: Text(
                              badge,
                              style: styles.caption.copyWith(
                                color: const Color(0xFFFFFFFF),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (perMonth != null)
                      Text('$perMonth a month', style: styles.footnote),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(offer.price, style: styles.headline),
                  Text(period, style: styles.caption),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _YouArePro extends StatelessWidget {
  const _YouArePro({required this.onManage});

  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.xl),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'You are Pro. Thank you!',
            textAlign: TextAlign.center,
            style: styles.title3,
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Manage subscription',
            variant: AppButtonVariant.tonal,
            expanded: true,
            onPressed: onManage,
          ),
        ],
      ),
    );
  }
}

class _Links extends StatelessWidget {
  const _Links({required this.restoring, required this.onRestore});

  final bool restoring;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = context.textStyles.footnote.copyWith(
      color: colors.accent,
      fontWeight: FontWeight.w600,
    );
    Widget link(String label, VoidCallback? onTap) => PressableScale(
      onPressed: onTap,
      semanticLabel: label,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Text(label, style: style),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        link(restoring ? 'Restoring…' : 'Restore purchases', onRestore),
        link('Terms', () => unawaited(launchUrl(Brand.termsUrl))),
        link('Privacy', () => unawaited(launchUrl(Brand.privacyUrl))),
      ],
    );
  }
}
