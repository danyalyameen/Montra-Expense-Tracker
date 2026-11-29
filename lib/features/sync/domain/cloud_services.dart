import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_store.dart';
import 'package:expense_tracker/features/sync/domain/receipt_sync.dart';
import 'package:expense_tracker/features/sync/domain/sync_engine.dart';

/// Everything cloud sync needs, or nothing in a build without a cloud.
final class CloudServices {
  const CloudServices({
    required this.auth,
    this.engine,
    this.store,
    this.receipts,
    this.localWrites = const Stream.empty(),
  });

  const CloudServices.none()
    : auth = const UnavailableCloudAuth(),
      engine = null,
      store = null,
      receipts = null,
      localWrites = const Stream.empty();

  final CloudAuth auth;
  final SyncEngine? engine;
  final CloudStore? store;
  final ReceiptSync? receipts;

  /// Changes made in the app, to sync shortly after.
  final Stream<void> localWrites;
}
