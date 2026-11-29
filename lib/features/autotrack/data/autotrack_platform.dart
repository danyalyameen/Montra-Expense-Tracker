import 'dart:async';

import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The phone side of automatic tracking (Android only).
abstract interface class AutoTrackPlatform {
  bool get isSupported;

  /// Whether the user granted Tilly notification access in system settings.
  Future<bool> hasAccess();
  Future<void> openAccessSettings();

  /// The apps whose notifications are read; all others are ignored.
  Future<void> setWatched(Set<String> packages);

  /// Takes the captured notifications, clearing them on the phone.
  Future<List<CapturedNotification>> take();
  Future<List<InstalledApp>> installedApps();

  /// The route the app was opened with from Tilly's own notification.
  Future<String?> takeLaunchRoute();

  /// Fires when a payment is captured while the app is open.
  Stream<void> get captured;

  /// Fires when the user taps Tilly's notification while the app is open.
  Stream<String> get openRoute;
}

final class MethodChannelAutoTrack implements AutoTrackPlatform {
  MethodChannelAutoTrack() {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'captured':
          _captured.add(null);
        case 'openRoute':
          _routes.add(call.arguments as String);
      }
    });
  }

  static const MethodChannel _channel = MethodChannel('tilly/autotrack');
  final StreamController<void> _captured = StreamController.broadcast();
  final StreamController<String> _routes = StreamController.broadcast();

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> hasAccess() async =>
      isSupported && (await _channel.invokeMethod<bool>('hasAccess') ?? false);

  @override
  Future<void> openAccessSettings() =>
      _channel.invokeMethod<void>('openAccessSettings');

  @override
  Future<void> setWatched(Set<String> packages) => isSupported
      ? _channel.invokeMethod<void>('setWatched', {
          'packages': packages.toList(),
        })
      : Future.value();

  @override
  Future<List<CapturedNotification>> take() async {
    if (!isSupported) return const [];
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('take');
    return [
      for (final m in raw ?? const <Map<Object?, Object?>>[])
        CapturedNotification(
          key: m['key']! as String,
          packageName: m['package']! as String,
          appName: (m['app'] as String?) ?? '',
          title: (m['title'] as String?) ?? '',
          text: (m['text'] as String?) ?? '',
          postedAt: DateTime.fromMillisecondsSinceEpoch(m['postedAt']! as int),
          category: (m['category'] as String?) ?? '',
          channel: (m['channel'] as String?) ?? '',
        ),
    ];
  }

  @override
  Future<List<InstalledApp>> installedApps() async {
    if (!isSupported) return const [];
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'installedApps',
    );
    return [
      for (final m in raw ?? const <Map<Object?, Object?>>[])
        InstalledApp(
          packageName: m['package']! as String,
          name: m['name']! as String,
          icon: m['icon'] as Uint8List?,
        ),
    ];
  }

  @override
  Future<String?> takeLaunchRoute() async =>
      isSupported ? _channel.invokeMethod<String>('takeLaunchRoute') : null;

  @override
  Stream<void> get captured => _captured.stream;

  @override
  Stream<String> get openRoute => _routes.stream;
}

/// No automatic tracking (iOS, tests, previews).
final class UnsupportedAutoTrack implements AutoTrackPlatform {
  const UnsupportedAutoTrack();

  @override
  bool get isSupported => false;
  @override
  Future<bool> hasAccess() async => false;
  @override
  Future<void> openAccessSettings() async {}
  @override
  Future<void> setWatched(Set<String> packages) async {}
  @override
  Future<List<CapturedNotification>> take() async => const [];
  @override
  Future<List<InstalledApp>> installedApps() async => const [];
  @override
  Future<String?> takeLaunchRoute() async => null;
  @override
  Stream<void> get captured => const Stream.empty();
  @override
  Stream<String> get openRoute => const Stream.empty();
}
