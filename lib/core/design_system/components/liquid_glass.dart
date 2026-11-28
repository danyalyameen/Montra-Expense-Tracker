import 'dart:ui' show ImageFilter;

import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Liquid glass: a clear, lens-like material for controls that float above
/// content (the tab bar, the add button, top bars).
///
/// Unlike frosted [GlassSurface], it stays mostly transparent and *bends*
/// what is behind it:
/// 1. Lensing: the backdrop is magnified slightly, like looking through a
///    thick pane, so content shifts as it passes underneath.
/// 2. Vibrancy: a light blur plus a saturation boost.
/// 3. Specular light: a bright rim catching light from the top-left, an
///    inner glow, and a soft shade along the bottom for thickness.
///
/// Built only from backdrop filters every renderer supports (Skia and
/// Impeller). With the system's high-contrast setting it turns solid.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.lens = 1.06,
    this.blur = 4,
    this.tint,
    this.shadow = true,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// Backdrop magnification; 1 disables lensing.
  final double lens;

  /// Backdrop blur sigma. Liquid glass stays clear, so keep this low.
  final double blur;

  /// Overrides the default clear tint, e.g. for a colored button.
  final Color? tint;
  final bool shadow;

  // Saturation 1.5 matrix (Rec. 709 luma weights), for iOS-like vibrancy.
  static const List<double> _vibrancy = [
    1.393, -0.358, -0.036, 0, 0, //
    -0.107, 1.142, -0.036, 0, 0, //
    -0.107, -0.358, 1.464, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  @override
  Widget build(BuildContext context) {
    final theme = context.appTheme;
    final colors = theme.colors;
    final solid = MediaQuery.maybeHighContrastOf(context) ?? false;

    final fill =
        tint ??
        (theme.isDark ? const Color(0x14FFFFFF) : const Color(0x40FFFFFF));

    final layers = Stack(
      fit: StackFit.passthrough,
      children: [
        if (!solid && lens > 1)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => RawMagnifier(
                size: constraints.biggest,
                magnificationScale: lens,
                decoration: MagnifierDecoration(
                  shape: RoundedRectangleBorder(borderRadius: borderRadius),
                ),
              ),
            ),
          ),
        if (!solid)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.compose(
                  outer: const ColorFilter.matrix(_vibrancy),
                  inner: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        // Tint, inner glow and bottom shade.
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              color: solid ? colors.backgroundElevated : fill,
              gradient: solid
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.alphaBlend(
                          Color(theme.isDark ? 0x1FFFFFFF : 0x66FFFFFF),
                          fill,
                        ),
                        fill,
                        Color.alphaBlend(
                          Color(theme.isDark ? 0x33000000 : 0x0D000000),
                          fill,
                        ),
                      ],
                      stops: const [0, 0.45, 1],
                    ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _SpecularPainter(
                borderRadius: borderRadius,
                dark: theme.isDark,
              ),
            ),
          ),
        ),
        child,
      ],
    );

    if (!shadow) return layers;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 30,
            spreadRadius: -4,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: layers,
    );
  }
}

/// Bright rim strongest at the top-left (the light source), a fainter echo
/// at the bottom-right, and a small glint near the top-left corner.
class _SpecularPainter extends CustomPainter {
  const _SpecularPainter({required this.borderRadius, required this.dark});

  final BorderRadius borderRadius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);
    final bright = Color(dark ? 0x99FFFFFF : 0xF2FFFFFF);
    final faint = Color(dark ? 0x14FFFFFF : 0x33FFFFFF);

    // Outer rim.
    canvas.drawRRect(
      rrect.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            bright,
            faint,
            faint,
            bright.withValues(alpha: bright.a * 0.55),
          ],
          stops: const [0, 0.35, 0.65, 1],
        ).createShader(rect),
    );

    // Inner rim, offset inwards, gives the edge visible thickness.
    canvas.drawRRect(
      rrect.deflate(2.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(dark ? 0x26FFFFFF : 0x80FFFFFF),
            const Color(0x00FFFFFF),
          ],
          stops: const [0, 0.4],
        ).createShader(rect),
    );

    // Glint near the top-left corner.
    final glintCenter = Offset(
      size.shortestSide * 0.45,
      size.shortestSide * 0.22,
    );
    final glintRadius = size.shortestSide * 0.5;
    canvas
      ..save()
      ..clipRRect(rrect)
      ..drawCircle(
        glintCenter,
        glintRadius,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  Color(dark ? 0x1FFFFFFF : 0x59FFFFFF),
                  const Color(0x00FFFFFF),
                ],
              ).createShader(
                Rect.fromCircle(center: glintCenter, radius: glintRadius),
              ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_SpecularPainter old) =>
      old.borderRadius != borderRadius || old.dark != dark;
}
