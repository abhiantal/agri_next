// ============================================================
// FILE: lib/subscription/services/entitlement_guard.dart
// PURPOSE: Centralized, universal feature-gate manager that guards
//          access to all features in Subscription_And_Monetization.md
//          and displays contextual paywalls or the 3D Plan Carousel.
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../features/chats/providers/chat_provider.dart';
import '../../features/analytics/mentoring/models/mentorship_model.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../models/subscription_models.dart';
import '../bottom_sheets/paywall_bottom_sheet.dart';
import '../screens/subscription_plan_screen.dart';
import '../../media_utility/media_asset_model.dart';
import '../../widgets/app_snackbar.dart';
import '../../notifications/services/subscription_notification_service.dart';

class EntitlementGuard {
  // ============================================================
  // CONTEXT HELPER
  // ============================================================

  /// Automatically resolves UserEntitlements from ProfileProvider
  static UserEntitlements getEntitlements(BuildContext context) {
    try {
      final profileProv = context.read<ProfileProvider>();
      final profile = profileProv.currentProfile ?? profileProv.myProfile;
      return UserEntitlements.fromProfile(
        tierString: profile?.subscriptionTier,
        expiresAt: profile?.subscriptionExpiresAt,
      );
    } catch (_) {
      return const UserEntitlements(tier: SubscriptionTier.free);
    }
  }

  /// Opens the interactive 3D Plan Carousel dialog from any screen
  static Future<String?> showPlanUpgrade(
    BuildContext context, {
    String? currentTier,
    ValueChanged<String>? onPlanSelected,
  }) {
    final tier = currentTier ?? getEntitlements(context).tier.dbValue;
    return Plan3dCardCarouselDialog.show(
      context,
      currentTier: tier,
      onPlanSelected: onPlanSelected,
    );
  }

