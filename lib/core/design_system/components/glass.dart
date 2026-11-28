import 'dart:ui' show ImageFilter;

import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/widgets.dart';

/// A pane of frosted glass: translucent tint, a top sheen and a specular
/// edge that catches light at the top-left.
///
/// [blur] adds a real backdrop blur. It is costly, so use it only for
/// surfaces that float over moving content (tab bar, top bars, sheets);
/// cards on the static ambient background look the same without it. With
/// the system's high-contrast setting the glass becomes solid.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadii.xl)),
    this.padding = EdgeInsets.zero,
    this.blur = false,
    this.tint,
    this.shadow = false,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final bool blur;

  /// Overrides the default glass tint.
  final Color? tint;

  /// A soft drop shadow, for surfaces that float.
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final solid = MediaQuery.maybeHighContrastOf(context) ?? false;
    final fill = solid ? colors.backgroundElevated : (tint ?? colors.glassTint);
    final sheen = Color.alphaBlend(
      colors.glassHighlight.withValues(
        alpha: context.appTheme.isDark ? 0.06 : 0.25,
      ),
      fill,
    );

    Widget surface = CustomPaint(
      foregroundPainter: _GlassEdgePainter(
        borderRadius: borderRadius,
        highlight: colors.glassHighlight,
        edge: colors.glassBorder,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [sheen, fill],
            stops: const [0, 0.55],
          ),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );

    if (blur && !solid) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: surface,
        ),
      );
    }

    if (shadow) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 28,
              spreadRadius: -6,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: surface,
      );
    }
    return surface;
  }
}

class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({
    required this.borderRadius,
    required this.highlight,
    required this.edge,
  });

  final BorderRadius borderRadius;
  final Color highlight;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(0.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          highlight,
          edge,
          edge.withValues(alpha: edge.a * 0.4),
          highlight.withValues(alpha: highlight.a * 0.5),
        ],
        stops: const [0, 0.3, 0.7, 1],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.borderRadius != borderRadius ||
      old.highlight != highlight ||
      old.edge != edge;
}

/// Full-screen backdrop: the base color with soft color glows, so glass
/// surfaces above it pick up color. Static, so it costs nothing per frame.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({this.child, super.key});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ColoredBox(
      color: colors.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _AmbientPainter(
                colors.ambientA,
                colors.ambientB,
                colors.ambientC,
              ),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter(this.a, this.b, this.c);

  final Color a;
  final Color b;
  final Color c;

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final paint = Paint()
      ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final unit = w < h ? w : h;
    _glow(canvas, Offset(w * 0.08, h * 0.02), unit * 0.85, a);
    _glow(canvas, Offset(w * 0.98, h * 0.22), unit * 0.7, b);
    _glow(canvas, Offset(w * 0.25, h * 1.02), unit * 0.95, c);
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.a != a || old.b != b || old.c != c;
}
