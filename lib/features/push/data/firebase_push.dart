import 'dart:async';

import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/features/push/domain/push_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Push through Firebase Cloud Messaging. Firebase is set up from the
/// build's config (no google-services.json), and only when its values are
/// present.
final class FirebasePush implements PushService {
  FirebasePush._(this._messaging);

  final FirebaseMessaging _messaging;

  /// Null when the build has no Firebase values or it fails to start.
  static Future<FirebasePush?> init(AppConfig config) async {
    if (!config.hasPush) return null;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: config.firebaseApiKey,
          appId: config.firebaseAppId,
          messagingSenderId: config.firebaseSenderId,
          projectId: config.firebaseProjectId,
        ),
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        await FlutterLocalNotificationsPlugin()
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.createNotificationChannel(
              const AndroidNotificationChannel(
                'friends',
                'Friends',
                description:
                    'Friend requests, shared bills, the wheel and challenges',
                importance: Importance.high,
              ),
            );
      }
      return FirebasePush._(FirebaseMessaging.instance);
    } on Object {
      return null;
    }
  }

  @override
  bool get available => true;

  @override
  Future<String?> token() async {
    try {
      // The registration token that FCM's HTTP v1 `messages:send` takes.
      // register()/onRegistered (its replacement) hand out installation IDs
      // instead; move to them once the server sends to those.
      // ignore: deprecated_member_use
      return await _messaging.getToken();
    } on Object {
      return null; // No Google Play services, or offline.
    }
  }

  @override
  // ignore: deprecated_member_use, see token()
  Stream<String> get tokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<PushMessage> get messages => FirebaseMessaging.onMessage
      .map(_toMessage)
      .where((m) => m != null)
      .cast<PushMessage>();

  @override
  Stream<String> get taps => FirebaseMessaging.onMessageOpenedApp
      .map((m) => m.data['route'] as String?)
      .where(isSafeRoute)
      .cast<String>();

  @override
  Future<String?> launchRoute() async {
    final first = await _messaging.getInitialMessage();
    final route = first?.data['route'] as String?;
    return isSafeRoute(route) ? route : null;
  }

  @override
  Future<void> forget() async {
    try {
      // ignore: deprecated_member_use, see token()
      await _messaging.deleteToken();
    } on Object {
      // Offline: the server drops the token the next time it fails.
    }
  }

  static PushMessage? _toMessage(RemoteMessage m) {
    final n = m.notification;
    final route = m.data['route'] as String?;
    if (n == null || !isSafeRoute(route)) return null;
    return PushMessage(title: n.title ?? '', body: n.body ?? '', route: route!);
  }
}
