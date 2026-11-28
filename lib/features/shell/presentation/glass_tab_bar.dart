import 'dart:math' as math;

import 'package:expense_tracker/core/design_system/components/liquid_glass.dart';
import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/motion/spring_curve.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

@immutable
class TabDestination {
  const TabDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Floating liquid-glass tab bar with a raised add button in the middle,
/// the layout of the original app: two tabs, add, two tabs.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    required this.destinations,
    required this.currentIndex,
    required this.onSelect,
    required this.addOpen,
    required this.onAdd,
    super.key,
  }) : assert(destinations.length == 4, 'Two tabs on each side of add.');

  final List<TabDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool addOpen;
  final VoidCallback onAdd;

  static const double height = 68;
  static const double addSize = 60;

  /// Distance from the screen bottom to the bar's bottom edge.
  ///
  /// Uses the *view* padding (the system's gesture inset): inside a
  /// Scaffold with `extendBody`, `padding.bottom` also includes the tab
  /// bar itself, which would put anything aligned to the bar too high.
  static double bottomGap(BuildContext context) =>
      math.max(MediaQuery.viewPaddingOf(context).bottom, 12);

  /// Center of the add button, measured from the bottom of the screen. The
  /// button sits 10dp above the bar's top edge.
  static double addCenterFromBottom(BuildContext context) =>
      bottomGap(context) + height + 10 - addSize / 2;

  @override
  Widget build(BuildContext context) {
    Widget tab(int index) => Expanded(
      child: _TabItem(
        destination: destinations[index],
        selected: index == currentIndex,
        onTap: () => onSelect(index),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomGap(context)),
      child: SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: LiquidGlass(
                borderRadius: BorderRadius.circular(height / 2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      tab(0),
                      tab(1),
                      const SizedBox(width: addSize + 16),
                      tab(2),
                      tab(3),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: -10,
              child: AddButton(open: addOpen, onPressed: onAdd),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final TabDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = selected ? colors.accent : colors.labelSecondary;
    return Semantics(
      selected: selected,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: destination.label,
        pressedScale: 0.9,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: Motion.of(context),
              curve: Motion.curve,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: selected
                    ? colors.accent.withValues(alpha: 0.14)
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                selected ? destination.selectedIcon : destination.icon,
                size: 22,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            ExcludeSemantics(
              child: Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: context.textStyles.caption.copyWith(
                  fontSize: 11,
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The round accent button that opens the add menu; turns into a close
/// button while the menu is open.
class AddButton extends StatelessWidget {
  const AddButton({required this.open, required this.onPressed, super.key});

  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const size = GlassTabBar.addSize;
    return PressableScale(
      onPressed: onPressed,
      semanticLabel: open ? 'Close add menu' : 'Add transaction',
      pressedScale: 0.9,
      child: AnimatedScale(
        // A little swell while the menu is open, on a spring.
        scale: open ? 1.08 : 1,
        duration: Motion.of(context, const Duration(milliseconds: 420)),
        curve: SpringCurve.bouncy,
        child: SizedBox.square(
          dimension: size,
          child: LiquidGlass(
            borderRadius: BorderRadius.circular(size / 2),
            lens: 1,
            tint: colors.accent.withValues(alpha: 0.92),
            child: Center(
              child: AnimatedRotation(
                turns: open ? 0.125 : 0,
                duration: Motion.of(context, const Duration(milliseconds: 260)),
                curve: Curves.easeOutBack,
                child: Icon(AppIcons.add, size: 28, color: colors.onAccent),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
