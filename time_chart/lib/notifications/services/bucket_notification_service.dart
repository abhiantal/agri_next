// FIX (this pass): title/body now go through NotificationContentBuilder
// for the new unified style. Carries forward earlier fixes: offline
// bucket_morning_reminder, cancel-on-completion.

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';

class BucketNotificationService {
  static final BucketNotificationService _instance =
      BucketNotificationService._internal();

  factory BucketNotificationService() => _instance;

  BucketNotificationService._internal() {
    tz.initializeTimeZones();
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'bucket_list';
  static const String _channelName = 'Bucket List';
  static const String _channelDescription =
      'Notifications for morning dream reflections, year-end alerts, and completed bucket achievements.';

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

  Future<void> scheduleNotificationsForBucket(BucketModel bucket) async {
    try {
      final bucketName = bucket.title;
      logI(
        '🔔 Scheduling notifications for bucket: $bucketName (${bucket.id})',
      );

      await cancelNotificationsForBucket(bucket.id);

      if (bucket.isCompleted) {
        logI('🔔 Bucket is complete, skipping scheduling: $bucketName');
        return;
      }

      if (bucket.isLocked) {
        logI('⏭️ Bucket is locked. Skipping offline schedules.');
        return;
      }

      final now = DateTime.now();
      final details = _getNotificationDetails();
      final baseHash = bucket.id.hashCode;

      tz.Location location;
      try {
        final tzStr = bucket.timeline.timezone;
        location = (tzStr != null && tzStr != 'auto')
            ? tz.getLocation(tzStr)
            : tz.local;
      } catch (e) {
        logW('Timezone ${bucket.timeline.timezone} not found, using local');
        location = tz.local;
      }

      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;

      for (int i = 0; i < 7; i++) {
        final morningTime = DateTime(
          now.year,
          now.month,
          now.day,
          7,
          0,
        ).add(Duration(days: i));
        if (morningTime.isAfter(now)) {
          final copy = NotificationContentBuilder.build(
            typeValue: 'bucket_morning_reminder',
            itemName: bucketName,
            time: morningTime,
          );
          await AlarmController.scheduleAlert(
            id: (baseHash ^ (7100 + i)) & 0x7FFFFFFF,
            title: copy.title,
            body: copy.body,
            scheduledTime: morningTime,
            payload: jsonEncode({
              'type': 'bucket_morning_reminder',
              'targetId': bucket.id,
              'screen': 'bucket_list',
              'bucketId': bucket.id,
            }),
            notificationsSettings: navSettings,
            localNotifications: _localNotifications,
            notificationDetails: details,
            location: location,
          );
        }
      }

      if (bucket.timeline.dueDate != null) {
        final dueDate = bucket.timeline.dueDate!;

        final deadlines = [7, 3, 1];
        for (int i = 0; i < deadlines.length; i++) {
          final daysBefore = deadlines[i];
          final warnTime = DateTime(
            dueDate.year,
            dueDate.month,
            dueDate.day,
            19,
            0,
          ).subtract(Duration(days: daysBefore));
          if (warnTime.isAfter(now)) {
            final copy = NotificationContentBuilder.build(
              typeValue: 'bucket_deadline',
              itemName: bucketName,
              time: warnTime,
            );
            await AlarmController.scheduleAlert(
              id: (baseHash ^ (7200 + i)) & 0x7FFFFFFF,
              title: copy.title,
              body: copy.body,
              scheduledTime: warnTime,
              payload: jsonEncode({
                'type': 'bucket_deadline',
                'targetId': bucket.id,
                'screen': 'bucketDetail',
                'bucketId': bucket.id,
                'userId': bucket.userId,
              }),
              notificationsSettings: navSettings,
              localNotifications: _localNotifications,
              notificationDetails: details,
              location: location,
            );
          }
        }

        final statusTime = DateTime(
          dueDate.year,
          dueDate.month,
          dueDate.day,
          19,
          0,
        );
        if (statusTime.isAfter(now)) {
          final copy = NotificationContentBuilder.build(
            typeValue: 'bucket_status',
            itemName: bucketName,
            time: statusTime,
          );
          await AlarmController.scheduleAlert(
            id: (baseHash ^ 7300) & 0x7FFFFFFF,
            title: copy.title,
            body: copy.body,
            scheduledTime: statusTime,
            payload: jsonEncode({
              'type': 'bucket_status',
              'targetId': bucket.id,
              'screen': 'bucketDetail',
              'bucketId': bucket.id,
              'userId': bucket.userId,
            }),
            notificationsSettings: navSettings,
            localNotifications: _localNotifications,
            notificationDetails: details,
            location: location,
          );
        }

        for (int i = 1; i <= 7; i++) {
          final overdueTime = DateTime(
            dueDate.year,
            dueDate.month,
            dueDate.day,
            19,
            0,
          ).add(Duration(days: i));
          if (overdueTime.isAfter(now) &&
              overdueTime.difference(now).inDays <= 7) {
            final copy = NotificationContentBuilder.build(
              typeValue: 'bucket_overdue_evening',
              itemName: bucketName,
              time: overdueTime,
            );
            await AlarmController.scheduleAlert(
              id: (baseHash ^ (7400 + i)) & 0x7FFFFFFF,
              title: copy.title,
              body: copy.body,
              scheduledTime: overdueTime,
              payload: jsonEncode({
                'type': 'bucket_overdue_evening',
                'targetId': bucket.id,
                'screen': 'bucketDetail',
                'bucketId': bucket.id,
                'userId': bucket.userId,
              }),
              notificationsSettings: navSettings,
              localNotifications: _localNotifications,
              notificationDetails: details,
              location: location,
            );
          }
        }
      }

      final deadline = bucket.completionDeadline;
      final yearEndRescueTime = DateTime(deadline.year, 12, 31, 19, 0, 0);
      if (yearEndRescueTime.isAfter(now)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'bucket_missed_year',
          itemName: bucketName,
          time: yearEndRescueTime,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 7500) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: yearEndRescueTime,
          payload: jsonEncode({
            'type': 'bucket_missed_year',
            'targetId': bucket.id,
            'screen': 'bucket_list',
            'bucketId': bucket.id,
            'userId': bucket.userId,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
        );
      }

      logI('✅ Zoned notifications for bucket successfully scheduled.');
    } catch (e, stack) {
      logE(
        '❌ Error scheduling notifications for bucket: ${bucket.id}',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> cancelNotificationsForBucket(String bucketId) async {
    try {
      logI('🗑️ Cancelling notifications for bucket: $bucketId');
      final baseHash = bucketId.hashCode;

      // New clean 7000-range sweeps
      for (int i = 0; i < 7; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (7100 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      for (int i = 0; i < 3; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (7200 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 7300) & 0x7FFFFFFF,
        _localNotifications,
      );
      for (int i = 1; i <= 7; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (7400 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 7500) & 0x7FFFFFFF,
        _localNotifications,
      );
      await AlarmController.cancelAlert(
        (baseHash ^ 7600) & 0x7FFFFFFF,
        _localNotifications,
      );

      for (int i = 0; i < 4; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (7700 + (i * 25))) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 7800) & 0x7FFFFFFF,
        _localNotifications,
      );

      // Legacy fallback sweeps (to ensure clean migration for existing scheduled alarms)
      for (int i = 0; i < 3; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (100 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 200) & 0x7FFFFFFF,
        _localNotifications,
      );
      for (int i = 1; i <= 7; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (300 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 400) & 0x7FFFFFFF,
        _localNotifications,
      );
      await AlarmController.cancelAlert(
        (baseHash ^ 500) & 0x7FFFFFFF,
        _localNotifications,
      );
      for (int i = 0; i < 7; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (700 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }

      logI('✅ Cancelled all notifications for bucket ID: $bucketId');
    } catch (e, stack) {
      logE(
        '❌ Error cancelling notifications for bucket: $bucketId',
        error: e,
        stackTrace: stack,
      );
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
    return SettingsProvider().shouldSendNotification('goals', type: type);
  }

  Future<void> triggerMilestoneNotification(
    BucketModel bucket,
    int milestone,
  ) async {
    try {
      if (!await _canNotify('bucket_milestone')) return;
      final details = _getNotificationDetails();
      final baseHash = bucket.id.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'bucket_milestone',
        itemName: bucket.title,
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ (7700 + milestone)) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'bucket_milestone',
          'screen': 'bucketDetail',
          'targetId': bucket.id,
          'bucket_id': bucket.id,
          'bucketId': bucket.id,
          'milestone': milestone,
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering milestone notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerRewardTierNotification(
    BucketModel bucket,
    String tier,
  ) async {
    try {
      if (!await _canNotify('bucket_reward_tier_earned')) return;
      final details = _getNotificationDetails();
      final baseHash = bucket.id.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'bucket_reward_tier_earned',
        itemName: bucket.title,
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ 7800) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'bucket_reward_tier_earned',
          'screen': 'bucketDetail',
          'targetId': bucket.id,
          'bucket_id': bucket.id,
          'bucketId': bucket.id,
          'tier': tier,
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering reward tier notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerCompletionNotification(BucketModel bucket) async {
    try {
      if (!await _canNotify('bucket_completed')) return;
      final details = _getNotificationDetails();
      final baseHash = bucket.id.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'bucket_completed',
        itemName: bucket.title,
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ 7600) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'bucket_completed',
          'screen': 'bucket_list',
          'targetId': bucket.id,
          'bucket_id': bucket.id,
          'bucketId': bucket.id,
        }),
      );

      await cancelNotificationsForBucket(bucket.id);
    } catch (e, stack) {
      logE(
        '❌ Error triggering completion notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerMissedNotification(BucketModel bucket) async {
    try {
      if (!await _canNotify('bucket_status')) return;
      final details = _getNotificationDetails();
      final baseHash = bucket.id.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'bucket_status',
        itemName: bucket.title,
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ 600) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'bucket_status',
          'screen': 'bucketDetail',
          'targetId': bucket.id,
          'bucket_id': bucket.id,
          'bucketId': bucket.id,
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering missed notification',
        error: e,
        stackTrace: stack,
      );
    }
  }
}
