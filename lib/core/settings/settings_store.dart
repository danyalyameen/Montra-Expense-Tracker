/// Small persistent key/value store for preferences (theme, currency,
/// privacy mode). Values are loaded once at startup, so reads are
/// synchronous; writes persist in the background.
abstract interface class SettingsStore {
  String? read(String key);
  Future<void> write(String key, String? value);
}

/// Keys used across the app, in one place so they never collide.
abstract final class SettingsKeys {
  static const String themeMode = 'theme_mode';
  static const String currency = 'currency';
  static const String privacyMode = 'privacy_mode';
  static const String billReminders = 'bill_reminders';

  /// The evening "review today" notification; on unless set to 'false'.
  static const String dailyReview = 'daily_review';
  static const String dailyReviewLast = 'daily_review_last';
  static const String appLock = 'app_lock';
  static const String analytics = 'analytics';
  static const String syncCursor = 'sync_cursor';
  static const String syncLast = 'sync_last';
  static const String receiptsUploaded = 'receipts_uploaded';
  static const String receiptsToFetch = 'receipts_to_fetch';

  /// The account whose data this phone holds (set after its first sync).
  static const String syncOwner = 'sync_owner';

  /// The wallet whose balance Home shows first; unset for all wallets.
  static const String homeWallet = 'home_wallet';

  /// Preferences carried in a backup. Reminders are left out: a restored
  /// phone has to grant notification permission again.
  static const List<String> backedUp = [
    themeMode,
    currency,
    privacyMode,
    homeWallet,
  ];
}

/// Settings kept only in memory, for tests and previews.
final class InMemorySettingsStore implements SettingsStore {
  InMemorySettingsStore([Map<String, String>? initial])
    : _values = {...?initial};

  final Map<String, String> _values;

  @override
  String? read(String key) => _values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }
}
