import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// One person on the wheel.
final class WheelEntry {
  const WheelEntry({required this.name, this.picture});

  final String name;

  /// Their picture saved on the phone, when you may see it.
  final String? picture;
}

/// A game-show wheel: a frame of bulbs that chase while it spins, people's
/// pictures on their slices, and a flapper that clicks against the pegs.
/// It winds back a little before it goes, slows down for real, and the
/// chosen slice lights up when it stops.
///
/// The result comes from the server ([SpinWheelState.spin] is told where
/// to land), so it is fair and the same on everyone's phone.
class SpinWheel extends StatefulWidget {
  const SpinWheel({
    required this.entries,
    this.onStopped,
    this.size = 300,
    super.key,
  });

  final List<WheelEntry> entries;
  final ValueChanged<int>? onStopped;
  final double size;

  @override
  State<SpinWheel> createState() => SpinWheelState();
}

class SpinWheelState extends State<SpinWheel> with TickerProviderStateMixin {
  static const Duration _spinTime = Duration(milliseconds: 5200);

  /// The first part of the spin winds back before the release.
  static const double _windUp = 0.07;

  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: _spinTime,
  );
  late final AnimationController _win = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  double _from = 0;
  double _to = 0;
  int _lastPeg = 0;
  int? _winner;

  double get _segment => 2 * math.pi / math.max(widget.entries.length, 1);

  double get _angle {
    final t = _spin.value;
    const back = 0.22; // radians against the spin, before the release
    if (t < _windUp) {
      return _from + back * Curves.easeOutCubic.transform(t / _windUp);
    }
    final u = (t - _windUp) / (1 - _windUp);
    return _from +
        back +
        (_to - _from - back) * Curves.easeOutQuart.transform(u);
  }

  /// How far the flapper is bent by the nearest peg, -1 to 1.
  double get _flap {
    if (!_spin.isAnimating && _spin.value == 0) return 0;
    final pos = -_angle / _segment;
    final frac = pos - pos.floorToDouble();
    if (frac > 0.8) return (frac - 0.8) / 0.2; // a peg pushes it
    if (frac < 0.12) return 1 - frac / 0.12; // and it snaps back
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _spin.addListener(_tick);
  }

  void _tick() {
    final peg = (-_angle / _segment).floor();
    if (peg != _lastPeg) {
      _lastPeg = peg;
      unawaited(HapticFeedback.selectionClick());
    }
  }

  /// Winds up, spins about six turns and lands with [index] under the
  /// pointer, a little off-centre like a real wheel.
  Future<void> spin(int index) async {
    final seg = _segment;
    final jitter = (math.Random().nextDouble() - 0.5) * seg * 0.55;
    final target = -(index + 0.5) * seg + jitter;
    _from = _angle % (2 * math.pi);
    _to = target - 2 * math.pi * 6;
    while (_to > _from - 2 * math.pi * 6) {
      _to -= 2 * math.pi;
    }
    _lastPeg = (-_from / seg).floor();
    setState(() => _winner = null);
    _win.reset();
    if (Motion.isReduced(context)) {
      _spin.value = 1;
    } else {
      await _spin.forward(from: 0);
    }
    if (!mounted) return;
    setState(() => _winner = index);
    unawaited(AppHaptics.success());
    if (Motion.isReduced(context)) {
      _win.value = 1;
    } else {
      unawaited(_win.forward(from: 0));
    }
    widget.onStopped?.call(index);
  }

  @override
  void dispose() {
    _spin.dispose();
    _win.dispose();
    super.dispose();
  }

  static const List<Color> palette = [
    Color(0xFF0FA38F),
    Color(0xFFF5A524),
    Color(0xFF6D5EF5),
    Color(0xFFEF5A5A),
    Color(0xFF2BB673),
    Color(0xFFE7559B),
    Color(0xFF1FA7E0),
    Color(0xFF9B6BF2),
  ];

  /// Two neighbours never share a colour, including the last and first.
  static Color colorFor(int i, int n) {
    final c = palette[i % palette.length];
    if (n > 1 && i == n - 1 && c == palette[0]) return palette[1];
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final n = entries.length;
    final size = widget.size;
    final frame = size * 0.075;
    final inner = size - frame * 2;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const pointerHeight = 46.0;

    return Semantics(
      label: _winner == null
          ? 'Wheel with ${entries.map((e) => e.name).join(', ')}'
          : 'The wheel chose ${entries[_winner!].name}',
      child: SizedBox(
        width: size,
        height: size + pointerHeight / 2,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Frame and bulbs (fixed, they do not turn).
            Positioned(
              top: pointerHeight / 2,
              left: 0,
              child: AnimatedBuilder(
                animation: Listenable.merge([_spin, _win]),
                builder: (context, _) => CustomPaint(
                  size: Size.square(size),
                  painter: _FramePainter(
                    thickness: frame,
                    dark: dark,
                    spinning: _spin.isAnimating,
                    spin: _spin.value,
                    win: _winner == null ? null : _win.value,
                  ),
                ),
              ),
            ),
            // The turning wheel: slices, names and pictures.
            Positioned(
              top: pointerHeight / 2 + frame,
              left: frame,
              child: AnimatedBuilder(
                animation: Listenable.merge([_spin, _win]),
                builder: (context, child) => Transform.rotate(
                  angle: _angle,
                  child: CustomPaint(
                    size: Size.square(inner),
                    painter: _SlicesPainter(
                      count: n,
                      winner: _winner,
                      win: _win.value,
                    ),
                    child: child,
                  ),
                ),
                child: SizedBox.square(
                  dimension: inner,
                  child: Stack(
                    children: [
                      for (var i = 0; i < n; i++)
                        _Label(
                          entry: entries[i],
                          index: i,
                          count: n,
                          radius: inner / 2,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            // The hub.
            Positioned(
              top: pointerHeight / 2 + size / 2 - size * 0.11,
              left: size / 2 - size * 0.11,
              child: _Hub(size: size * 0.22, dark: dark),
            ),
            // The flapper, bent by the pegs as they pass.
            Positioned(
              top: pointerHeight / 2 - pointerHeight * 0.55,
              left: size / 2 - 16,
              child: AnimatedBuilder(
                animation: _spin,
                builder: (context, _) => Transform.rotate(
                  alignment: const Alignment(0, -0.6),
                  angle: _flap * 0.42,
                  child: const CustomPaint(
                    size: Size(32, pointerHeight),
                    painter: _PointerPainter(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A person's picture (or initials) and first name along their slice,
/// reading outwards from the hub.
class _Label extends StatelessWidget {
  const _Label({
    required this.entry,
    required this.index,
    required this.count,
    required this.radius,
  });

  final WheelEntry entry;
  final int index;
  final int count;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final seg = 2 * math.pi / count;
    // Slice i is centred on this angle, clockwise from the top.
    final mid = -math.pi / 2 + (index + 0.5) * seg;
    final badge = (radius * seg * 0.4).clamp(22.0, 36.0);
    final first = entry.name.trim().split(RegExp(r'\s+')).first;
    final color = SpinWheelState.colorFor(index, count);
    final length = radius * 0.68;

    return Positioned.fill(
      child: Transform.rotate(
        angle: mid,
        child: Center(
          child: Transform.translate(
            offset: Offset(radius * 0.28 + length / 2, 0),
            child: SizedBox(
              width: length,
              height: badge + 4,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: const Color(0xFFFFFFFF),
                        fontSize: count > 6 ? 11 : 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        shadows: const [
                          Shadow(color: Color(0x55000000), blurRadius: 3),
                        ],
                      ),
                    ),
                  ),
                  // The picture stays upright-ish: it faces the rim.
                  Transform.rotate(
                    angle: math.pi / 2,
                    child: _Badge(entry: entry, size: badge, color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.entry, required this.size, required this.color});

  final WheelEntry entry;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final picture = entry.picture;
    final initials = entry.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFFFFFFFF),
        boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
      ),
      child: ClipOval(
        child: picture != null
            ? Image.file(
                File(picture),
                fit: BoxFit.cover,
                cacheWidth: (size * 3).round(),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => _initials(initials),
              )
            : _initials(initials),
      ),
    );
  }

  Widget _initials(String text) => ColoredBox(
    color: color.withValues(alpha: 0.18),
    child: Center(
      child: Text(
        text,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: color,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _Hub extends StatelessWidget {
  const _Hub({required this.size, required this.dark});

  final double size;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFFFFFF), Color(0xFFE6EAF0)],
        ),
        border: Border.all(color: const Color(0xFFFFD66B), width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: size * 0.56,
          height: size * 0.56,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF22C3A8), Color(0xFF0B7A6A)],
            ),
          ),
          child: Icon(
            AppIcons.star,
            size: size * 0.28,
            color: const Color(0xFFFFFFFF),
          ),
        ),
      ),
    );
  }
}

/// The slices, pegs between them, and the winner's glow.
class _SlicesPainter extends CustomPainter {
  _SlicesPainter({
    required this.count,
    required this.winner,
    required this.win,
  });

  final int count;
  final int? winner;
  final double win;

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0) return;
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final seg = 2 * math.pi / count;
    final rect = Rect.fromCircle(center: c, radius: r);
    final glow = winner == null ? 0.0 : Curves.easeOut.transform(win);

    for (var i = 0; i < count; i++) {
      final start = -math.pi / 2 + i * seg;
      final base = SpinWheelState.colorFor(i, count);
      final light = Color.lerp(base, const Color(0xFFFFFFFF), 0.28)!;
      final deep = Color.lerp(base, const Color(0xFF000000), 0.12)!;
      canvas.drawArc(
        rect,
        start,
        seg,
        true,
        Paint()
          ..shader = RadialGradient(
            colors: [light, base, deep],
            stops: const [0.05, 0.7, 1],
          ).createShader(rect),
      );
      // Everyone else dims when the wheel has chosen.
      if (winner != null && i != winner) {
        canvas.drawArc(
          rect,
          start,
          seg,
          true,
          Paint()..color = Color.fromRGBO(0, 0, 0, 0.42 * glow),
        );
      }
    }

    // A soft shine across the top half, like glossy paint.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
          stops: [0, 0.55],
        ).createShader(rect),
    );

    // Dividers and the pegs the flapper clicks against.
    final divider = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 2;
    final peg = Paint()..color = const Color(0xFFFFFFFF);
    final pegShadow = Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    for (var i = 0; i < count; i++) {
      final a = -math.pi / 2 + i * seg;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * (r * 0.2), c + dir * r, divider);
      final p = c + dir * (r - 7);
      canvas.drawCircle(p + const Offset(0, 1), 4, pegShadow);
      canvas.drawCircle(p, 3.5, peg);
    }

    // The chosen slice gets a pulsing gold outline.
    if (winner case final w?) {
      final pulse = 0.5 + 0.5 * math.sin(win * math.pi * 6);
      final start = -math.pi / 2 + w * seg;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..arcTo(rect.deflate(3), start, seg, false)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeJoin = StrokeJoin.round
          ..color = Color.fromRGBO(255, 214, 107, glow * (0.6 + 0.4 * pulse))
          ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 4),
      );
    }

    // Inner shadow at the rim, so the wheel sits inside the frame.
    canvas.drawCircle(
      c,
      r - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
  }

  @override
  bool shouldRepaint(_SlicesPainter old) =>
      old.count != count || old.winner != winner || old.win != win;
}