  // ============================================================
  // 1. DAY TASKS (Free: 10/wk, Pro+: Unlimited)
  // ============================================================
  static bool canCreateDayTask({
    required BuildContext context,
    required int currentTasksThisWeek,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentTasksThisWeek < ent.maxDayTasksPerWeek) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Unlimited Day Tasks',
      description:
          'You have reached the Free limit of 10 tasks this week. Upgrade to Pro (₹49/mo) to unlock unlimited daily task planning.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 2. WEEKLY TASKS (Free: 1, Pro: 3, Ultimate+: Unlimited)
  // ============================================================
  static bool canCreateWeeklyTask({
    required BuildContext context,
    required int currentActiveWeeklyTasks,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentActiveWeeklyTasks < ent.maxWeeklyTasks) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'More Weekly Tasks',
      description:
          'Your ${ent.tier.displayName} plan allows up to ${ent.maxWeeklyTasks} active weekly task(s). Upgrade to track unlimited weekly sprints.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 3. LONG GOALS (Free: 1, Pro: 2, Ultimate+: Unlimited)
  // ============================================================
  static bool canCreateLongGoal({
    required BuildContext context,
    required int currentActiveGoals,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentActiveGoals < ent.maxLongGoals) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Long Goals & Vision Board',
      description:
          'Your plan allows up to ${ent.maxLongGoals} active long-term goal(s). Upgrade to Ultimate Elite (₹99/mo) for unlimited milestone tracking.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 4. BUCKET LIST (Free: 1, Pro: 3, Ultimate+: Unlimited)
  // ============================================================
  static bool canCreateBucketItem({
    required BuildContext context,
    required int currentActiveBuckets,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentActiveBuckets < ent.maxBuckets) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Expanded Bucket List',
      description:
          'Your plan allows up to ${ent.maxBuckets} active bucket list item(s). Unlock unlimited lifetime ambitions with Ultimate Elite.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 5. PERSONAL DIARY (Free: 15 entries/mo, Pro+: Full Access)
  // ============================================================
  static bool canAccessDiary({
    required BuildContext context,
    int? currentMonthEntryCount,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.isProOrHigher) {
      return true;
    }

    final count = currentMonthEntryCount ?? 0;
    if (count < ent.maxDiaryEntriesPerMonth) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Personal Diary',
      description:
          'Free plan includes up to 15 personal diary entries per month. Upgrade to Pro for unlimited journaling, mood logging, and daily reflections.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 5b. DIARY VOICE & AI INSIGHTS (Ultimate Elite / VIP)
  // ============================================================
  static bool canAccessDiaryVoiceOrAi({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.hasDiaryVoiceOrAi) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'AI Reflection & Voice Journaling',
      description:
          'Generate deep psychological insights, voice journaling, and comprehensive reflections with Ultimate Elite (₹99/mo).',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 5c. DIARY MEDIA ATTACHMENTS (Free: 2 images, Pro+: 4 media inc. video & audio)
  // ============================================================
  static bool canAccessDiaryMedia({
    required BuildContext context,
    int currentMediaCount = 0,
    MediaFileType? type,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);

    // Free plan restrictions
    if (ent.isFree) {
      if (type == MediaFileType.video || type == MediaFileType.audio) {
        PaywallBottomSheet.show(
          context,
          featureName: 'Video & Audio in Diary',
          description:
              'Attaching videos and audio to diary entries requires Pro Achiever (₹49/mo). Free plan supports up to 2 photos per entry.',
          currentTier: ent.tier.dbValue,
          onPlanSelected: onPlanSelected,
        );
        return false;
      }
      if (currentMediaCount >= ent.maxDiaryMediaPerEntry) {
        PaywallBottomSheet.show(
          context,
          featureName: 'Diary Media Limit',
          description:
              'Free plan allows up to 2 images per diary entry. Upgrade to Pro for up to 4 media attachments (including video and audio).',
          currentTier: ent.tier.dbValue,
          onPlanSelected: onPlanSelected,
        );
        return false;
      }
      return true;
    }

    // Pro / Ultimate / VIP: max 4 media attachments
    if (currentMediaCount >= ent.maxDiaryMediaPerEntry) {
      AppSnackbar.warning(
        'Maximum ${ent.maxDiaryMediaPerEntry} media attachments allowed per diary entry.',
      );
      return false;
    }
    return true;
  }

  // ============================================================
  // 5d. DIARY LINKED ITEMS (Free: 2, Pro: 5, Ultimate+: Unlimited)
  // ============================================================
  static bool canAddDiaryLinkedItem({
    required BuildContext context,
    required int currentCount,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentCount < ent.maxDiaryLinkedItems) {
      return true;
    }

    if (ent.isFree) {
      PaywallBottomSheet.show(
        context,
        featureName: 'Linked Items Limit',
        description:
            'Free plan supports linking up to 2 items (goals, tasks, buckets) per diary entry. Upgrade to Pro for up to 5, or Ultimate for unlimited.',
        currentTier: ent.tier.dbValue,
        onPlanSelected: onPlanSelected,
      );
    } else if (ent.tier == SubscriptionTier.pro) {
      PaywallBottomSheet.show(
        context,
        featureName: 'Unlimited Linked Items',
        description:
            'Pro plan supports linking up to 5 items per diary entry. Upgrade to Ultimate Elite for unlimited item links.',
        currentTier: ent.tier.dbValue,
        onPlanSelected: onPlanSelected,
      );
    } else {
      AppSnackbar.warning('Maximum linked items reached.');
    }
    return false;
  }

  // ============================================================
  // 6. DASHBOARD ANALYTICS (Free: Overview only, Pro+: Detail Screens, Ultimate+: PDF)
  // ============================================================
  static bool canAccessAnalyticsDetail({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.hasDashboardDetailAccess) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Detailed Analytics Dashboard',
      description:
          'Free plans include summary overview only. Unlock 10+ granular analytics detail views, trends, and charts with Pro (₹49/mo).',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canExportAnalyticsPdf({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.isUltimateOrHigher) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'PDF Report Export',
      description:
          'Exporting comprehensive productivity and routine audits to PDF is an Ultimate Elite feature. Upgrade for ₹99/mo.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 7. COMPETITIONS / CHALLENGES
  // 7. COMPETITIONS / CHALLENGES
  // Free: 2 active member (MyCompetitionDataScreen ❌, CompetitionDetailScreen ❌)
  // Pro: Up to 3 active member (MyCompetitionDataScreen ❌, CompetitionDetailScreen ✅)
  // Ultimate: Up to 5 active member (MyCompetitionDataScreen ❌, CompetitionDetailScreen ✅)
  // Creator VIP: Up to 5 active member (MyCompetitionDataScreen ✅, CompetitionDetailScreen ✅)
  // ============================================================
  static bool canJoinOrCreateCompetition({
    required BuildContext context,
    required int targetMemberCount,
    int? currentActiveCompetitions,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);

    // 1. Check competition member capacity limit (Free: 2 + owner, Pro: 3 + owner, Ultimate/VIP: 5 + owner)
    if (targetMemberCount > ent.maxCompetitionMembers) {
      PaywallBottomSheet.show(
        context,
        featureName: 'Competition Member Limit',
        description: ent.tier == SubscriptionTier.free
            ? 'Free Starter plan is limited to 2 active members + owner. Upgrade to Pro (₹49/mo) for up to 3 active members, or Ultimate (₹99/mo) for up to 5 members.'
            : (ent.tier == SubscriptionTier.pro
                ? 'Pro Achiever plan is limited to 3 active members + owner. Upgrade to Ultimate Elite (₹99/mo) or Creator VIP for up to 5 active members.'
                : 'Your ${ent.tier.displayName} plan allows competitions of up to ${ent.maxCompetitionMembers} active members + owner.'),
        currentTier: ent.tier.dbValue,
        onPlanSelected: onPlanSelected,
      );
      return false;
    }

    // 2. Check active competitions count limit if passed
    if (currentActiveCompetitions != null &&
        currentActiveCompetitions > ent.maxActiveCompetitions) {
      PaywallBottomSheet.show(
        context,
        featureName: 'Habit Competitions',
        description: ent.tier == SubscriptionTier.free
            ? 'Free Starter plan allows 1 active competition. Upgrade to Pro (₹49/mo) for up to 3 active challenges, or Ultimate (₹99/mo) for unlimited.'
            : 'Your ${ent.tier.displayName} plan allows up to ${ent.maxActiveCompetitions} active challenges. Upgrade to Ultimate for unlimited competitions.',
        currentTier: ent.tier.dbValue,
        onPlanSelected: onPlanSelected,
      );
      return false;
    }

    return true;
  }

  /// Gating for CompetitionDetailScreen
  /// Accessible on: Pro Achiever, Ultimate Elite, Creator VIP (and Sachet Passes).
  /// Not accessible on: Free Starter (❌).
  static bool canViewCompetitionDetail({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.hasCompetitionDetailAccess) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Competition Details & Analytics',
      description:
          'Viewing in-depth competition analytics, task logs, and head-to-head stats requires Pro Achiever (₹49/mo). Upgrade to unlock detailed battle insights.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  /// Gating for MyCompetitionDataScreen
  /// Accessible on: Creator & Mentor VIP (Deep self-competition comparative data).
  /// Not accessible on: Free (❌), Pro (❌), Ultimate (❌).
  static bool canViewMyCompetitionData({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.hasMyCompetitionDataAccess) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'My Competition Analytics',
      description:
          'Comprehensive comparative competition analytics and deep self-performance metrics require Creator & Mentor VIP (₹199/mo). Upgrade to unlock complete battle data.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 8. LEADERBOARD (Free: Own Rank only, Pro+: Global Ranks, Ultimate+: Expand, VIP: Rewards)
  // ============================================================
  static bool canViewGlobalLeaderboard({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.isProOrHigher) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Global Leaderboards',
      description:
          'Free users can view their own rank. Unlock the complete global ranking table, competitor insights, and stats with Pro (₹49/mo).',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canExpandLeaderboardCard({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canExpandLeaderboardCard) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Expandable Leaderboard Stats',
      description:
          'Deep stat breakdowns and score distribution donut charts are unlocked on Ultimate Elite (₹99/mo).',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canViewLeaderboardRewards({
    UserEntitlements? entitlements,
    BuildContext? context,
  }) {
    final ent =
        entitlements ?? (context != null ? getEntitlements(context) : null);
    return ent?.canSeeLeaderboardRewards ?? false;
  }

  // ============================================================
  // 9. MENTORSHIP (Free: 1, Pro: 3, Ultimate+: Unlimited)
  // ============================================================
  // 9. MENTORSHIP
  // ============================================================
  static bool canAddMentorOrMentee({
    required BuildContext context,
    required int currentConnections,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentConnections < ent.maxMentors) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Mentorship Connections',
      description: ent.tier == SubscriptionTier.free
          ? 'Free Starter accounts allow up to 2 active mentorship connections. Upgrade to Pro (₹49/mo) for up to 5, Ultimate (₹99/mo) for up to 10, or Creator VIP for unlimited.'
          : 'You have reached your limit of ${ent.maxMentors} active mentor/mentee connections. Upgrade to expand your mentorship capacity.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  /// Guards access to in-depth mentee screens in ViewMenteeScreen
  static bool canAccessMentorshipDetailScreen({
    required BuildContext context,
    required AccessibleScreen screen,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    if (screen.isOverview) {
      return true;
    }

    final ent = entitlements ?? getEntitlements(context);
    if (ent.hasMentorshipDetailScreens) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: '${screen.label} Mentee View',
      description:
          'Free Starter accounts include Overview screens (Dashboard, Today, Streaks). Unlock full 10-screen deep mentee monitoring with Pro Achiever (₹49/mo).',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  /// Guards long-term duration (6 months, always)
  static bool canSelectMentorshipDuration({
    required BuildContext context,
    required AccessDuration duration,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    if (duration != AccessDuration.sixMonths &&
        duration != AccessDuration.always) {
      return true;
    }

    final ent = entitlements ?? getEntitlements(context);
    if (ent.hasPermanentMentorshipDuration) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Long-term Mentorship Link',
      description:
          'Free Starter allows up to 30 days per connection. Upgrade to Pro Achiever (₹49/mo) to unlock 6-Month and Permanent (Always) durations.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  /// Guards granular permission customization
  static bool canCustomizeMentorshipPermissions({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canCustomizeMentorshipPermissions) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Custom Mentorship Permissions',
      description:
          'Granular privacy and permission customization (toggling specific tasks, goals, mood & diary) requires Ultimate Elite (₹99/mo) or Creator VIP.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  /// Guards sending encouragement boosts and notes to mentees
  static bool canSendMentorshipEncouragement({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canSendMentorshipEncouragement) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Mentee Boosts & Encouragement',
      description:
          'Sending direct motivation boosts, custom nudges, and encouragement notes is an exclusive Creator & Mentor VIP perk (₹199/mo).',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  /// Alias for canSendMentorshipEncouragement
  static bool canSendMentorshipBoosts({required BuildContext context}) =>
      canSendMentorshipEncouragement(context: context);

  /// Shows standard upgrade paywall bottom sheet
  static void showUpgradePaywall({
    required BuildContext context,
    required String title,
    required String message,
  }) {
    final ent = getEntitlements(context);
    PaywallBottomSheet.show(
      context,
      featureName: title,
      description: message,
      currentTier: ent.tier.dbValue,
    );
  }

  // ============================================================
  // 10. SOCIAL POSTS (Free: 2/day, Pro: 5/day, Ultimate+: Unlimited)
  // ============================================================
  static bool canCreateSocialPost({
    required BuildContext context,
    required int postsCreatedToday,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (postsCreatedToday < ent.maxPostsPerDay) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Daily Social Posts',
      description:
          'You have reached your daily limit of ${ent.maxPostsPerDay} post(s). Upgrade to Pro (5/day) or Ultimate (Unlimited) to share more updates.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canPinSocialPost({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canPinSocialPost) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Pin Community Post',
      description:
          'Pinning posts to the community feed is exclusively available to Creator VIP members (1 free pin/week) or via a Super Boost (₹99) package.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 10b. GROUP CHAT CREATION (Free: 2, Pro: 5, Ultimate: 15, VIP: Unlimited)
  // ============================================================
  static bool canCreateGroupChat({
    required BuildContext context,
    int? existingCreatedGroups,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    int count = existingCreatedGroups ?? 0;
    if (existingCreatedGroups == null) {
      try {
        count = context.read<ChatProvider>().myCreatedGroupsCount;
      } catch (_) {}
    }
    if (count < ent.maxGroupsCanCreate) {
      return true;
    }

    final userId = context.read<ProfileProvider>().currentProfile?.id ?? '';
    if (userId.isNotEmpty) {
      SubscriptionNotificationService().checkGroupLimitOffline(
        userId: userId,
        currentCount: count,
        maxLimit: ent.maxGroupsCanCreate,
        suggestedPlan: ent.tier == SubscriptionTier.free
            ? 'pro'
            : ent.tier == SubscriptionTier.pro
                ? 'ultimate'
                : 'creator_vip',
      ).ignore();
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Group Chat Limit',
      description:
          'Your ${ent.tier.displayName} plan allows creating up to ${ent.maxGroupsCanCreate} group(s). Upgrade to create more groups.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 11. COMMUNITY CREATION (Free: 0, Pro: 1 [50], Ultimate: 2 [100], VIP: 3 [500])
  // ============================================================
  static bool canCreateCommunity({
    required BuildContext context,
    int? existingCreatedCommunities,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    int count = existingCreatedCommunities ?? 0;
    if (existingCreatedCommunities == null) {
      try {
        count = context.read<ChatProvider>().myCreatedCommunitiesCount;
      } catch (_) {}
    }
    if (count < ent.maxCommunitiesCanCreate) {
      return true;
    }

    final userId = context.read<ProfileProvider>().currentProfile?.id ?? '';
    if (userId.isNotEmpty) {
      SubscriptionNotificationService().checkCommunityLimitOffline(
        userId: userId,
        currentCount: count,
        maxLimit: ent.maxCommunitiesCanCreate,
        suggestedPlan: ent.tier == SubscriptionTier.free
            ? 'pro'
            : ent.tier == SubscriptionTier.pro
                ? 'ultimate'
                : 'creator_vip',
      ).ignore();
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Create Community',
      description: ent.tier == SubscriptionTier.free
          ? 'Free accounts can join communities, but creating a community requires Pro (₹49/mo).'
          : 'You have reached your community creation limit (${ent.maxCommunitiesCanCreate} communities). Upgrade to expand your groups.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 11b. COMMUNITY MEMBER CAPACITY (Pro: 50, Ultimate: 100, VIP: 500)
  // ============================================================
  static bool canAddCommunityMember({
    required BuildContext context,
    required int currentMemberCount,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentMemberCount < ent.communityMemberLimit) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Community Member Limit',
      description:
          'Your community has reached the maximum capacity of ${ent.communityMemberLimit} members for the ${ent.tier.displayName} plan. Upgrade to expand capacity up to 500 members.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 12. NOVA AI ENGINE TOKENS (Unlimited On-Device)
  // ============================================================
  static bool canConsumeAiTokens({
    required BuildContext context,
    required int tokensUsedToday,
    required int requestedTokens,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    // Nova AI is unlimited and local-first with no token quota restrictions
    return true;
  }

  // 12c. AI Feature Specific Guards
  static bool canUseAiTaskOrGoalBreakdown({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canUseAiAutoDiaryQuestionsAndBreakdown) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'AI Task & Goal Breakdown',
      description:
          'Automated AI breakdown for tasks, goals, and diary reflections is unlocked with Pro (50,000 tokens/day). Upgrade for ₹49/mo.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canUseAiDiaryQuestions({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    // All subscription tiers have access to AI diary questions:
    // Free: up to 5 | Pro: up to 7 | Ultimate/VIP: up to 8
    return true;
  }

  static bool canUseAiDeepReasoningOrVision({
    required BuildContext context,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canUseAiDeepReasoningAndVision) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Deep Reasoning & Vision Audits',
      description:
          'Deep reasoning audits and photo/video vision verification are powered by Ultimate Elite. Upgrade for ₹99/mo.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 13. STUDYBOOK & ACADEMIC NOTES
  // ============================================================
  static bool canCreateSubject({
    required BuildContext context,
    required int currentSubjectCount,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentSubjectCount < ent.maxStudySubjects) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'More StudyBook Subjects',
      description:
          'Your ${ent.tier.displayName} plan allows up to ${ent.maxStudySubjects} active subject(s). Upgrade to Pro (₹49/mo) for 5 subjects or Ultimate (₹99/mo) for unlimited academic curricula.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canCreateEverydayNote({
    required BuildContext context,
    required int currentNoteCount,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentNoteCount < ent.maxEverydayNotes) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Everyday Notes Quota',
      description:
          'Your ${ent.tier.displayName} plan allows up to ${ent.maxEverydayNotes} saved notes. Upgrade to Pro Achiever (₹49/mo) for unlimited quick notes, sketches, and checklists.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canAccessCanvasTemplate({
    required BuildContext context,
    required String templateName,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canUsePremiumCanvasTemplates ||
        templateName == 'blank' ||
        templateName == 'ruled') {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Academic Canvas Templates',
      description:
          'Engineering Grid, Dot Journal, Cornell Cue Layout, and Dark Lab templates are unlocked with Pro Achiever. Upgrade for ₹49/mo.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  // ============================================================
  // 14. TIME PROMO: POMODORO & TIMEKEEPER
  // ============================================================
  static bool canCreateAlarm({
    required BuildContext context,
    required int currentAlarmCount,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (currentAlarmCount < ent.maxActiveAlarms) {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Smart Alarms Quota',
      description:
          'Your ${ent.tier.displayName} plan allows up to ${ent.maxActiveAlarms} active alarms. Upgrade to Pro (₹49/mo) for 10 alarms or Ultimate (₹99/mo) for unlimited smart alarms.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canAccessSoundscape({
    required BuildContext context,
    required String soundscapeId,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    if (ent.canUseCustomSoundscapes ||
        soundscapeId == 'none' ||
        soundscapeId == 'bell') {
      return true;
    }

    PaywallBottomSheet.show(
      context,
      featureName: 'Ambient Focus Soundscapes',
      description:
          'Binaural Beats 40Hz, Rain in Kyoto, White Noise, and Lo-Fi Study Lounge soundscapes are unlocked with Pro. Upgrade for ₹49/mo.',
      currentTier: ent.tier.dbValue,
      onPlanSelected: onPlanSelected,
    );
    return false;
  }

  static bool canSelectAlarmChallenge({
    required BuildContext context,
    required String challengeType,
    UserEntitlements? entitlements,
    ValueChanged<String>? onPlanSelected,
  }) {
    final ent = entitlements ?? getEntitlements(context);
    final lower = challengeType.toLowerCase();

    if (lower == 'none' || lower == 'math_simple') {
      return true;
    }

    if (lower.contains('shake') || lower.contains('math_advanced')) {
      if (ent.canUseShakeChallenge) return true;
      PaywallBottomSheet.show(
        context,
        featureName: 'Shake & Advanced Alarm Challenges',
        description:
            'Shake phone wake-up challenges and multi-step math challenges are unlocked with Pro (₹49/mo).',
        currentTier: ent.tier.dbValue,
        onPlanSelected: onPlanSelected,
      );
      return false;
    }

    if (lower.contains('qr') ||
        lower.contains('barcode') ||
        lower.contains('step') ||
        lower.contains('typing')) {
      if (ent.canUseQrAndStepChallenges) return true;
      PaywallBottomSheet.show(
        context,
        featureName: 'QR Scan & Step Counter Wakeup',
        description:
            'Guaranteed wake-up challenges (QR/Barcode scanning and Step Counter) are powered by Ultimate Elite (₹99/mo).',
        currentTier: ent.tier.dbValue,
        onPlanSelected: onPlanSelected,
      );
      return false;
    }

    return true;
  }
}
