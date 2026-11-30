import 'dart:async';
import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A wheel of names that spins and lands on [landOn] (chosen by the
/// server, so the result is fair and the same for everyone). It ticks as
/// it passes each name, like a real wheel. Call [SpinWheelState.spin].
class SpinWheel extends StatefulWidget {
  const SpinWheel({
    required this.names,
    this.onStopped,
    this.size = 280,
    super.key,
  });

  final List<String> names;
  final ValueChanged<int>? onStopped;
  final double size;

  @override
  State<SpinWheel> createState() => SpinWheelState();
}

class SpinWheelState extends State<SpinWheel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );
  double _from = 0;
  double _to = 0;
  int _lastTick = -1;

  double get _angle =>
      _from + (_to - _from) * Curves.easeOutQuart.transform(_c.value);

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
  }

  void _tick() {
    final n = widget.names.length;
    if (n == 0) return;
    final seg = (_angle / (2 * math.pi / n)).floor();
    if (seg != _lastTick) {
      _lastTick = seg;
      unawaited(HapticFeedback.selectionClick());
    }
  }

  /// Spins five turns and lands with [index] under the pointer.
  Future<void> spin(int index) async {
    final n = widget.names.length;
    final seg = 2 * math.pi / n;
    // Segment i spans [i*seg, (i+1)*seg) clockwise from the top; the
    // pointer is at the top, so rotate back by the segment's middle.
    final jitter = (math.Random().nextDouble() - 0.5) * seg * 0.6;
    final target = -(index + 0.5) * seg + jitter;
    final current = _angle % (2 * math.pi);
    _from = current;
    _to = target - 2 * math.pi * 5;
    while (_to > _from - 2 * math.pi * 5) {
      _to -= 2 * math.pi;
    }
    if (Motion.isReduced(context)) {
      _c.value = 1;
    } else {
      await _c.forward(from: 0);
    }
    unawaited(AppHaptics.success());
    widget.onStopped?.call(index);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const List<Color> _palette = [
    Color(0xFF0C7D6D),
    Color(0xFFF59E0B),
    Color(0xFF6366F1),
    Color(0xFFEF4444),
    Color(0xFF22B573),
    Color(0xFFEC4899),
    Color(0xFF0EA5E9),
    Color(0xFF8B5CF6),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Wheel with ${widget.names.join(', ')}',
      child: SizedBox(
        width: widget.size,
        height: widget.size + 18,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              top: 18,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Transform.rotate(
                  angle: _angle,
                  child: CustomPaint(
                    size: Size.square(widget.size),
                    painter: _WheelPainter(
                      names: widget.names,
                      palette: _palette,
                      rim: colors.backgroundElevated,
                      textStyle: context.textStyles.callout.copyWith(
                        color: const Color(0xFFFFFFFF),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // The pointer.
            CustomPaint(
              size: const Size(28, 30),
              painter: _PointerPainter(colors.label),
            ),
          ],
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter({
    required this.names,
    required this.palette,
    required this.rim,
    required this.textStyle,
  });

  final List<String> names;
  final List<Color> palette;
  final Color rim;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final n = names.length;
    if (n == 0) return;
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final seg = 2 * math.pi / n;
    final rect = Rect.fromCircle(center: c, radius: r - 6);
    for (var i = 0; i < n; i++) {
      // Starts at the top (-π/2), clockwise.
      final start = -math.pi / 2 + i * seg;
      canvas.drawArc(
        rect,
        start,
        seg,
        true,
        Paint()..color = palette[i % palette.length],
      );
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(start + seg / 2);
      final name = names[i].length > 12
          ? '${names[i].substring(0, 11)}…'
          : names[i];
      final tp = TextPainter(
        text: TextSpan(text: name, style: textStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: r * 0.7);
      tp.paint(canvas, Offset(r * 0.25, -tp.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(
      c,
      r - 3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = rim,
    );
    canvas.drawCircle(c, 18, Paint()..color = rim);
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.names != names;
}

class _PointerPainter extends CustomPainter {
  _PointerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawShadow(path, const Color(0xFF000000), 3, false);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PointerPainter old) => old.color != color;
}
