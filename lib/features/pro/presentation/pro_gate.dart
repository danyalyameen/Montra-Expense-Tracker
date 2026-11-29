import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/features/pro/presentation/pro_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// What the free plan includes; Pro has no limits.
abstract final class FreeLimits {
  /// Bank apps linked for automatic tracking.
  static const int autoTrackApps = 1;

  /// Budgets in one month.
  static const int budgetsPerMonth = 2;
  static const int goals = 1;
  static const int debts = 1;
  // Reports: the current month only.
}

/// `true` when the action may go ahead: it is [withinFree], or the user
/// has Pro. Otherwise opens the paywall and returns whether they bought it.
Future<bool> ensurePro(
  BuildContext context, {
  required bool withinFree,
  required String source,
}) async {
  if (withinFree) return true;
  final pro = context.read<ProCubit>();
  if (pro.state.isPro) return true;
  await context.push('${AppRoutes.pro}?from=$source');
  return context.mounted && pro.state.isPro;
}
