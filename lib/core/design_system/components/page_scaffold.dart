import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:flutter/widgets.dart';

/// A tab's scrolling page: an iOS-style large title (or a custom [header]),
/// content constrained to a readable width, and room at the bottom for the
/// floating tab bar. Transparent, so the shell's ambient background shows.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.children,
    this.title,
    this.subtitle,
    this.trailing,
    this.header,
    super.key,
  }) : assert(title != null || header != null, 'Give a title or a header.');

  final String? title;
  final String? subtitle;

  /// Shown at the end of the title row, e.g. a filter button.
  final Widget? trailing;

  /// Replaces the large title entirely.
  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final insets = MediaQuery.paddingOf(context);
    final titleBlock =
        header ??
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title!, style: styles.largeTitle),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(subtitle!, style: styles.subheadline),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        );

    return ListView(
      padding: EdgeInsets.only(
        top: insets.top + AppSpacing.lg,
        bottom: insets.bottom + AppSpacing.xxl,
      ),
      children: [
        ResponsiveContent(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            child: titleBlock,
          ),
        ),
        for (final child in children) ResponsiveContent(child: child),
      ],
    );
  }
}
