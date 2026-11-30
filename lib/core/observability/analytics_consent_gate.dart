import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/observability/analytics_consent_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// On first launch, asks for consent to analytics, like a cookie banner.
/// It stays on screen until the user picks Accept or Deny: tapping outside
/// does nothing.
class AnalyticsConsentGate extends StatelessWidget {
  const AnalyticsConsentGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final asking = context.select<AnalyticsConsentCubit, bool>((c) => !c.asked);
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: asking,
          child: IgnorePointer(ignoring: asking, child: child),
        ),
        if (asking) const _ConsentPrompt(),
      ],
    );
  }
}

class _ConsentPrompt extends StatefulWidget {
  const _ConsentPrompt();

  @override
  State<_ConsentPrompt> createState() => _ConsentPromptState();
}

class _ConsentPromptState extends State<_ConsentPrompt> {
  bool _answering = false;

  Future<void> _answer({required bool accepted}) async {
    if (_answering) return; // one answer, even on a double tap
    setState(() => _answering = true);
    unawaited(AppHaptics.tap());
    await context.read<AnalyticsConsentCubit>().answer(accepted: accepted);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final still = MediaQuery.disableAnimationsOf(context);

    final card = GlassSurface(
      blur: true,
      shadow: true,
      borderRadius: const BorderRadius.all(Radius.circular(AppRadii.xxl)),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.privacy, size: 22, color: colors.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('We value your privacy', style: styles.title3),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'We use analytics to improve your experience with '
            '${Brand.appName}. Select Accept to allow us to collect app usage '
            'data, or Deny to continue without it. You can change this '
            'anytime in Profile.',
            style: styles.subheadline.copyWith(color: colors.label),
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            link: true,
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(
                launchUrl(
                  Brand.privacyUrl,
                  mode: LaunchMode.externalApplication,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Text(
                  'Privacy Policy',
                  style: styles.subheadline.copyWith(
                    color: colors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          // Same size and style: neither answer is pushed.
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Deny',
                  expanded: true,
                  onPressed: _answering ? null : () => _answer(accepted: false),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: AppButton(
                  label: 'Accept',
                  expanded: true,
                  onPressed: _answering ? null : () => _answer(accepted: true),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Blocks the app behind; tapping it does nothing.
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SingleChildScrollView(
                    child: Semantics(
                      scopesRoute: true,
                      namesRoute: true,
                      explicitChildNodes: true,
                      label: 'Privacy consent',
                      child: still
                          ? card
                          : TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: 1),
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeOutCubic,
                              builder: (context, t, child) => Opacity(
                                opacity: t,
                                child: Transform.translate(
                                  offset: Offset(0, 40 * (1 - t)),
                                  child: child,
                                ),
                              ),
                              child: card,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
