/// Single source of truth for user-visible brand strings.
///
/// The name also lives in `android/app/src/main/res/values/strings.xml` and
/// `CFBundleDisplayName` in `ios/Runner/Info.plist`; keep them in sync.
abstract final class Brand {
  static const String appName = 'Tilly';
  static const String company = 'DevNest Lab LLC';

  // TODO(brand): publish these pages and the mailbox before release.
  static final Uri privacyUrl = Uri.parse(
    'https://devnestlab.com/tilly/privacy',
  );
  static final Uri termsUrl = Uri.parse('https://devnestlab.com/tilly/terms');
  static const String supportEmail = 'support@devnestlab.com';
}
