import 'package:flutter/widgets.dart';

/// Motion rules for the whole app: quick (~200ms) animations, and none at all
/// when the user has asked for reduced motion (iOS Reduce Motion, Android
/// "Remove animations").
abstract final class Motion {
  static const Duration quick = Duration(milliseconds: 200);
  static const Duration press = Duration(milliseconds: 120);
  static const Curve curve = Curves.easeOutCubic;

  static bool isReduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or zero when the user prefers reduced motion.
  static Duration of(BuildContext context, [Duration duration = quick]) =>
      isReduced(context) ? Duration.zero : duration;
}