/// The frame with its ring of bulbs: they chase while it spins, flash when
/// it stops, then rest in an alternating pattern.
class _FramePainter extends CustomPainter {
  _FramePainter({
    required this.thickness,
    required this.dark,
    required this.spinning,
    required this.spin,
    required this.win,
  });

  final double thickness;
  final bool dark;
  final bool spinning;
  final double spin;
  final double? win;

  static const int bulbs = 24;

  bool _lit(int i) {
    if (spinning) {
      final step = (spin * 90).floor();
      return (i + step) % 3 == 0;
    }
    if (win case final w? when w < 1) {
      return (w * 12).floor().isEven;
    }
    return i.isEven;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);

    // Drop shadow under the whole wheel.
    canvas.drawCircle(
      c + const Offset(0, 6),
      r - 2,
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    // The frame: a deep ring with a metallic edge.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF2A3346), Color(0xFF0E1320)]
              : const [Color(0xFF34405A), Color(0xFF151B2B)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFFFE7A3),
            Color(0xFFB8862E),
            Color(0xFFFFE7A3),
            Color(0xFFB8862E),
            Color(0xFFFFE7A3),
          ],
        ).createShader(rect),
    );

    // Bulbs.
    final ring = r - thickness / 2;
    final bulb = thickness * 0.2;
    for (var i = 0; i < bulbs; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / bulbs + math.pi / bulbs;
      final p = c + Offset(math.cos(a), math.sin(a)) * ring;
      if (_lit(i)) {
        canvas.drawCircle(
          p,
          bulb * 2.2,
          Paint()
            ..color = const Color(0x66FFD66B)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
        canvas.drawCircle(p, bulb, Paint()..color = const Color(0xFFFFF4CC));
      } else {
        canvas.drawCircle(p, bulb, Paint()..color = const Color(0xFF6B5A35));
      }
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.spinning != spinning ||
      old.spin != spin ||
      old.win != win ||
      old.dark != dark;
}

/// A gold flapper with a jewel, pivoting near its top.
class _PointerPainter extends CustomPainter {
  const _PointerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w / 2, h)
      ..cubicTo(w * 0.18, h * 0.62, 0, h * 0.42, 0, h * 0.3)
      ..arcToPoint(Offset(w, h * 0.3), radius: Radius.circular(w / 2))
      ..cubicTo(w, h * 0.42, w * 0.82, h * 0.62, w / 2, h)
      ..close();
    canvas.drawShadow(path, const Color(0xFF000000), 4, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE7A3), Color(0xFFE0A93B), Color(0xFFA8741F)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x80FFFFFF),
    );
    // The jewel at the pivot.
    final jewel = Offset(w / 2, h * 0.3);
    canvas.drawCircle(jewel, w * 0.2, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(
      jewel,
      w * 0.14,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.3),
          colors: [Color(0xFF7FF0DC), Color(0xFF0B7A6A)],
        ).createShader(Rect.fromCircle(center: jewel, radius: w * 0.14)),
    );
  }

  @override
  bool shouldRepaint(_PointerPainter old) => false;
}
