// lib/notifications/services/long_goal_notification_service.dart
//
// FIX (this pass): every title/body now goes through
// NotificationContentBuilder instead of hand-written sentences like
// "Your goal starts in 1 hour: X" / "Almost time! X starts in 10 minutes"
// — the same old style visible in the reported screenshot, since this
// service used near-identical phrasing to Weekly Task's.
//
// (Carries forward the earlier addition: triggerWeekCompleteNotification()
// for offline long_goal_week_complete feedback.)

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import '../../features/personal/task_model/long_goal/models/long_goal_model.dart';
import '../../widgets/logger.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';

class LongGoalNotificationService {
  static final LongGoalNotificationService _instance =
      LongGoalNotificationService._internal();

  factory LongGoalNotificationService() => _instance;

  LongGoalNotificationService._internal() {
    tz.initializeTimeZones();
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'long_goals';
  static const String _channelName = 'Long Goals Reminders';
  static const String _channelDescription =
      'Notifications for scheduled sessions, feedback slots, overdue checkups, and goal completions.';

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

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  bool _isDateScheduled(LongGoalModel goal, DateTime date) {
    final timeline = goal.timeline;
    if (timeline == null) return false;

    final dayOnly = _dateOnly(date);
    final rawStart = timeline.startDate != null
        ? DateTime.tryParse(timeline.startDate!)
        : null;
    final rawEnd = timeline.endDate != null
        ? DateTime.tryParse(timeline.endDate!)
        : null;
    final startDate = rawStart != null ? _dateOnly(rawStart) : null;
    final endDate = rawEnd != null ? _dateOnly(rawEnd) : null;

    if (startDate != null && dayOnly.isBefore(startDate)) return false;
    if (endDate != null && dayOnly.isAfter(endDate)) return false;

    final workingDays = timeline.workingDays ?? [];
    if (workingDays.isEmpty) return true;

    final dayName = _getWeekdayName(dayOnly);
    return workingDays.any((d) => d.toLowerCase() == dayName.toLowerCase());
  }

  String _getWeekdayName(DateTime date) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return days[date.weekday - 1];
  }

  String _getWeekIdForDate(LongGoalModel goal, DateTime date) {
    final startDateStr = goal.timeline?.startDate;
    if (startDateStr == null) return 'week_0';
    final rawStart = DateTime.tryParse(startDateStr);
    if (rawStart == null) return 'week_0';
    final diff = _dateOnly(date).difference(_dateOnly(rawStart)).inDays;
    final weekNumber = diff < 0 ? 1 : (diff ~/ 7) + 1;
    return 'week_$weekNumber';
  }

