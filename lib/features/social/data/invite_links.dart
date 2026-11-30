import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Friend invite links reaching the app: opened with Tilly installed, or
/// carried through a Play Store install.
abstract interface class InviteLinks {
  /// A token from an opened link, or the Play install referrer (once).
  Future<String?> take();

  /// Fires when an invite link is opened while the app runs.
  Stream<void> get incoming;
}

final class NoInviteLinks implements InviteLinks {
  const NoInviteLinks();
  @override
  Future<String?> take() async => null;
  @override
  Stream<void> get incoming => const Stream.empty();
}

/// The link friends receive, and where it leads without the app.
abstract final class InviteUrls {
  static String link(String token) =>
      'https://devnestlab.com/tilly/invite/$token';

  static String playStore(String token) =>
      'https://play.google.com/store/apps/details?id=com.devnestlab.tilly'
      '&referrer=invite%3D$token';
}

final class MethodChannelInviteLinks implements InviteLinks {
  MethodChannelInviteLinks() {
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') _incoming.add(null);
    });
  }

  static const MethodChannel _channel = MethodChannel('tilly/invite');
  final StreamController<void> _incoming = StreamController.broadcast();

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<String?> take() async {
    if (!_supported) return null;
    return await _channel.invokeMethod<String>('take') ??
        await _channel.invokeMethod<String>('installReferrer');
  }

  @override
  Stream<void> get incoming => _incoming.stream;
}
