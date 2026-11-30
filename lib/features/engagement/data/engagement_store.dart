import 'package:expense_tracker/core/settings/settings_store.dart';

/// Dates the engagement features remember, on the phone.
final class EngagementStore {
  EngagementStore(this._settings);

  final SettingsStore _settings;

  static const String _first = 'first_opened';
  static const String _reviewAsked = 'review_asked';
  static const String _tipNext = 'pro_tip_next';
  static const String _tipLast = 'pro_tip_last';
  static const String _rated = 'review_store_opened';

  DateTime? _date(String key) => DateTime.tryParse(_settings.read(key) ?? '');

  DateTime? get firstOpened => _date(_first);
  Future<void> markFirstOpened(DateTime now) async {
    if (firstOpened == null) {
      await _settings.write(_first, now.toIso8601String());
    }
  }

  DateTime? get reviewAsked => _date(_reviewAsked);
  Future<void> markReviewAsked(DateTime now) =>
      _settings.write(_reviewAsked, now.toIso8601String());

  /// The user opened the store page from Rate Tilly. Google does not tell
  /// apps whether a review was written, so this is the closest sign.
  bool get rated => _settings.read(_rated) == 'true';
  Future<void> markRated() => _settings.write(_rated, 'true');

  DateTime? get tipNextAt => _date(_tipNext);
  String? get tipLast => _settings.read(_tipLast);
  Future<void> tipSeen(String id, DateTime next) async {
    await _settings.write(_tipLast, id);
    await _settings.write(_tipNext, next.toIso8601String());
  }
}