  DateTime? _parseTimeSlot(String? timeStr, DateTime referenceDate) {
    if (timeStr == null) return null;
    final parts = timeStr.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
      hour,
      minute,
    );
  }

  Future<void> scheduleNotificationsForGoal(
    LongGoalModel goal, {
    bool skipCancel = false,
  }) async {
    try {
      final goalId = goal.id;
      if (goalId == null || goalId.trim().isEmpty) {
        logW('⚠️ Cannot schedule notifications: Goal has empty ID.');
        return;
      }

      if (!skipCancel) {
        await cancelNotificationsForGoal(goalId);
      }

      if (goal.isCompleted) {
        logI('🔔 Goal is complete, skipping scheduling: ${goal.title}');
        return;
      }

      final timeline = goal.timeline;
      final goalName = goal.title;
      if (timeline == null) {
        logW('⚠️ Cannot schedule notifications: Goal $goalId has no timeline.');
        return;
      }

      final startDateStr = timeline.startDate;
      final endDateStr = timeline.endDate;
      if (startDateStr == null || endDateStr == null) {
        logW(
          '⚠️ Cannot schedule notifications: Goal $goalId has unspecified dates.',
        );
        return;
      }

      final startDate = DateTime.tryParse(startDateStr);
      final endDate = DateTime.tryParse(endDateStr);
      if (startDate == null || endDate == null) {
        logW(
          '⚠️ Cannot schedule notifications: Invalid date format for goal $goalId.',
        );
        return;
      }

      logI('🔔 Scheduling local notifications for goal: $goalName ($goalId)');

      final now = DateTime.now();
      final today = _dateOnly(now);
      final details = _getNotificationDetails();
      final baseHash = goal.id.hashCode;
      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final navSettings = SettingsProvider().notifications;
      final scheduledAlarmIds = await AlarmController.getScheduledAlarmIdsSafely();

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

      DateTime current = today;
      final limitDate = today.add(const Duration(days: 30));
      final lastDate = endDate.isBefore(limitDate) ? endDate : limitDate;

      int dayOffset = 0;
      while (!current.isAfter(lastDate)) {
        if (_isDateScheduled(goal, current)) {
          dayOffset++;

          final slot = timeline.dailyTimeSlot;
          if (slot != null && slot.startTime != null && slot.endTime != null) {
            final sessionStart = _parseTimeSlot(slot.startTime, current);
            final sessionEnd = _parseTimeSlot(slot.endTime, current);

            if (sessionStart != null &&
                sessionEnd != null &&
                sessionStart.isBefore(sessionEnd)) {
              final remind10m = sessionStart.subtract(
                const Duration(minutes: 10),
              );

              if (remind10m.isAfter(now)) {
                final copy = NotificationContentBuilder.build(
                  typeValue: 'long_goal_reminder',
                  itemName: goalName ?? 'Goal',
                  time: sessionStart,
                );
                await AlarmController.scheduleAlert(
                  id: (baseHash ^ dayOffset ^ 5000) & 0x7FFFFFFF,
                  title: copy.title,
                  body: copy.body,
                  scheduledTime: remind10m,
                  payload: jsonEncode({
                    'type': 'long_goal_reminder',
                    'targetId': goal.id,
                    'screen': 'longGoalDetail',
                    'goalId': goal.id,
                    'userId': goal.userId,
                  }),
                  notificationsSettings: navSettings,
                  localNotifications: _localNotifications,
                  notificationDetails: details,
                  location: location,
                  knownScheduledAlarmIds: scheduledAlarmIds,
                );
              }

              if (sessionStart.isAfter(now)) {
                final copy = NotificationContentBuilder.build(
                  typeValue: 'long_goal_started',
                  itemName: goalName ?? 'Goal',
                  time: sessionStart,
                );
                await AlarmController.scheduleAlert(
                  id: (baseHash ^ dayOffset ^ 5100) & 0x7FFFFFFF,
                  title: copy.title,
                  body: copy.body,
                  scheduledTime: sessionStart,
                  payload: jsonEncode({
                    'type': 'long_goal_started',
                    'targetId': goal.id,
                    'screen': 'longGoalDetail',
                    'goalId': goal.id,
                    'userId': goal.userId,
                  }),
                  notificationsSettings: navSettings,
                  localNotifications: _localNotifications,
                  notificationDetails: details,
                  location: location,
                  knownScheduledAlarmIds: scheduledAlarmIds,
                );
              }

              final durationMinutes = sessionEnd
                  .difference(sessionStart)
                  .inMinutes;
              final totalSlots = (durationMinutes / 20).floor();
              final weekId = _getWeekIdForDate(goal, current);

              for (int slotIndex = 1; slotIndex <= totalSlots; slotIndex++) {
                final slotTime = sessionStart.add(
                  Duration(minutes: slotIndex * 20),
                );
                if (slotTime.isAfter(now) &&
                    slotTime.isBefore(
                      sessionEnd.add(const Duration(minutes: 1)),
                    )) {
                  final copy = NotificationContentBuilder.build(
                    typeValue: 'long_goal_feedback',
                    itemName: goalName ?? 'Goal',
                    time: slotTime,
                  );
                  await AlarmController.scheduleAlert(
                    id:
                        (baseHash ^ dayOffset ^ (5200 + slotIndex)) &
                        0x7FFFFFFF,
                    title: copy.title,
                    body: copy.body,
                    scheduledTime: slotTime,
                    payload: jsonEncode({
                      'type': 'long_goal_feedback',
                      'targetId': goal.id,
                      'screen': 'addDailyFeedback',
                      'goalId': goal.id,
                      'weekId': weekId,
                      'userId': goal.userId,
                    }),
                    notificationsSettings: navSettings,
                    localNotifications: _localNotifications,
                    notificationDetails: details,
                    location: location,
                    knownScheduledAlarmIds: scheduledAlarmIds,
                  );
                }
              }
            }
          }
        }
        current = current.add(const Duration(days: 1));
      }

      final deadlines = [7, 3, 1];
      for (int i = 0; i < deadlines.length; i++) {
        final daysBefore = deadlines[i];
        final warnTime = DateTime(
          endDate.year,
          endDate.month,
          endDate.day,
          19,
          0,
        ).subtract(Duration(days: daysBefore));
        if (warnTime.isAfter(now)) {
          final copy = NotificationContentBuilder.build(
            typeValue: 'long_goal_deadline',
            itemName: goalName ?? 'Goal',
            time: warnTime,
          );
          await AlarmController.scheduleAlert(
            id: (baseHash ^ (5300 + i)) & 0x7FFFFFFF,
            title: copy.title,
            body: copy.body,
            scheduledTime: warnTime,
            payload: jsonEncode({
              'type': 'long_goal_deadline',
              'targetId': goal.id,
              'screen': 'longGoalDetail',
              'goalId': goal.id,
              'userId': goal.userId,
            }),
            notificationsSettings: navSettings,
            localNotifications: _localNotifications,
            notificationDetails: details,
            location: location,
            knownScheduledAlarmIds: scheduledAlarmIds,
          );
        }
      }

      DateTime overdueCurrent = endDate.add(const Duration(days: 1));
      int overdueOffset = 0;
      while (overdueOffset < 7) {
        if (_isDateScheduled(goal, overdueCurrent)) {
          final notificationTime = DateTime(
            overdueCurrent.year,
            overdueCurrent.month,
            overdueCurrent.day,
            7,
            0,
          );
          if (notificationTime.isAfter(now)) {
            final copy = NotificationContentBuilder.build(
              typeValue: 'long_goal_overdue',
              itemName: goalName ?? 'Goal',
              time: notificationTime,
            );
            await AlarmController.scheduleAlert(
              id: (baseHash ^ overdueOffset ^ 5400) & 0x7FFFFFFF,
              title: copy.title,
              body: copy.body,
              scheduledTime: notificationTime,
              payload: jsonEncode({
                'type': 'long_goal_overdue',
                'targetId': goal.id,
                'screen': 'longGoalDetail',
                'goalId': goal.id,
              }),
              notificationsSettings: navSettings,
              localNotifications: _localNotifications,
              notificationDetails: details,
              location: location,
              knownScheduledAlarmIds: scheduledAlarmIds,
            );
          }
        }
        overdueCurrent = overdueCurrent.add(const Duration(days: 1));
        overdueOffset++;
      }

      final completionTime = DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        19,
        0,
      );
      if (completionTime.isAfter(now)) {
        final copy = NotificationContentBuilder.build(
          typeValue: 'long_goal_status',
          itemName: goalName ?? 'Goal',
          time: completionTime,
        );
        await AlarmController.scheduleAlert(
          id: (baseHash ^ 5500) & 0x7FFFFFFF,
          title: copy.title,
          body: copy.body,
          scheduledTime: completionTime,
          payload: jsonEncode({
            'type': 'long_goal_status',
            'targetId': goal.id,
            'screen': 'longGoalSummary',
            'goalId': goal.id,
          }),
          notificationsSettings: navSettings,
          localNotifications: _localNotifications,
          notificationDetails: details,
          location: location,
          knownScheduledAlarmIds: scheduledAlarmIds,
        );
      }

      logI('✅ All notifications successfully scheduled for goal: $goalName');
    } catch (e, stack) {
      logE(
        '❌ Error scheduling notifications for goal: ${goal.id}',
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

  Future<void> triggerWeekCompleteNotification(LongGoalModel goal) async {
    try {
      if (!await _canNotify('long_goal_week_complete')) return;
      final details = _getNotificationDetails();
      final baseHash = goal.id.hashCode;
      final weekId = _getWeekIdForDate(goal, DateTime.now());

      final copy = NotificationContentBuilder.build(
        typeValue: 'long_goal_week_complete',
        itemName: goal.title ?? 'Goal',
        time: DateTime.now(),
      );

      await _localNotifications.show(
        id: (baseHash ^ weekId.hashCode ^ 5600) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'long_goal_week_complete',
          'targetId': goal.id,
          'screen': 'longGoalDetail',
          'goalId': goal.id,
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering week-complete notification',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> triggerMilestoneNotification(
    LongGoalModel goal,
    int milestone,
  ) async {
    try {
      if (!await _canNotify('long_goal_milestone')) return;
      final details = _getNotificationDetails();
      final baseHash = goal.id.hashCode;
      final copy = NotificationContentBuilder.build(
        typeValue: 'long_goal_milestone',
        itemName: goal.title ?? 'Goal',
        time: DateTime.now(),
        extra: {'percentage': milestone},
      );

      await _localNotifications.show(
        id: (baseHash ^ (5700 + milestone)) & 0x7FFFFFFF,
        title: copy.title,
        body: copy.body,
        notificationDetails: details,
        payload: jsonEncode({
          'type': 'long_goal_milestone',
          'targetId': goal.id,
          'screen': 'longGoalDetail',
          'goalId': goal.id,
          'percentage': milestone,
          'userId': goal.userId,
        }),
      );
    } catch (e, stack) {
      logE(
        '❌ Error triggering milestone notification for goal: ${goal.id}',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> cancelNotificationsForGoal(String goalId) async {
    if (goalId.trim().isEmpty) return;
    try {
      logI('🗑️ Cancelling notifications for goal: $goalId');
      final baseHash = goalId.hashCode;
      final ids = <int>{};

      for (int i = 0; i < 35; i++) {
        ids.add((baseHash ^ i ^ 5000) & 0x7FFFFFFF);
        ids.add((baseHash ^ i ^ 5100) & 0x7FFFFFFF);
        for (int slot = 1; slot <= 24; slot++) {
          ids.add((baseHash ^ i ^ (5200 + slot)) & 0x7FFFFFFF);
          ids.add((baseHash ^ i ^ (5000 + slot)) & 0x7FFFFFFF);
        }
        ids.add((baseHash ^ i ^ 5400) & 0x7FFFFFFF);
        ids.add((baseHash ^ i ^ 1000) & 0x7FFFFFFF);
        ids.add((baseHash ^ i ^ 2000) & 0x7FFFFFFF);
        ids.add((baseHash ^ i ^ 3000) & 0x7FFFFFFF);
        ids.add((baseHash ^ i ^ 4000) & 0x7FFFFFFF);
        ids.add((baseHash ^ i ^ 6000) & 0x7FFFFFFF);
      }

      ids.add((baseHash ^ 5500) & 0x7FFFFFFF);
      ids.add((baseHash ^ 7000) & 0x7FFFFFFF);
      for (int i = 0; i < 3; i++) {
        ids.add((baseHash ^ (5300 + i)) & 0x7FFFFFFF);
        ids.add((baseHash ^ (8000 + i)) & 0x7FFFFFFF);
      }
      for (final m in [25, 50, 75, 100]) {
        ids.add((baseHash ^ (5700 + m)) & 0x7FFFFFFF);
      }

      await AlarmController.cancelAlertsBatch(
        ids,
        _localNotifications,
        targetId: goalId,
      );

      logI('✅ Cancelled all scheduled notifications for goal ID: $goalId');
    } catch (e, stack) {
      logE(
        '❌ Error cancelling notifications for goal: $goalId',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> rescheduleNotificationsForGoal(LongGoalModel goal) async {
    final goalId = goal.id;
    if (goalId == null || goalId.trim().isEmpty) return;
    await cancelNotificationsForGoal(goalId);
    if (goal.isCompleted) return;
    await scheduleNotificationsForGoal(goal, skipCancel: true);
  }
}
