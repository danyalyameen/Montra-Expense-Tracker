import 'dart:async';
import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// The app's single big celebration: a confetti burst in brand colors plus
/// a success haptic. Reserved for the biggest moments (upgrading to Pro,
/// finishing a month under budget) so it stays special.
///
/// With reduced motion, only the haptic plays.
abstract final class Celebration {
  /// Money coming in: greens and gold.
  static const List<Color> incomePalette = [
    Color(0xFF22B573),
    Color(0xFF0E7A4C),
    Color(0xFF34D399),
    Color(0xFFFBBF24),
    Color(0xFFF59E0B),
  ];

  /// Confetti over everything, from the root overlay so it keeps playing
  /// while the screen that triggered it closes. [palette] defaults to the
  /// app's colors.
  static void show(BuildContext context, {List<Color>? palette}) {
    unawaited(AppHaptics.success());
    if (Motion.isReduced(context)) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final colors = context.colors;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: ConfettiBurst(
          colors:
              palette ??
              [
                colors.accent,
                colors.income,
                colors.transfer,
                colors.warning,
                colors.expense,
              ],
          onCompleted: entry.remove,
        ),
      ),
    );
    overlay.insert(entry);
  }
}

/// A one-shot confetti animation that fills its parent.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    required this.colors,
    this.onCompleted,
    this.particleCount = 90,
    this.duration = const Duration(milliseconds: 1800),
    this.seed,
    super.key,
  });

  final List<Color> colors;
  final VoidCallback? onCompleted;
  final int particleCount;
  final Duration duration;

  /// Fixed seed for deterministic tests and screenshots.
  final int? seed;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) widget.onCompleted?.call();
        });

  late final List<_Particle> _particles = _generate();

  List<_Particle> _generate() {
    final random = math.Random(widget.seed);
    double between(double min, double max) =>
        min + random.nextDouble() * (max - min);
    return List.generate(widget.particleCount, (index) {
      // Two cannons at the bottom corners firing up and inwards; gravity
      // brings the pieces back down past the bottom edge.
      final fromLeft = index.isEven;
      return _Particle(
        originX: fromLeft ? between(-0.02, 0.08) : between(0.92, 1.02),
        originY: between(1, 1.05),
        velocityX: (fromLeft ? 1 : -1) * between(0.1, 0.45),
        velocityY: between(-2.4, -1.5),
        spin: between(-10, 10),
        size: between(7, 12),
        aspect: between(0.45, 1),
        isCircle: random.nextInt(4) == 0,
        color: widget.colors[random.nextInt(widget.colors.length)],
      );
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(_controller.forward());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ConfettiPainter(_particles, _controller),
      ),
    );
  }
}

class _Particle {
  const _Particle({
    required this.originX,
    required this.originY,
    required this.velocityX,
    required this.velocityY,
    required this.spin,
    required this.size,
    required this.aspect,
    required this.isCircle,
    required this.color,
  });

  /// Start position as a fraction of the canvas.
  final double originX;
  final double originY;

  /// Initial velocity in canvas heights per second.
  final double velocityX;
  final double velocityY;

  /// Rotation speed in radians per second.
  final double spin;
  final double size;
  final double aspect;
  final bool isCircle;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.particles, this.animation) : super(repaint: animation);

  final List<_Particle> particles;
  final Animation<double> animation;

  static const double _gravity = 1.2;
  static const double _drag = 0.8;

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = animation.value * 1.8;
    // Fade out over the last quarter.
    final opacity = (1 - (animation.value - 0.75) / 0.25).clamp(0.0, 1.0);
    final paint = Paint();
    final unit = size.height;
    // Distance travelled under air drag: velocity * (1 - e^(-k t)) / k.
    final dragFactor = (1 - math.exp(-_drag * seconds)) / _drag;
    final fall = 0.5 * _gravity * seconds * seconds;

    for (final p in particles) {
      final x = p.originX * size.width + p.velocityX * unit * dragFactor;
      final y = (p.originY + p.velocityY * dragFactor + fall) * unit;
      if (y > size.height + 20) continue;

      paint.color = p.color.withValues(alpha: opacity);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.spin * seconds);
      if (p.isCircle) {
        canvas.drawCircle(Offset.zero, p.size * 0.4, paint);
      } else {
        // Squash the width over time so paper pieces seem to tumble.
        final flip = math.cos(seconds * p.spin * 0.7);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size * flip.abs().clamp(0.15, 1.0),
            height: p.size * p.aspect,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.particles != particles;
}
