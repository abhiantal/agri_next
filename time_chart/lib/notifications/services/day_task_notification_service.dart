// ============================================================
// FILE: lib/notifications/services/day_task_notification_service.dart
//
// FIX (this pass): title/body now go through NotificationContentBuilder
// for the new unified style (item name, module, type, time, content) —
// same redesign applied across all six offline services.
//
// (Carries forward earlier fixes: offline day_task_status scheduling,
// triggerVerificationFailedNotification(), status id in cancel.)
// ============================================================

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';

class DayTaskNotificationService {
  static final DayTaskNotificationService _instance =
      DayTaskNotificationService._internal();

  factory DayTaskNotificationService() => _instance;

  DayTaskNotificationService._internal() {
    tz.initializeTimeZones();
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'tasks';
  static const String _channelName = 'Task Reminders';
  static const String _channelDescription =
      'Notifications for task sessions, starting alerts, and task deadlines.';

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

  Future<void> scheduleNotificationsForTask(
    DayTaskModel task, {
    bool skipCancel = false,
  }) async {
    try {
      if (task.id.trim().isEmpty) {
        logW('⚠️ Skipping notifications for day task with empty ID');
        return;
      }
      final taskName = task.aboutTask.taskName.trim();
      if (taskName.isEmpty) {
        logW(
          '⚠️ Skipping notifications for day task with empty name (${task.id})',
        );
        return;
      }
      logI('🔔 Scheduling notifications for day task: $taskName (${task.id})');

      if (!skipCancel) {
        await cancelNotificationsForTask(task.id);
      }

      if (task.metadata.isComplete ||
          task.indicators.status == 'completed' ||
          task.timeline.completionTime != null ||
          task.indicators.status == 'cancelled' ||
          task.indicators.status == 'skipped' ||
          task.indicators.status == 'failed' ||
          task.indicators.status == 'missed') {
        logI('🔔 Task is complete or finished, skipping scheduling: $taskName');
        return;
      }

      final now = DateTime.now();
      final startOfToday = DateTime(now.year, now.month, now.day);
      final scheduledDate = task.scheduledDate;
      final taskDay = DateTime(
        scheduledDate.year,
        scheduledDate.month,
        scheduledDate.day,
      );
      if (taskDay.isBefore(startOfToday)) {
        logI(
          '🔔 Task is in the past ($scheduledDate), skipping scheduling: $taskName',
        );
        return;
      }

      final details = _getNotificationDetails();
      final baseHash = task.id.hashCode;
      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;

      tz.Location location;
      try {
        final tzStr = task.timeline.timezone;
        location = (tzStr != null && tzStr != 'auto')
            ? tz.getLocation(tzStr)
            : tz.local;
      } catch (e) {
        logW('Timezone ${task.timeline.timezone} not found, using local');
        location = tz.local;
      }

      final reminderTime = task.timeline.startingTime.subtract(
        const Duration(minutes: 10),
      );
      if (reminderTime.isAfter(now)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'day_task_reminder',
          itemName: taskName,
          time: task.timeline.startingTime,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 100) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: reminderTime,
          payload: jsonEncode({
            'type': 'day_task_reminder',
            'targetId': task.id,
            'taskId': task.id,
            'screen': 'dayTaskDetail',
            'userId': task.userId,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
        );
      }

      if (task.timeline.startingTime.isAfter(now)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'day_task_started',
          itemName: taskName,
          time: task.timeline.startingTime,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 200) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: task.timeline.startingTime,
          payload: jsonEncode({
            'type': 'day_task_started',
            'targetId': task.id,
            'taskId': task.id,
            'screen': 'dayTaskDetail',
            'userId': task.userId,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
        );
      }

      // Feedback window: once, at midpoint between startingTime and endingTime (per notification.md)
      final duration = task.timeline.endingTime.difference(
        task.timeline.startingTime,
      );
      final midpoint = task.timeline.startingTime.add(
        Duration(milliseconds: (duration.inMilliseconds / 2).round()),
      );
      if (midpoint.isAfter(now) &&
          midpoint.isBefore(task.timeline.endingTime)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'day_task_feedback_window',
          itemName: taskName,
          time: midpoint,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 300) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: midpoint,
          payload: jsonEncode({
            'type': 'day_task_feedback_window',
            'targetId': task.id,
            'taskId': task.id,
            'screen': 'dayTaskDetail',
            'userId': task.userId,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
        );
      }

      final taskDate =
          DateTime.tryParse(task.timeline.taskDate) ??
          task.timeline.startingTime;
      final endOfDay = DateTime(
        taskDate.year,
        taskDate.month,
        taskDate.day,
        23,
        59,
        59,
      );

      for (int h = 1; h <= 3; h++) {
        final overdueTime = task.timeline.endingTime.add(Duration(hours: h));
        // Overdue must strictly occur in the future AND on the same calendar day before midnight (23:59:59)!
        if (overdueTime.isAfter(now) && !overdueTime.isAfter(endOfDay)) {
          final copy = NotificationContentBuilder.build(
            typeValue: 'day_task_overdue',
            itemName: taskName,
            time: overdueTime,
          );
          await AlarmController.scheduleAlert(
            id: (baseHash ^ (400 + h)) & 0x7FFFFFFF,
            title: copy.title,
            body: copy.body,
            scheduledTime: overdueTime,
            payload: jsonEncode({
              'type': 'day_task_overdue',
              'targetId': task.id,
              'taskId': task.id,
              'screen': 'dayTaskDetail',
              'userId': task.userId,
            }),
            notificationsSettings: navSettings,
            localNotifications: _localNotifications,
            notificationDetails: details,
            location: location,
          );
        }
      }

      if (task.timeline.endingTime.isAfter(now)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'day_task_status',
          itemName: taskName,
          time: task.timeline.endingTime,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 500) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: task.timeline.endingTime,
          payload: jsonEncode({
            'type': 'day_task_status',
            'targetId': task.id,
            'taskId': task.id,
            'screen': 'dayTaskDetail',
            'userId': task.userId,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
        );
      }

      logI('✅ Day task notifications successfully scheduled');
    } catch (e, stack) {
      logE(
        '❌ Error scheduling notifications for task: ${task.id}',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerVerificationFailedNotification(DayTaskModel task) async {
    try {
      if (!SettingsProvider().isInitialized) {
        try {
          await SettingsProvider().initialize();
        } catch (e) {
          logW('⚠️ SettingsProvider init skipped: $e');
        }
      }
      if (!await SettingsProvider().shouldSendNotification(
        'tasks',
        type: 'day_task_verification_failed',
      )) {
        return;
      }
      final details = _getNotificationDetails();
      final baseHash = task.id.hashCode;

      final copy = NotificationContentBuilder.build(
        typeValue: 'day_task_verification_failed',
        itemName: task.aboutTask.taskName,
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ 550) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'day_task_verification_failed',
          'targetId': task.id,
          'taskId': task.id,
          'screen': 'dayTaskDetail',
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering verification-failed notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> cancelNotificationsForTask(String taskId) async {
    try {
      if (taskId.trim().isEmpty) return;
      logI('🗑️ Cancelling local notifications for day task: $taskId');
      final baseHash = taskId.hashCode;

      for (int i = 0; i < 3; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (100 + i)) & 0x7FFFFFFF,
          _localNotifications,
          tag: 'day_task_reminder',
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 200) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'day_task_started',
      );
      await AlarmController.cancelAlert(
        (baseHash ^ 300) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'day_task_feedback_window',
      );
      for (int i = 1; i <= 50; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (300 + i)) & 0x7FFFFFFF,
          _localNotifications,
          tag: 'day_task_feedback_window',
        );
      }
      for (int i = 1; i <= 3; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (400 + i)) & 0x7FFFFFFF,
          _localNotifications,
          tag: 'day_task_overdue',
        );
      }
      await AlarmController.cancelAlert(
        (baseHash ^ 500) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'day_task_status',
      );
      await AlarmController.cancelAlert(
        (baseHash ^ 550) & 0x7FFFFFFF,
        _localNotifications,
        tag: 'day_task_verification_failed',
      );

      logI('✅ Cancelled all scheduled notifications for day task ID: $taskId');
    } catch (e, stack) {
      logE(
        '❌ Error cancelling notifications for task: $taskId',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> rescheduleNotificationsForTask(DayTaskModel task) async {
    await cancelNotificationsForTask(task.id);
    if (task.metadata.isComplete ||
        task.indicators.status == 'completed' ||
        task.timeline.completionTime != null ||
        task.indicators.status == 'cancelled' ||
        task.indicators.status == 'skipped' ||
        task.indicators.status == 'failed' ||
        task.indicators.status == 'missed') {
      logI(
        '🔔 Task ${task.id} is complete/finished. Alarms cancelled, skipping reschedule.',
      );
      return;
    }
    await scheduleNotificationsForTask(task, skipCancel: true);
  }
}
