import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:flutter/widgets.dart';

/// A scrolling page with an iOS-style large title, constrained to a readable
/// width on tablets.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.title,
    required this.children,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return ColoredBox(
      color: context.colors.background,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.huge),
          children: [
            ResponsiveContent(
              child: Padding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.xxl,
                  bottom: AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: styles.largeTitle),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(subtitle!, style: styles.subheadline),
                    ],
                  ],
                ),
              ),
            ),
            for (final child in children) ResponsiveContent(child: child),
          ],
        ),
      ),
    );
  }
}
