import 'dart:async';

import 'package:expense_tracker/features/reminders/domain/reminder_plan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Schedules bill reminders with the operating system, so they arrive even
/// when the app is closed.
abstract interface class ReminderScheduler {
  /// Asks to show notifications. `false` if the user said no.
  Future<bool> requestPermission();

  /// Replaces every pending reminder with [reminders].
  Future<void> replaceAll(List<PlannedReminder> reminders);

  /// Schedules today's "review your day" notification at [at] (replacing
  /// any earlier one), or cancels it when [at] is null.
  Future<void> scheduleDailyReview(DateTime? at, {String body = ''});

  /// Fires when the user taps a reminder, including the one that opened
  /// the app. The daily review's payload is [dailyReviewPayload].
  Stream<String> get taps;
}

const String dailyReviewPayload = 'daily_review';

/// The daily review's notification id; bill reminders never use it.
const int dailyReviewId = 0x7fff0001;

/// [ReminderScheduler] backed by flutter_local_notifications.
///
/// Times are scheduled as exact instants, so the device's own time zone
/// rules apply even though the plugin is given UTC. Scheduling is inexact
/// (Android may deliver a few minutes late), which needs no special alarm
/// permission and is plenty for a bill reminder.
final class LocalNotificationScheduler implements ReminderScheduler {
  LocalNotificationScheduler();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _taps = StreamController.broadcast();
  Future<void>? _ready;

  static const AndroidNotificationDetails _android = AndroidNotificationDetails(
    'bill_reminders',
    'Bill reminders',
    channelDescription: 'The day before and the morning a bill is due',
    category: AndroidNotificationCategory.reminder,
  );

  @override
  Stream<String> get taps => _taps.stream;

  /// Safe to call more than once.
  Future<void> init() => _ready ??= _init();

  Future<void> _init() async {
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        // Asked for only when the user turns reminders on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) _taps.add(payload);
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if ((launch?.didNotificationLaunchApp ?? false) && payload != null) {
      // Delivered after listeners have had a chance to subscribe.
      scheduleMicrotask(() => _taps.add(payload));
    }
  }

  @override
  Future<bool> requestPermission() async {
    await init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    await init();
    // Every pending bill reminder, but not the daily review.
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.id != dailyReviewId) await _plugin.cancel(id: pending.id);
    }
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: _android,
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: reminder.ruleId,
      );
    }
  }

  static const AndroidNotificationDetails _review = AndroidNotificationDetails(
    'daily_review',
    'Daily review',
    channelDescription: 'In the evening on days you spent or received money',
    category: AndroidNotificationCategory.reminder,
  );

  @override
  Future<void> scheduleDailyReview(DateTime? at, {String body = ''}) async {
    await init();
    await _plugin.cancel(id: dailyReviewId);
    if (at == null) return;
    await _plugin.zonedSchedule(
      id: dailyReviewId,
      title: "Review today's spending",
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: _review,
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: dailyReviewPayload,
    );
  }
}
