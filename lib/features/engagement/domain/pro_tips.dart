import 'package:equatable/equatable.dart';

/// A short Pro tip on Home, chosen from what the user actually does.
final class ProTip extends Equatable {
  const ProTip(this.id, this.title, this.body);

  final String id;
  final String title;
  final String body;

  @override
  List<Object?> get props => [id];
}

/// Which tip to show and when: never to Pro users, not in the first three
/// days, then at most every [every]; dismissing it waits [afterDismiss].
abstract final class ProTips {
  static const Duration firstAfter = Duration(days: 3);
  static const Duration every = Duration(days: 10);
  static const Duration afterDismiss = Duration(days: 14);

  static const banks = ProTip(
    'banks',
    'Track every bank on its own',
    'You use more than one account. With Pro, payments from all your bank '
        'and card apps record themselves.',
  );
  static const budgets = ProTip(
    'budgets',
    'Budget every category',
    'You have used your free budgets. Pro has no limit, so every category '
        'can have one.',
  );
  static const history = ProTip(
    'history',
    'See how last month went',
    'Pro opens reports for every month, so you can compare and spot trends.',
  );
  static const sync = ProTip(
    'sync',
    'Never lose your records',
    'Pro keeps everything backed up and in sync on all your devices.',
  );

  /// The tip for now, or null when none is due.
  static ProTip? due({
    required bool isPro,
    required DateTime now,
    required DateTime? firstOpened,
    required DateTime? nextAt,
    required int wallets,
    required int budgetsThisMonth,
    required int monthsWithData,
    String? lastShown,
  }) {
    if (isPro || firstOpened == null) return null;
    if (now.difference(firstOpened) < firstAfter) return null;
    if (nextAt != null && now.isBefore(nextAt)) return null;
    final candidates = [
      if (wallets >= 2) banks,
      if (budgetsThisMonth >= 2) budgets,
      if (monthsWithData >= 2) history,
      sync,
    ];
    // Rotate: not the same tip twice in a row when there is a choice.
    return candidates.firstWhere(
      (t) => t.id != lastShown,
      orElse: () => candidates.first,
    );
  }
}
