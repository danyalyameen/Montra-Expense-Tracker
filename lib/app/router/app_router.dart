import 'package:expense_tracker/features/budgets/presentation/budgets_page.dart';
import 'package:expense_tracker/features/dev/presentation/component_gallery_page.dart';
import 'package:expense_tracker/features/home/presentation/home_page.dart';
import 'package:expense_tracker/features/settings/presentation/currency_picker_page.dart';
import 'package:expense_tracker/features/settings/presentation/settings_page.dart';
import 'package:expense_tracker/features/shell/presentation/app_shell.dart';
import 'package:expense_tracker/features/transactions/presentation/transactions_page.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoutes {
  static const String home = '/home';
  static const String transactions = '/transactions';
  static const String budgets = '/budgets';
  static const String settings = '/settings';
  static const String currency = '/settings/currency';
  static const String componentGallery = '/settings/gallery';
}

GoRouter createRouter({String initialLocation = AppRoutes.home}) {
  return GoRouter(
    initialLocation: initialLocation,
    debugLogDiagnostics: kDebugMode,
    routes: [
      // Each tab keeps its own navigation stack and scroll position.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.transactions,
                builder: (context, state) => const TransactionsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.budgets,
                builder: (context, state) => const BudgetsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsPage(),
                routes: [
                  GoRoute(
                    path: 'currency',
                    builder: (context, state) => const CurrencyPickerPage(),
                  ),
                  GoRoute(
                    path: 'gallery',
                    builder: (context, state) => const ComponentGalleryPage(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
