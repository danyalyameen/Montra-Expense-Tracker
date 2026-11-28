import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/motion/spring_curve.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/shell/presentation/glass_tab_bar.dart';
import 'package:flutter/widgets.dart';

/// The add menu, from the original app's layout (Income left, Transfer
/// on top, Expense right), animated as liquid:
///
/// * the bubbles bud off the add button like droplets: a "gooey" layer
///   (blur + alpha threshold) melts nearby circles together, so a liquid
///   bridge stretches between the button and each bubble before it snaps
///   free;
/// * each bubble flies out on a spring with a little overshoot, fanning out
///   along an arc, staggered one after another, with a soft haptic tick;
/// * the background blurs in progressively (not just a fade) and labels
///   slide in once their bubble has landed;
/// * closing is quicker and sucks the droplets back into the button. It is
///   interruptible: tapping again mid-flight reverses from where it is.
class AddMenuOverlay extends StatefulWidget {
  const AddMenuOverlay({
    required this.animation,
    required this.onDismiss,
    required this.onSelect,
    super.key,
  });

  final Animation<double> animation;
  final VoidCallback onDismiss;
  final ValueChanged<TransactionType> onSelect;

  /// Bubble target offsets from the add button's center.
  static const List<(TransactionType, Offset)> bubbles = [
    (TransactionType.income, Offset(-104, -96)),
    (TransactionType.transfer, Offset(0, -158)),
    (TransactionType.expense, Offset(104, -96)),
  ];

  static const double bubbleSize = 60;

  @override
  State<AddMenuOverlay> createState() => _AddMenuOverlayState();
}

class _AddMenuOverlayState extends State<AddMenuOverlay> {
  late final List<Animation<double>> _travel;
  late final List<Animation<double>> _labels;
  final Set<int> _ticked = {};

  @override
  void initState() {
    super.initState();
    final parent = widget.animation;
    _travel = [
      for (var i = 0; i < AddMenuOverlay.bubbles.length; i++)
        CurvedAnimation(
          parent: parent,
          curve: Interval(i * 0.1, 0.72 + i * 0.1, curve: SpringCurve.bouncy),
          reverseCurve: Interval(0, 0.85 - i * 0.1, curve: Curves.easeInCubic),
        ),
    ];
    _labels = [
      for (var i = 0; i < AddMenuOverlay.bubbles.length; i++)
        CurvedAnimation(
          parent: parent,
          curve: Interval(
            0.45 + i * 0.1,
            0.8 + i * 0.06,
            curve: Curves.easeOut,
          ),
          reverseCurve: const Interval(0.6, 1, curve: Curves.easeIn),
        ),
    ];
    parent.addListener(_tick);
  }

  @override
  void dispose() {
    widget.animation.removeListener(_tick);
    super.dispose();
  }

  /// A soft haptic as each droplet snaps free of the button.
  void _tick() {
    final animation = widget.animation;
    if (animation.status != AnimationStatus.forward) {
      if (animation.value == 0) _ticked.clear();
      return;
    }
    for (var i = 0; i < _travel.length; i++) {
      if (!_ticked.contains(i) && _travel[i].value > 0.55) {
        _ticked.add(i);
        unawaited(AppHaptics.soft());
      }
    }
  }

