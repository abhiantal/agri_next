// ============================================================
// FILE: lib/notifications/core/notification_types.dart
// All notification types and channel definitions
// ============================================================

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notification types enum
enum NotificationType {
  // Personal Module - Bucket List
  bucketMorningReminder('bucket_morning_reminder', 'bucket_list'),
  bucketDeadline('bucket_deadline', 'bucket_list'),
  bucketMilestone('bucket_milestone', 'bucket_list'),
  bucketStatus('bucket_status', 'bucket_list'),
  bucketRewardTierEarned('bucket_reward_tier_earned', 'bucket_list'),
  bucketCompleted('bucket_completed', 'bucket_list'),
  bucketOverdueEvening('bucket_overdue_evening', 'bucket_list'),
  bucketMissedYear('bucket_missed_year', 'bucket_list'),
  bucketReminder('bucket_reminder', 'bucket_list'),

  // Personal Module - Day Tasks
  dayTaskReminder('day_task_reminder', 'tasks'),
  dayTaskStarted('day_task_started', 'tasks'),
  dayTaskFeedbackWindow('day_task_feedback_window', 'tasks'),
  dayTaskVerificationFailed('day_task_verification_failed', 'tasks'),
  dayTaskOverdue('day_task_overdue', 'tasks'),
  dayTaskStatus('day_task_status', 'tasks'),

  // Personal Module - Diary
  diaryEveningReminder('diary_evening_reminder', 'diary'),
  diaryStreakMilestone('diary_streak_milestone', 'diary'),
  diaryLockedSoon('diary_locked_soon', 'diary'),

  // Personal Module - Long Goals
  longGoalDeadline('long_goal_deadline', 'long_goals'),
  longGoalMilestone('long_goal_milestone', 'long_goals'),
  longGoalReminder('long_goal_reminder', 'long_goals'),
  longGoalStarted('long_goal_started', 'long_goals'),
  longGoalFeedback('long_goal_feedback', 'long_goals'),
  longGoalOverdue('long_goal_overdue', 'long_goals'),
  longGoalStatus('long_goal_status', 'long_goals'),
  longGoalWeekComplete('long_goal_week_complete', 'long_goals'),

  // Personal Module - Weekly Tasks
  weeklyTaskReminder('weekly_task_reminder', 'tasks'),
  weeklyTaskStarted('weekly_task_started', 'tasks'),
  weeklyTaskFeedback('weekly_task_feedback', 'tasks'),
  weeklyTaskDeadline('weekly_task_deadline', 'tasks'),
  weeklyTaskStatus('weekly_task_status', 'tasks'),
  weeklyTaskWeekComplete('weekly_task_week_complete', 'tasks'),

  // Focus & Pomodoro
  pomodoro('pomodoro', 'tasks'),

  // Social & Chat (Meaningful Full Names)
  chatNewMessage('chat_new_message', 'chats'),
  chatMessageReply('chat_message_reply', 'chats'),
  chatMessageReaction('chat_message_reaction', 'chats'),
  chatMention('chat_mention', 'chats'),
  chatInviteReceived('chat_invite_received', 'chats'),
  chatMemberPromoted('chat_member_promoted', 'chats'),

  socialNewReaction('social_new_reaction', 'likes'),
  socialNewComment('social_new_comment', 'comments'),
  socialNewReply('social_new_reply', 'comments'),
  socialPostMention('social_post_mention', 'mentions'),
  socialPostRepost('social_post_repost', 'social'),
  socialPostMilestone('social_post_milestone', 'social'),
  socialNewFollower('social_new_follower', 'follows'),
  socialNewUnfollower('social_new_unfollower', 'follows'),
  socialFollowerNewPost('social_follower_new_post', 'social'),
  socialFollowSuggestion('social_follow_suggestion', 'follows'),
  mention('mention', 'mentions'),

  // 24-Hour Social Stories
  storyNewFromFollowing('story_new_from_following', 'stories'),
  storyReaction('story_reaction', 'stories'),
  storyViewMilestone('story_view_milestone', 'stories'),

