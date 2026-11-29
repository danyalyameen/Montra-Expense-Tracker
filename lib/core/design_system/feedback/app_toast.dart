import 'dart:async';
import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// A short confirmation at the top of the screen ("Expense saved"): a glass
/// pill that springs down, draws its check mark, and leaves on its own.
/// Swipe it up or tap it to dismiss. One at a time; a new one replaces the
/// last. It lives in the root overlay, so it survives the page closing.
abstract final class AppToast {
  static OverlayEntry? _current;

  static void show(BuildContext context, String message) {
    final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay;
    if (overlay == null) return;
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    _remove(_current);
    unawaited(AppHaptics.success());
    unawaited(
      SemanticsService.sendAnnouncement(View.of(context), message, direction),
    );

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Toast(message: message, onGone: () => _remove(entry)),
    );
    _current = entry;
    overlay.insert(entry);
  }

  static final Set<OverlayEntry> _removed = {};

  /// Removes [entry] once, however many times it is asked.
  static void _remove(OverlayEntry? entry) {
    if (entry == null || !_removed.add(entry)) return;
    if (_current == entry) _current = null;
    entry.remove();
    // Entries are short-lived; forget them once gone.
    WidgetsBinding.instance.addPostFrameCallback((_) => _removed.remove(entry));
  }
}

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.onGone});

  final String message;
  final VoidCallback onGone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  // In: a spring with a little overshoot. Out: quicker, eased.
  late final AnimationController _show = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    reverseDuration: const Duration(milliseconds: 220),
  );
  Timer? _timer;
  double _drag = 0;
  bool _leaving = false;

  static const Duration visible = Duration(milliseconds: 2400);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Motion.isReduced(context)) {
        _show.value = 1;
      } else {
        unawaited(_show.forward());
      }
      _timer = Timer(visible, dismiss);
    });
  }

  Future<void> dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _show.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _show.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    final top = MediaQuery.paddingOf(context).top + AppSpacing.sm;

    return Positioned(
      top: top,
      left: AppSpacing.lg,
      right: AppSpacing.lg,
      child: Center(
        child: GestureDetector(
          onTap: dismiss,
          onVerticalDragUpdate: (d) =>
              setState(() => _drag = math.min(0, _drag + d.delta.dy)),
          onVerticalDragEnd: (d) {
            if (_drag < -24 || d.velocity.pixelsPerSecond.dy < -300) {
              unawaited(dismiss());
            } else {
              setState(() => _drag = 0);
            }
          },
          child: AnimatedBuilder(
            animation: _show,
            builder: (context, child) {
              final t = _leaving
                  ? Curves.easeInCubic.transform(_show.value)
                  : Curves.easeOutBack.transform(_show.value);
              return Opacity(
                opacity: _show.value.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -80 * (1 - t) + _drag),
                  child: Transform.scale(scale: 0.92 + 0.08 * t, child: child),
                ),
              );
            },
            child: Semantics(
              container: true,
              liveRegion: true,
              label: widget.message,
              child: ExcludeSemantics(
                child: Material(
                  type: MaterialType.transparency,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: GlassSurface(
                      blur: true,
                      shadow: true,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.sm,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.income,
                            ),
                            // The check draws itself once the pill has landed.
                            child: AnimatedBuilder(
                              animation: _show,
                              builder: (context, _) => CustomPaint(
                                painter: _CheckPainter(
                                  _leaving
                                      ? 1
                                      : const Interval(
                                          0.4,
                                          1,
                                          curve: Curves.easeOutCubic,
                                        ).transform(_show.value),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: Text(
                              widget.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: styles.subheadline.copyWith(
                                color: colors.label,
                                fontWeight: FontWeight.w600,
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
        ),
      ),
    );
  }
}

/// A check mark that draws itself as [progress] goes from 0 to 1.
class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.67)
      ..lineTo(size.width * 0.73, size.height * 0.36);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}
