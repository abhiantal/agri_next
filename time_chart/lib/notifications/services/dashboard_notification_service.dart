// FIX (this pass): title/body now go through NotificationContentBuilder
// for the new unified style. Carries forward earlier fix: times aligned
// to 7 AM / 7 PM to match the server-side sweep exactly.

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/core/utils/location_timezone_service.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';

class DashboardNotificationService {
  static final DashboardNotificationService _instance =
      DashboardNotificationService._internal();

  factory DashboardNotificationService() => _instance;

  DashboardNotificationService._internal() {
    tz.initializeTimeZones();
    _configureLocalTimezone();
  }

  void _configureLocalTimezone() {
    try {
      final tzName = LocationTimezoneService.getDeviceTimezoneSync();
      tz.setLocalLocation(tz.getLocation(tzName));
    } catch (_) {}
  }

  tz.Location _getLocalLocation() {
    try {
      final tzName = LocationTimezoneService.getDeviceTimezoneSync();
      return tz.getLocation(tzName);
    } catch (_) {
      return tz.local;
    }
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'analytics';
  static const String _channelName = 'Analytics';
  static const String _channelDescription =
      'Notifications for dashboard, streaks, and analytics.';

  NotificationDetails _getNotificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        icon: '@drawable/ic_notification',
        largeIcon: DrawableResourceAndroidBitmap('@drawable/brand_logo'),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  Future<void> scheduleNoActivityCheck(
    String userId,
    bool hasScheduledItemsToday,
  ) async {
    try {
      logI('🔔 Scheduling No Activity checks for dashboard');

      final baseHash = 'dashboard_no_activity_$userId'.hashCode;

      if (hasScheduledItemsToday) {
        logI(
          '⏭️ Items scheduled today, cancelling any pending no activity checks.',
        );
        await AlarmController.cancelAlert(
          (baseHash ^ 100) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseHash ^ 120) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseHash ^ 150) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseHash ^ 170) & 0x7FFFFFFF,
          _localNotifications,
        );
        return;
      }

      final now = DateTime.now();
      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;
      final loc = _getLocalLocation();

