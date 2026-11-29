import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/core/observability/analytics.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// [Analytics] backed by PostHog, used when a project key is configured.
///
/// Anonymous only: no person profiles, no session replay, and events carry
/// coarse properties only (see [AnalyticsEvent]).
final class PostHogAnalytics implements Analytics {
  PostHogAnalytics._();

  static Future<PostHogAnalytics> init(
    AppConfig config, {
    required bool enabled,
  }) async {
    final options = PostHogConfig(config.posthogApiKey)
      ..host = config.posthogHost
      ..captureApplicationLifecycleEvents = true
      ..personProfiles = PostHogPersonProfiles.never
      ..sessionReplay = false
      // Nothing is captured, app lifecycle events included, until the
      // user accepts.
      ..optOut = !enabled;
    await Posthog().setup(options);
    final analytics = PostHogAnalytics._();
    await analytics.setEnabled(enabled: enabled);
    return analytics;
  }

  @override
  Future<void> track(
    AnalyticsEvent event, {
    Map<String, Object> properties = const {},
  }) => Posthog().capture(eventName: event.wireName, properties: properties);

  @override
  Future<void> screen(String name) => Posthog().screen(screenName: name);

  @override
  Future<void> setEnabled({required bool enabled}) =>
      enabled ? Posthog().optIn() : Posthog().optOut();
}
