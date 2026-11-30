enum AppEnvironment {
  dev,
  prod;

  static AppEnvironment fromName(String name) => AppEnvironment.values
      .firstWhere((env) => env.name == name, orElse: () => AppEnvironment.dev);
}

/// Build-time configuration, injected with
/// `flutter run --dart-define-from-file=env/dev.json`.
///
/// Everything compiled into the app can be read by anyone who unpacks the
/// APK, so only *publishable* client keys belong here: the Supabase anon key,
/// the RevenueCat public SDK key, the Sentry DSN, the PostHog project key
/// and the Firebase app identifiers (used only for push notifications).
/// Real secrets (Cloudflare R2 credentials, RevenueCat webhook secret,
/// Supabase service role key) live only in Supabase Edge Function secrets.
final class AppConfig {
  const AppConfig({
    required this.environment,
    required this.sentryDsn,
    required this.posthogApiKey,
    required this.posthogHost,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.revenueCatGoogleApiKey,
    required this.firebaseApiKey,
    required this.firebaseAppId,
    required this.firebaseSenderId,
    required this.firebaseProjectId,
  });

  /// A development config with no service keys, for tests and offline work.
  const AppConfig.local()
    : environment = AppEnvironment.dev,
      sentryDsn = '',
      posthogApiKey = '',
      posthogHost = '',
      supabaseUrl = '',
      supabaseAnonKey = '',
      revenueCatGoogleApiKey = '',
      firebaseApiKey = '',
      firebaseAppId = '',
      firebaseSenderId = '',
      firebaseProjectId = '';

  factory AppConfig.fromEnvironment() => AppConfig(
    environment: AppEnvironment.fromName(
      const String.fromEnvironment('APP_ENV', defaultValue: 'dev'),
    ),
    sentryDsn: const String.fromEnvironment('SENTRY_DSN'),
    posthogApiKey: const String.fromEnvironment('POSTHOG_API_KEY'),
    posthogHost: const String.fromEnvironment('POSTHOG_HOST'),
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    revenueCatGoogleApiKey: const String.fromEnvironment(
      'REVENUECAT_GOOGLE_API_KEY',
    ),
    firebaseApiKey: const String.fromEnvironment('FIREBASE_API_KEY'),
    firebaseAppId: const String.fromEnvironment('FIREBASE_APP_ID'),
    firebaseSenderId: const String.fromEnvironment('FIREBASE_SENDER_ID'),
    firebaseProjectId: const String.fromEnvironment('FIREBASE_PROJECT_ID'),
  );

  final AppEnvironment environment;
  final String sentryDsn;
  final String posthogApiKey;
  final String posthogHost;
  final String supabaseUrl;
  final String supabaseAnonKey;
  final String revenueCatGoogleApiKey;

  /// Firebase Cloud Messaging, for friends' notifications. These identify
  /// the app to Firebase; they are not secrets.
  final String firebaseApiKey;
  final String firebaseAppId;
  final String firebaseSenderId;
  final String firebaseProjectId;

  bool get hasPush =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseSenderId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  bool get isProduction => environment == AppEnvironment.prod;
}