  // System
  systemUpdate('system_update', 'system'),
  systemAlert('system_alert', 'system'),
  announcement('announcement', 'system'),
  maintenance('maintenance', 'system'),

  // Dashboard & Analytics
  dashboardNewReward('dashboard_new_reward', 'analytics'),
  dashboardStreakLost('dashboard_streak_lost', 'analytics'),
  dashboardNoActivity('dashboard_no_activity', 'analytics'),
  dashboardStreakWarning('dashboard_streak_warning', 'analytics'),
  dashboardStreakStatus('dashboard_streak_status', 'analytics'),
  dashboardMonthlyReport('dashboard_monthly_report', 'analytics'),

  // Competition
  competitionNewFollower('competition_new_follower', 'competition'),
  competitionNewUnfollower('competition_new_unfollower', 'competition'),
  competitionAddedAsMember('competition_added_as_member', 'competition'),
  competitionNoOpponents('competition_no_opponents', 'competition'),
  competitionEmptySlots('competition_empty_slots', 'competition'),
  competitionGoingToLose('competition_going_to_lose', 'competition'),
  competitionLost('competition_lost', 'competition'),
  competitionWon('competition_won', 'competition'),

  // Leaderboard
  leaderboardTop100('leaderboard_top_100', 'competition'),

  // Mentorship
  mentorshipRequest('mentorship_request', 'mentoring'),
  mentorshipResponse('mentorship_response', 'mentoring'),
  mentorshipEncouragement('mentorship_encouragement', 'mentoring'),
  menteeMilestone('mentee_milestone', 'mentoring'),
  expiryWarning('expiry_warning', 'mentoring'),
  expired('expired', 'mentoring'),

  // Subscription & Monetization (Meaningful Full Names)
  // A. Sachet Micro-Pass Offers
  subscriptionFirstTimeCrunchPassOffer(
    'subscription_first_time_crunch_pass_offer',
    'system',
  ),
  subscriptionFirstTimeSprintPassOffer(
    'subscription_first_time_sprint_pass_offer',
    'system',
  ),
  subscriptionWeekendPassOffer('subscription_weekend_pass_offer', 'system'),
  subscriptionProUpgradeOffer('subscription_pro_upgrade_offer', 'system'),

  // B. Feature & Limit Thresholds
  subscriptionDayTaskLimitApproach(
    'subscription_day_task_limit_approach',
    'system',
  ),
  subscriptionDayTaskLimitReached(
    'subscription_day_task_limit_reached',
    'system',
  ),
  subscriptionWeeklyTaskLimitReached(
    'subscription_weekly_task_limit_reached',
    'system',
  ),
  subscriptionLongGoalLimitReached(
    'subscription_long_goal_limit_reached',
    'system',
  ),
  subscriptionBucketLimitReached('subscription_bucket_limit_reached', 'system'),
  subscriptionDiaryLimitApproach('subscription_diary_limit_approach', 'system'),
  subscriptionDiaryLimitReached('subscription_diary_limit_reached', 'system'),
  subscriptionCommunityLimitReached(
    'subscription_community_limit_reached',
    'system',
  ),
  subscriptionGroupLimitReached('subscription_group_limit_reached', 'system'),
  subscriptionCompetitionLimitReached(
    'subscription_competition_limit_reached',
    'system',
  ),
  subscriptionMentorshipLimitReached(
    'subscription_mentorship_limit_reached',
    'system',
  ),
  subscriptionSocialPostLimitReached(
    'subscription_social_post_limit_reached',
    'system',
  ),

  // C. Gamified Unlocks & Nudges
  subscriptionStreakRewardUnlocked(
    'subscription_streak_reward_unlocked',
    'analytics',
  ),
  subscriptionReferralRewardUnlocked(
    'subscription_referral_reward_unlocked',
    'analytics',
  ),
  subscriptionStreakNudge('subscription_streak_nudge', 'analytics'),

