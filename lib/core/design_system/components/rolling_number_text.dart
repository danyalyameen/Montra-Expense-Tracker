import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:flutter/widgets.dart';

/// Text whose changed characters roll into place, like an odometer: digits
/// roll up when the value grows and down when it shrinks. Unchanged
/// characters stay still.
///
/// Use a style with tabular figures (e.g. `AppTypography.amount`) so digits
/// keep the same width while rolling. Screen readers get the whole string.
class RollingNumberText extends StatefulWidget {
  const RollingNumberText(
    this.text, {
    required this.style,
    this.value,
    super.key,
  });

  final String text;
  final TextStyle style;

  /// The number behind [text], used to pick the roll direction.
  final num? value;

  @override
  State<RollingNumberText> createState() => _RollingNumberTextState();
}

class _RollingNumberTextState extends State<RollingNumberText> {
  bool _rollUp = true;

  @override
  void didUpdateWidget(RollingNumberText oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldValue = oldWidget.value;
    final newValue = widget.value;
    if (oldValue != null && newValue != null && oldValue != newValue) {
      _rollUp = newValue > oldValue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    // Amounts stay on one line and shrink to fit instead of overflowing,
    // however large the number and however narrow the space.
    if (Motion.isReduced(context)) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(text, style: widget.style, maxLines: 1),
      );
    }

    final characters = text.characters.toList();
    final length = characters.length;
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            for (var i = 0; i < length; i++)
              _RollingCharacter(
                // Key by position from the right, so units stay aligned with
                // units as the number grows a digit.
                key: ValueKey<int>(length - i),
                character: characters[i],
                style: widget.style,
                rollUp: _rollUp,
              ),
          ],
        ),
      ),
    );
  }
}

class _RollingCharacter extends StatelessWidget {
  const _RollingCharacter({
    required this.character,
    required this.style,
    required this.rollUp,
    super.key,
  });

  final String character;
  final TextStyle style;
  final bool rollUp;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: Motion.quick,
        switchInCurve: Motion.curve,
        switchOutCurve: Motion.curve,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.center,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) {
          // Rolling up: the new character enters from below and the old one
          // leaves upwards (outgoing children run their animation in
          // reverse, so their `begin` is where they exit to).
          final incoming = child.key == ValueKey<String>(character);
          final direction = rollUp ? 1.0 : -1.0;
          return SlideTransition(
            position: Tween<Offset>(
              begin: Offset(0, incoming ? direction : -direction),
              end: Offset.zero,
            ).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: Text(character, key: ValueKey<String>(character), style: style),
      ),
    );
  }
}
