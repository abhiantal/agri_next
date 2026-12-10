// ============================================================
// FILE: lib/notifications/core/notification_text_registry.dart
// Central registry for notification texts, emojis, colors, and TTS.
// Standardizes notification titles strictly to '{icon} {Module} · {Type}'
// ============================================================

import 'notification_types.dart';
import 'notification_tts_messages.dart';
import 'notification_content_builder.dart';

class NotificationDisplayData {
  final String emoji;
  final String colorHex;
  final String module;
  final String typeLabel;
  final String Function(String title, Map<String, dynamic> extra) displayTitle;
  final String Function(String title, String body, Map<String, dynamic> extra)
  displayBody;
  final String Function(
    String title,
    String body,
    Map<String, dynamic> extra,
    String assistantName,
  )
  spoken;

  const NotificationDisplayData({
    required this.emoji,
    required this.colorHex,
    required this.module,
    required this.typeLabel,
    required this.displayTitle,
    required this.displayBody,
    required this.spoken,
  });
}

class NotificationTextRegistry {
  NotificationTextRegistry._();

  static NotificationDisplayData _entry({
    required String emoji,
    required String colorHex,
    required String module,
    required String typeLabel,
    required String typeValue,
  }) {
    return NotificationDisplayData(
      emoji: emoji,
      colorHex: colorHex,
      module: module,
      typeLabel: typeLabel,
      displayTitle: (title, extra) => NotificationContentBuilder.formatTitle(
        typeValue: typeValue,
        itemName: title,
        extra: extra,
      ),
      displayBody: (title, body, extra) => NotificationTtsMessages.getStrings(
        typeValue: typeValue,
        title: title,
        body: body,
        extra: extra,
      ).displayBody,
      spoken: (title, body, extra, assistantName) =>
          NotificationTtsMessages.getStrings(
            typeValue: typeValue,
            title: title,
            body: body,
            extra: extra,
            assistantName: assistantName,
          ).spokenBody,
    );
  }

  static String buildAnnouncement({
    required String typeValue,
    required String title,
    String body = '',
    Map<String, dynamic> extra = const {},
    String assistantName = 'Nova',
  }) {
    final type = NotificationType.fromString(typeValue);
    final data = _registry[type];
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (data != null) {
      return data.spoken(cleanTitle, cleanBody, extra, assistantName);
    }
    return NotificationTtsMessages.getStrings(
      typeValue: typeValue,
      title: cleanTitle,
      body: cleanBody,
      extra: extra,
      assistantName: assistantName,
    ).spokenBody;
  }

  static NotificationDisplayData? getDisplayData(NotificationType type) {
    return _registry[type];
  }