  // D. Subscription Lifecycle
  subscriptionActivated('subscription_activated', 'system'),
  subscriptionExpiryWarning('subscription_expiry_warning', 'system'),
  subscriptionPassExpiringSoon('subscription_pass_expiring_soon', 'system'),
  subscriptionExpired('subscription_expired', 'system'),
  subscriptionPaymentFailed('subscription_payment_failed', 'system'),

  // E. Advertisement & Sponsored Boosts
  subscriptionPostBoostActivated('subscription_post_boost_activated', 'social'),
  subscriptionPostBoostExpired('subscription_post_boost_expired', 'social'),

  // Backward-compatibility aliases for legacy notification values
  subscriptionFirstTimeCrunch('subscription_first_time_crunch', 'system'),
  subscriptionFirstTimeSprint('subscription_first_time_sprint', 'system'),
  subscriptionWeekendPass('subscription_weekend_pass', 'system'),
  subscriptionProUpgrade('subscription_pro_upgrade', 'system'),
  subscriptionLimitApproach('subscription_limit_approach', 'system'),
  subscriptionLimitReached('subscription_limit_reached', 'system'),
  subscriptionExpiryWarn('subscription_expiry_warn', 'system'),

  // Default
  defaultType('default', 'default');

  final String value;
  final String channelId;

  const NotificationType(this.value, this.channelId);

  static NotificationType fromString(String value) {
    if (value == 'leaderboard_top100') {
      return NotificationType.leaderboardTop100;
    }
    // Backward compatibility aliases
    if (value == 'subscription_limit_approach') {
      return NotificationType.subscriptionDayTaskLimitApproach;
    }
    if (value == 'subscription_limit_reached') {
      return NotificationType.subscriptionDayTaskLimitReached;
    }
    if (value == 'subscription_first_time_crunch') {
      return NotificationType.subscriptionFirstTimeCrunchPassOffer;
    }
    if (value == 'subscription_first_time_sprint') {
      return NotificationType.subscriptionFirstTimeSprintPassOffer;
    }
    if (value == 'subscription_weekend_pass') {
      return NotificationType.subscriptionWeekendPassOffer;
    }
    if (value == 'subscription_pro_upgrade') {
      return NotificationType.subscriptionProUpgradeOffer;
    }
    if (value == 'subscription_expiry_warn') {
      return NotificationType.subscriptionExpiryWarning;
    }
    if (value == 'mention') {
      return NotificationType.socialPostMention;
    }
    return NotificationType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => NotificationType.defaultType,
    );
  }
}

/// Notification channel definitions
class NotificationChannels {
  static final List<AndroidNotificationChannel> channels = [
    const AndroidNotificationChannel(
      'calls',
      'Voice & Video Calls',
      description: 'Incoming voice and video call notifications',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      showBadge: false,
    ),
    const AndroidNotificationChannel(
      'default',
      'Default Notifications',
      description: 'General app notifications',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'tasks',
      'Task Reminders',
      description: 'Task deadlines and reminders',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'long_goals',
      'Long Goals',
      description: 'Long-term goal reminders, milestones, and progress updates',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'bucket_list',
      'Bucket List',
      description: 'Bucket list items, milestones, and completion reminders',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'diary',
      'Diary',
      description: 'Daily diary reminders and prompts',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'chats',
      'Messages',
      description: 'New chat messages',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'likes',
      'Likes',
      description: 'Someone liked your content',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'comments',
      'Comments',
      description: 'Comments and replies',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'follows',
      'Follows',
      description: 'New followers',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'mentions',
      'Mentions',
      description: 'Someone mentioned you',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'stories',
      'Stories',
      description: '24-hour action story updates, cheers, and milestones',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'analytics',
      'Analytics',
      description: 'Weekly reports and productivity insights',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'competition',
      'Competition',
      description: 'Challenges, leaderboards and tournaments',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'mentoring',
      'Mentoring',
      description: 'Connect with mentors and track shared progress',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
    AndroidNotificationChannel(
      'system',
      'System Notifications',
      description: 'App updates and announcements',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    ),
  ];

  static String getChannelName(String channelId) {
    return channels
        .firstWhere((c) => c.id == channelId, orElse: () => channels.first)
        .name;
  }

  static String getChannelDescription(String channelId) {
    return channels
            .firstWhere((c) => c.id == channelId, orElse: () => channels.first)
            .description ??
        '';
  }
}

/// Notification data models
class NotificationData {
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final String? userId;
  final String? targetId;
  final String? channelId;

