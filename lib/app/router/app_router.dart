import 'package:expense_tracker/features/autotrack/presentation/autotrack_page.dart';
import 'package:expense_tracker/features/autotrack/presentation/autotrack_review_page.dart';
import 'package:expense_tracker/features/dev/presentation/component_gallery_page.dart';
import 'package:expense_tracker/features/home/presentation/home_page.dart';
import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:expense_tracker/features/import/presentation/import_page.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/planning/presentation/create_budget_page.dart';
import 'package:expense_tracker/features/planning/presentation/planning_page.dart';
import 'package:expense_tracker/features/pro/presentation/paywall_page.dart';
import 'package:expense_tracker/features/profile/presentation/categories_page.dart';
import 'package:expense_tracker/features/profile/presentation/profile_page.dart';
import 'package:expense_tracker/features/profile/presentation/wallets_page.dart';
import 'package:expense_tracker/features/reports/presentation/report_page.dart';
import 'package:expense_tracker/features/settings/presentation/currency_picker_page.dart';
import 'package:expense_tracker/features/shell/presentation/app_shell.dart';
import 'package:expense_tracker/features/social/presentation/bill_page.dart';
import 'package:expense_tracker/features/social/presentation/friends_page.dart';
import 'package:expense_tracker/features/transactions/presentation/add/add_transaction_page.dart';
import 'package:expense_tracker/features/transactions/presentation/details/transaction_details_page.dart';
import 'package:expense_tracker/features/transactions/presentation/search/search_page.dart';
import 'package:expense_tracker/features/transactions/presentation/transactions_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppRoutes {
  static const String home = '/home';
  static const String transactions = '/transactions';
  static const String search = '/search';
  static const String pro = '/pro';
  static const String plan = '/plan';
  static const String profile = '/profile';
  static const String wallets = '/profile/wallets';
  static const String currency = '/profile/currency';
  static const String categories = '/profile/categories';
  static const String componentGallery = '/profile/gallery';
  static const String autoTrack = '/profile/autotrack';

  static String planSection(PlanningSection section) =>
      '/plan?section=${section.name}';
  static String addTransaction(TransactionType type, {String? from}) =>
      from == null ? '/add/${type.name}' : '/add/${type.name}?from=$from';
  static String transactionDetails(String id) => '/transaction/$id';
  static String editTransaction(String id) => '/transaction/$id/edit';
  static String report(DateTime month) =>
      '/report?month=${month.year}-${month.month}';
  static String createBudget(DateTime month) =>
      '/create-budget?month=${month.year}-${month.month}';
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
                path: AppRoutes.plan,
                builder: (context, state) => PlanningPage(
                  initialSection: PlanningSection.values.firstWhere(
                    (s) => s.name == state.uri.queryParameters['section'],
                    orElse: () => PlanningSection.budgets,
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: FriendsPage.route,
                builder: (context, state) => const FriendsPage(),
                routes: [
                  GoRoute(
                    path: 'bill/:id',
                    builder: (context, state) =>
                        BillPage(id: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfilePage(),
                routes: [
                  GoRoute(
                    path: 'wallets',
                    builder: (context, state) => const WalletsPage(),
                  ),
                  GoRoute(
                    path: 'categories',
                    builder: (context, state) => const CategoriesPage(),
                  ),
                  GoRoute(
                    path: 'currency',
                    builder: (context, state) => const CurrencyPickerPage(),
                  ),
                  GoRoute(
                    path: 'autotrack',
                    builder: (context, state) => const AutoTrackPage(),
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
      // Full-screen flows that cover the tab bar.
      GoRoute(
        path: '/add/:type',
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: AddTransactionPage(
            type: TransactionType.values.firstWhere(
              (t) => t.name == state.pathParameters['type'],
              orElse: () => TransactionType.expense,
            ),
            template: context.read<LedgerCubit>().state.transactionById(
              state.uri.queryParameters['from'],
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/transaction/:id',
        builder: (context, state) =>
            TransactionDetailsPage(id: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            pageBuilder: (context, state) => MaterialPage(
              fullscreenDialog: true,
              child: EditTransactionPage(id: state.pathParameters['id']!),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.pro,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: PaywallPage(
            source: state.uri.queryParameters['from'] ?? 'profile',
          ),
        ),
      ),
      GoRoute(
        path: ImportPage.route,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: ImportPage(
            initialFile: state.extra is StatementFile
                ? state.extra! as StatementFile
                : null,
          ),
        ),
      ),
      GoRoute(
        path: AutoTrackPage.reviewRoute,
        builder: (context, state) => const AutoTrackReviewPage(),
      ),
      GoRoute(
        path: AppRoutes.search,
        builder: (context, state) => const SearchPage(),
      ),
      GoRoute(
        path: '/report',
        builder: (context, state) =>
            ReportPage(initialMonth: _monthParam(state.uri.queryParameters)),
      ),
      GoRoute(
        path: '/create-budget',
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: CreateBudgetPage(
            month: _monthParam(state.uri.queryParameters),
          ),
        ),
      ),
    ],
  );
}

/// Reads `month=YYYY-M` from a route, defaulting to the current month.
DateTime _monthParam(Map<String, String> query) {
  final parts = (query['month'] ?? '').split('-');
  final now = DateTime.now();
  if (parts.length != 2) return DateTime(now.year, now.month);
  return DateTime(
    int.tryParse(parts[0]) ?? now.year,
    int.tryParse(parts[1]) ?? now.month,
  );
}
