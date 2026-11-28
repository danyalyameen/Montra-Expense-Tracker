import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/widgets.dart';

/// Loading placeholder shaped like the content it replaces, used instead of
/// a spinner. A soft shimmer sweeps across all bones inside it; with reduced
/// motion the bones stay still.
///
/// ```dart
/// Skeleton(child: Column(children: [SkeletonBox(height: 20), ...]))
/// ```
class Skeleton extends StatefulWidget {
  const Skeleton({required this.child, super.key});

  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.isReduced(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = colors.label.withValues(alpha: 0.07);
    final highlight = colors.label.withValues(alpha: 0.14);
    final bones = _SkeletonColor(color: base, child: widget.child);

    return Semantics(
      container: true,
      label: 'Loading',
      excludeSemantics: true,
      child: Motion.isReduced(context)
          ? bones
          : AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                // Sweep a highlight band from left to right.
                final t = _controller.value * 3 - 1;
                return ShaderMask(
                  blendMode: BlendMode.srcATop,
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [base, highlight, base],
                    stops: const [0.35, 0.5, 0.65],
                    begin: Alignment(-1 + t, 0),
                    end: Alignment(1 + t, 0),
                  ).createShader(bounds),
                  child: child,
                );
              },
              child: bones,
            ),
    );
  }
}

class _SkeletonColor extends InheritedWidget {
  const _SkeletonColor({required this.color, required super.child});

  final Color color;

  @override
  bool updateShouldNotify(_SkeletonColor oldWidget) => color != oldWidget.color;
}

/// A single rounded placeholder shape inside a [Skeleton].
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    this.width,
    this.height = 16,
    this.radius = AppRadii.sm,
    super.key,
  });

  /// A circle, e.g. for an avatar or category icon.
  const SkeletonBox.circle({required double size, super.key})
    : width = size,
      height = size,
      radius = AppRadii.pill;

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final color =
        context.dependOnInheritedWidgetOfExactType<_SkeletonColor>()?.color ??
        context.colors.label.withValues(alpha: 0.07);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder for one row of a transaction-style list.
class SkeletonListTile extends StatelessWidget {
  const SkeletonListTile({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          SkeletonBox.circle(size: 44),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 140, height: 14),
                SizedBox(height: AppSpacing.sm),
                SkeletonBox(width: 90, height: 12),
              ],
            ),
          ),
          SizedBox(width: AppSpacing.md),
          SkeletonBox(width: 64, height: 16),
        ],
      ),
    );
  }
}