  /// Position of bubble [i] at travel progress [p]: out along a fan-shaped
  /// arc, so the outer bubbles swing out rather than slide straight.
  static Offset _offsetAt(int i, double p) {
    final target = AddMenuOverlay.bubbles[i].$2;
    final sweep = target.dx.sign * 0.45 * (1 - p.clamp(0, 1));
    final cosA = math.cos(sweep);
    final sinA = math.sin(sweep);
    final scaled = target * p;
    return Offset(
      scaled.dx * cosA - scaled.dy * sinA,
      scaled.dx * sinA + scaled.dy * cosA,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final origin = Offset(
      size.width / 2,
      size.height - GlassTabBar.addCenterFromBottom(context),
    );
    final colors = context.colors;
    const half = AddMenuOverlay.bubbleSize / 2;

    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final t = widget.animation.value;
        final progress = [for (final a in _travel) a.value];

        return Stack(
          children: [
            // Background: blur and tint grow with the menu.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12 * t, sigmaY: 12 * t),
                    child: ColoredBox(
                      color: colors.background.withValues(alpha: 0.55 * t),
                    ),
                  ),
                ),
              ),
            ),
            // Liquid: circles melted together by blur + alpha threshold.
            Positioned.fill(
              child: IgnorePointer(
                child: GooLayer(
                  origin: origin,
                  baseColor: colors.accent,
                  baseRadius: half * (0.7 + 0.3 * t),
                  droplets: [
                    for (var i = 0; i < progress.length; i++)
                      (
                        center: origin + _offsetAt(i, progress[i]),
                        radius:
                            half * (0.45 + 0.55 * progress[i].clamp(0, 1.2)),
                        color:
                            AddMenuOverlay.bubbles[i].$1.headerGradient.first,
                      ),
                  ],
                ),
              ),
            ),
            // Crisp bubbles fade in over the liquid as they settle.
            for (var i = 0; i < progress.length; i++)
              _positionedBubble(
                index: i,
                center: origin + _offsetAt(i, progress[i]),
                crispness: ((progress[i] - 0.35) / 0.45).clamp(0.0, 1.0),
                label: _labels[i].value,
              ),
          ],
        );
      },
    );
  }

  Widget _positionedBubble({
    required int index,
    required Offset center,
    required double crispness,
    required double label,
  }) {
    final type = AddMenuOverlay.bubbles[index].$1;
    const width = 96.0;
    return Positioned(
      left: center.dx - width / 2,
      top: center.dy - AddMenuOverlay.bubbleSize / 2,
      width: width,
      child: IgnorePointer(
        ignoring: crispness < 0.6,
        child: _Bubble(
          type: type,
          crispness: crispness,
          label: label,
          onTap: () => widget.onSelect(type),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.type,
    required this.crispness,
    required this.label,
    required this.onTap,
  });

  final TransactionType type;

  /// 0 = still liquid, 1 = a crisp glossy bubble.
  final double crispness;

  /// Label reveal progress.
  final double label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gradient = type.headerGradient;
    const size = AddMenuOverlay.bubbleSize;
    return PressableScale(
      onPressed: onTap,
      semanticLabel: 'Add ${type.label.toLowerCase()}',
      pressedScale: 0.88,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: crispness,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradient,
                ),
                border: Border.all(color: const Color(0x73FFFFFF), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: gradient.last.withValues(alpha: 0.45 * crispness),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Specular glint on the droplet.
                  Positioned(
                    top: 7,
                    left: 12,
                    child: Container(
                      width: 22,
                      height: 10,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x80FFFFFF), Color(0x00FFFFFF)],
                        ),
                      ),
                    ),
                  ),
                  Transform.scale(
                    scale: 0.6 + 0.4 * crispness,
                    child: Icon(
                      type.icon,
                      color: const Color(0xFFFFFFFF),
                      size: 26,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Opacity(
            opacity: label.clamp(0, 1),
            child: Transform.translate(
              offset: Offset(0, 8 * (1 - label)),
              child: Text(
                type.label,
                style: context.textStyles.footnote.copyWith(
                  color: context.colors.label,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef Droplet = ({Offset center, double radius, Color color});

/// Draws circles and melts them together like liquid: a blur spreads each
/// circle's alpha, and a steep alpha threshold turns the overlap back into a
/// sharp edge, so close circles join with a smooth bridge.
class GooLayer extends StatelessWidget {
  const GooLayer({
    required this.origin,
    required this.baseColor,
    required this.baseRadius,
    required this.droplets,
    super.key,
  });

  final Offset origin;
  final Color baseColor;
  final double baseRadius;
  final List<Droplet> droplets;

  // Alpha' = 22 * alpha - 9 (normalized): a sharp edge where blurred
  // alpha crosses ~0.41. Translation is in 0–255 units.
  static const List<double> _threshold = [
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 22, -9 * 255, //
  ];

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(_threshold),
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: CustomPaint(
          size: Size.infinite,
          painter: _GooPainter(origin, baseColor, baseRadius, droplets),
        ),
      ),
    );
  }
}

class _GooPainter extends CustomPainter {
  const _GooPainter(
    this.origin,
    this.baseColor,
    this.baseRadius,
    this.droplets,
  );

  final Offset origin;
  final Color baseColor;
  final double baseRadius;
  final List<Droplet> droplets;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas.drawCircle(origin, baseRadius, paint..color = baseColor);
    for (final drop in droplets) {
      if (drop.radius <= 0) continue;
      canvas.drawCircle(drop.center, drop.radius, paint..color = drop.color);
    }
  }

  @override
  bool shouldRepaint(_GooPainter old) => true;
}