  NotificationData({
    required this.type,
    required this.title,
    required this.body,
    this.data = const {},
    this.userId,
    this.targetId,
    this.channelId,
  });

  factory NotificationData.fromRemoteMessage(Map<String, dynamic> data) {
    return NotificationData(
      type: data['type'] ?? 'default',
      title: data['title'] ?? '',
      body: data['body'] ?? '',
      data: Map<String, dynamic>.from(data),
      userId: (data['userId'] ?? data['user_id'])?.toString(),
      targetId:
          (data['targetId'] ??
                  data['target_id'] ??
                  data['taskId'] ??
                  data['task_id'] ??
                  data['goalId'] ??
                  data['goal_id'] ??
                  data['bucketId'] ??
                  data['bucket_id'] ??
                  data['diaryId'] ??
                  data['diary_id'])
              ?.toString(),
      channelId: (data['channelId'] ?? data['channel_id'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'title': title,
    'body': body,
    'data': data,
    'userId': userId,
    'targetId': targetId,
    'channelId': channelId,
  };

  NotificationType get notificationType => NotificationType.fromString(type);
}

extension NotificationTypeCategory on NotificationType {
  String get categoryLabel {
    switch (this) {
      case NotificationType.bucketMorningReminder:
      case NotificationType.bucketDeadline:
      case NotificationType.bucketMilestone:
      case NotificationType.bucketStatus:
      case NotificationType.bucketRewardTierEarned:
      case NotificationType.bucketCompleted:
      case NotificationType.bucketOverdueEvening:
      case NotificationType.bucketMissedYear:
      case NotificationType.bucketReminder:
        return 'Bucket List';

      case NotificationType.dayTaskReminder:
      case NotificationType.dayTaskStarted:
      case NotificationType.dayTaskFeedbackWindow:
      case NotificationType.dayTaskVerificationFailed:
      case NotificationType.dayTaskOverdue:
      case NotificationType.dayTaskStatus:
        return 'Day Task';

      case NotificationType.weeklyTaskReminder:
      case NotificationType.weeklyTaskStarted:
      case NotificationType.weeklyTaskFeedback:
      case NotificationType.weeklyTaskDeadline:
      case NotificationType.weeklyTaskStatus:
      case NotificationType.weeklyTaskWeekComplete:
        return 'Weekly Task';

      case NotificationType.pomodoro:
        return 'Pomodoro Focus';

      case NotificationType.longGoalDeadline:
      case NotificationType.longGoalMilestone:
      case NotificationType.longGoalReminder:
      case NotificationType.longGoalStarted:
      case NotificationType.longGoalFeedback:
      case NotificationType.longGoalOverdue:
      case NotificationType.longGoalStatus:
      case NotificationType.longGoalWeekComplete:
        return 'Long Goal';

      case NotificationType.diaryEveningReminder:
      case NotificationType.diaryStreakMilestone:
      case NotificationType.diaryLockedSoon:
        return 'Diary';

      case NotificationType.chatNewMessage:
      case NotificationType.chatMessageReply:
      case NotificationType.chatMessageReaction:
      case NotificationType.chatMention:
      case NotificationType.chatInviteReceived:
      case NotificationType.chatMemberPromoted:
        return 'Chat';

      case NotificationType.socialNewReaction:
      case NotificationType.socialNewComment:
      case NotificationType.socialNewReply:
      case NotificationType.socialPostMention:
      case NotificationType.socialPostRepost:
      case NotificationType.socialPostMilestone:
      case NotificationType.socialNewFollower:
      case NotificationType.socialNewUnfollower:
      case NotificationType.socialFollowerNewPost:
      case NotificationType.socialFollowSuggestion:
      case NotificationType.mention:
        return 'Social';

      case NotificationType.storyNewFromFollowing:
      case NotificationType.storyReaction:
      case NotificationType.storyViewMilestone:
        return 'Stories';

      case NotificationType.systemUpdate:
      case NotificationType.systemAlert:
      case NotificationType.announcement:
      case NotificationType.maintenance:
        return 'System';

      case NotificationType.dashboardNewReward:
      case NotificationType.dashboardStreakLost:
      case NotificationType.dashboardNoActivity:
      case NotificationType.dashboardStreakWarning:
      case NotificationType.dashboardStreakStatus:
      case NotificationType.dashboardMonthlyReport:
        return 'Analytics';

      case NotificationType.competitionNewFollower:
      case NotificationType.competitionNewUnfollower:
      case NotificationType.competitionAddedAsMember:
      case NotificationType.competitionNoOpponents:
      case NotificationType.competitionEmptySlots:
      case NotificationType.competitionGoingToLose:
      case NotificationType.competitionLost:
      case NotificationType.competitionWon:
        return 'Competition';

      case NotificationType.leaderboardTop100:
        return 'Leaderboard';

      case NotificationType.mentorshipRequest:
      case NotificationType.mentorshipResponse:
      case NotificationType.mentorshipEncouragement:
      case NotificationType.menteeMilestone:
      case NotificationType.expiryWarning:
      case NotificationType.expired:
        return 'Mentorship';

      case NotificationType.subscriptionFirstTimeCrunchPassOffer:
      case NotificationType.subscriptionFirstTimeCrunch:
      case NotificationType.subscriptionWeekendPassOffer:
      case NotificationType.subscriptionWeekendPass:
        return 'Weekend Pass';
      case NotificationType.subscriptionFirstTimeSprintPassOffer:
      case NotificationType.subscriptionFirstTimeSprint:
        return 'Trial Pass';
      case NotificationType.subscriptionProUpgradeOffer:
      case NotificationType.subscriptionProUpgrade:
      case NotificationType.subscriptionDayTaskLimitApproach:
      case NotificationType.subscriptionLimitApproach:
      case NotificationType.subscriptionDayTaskLimitReached:
      case NotificationType.subscriptionLimitReached:
      case NotificationType.subscriptionWeeklyTaskLimitReached:
      case NotificationType.subscriptionLongGoalLimitReached:
      case NotificationType.subscriptionBucketLimitReached:
      case NotificationType.subscriptionDiaryLimitApproach:
      case NotificationType.subscriptionDiaryLimitReached:
      case NotificationType.subscriptionCommunityLimitReached:
      case NotificationType.subscriptionGroupLimitReached:
      case NotificationType.subscriptionCompetitionLimitReached:
      case NotificationType.subscriptionMentorshipLimitReached:
      case NotificationType.subscriptionSocialPostLimitReached:
        return 'Upgrade';
      case NotificationType.subscriptionStreakNudge:
        return 'Streak';
      case NotificationType.subscriptionStreakRewardUnlocked:
      case NotificationType.subscriptionReferralRewardUnlocked:
        return 'Reward';
      case NotificationType.subscriptionActivated:
      case NotificationType.subscriptionExpiryWarning:
      case NotificationType.subscriptionExpiryWarn:
      case NotificationType.subscriptionPassExpiringSoon:
      case NotificationType.subscriptionExpired:
      case NotificationType.subscriptionPaymentFailed:
        return 'Subscription';
      case NotificationType.subscriptionPostBoostActivated:
      case NotificationType.subscriptionPostBoostExpired:
        return 'Boost';

      case NotificationType.defaultType:
        return 'System';
    }
  }
}
