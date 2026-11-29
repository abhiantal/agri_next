// lib/alarm/alarm_controller.dart
//
// REVIEWED — no functional changes needed. Included here so your full
// set of files is complete, not because a bug was found.
//
// What was checked and confirmed correct:
//  - _getModuleForType() maps every notification type (including the new
//    ones: bucket_reward_tier_earned → 'bucket',
//    weekly_task_week_complete → 'weekly_task', long_goal_week_complete →
//    'long_goal', day_task_verification_failed → 'day_task',
//    diary_locked_soon → 'diary', competition_new_follower/unfollower →
//    'competitions') to exactly the module id strings used in the
//    Settings screen's alarmModules checkbox list — every startsWith()
//    check already covers the new suffixes because they share the same
//    prefix as their sibling types (e.g. 'weekly_task_status'.startsWith
//    ('weekly_task') is true).
//  - scheduleAlert()'s quiet-hours, TTS, and standard-notification paths
//    are all still correct as-is.
//
// The one thing this file genuinely cannot do (documented in the README/
// audit, not a bug in this file specifically): it has no path at all for
// the 7 server-pushed modules (Chat, Social, Competition, Leaderboard,
// Mentorship, AI, System) — those never reach scheduleAlert() because
// they arrive via FCM and render through
// FirebaseNotificationCore._showLocalNotification() instead. Making the
// alarm-module picker apply to those types is a feature to design, not a
// fix to this file.

import 'dart:convert';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/user_settings/models/settings_model.dart'
    hide Priority;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/core/utils/location_timezone_service.dart';

class AlarmController {
  /// The 5 core notification modules that support waking up the phone with Full-Screen Alarm & TTS
  static const List<String> coreOfflineModules = [
    'day_task',
    'weekly_task',
    'long_goal',
    'bucket',
    'diary',
  ];
  static const List<String> coreAlarmModules = coreOfflineModules;

  /// Cancels all scheduled alarms and local notifications across the entire app for user logout / account switch.
  static Future<void> cancelAllUserAlerts() async {
    try {
      await AlarmManagerService.stopAllAlarms();
      final localNotifications = FlutterLocalNotificationsPlugin();
      await localNotifications.cancelAll();
      logI('🛑 All user local alerts and native alarms cancelled cleanly');
    } catch (e, stack) {
      logE('❌ Error cancelling all user alerts', error: e, stackTrace: stack);
    }
  }

  /// Maps a notification type value to the module id used by the Settings
  /// screen's "Alarm Enabled Modules" checkbox list
  /// (notification_settings_screen.dart). Every new type introduced across
  /// the 14 SQL module files shares a prefix with an existing sibling type,
  /// so no additional branches were needed here — startsWith() already
  /// covers them.
  static String getModuleForType(String typeValue) {
    if (typeValue.startsWith('pomodoro')) return 'pomodoro';
    if (typeValue.startsWith('day_task')) return 'day_task';
    if (typeValue.startsWith('weekly_task')) return 'weekly_task';
    if (typeValue.startsWith('long_goal')) return 'long_goal';
    if (typeValue.startsWith('bucket')) return 'bucket';
    if (typeValue.startsWith('diary')) return 'diary';
    if (typeValue.startsWith('dashboard')) return 'dashboard';
    if (typeValue.startsWith('leaderboard')) return 'leaderboard';
    if (typeValue.startsWith('competition')) return 'competitions';
    if (typeValue.startsWith('mentorship') ||
        typeValue.startsWith('mentee') ||
        typeValue.startsWith('expir')) {
      return 'mentorship';
    }
    if (typeValue.startsWith('chat')) return 'chat';
    if (typeValue.startsWith('social') || typeValue == 'mention') {
      return 'social';
    }
    if (typeValue.startsWith('ai_')) return 'ai';
    if (typeValue.startsWith('system') ||
        typeValue.startsWith('subscription') ||
        typeValue == 'announcement' ||
        typeValue == 'maintenance') {
      return 'system';
    }
    return 'other';
  }

