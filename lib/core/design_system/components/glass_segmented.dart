import 'dart:async';
import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/motion/spring_curve.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:flutter/widgets.dart';

/// A glass segmented control whose selection pill glides between segments
/// on a spring.
class GlassSegmentedControl<T> extends StatelessWidget {
  const GlassSegmentedControl({
    required this.segments,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final index = math.max(0, segments.indexWhere((s) => s.$1 == selected));
    return GlassSurface(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / segments.length;
          return SizedBox(
            height: 40,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: Motion.of(
                    context,
                    const Duration(milliseconds: 380),
                  ),
                  curve: SpringCurve.smooth,
                  left: width * index,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.backgroundElevated,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      boxShadow: [
                        BoxShadow(
                          color: colors.shadow,
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (value, label) in segments)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: value == selected,
                          label: label,
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (value == selected) return;
                              unawaited(AppHaptics.tap());
                              onChanged(value);
                            },
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: Motion.of(context),
                                style: context.textStyles.subheadline.copyWith(
                                  color: value == selected
                                      ? colors.label
                                      : colors.labelSecondary,
                                  fontWeight: value == selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.fade,
                                  softWrap: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
