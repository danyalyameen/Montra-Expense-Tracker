import 'dart:async';
import 'dart:math' as math;

import 'package:expense_tracker/core/config/brand.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tilly brand colors, the same in light and dark mode.
abstract final class TillyBrand {
  static const Color top = Color(0xFF0E8F7D);
  static const Color bottom = Color(0xFF0A6B5E);

  /// The launch screen color (android/.../colors.xml `brand_splash`).
  static const Color splash = Color(0xFF0C7D6D);
}

/// How far each part of the mark is drawn, 0 to 1. Lets the intro build
/// the logo piece by piece; [TillyLogoPainter.complete] is the finished mark.
@immutable
class TillyLogoProgress {
  const TillyLogoProgress({
    this.ring = const [1, 1, 1],
    this.stem = 1,
    this.bar = 1,
  });

  /// One value per ring segment.
  final List<double> ring;
  final double stem;
  final double bar;
}

/// The Tilly mark: a budget ring in three segments around a T whose
/// crossbar rises to the right. Same geometry as tool/brand/tilly_logo.py
/// (a 1024 grid), so the app, the icon and the store art always match.
class TillyLogoPainter extends CustomPainter {
  const TillyLogoPainter({
    this.progress = const TillyLogoProgress(),
    this.color = const Color(0xFFFFFFFF),
  });

  final TillyLogoProgress progress;
  final Color color;

  static const double _ringRadius = 296;
  static const double _ringWidth = 76;
  static const List<(double, double, double)> _segments = [
    (-78, 138, 1),
    (158, 214, 0.6),
    (232, 262, 0.32),
  ];

  /// The mark spans 512 ± 340 on the grid.
  static const double _extent = 680;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / _extent;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(s)
      ..translate(-512, -512);

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ringWidth
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _segments.length; i++) {
      final t = progress.ring[i].clamp(0.0, 1.0);
      if (t <= 0) continue;
      final (from, to, opacity) = _segments[i];
      ring.color = color.withValues(alpha: color.a * opacity);
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(512, 512), radius: _ringRadius),
        from * math.pi / 180,
        (to - from) * t * math.pi / 180,
        false,
        ring,
      );
    }

    final fill = Paint()..color = color;
    // The stem grows up from its foot.
    final stem = progress.stem.clamp(0.0, 1.0);
    if (stem > 0) {
      const bottom = 646.0;
      final top = bottom - (bottom - 440) * stem;
      canvas.drawRRect(
        RRect.fromLTRBR(475, top, 553, bottom, const Radius.circular(24)),
        fill,
      );
    }

    // The crossbar drops into place and settles at its rising angle.
    final bar = progress.bar;
    if (bar > 0) {
      final opacity = bar.clamp(0.0, 1.0);
      canvas
        ..save()
        ..translate(514, 425 - 70 * (1 - bar))
        ..rotate((-7 - 14 * (1 - bar)) * math.pi / 180);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 252, height: 74),
          const Radius.circular(24),
        ),
        Paint()..color = color.withValues(alpha: color.a * opacity),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TillyLogoPainter old) =>
      old.progress != progress || old.color != color;
}

/// The finished mark, for headers and empty states.
class TillyLogo extends StatelessWidget {
  const TillyLogo({
    this.size = 64,
    this.color = const Color(0xFFFFFFFF),
    super.key,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: Brand.appName,
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: TillyLogoPainter(color: color),
    ),
  );
}

/// Plays the logo animation over the app on a cold start, on the same teal
/// as the launch screen, then reveals the app. A tap skips it; with reduce
/// motion on it only fades.
class TillyLogoIntro extends StatefulWidget {
  const TillyLogoIntro({required this.child, this.enabled = true, super.key});

  final Widget child;
  final bool enabled;

  static const Duration duration = Duration(milliseconds: 1800);

  @override
  State<TillyLogoIntro> createState() => _TillyLogoIntroState();
}

class _TillyLogoIntroState extends State<TillyLogoIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: TillyLogoIntro.duration,
  );
  late bool _showing = widget.enabled;

  @override
  void initState() {
    super.initState();
    if (!_showing) return;
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _showing = false);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Reduce motion: the finished logo, then a short fade.
      if (MediaQuery.disableAnimationsOf(context)) _c.value = _exitStart;
      unawaited(_c.forward());
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const double _exitStart = 0.8;

  void _skip() {
    if (_c.value < _exitStart) {
      _c.value = _exitStart;
      unawaited(_c.forward());
    }
  }

  double _span(double begin, double end, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_c.value - begin) / (end - begin)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (!_showing) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: widget.child),
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final exit = _span(_exitStart, 1, Curves.easeInCubic);
            final progress = TillyLogoProgress(
              ring: [_span(0, 0.40), _span(0.08, 0.44), _span(0.14, 0.48)],
              stem: _span(0.24, 0.50),
              bar: _span(0.40, 0.66, Curves.easeOutBack),
            );
            final word = _span(0.52, 0.74);
            return IgnorePointer(
              ignoring: exit > 0.5,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _skip,
                child: Opacity(
                  opacity: 1 - exit,
                  child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle.light,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [TillyBrand.splash, TillyBrand.splash],
                        ),
                      ),
                      child: Center(
                        child: Transform.scale(
                          scale: (0.92 + 0.08 * _span(0, 0.6)) + 0.06 * exit,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CustomPaint(
                                size: const Size.square(132),
                                painter: TillyLogoPainter(progress: progress),
                              ),
                              const SizedBox(height: 22),
                              Opacity(
                                opacity: word,
                                child: Transform.translate(
                                  offset: Offset(0, 14 * (1 - word)),
                                  child: const Text(
                                    Brand.appName,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 36,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.8,
                                      color: Color(0xFFFFFFFF),
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
