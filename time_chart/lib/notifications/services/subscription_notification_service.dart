// lib/notifications/services/subscription_notification_service.dart
// Offline Subscription & Monetization Notification Service
// Implements offline checking for task limits, diary limits, streak nudges, and subscription expiry.

import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:powersync/powersync.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/presentation/repository/notification_repository.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class SubscriptionNotificationService {
  static final SubscriptionNotificationService _instance =
      SubscriptionNotificationService._internal();

  factory SubscriptionNotificationService() => _instance;

  SubscriptionNotificationService._internal();

  Future<PowerSyncDatabase?> _readyDb() async {
    final ps = PowerSyncService();
    if (!ps.isReady) {
      await ps.waitForReady();
    }
    return ps.isReady ? ps.db : null;
  }

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'system';
  static const String _channelName = 'System & Subscription';
  static const String _channelDescription =
      'Notifications for plan limits, streak upgrades, and subscription renewals.';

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
        tag: tag,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  /// Checks day task creation limits for Free users (8th/9th warning, 10th limit reached)
  Future<void> checkDayTaskLimitsOffline(String userId) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'pro' ||
          tier == 'ultimate' ||
          tier == 'creator_vip' ||
          tier == 'vip') {
        return;
      }

      final now = DateTime.now();
      final sevenDaysAgo = now
          .subtract(const Duration(days: 7))
          .toIso8601String();

      final countRow = await (await _readyDb())?.getOptional(
        'SELECT COUNT(*) as count FROM day_tasks WHERE user_id = ? AND created_at >= ?',
        [userId, sevenDaysAgo],
      );

      final int taskCount = countRow != null
          ? (countRow['count'] as int? ?? 0)
          : 0;
      logI(
        '📊 Offline subscription day task check: $taskCount tasks in last 7 days',
      );

      if (taskCount == 8 || taskCount == 9) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_day_task_limit_approach',
          itemName: 'Day Task Limit',
          extra: {'used_count': taskCount, 'total_limit': 10},
          subId: 101,
        );
      } else if (taskCount >= 10) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_day_task_limit_reached',
          itemName: 'Day Task Limit',
          extra: {'used_count': taskCount, 'total_limit': 10},
          subId: 102,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline day task limits',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Backward-compatible alias for day task limit check
  Future<void> checkTaskLimitsOffline(String userId) =>
      checkDayTaskLimitsOffline(userId);

  /// Checks monthly diary limits for Free users (12-14 warning, 15 limit reached)
  /// Matches Subscription_And_Monetization.md Line 31 (Free tier: 15 entries / month)
  Future<void> checkDiaryLimitsOffline(String userId) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'pro' ||
          tier == 'ultimate' ||
          tier == 'creator_vip' ||
          tier == 'vip') {
        return;
      }

      final now = DateTime.now();
      final monthStart =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-01';

      final countRow = await (await _readyDb())?.getOptional(
        'SELECT COUNT(*) as count FROM diary_entries WHERE user_id = ? AND entry_date >= ?',
        [userId, monthStart],
      );

      final int diaryCount = countRow != null
          ? (countRow['count'] as int? ?? 0)
          : 0;
      logI(
        '📔 Offline subscription diary check: $diaryCount entries this month (Limit: 15)',
      );

      if (diaryCount >= 12 && diaryCount < 15) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_diary_limit_approach',
          itemName: 'Diary Limit',
          extra: {'used_count': diaryCount, 'total_limit': 15},
          subId: 201,
        );
      } else if (diaryCount >= 15) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_diary_limit_reached',
          itemName: 'Diary Limit',
          extra: {'used_count': 15, 'total_limit': 15},
          subId: 202,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline diary limits',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks weekly task limits for Free users (Free: 1 active, Pro: 3 active)
  Future<void> checkWeeklyTaskLimitsOffline(
    String userId, [
    int? activeCount,
  ]) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'ultimate' || tier == 'creator_vip' || tier == 'vip') return;

      int count = activeCount ?? 0;
      if (activeCount == null) {
        final countRow = await (await _readyDb())?.getOptional(
          "SELECT COUNT(*) as count FROM weekly_tasks WHERE user_id = ? AND COALESCE(json_extract(indicators, '\$.status'), '') NOT IN ('completed', 'cancelled', 'missed', 'failed')",
          [userId],
        );
        count = countRow != null ? (countRow['count'] as int? ?? 0) : 0;
      }

      final int maxLimit = tier == 'pro' ? 3 : 1;
      if (count >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_weekly_task_limit_reached',
          itemName: 'Weekly Task Limit',
          extra: {
            'used_count': count,
            'total_limit': maxLimit,
            'suggested_plan': tier == 'pro' ? 'ultimate' : 'pro',
          },
          subId: 203,
        );
      }
    } catch (e, stack) {
      logE('❌ Error checking weekly task limits', error: e, stackTrace: stack);
    }
  }

  /// Checks long goal limits for Free users (Free: 1 active, Pro: 2 active)
  Future<void> checkLongGoalLimitsOffline(
    String userId, [
    int? activeCount,
  ]) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'ultimate' || tier == 'creator_vip' || tier == 'vip') return;

      int count = activeCount ?? 0;
      if (activeCount == null) {
        final countRow = await (await _readyDb())?.getOptional(
          "SELECT COUNT(*) as count FROM long_goals WHERE user_id = ? AND json_extract(indicators, '\$.status') != 'completed'",
          [userId],
        );
        count = countRow != null ? (countRow['count'] as int? ?? 0) : 0;
      }

      final int maxLimit = tier == 'pro' ? 2 : 1;
      if (count >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_long_goal_limit_reached',
          itemName: 'Long Goal Limit',
          extra: {
            'used_count': count,
            'total_limit': maxLimit,
            'suggested_plan': tier == 'pro' ? 'ultimate' : 'pro',
          },
          subId: 204,
        );
      }
    } catch (e, stack) {
      logE('❌ Error checking long goal limits', error: e, stackTrace: stack);
    }
  }

  /// Checks bucket list limits for Free users (Free: 1 active, Pro: 3 active)
  Future<void> checkBucketLimitsOffline(
    String userId, [
    int? activeCount,
  ]) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'ultimate' || tier == 'creator_vip' || tier == 'vip') return;

      int count = activeCount ?? 0;
      if (activeCount == null) {
        final countRow = await (await _readyDb())?.getOptional(
          "SELECT COUNT(*) as count FROM bucket_models WHERE user_id = ? AND COALESCE(json_extract(metadata, '\$.status'), '') != 'completed' AND json_extract(timeline, '\$.complete_date') IS NULL",
          [userId],
        );
        count = countRow != null ? (countRow['count'] as int? ?? 0) : 0;
      }

      final int maxLimit = tier == 'pro' ? 3 : 1;
      if (count >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_bucket_limit_reached',
          itemName: 'Bucket List Limit',
          extra: {
            'used_count': count,
            'total_limit': maxLimit,
            'suggested_plan': tier == 'pro' ? 'ultimate' : 'pro',
          },
          subId: 207,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline bucket limits',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks social post limits (Free: 2/day, Pro: 5/day)
  Future<void> checkSocialPostLimitsOffline(
    String userId, [
    int? countToday,
  ]) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'ultimate' || tier == 'creator_vip' || tier == 'vip') return;

      int count = countToday ?? 0;
      if (countToday == null) {
        final now = DateTime.now();
        final dayStart = DateTime(
          now.year,
          now.month,
          now.day,
        ).toIso8601String();
        final countRow = await (await _readyDb())?.getOptional(
          "SELECT COUNT(*) as count FROM posts WHERE user_id = ? AND created_at >= ?",
          [userId, dayStart],
        );
        count = countRow != null ? (countRow['count'] as int? ?? 0) : 0;
      }

      final int maxLimit = tier == 'pro' ? 5 : 2;
      if (count >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_social_post_limit_reached',
          itemName: 'Daily Post Limit',
          extra: {
            'used_count': count,
            'total_limit': maxLimit,
            'suggested_plan': tier == 'pro' ? 'ultimate' : 'pro',
          },
          subId: 208,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline social post limits',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks active competition limits (Free: 1, Pro: 3, Ultimate: 5)
  Future<void> checkCompetitionLimitsOffline(
    String userId, [
    int? countActive,
  ]) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'creator_vip' || tier == 'vip') return;

      int count = countActive ?? 0;
      if (countActive == null) {
        final countRow = await (await _readyDb())?.getOptional(
          "SELECT COUNT(*) as count FROM battle_challenges WHERE (user_id = ? OR member1_id = ? OR member2_id = ?) AND status NOT IN ('completed', 'cancelled')",
          [userId, userId, userId],
        );
        count = countRow != null ? (countRow['count'] as int? ?? 0) : 0;
      }

      final int maxLimit = tier == 'ultimate' ? 5 : (tier == 'pro' ? 3 : 1);
      if (count >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_competition_limit_reached',
          itemName: 'Challenge Limit Reached',
          extra: {
            'active_count': count,
            'limit': maxLimit,
            'suggested_plan': tier == 'pro' ? 'ultimate' : 'pro',
          },
          subId: 209,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline competition limits',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks active mentorship connection limits (Free: 2, Pro: 5, Ultimate: 10)
  Future<void> checkMentorshipLimitsOffline(
    String userId, [
    int? countActive,
  ]) async {
    try {
      final tier = await _getUserTierOffline(userId);
      if (tier == 'creator_vip' || tier == 'vip') return;

      int count = countActive ?? 0;
      if (countActive == null) {
        final countRow = await (await _readyDb())?.getOptional(
          "SELECT COUNT(*) as count FROM mentorship_connections WHERE (owner_id = ? OR mentor_id = ?) AND access_status IN ('active', 'pending')",
          [userId, userId],
        );
        count = countRow != null ? (countRow['count'] as int? ?? 0) : 0;
      }

      final int maxLimit = tier == 'ultimate' ? 10 : (tier == 'pro' ? 5 : 2);
      if (count >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_mentorship_limit_reached',
          itemName: 'Mentorship Limit',
          extra: {
            'connection_count': count,
            'limit': maxLimit,
            'suggested_plan': tier == 'ultimate'
                ? 'creator_vip'
                : (tier == 'pro' ? 'ultimate' : 'pro'),
          },
          subId: 210,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline mentorship limits',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks group chat creation limits (Free: 2, Pro: 5, Ultimate: 15)
  Future<void> checkGroupLimitOffline({
    required String userId,
    required int currentCount,
    required int maxLimit,
    String suggestedPlan = 'pro',
  }) async {
    try {
      if (currentCount >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_group_limit_reached',
          itemName: 'Group Limit',
          extra: {
            'created_groups': currentCount,
            'limit': maxLimit,
            'suggested_plan': suggestedPlan,
          },
          subId: 205,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking group limits offline',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks community creation limits (Free: 0, Pro: 1, Ultimate: 2, VIP: 3)
  Future<void> checkCommunityLimitOffline({
    required String userId,
    required int currentCount,
    required int maxLimit,
    String suggestedPlan = 'pro',
  }) async {
    try {
      if (currentCount >= maxLimit) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_community_limit_reached',
          itemName: 'Community Limit',
          extra: {
            'created_communities': currentCount,
            'limit': maxLimit,
            'suggested_plan': suggestedPlan,
          },
          subId: 206,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking community limits offline',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<String> _getUserTierOffline(String userId) async {
    try {
      final row = await (await _readyDb())?.getOptional(
        'SELECT subscription_tier FROM user_profiles WHERE user_id = ?',
        [userId],
      );
      if (row != null && row['subscription_tier'] != null) {
        return row['subscription_tier'].toString().toLowerCase();
      }
    } catch (_) {}
    return 'free';
  }

  /// Checks streak milestones to offer Pro Personal Diary upgrade (e.g. 3-day streak)
  Future<void> checkStreakNudgeOffline(String userId, [int? streakDays]) async {
    try {
      int days = streakDays ?? 0;
      if (streakDays == null) {
        final db = await _readyDb();
        final row = await db?.getOptional(
          'SELECT streaks FROM performance_analytics WHERE user_id = ?',
          [userId],
        );
        if (row != null && row['streaks'] != null) {
          try {
            final parsed = jsonDecode(row['streaks'].toString());
            days = (parsed['current']?['days'] as int?) ?? 0;
          } catch (_) {}
        }
      }

      if (days == 3) {
        logI('🔥 Triggering offline 3-day streak nudge for user: $userId');
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_streak_nudge',
          itemName: '3-Day Streak',
          extra: {'streak_days': days},
          subId: 301,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error triggering offline streak nudge',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Triggers 7-day verified streak reward unlock (15 Days Pro for ₹0)
  Future<void> notifyStreakRewardUnlocked(String userId) async {
    try {
      await _showNotification(
        userId: userId,
        typeValue: 'subscription_streak_reward_unlocked',
        itemName: '15-Day Pro Reward',
        extra: {'reward_days': 15, 'tier': 'pro'},
        subId: 302,
      );
    } catch (e, stack) {
      logE(
        '❌ Error notifying streak reward unlock',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Triggers 3-friend referral reward unlock (30 Days Pro for ₹0)
  Future<void> notifyReferralRewardUnlocked(String userId) async {
    try {
      await _showNotification(
        userId: userId,
        typeValue: 'subscription_referral_reward_unlocked',
        itemName: '30-Day Pro Reward',
        extra: {'reward_days': 30, 'tier': 'pro'},
        subId: 303,
      );
    } catch (e, stack) {
      logE(
        '❌ Error notifying referral reward unlock',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Checks subscription expiry date (warn 3 days before, 2h before pass, notify expired)
  Future<void> checkSubscriptionExpiryOffline(
    String userId, [
    DateTime? expiryDate,
    String? tier,
  ]) async {
    try {
      DateTime? exp = expiryDate;
      String currentTier = tier ?? 'free';
      if (exp == null) {
        final db = await _readyDb();
        final row = await db?.getOptional(
          'SELECT subscription_tier, subscription_expires_at FROM user_profiles WHERE user_id = ?',
          [userId],
        );
        if (row != null) {
          currentTier = (row['subscription_tier'] ?? 'free').toString();
          final expStr = row['subscription_expires_at']?.toString();
          if (expStr != null && expStr.isNotEmpty) {
            exp = DateTime.tryParse(expStr);
          }
        }
      }

      if (exp == null || currentTier == 'free') return;
      final now = DateTime.now();
      final differenceDays = exp.difference(now).inDays;
      final differenceHours = exp.difference(now).inHours;

      if (differenceDays == 3) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_expiry_warning',
          itemName: 'Subscription',
          extra: {'tier': currentTier},
          subId: 401,
        );
      } else if (differenceHours > 0 && differenceHours <= 2) {
        // 2-hour pre-expiry warning for passes
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_pass_expiring_soon',
          itemName: 'Pro Pass',
          extra: {
            'tier': currentTier,
            'pass_name': currentTier == 'pro' ? 'Pro Pass' : 'Crunch Pass',
          },
          subId: 403,
        );
      } else if (now.isAfter(exp)) {
        await _showNotification(
          userId: userId,
          typeValue: 'subscription_expired',
          itemName: 'Subscription',
          extra: {'tier': currentTier},
          subId: 402,
        );
      }
    } catch (e, stack) {
      logE(
        '❌ Error checking offline subscription expiry',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<bool> _hasRecentNotification(
    String userId,
    String typeValue, {
    Duration cooldown = const Duration(hours: 12),
  }) async {
    try {
      final db = await _readyDb();
      final rows = await db?.getAll(
        'SELECT created_at FROM notifications WHERE user_id = ? AND (type = ? OR notification_info LIKE ?) ORDER BY created_at DESC LIMIT 1',
        [userId, typeValue, '%"type":"$typeValue"%'],
      );
      if (rows != null && rows.isNotEmpty) {
        final rawDate = rows.first['created_at']?.toString();
        if (rawDate != null) {
          final dt = DateTime.tryParse(rawDate);
          if (dt != null &&
              DateTime.now().toUtc().difference(dt.toUtc()).abs() < cooldown) {
            logI(
              'ℹ️ Subscription notification $typeValue suppressed (sent recently at $dt)',
            );
            return true;
          }
        }
      }
    } catch (_) {}
    return false;
  }

  Future<void> _showNotification({
    required String userId,
    required String typeValue,
    required String itemName,
    required Map<String, dynamic> extra,
    required int subId,
  }) async {
    if (!SettingsProvider().isInitialized) {
      try {
        await SettingsProvider().initialize();
      } catch (e) {
        logW('⚠️ SettingsProvider init skipped: $e');
      }
    }
    final allowed = await SettingsProvider().shouldSendNotification(
      'system',
      type: typeValue,
    );
    if (!allowed) {
      return;
    }

    // Suppress if an alert of this type was already delivered in the cooldown window
    if (await _hasRecentNotification(userId, typeValue)) {
      return;
    }

    final copy = NotificationContentBuilder.build(
      typeValue: typeValue,
      itemName: itemName,
      extra: extra,
    );

    final int notifId = (userId.hashCode ^ subId ^ 8888) & 0x7FFFFFFF;
    final payloadMap = {
      'type': typeValue,
      'userId': userId,
      'targetId': userId,
      'screen': 'allPlansScreen',
      ...extra,
    };

    await _localNotifications.show(
      id: notifId,
      title: copy.title,
      body: copy.body,
      notificationDetails: _getNotificationDetails(tag: typeValue),
      payload: jsonEncode(payloadMap),
    );

    // Save to local inbox
    NotificationRepository()
        .saveToInbox(
          userId: userId,
          type: typeValue,
          title: copy.title,
          body: copy.body,
          data: payloadMap,
        )
        .catchError((e) {
          logW('⚠️ Failed to save subscription notification to inbox: $e');
        });

    logI('✅ Offline subscription alert delivered: $typeValue');
  }
}
