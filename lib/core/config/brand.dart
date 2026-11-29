/// Single source of truth for user-visible brand strings.
///
/// The final product name has not been chosen yet. When it is, update this
/// file, `android/app/src/main/res/values/strings.xml` and
/// `CFBundleDisplayName` in `ios/Runner/Info.plist`.
abstract final class Brand {
  static const String appName = 'Expense Tracker';

  // TODO(brand): point these at the published pages before release.
  static final Uri privacyUrl = Uri.parse('https://example.com/privacy');
  static final Uri termsUrl = Uri.parse('https://example.com/terms');
  static const String supportEmail = 'support@example.com';
}
