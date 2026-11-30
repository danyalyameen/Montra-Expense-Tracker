/// When to show Google Play's own review dialog: after a happy moment,
/// once the app has earned it, and rarely. Google also limits how often
/// the dialog appears, and Tilly never asks a question before it (Google's
/// in-app review guidelines).
abstract final class ReviewPolicy {
  static const Duration installedFor = Duration(days: 3);
  static const int minTransactions = 5;
  static const Duration between = Duration(days: 45);

  static bool shouldAsk({
    required DateTime now,
    required DateTime? firstOpened,
    required DateTime? lastAsked,
    required int transactions,
    bool rated = false,
  }) {
    // Someone who already went to the store to rate is never asked again.
    if (rated || firstOpened == null) return false;
    if (now.difference(firstOpened) < installedFor) return false;
    if (transactions < minTransactions) return false;
    if (lastAsked != null && now.difference(lastAsked) < between) return false;
    return true;
  }
}
