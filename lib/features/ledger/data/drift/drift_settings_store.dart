import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/data/drift/ledger_database.dart';

/// Preferences stored in the ledger database's `settings` table. Call
/// [load] once at startup.
final class DriftSettingsStore implements SettingsStore {
  DriftSettingsStore(this._db);

  final LedgerDatabase _db;
  final Map<String, String> _cache = {};

  Future<void> load() async {
    final rows = await _db.select(_db.settings).get();
    _cache
      ..clear()
      ..addEntries(rows.map((r) => MapEntry(r.key, r.value)));
  }

  @override
  String? read(String key) => _cache[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _cache.remove(key);
      await (_db.delete(_db.settings)..where((r) => r.key.equals(key))).go();
    } else {
      _cache[key] = value;
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(key: key, value: value),
          );
    }
  }
}
