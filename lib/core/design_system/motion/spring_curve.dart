import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// A physical spring as a [Curve]: an underdamped oscillator that overshoots
/// its target slightly and settles, like iOS spring animations.
///
/// [damping] is the damping ratio (1 = no overshoot, lower = bouncier).
/// [stiffness] scales the natural frequency so the spring settles by t = 1.
class SpringCurve extends Curve {
  const SpringCurve({this.damping = 0.55, this.stiffness = 10});

  /// Gentle, barely visible overshoot for UI that should feel solid.
  static const SpringCurve smooth = SpringCurve(damping: 0.8, stiffness: 9);

  /// Lively overshoot for playful moments like the add menu.
  static const SpringCurve bouncy = SpringCurve(damping: 0.5, stiffness: 11);

  final double damping;
  final double stiffness;

  @override
  double transformInternal(double t) {
    final omega = stiffness;
    final zeta = damping;
    final dampedOmega = omega * math.sqrt(1 - zeta * zeta);
    final envelope = math.exp(-zeta * omega * t);
    return 1 -
        envelope *
            (math.cos(dampedOmega * t) +
                (zeta * omega / dampedOmega) * math.sin(dampedOmega * t));
  }
}
