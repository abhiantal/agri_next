// ============================================================
// FILE: lib/core/navigation/notification_navigation_handler.dart
// Centralized, production-ready navigation handler for all notification types.
// Uses push-based navigation (pushNamed) so back navigation always returns
// directly to the preceding screen without corrupting the back stack.
// ============================================================

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../notifications/core/notification_types.dart';
import '../../widgets/futuristic_loading_indicator.dart';
import '../../widgets/logger.dart';
import '../routes/app_routes.dart';
import '../../subscription/services/entitlement_guard.dart';

// Providers & Dialogs for Direct Feedback Navigation
import '../../features/personal/task_model/day_tasks/models/day_task_model.dart';
import '../../features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import '../../features/personal/task_model/day_tasks/bottom_sheets/add_feedback_bottom_sheet.dart';

import '../../features/personal/task_model/week_task/models/week_task_model.dart';
import '../../features/personal/task_model/week_task/providers/week_task_provider.dart';
import '../../features/personal/task_model/week_task/bottom_sheets/add_feedback_bottom_sheet.dart';

import '../../features/personal/task_model/long_goal/models/long_goal_model.dart';
import '../../features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import '../../features/personal/task_model/long_goal/widgets/long_goals_options_menu.dart';
import '../../notifications/presentation/repository/notification_repository.dart';
import '../../features/personal/diary_model/repositories/diary_repository.dart';

class NotificationNavigationHandler {
  static final NotificationNavigationHandler _instance =
      NotificationNavigationHandler._internal();
  static NotificationNavigationHandler get instance => _instance;
  NotificationNavigationHandler._internal();

