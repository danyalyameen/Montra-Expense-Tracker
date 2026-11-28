import 'package:expense_tracker/core/responsive/window_size.dart';
import 'package:flutter/widgets.dart';

/// Centers page content with a readable maximum width and window-size aware
/// side gutters, so content never stretches edge to edge on tablets.
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent({required this.child, super.key});

  final Widget child;

  static double maxWidthFor(WindowSize size) => switch (size) {
    WindowSize.compact => double.infinity,
    WindowSize.medium => 720,
    WindowSize.expanded || WindowSize.large => 960,
  };

  static double gutterFor(WindowSize size) => switch (size) {
    WindowSize.compact => 16,
    WindowSize.medium => 24,
    WindowSize.expanded || WindowSize.large => 32,
  };

  @override
  Widget build(BuildContext context) {
    final size = context.windowSize;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidthFor(size)),
        // Fill the available width (up to the max), so content lines up on
        // the leading edge instead of shrinking to fit and centering.
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutterFor(size)),
            child: child,
          ),
        ),
      ),
    );
  }
}
