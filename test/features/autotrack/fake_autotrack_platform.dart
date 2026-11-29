import 'dart:async';

import 'package:expense_tracker/features/autotrack/data/autotrack_platform.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';

final class FakeAutoTrackPlatform implements AutoTrackPlatform {
  FakeAutoTrackPlatform({this.access = true, this.apps = const []});

  bool access;
  final List<InstalledApp> apps;
  final List<CapturedNotification> pending = [];
  Set<String> watched = {};
  int settingsOpened = 0;
  String? launchRoute;
  // ignore: close_sinks, lives as long as the test.
  final StreamController<void> capturedController =
      StreamController.broadcast();
  // ignore: close_sinks, lives as long as the test.
  final StreamController<String> routes = StreamController.broadcast();

  @override
  bool get isSupported => true;

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<void> openAccessSettings() async => settingsOpened++;

  @override
  Future<void> setWatched(Set<String> packages) async => watched = packages;

  @override
  Future<List<CapturedNotification>> take() async {
    final out = [...pending];
    pending.clear();
    return out;
  }

  @override
  Future<List<InstalledApp>> installedApps() async => apps;

  @override
  Future<String?> takeLaunchRoute() async {
    final r = launchRoute;
    launchRoute = null;
    return r;
  }

  @override
  Stream<void> get captured => capturedController.stream;

  @override
  Stream<String> get openRoute => routes.stream;
}
