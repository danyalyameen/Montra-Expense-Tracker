import 'package:expense_tracker/features/autotrack/domain/ai_categorizer.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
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
    this.ai = const NoAiCategorizer(),
    this.social,
  });

  const CloudServices.none()
    : auth = const UnavailableCloudAuth(),
      engine = null,
      store = null,
      receipts = null,
      localWrites = const Stream.empty(),
      ai = const NoAiCategorizer(),
      social = null;

  final CloudAuth auth;
  final SyncEngine? engine;
  final CloudStore? store;
  final ReceiptSync? receipts;

  /// Changes made in the app, to sync shortly after.
  final Stream<void> localWrites;

  /// Categories by Gemini, through the server, when the user allows it.
  final AiCategorizer ai;

  /// Friends, shared bills and challenges; null without a server.
  final SocialRepository? social;
}
