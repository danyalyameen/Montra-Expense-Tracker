import 'dart:async';

import 'package:expense_tracker/core/config/brand.dart';
import 'package:expense_tracker/core/design_system/components/app_button.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/security/app_lock_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Covers the app with a lock screen while [AppLockCubit] is locked, and
/// tells it when the app leaves and comes back.
class AppLockGate extends StatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lock = context.read<AppLockCubit>();
    if (state == AppLifecycleState.paused) lock.appPaused();
    if (state == AppLifecycleState.resumed) lock.appResumed();
  }

  @override
  Widget build(BuildContext context) {
    final locked = context.select<AppLockCubit, bool>((c) => c.state.locked);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Hidden from screen readers and taps while locked.
        ExcludeSemantics(
          excluding: locked,
          child: IgnorePointer(ignoring: locked, child: widget.child),
        ),
        if (locked) const _LockScreen(),
      ],
    );
  }
}

class _LockScreen extends StatefulWidget {
  const _LockScreen();

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  @override
  void initState() {
    super.initState();
    // Ask straight away, as banking apps do.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(context.read<AppLockCubit>().unlock());
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return Material(
      type: MaterialType.transparency,
      child: AmbientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.accent.withValues(alpha: 0.14),
                  ),
                  child: Icon(AppIcons.lock, size: 40, color: colors.accent),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  '${Brand.appName} is locked',
                  textAlign: TextAlign.center,
                  style: styles.title2,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Use your fingerprint, face or phone PIN to open it.',
                  textAlign: TextAlign.center,
                  style: styles.subheadline,
                ),
                const Spacer(),
                AppButton(
                  label: 'Unlock',
                  icon: AppIcons.biometric,
                  expanded: true,
                  onPressed: () => context.read<AppLockCubit>().unlock(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
