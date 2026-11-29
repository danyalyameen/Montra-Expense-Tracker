import 'package:in_app_review/in_app_review.dart';

/// Google Play's in-app review dialog and store page.
abstract interface class StoreReview {
  Future<void> request();
  Future<void> openListing();
}

final class PlayStoreReview implements StoreReview {
  const PlayStoreReview();

  @override
  Future<void> request() async {
    final review = InAppReview.instance;
    if (await review.isAvailable()) await review.requestReview();
  }

  @override
  Future<void> openListing() => InAppReview.instance.openStoreListing();
}

final class NoStoreReview implements StoreReview {
  const NoStoreReview();
  @override
  Future<void> request() async {}
  @override
  Future<void> openListing() async {}
}
