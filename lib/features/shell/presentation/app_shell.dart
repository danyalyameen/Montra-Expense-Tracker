import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/responsive/window_size.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Top-level navigation that adapts to the window size:
/// a bottom bar on phones, a navigation rail on tablets and in landscape,
/// and an extended rail with labels on large screens.
///
/// The visual style is a Phase 0 placeholder; Phase 1 swaps in the glass
/// tab bar while keeping this adaptive structure.
class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const List<ShellDestination> destinations = [
    ShellDestination(
      label: 'Home',
      icon: AppIcons.home,
      selectedIcon: AppIcons.homeSelected,
    ),
    ShellDestination(
      label: 'Transactions',
      icon: AppIcons.transactions,
      selectedIcon: AppIcons.transactionsSelected,
    ),
    ShellDestination(
      label: 'Budgets',
      icon: AppIcons.budgets,
      selectedIcon: AppIcons.budgetsSelected,
    ),
    ShellDestination(
      label: 'Settings',
      icon: AppIcons.settings,
      selectedIcon: AppIcons.settingsSelected,
    ),
  ];

  void _onSelect(int index) {
    // Tapping the current tab again pops it back to its first page.
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = context.windowSize;
    final colors = context.colors;

    if (size == WindowSize.compact) {
      return Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onSelect,
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon, color: colors.accent),
                label: d.label,
              ),
          ],
        ),
      );
    }

    final extended = size.isAtLeast(WindowSize.expanded);
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: _onSelect,
            extended: extended,
            labelType: extended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon, color: colors.accent),
                  label: Text(d.label),
                ),
            ],
          ),
          VerticalDivider(width: 1, thickness: 1, color: colors.separator),
          Expanded(child: navigationShell),
        ],
      ),
    );
  }
}

@immutable
class ShellDestination {
  const ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
