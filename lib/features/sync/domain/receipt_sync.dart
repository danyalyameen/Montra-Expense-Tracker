import 'dart:convert';

import 'package:expense_tracker/core/settings/settings_store.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/sync/data/tracked_ledger_repository.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';

/// Receipt photos in the cloud (Cloudflare R2 for Pro).
abstract interface class ReceiptCloud {
  Future<void> upload(String transactionId, String path);

  /// Downloads to a temporary file and returns its path.
  Future<String> download(String transactionId);
}

/// Uploads receipt photos taken on this device and fetches the ones taken
/// on other devices, after each sync. What failed (offline) is retried on
/// the next sync, so no photo is skipped for good.
class ReceiptSync {
  ReceiptSync({
    required this._repository,
    required this._cloud,
    required this._store,
    required this._settings,
  });

  final TrackedLedgerRepository _repository;
  final ReceiptCloud _cloud;
  final ReceiptStore _store;
  final SettingsStore _settings;

  Map<String, String> _uploaded() => (jsonDecode(
    _settings.read(SettingsKeys.receiptsUploaded) ?? '{}',
  ) as Map<String, Object?>).cast<String, String>();

  Set<String> _toFetch() => (jsonDecode(
    _settings.read(SettingsKeys.receiptsToFetch) ?? '[]',
  ) as List<Object?>).cast<String>().toSet();

  /// Returns how many photos went up and came down.
  Future<(int, int)> run(Set<String> newlyMissing) async {
    final transactions = {
      for (final t in _repository.current.transactions) t.id: t,
    };

    // Up: photos added or replaced here since they were last uploaded.
    final uploaded = _uploaded()
      ..removeWhere((id, _) => transactions[id]?.receiptPath == null);
    var up = 0;
    for (final t in transactions.values) {
      final path = t.receiptPath;
      if (path == null || uploaded[t.id] == path) continue;
      try {
        await _cloud.upload(t.id, path);
        uploaded[t.id] = path;
        up++;
      } on Object {
        break; // offline or not allowed: try again next time
      }
    }
    await _settings.write(SettingsKeys.receiptsUploaded, jsonEncode(uploaded));

    // Down: photos other devices have that this one does not.
    final missing = {..._toFetch(), ...newlyMissing}
      ..removeWhere((id) => transactions[id]?.receiptPath != null);
    var down = 0;
    for (final id in {...missing}) {
      final t = transactions[id];
      if (t == null) {
        missing.remove(id);
        continue;
      }
      try {
        final temp = await _cloud.download(id);
        final kept = await _store.keep(temp, id);
        await _repository.untracked.saveTransaction(
          LedgerTransaction(
            id: t.id,
            type: t.type,
            amount: t.amount,
            walletId: t.walletId,
            toWalletId: t.toWalletId,
            categoryId: t.categoryId,
            note: t.note,
            occurredAt: t.occurredAt,
            receiptPath: kept,
          ),
        );
        uploaded[id] = kept; // already in the cloud
        missing.remove(id);
        down++;
      } on Object {
        break;
      }
    }
    await _settings.write(SettingsKeys.receiptsUploaded, jsonEncode(uploaded));
    await _settings.write(
      SettingsKeys.receiptsToFetch,
      jsonEncode(missing.toList()),
    );
    return (up, down);
  }
}