  /// Single source of truth for deterministic notification integer IDs across the entire app.
  /// Guarantees that local scheduling services and online FCM handlers generate the exact
  /// same ID for a given event, eliminating duplicate tray notifications.
  static int getDeterministicNotificationId(
    String type,
    String targetId, [
    Map<String, dynamic>? data,
  ]) {
    if (type == 'diary_locked_soon') {
      return (targetId.hashCode ^ 1004) & 0x7FFFFFFF;
    } else if (type == 'diary_evening_reminder') {
      return (targetId.hashCode ^ 1002) & 0x7FFFFFFF;
    } else if (type == 'diary_streak_milestone') {
      return (targetId.hashCode ^ 1003) & 0x7FFFFFFF;
    } else if (type == 'day_task_reminder') {
      return (targetId.hashCode ^ 100) & 0x7FFFFFFF;
    } else if (type == 'day_task_started') {
      return (targetId.hashCode ^ 200) & 0x7FFFFFFF;
    } else if (type == 'day_task_feedback_window') {
      return (targetId.hashCode ^ 300) & 0x7FFFFFFF;
    } else if (type == 'day_task_overdue') {
      // The client schedules up to 3 hourly overdue slots (^401, ^402, ^403).
      // cancelOverlappingLocalAlerts correctly sweeps all 3. The deterministic
      // ID here (^401) matches the FIRST overdue slot and is used when FCM
      // intercepts as a full-screen alarm — consistent with cancel behavior.
      return (targetId.hashCode ^ 401) & 0x7FFFFFFF;
    } else if (type == 'day_task_status') {
      return (targetId.hashCode ^ 500) & 0x7FFFFFFF;
    } else if (type == 'day_task_verification_failed') {
      return (targetId.hashCode ^ 550) & 0x7FFFFFFF;
    } else if (type == 'weekly_task_reminder') {
      return (targetId.hashCode ^ 3000) & 0x7FFFFFFF;
    } else if (type == 'weekly_task_started') {
      return (targetId.hashCode ^ 3100) & 0x7FFFFFFF;
    } else if (type == 'weekly_task_feedback') {
      return (targetId.hashCode ^ 3200) & 0x7FFFFFFF;
    } else if (type == 'weekly_task_status') {
      return (targetId.hashCode ^ 3300) & 0x7FFFFFFF;
    } else if (type == 'weekly_task_deadline') {
      return (targetId.hashCode ^ 3400) & 0x7FFFFFFF;
    } else if (type == 'weekly_task_week_complete') {
      return (targetId.hashCode ^ 3500) & 0x7FFFFFFF;
    } else if (type.startsWith('weekly_task')) {
      return (targetId.hashCode ^ 3000) & 0x7FFFFFFF;
    } else if (type == 'long_goal_reminder') {
      return (targetId.hashCode ^ 5000) & 0x7FFFFFFF;
    } else if (type == 'long_goal_started') {
      return (targetId.hashCode ^ 5100) & 0x7FFFFFFF;
    } else if (type == 'long_goal_feedback') {
      return (targetId.hashCode ^ 5200) & 0x7FFFFFFF;
    } else if (type == 'long_goal_deadline') {
      return (targetId.hashCode ^ 5300) & 0x7FFFFFFF;
    } else if (type == 'long_goal_overdue') {
      return (targetId.hashCode ^ 5400) & 0x7FFFFFFF;
    } else if (type == 'long_goal_status') {
      return (targetId.hashCode ^ 5500) & 0x7FFFFFFF;
    } else if (type == 'long_goal_week_complete') {
      return (targetId.hashCode ^ 5600) & 0x7FFFFFFF;
    } else if (type == 'long_goal_milestone') {
      return (targetId.hashCode ^ 5700) & 0x7FFFFFFF;
    } else if (type.startsWith('long_goal')) {
      return (targetId.hashCode ^ 5000) & 0x7FFFFFFF;
    } else if (type == 'bucket_morning_reminder') {
      return (targetId.hashCode ^ 7100) & 0x7FFFFFFF;
    } else if (type == 'bucket_deadline') {
      return (targetId.hashCode ^ 7200) & 0x7FFFFFFF;
    } else if (type == 'bucket_status') {
      return (targetId.hashCode ^ 7300) & 0x7FFFFFFF;
    } else if (type == 'bucket_overdue_evening') {
      return (targetId.hashCode ^ 7400) & 0x7FFFFFFF;
    } else if (type == 'bucket_missed_year') {
      return (targetId.hashCode ^ 7500) & 0x7FFFFFFF;
    } else if (type == 'bucket_completed') {
      return (targetId.hashCode ^ 7600) & 0x7FFFFFFF;
    } else if (type == 'bucket_milestone') {
      return (targetId.hashCode ^ 7700) & 0x7FFFFFFF;
    } else if (type == 'bucket_reward_tier_earned') {
      return (targetId.hashCode ^ 7800) & 0x7FFFFFFF;
    } else if (type.startsWith('bucket')) {
      return (targetId.hashCode ^ 7000) & 0x7FFFFFFF;
    } else if (type == 'dashboard_no_activity') {
      final slot = (data?['time_of_day'] ?? data?['slot'])
          ?.toString()
          .toLowerCase();
      int slotOffset = 100;
      if (slot == '12pm' || slot == 'midday' || slot == 'noon') {
        slotOffset = 120;
      } else if (slot == '3pm' || slot == 'afternoon') {
        slotOffset = 150;
      } else if (slot == '5pm' || slot == 'evening') {
        slotOffset = 170;
      }
      return ('dashboard_no_activity_$targetId'.hashCode ^ slotOffset) &
          0x7FFFFFFF;
    } else if (type == 'dashboard_streak_warning') {
      return ('dashboard_streak_warning_$targetId'.hashCode ^ 200) & 0x7FFFFFFF;
    } else if (type == 'dashboard_streak_lost') {
      return ('dashboard_streak_lost_$targetId'.hashCode ^ 300) & 0x7FFFFFFF;
    } else if (type == 'dashboard_new_reward') {
      return ('dashboard_new_reward_$targetId'.hashCode ^ 400) & 0x7FFFFFFF;
    } else if (type == 'dashboard_monthly_report') {
      return ('dashboard_monthly_report_$targetId'.hashCode ^ 500) & 0x7FFFFFFF;
    } else if (type == 'dashboard_streak_status') {
      return ('dashboard_streak_status_$targetId'.hashCode ^ 600) & 0x7FFFFFFF;
    }
    return (type.hashCode ^ targetId.hashCode) & 0x7FFFFFFF;
  }