  /// Main entry point for notification navigation
  Future<void> navigateForNotification(
    BuildContext context,
    NotificationData data,
  ) async {
    final type = data.notificationType;
    final payload = data.data;
    final targetId = data.targetId;

    logI('🚀 Navigating for notification: ${type.value} (Target: $targetId)');

    // Proactively auto-delete this notification so it is cleared from UI and backend
    final notifId =
        payload['notification_id'] ??
        payload['id'] ??
        payload['notificationId'] ??
        data.data['notification_id'] ??
        data.data['id'];
    if (notifId != null && notifId.toString().isNotEmpty) {
      NotificationRepository().deleteNotification(notifId.toString());
    }

    try {
      final explicitScreen = (payload['screen'] ?? payload['route'])
          ?.toString();
      if (explicitScreen != null && explicitScreen.isNotEmpty) {
        if (explicitScreen == '/dashboard' ||
            explicitScreen == 'dashboard' ||
            explicitScreen == 'dashboardScreen') {
          context.pushNamed('dashboardScreen');
          return;
        } else if (explicitScreen == 'settings' ||
            explicitScreen == 'settingsScreen') {
          context.pushNamed('settingsScreen');
          return;
        } else if (explicitScreen == '/modulesSettingsScreen' ||
            explicitScreen == 'modulesSettingsScreen') {
          // dashboard_monthly_report and analytics summaries route to the dashboard screen
          if (type == NotificationType.dashboardMonthlyReport) {
            context.pushNamed('dashboardScreen');
          } else {
            context.pushNamed('settingsScreen');
          }
          return;
        } else if (explicitScreen == 'allPlans' ||
            explicitScreen == 'allPlansScreen') {
          context.pushNamed('allPlansScreen');
          return;
        } else if (explicitScreen == 'diary' ||
            explicitScreen == 'diaryDashboard' ||
            explicitScreen == 'diaryDashboardScreen' ||
            explicitScreen == 'diary_dashboard') {
          context.pushNamed('diaryDashboardScreen');
          return;
        } else if (explicitScreen == 'diaryCreate' ||
            explicitScreen == 'diaryEntry' ||
            explicitScreen == 'diaryEntryScreen' ||
            explicitScreen == 'diary_entry') {
          context.pushNamed('diaryEntryScreen');
          return;
        } else if (explicitScreen == 'diaryList' ||
            explicitScreen == 'diaryListScreen' ||
            explicitScreen == 'diary_list') {
          context.pushNamed('diaryListScreen');
          return;
        } else if (explicitScreen == 'focusTimekeeperScreen' ||
            explicitScreen == 'focusTimekeeper' ||
            explicitScreen == 'pomodoro') {
          context.pushNamed('focusTimekeeperScreen', extra: 0);
          return;
        } else if (explicitScreen == 'timekeeper' ||
            explicitScreen == 'timekeeperHomeScreen') {
          context.pushNamed('focusTimekeeperScreen', extra: 1);
          return;
        }
      }

      switch (type) {
        // ─────────────────────────────────────────────────────────────────────
        // PERSONAL: DAY TASKS
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.dayTaskReminder:
        case NotificationType.dayTaskStarted:
        case NotificationType.dayTaskVerificationFailed:
        case NotificationType.dayTaskOverdue:
        case NotificationType.dayTaskStatus:
          final taskId =
              targetId ??
              payload['task_id'] ??
              payload['taskId'] ??
              payload['id'];
          if (taskId != null && taskId.toString().isNotEmpty) {
            context.pushNamed(
              'dayTaskDetailScreen',
              pathParameters: {'taskId': taskId.toString()},
            );
          } else {
            context.pushNamed('dayScheduleScreen');
          }
          break;

        case NotificationType.dayTaskFeedbackWindow:
          final taskId =
              targetId ??
              payload['task_id'] ??
              payload['taskId'] ??
              payload['id'];
          if (taskId != null && taskId.toString().isNotEmpty) {
            _openDayTaskFeedbackDirectly(context, taskId.toString());
          } else {
            context.pushNamed('dayScheduleScreen');
          }
          break;

        // ─────────────────────────────────────────────────────────────────────
        // PERSONAL: WEEKLY TASKS
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.weeklyTaskReminder:
        case NotificationType.weeklyTaskStarted:
          final taskId =
              targetId ??
              payload['task_id'] ??
              payload['taskId'] ??
              payload['id'];
          if (taskId != null && taskId.toString().isNotEmpty) {
            context.pushNamed(
              'weekTaskDetailScreen',
              pathParameters: {'taskId': taskId.toString()},
            );
          } else {
            context.pushNamed('weeklyScheduleScreen');
          }
          break;

        case NotificationType.weeklyTaskFeedback:
          final taskId =
              targetId ??
              payload['task_id'] ??
              payload['taskId'] ??
              payload['id'];
          if (taskId != null && taskId.toString().isNotEmpty) {
            _openWeeklyTaskFeedbackDirectly(context, taskId.toString());
          } else {
            context.pushNamed('weeklyScheduleScreen');
          }
          break;

        case NotificationType.weeklyTaskDeadline:
        case NotificationType.weeklyTaskStatus:
        case NotificationType.weeklyTaskWeekComplete:
          final taskId =
              targetId ??
              payload['task_id'] ??
              payload['taskId'] ??
              payload['id'];
          if (taskId != null && taskId.toString().isNotEmpty) {
            context.pushNamed(
              'weekTaskDetailScreen',
              pathParameters: {'taskId': taskId.toString()},
            );
          } else {
            context.pushNamed('weeklyScheduleScreen');
          }
          break;

        // ─────────────────────────────────────────────────────────────────────
        // PERSONAL: LONG GOALS
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.longGoalDeadline:
        case NotificationType.longGoalStarted:
        case NotificationType.longGoalReminder:
        case NotificationType.longGoalMilestone:
        case NotificationType.longGoalOverdue:
        case NotificationType.longGoalStatus:
        case NotificationType.longGoalWeekComplete:
          final goalId =
              targetId ??
              payload['goal_id'] ??
              payload['goalId'] ??
              payload['id'];
          if (goalId != null && goalId.toString().isNotEmpty) {
            context.pushNamed(
              'longGoalDetailScreen',
              pathParameters: {'goalId': goalId.toString()},
            );
          } else {
            context.pushNamed('longGoalsHomeScreen');
          }
          break;

        case NotificationType.longGoalFeedback:
          final goalId =
              targetId ??
              payload['goal_id'] ??
              payload['goalId'] ??
              payload['id'];
          if (goalId != null && goalId.toString().isNotEmpty) {
            _openLongGoalFeedbackDirectly(context, goalId.toString());
          } else {
            context.pushNamed('longGoalsHomeScreen');
          }
          break;

        // ─────────────────────────────────────────────────────────────────────
        // PERSONAL: BUCKET LIST
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.bucketMorningReminder:
          context.pushNamed('bucketListScreen');
          break;

        case NotificationType.bucketDeadline:
        case NotificationType.bucketMilestone:
        case NotificationType.bucketStatus:
        case NotificationType.bucketRewardTierEarned:
        case NotificationType.bucketCompleted:
        case NotificationType.bucketOverdueEvening:
        case NotificationType.bucketMissedYear:
          final bucketId = targetId ?? payload['bucket_id'] ?? payload['id'];
          if (bucketId != null && bucketId.toString().isNotEmpty) {
            context.pushNamed(
              'bucketDetailScreen',
              pathParameters: {'bucketId': bucketId.toString()},
            );
          } else {
            context.pushNamed('bucketListScreen');
          }
          break;

        case NotificationType.bucketReminder:
          context.pushNamed('bucketListScreen');
          break;

        // ─────────────────────────────────────────────────────────────────────
        // PERSONAL: DIARY
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.diaryStreakMilestone:
          // Milestones are dashboard-level chronicle events
          context.pushNamed('diaryDashboardScreen');
          break;

        case NotificationType.diaryEveningReminder:
        case NotificationType.diaryLockedSoon:
          final entryId = payload['entry_id'] ?? payload['diary_id'];
          if (entryId != null && entryId.toString().isNotEmpty) {
            try {
              final entry = await DiaryRepository().getEntryById(
                entryId.toString(),
              );
              if (entry != null && context.mounted) {
                context.pushNamed(
                  'diaryEntryDetailScreen',
                  pathParameters: {'entryId': entryId.toString()},
                  extra: entry,
                );
                break;
              }
            } catch (_) {}
          }
          if (context.mounted) {
            context.pushNamed('diaryEntryScreen');
          }
          break;

        // ─────────────────────────────────────────────────────────────────────
        // ANALYTICS: DASHBOARD
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.dashboardNewReward:
        case NotificationType.dashboardStreakLost:
        case NotificationType.dashboardNoActivity:
        case NotificationType.dashboardStreakWarning:
        case NotificationType.dashboardStreakStatus:
          context.pushNamed('dashboardScreen');
          break;

        case NotificationType.dashboardMonthlyReport:
          context.pushNamed('dashboardScreen');
          break;

        // ─────────────────────────────────────────────────────────────────────
        // ANALYTICS: COMPETITION & LEADERBOARD
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.competitionAddedAsMember:
        case NotificationType.competitionGoingToLose:
        case NotificationType.competitionLost:
        case NotificationType.competitionWon:
          final battleId =
              targetId ??
              payload['battle_id'] ??
              payload['competitor_id'] ??
              payload['id'];
          if (battleId != null && battleId.toString().isNotEmpty) {
            if (!EntitlementGuard.canViewCompetitionDetail(context: context)) {
              context.pushNamed('competitionOverviewScreen');
              break;
            }
            context.pushNamed(
              'competitionDetailScreen',
              pathParameters: {'competitorId': battleId.toString()},
            );
          } else {
            context.pushNamed('competitionOverviewScreen');
          }
          break;

        case NotificationType.competitionNoOpponents:
        case NotificationType.competitionEmptySlots:
        case NotificationType.competitionNewFollower:
        case NotificationType.competitionNewUnfollower:
          context.pushNamed('competitionOverviewScreen');
          break;

        case NotificationType.leaderboardTop100:
          context.pushNamed('statsScreen');
          break;

        // ─────────────────────────────────────────────────────────────────────
        // ANALYTICS: MENTORSHIP
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.mentorshipRequest:
          final screen = payload['screen']?.toString();
          if (screen == 'my_mentees') {
            context.pushNamed('myMenteesScreen');
          } else {
            context.pushNamed('incomingMentorshipRequestsScreen');
          }
          break;

        case NotificationType.mentorshipResponse:
          final status = payload['status']?.toString();
          if (status == 'approved') {
            context.pushNamed('myMentorsScreen');
          } else {
            context.pushNamed('mentoringHubScreen');
          }
          break;

        case NotificationType.menteeMilestone:
          context.pushNamed('myMenteesScreen');
          break;

        case NotificationType.mentorshipEncouragement:
        case NotificationType.expiryWarning:
        case NotificationType.expired:
          context.pushNamed('mentoringHubScreen');
          break;

        // ─────────────────────────────────────────────────────────────────────
        // CHAT
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.chatNewMessage:
        case NotificationType.chatMessageReply:
        case NotificationType.chatMessageReaction:
        case NotificationType.chatMention:
        case NotificationType.chatInviteReceived:
        case NotificationType.chatMemberPromoted:
          final chatId = targetId ?? payload['chat_id'] ?? payload['target_id'];
          if (chatId != null && chatId.toString().isNotEmpty) {
            context.pushNamed(
              'chatRoomScreen',
              pathParameters: {'chatId': chatId.toString()},
            );
          } else {
            context.pushNamed('chatHubScreen');
          }
          break;

        // ─────────────────────────────────────────────────────────────────────
        // SOCIAL
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.socialNewReaction:
        case NotificationType.socialNewComment:
        case NotificationType.socialNewReply:
        case NotificationType.socialPostMention:
        case NotificationType.socialPostRepost:
        case NotificationType.socialPostMilestone:
        case NotificationType.socialFollowerNewPost:
        case NotificationType.mention:
          final postId =
              targetId ??
              payload['post_id'] ??
              payload['target_id'] ??
              payload['id'];
          if (postId != null && postId.toString().isNotEmpty) {
            context.pushNamed(
              'userPostFeed',
              extra: {
                'userId': payload['user_id']?.toString() ?? '',
                'initialPostId': postId.toString(),
              },
            );
          } else {
            context.pushNamed('socialNav');
          }
          break;

        case NotificationType.socialNewFollower:
        case NotificationType.socialNewUnfollower:
          final followerId =
              targetId ??
              payload['follower_id'] ??
              payload['user_id'] ??
              payload['id'];
          if (followerId != null && followerId.toString().isNotEmpty) {
            context.pushNamed(
              'otherUserProfileScreen',
              pathParameters: {'userId': followerId.toString()},
            );
          } else {
            final currentUid = Supabase.instance.client.auth.currentUser?.id;
            if (currentUid != null && currentUid.isNotEmpty) {
              context.pushNamed(
                'followingScreen',
                pathParameters: {'userId': currentUid},
              );
            } else {
              context.pushNamed('socialNav');
            }
          }
          break;

        case NotificationType.socialFollowSuggestion:
          final currentUid = Supabase.instance.client.auth.currentUser?.id;
          if (currentUid != null && currentUid.isNotEmpty) {
            context.pushNamed(
              'followingScreen',
              pathParameters: {'userId': currentUid},
            );
          } else {
            context.pushNamed('socialNav');
          }
          break;

        // ─────────────────────────────────────────────────────────────────────
        // STORIES
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.storyNewFromFollowing:
        case NotificationType.storyReaction:
        case NotificationType.storyViewMilestone:
          context.pushNamed('socialNav');
          break;

        // ─────────────────────────────────────────────────────────────────────
        // SYSTEM
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.systemUpdate:
        case NotificationType.announcement:
        case NotificationType.maintenance:
        case NotificationType.systemAlert:
          context.pushNamed('settingsScreen');
          break;

        // ─────────────────────────────────────────────────────────────────────
        // SUBSCRIPTION & UPGRADE
        // ─────────────────────────────────────────────────────────────────────
        case NotificationType.subscriptionFirstTimeCrunchPassOffer:
        case NotificationType.subscriptionFirstTimeCrunch:
        case NotificationType.subscriptionFirstTimeSprintPassOffer:
        case NotificationType.subscriptionFirstTimeSprint:
        case NotificationType.subscriptionWeekendPassOffer:
        case NotificationType.subscriptionWeekendPass:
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
        case NotificationType.subscriptionStreakNudge:
        case NotificationType.subscriptionStreakRewardUnlocked:
        case NotificationType.subscriptionReferralRewardUnlocked:
        case NotificationType.subscriptionActivated:
        case NotificationType.subscriptionExpiryWarning:
        case NotificationType.subscriptionExpiryWarn:
        case NotificationType.subscriptionPassExpiringSoon:
        case NotificationType.subscriptionExpired:
        case NotificationType.subscriptionPaymentFailed:
          context.pushNamed('allPlansScreen');
          break;

        case NotificationType.subscriptionPostBoostActivated:
        case NotificationType.subscriptionPostBoostExpired:
          context.pushNamed('socialNav');
          break;

        case NotificationType.pomodoro:
          final linkedId =
              (targetId ??
                      payload['targetId'] ??
                      payload['taskId'] ??
                      payload['task_id'] ??
                      '')
                  .toString();
          final linkedType = (payload['taskType'] ?? payload['task_type'] ?? '')
              .toString();
          if (linkedId.isNotEmpty) {
            if (linkedType == 'dayTask') {
              context.pushNamed(
                'dayTaskDetailScreen',
                pathParameters: {'taskId': linkedId},
              );
              break;
            } else if (linkedType == 'weekTask') {
              context.pushNamed(
                'weekTaskDetailScreen',
                pathParameters: {'taskId': linkedId},
              );
              break;
            } else if (linkedType == 'longGoal') {
              context.pushNamed(
                'longGoalDetailScreen',
                pathParameters: {'goalId': linkedId},
              );
              break;
            }
          }
          context.pushNamed('focusTimekeeperScreen', extra: 0);
          break;

        default:
          logW(
            '⚠️ No specific navigation for notification type: ${type.value}',
          );
          break;
      }
    } catch (e, stackTrace) {
      logE(
        '❌ Navigation error for notification',
        error: e,
        stackTrace: stackTrace,
      );
      try {
        if (context.mounted) {
          context.pushNamed('personalNav');
        }
      } catch (_) {}
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // DIRECT FEEDBACK LAUNCHERS
  // ───────────────────────────────────────────────────────────────────────────

  static Future<void> _openDayTaskFeedbackDirectly(
    BuildContext context,
    String taskId,
  ) async {
    try {
      final provider = context.read<DayTaskProvider>();
      DayTaskModel? task = provider.tasks.cast<DayTaskModel?>().firstWhere(
        (t) => t?.id == taskId,
        orElse: () => null,
      );

      if (task == null) {
        final navigator = Navigator.of(context, rootNavigator: false);
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );
        try {
          task = await provider.getDayTask(taskId);
        } finally {
          if (context.mounted && navigator.canPop()) {
            navigator.pop();
          }
        }
      }

      if (context.mounted) {
        if (task != null) {
          context.pushNamed('dayScheduleScreen');
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            final activeContext =
                AppRoutes.router.routerDelegate.navigatorKey.currentContext;
            if (activeContext != null && activeContext.mounted) {
              await DayTaskFeedbackAddDialog.show(
                activeContext,
                task: task!,
                selectedDate: DateTime.now(),
              );
            }
          });
        } else {
          context.pushNamed('dayScheduleScreen');
        }
      }
    } catch (e) {
      logE('Error launching day task feedback directly: $e');
      if (context.mounted) {
        context.pushNamed('dayScheduleScreen');
      }
    }
  }

  static Future<void> _openWeeklyTaskFeedbackDirectly(
    BuildContext context,
    String taskId,
  ) async {
    try {
      final provider = context.read<WeekTaskProvider>();
      WeekTaskModel? task = provider.tasks.cast<WeekTaskModel?>().firstWhere(
        (t) => t?.id == taskId,
        orElse: () => null,
      );

      if (task == null) {
        final navigator = Navigator.of(context, rootNavigator: false);
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );
        try {
          task = await provider.getTaskByIdAsync(taskId);
        } finally {
          if (context.mounted && navigator.canPop()) {
            navigator.pop();
          }
        }
      }

      if (context.mounted) {
        if (task != null) {
          context.pushNamed('weeklyScheduleScreen');
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            final activeContext =
                AppRoutes.router.routerDelegate.navigatorKey.currentContext;
            if (activeContext != null && activeContext.mounted) {
              await WeeklyFeedbackAddDialog.show(
                activeContext,
                task: task!,
                selectedDate: DateTime.now(),
              );
            }
          });
        } else {
          context.pushNamed('weeklyScheduleScreen');
        }
      }
    } catch (e) {
      logE('Error launching weekly task feedback directly: $e');
      if (context.mounted) {
        context.pushNamed('weeklyScheduleScreen');
      }
    }
  }

  static Future<void> _openLongGoalFeedbackDirectly(
    BuildContext context,
    String goalId,
  ) async {
    try {
      final provider = context.read<LongGoalsProvider>();
      LongGoalModel? goal = provider.goals.cast<LongGoalModel?>().firstWhere(
        (g) => g?.id == goalId || g?.goalId == goalId,
        orElse: () => null,
      );

      if (goal == null) {
        final navigator = Navigator.of(context, rootNavigator: false);
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );
        try {
          goal = await provider.getLongGoal(goalId);
        } finally {
          if (context.mounted && navigator.canPop()) {
            navigator.pop();
          }
        }
      }

      if (context.mounted) {
        if (goal != null) {
          context.pushNamed('longGoalsHomeScreen');
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final activeContext =
                AppRoutes.router.routerDelegate.navigatorKey.currentContext;
            if (activeContext != null && activeContext.mounted) {
              LongGoalsOptionsMenu.navigateToAddFeedback(
                activeContext,
                goal!,
                date: DateTime.now(),
              );
            }
          });
        } else {
          context.pushNamed('longGoalsHomeScreen');
        }
      }
    } catch (e) {
      logE('Error launching long goal feedback directly: $e');
      if (context.mounted) {
        context.pushNamed('longGoalsHomeScreen');
      }
    }
  }
}