      // 1. Slot 1: Morning Check (7:00 AM)
      final check7am = DateTime(now.year, now.month, now.day, 7, 0);
      if (check7am.isAfter(now)) {
        final copy7am = NotificationContentBuilder.build(
          typeValue: 'dashboard_no_activity',
          itemName: 'Your Day',
          time: check7am,
          extra: {'time_of_day': '7am'},
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 100) & 0x7FFFFFFF,
          title: copy7am.title,
          body: copy7am.body,
          scheduledTime: check7am,
          payload: jsonEncode({
            'type': 'dashboard_no_activity',
            'targetId': userId,
            'screen': 'dashboardScreen',
            'userId': userId,
            'time_of_day': '7am',
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: _getNotificationDetails(),
          location: loc,
        );
      }

      // 2. Slot 2: Midday Check (12:00 PM)
      final check12pm = DateTime(now.year, now.month, now.day, 12, 0);
      if (check12pm.isAfter(now)) {
        final copy12pm = NotificationContentBuilder.build(
          typeValue: 'dashboard_no_activity',
          itemName: 'Your Day',
          time: check12pm,
          extra: {'time_of_day': '12pm'},
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 120) & 0x7FFFFFFF,
          title: copy12pm.title,
          body: copy12pm.body,
          scheduledTime: check12pm,
          payload: jsonEncode({
            'type': 'dashboard_no_activity',
            'targetId': userId,
            'screen': 'dashboardScreen',
            'userId': userId,
            'time_of_day': '12pm',
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: _getNotificationDetails(),
          location: loc,
        );
      }

      // 3. Slot 3: Afternoon Check (3:00 PM)
      final check3pm = DateTime(now.year, now.month, now.day, 15, 0);
      if (check3pm.isAfter(now)) {
        final copy3pm = NotificationContentBuilder.build(
          typeValue: 'dashboard_no_activity',
          itemName: 'Your Day',
          time: check3pm,
          extra: {'time_of_day': '3pm'},
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 150) & 0x7FFFFFFF,
          title: copy3pm.title,
          body: copy3pm.body,
          scheduledTime: check3pm,
          payload: jsonEncode({
            'type': 'dashboard_no_activity',
            'targetId': userId,
            'screen': 'dashboardScreen',
            'userId': userId,
            'time_of_day': '3pm',
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: _getNotificationDetails(),
          location: loc,
        );
      }

      // 4. Slot 4: Evening Check (5:00 PM)
      final check5pm = DateTime(now.year, now.month, now.day, 17, 0);
      if (check5pm.isAfter(now)) {
        final copy5pm = NotificationContentBuilder.build(
          typeValue: 'dashboard_no_activity',
          itemName: 'Your Day',
          time: check5pm,
          extra: {'time_of_day': '5pm'},
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 170) & 0x7FFFFFFF,
          title: copy5pm.title,
          body: copy5pm.body,
          scheduledTime: check5pm,
          payload: jsonEncode({
            'type': 'dashboard_no_activity',
            'targetId': userId,
            'screen': 'dashboardScreen',
            'userId': userId,
            'time_of_day': '5pm',
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: _getNotificationDetails(),
          location: loc,
        );
      }

      logI('✅ Evaluated No Activity checks for remaining slots today');
    } catch (e, stack) {
      logE('❌ Error scheduling No Activity check', error: e, stackTrace: stack);
    }
  }

  Future<void> scheduleStreakWarning(String userId, bool streakAtRisk) async {
    try {
      logI('🔔 Scheduling Streak Warning check');

      final baseHash = 'dashboard_streak_warning_$userId'.hashCode;

      if (!streakAtRisk) {
        logI('⏭️ Streak not at risk, skipping warning.');
        await AlarmController.cancelAlert(
          (baseHash ^ 200) & 0x7FFFFFFF,
          _localNotifications,
        );
        return;
      }

      final now = DateTime.now();
      final warningTime = DateTime(now.year, now.month, now.day, 19, 0);
      if (!warningTime.isAfter(now)) {
        logI(
          '⏭️ 7:00 PM has already passed today, skipping streak warning scheduling.',
        );
        return;
      }

      final copy = NotificationContentBuilder.build(
        typeValue: 'dashboard_streak_warning',
        itemName: 'Your Streak',
        time: warningTime,
      );

      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;

      await AlarmController.scheduleAlert(
        id: (baseHash ^ 200) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        scheduledTime: warningTime,
        payload: jsonEncode({
          'type': 'dashboard_streak_warning',
          'targetId': userId,
          'screen': 'dashboardScreen',
          'userId': userId,
        }),
        notificationsSettings: navSettings,
        localNotifications: _localNotifications,
        notificationDetails: _getNotificationDetails(),
        location: _getLocalLocation(),
      );

      logI('✅ Scheduled Streak Warning for 7:00 PM today');
    } catch (e, stack) {
      logE('❌ Error scheduling Streak Warning', error: e, stackTrace: stack);
    }
  }

  Future<bool> _canNotify(String type) async {
    if (!SettingsProvider().isInitialized) {
      try {
        await SettingsProvider().initialize();
      } catch (e) {
        logW('⚠️ SettingsProvider init skipped: $e');
      }
    }
    return SettingsProvider().shouldSendNotification('analytics', type: type);
  }

  Future<void> triggerStreakLostNotification(String userId) async {
    try {
      if (!await _canNotify('dashboard_streak_lost')) return;
      logI('⚠️ Triggering Streak Lost notification');
      final baseHash = 'dashboard_streak_lost_$userId'.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'dashboard_streak_lost',
        itemName: 'Your Streak',
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ 300) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: _getNotificationDetails(),
        payload: jsonEncode({
          'type': 'dashboard_streak_lost',
          'screen': 'dashboardScreen',
          'userId': userId,
        }),
      );
      logI('✅ Triggered Streak Lost notification');
    } catch (e, stack) {
      logE(
        '❌ Error triggering Streak Lost notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerNewRewardNotification(
    String userId,
    String rewardName,
  ) async {
    try {
      if (!await _canNotify('dashboard_new_reward')) return;
      logI('🎁 Triggering New Reward notification: $rewardName');
      final baseHash = 'dashboard_new_reward_$userId'.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'dashboard_new_reward',
        itemName: rewardName,
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ 400) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: _getNotificationDetails(),
        payload: jsonEncode({
          'type': 'dashboard_new_reward',
          'screen': 'dashboardScreen',
          'userId': userId,
        }),
      );
      logI('✅ Triggered New Reward notification');
    } catch (e, stack) {
      logE(
        '❌ Error triggering New Reward notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> cancelAllScheduledChecks(String userId) async {
    try {
      final noActivityHash = 'dashboard_no_activity_$userId'.hashCode;
      final streakWarningHash = 'dashboard_streak_warning_$userId'.hashCode;
      await AlarmController.cancelAlert(
        (noActivityHash ^ 100) & 0x7FFFFFFF,
        _localNotifications,
      );
      await AlarmController.cancelAlert(
        (noActivityHash ^ 120) & 0x7FFFFFFF,
        _localNotifications,
      );
      await AlarmController.cancelAlert(
        (noActivityHash ^ 150) & 0x7FFFFFFF,
        _localNotifications,
      );
      await AlarmController.cancelAlert(
        (noActivityHash ^ 170) & 0x7FFFFFFF,
        _localNotifications,
      );
      await AlarmController.cancelAlert(
        (streakWarningHash ^ 200) & 0x7FFFFFFF,
        _localNotifications,
      );
      logI('✅ Cancelled scheduled dashboard checks for $userId');
    } catch (e, stack) {
      logE('❌ Error cancelling dashboard checks', error: e, stackTrace: stack);
    }
  }
}
