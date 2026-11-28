import 'package:flutter/widgets.dart';

/// Material 3 window size classes. Layout decisions are made from the
/// window's width class, never from raw percentages of the screen size, so
/// phones, foldables, tablets and landscape all get an intentional layout.
enum WindowSize {
  /// Phones in portrait (< 600dp).
  compact,

  /// Large phones in landscape, small tablets, unfolded foldables (600–839dp).
  medium,

  /// Tablets in landscape, small desktops (840–1199dp).
  expanded,

  /// Large tablets and desktops (>= 1200dp).
  large;

  static WindowSize fromWidth(double width) {
    if (width < 600) return compact;
    if (width < 840) return medium;
    if (width < 1200) return expanded;
    return large;
  }

  bool isAtLeast(WindowSize other) => index >= other.index;
}

extension WindowSizeContext on BuildContext {
  WindowSize get windowSize =>
      WindowSize.fromWidth(MediaQuery.sizeOf(this).width);

  /// Picks a value for the current window size, falling back to the nearest
  /// smaller size that has one.
  T adaptive<T>({required T compact, T? medium, T? expanded, T? large}) {
    return switch (windowSize) {
      WindowSize.compact => compact,
      WindowSize.medium => medium ?? compact,
      WindowSize.expanded => expanded ?? medium ?? compact,
      WindowSize.large => large ?? expanded ?? medium ?? compact,
    };
  }
}
