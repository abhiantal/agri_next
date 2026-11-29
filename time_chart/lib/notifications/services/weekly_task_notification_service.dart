// FILE: lib/notifications/services/weekly_task_notification_service.dart
//
// FIX (this pass): every title/body pair now goes through
// NotificationContentBuilder instead of hand-written sentences like
// "Starting in 1 hour: room cleaning" / "Almost time! room cleaning
// starts in 10 minutes" — that was the old style visible in the reported
// screenshot. See notification_content_builder.dart for the format.
//
// (Also carries forward the earlier fixes: the rolling 7-day scheduling
// window anchored to "today" instead of the task's original creation
// date, and offline weekly_task_deadline scheduling.)

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:intl/intl.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';

class WeeklyTaskNotificationService {
  static final WeeklyTaskNotificationService _instance =
      WeeklyTaskNotificationService._internal();

  factory WeeklyTaskNotificationService() => _instance;

  WeeklyTaskNotificationService._internal() {
    tz.initializeTimeZones();
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'tasks';
  static const String _channelName = 'Weekly Task Reminders';
  static const String _channelDescription =
      'Timezone-aware notifications for weekly session reminders, starting alerts, slot checkpoints, and status reports.';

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

  Future<void> scheduleNotificationsForTask(WeekTaskModel task) async {
    try {
      final taskId = task.id;
      final timeline = task.timeline;
      if (taskId == null || taskId.isEmpty || timeline == null) {
        logW(
          '⚠️ Skipping notification scheduling: missing task id or timeline',
        );
        return;
      }
      final taskName = task.aboutTask?.taskName ?? 'Weekly Task';
      logI('🔔 Scheduling notifications for weekly task: $taskName ($taskId)');

      await cancelNotificationsForTask(taskId);

      if (task.isCompleted) {
        logI('🔔 Task is complete, skipping scheduling: $taskName');
        return;
      }

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final details = _getNotificationDetails();
      final baseHash = taskId.hashCode;
      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;

      tz.Location location;
      try {
        final tzStr = timeline.timezone;
        location = (tzStr != null && tzStr != 'auto')
            ? tz.getLocation(tzStr)
            : tz.local;
      } catch (e) {
        logW('Timezone ${timeline.timezone} not found, using local');
        location = tz.local;
      }

      final taskStart = DateTime(
        timeline.startingDate.year,
        timeline.startingDate.month,
        timeline.startingDate.day,
      );
      final windowStart = today.isAfter(taskStart) ? today : taskStart;

      for (int dayIndex = 0; dayIndex < 7; dayIndex++) {
        final dayDate = windowStart.add(Duration(days: dayIndex));

        if (task.isDateScheduled(dayDate)) {
          final startParts = timeline.startingTime.split(':');
          final startHour = int.tryParse(startParts[0]) ?? 9;
          final startMin = startParts.length > 1
              ? int.tryParse(startParts[1]) ?? 0
              : 0;
          final dayStartingTime = DateTime(
            dayDate.year,
            dayDate.month,
            dayDate.day,
            startHour,
            startMin,
            0,
          );

          final endParts = timeline.endingTime.split(':');
          final endHour = int.tryParse(endParts[0]) ?? 17;
          final endMin = endParts.length > 1
              ? int.tryParse(endParts[1]) ?? 0
              : 0;
          final dayEndingTime = DateTime(
            dayDate.year,
            dayDate.month,
            dayDate.day,
            endHour,
            endMin,
            0,
          );

          final baseId =
              baseHash ^ dayDate.difference(DateTime(1970, 1, 1)).inDays;

          final reminder10m = dayStartingTime.subtract(
            const Duration(minutes: 10),
          );
          if (reminder10m.isAfter(now)) {
            final copy = NotificationContentBuilder.build(
              typeValue: 'weekly_task_reminder',
              itemName: taskName,
              time: dayStartingTime,
            );
            await AlarmController.scheduleAlert(
              id: (baseId ^ 3000) & 0x7FFFFFFF,
              title: copy.title,
              body: copy.body,
              scheduledTime: reminder10m,
              payload: jsonEncode({
                'type': 'weekly_task_reminder',
                'targetId': task.id,
                'screen': 'weekTaskDetail',
                'taskId': task.id,
                'userId': task.userId,
              }),
              notificationsSettings: navSettings,
              localNotifications: _localNotifications,
              notificationDetails: details,
              location: location,
            );
          }

          if (dayStartingTime.isAfter(now)) {
            final copy = NotificationContentBuilder.build(
              typeValue: 'weekly_task_started',
              itemName: taskName,
              time: dayStartingTime,
            );
            await AlarmController.scheduleAlert(
              id: (baseId ^ 3100) & 0x7FFFFFFF,
              title: copy.title,
              body: copy.body,
              scheduledTime: dayStartingTime,
              payload: jsonEncode({
                'type': 'weekly_task_started',
                'targetId': task.id,
                'screen': 'weekTaskDetail',
                'taskId': task.id,
                'userId': task.userId,
              }),
              notificationsSettings: navSettings,
              localNotifications: _localNotifications,
              notificationDetails: details,
              location: location,
            );
          }

          final durationInMinutes = dayEndingTime
              .difference(dayStartingTime)
              .inMinutes;
          final totalSlots = (durationInMinutes / 20).floor();
          final dateStr = DateFormat('dd-MM-yyyy').format(dayDate);

          for (int s = 1; s <= totalSlots; s++) {
            final slotTime = dayStartingTime.add(Duration(minutes: s * 20));
            if (slotTime.isAfter(now) && slotTime.isBefore(dayEndingTime)) {
              final copy = NotificationContentBuilder.build(
                typeValue: 'weekly_task_feedback',
                itemName: taskName,
                time: slotTime,
              );
              await AlarmController.scheduleAlert(
                id: (baseId ^ (3200 + s)) & 0x7FFFFFFF,
                title: copy.title,
                body: copy.body,
                scheduledTime: slotTime,
                payload: jsonEncode({
                  'type': 'weekly_task_feedback',
                  'targetId': task.id,
                  'screen': 'addWeekTaskFeedback',
                  'taskId': task.id,
                  'date': dateStr,
                  'userId': task.userId,
                }),
                notificationsSettings: navSettings,
                localNotifications: _localNotifications,
                notificationDetails: details,
                location: location,
              );
            }
          }

          if (dayEndingTime.isAfter(now)) {
            final copy = NotificationContentBuilder.build(
              typeValue: 'weekly_task_status',
              itemName: taskName,
              time: dayEndingTime,
            );
            await AlarmController.scheduleAlert(
              id: (baseId ^ 3300) & 0x7FFFFFFF,
              title: copy.title,
              body: copy.body,
              scheduledTime: dayEndingTime,
              payload: jsonEncode({
                'type': 'weekly_task_status',
                'targetId': task.id,
                'screen': 'weekTaskDetail',
                'taskId': task.id,
                'userId': task.userId,
              }),
              notificationsSettings: navSettings,
              localNotifications: _localNotifications,
              notificationDetails: details,
              location: location,
            );
          }
        }
      }

      await _scheduleDeadlines(
        task,
        taskName,
        baseHash,
        now,
        navSettings,
        details,
        location,
      );

      logI('✅ Weekly task local notifications successfully scheduled');
    } catch (e, stack) {
      logE(
        '❌ Error scheduling notifications for weekly task: ${task.id}',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> _scheduleDeadlines(
    WeekTaskModel task,
    String taskName,
    int baseHash,
    DateTime now,
    dynamic navSettings,
    NotificationDetails details,
    tz.Location location,
  ) async {
    final endDateStr = task.timeline?.endDate;
    if (endDateStr == null) return;
    final endDate = DateTime.tryParse(endDateStr);
    if (endDate == null) return;

    final deadlineSpecs = <int, String>{
      7: 'Deadline approaching for $taskName.',
      1: 'Deadline approaching for $taskName.',
      0: 'Deadline approaching for $taskName.',
    };

    for (final entry in deadlineSpecs.entries) {
      final daysBefore = entry.key;
      final warnTime = DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        19,
        0,
      ).subtract(Duration(days: daysBefore));

      if (warnTime.isAfter(now)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'weekly_task_deadline',
          itemName: taskName,
          time: warnTime,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ (3400 + daysBefore)) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: warnTime,
          payload: jsonEncode({
            'type': 'weekly_task_deadline',
            'targetId': task.id,
            'screen': 'weekTaskDetail',
            'taskId': task.id,
            'userId': task.userId,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
        );
      }
    }
  }

  Future<void> cancelNotificationsForTask(String taskId) async {
    try {
      logI('🗑️ Cancelling local notifications for weekly task: $taskId');
      final baseHash = taskId.hashCode;

      for (int dayIndex = 0; dayIndex < 7; dayIndex++) {
        final baseId = baseHash ^ dayIndex;
        // Clean 3000-range
        await AlarmController.cancelAlert(
          (baseId ^ 3000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 3100) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 3300) & 0x7FFFFFFF,
          _localNotifications,
        );
        for (int s = 1; s <= 30; s++) {
          await AlarmController.cancelAlert(
            (baseId ^ (3200 + s)) & 0x7FFFFFFF,
            _localNotifications,
          );
        }
        // Legacy sweeps
        await AlarmController.cancelAlert(
          (baseId ^ 1000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 2000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 4000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 6000) & 0x7FFFFFFF,
          _localNotifications,
        );
        for (int s = 1; s <= 30; s++) {
          await AlarmController.cancelAlert(
            (baseId ^ 5000 ^ s) & 0x7FFFFFFF,
            _localNotifications,
          );
        }
      }

      final today = DateTime.now();
      for (int offset = -1; offset < 8; offset++) {
        final d = DateTime(
          today.year,
          today.month,
          today.day,
        ).add(Duration(days: offset));
        final baseId = baseHash ^ d.difference(DateTime(1970, 1, 1)).inDays;
        // Clean 3000-range
        await AlarmController.cancelAlert(
          (baseId ^ 3000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 3100) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 3300) & 0x7FFFFFFF,
          _localNotifications,
        );
        for (int s = 1; s <= 30; s++) {
          await AlarmController.cancelAlert(
            (baseId ^ (3200 + s)) & 0x7FFFFFFF,
            _localNotifications,
          );
        }
        // Legacy sweeps
        await AlarmController.cancelAlert(
          (baseId ^ 1000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 2000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 4000) & 0x7FFFFFFF,
          _localNotifications,
        );
        await AlarmController.cancelAlert(
          (baseId ^ 6000) & 0x7FFFFFFF,
          _localNotifications,
        );
        for (int s = 1; s <= 30; s++) {
          await AlarmController.cancelAlert(
            (baseId ^ 5000 ^ s) & 0x7FFFFFFF,
            _localNotifications,
          );
        }
      }

      for (int i = 0; i <= 7; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (3400 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }
      for (int i = 0; i < 3; i++) {
        await AlarmController.cancelAlert(
          (baseHash ^ (9000 + i)) & 0x7FFFFFFF,
          _localNotifications,
        );
      }

      logI(
        '✅ Cancelled all scheduled notifications for weekly task ID: $taskId',
      );
    } catch (e, stack) {
      logE(
        '❌ Error cancelling notifications for weekly task: $taskId',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerWeekCompleteNotification(WeekTaskModel task) async {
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
        type: 'weekly_task_week_complete',
      )) {
        return;
      }
      final taskName = task.aboutTask?.taskName ?? 'Weekly Task';
      final baseHash = (task.id ?? '').hashCode;
      final copy = NotificationContentBuilder.build(
        typeValue: 'weekly_task_week_complete',
        itemName: taskName,
      );
      final details = _getNotificationDetails();
      await _localNotifications.show(
        id: (baseHash ^ 3500) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'weekly_task_week_complete',
          'targetId': task.id,
          'taskId': task.id,
          'screen': 'weekTaskDetail',
          'userId': task.userId,
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering week complete notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> rescheduleNotificationsForTask(WeekTaskModel task) async {
    if (task.id == null || task.id!.isEmpty) return;
    await scheduleNotificationsForTask(task);
  }
}
