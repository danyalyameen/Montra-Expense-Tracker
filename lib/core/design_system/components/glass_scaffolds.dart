import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/core/responsive/responsive_content.dart';
import 'package:material_ui/material_ui.dart';

/// A pushed page: ambient background, scrolling content and a floating glass
/// top bar with a back button, the title and optional actions.
class DetailScaffold extends StatelessWidget {
  const DetailScaffold({
    required this.title,
    required this.children,
    this.actions = const [],
    this.bottom,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  /// Pinned below the content, e.g. a primary button.
  final Widget? bottom;

  static const double _barHeight = 56;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    // Scaffold provides the default text style and keyboard insets.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackground(
        child: Stack(
          children: [
            Positioned.fill(
              child: ListView(
                padding: EdgeInsets.only(
                  top: insets.top + _barHeight + AppSpacing.lg,
                  bottom: insets.bottom + (bottom == null ? 32 : 112),
                ),
                children: [
                  for (final child in children) ResponsiveContent(child: child),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: GlassTopBar(title: title, actions: actions),
            ),
            if (bottom != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: insets.bottom + AppSpacing.lg,
                child: ResponsiveContent(child: bottom!),
              ),
          ],
        ),
      ),
    );
  }
}

/// Translucent bar with a back button, a centered title and actions.
class GlassTopBar extends StatelessWidget {
  const GlassTopBar({
    required this.title,
    this.actions = const [],
    this.foreground,
    this.transparent = false,
    super.key,
  });

  final String title;
  final List<Widget> actions;

  /// Text and icon color; defaults to the label color.
  final Color? foreground;

  /// No glass behind the bar, for pages with their own colored header.
  final bool transparent;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final color = foreground ?? context.colors.label;
    final canPop = Navigator.of(context).canPop();
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        top + AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: canPop
                  ? GlassIconButton(
                      icon: AppIcons.back,
                      semanticLabel: 'Back',
                      color: color,
                      onPressed: () => Navigator.of(context).maybePop(),
                    )
                  : null,
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.headline.copyWith(color: color),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: actions.isEmpty ? null : Row(children: actions),
            ),
          ],
        ),
      ),
    );
    if (transparent) return bar;
    return GlassSurface(
      blur: true,
      borderRadius: BorderRadius.zero,
      child: bar,
    );
  }
}
