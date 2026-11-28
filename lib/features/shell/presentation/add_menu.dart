import 'dart:ui' show ImageFilter;

import 'package:expense_tracker/core/design_system/components/pressable_scale.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/shell/presentation/glass_tab_bar.dart';
import 'package:flutter/widgets.dart';

/// The add menu from the original app: the screen dims and three bubbles
/// spring out of the add button: Income on the left, Transfer on top,
/// Expense on the right.
class AddMenuOverlay extends StatelessWidget {
  const AddMenuOverlay({
    required this.animation,
    required this.onDismiss,
    required this.onSelect,
    super.key,
  });

  final Animation<double> animation;
  final VoidCallback onDismiss;
  final ValueChanged<TransactionType> onSelect;

  static const List<(TransactionType, Offset)> _bubbles = [
    (TransactionType.income, Offset(-100, -92)),
    (TransactionType.transfer, Offset(0, -150)),
    (TransactionType.expense, Offset(100, -92)),
  ];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final origin = Offset(
      size.width / 2,
      size.height - GlassTabBar.addCenterFromBottom(context),
    );
    final colors = context.colors;

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: FadeTransition(
              opacity: animation,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: ColoredBox(
                    color: colors.background.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
          ),
        ),
        for (var i = 0; i < _bubbles.length; i++)
          AnimatedBuilder(
            animation: animation,
            builder: (context, child) {
              // Staggered spring: each bubble starts a little later.
              final t = CurvedAnimation(
                parent: animation,
                curve: Interval(
                  i * 0.08,
                  0.76 + i * 0.08,
                  curve: Curves.easeOutBack,
                ),
                reverseCurve: Curves.easeIn,
              ).value;
              final offset = _bubbles[i].$2 * t;
              return Positioned(
                left: origin.dx + offset.dx - 44,
                top: origin.dy + offset.dy - 36,
                child: Opacity(
                  opacity: t.clamp(0, 1),
                  child: Transform.scale(scale: 0.5 + 0.5 * t, child: child),
                ),
              );
            },
            child: _Bubble(
              type: _bubbles[i].$1,
              onTap: () => onSelect(_bubbles[i].$1),
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.type, required this.onTap});

  final TransactionType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gradient = type.headerGradient;
    return SizedBox(
      width: 88,
      child: PressableScale(
        onPressed: onTap,
        semanticLabel: 'Add ${type.label.toLowerCase()}',
        pressedScale: 0.9,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradient,
                ),
                border: Border.all(color: const Color(0x66FFFFFF), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: gradient.last.withValues(alpha: 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(type.icon, color: const Color(0xFFFFFFFF), size: 26),
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: Text(
                type.label,
                style: context.textStyles.footnote.copyWith(
                  color: context.colors.label,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
