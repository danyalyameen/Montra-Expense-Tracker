import 'package:flutter/services.dart';

/// Haptic vocabulary, so the same moment always feels the same.
///
/// Success and error use the system notification haptics (iOS
/// UINotificationFeedbackGenerator, Android CONFIRM/REJECT on API 30+).
abstract final class AppHaptics {
  /// Taps on buttons, tabs and toggles.
  static Future<void> tap() => HapticFeedback.selectionClick();

  /// Reordering items and snapping between values.
  static Future<void> soft() => HapticFeedback.lightImpact();

  /// A transaction saved, a purchase completed.
  static Future<void> success() => HapticFeedback.successNotification();

  /// Validation failed, a purchase failed.
  static Future<void> error() => HapticFeedback.errorNotification();
}
