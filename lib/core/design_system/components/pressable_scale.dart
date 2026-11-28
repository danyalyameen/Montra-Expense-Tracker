import 'dart:async';

import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:flutter/widgets.dart';

/// Makes any child feel physical: it shrinks slightly while pressed and gives
/// a light haptic tap. The base of every button and tappable card.
class PressableScale extends StatefulWidget {
  const PressableScale({
    required this.child,
    required this.onPressed,
    this.semanticLabel,
    this.pressedScale = 0.97,
    this.haptic = true,
    super.key,
  });

  final Widget child;

  /// `null` disables the control.
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final double pressedScale;
  final bool haptic;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _handleTap() {
    if (widget.haptic) unawaited(AppHaptics.tap());
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _setPressed(true) : null,
        onTapUp: _enabled ? (_) => _setPressed(false) : null,
        onTapCancel: _enabled ? () => _setPressed(false) : null,
        onTap: _enabled ? _handleTap : null,
        child: AnimatedScale(
          scale: _pressed ? widget.pressedScale : 1,
          duration: Motion.of(context, Motion.press),
          curve: Motion.curve,
          child: AnimatedOpacity(
            opacity: _enabled ? 1 : 0.4,
            duration: Motion.of(context),
            // With an explicit label, the visible text would be read twice
            // ("Continue, Continue"), so the label replaces it.
            child: widget.semanticLabel == null
                ? widget.child
                : ExcludeSemantics(child: widget.child),
          ),
        ),
      ),
    );
  }
}