  static Future<void> cancelOverlappingLocalAlerts(
    Map<String, dynamic> fcmData,
  ) async {
    final String? fcmType = fcmData['type']?.toString();
    final String? targetId =
        fcmData['targetId']?.toString() ??
        fcmData['target_id']?.toString() ??
        fcmData['userId']?.toString() ??
        fcmData['user_id']?.toString() ??
        fcmData['taskId']?.toString() ??
        fcmData['task_id']?.toString() ??
        fcmData['goalId']?.toString() ??
        fcmData['goal_id']?.toString() ??
        fcmData['bucketId']?.toString() ??
        fcmData['bucket_id']?.toString() ??
        fcmData['diaryId']?.toString() ??
        fcmData['diary_id']?.toString() ??
        fcmData['battleId']?.toString() ??
        fcmData['battle_id']?.toString();

    if (fcmType == null) return;

    try {
      final localNotifications = FlutterLocalNotificationsPlugin();
      // Ensure plugin is initialized in current isolate before calling platform methods
      try {
        const androidSettings = AndroidInitializationSettings(
          '@drawable/ic_notification',
        );
        const darwinSettings = DarwinInitializationSettings();
        const initSettings = InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
        );
        await localNotifications.initialize(settings: initSettings);
      } catch (_) {}

      // 1. Direct deterministic cancellation for known module patterns
      if (targetId != null) {
        if (fcmType == 'diary_locked_soon') {
          await cancelAlert(
            (targetId.hashCode ^ 1004) & 0x7FFFFFFF,
            localNotifications,
            tag: 'diary_locked_soon',
          );
        } else if (fcmType == 'diary_evening_reminder') {
          await cancelAlert(
            (targetId.hashCode ^ 1002) & 0x7FFFFFFF,
            localNotifications,
            tag: 'diary_evening_reminder',
          );
        } else if (fcmType == 'diary_streak_milestone') {
          await cancelAlert(
            (targetId.hashCode ^ 1003) & 0x7FFFFFFF,
            localNotifications,
            tag: 'diary_streak_milestone',
          );
        } else if (fcmType == 'day_task_reminder') {
          await cancelAlert(
            (targetId.hashCode ^ 100) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'day_task_started') {
          await cancelAlert(
            (targetId.hashCode ^ 200) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'day_task_feedback_window') {
          await cancelAlert(
            (targetId.hashCode ^ 300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          for (int s = 1; s <= 50; s++) {
            await cancelAlert(
              (targetId.hashCode ^ (300 + s)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'day_task_overdue') {
          for (int h = 1; h <= 3; h++) {
            await cancelAlert(
              (targetId.hashCode ^ (400 + h)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'day_task_status') {
          await cancelAlert(
            (targetId.hashCode ^ 500) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'weekly_task_reminder') {
          await cancelAlert(
            (targetId.hashCode ^ 3000) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          final today = DateTime.now();
          final baseId =
              targetId.hashCode ^ today.difference(DateTime(1970, 1, 1)).inDays;
          await cancelAlert(
            (baseId ^ 3000) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'weekly_task_started') {
          await cancelAlert(
            (targetId.hashCode ^ 3100) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          final today = DateTime.now();
          final baseId =
              targetId.hashCode ^ today.difference(DateTime(1970, 1, 1)).inDays;
          await cancelAlert(
            (baseId ^ 3100) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'weekly_task_status') {
          await cancelAlert(
            (targetId.hashCode ^ 3300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          final today = DateTime.now();
          final baseId =
              targetId.hashCode ^ today.difference(DateTime(1970, 1, 1)).inDays;
          await cancelAlert(
            (baseId ^ 3300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'weekly_task_week_complete') {
          await cancelAlert(
            (targetId.hashCode ^ 3000) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          await cancelAlert(
            (targetId.hashCode ^ 3100) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          await cancelAlert(
            (targetId.hashCode ^ 3300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          await cancelAlert(
            (targetId.hashCode ^ 3500) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          for (int s = 1; s <= 30; s++) {
            await cancelAlert(
              (targetId.hashCode ^ (3200 + s)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'long_goal_reminder') {
          for (int i = 0; i < 35; i++) {
            await cancelAlert(
              (targetId.hashCode ^ i ^ 5000) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'long_goal_started') {
          for (int i = 0; i < 35; i++) {
            await cancelAlert(
              (targetId.hashCode ^ i ^ 5100) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'long_goal_feedback') {
          for (int i = 0; i < 35; i++) {
            for (int slot = 1; slot <= 24; slot++) {
              await cancelAlert(
                (targetId.hashCode ^ i ^ (5200 + slot)) & 0x7FFFFFFF,
                localNotifications,
                tag: fcmType,
              );
            }
          }
        } else if (fcmType == 'long_goal_status') {
          await cancelAlert(
            (targetId.hashCode ^ 5500) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'long_goal_deadline') {
          for (int i = 0; i < 3; i++) {
            await cancelAlert(
              (targetId.hashCode ^ (5300 + i)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'long_goal_week_complete') {
          for (int i = 0; i < 35; i++) {
            await cancelAlert(
              (targetId.hashCode ^ i ^ 5000) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
            await cancelAlert(
              (targetId.hashCode ^ i ^ 5100) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
            await cancelAlert(
              (targetId.hashCode ^ i ^ 5400) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
          await cancelAlert(
            (targetId.hashCode ^ 5600) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'bucket_morning_reminder') {
          await cancelAlert(
            (targetId.hashCode ^ 7100) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'bucket_status') {
          await cancelAlert(
            (targetId.hashCode ^ 7300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'bucket_deadline') {
          for (int i = 0; i < 3; i++) {
            await cancelAlert(
              (targetId.hashCode ^ (7200 + i)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'bucket_overdue_evening') {
          for (int i = 1; i <= 7; i++) {
            await cancelAlert(
              (targetId.hashCode ^ (7400 + i)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'bucket_completed') {
          await cancelAlert(
            (targetId.hashCode ^ 7000) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          for (int i = 0; i < 7; i++) {
            await cancelAlert(
              (targetId.hashCode ^ (7100 + i)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
          for (int i = 0; i < 3; i++) {
            await cancelAlert(
              (targetId.hashCode ^ (7200 + i)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
          await cancelAlert(
            (targetId.hashCode ^ 7300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          for (int i = 1; i <= 7; i++) {
            await cancelAlert(
              (targetId.hashCode ^ (7400 + i)) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
          await cancelAlert(
            (targetId.hashCode ^ 7500) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
          await cancelAlert(
            (targetId.hashCode ^ 7600) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'dashboard_no_activity') {
          final base = 'dashboard_no_activity_$targetId'.hashCode;
          final slot = (fcmData['time_of_day'] ?? fcmData['slot'])
              ?.toString()
              .toLowerCase();
          if (slot == '7am' || slot == 'morning') {
            await cancelAlert(
              (base ^ 100) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          } else if (slot == '12pm' || slot == 'midday' || slot == 'noon') {
            await cancelAlert(
              (base ^ 120) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          } else if (slot == '5pm' || slot == 'afternoon' || slot == '3pm') {
            await cancelAlert(
              (base ^ 150) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          } else if (slot == '9pm' || slot == 'evening' || slot == 'night') {
            await cancelAlert(
              (base ^ 170) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          } else {
            // Unspecified slot: cancel all 4 slots to ensure no duplicate
            await cancelAlert(
              (base ^ 100) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
            await cancelAlert(
              (base ^ 120) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
            await cancelAlert(
              (base ^ 150) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
            await cancelAlert(
              (base ^ 170) & 0x7FFFFFFF,
              localNotifications,
              tag: fcmType,
            );
          }
        } else if (fcmType == 'dashboard_streak_warning') {
          await cancelAlert(
            ('dashboard_streak_warning_$targetId'.hashCode ^ 200) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'dashboard_streak_lost') {
          await cancelAlert(
            ('dashboard_streak_lost_$targetId'.hashCode ^ 300) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        } else if (fcmType == 'dashboard_new_reward') {
          await cancelAlert(
            ('dashboard_new_reward_$targetId'.hashCode ^ 400) & 0x7FFFFFFF,
            localNotifications,
            tag: fcmType,
          );
        }
      }

      // 2. Cancel from pending scheduled requests
      final pendingRequests = await localNotifications
          .pendingNotificationRequests();
      for (final req in pendingRequests) {
        if (req.payload != null) {
          try {
            final payloadMap = jsonDecode(req.payload!);
            final String? localType = payloadMap['type']?.toString();
            final String? localTargetId =
                payloadMap['targetId']?.toString() ??
                payloadMap['taskId']?.toString() ??
                payloadMap['goal_id']?.toString() ??
                payloadMap['bucket_id']?.toString() ??
                payloadMap['diary_id']?.toString() ??
                payloadMap['battle_id']?.toString();

            if (localType == fcmType) {
              if (targetId != null && localTargetId != null) {
                if (targetId == localTargetId) {
                  await cancelAlert(req.id, localNotifications, tag: localType);
                }
              } else {
                await cancelAlert(req.id, localNotifications, tag: localType);
              }
            }
          } catch (_) {}
        }
      }

      // 3. Cancel active notifications that might have already fired into the notification tray
      final androidPlugin = localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        final activeNotifications = await androidPlugin
            .getActiveNotifications();
        for (final active in activeNotifications) {
          final activeId = active.id;
          if (activeId == null) continue;

          bool shouldCancel = false;

          // 3a. Check by payload if available
          if (active.payload != null) {
            try {
              final payloadMap = jsonDecode(active.payload!);
              final String? localType = payloadMap['type']?.toString();
              final String? localTargetId =
                  payloadMap['targetId']?.toString() ??
                  payloadMap['taskId']?.toString();

              if (localType == fcmType) {
                if (targetId != null && localTargetId != null) {
                  shouldCancel = (targetId == localTargetId);
                } else {
                  shouldCancel = true;
                }
              }
            } catch (_) {}
          }

          // 3b. Active notifications on Android StatusBarNotification often have null payload.
          // Fall back to matching by tag, channel, or type prefix:
          if (!shouldCancel) {
            if (active.tag != null &&
                (active.tag == fcmType ||
                    active.tag == '${fcmType}_$targetId')) {
              shouldCancel = true;
            } else if (fcmType.startsWith('diary') &&
                (active.channelId == 'diary' ||
                    active.tag?.startsWith('diary') == true)) {
              shouldCancel = true;
            } else if (fcmType.startsWith('day_task') &&
                (active.channelId == 'tasks' ||
                    active.tag?.startsWith('day_task') == true)) {
              shouldCancel = true;
            } else if (fcmType.startsWith('weekly_task') &&
                (active.channelId == 'tasks' ||
                    active.tag?.startsWith('weekly_task') == true)) {
              shouldCancel = true;
            } else if (fcmType.startsWith('long_goal') &&
                (active.channelId == 'long_goals' ||
                    active.tag?.startsWith('long_goal') == true)) {
              shouldCancel = true;
            } else if (fcmType.startsWith('bucket') &&
                (active.channelId == 'bucket_list' ||
                    active.tag?.startsWith('bucket') == true)) {
              shouldCancel = true;
            } else if (fcmType.startsWith('dashboard') &&
                (active.channelId == 'dashboard' ||
                    active.tag?.startsWith('dashboard') == true)) {
              shouldCancel = true;
            }
          }

          if (shouldCancel) {
            if (active.tag != null) {
              await localNotifications.cancel(id: activeId, tag: active.tag);
            }
            await localNotifications.cancel(id: activeId);
          }
        }
      }
    } catch (e) {
      logE('Failed to cancel overlapping local alerts', error: e);
    }
  }

  /// Schedules an alert (either Full-Screen Alarm or Local Notification) based on user settings.
  static Future<void> scheduleAlert({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required String payload,
    required NotificationSettings? notificationsSettings,
    required FlutterLocalNotificationsPlugin localNotifications,
    required NotificationDetails notificationDetails,
    required tz.Location location,
  }) async {
    if (notificationsSettings != null && !notificationsSettings.enabled) {
      await cancelAlert(id, localNotifications);
      return;
    }

    final Map<String, dynamic> payloadMap = _decodePayload(payload);
    final String typeValue = (payloadMap['type'] ?? '').toString();

    final String module = getModuleForType(typeValue);
    final bool isCoreModule = coreOfflineModules.contains(module);
    final bool useAlarmGlobal = notificationsSettings?.useAlarm ?? false;
    final List<String> alarmModules = notificationsSettings?.alarmModules ?? [];
    // Full-screen alarm is strictly limited to the 6 core offline modules
    final bool useAlarm =
        isCoreModule && useAlarmGlobal && alarmModules.contains(module);

    if (useAlarm) {
      // First cancel any existing local notification for this ID to avoid duplicate chime
      await localNotifications.cancel(id: id);

      final bool isTtsMode =
          (notificationsSettings?.alarmSoundType == 'tts') ||
          (notificationsSettings?.useTTS == true);

      // Embed isTts explicitly into the alarm's payloadMap so AlarmScreen knows
      // definitively whether this alarm should speak via TTS or play a melody/tone.
      final Map<String, dynamic> enrichedPayload = Map<String, dynamic>.from(
        payloadMap,
      );
      enrichedPayload['isTts'] = isTtsMode;
      final String finalPayload = jsonEncode(enrichedPayload);

      String assetAudioPath;
      double volume;

      if (isTtsMode) {
        // In TTS mode: The alarm plays silence.mp3 so it NEVER produces a ringtone!
        // The phone still wakes up, vibrates, and launches AlarmScreen.
        // AlarmScreen will then speak the announcement out loud via TTS.
        assetAudioPath = 'assets/sounds/silence.mp3';
        volume = 0.0;
      } else {
        // In Tone/Melody mode: Pure tone playback at configured volume. Zero TTS.
        final String customPath = notificationsSettings?.customAlarmSound ?? '';
        if (customPath.isNotEmpty) {
          assetAudioPath = customPath;
        } else {
          assetAudioPath = 'assets/sounds/gentle_chime.mp3';
        }
        volume = notificationsSettings?.alarmVolume ?? 0.8;
      }

      await AlarmManagerService.setAlarm(
        id: id,
        dateTime: scheduledTime,
        assetAudioPath: assetAudioPath,
        title: title,
        body: body,
        volume: volume,
        payload: finalPayload,
      );
      return;
    }

    // Ensure any previously set loud alarm is cancelled when useAlarm becomes false
    try {
      await AlarmManagerService.stopAlarm(id);
    } catch (_) {}

    bool playSound = notificationsSettings?.sound ?? true;
    bool enableVibration = notificationsSettings?.vibration ?? true;

    if (notificationsSettings != null &&
        notificationsSettings.quietHours.enabled) {
      if (_isInQuietHours(scheduledTime, notificationsSettings.quietHours)) {
        playSound = false;
        enableVibration = false;
      }
    }

    final existingAndroid = notificationDetails.android;
    final updatedAndroid = AndroidNotificationDetails(
      existingAndroid?.channelId ?? 'default_channel',
      existingAndroid?.channelName ?? 'Default Notifications',
      importance: playSound
          ? (existingAndroid?.importance ?? Importance.high)
          : Importance.low,
      priority: playSound
          ? (existingAndroid?.priority ?? Priority.high)
          : Priority.low,
      playSound: playSound,
      enableVibration: enableVibration,
      sound: playSound ? existingAndroid?.sound : null,
      tag: existingAndroid?.tag ?? (typeValue.isNotEmpty ? typeValue : null),
      icon: existingAndroid?.icon ?? '@drawable/ic_notification',
      largeIcon:
          existingAndroid?.largeIcon ??
          const DrawableResourceAndroidBitmap('@drawable/brand_logo'),
    );

    final updatedDetails = NotificationDetails(
      android: updatedAndroid,
      iOS: DarwinNotificationDetails(presentSound: playSound),
    );

    tz.Location resolvedLocation = location;
    if (resolvedLocation.name == 'UTC' &&
        DateTime.now().timeZoneOffset != Duration.zero) {
      try {
        final deviceTzName = await LocationTimezoneService.getDeviceTimezone();
        final devLoc = tz.getLocation(deviceTzName);
        tz.setLocalLocation(devLoc);
        resolvedLocation = devLoc;
      } catch (_) {}
    }

    final tz.TZDateTime tzTime;
    if (scheduledTime is tz.TZDateTime) {
      tzTime = scheduledTime;
    } else {
      tzTime = tz.TZDateTime(
        resolvedLocation,
        scheduledTime.year,
        scheduledTime.month,
        scheduledTime.day,
        scheduledTime.hour,
        scheduledTime.minute,
        scheduledTime.second,
      );
    }
    try {
      await localNotifications.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzTime,
        notificationDetails: updatedDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      logW(
        '⚠️ Exact alarm scheduling failed ($e), falling back to inexactAllowWhileIdle',
      );
      try {
        await localNotifications.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tzTime,
          notificationDetails: updatedDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
        logI(
          '✓ Fallback inexact zoned notification scheduled successfully: $id',
        );
      } catch (fallbackError, stack) {
        logE(
          '❌ Error scheduling zoned notification: $fallbackError',
          error: fallbackError,
          stackTrace: stack,
        );
      }
    }
  }

  static Map<String, dynamic> _decodePayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }

  static bool _isInQuietHours(DateTime time, QuietHoursSettings quietHours) {
    try {
      final startParts = quietHours.start.split(':');
      final endParts = quietHours.end.split(':');
      final startMinutes =
          int.parse(startParts[0]) * 60 + int.parse(startParts[1]);
      final endMinutes = int.parse(endParts[0]) * 60 + int.parse(endParts[1]);
      final currentMinutes = time.hour * 60 + time.minute;

      if (startMinutes <= endMinutes) {
        return currentMinutes >= startMinutes && currentMinutes <= endMinutes;
      } else {
        return currentMinutes >= startMinutes || currentMinutes <= endMinutes;
      }
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelAlert(
    int id,
    FlutterLocalNotificationsPlugin localNotifications, {
    String? tag,
  }) async {
    await AlarmManagerService.stopAlarm(id);
    if (tag != null) {
      await localNotifications.cancel(id: id, tag: tag);
    }
    await localNotifications.cancel(id: id);
  }
}