  static final Map<NotificationType, NotificationDisplayData> _registry = {
    // ── Bucket List ──────────────────────────────────────────────
    NotificationType.bucketMorningReminder: _entry(
      emoji: '🔭',
      colorHex: '#3B82F6',
      module: 'Bucket List',
      typeLabel: 'Morning Reminder',
      typeValue: 'bucket_morning_reminder',
    ),
    NotificationType.bucketDeadline: _entry(
      emoji: '⏳',
      colorHex: '#F59E0B',
      module: 'Bucket List',
      typeLabel: 'Deadline Approaching',
      typeValue: 'bucket_deadline',
    ),
    NotificationType.bucketMilestone: _entry(
      emoji: '🚀',
      colorHex: '#10B981',
      module: 'Bucket List',
      typeLabel: 'Milestone',
      typeValue: 'bucket_milestone',
    ),
    NotificationType.bucketStatus: _entry(
      emoji: '🏆',
      colorHex: '#8B5CF6',
      module: 'Bucket List',
      typeLabel: 'Status Review',
      typeValue: 'bucket_status',
    ),
    NotificationType.bucketRewardTierEarned: _entry(
      emoji: '🎁',
      colorHex: '#EC4899',
      module: 'Bucket List',
      typeLabel: 'Reward Tier Earned',
      typeValue: 'bucket_reward_tier_earned',
    ),
    NotificationType.bucketCompleted: _entry(
      emoji: '🏆',
      colorHex: '#10B981',
      module: 'Bucket List',
      typeLabel: 'Goal Completed',
      typeValue: 'bucket_completed',
    ),
    NotificationType.bucketOverdueEvening: _entry(
      emoji: '⏰',
      colorHex: '#F59E0B',
      module: 'Bucket List',
      typeLabel: 'Evening Review',
      typeValue: 'bucket_overdue_evening',
    ),
    NotificationType.bucketMissedYear: _entry(
      emoji: '🗓️',
      colorHex: '#6B7280',
      module: 'Bucket List',
      typeLabel: 'Year Review',
      typeValue: 'bucket_missed_year',
    ),
    NotificationType.bucketReminder: _entry(
      emoji: '🔭',
      colorHex: '#3B82F6',
      module: 'Bucket List',
      typeLabel: 'Reminder',
      typeValue: 'bucket_reminder',
    ),

    // ── Day Tasks ────────────────────────────────────────────────
    NotificationType.dayTaskReminder: _entry(
      emoji: '🗓️',
      colorHex: '#3B82F6',
      module: 'Day Task',
      typeLabel: 'Reminder',
      typeValue: 'day_task_reminder',
    ),
    NotificationType.dayTaskStarted: _entry(
      emoji: '🚀',
      colorHex: '#10B981',
      module: 'Day Task',
      typeLabel: 'Started',
      typeValue: 'day_task_started',
    ),
    NotificationType.dayTaskFeedbackWindow: _entry(
      emoji: '📝',
      colorHex: '#8B5CF6',
      module: 'Day Task',
      typeLabel: 'Progress Check',
      typeValue: 'day_task_feedback_window',
    ),
    NotificationType.dayTaskVerificationFailed: _entry(
      emoji: '⚠️',
      colorHex: '#EF4444',
      module: 'Day Task',
      typeLabel: 'Verification Failed',
      typeValue: 'day_task_verification_failed',
    ),
    NotificationType.dayTaskOverdue: _entry(
      emoji: '⏰',
      colorHex: '#F59E0B',
      module: 'Day Task',
      typeLabel: 'Overdue',
      typeValue: 'day_task_overdue',
    ),
    NotificationType.dayTaskStatus: _entry(
      emoji: '✅',
      colorHex: '#10B981',
      module: 'Day Task',
      typeLabel: 'Status Summary',
      typeValue: 'day_task_status',
    ),

    // ── Diary ────────────────────────────────────────────────────
    NotificationType.diaryEveningReminder: _entry(
      emoji: '📔',
      colorHex: '#8B5CF6',
      module: 'Diary',
      typeLabel: 'Evening Reminder',
      typeValue: 'diary_evening_reminder',
    ),
    NotificationType.diaryStreakMilestone: _entry(
      emoji: '🔥',
      colorHex: '#F97316',
      module: 'Diary',
      typeLabel: 'Streak Milestone',
      typeValue: 'diary_streak_milestone',
    ),
    NotificationType.diaryLockedSoon: _entry(
      emoji: '⏳',
      colorHex: '#EF4444',
      module: 'Diary',
      typeLabel: 'Entry Locking Soon',
      typeValue: 'diary_locked_soon',
    ),

    // ── Long Goals ───────────────────────────────────────────────
    NotificationType.longGoalDeadline: _entry(
      emoji: '⏳',
      colorHex: '#F59E0B',
      module: 'Long Goal',
      typeLabel: 'Deadline Approaching',
      typeValue: 'long_goal_deadline',
    ),
    NotificationType.longGoalMilestone: _entry(
      emoji: '🎯',
      colorHex: '#10B981',
      module: 'Long Goal',
      typeLabel: 'Milestone',
      typeValue: 'long_goal_milestone',
    ),
    NotificationType.longGoalReminder: _entry(
      emoji: '⏰',
      colorHex: '#3B82F6',
      module: 'Long Goal',
      typeLabel: 'Reminder',
      typeValue: 'long_goal_reminder',
    ),
    NotificationType.longGoalStarted: _entry(
      emoji: '🚀',
      colorHex: '#6366F1',
      module: 'Long Goal',
      typeLabel: 'Started',
      typeValue: 'long_goal_started',
    ),
    NotificationType.longGoalFeedback: _entry(
      emoji: '📝',
      colorHex: '#8B5CF6',
      module: 'Long Goal',
      typeLabel: 'Feedback Check',
      typeValue: 'long_goal_feedback',
    ),
    NotificationType.longGoalOverdue: _entry(
      emoji: '⚠️',
      colorHex: '#EF4444',
      module: 'Long Goal',
      typeLabel: 'Overdue',
      typeValue: 'long_goal_overdue',
    ),
    NotificationType.longGoalStatus: _entry(
      emoji: '📊',
      colorHex: '#06B6D4',
      module: 'Long Goal',
      typeLabel: 'Status Summary',
      typeValue: 'long_goal_status',
    ),
    NotificationType.longGoalWeekComplete: _entry(
      emoji: '🎉',
      colorHex: '#10B981',
      module: 'Long Goal',
      typeLabel: 'Week Complete',
      typeValue: 'long_goal_week_complete',
    ),

    // ── Weekly Tasks ─────────────────────────────────────────────
    NotificationType.weeklyTaskReminder: _entry(
      emoji: '📆',
      colorHex: '#3B82F6',
      module: 'Weekly Task',
      typeLabel: 'Reminder',
      typeValue: 'weekly_task_reminder',
    ),
    NotificationType.weeklyTaskStarted: _entry(
      emoji: '🚀',
      colorHex: '#10B981',
      module: 'Weekly Task',
      typeLabel: 'Started',
      typeValue: 'weekly_task_started',
    ),
    NotificationType.weeklyTaskFeedback: _entry(
      emoji: '📝',
      colorHex: '#8B5CF6',
      module: 'Weekly Task',
      typeLabel: 'Feedback Check',
      typeValue: 'weekly_task_feedback',
    ),
    NotificationType.weeklyTaskDeadline: _entry(
      emoji: '⏳',
      colorHex: '#F59E0B',
      module: 'Weekly Task',
      typeLabel: 'Deadline Approaching',
      typeValue: 'weekly_task_deadline',
    ),
    NotificationType.weeklyTaskStatus: _entry(
      emoji: '📊',
      colorHex: '#06B6D4',
      module: 'Weekly Task',
      typeLabel: 'Status Summary',
      typeValue: 'weekly_task_status',
    ),
    NotificationType.weeklyTaskWeekComplete: _entry(
      emoji: '🎉',
      colorHex: '#10B981',
      module: 'Weekly Task',
      typeLabel: 'Week Complete',
      typeValue: 'weekly_task_week_complete',
    ),

    // ── Chat ─────────────────────────────────────────────────────
    NotificationType.chatNewMessage: _entry(
      emoji: '💬',
      colorHex: '#3B82F6',
      module: 'Chat',
      typeLabel: 'New Message',
      typeValue: 'chat_new_message',
    ),
    NotificationType.chatMessageReply: _entry(
      emoji: '↩️',
      colorHex: '#6366F1',
      module: 'Chat',
      typeLabel: 'Direct Reply',
      typeValue: 'chat_message_reply',
    ),
    NotificationType.chatMessageReaction: _entry(
      emoji: '❤️',
      colorHex: '#EC4899',
      module: 'Chat',
      typeLabel: 'Message Reaction',
      typeValue: 'chat_message_reaction',
    ),
    NotificationType.chatMention: _entry(
      emoji: '📣',
      colorHex: '#8B5CF6',
      module: 'Chat',
      typeLabel: 'Chat Mention',
      typeValue: 'chat_mention',
    ),
    NotificationType.chatInviteReceived: _entry(
      emoji: '✉️',
      colorHex: '#10B981',
      module: 'Chat',
      typeLabel: 'Invite Received',
      typeValue: 'chat_invite_received',
    ),
    NotificationType.chatMemberPromoted: _entry(
      emoji: '🛡️',
      colorHex: '#F59E0B',
      module: 'Chat',
      typeLabel: 'Admin Promotion',
      typeValue: 'chat_member_promoted',
    ),

    // ── Social ───────────────────────────────────────────────────
    NotificationType.socialNewReaction: _entry(
      emoji: '❤️',
      colorHex: '#EC4899',
      module: 'Social',
      typeLabel: 'Reaction',
      typeValue: 'social_new_reaction',
    ),
    NotificationType.socialNewComment: _entry(
      emoji: '💬',
      colorHex: '#3B82F6',
      module: 'Social',
      typeLabel: 'Comment',
      typeValue: 'social_new_comment',
    ),
    NotificationType.socialNewReply: _entry(
      emoji: '↩️',
      colorHex: '#8B5CF6',
      module: 'Social',
      typeLabel: 'Reply',
      typeValue: 'social_new_reply',
    ),
    NotificationType.socialPostMention: _entry(
      emoji: '📣',
      colorHex: '#8B5CF6',
      module: 'Social',
      typeLabel: 'Post Mention',
      typeValue: 'social_post_mention',
    ),
    NotificationType.socialPostRepost: _entry(
      emoji: '🔁',
      colorHex: '#10B981',
      module: 'Social',
      typeLabel: 'Repost',
      typeValue: 'social_post_repost',
    ),
    NotificationType.socialPostMilestone: _entry(
      emoji: '🔥',
      colorHex: '#F97316',
      module: 'Social',
      typeLabel: 'Post Milestone',
      typeValue: 'social_post_milestone',
    ),
    NotificationType.socialNewFollower: _entry(
      emoji: '👤',
      colorHex: '#10B981',
      module: 'Social',
      typeLabel: 'New Follower',
      typeValue: 'social_new_follower',
    ),
    NotificationType.socialNewUnfollower: _entry(
      emoji: '👋',
      colorHex: '#6B7280',
      module: 'Social',
      typeLabel: 'Unfollowed',
      typeValue: 'social_new_unfollower',
    ),
    NotificationType.socialFollowerNewPost: _entry(
      emoji: '📢',
      colorHex: '#3B82F6',
      module: 'Social',
      typeLabel: 'New Post',
      typeValue: 'social_follower_new_post',
    ),
    NotificationType.socialFollowSuggestion: _entry(
      emoji: '✨',
      colorHex: '#8B5CF6',
      module: 'Social',
      typeLabel: 'Suggested For You',
      typeValue: 'social_follow_suggestion',
    ),
    NotificationType.mention: _entry(
      emoji: '📣',
      colorHex: '#8B5CF6',
      module: 'Social',
      typeLabel: 'Mention',
      typeValue: 'mention',
    ),

    // ── Stories ───────────────────────────────────────────────────
    NotificationType.storyNewFromFollowing: _entry(
      emoji: '⚡',
      colorHex: '#00F2FE',
      module: 'Stories',
      typeLabel: 'New Story',
      typeValue: 'story_new_from_following',
    ),
    NotificationType.storyReaction: _entry(
      emoji: '❤️',
      colorHex: '#EF4444',
      module: 'Stories',
      typeLabel: 'Story Reaction',
      typeValue: 'story_reaction',
    ),
    NotificationType.storyViewMilestone: _entry(
      emoji: '🔥',
      colorHex: '#F97316',
      module: 'Stories',
      typeLabel: 'Story Milestone',
      typeValue: 'story_view_milestone',
    ),

    // ── System ───────────────────────────────────────────────────
    NotificationType.systemUpdate: _entry(
      emoji: '✨',
      colorHex: '#3B82F6',
      module: 'System',
      typeLabel: 'App Update',
      typeValue: 'system_update',
    ),
    NotificationType.systemAlert: _entry(
      emoji: '🚨',
      colorHex: '#EF4444',
      module: 'System',
      typeLabel: 'Security Alert',
      typeValue: 'system_alert',
    ),
    NotificationType.announcement: _entry(
      emoji: '📢',
      colorHex: '#F59E0B',
      module: 'System',
      typeLabel: 'Announcement',
      typeValue: 'announcement',
    ),
    NotificationType.maintenance: _entry(
      emoji: '🛠️',
      colorHex: '#6B7280',
      module: 'System',
      typeLabel: 'Maintenance',
      typeValue: 'maintenance',
    ),

    // ── Dashboard & Analytics ────────────────────────────────────
    NotificationType.dashboardNewReward: _entry(
      emoji: '🎁',
      colorHex: '#EC4899',
      module: 'Analytics',
      typeLabel: 'Reward Earned',
      typeValue: 'dashboard_new_reward',
    ),
    NotificationType.dashboardStreakLost: _entry(
      emoji: '💔',
      colorHex: '#EF4444',
      module: 'Analytics',
      typeLabel: 'Streak Broken',
      typeValue: 'dashboard_streak_lost',
    ),
    NotificationType.dashboardNoActivity: _entry(
      emoji: '🌅',
      colorHex: '#3B82F6',
      module: 'Analytics',
      typeLabel: 'No Activity',
      typeValue: 'dashboard_no_activity',
    ),
    NotificationType.dashboardStreakWarning: _entry(
      emoji: '🔥',
      colorHex: '#F97316',
      module: 'Analytics',
      typeLabel: 'Streak Warning',
      typeValue: 'dashboard_streak_warning',
    ),
    NotificationType.dashboardStreakStatus: _entry(
      emoji: '✅',
      colorHex: '#10B981',
      module: 'Analytics',
      typeLabel: 'Streak Status',
      typeValue: 'dashboard_streak_status',
    ),
    NotificationType.dashboardMonthlyReport: _entry(
      emoji: '📊',
      colorHex: '#10B981',
      module: 'Analytics',
      typeLabel: 'Monthly Report',
      typeValue: 'dashboard_monthly_report',
    ),

    // ── Competition ──────────────────────────────────────────────
    NotificationType.competitionNewFollower: _entry(
      emoji: '👤',
      colorHex: '#3B82F6',
      module: 'Competition',
      typeLabel: 'New Challenger',
      typeValue: 'competition_new_follower',
    ),
    NotificationType.competitionNewUnfollower: _entry(
      emoji: '👋',
      colorHex: '#6B7280',
      module: 'Competition',
      typeLabel: 'Left Circle',
      typeValue: 'competition_new_unfollower',
    ),
    NotificationType.competitionAddedAsMember: _entry(
      emoji: '⚔️',
      colorHex: '#6366F1',
      module: 'Competition',
      typeLabel: 'Added To Battle',
      typeValue: 'competition_added_as_member',
    ),
    NotificationType.competitionNoOpponents: _entry(
      emoji: '🎯',
      colorHex: '#F59E0B',
      module: 'Competition',
      typeLabel: 'No Opponents',
      typeValue: 'competition_no_opponents',
    ),
    NotificationType.competitionEmptySlots: _entry(
      emoji: '👥',
      colorHex: '#3B82F6',
      module: 'Competition',
      typeLabel: 'Open Slots',
      typeValue: 'competition_empty_slots',
    ),
    NotificationType.competitionGoingToLose: _entry(
      emoji: '⚠️',
      colorHex: '#EF4444',
      module: 'Competition',
      typeLabel: 'Rank Slipping',
      typeValue: 'competition_going_to_lose',
    ),
    NotificationType.competitionLost: _entry(
      emoji: '🛡️',
      colorHex: '#6B7280',
      module: 'Competition',
      typeLabel: 'Battle Concluded',
      typeValue: 'competition_lost',
    ),
    NotificationType.competitionWon: _entry(
      emoji: '🏆',
      colorHex: '#F59E0B',
      module: 'Competition',
      typeLabel: 'Battle Victory',
      typeValue: 'competition_won',
    ),

    // ── Leaderboard ──────────────────────────────────────────────
    NotificationType.leaderboardTop100: _entry(
      emoji: '🌟',
      colorHex: '#FFD700',
      module: 'Leaderboard',
      typeLabel: 'Top 100',
      typeValue: 'leaderboard_top_100',
    ),

    // ── Mentorship ───────────────────────────────────────────────
    NotificationType.mentorshipRequest: _entry(
      emoji: '🎓',
      colorHex: '#3B82F6',
      module: 'Mentorship',
      typeLabel: 'Request',
      typeValue: 'mentorship_request',
    ),
    NotificationType.mentorshipResponse: _entry(
      emoji: '🤝',
      colorHex: '#10B981',
      module: 'Mentorship',
      typeLabel: 'Response',
      typeValue: 'mentorship_response',
    ),
    NotificationType.mentorshipEncouragement: _entry(
      emoji: '🌟',
      colorHex: '#F59E0B',
      module: 'Mentorship',
      typeLabel: 'Encouragement',
      typeValue: 'mentorship_encouragement',
    ),
    NotificationType.menteeMilestone: _entry(
      emoji: '🚀',
      colorHex: '#8B5CF6',
      module: 'Mentorship',
      typeLabel: 'Mentee Milestone',
      typeValue: 'mentee_milestone',
    ),
    NotificationType.expiryWarning: _entry(
      emoji: '⏳',
      colorHex: '#EF4444',
      module: 'Mentorship',
      typeLabel: 'Expiring Soon',
      typeValue: 'expiry_warning',
    ),
    NotificationType.expired: _entry(
      emoji: '🏁',
      colorHex: '#6B7280',
      module: 'Mentorship',
      typeLabel: 'Concluded',
      typeValue: 'expired',
    ),

    // ── Subscription & Monetization (Meaningful Full Names) ──────────
    // A. Sachet Micro-Pass Offers
    NotificationType.subscriptionFirstTimeCrunchPassOffer: _entry(
      emoji: '⚡',
      colorHex: '#8B5CF6',
      module: 'Trial Pass',
      typeLabel: '₹9 First-Time Pass',
      typeValue: 'subscription_first_time_crunch_pass_offer',
    ),
    NotificationType.subscriptionFirstTimeSprintPassOffer: _entry(
      emoji: '🚀',
      colorHex: '#3B82F6',
      module: 'Trial Pass',
      typeLabel: '₹19 Sprint Pass',
      typeValue: 'subscription_first_time_sprint_pass_offer',
    ),
    NotificationType.subscriptionWeekendPassOffer: _entry(
      emoji: '⚡',
      colorHex: '#8B5CF6',
      module: 'Weekend Pass',
      typeLabel: '₹9 Micro-Pass',
      typeValue: 'subscription_weekend_pass_offer',
    ),
    NotificationType.subscriptionProUpgradeOffer: _entry(
      emoji: '✨',
      colorHex: '#10B981',
      module: 'Upgrade',
      typeLabel: 'Elevate To Pro',
      typeValue: 'subscription_pro_upgrade_offer',
    ),

    // B. Feature & Limit Thresholds
    NotificationType.subscriptionDayTaskLimitApproach: _entry(
      emoji: '🚀',
      colorHex: '#F59E0B',
      module: 'Upgrade',
      typeLabel: 'Day Task Limit Near',
      typeValue: 'subscription_day_task_limit_approach',
    ),
    NotificationType.subscriptionDayTaskLimitReached: _entry(
      emoji: '🚀',
      colorHex: '#EF4444',
      module: 'Upgrade',
      typeLabel: 'Day Task Limit Reached',
      typeValue: 'subscription_day_task_limit_reached',
    ),
    NotificationType.subscriptionWeeklyTaskLimitReached: _entry(
      emoji: '📅',
      colorHex: '#EF4444',
      module: 'Upgrade',
      typeLabel: 'Weekly Task Limit',
      typeValue: 'subscription_weekly_task_limit_reached',
    ),
    NotificationType.subscriptionLongGoalLimitReached: _entry(
      emoji: '🎯',
      colorHex: '#EF4444',
      module: 'Upgrade',
      typeLabel: 'Long Goal Limit',
      typeValue: 'subscription_long_goal_limit_reached',
    ),
    NotificationType.subscriptionBucketLimitReached: _entry(
      emoji: '🪣',
      colorHex: '#EF4444',
      module: 'Upgrade',
      typeLabel: 'Bucket List Limit',
      typeValue: 'subscription_bucket_limit_reached',
    ),
    NotificationType.subscriptionDiaryLimitApproach: _entry(
      emoji: '📔',
      colorHex: '#F59E0B',
      module: 'Upgrade',
      typeLabel: 'Diary Limit Near',
      typeValue: 'subscription_diary_limit_approach',
    ),
    NotificationType.subscriptionDiaryLimitReached: _entry(
      emoji: '📔',
      colorHex: '#8B5CF6',
      module: 'Upgrade',
      typeLabel: 'Unlock Diary',
      typeValue: 'subscription_diary_limit_reached',
    ),
    NotificationType.subscriptionCommunityLimitReached: _entry(
      emoji: '🌐',
      colorHex: '#3B82F6',
      module: 'Upgrade',
      typeLabel: 'Community Limit',
      typeValue: 'subscription_community_limit_reached',
    ),
    NotificationType.subscriptionGroupLimitReached: _entry(
      emoji: '👥',
      colorHex: '#3B82F6',
      module: 'Upgrade',
      typeLabel: 'Group Limit Reached',
      typeValue: 'subscription_group_limit_reached',
    ),
    NotificationType.subscriptionCompetitionLimitReached: _entry(
      emoji: '⚔️',
      colorHex: '#EF4444',
      module: 'Upgrade',
      typeLabel: 'Duel Limit Reached',
      typeValue: 'subscription_competition_limit_reached',
    ),
    NotificationType.subscriptionMentorshipLimitReached: _entry(
      emoji: '🎓',
      colorHex: '#10B981',
      module: 'Upgrade',
      typeLabel: 'Mentorship Limit',
      typeValue: 'subscription_mentorship_limit_reached',
    ),
    NotificationType.subscriptionSocialPostLimitReached: _entry(
      emoji: '📝',
      colorHex: '#F59E0B',
      module: 'Upgrade',
      typeLabel: 'Daily Post Limit',
      typeValue: 'subscription_social_post_limit_reached',
    ),

    // C. Gamified Unlocks & Nudges
    NotificationType.subscriptionStreakRewardUnlocked: _entry(
      emoji: '🔥',
      colorHex: '#10B981',
      module: 'Reward',
      typeLabel: '15-Day Pro Unlocked',
      typeValue: 'subscription_streak_reward_unlocked',
    ),
    NotificationType.subscriptionReferralRewardUnlocked: _entry(
      emoji: '🎁',
      colorHex: '#10B981',
      module: 'Reward',
      typeLabel: '30-Day Pro Unlocked',
      typeValue: 'subscription_referral_reward_unlocked',
    ),
    NotificationType.subscriptionStreakNudge: _entry(
      emoji: '🔥',
      colorHex: '#F97316',
      module: 'Streak',
      typeLabel: 'Unlock Diary',
      typeValue: 'subscription_streak_nudge',
    ),

    // D. Subscription Lifecycle
    NotificationType.subscriptionActivated: _entry(
      emoji: '🎉',
      colorHex: '#10B981',
      module: 'Subscription',
      typeLabel: 'Pro Active',
      typeValue: 'subscription_activated',
    ),
    NotificationType.subscriptionExpiryWarning: _entry(
      emoji: '⏳',
      colorHex: '#F59E0B',
      module: 'Subscription',
      typeLabel: 'Expiring Soon',
      typeValue: 'subscription_expiry_warning',
    ),
    NotificationType.subscriptionPassExpiringSoon: _entry(
      emoji: '⌛',
      colorHex: '#EF4444',
      module: 'Subscription',
      typeLabel: 'Pass Expiring',
      typeValue: 'subscription_pass_expiring_soon',
    ),
    NotificationType.subscriptionExpired: _entry(
      emoji: '🏁',
      colorHex: '#6B7280',
      module: 'Subscription',
      typeLabel: 'Plan Concluded',
      typeValue: 'subscription_expired',
    ),
    NotificationType.subscriptionPaymentFailed: _entry(
      emoji: '⚠️',
      colorHex: '#EF4444',
      module: 'Subscription',
      typeLabel: 'Payment Failed',
      typeValue: 'subscription_payment_failed',
    ),

    // E. Advertisement & Sponsored Boosts
    NotificationType.subscriptionPostBoostActivated: _entry(
      emoji: '📈',
      colorHex: '#8B5CF6',
      module: 'Boost',
      typeLabel: 'Post Boosted',
      typeValue: 'subscription_post_boost_activated',
    ),
    NotificationType.subscriptionPostBoostExpired: _entry(
      emoji: '📊',
      colorHex: '#6B7280',
      module: 'Boost',
      typeLabel: 'Boost Concluded',
      typeValue: 'subscription_post_boost_expired',
    ),

    // Legacy Aliases
    NotificationType.subscriptionFirstTimeCrunch: _entry(
      emoji: '⚡',
      colorHex: '#8B5CF6',
      module: 'Trial Pass',
      typeLabel: '₹9 First-Time Pass',
      typeValue: 'subscription_first_time_crunch',
    ),
    NotificationType.subscriptionFirstTimeSprint: _entry(
      emoji: '🚀',
      colorHex: '#3B82F6',
      module: 'Trial Pass',
      typeLabel: '₹19 Sprint Pass',
      typeValue: 'subscription_first_time_sprint',
    ),
    NotificationType.subscriptionWeekendPass: _entry(
      emoji: '⚡',
      colorHex: '#8B5CF6',
      module: 'Weekend Pass',
      typeLabel: '₹9 Micro-Pass',
      typeValue: 'subscription_weekend_pass',
    ),
    NotificationType.subscriptionProUpgrade: _entry(
      emoji: '✨',
      colorHex: '#10B981',
      module: 'Upgrade',
      typeLabel: 'Elevate To Pro',
      typeValue: 'subscription_pro_upgrade',
    ),
    NotificationType.subscriptionLimitApproach: _entry(
      emoji: '🚀',
      colorHex: '#F59E0B',
      module: 'Upgrade',
      typeLabel: 'Day Task Limit Near',
      typeValue: 'subscription_limit_approach',
    ),
    NotificationType.subscriptionLimitReached: _entry(
      emoji: '🚀',
      colorHex: '#EF4444',
      module: 'Upgrade',
      typeLabel: 'Day Task Limit Reached',
      typeValue: 'subscription_limit_reached',
    ),
    NotificationType.subscriptionExpiryWarn: _entry(
      emoji: '⏳',
      colorHex: '#F59E0B',
      module: 'Subscription',
      typeLabel: 'Expiring Soon',
      typeValue: 'subscription_expiry_warn',
    ),

    // Focus & Pomodoro
    NotificationType.pomodoro: _entry(
      emoji: '⏱️',
      colorHex: '#FF416C',
      module: 'Pomodoro',
      typeLabel: 'Session Complete',
      typeValue: 'pomodoro',
    ),

    // ── Default ──────────────────────────────────────────────────
    NotificationType.defaultType: _entry(
      emoji: '🔔',
      colorHex: '#6366F1',
      module: 'Notification',
      typeLabel: 'Update',
      typeValue: 'default_type',
    ),
  };
}
