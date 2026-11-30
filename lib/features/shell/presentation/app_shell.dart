import 'dart:async';

import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/core/design_system/components/glass.dart';
import 'package:expense_tracker/core/design_system/components/glass_sheet.dart';
import 'package:expense_tracker/core/design_system/components/grouped_list.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/motion/motion.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/responsive/window_size.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:expense_tracker/features/shell/presentation/add_menu.dart';
import 'package:expense_tracker/features/shell/presentation/glass_tab_bar.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Top-level navigation in the original app's layout: Home, Transactions,
/// a central add button (Income, Expense, Transfer), Plan (budgets, goals,
/// recurring payments, debts), Profile.
///
/// Phones get a floating liquid-glass tab bar; tablets and landscape get a
/// navigation rail with the add button at the top.
class AppShell extends StatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const List<TabDestination> destinations = [
    TabDestination(
      label: 'Home',
      icon: AppIcons.home,
      selectedIcon: AppIcons.homeSelected,
    ),
    TabDestination(
      label: 'Transactions',
      icon: AppIcons.transactions,
      selectedIcon: AppIcons.transactionsSelected,
    ),
    TabDestination(
      label: 'Plan',
      icon: AppIcons.plan,
      selectedIcon: AppIcons.planSelected,
    ),
    TabDestination(
      label: 'Friends',
      icon: AppIcons.friends,
      selectedIcon: AppIcons.friendsSelected,
    ),
  ];

  /// The tab bar's four plus Profile, which phones open from the avatar on
  /// Home; the side rail on wide screens lists all five.
  static const List<TabDestination> railDestinations = [
    ...destinations,
    TabDestination(
      label: 'Profile',
      icon: AppIcons.profile,
      selectedIcon: AppIcons.profileSelected,
    ),
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _menu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 200),
  );

  bool get _menuOpen =>
      _menu.status == AnimationStatus.forward ||
      _menu.status == AnimationStatus.completed;

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  void _onSelectTab(int index) {
    _closeMenu();
    // Tapping the current tab again pops it back to its first page.
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  void _toggleMenu() {
    if (Motion.isReduced(context)) {
      _menu.value = _menuOpen ? 0 : 1;
    } else if (_menuOpen) {
      unawaited(_menu.reverse());
    } else {
      unawaited(_menu.forward());
    }
    setState(() {});
  }

  void _closeMenu() {
    if (!_menuOpen) return;
    if (Motion.isReduced(context)) {
      _menu.value = 0;
    } else {
      unawaited(_menu.reverse());
    }
    setState(() {});
  }

  void _add(TransactionType type) {
    _menu.value = 0;
    setState(() {});
    unawaited(context.push(AppRoutes.addTransaction(type)));
  }

  Future<void> _showAddSheet() async {
    final type = await showGlassSheet<TransactionType>(
      context,
      title: 'Add transaction',
      builder: (sheetContext) => GroupedSection(
        children: [
          for (final type in const [
            TransactionType.expense,
            TransactionType.income,
            TransactionType.transfer,
          ])
            GroupedRow(
              leading: _TypeBadge(type: type),
              title: type.label,
              showChevron: true,
              onTap: () => Navigator.of(sheetContext).pop(type),
            ),
        ],
      ),
    );
    if (type != null && mounted) {
      unawaited(context.push(AppRoutes.addTransaction(type)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = context.windowSize;
    final shell = widget.navigationShell;

    if (size == WindowSize.compact) {
      return PopScope(
        canPop: !_menuOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _closeMenu();
        },
        child: Scaffold(
          extendBody: true,
          backgroundColor: Colors.transparent,
          body: Stack(
            // Expand: every other child is positioned, and the closed menu
            // is an empty box, so a loose stack would collapse to zero size.
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: AmbientBackground(child: shell)),
              AnimatedBuilder(
                animation: _menu,
                builder: (context, _) => _menu.value == 0
                    ? const SizedBox.shrink()
                    : Positioned.fill(
                        child: AddMenuOverlay(
                          animation: _menu,
                          onDismiss: _closeMenu,
                          onSelect: _add,
                        ),
                      ),
              ),
            ],
          ),
          bottomNavigationBar: GlassTabBar(
            destinations: AppShell.destinations,
            // Profile (the fifth branch) has no tab: nothing is selected.
            currentIndex: shell.currentIndex,
            onSelect: _onSelectTab,
            addOpen: _menuOpen,
            onAdd: _toggleMenu,
          ),
        ),
      );
    }

    final extended = size.isAtLeast(WindowSize.expanded);
    final colors = context.colors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AmbientBackground(
        child: Row(
          children: [
            NavigationRail(
              backgroundColor: Colors.transparent,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _onSelectTab,
              extended: extended,
              labelType: extended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: AddButton(open: false, onPressed: _showAddSheet),
              ),
              destinations: [
                for (final d in AppShell.railDestinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon, color: colors.accent),
                    label: Text(d.label),
                  ),
              ],
            ),
            VerticalDivider(width: 1, thickness: 1, color: colors.separator),
            Expanded(child: shell),
          ],
        ),
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.type});

  final TransactionType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: type.headerGradient),
      ),
      child: Icon(type.icon, size: 18, color: const Color(0xFFFFFFFF)),
    );
  }
}
