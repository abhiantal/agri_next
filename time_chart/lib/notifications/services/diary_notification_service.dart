// FIX (this pass): title/body now go through NotificationContentBuilder
// for the new unified style. Carries forward earlier fix: offline
// diary_locked_soon scheduling.

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';

import 'package:time_chart/services/powersync_service.dart';

import 'package:time_chart/core/utils/location_timezone_service.dart';

class DiaryNotificationService {
  static final DiaryNotificationService _instance =
      DiaryNotificationService._internal();

  factory DiaryNotificationService() => _instance;

  DiaryNotificationService._internal() {
    tz.initializeTimeZones();
    try {
      final tzName = LocationTimezoneService.getDeviceTimezoneSync();
      tz.setLocalLocation(tz.getLocation(tzName));
    } catch (_) {}
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'diary';
  static const String _channelName = 'Diary';
  static const String _channelDescription =
      'Notifications for daily diary reminders, streaks, and reflections.';

  NotificationDetails _getNotificationDetails({String? tag}) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        icon: '@drawable/ic_notification',
        largeIcon: const DrawableResourceAndroidBitmap('@drawable/brand_logo'),
        tag: tag,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  Future<void> scheduleReminders(String userId, [String? timezone]) async {
    if (userId.trim().isEmpty) return;
    try {
      logI(
        '🔔 Scheduling daily diary reminders for user: $userId (tz: $timezone)',
      );

      final todayStr = DateTime.now().toIso8601String().split('T')[0];
      Map<String, dynamic>? entry;
      try {
        entry = await PowerSyncService().db.getOptional(
          'SELECT id FROM diary_entries WHERE user_id = ? AND entry_date = ?',
          [userId, todayStr],
        );
      } catch (dbErr) {
        logW('⚠️ PowerSync unavailable while checking today diary: $dbErr');
      }

      if (entry != null) {
        logI(
          '📝 Diary entry already exists for today. Postponing reminders to tomorrow.',
        );
        await cancelTodayReminders(userId, timezone);
        return;
      }

      await _scheduleReminder(
        id: (userId.hashCode ^ 1002) & 0x7FFFFFFF,
        payloadType: 'diary_evening_reminder',
        hour: 19,
        minute: 0,
        userId: userId,
        screen: 'diaryCreate',
        timezone: timezone,
      );

      await _scheduleReminder(
        id: (userId.hashCode ^ 1004) & 0x7FFFFFFF,
        payloadType: 'diary_locked_soon',
        hour: 23,
        minute: 30,
        userId: userId,
        screen: 'diaryCreate',
        timezone: timezone,
      );

      logI('✅ Successfully scheduled all daily diary notifications');
    } catch (e, stack) {
      logE('❌ Error scheduling diary reminders', error: e, stackTrace: stack);
    }
  }

  Future<void> cancelTodayReminders(String userId, [String? timezone]) async {
    if (userId.trim().isEmpty) return;
    try {
      logI('🗑️ Creating entry today: rescheduling reminders to tomorrow');

      await AlarmController.cancelAlert(
        (userId.hashCode ^ 1002) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'diary_evening_reminder',
      );
      await AlarmController.cancelAlert(
        (userId.hashCode ^ 1004) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'diary_locked_soon',
      );

      await _scheduleReminder(
        id: (userId.hashCode ^ 1002) & 0x7FFFFFFF,
        payloadType: 'diary_evening_reminder',
        hour: 19,
        minute: 0,
        userId: userId,
        screen: 'diaryCreate',
        startTomorrow: true,
        timezone: timezone,
      );

      await _scheduleReminder(
        id: (userId.hashCode ^ 1004) & 0x7FFFFFFF,
        payloadType: 'diary_locked_soon',
        hour: 23,
        minute: 30,
        userId: userId,
        screen: 'diaryCreate',
        startTomorrow: true,
        timezone: timezone,
      );
    } catch (e, stack) {
      logE(
        '❌ Error postponing daily diary reminders',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerStreakNotification(String userId, int streakCount) async {
    if (userId.trim().isEmpty || streakCount <= 0) return;
    try {
      logI(
        '🔥 Triggering streak milestone notification for user: $userId with streak: $streakCount',
      );

      final details = _getNotificationDetails();
      final streakId = (userId.hashCode ^ 1003) & 0x7FFFFFFF;

      final copy = NotificationContentBuilder.build(
        typeValue: 'diary_streak_milestone',
        itemName: 'Diary',
        time: DateTime.now(),
      );

      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;

      await AlarmController.scheduleAlert(
        id: streakId,
        title: copy.title,
        body: copy.body,
        scheduledTime: DateTime.now().add(const Duration(seconds: 2)),
        payload: jsonEncode({
          'type': 'diary_streak_milestone',
          'targetId': userId,
          'screen': 'diaryList',
          'userId': userId,
          'streakDays': streakCount,
        }),
        notificationsSettings: navSettings,
        localNotifications: _localNotifications,
        notificationDetails: details,
        location: tz.local,
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering streak notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> cancelAllNotifications(String userId) async {
    if (userId.trim().isEmpty) return;
    try {
      logW('🗑️ Cancelling all diary notifications for user: $userId');
      await AlarmController.cancelAlert(
        (userId.hashCode ^ 1001) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'diary',
      );
      await AlarmController.cancelAlert(
        (userId.hashCode ^ 1002) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'diary_evening_reminder',
      );
      await AlarmController.cancelAlert(
        (userId.hashCode ^ 1003) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'diary_streak_milestone',
      );
      await AlarmController.cancelAlert(
        (userId.hashCode ^ 1004) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'diary_locked_soon',
      );
      logI('✅ Successfully cancelled all scheduled diary notifications');
    } catch (e, stack) {
      logE(
        '❌ Error cancelling all diary notifications',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> _scheduleReminder({
    required int id,
    required String payloadType,
    required int hour,
    required int minute,
    required String userId,
    required String screen,
    bool startTomorrow = false,
    String? timezone,
  }) async {
    final now = DateTime.now();
    var scheduledDate = DateTime(now.year, now.month, now.day, hour, minute);

    if (startTomorrow || scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    tz.Location location;
    try {
      location = (timezone != null && timezone != 'auto')
          ? tz.getLocation(timezone)
          : tz.local;
    } catch (e) {
      logW('Timezone $timezone not found, using local');
      location = tz.local;
    }

    final copy = NotificationContentBuilder.build(
      typeValue: payloadType,
      itemName: 'Diary',
      time: scheduledDate,
    );

    final payload = jsonEncode({
      'type': payloadType,
      'targetId': userId,
      'screen': screen,
      'userId': userId,
    });

    if (!SettingsProvider().isInitialized) {
      await SettingsProvider().initialize();
    }
    final navSettings = SettingsProvider().notifications;

    await AlarmController.scheduleAlert(
      id: id,
      title: copy.title,
      body: copy.body,
      scheduledTime: scheduledDate,
      payload: payload,
      notificationsSettings: navSettings,
      localNotifications: _localNotifications,
      notificationDetails: _getNotificationDetails(tag: payloadType),
      location: location,
    );
  }
}
