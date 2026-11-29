import 'dart:convert';

import 'package:expense_tracker/core/settings/settings_store.dart';

/// Automatic tracking's own data, in the settings store (on the phone only).
final class AutoTrackStore {
  AutoTrackStore(this._settings);

  final SettingsStore _settings;

  static const String _links = 'autotrack_links';
  static const String _rules = 'autotrack_rules';
  static const String _review = 'autotrack_review';
  static const String _ids = 'autotrack_ids';
  static const String _filled = 'autotrack_filled';
  static const String _ai = 'ai_categories';
  static const String _balances = 'autotrack_balances';

  /// Recent auto-recorded ids kept, so a hand-entered twin is still found.
  static const int maxIds = 1000;

  Map<String, String> _map(String key) {
    try {
      final raw = _settings.read(key);
      if (raw == null) return {};
      return (jsonDecode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, v as String),
      );
    } on Object {
      return {};
    }
  }

  Future<void> _writeMap(String key, Map<String, String> value) =>
      _settings.write(key, value.isEmpty ? null : jsonEncode(value));

  /// Bank app package → wallet id.
  Map<String, String> get links => _map(_links);
  Future<void> saveLinks(Map<String, String> v) => _writeMap(_links, v);

  /// Merchant key → category id.
  Map<String, String> get rules => _map(_rules);
  Future<void> saveRules(Map<String, String> v) => _writeMap(_rules, v);

  /// Transaction id → merchant key, for payments waiting for a category.
  Map<String, String> get review => _map(_review);
  Future<void> saveReview(Map<String, String> v) => _writeMap(_review, v);

  /// Transaction id → `learned:key` or `guessed:key`, for payments
  /// Tilly filled in on its own, until the user checks them.
  Map<String, String> get filled => _map(_filled);
  Future<void> saveFilled(Map<String, String> v) => _writeMap(_filled, v);

  /// Wallet id → "minorUnits@isoTime" of the last balance a bank showed.
  Map<String, String> get balances => _map(_balances);
  Future<void> saveBalances(Map<String, String> v) => _writeMap(_balances, v);

  /// The user allowed merchant names to be sent to Gemini.
  bool get aiEnabled => _settings.read(_ai) == 'true';
  Future<void> setAiEnabled({required bool enabled}) =>
      _settings.write(_ai, enabled ? 'true' : null);

  List<String> get autoIds {
    final raw = _settings.read(_ids);
    return raw == null || raw.isEmpty ? [] : raw.split(',');
  }

  Future<void> addAutoIds(Iterable<String> ids) {
    final all = [...autoIds, ...ids];
    final kept = all.length > maxIds ? all.sublist(all.length - maxIds) : all;
    return _settings.write(_ids, kept.join(','));
  }
}
