import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../notifications/notifications_screen.dart';
import '../../widgets/logger.dart';
import '../utils/deep_link_service.dart';
import '../../user_settings/providers/settings_provider.dart';
import '../Mode/navigation_bar_type.dart';

// --- Chat -------------------------------------------------------
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import '../../features/analytics/competition/screens/competition_overview_screen.dart';
import '../../features/analytics/competition/screens/competition_detail_screen.dart';
import '../../features/analytics/competition/screens/my_competition_data_screen.dart';
import '../../features/chats/screens/conversation/chat_conversation_screen.dart';
import '../../features/chats/screens/conversation/chat_dispatcher_screen.dart';
import '../../features/calling/screens/call_screen.dart';
import '../../features/calling/screens/group_call_screen.dart';
import '../../features/chats/screens/create/broadcast/create_broadcast_channel_screen.dart';
import '../../features/chats/screens/conversation/secret_vault_screen.dart';
import '../../features/chats/screens/moderation/community_preview_screen.dart';
import '../../features/chats/screens/create/community/create_community_screen.dart';
import '../../features/chats/screens/moderation/discover_communities_screen.dart';
import '../../features/chats/screens/create/group/create_group_screen.dart';
import '../../features/chats/screens/create/group/group_permissions_screen.dart';
import '../../features/chats/screens/home/chat_hub_screen.dart';
import '../../features/chats/screens/home/archived_chats_screen.dart';
import '../../features/chats/screens/create/community/community_permissions_screen.dart';
import '../../features/chats/screens/moderation/blocked_users_screen.dart';
import '../../features/chats/screens/moderation/blocked_chats_screen.dart';
import '../../features/chats/screens/moderation/report_user_screen.dart';
import '../../features/chats/screens/moderation/reported_content_screen.dart';
import '../../features/chats/screens/profile/new_chat_screen.dart';

import '../../features/chats/screens/info/chat_members_screen.dart';
import '../../features/chats/screens/info/chat_theme_screen.dart';
import '../../features/chats/screens/info/chat_wallpaper_screen.dart';

import '../../features/chats/screens/search/in_chat_search_screen.dart';
import '../../features/chats/screens/search/chat_search_filters_screen.dart';
import '../../features/chats/screens/search/global_search_screen.dart';
import '../../features/chats/screens/invites/qr_code_screen.dart';
import '../../features/chats/screens/invites/qr_scanner_screen.dart';
import '../../features/chats/screens/moderation/moderation_queue_screen.dart';

// CHAT SHARED CONTENT SCREENS
import '../../features/chats/screens/media/chat_shared_content_screen.dart';

// ─── Reward ─────────────────────────────────────────────────────
import 'package:time_chart/reward_tags/reward_scratch_card.dart';

// ─── Analytics ──────────────────────────────────────────────────
import '../../features/analytics/dashboard/screens/dashboard_home_screen.dart';
import '../../features/analytics/dashboard/screens/overview_detail_screen.dart';
import '../../features/analytics/dashboard/screens/today_detail_screen.dart';
import '../../features/analytics/dashboard/screens/active_items_detail_screen.dart';
import '../../features/analytics/dashboard/screens/progress_history_detail_screen.dart';
import '../../features/analytics/dashboard/screens/category_stats_detail_screen.dart';
import '../../features/analytics/dashboard/screens/streaks_detail_screen.dart';
import '../../features/analytics/dashboard/screens/mood_detail_screen.dart';
import '../../features/analytics/dashboard/screens/rewards_detail_screen.dart';
import '../../features/analytics/dashboard/screens/weekly_history_detail_screen.dart';
import '../../features/analytics/dashboard/screens/recent_activity_detail_screen.dart';
import '../../features/analytics/leaderboard/screens/stats_screen.dart';
import '../../features/analytics/mentoring/screens/mentoring_hub_screen.dart';
import '../../features/analytics/mentoring/models/mentorship_model.dart';
import '../../features/analytics/mentoring/screens/access_settings_screen.dart';
import '../../features/analytics/mentoring/screens/incoming_requests_screen.dart';
import '../../features/analytics/mentoring/screens/my_mentees_screen.dart';
import '../../features/analytics/mentoring/screens/my_mentors_screen.dart';
import '../../features/analytics/mentoring/screens/outgoing_requests_screen.dart';
import '../../features/analytics/mentoring/screens/view_mentee_screen.dart';
// ─── Personal Tasks ─────────────────────────────────────────────
import '../../features/personal/task_model/week_task/screens/week_task_detail_screen.dart';
import '../../features/personal/task_model/day_tasks/screens/day_task_detail_screen.dart';
import '../../features/personal/task_model/day_tasks/screens/day_schedule_screen.dart';
import '../../features/personal/task_model/day_tasks/models/day_task_model.dart';
import '../../features/personal/task_model/week_task/screens/weekly_schedule_screen.dart';
import '../../features/personal/task_model/week_task/screens/add_edit_weekly_task_screen.dart';
import '../../features/personal/task_model/week_task/models/week_task_model.dart';
import '../../features/personal/task_model/long_goal/screens/add_edit_long_goal_screen.dart';
import '../../features/personal/task_model/long_goal/screens/long_goals_home_screen.dart';
import '../../features/personal/task_model/long_goal/screens/long_goal_detail_screen.dart';
import '../../features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import '../../features/personal/task_model/week_task/providers/week_task_provider.dart';
import '../../features/personal/task_model/day_tasks/providers/day_task_provider.dart';

// ─── Bucket ─────────────────────────────────────────────────────
import '../../features/personal/bucket_model/screen/add_edit_bucket_screen.dart';
import '../../features/personal/bucket_model/screen/bucket_detail_screen.dart';
import '../../features/personal/bucket_model/screen/bucket_list_screen.dart';
import '../../features/personal/bucket_model/models/bucket_model.dart';
import '../../features/personal/bucket_model/providers/bucket_provider.dart';

// ─── Diary ──────────────────────────────────────────────────────
import '../../features/personal/diary_model/screens/diary_dashboard_screen.dart';
import '../../features/personal/diary_model/screens/diary_list_screen.dart';
import '../../features/personal/diary_model/screens/diary_entry_screen.dart';

// ─── Social ─────────────────────────────────────────────────────
import '../../features/social/saves/screens/saved_posts_screen.dart';
import '../../features/personal/diary_model/screens/diary_entry_detail_screen.dart';
import '../../features/personal/diary_model/models/diary_entry_model.dart';

// ─── Profile ────────────────────────────────────────────────────
import '../../user_profile/create_edit_profile/profile_models.dart';
import '../../user_profile/create_edit_profile/profile_onboarding.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../user_profile/view_profile/screens/search_page.dart';
import '../../user_profile/view_profile/screens/user_profile_screen.dart';
import '../../user_profile/view_profile/screens/user_post_feed.dart';
import '../../user_settings/screens/settings_screen.dart';
import '../../user_settings/screens/all_plans_screen.dart';
import '../../user_settings/screens/feedback_screen.dart';
import '../../user_settings/screens/about_screen.dart';
import '../../user_settings/screens/terms_and_conditions_screen.dart';

// ─── Social ─────────────────────────────────────────────────────
import '../../features/social/comments/bottom_sheets/comments_bottom_sheet.dart';
import '../../features/social/create_post/screens/create_post_screen.dart';
import '../../features/social/create_post/screens/post_bgdw_screen.dart';
import '../../features/social/views/bottom_sheets/post_analytics_bottom_sheet.dart';
import '../../features/social/views/bottom_sheets/recent_viewers_bottom_sheet.dart';
import '../../features/social/follow/widgets/followers_screen.dart';
import '../../features/social/follow/widgets/following_screen.dart';

// ─── Core / Config ──────────────────────────────────────────────
import '../../core/Mode/mode_bottom_sheet.dart';
import '../../Authentication/screens/signin_screen.dart';
import '../../Authentication/screens/signup_screen.dart';
import '../../Authentication/screens/forgot_password_screen.dart';
import '../../Authentication/screens/new_password_screen.dart';
import '../../Authentication/widgets/auth_navigation_helper.dart';
import '../../config/splash_screen.dart';
import '../navigation/personal_nav.dart';
import '../navigation/social_nav.dart';
import '../../media_utility/media_display.dart';
import 'package:time_chart/features/nova_chat_bot/screens/ai_chat_screen.dart';
import 'package:time_chart/features/time_promo/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart';
import 'package:time_chart/features/time_promo/Timekeeper/screens/timekeeper_home_screen.dart';
import 'package:time_chart/features/time_promo/pomodoro/screens/pomodoro_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class AppRoutes {
  static const mainNavigation = 'personalNav';

  /// Resolves any normalized app route path to its corresponding widget screen.
  static Widget? resolveAppPathToWidget(String path) {
    final uri = Uri.tryParse(path);
    if (uri == null) return null;
    final segments = uri.pathSegments;
    if (segments.isEmpty) return null;

    final action = segments[0].toLowerCase();
    final id = segments.length > 1 ? segments[1] : '';

    switch (action) {
      case 'post':
      case 'postdetail':
        return PostDeepLinkLoader(postId: id);
      case 'profile':
      case 'otheruserprofilescreen':
      case 'verify':
        final effectiveId = id.trim().isNotEmpty
            ? id.trim()
            : (Supabase.instance.client.auth.currentUser?.id ?? '');
        return UserProfileScreen(userId: effectiveId);
      case 'task':
        return TaskDeepLinkLoader(taskId: id);
      case 'goal':
        return GoalDeepLinkLoader(goalId: id);
      case 'bucket':
        return BucketDeepLinkLoader(bucketId: id);
      case 'diary':
        return DiaryDeepLinkLoader(diaryId: id);
      case 'join':
        return CommunityPreviewScreen(communityId: id);
      case 'shared':
        if (segments.length >= 3) {
          return SharedItemDeepLinkDispatcher(
            postType: segments[1],
            itemId: segments[2],
          );
        }
        return null;
      case 'squad':
        return const AllPlansScreen();
      case 'reset-password':
      case 'reset-password-new':
        return const NewPasswordScreen();
      case 'aichat':
      case 'ai_chat':
      case 'ai':
        return const AiChatScreen();
      case 'create-post':
      case 'createpost':
      case 'edit-post':
      case 'editpost':
        return CreatePostScreen(
          currentUserId: Supabase.instance.client.auth.currentUser?.id ?? '',
        );
      default:
        return null;
    }
  }

  static ({PostModel? editPost, String currentUserId}) _extractPostRouteData(
    dynamic extra,
  ) {
    PostModel? editPost;
    String? currentUserId;
    if (extra is FeedPost) {
      editPost = extra.post;
      currentUserId = editPost.userId;
    } else if (extra is PostModel) {
      editPost = extra;
      currentUserId = editPost.userId;
    } else if (extra is Map) {
      final dynamic postRaw = extra['post'] ?? extra['editPost'];
      if (postRaw is FeedPost) {
        editPost = postRaw.post;
      } else if (postRaw is PostModel) {
        editPost = postRaw;
      }
      currentUserId = extra['currentUserId'] as String?;
    }
    currentUserId ??=
        editPost?.userId ?? Supabase.instance.client.auth.currentUser?.id ?? '';
    return (editPost: editPost, currentUserId: currentUserId);
  }

  static final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    errorBuilder: (context, state) {
      logI('AppRoutes errorBuilder: uri=${state.uri}, error=${state.error}');
      final resolvedWidget =
          DeepLinkService.resolveUriToWidget(state.uri) ??
          resolveAppPathToWidget(state.uri.toString());
      if (resolvedWidget != null) {
        logI('AppRoutes errorBuilder resolved widget for: ${state.uri}');
        return resolvedWidget;
      }
      return _buildNotFoundScaffold(context, state);
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/splash'),

      // ============================================================
      // SPLASH
      // ============================================================
      GoRoute(
        path: '/splash',
        name: 'splash',
        pageBuilder: (context, state) => _fadePage(state, const SplashScreen()),
      ),

      // ============================================================
      // AUTH ROUTES
      // ============================================================
      GoRoute(
        path: '/signIn',
        name: 'signIn',
        pageBuilder: (context, state) => _fadePage(state, const SignInScreen()),
      ),
      GoRoute(
        path: '/signUp',
        name: 'signUp',
        pageBuilder: (context, state) => _fadePage(state, const SignUpScreen()),
      ),
      GoRoute(
        path: '/forgotPassword',
        name: 'forgotPassword',
        pageBuilder: (context, state) =>
            _fadePage(state, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: '/reset-password',
        name: 'resetPassword',
        pageBuilder: (context, state) =>
            _fadePage(state, const NewPasswordScreen()),
      ),
      GoRoute(
        path: '/reset-password-new',
        name: 'resetPasswordNew',
        pageBuilder: (context, state) =>
            _fadePage(state, const NewPasswordScreen()),
      ),

      // ============================================================
      // NOVA AI CHAT (Zero-API Unlimited On-Device)
      // ============================================================
      GoRoute(
        path: '/aiChat',
        name: 'aiChat',
        pageBuilder: (context, state) {
          final prompt = state.extra as String?;
          return _fadePage(state, AiChatScreen(initialPrompt: prompt));
        },
      ),

      // ============================================================
      // PROFILE ONBOARDING
      // ============================================================
      GoRoute(
        path: '/profile/create',
        name: 'profileCreate',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          final initialStep = extra?['initialStep'] as int? ?? 0;
          return ProfileOnboardingScreen.create(
            initialStep: initialStep,
            onComplete: () {
              context.read<SettingsProvider>().setNavigationBarType(
                NavigationBarType.personal,
              );
              context.goNamed('personalNav');
            },
          );
        },
      ),
      GoRoute(
        path: '/profile/edit',
        name: 'profileEdit',
        builder: (context, state) {
          final profile = state.extra is UserProfile
              ? state.extra as UserProfile
              : null;
          final profileProvider = context.read<ProfileProvider>();
          final effectiveProfile =
              profile ??
              profileProvider.currentProfile ??
              profileProvider.myProfile;
          return ProfileOnboardingScreen(
            mode: ProfileOnboardingMode.edit,
            existingProfile: effectiveProfile,
            onComplete: () => context.pop(),
          );
        },
      ),

      // ============================================================
      // CREATE & EDIT POST (Top-level shortcuts)
      // ============================================================
      GoRoute(
        path: '/create-post',
        name: 'createPostTop',
        pageBuilder: (context, state) {
          final extracted = _extractPostRouteData(state.extra);
          return _slidePage(
            state,
            CreatePostScreen(
              currentUserId: extracted.currentUserId,
              editPost: extracted.editPost,
            ),
          );
        },
      ),
      GoRoute(
        path: '/createPost',
        redirect: (context, state) => '/create-post',
      ),
      GoRoute(
        path: '/edit-post/:postId',
        name: 'editPostTop',
        pageBuilder: (context, state) {
          final extracted = _extractPostRouteData(state.extra);
          return _slidePage(
            state,
            CreatePostScreen(
              currentUserId: extracted.currentUserId,
              editPost: extracted.editPost,
            ),
          );
        },
      ),
      GoRoute(
        path: '/editPost/:postId',
        redirect: (context, state) =>
            '/edit-post/${state.pathParameters['postId']}',
      ),

      // ============================================================
      // PERSONAL NAVIGATION (Main Entry)
      // ============================================================
      GoRoute(
        path: '/personalNav',
        name: 'personalNav',
        pageBuilder: (context, state) => _slidePage(state, const PersonalNav()),
        routes: [
          // ────────────────────────────────────
          // ANALYTICS / DASHBOARD
          // ────────────────────────────────────
          GoRoute(
            path: 'CompetitionOverviewScreen',
            name: 'competitionOverviewScreen',
            builder: (context, state) => const CompetitionOverviewScreen(),
          ),
          GoRoute(
            path: 'CompetitionDetailScreen/:competitorId',
            name: 'competitionDetailScreen',
            builder: (context, state) {
              final competitorId = state.pathParameters['competitorId']!;
              final extra = state.extra as Map<String, dynamic>?;
              final competitorName = extra?['competitorName'] as String?;
              return CompetitionDetailScreen(
                competitorId: competitorId,
                competitorName: competitorName,
              );
            },
          ),
          GoRoute(
            path: 'MyCompetitionDataScreen',
            name: 'myCompetitionDataScreen',
            builder: (context, state) => const MyCompetitionDataScreen(),
          ),
          GoRoute(
            path: 'postDetail',
            name: 'postDetail',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              final post = extra?['post'] as FeedPost?;
              if (post == null) {
                return const Scaffold(
                  body: Center(child: Text('Post not found')),
                );
              }
              return UserPostFeedScreen(
                userId: post.post.userId,
                initialPostId: post.post.id,
                preloadedPosts: [post.post],
              );
            },
          ),
          GoRoute(
            path: 'userPostFeed',
            name: 'userPostFeed',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              final userId = extra?['userId'] as String? ?? '';
              final initialIndex = extra?['initialIndex'] as int? ?? 0;
              final initialPostId = extra?['initialPostId'] as String?;
              final preloadedPosts =
                  extra?['preloadedPosts'] as List<PostModel>?;
              final title = extra?['title'] as String?;
              final tabType = extra?['tabType'] as String?;

              logI(
                'AppRoutes: Building userPostFeed route - userId: $userId, initialIndex: $initialIndex, initialPostId: $initialPostId, preloadedCount: ${preloadedPosts?.length}, tabType: $tabType',
              );

              return UserPostFeedScreen(
                userId: userId,
                initialIndex: initialIndex,
                initialPostId: initialPostId,
                preloadedPosts: preloadedPosts,
                title: title,
                tabType: tabType,
              );
            },
          ),
          GoRoute(
            path: 'savedItems',
            name: 'savedItems',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              final userId = extra?['userId'] as String?;
              final initialCollection = extra?['initialCollection'] as String?;
              return SavedPostsScreen(
                userId: userId ?? '',
                initialCollection: initialCollection,
              );
            },
          ),
          GoRoute(
            path: 'DashboardScreen',
            name: 'dashboardScreen',
            builder: (context, state) => const DashboardHomeScreen(),
          ),
          GoRoute(
            path: 'overviewDetail',
            name: 'overviewDetail',
            builder: (context, state) => const OverviewDetailScreen(),
          ),
          GoRoute(
            path: 'todayDetail',
            name: 'todayDetail',
            builder: (context, state) => const TodayDetailScreen(),
          ),
          GoRoute(
            path: 'activeItemsDetail',
            name: 'activeItemsDetail',
            builder: (context, state) => const ActiveItemsDetailScreen(),
          ),
          GoRoute(
            path: 'progressDetail',
            name: 'progressDetail',
            builder: (context, state) => const ProgressHistoryDetailScreen(),
          ),
          GoRoute(
            path: 'categoryStatsDetail',
            name: 'categoryStatsDetail',
            builder: (context, state) => const CategoryStatsDetailScreen(),
          ),
          GoRoute(
            path: 'streaksDetail',
            name: 'streaksDetail',
            builder: (context, state) => const StreaksDetailScreen(),
          ),
          GoRoute(
            path: 'moodDetail',
            name: 'moodDetail',
            builder: (context, state) => const MoodDetailScreen(),
          ),
          GoRoute(
            path: 'rewardsDetail',
            name: 'rewardsDetail',
            builder: (context, state) => const RewardsDetailScreen(),
          ),
          GoRoute(
            path: 'weeklyHistoryDetail',
            name: 'weeklyHistoryDetail',
            builder: (context, state) => const WeeklyHistoryDetailScreen(),
          ),
          GoRoute(
            path: 'recentActivityDetail',
            name: 'recentActivityDetail',
            builder: (context, state) => const RecentActivityDetailScreen(),
          ),
          GoRoute(
            path: 'MentoringHubScreen',
            name: 'mentoringHubScreen',
            builder: (context, state) => const MentoringHubScreen(),
          ),
          GoRoute(
            path: 'MenteeAccessSettingsScreen',
            name: 'menteeAccessSettingsScreen',
            builder: (context, state) {
              final connection = state.extra is MentorshipConnection
                  ? state.extra as MentorshipConnection
                  : null;
              if (connection != null) {
                return AccessSettingsScreen(connection: connection);
              }
              return const MyMentorsScreen();
            },
          ),
          GoRoute(
            path: 'IncomingMentorshipRequestsScreen',
            name: 'incomingMentorshipRequestsScreen',
            builder: (context, state) => const IncomingRequestsScreen(),
          ),
          GoRoute(
            path: 'MyMenteesScreen',
            name: 'myMenteesScreen',
            builder: (context, state) => const MyMenteesScreen(),
          ),
          GoRoute(
            path: 'MyMentorsScreen',
            name: 'myMentorsScreen',
            builder: (context, state) => const MyMentorsScreen(),
          ),
          GoRoute(
            path: 'OutgoingMentorshipRequestsScreen',
            name: 'outgoingMentorshipRequestsScreen',
            builder: (context, state) => const OutgoingRequestsScreen(),
          ),
          GoRoute(
            path: 'ViewMenteeScreen/:connectionId',
            name: 'viewMenteeScreen',
            builder: (context, state) {
              final connection = state.extra as MentorshipConnection?;
              if (connection != null) {
                return ViewMenteeScreen(connection: connection);
              }
              return const MyMenteesScreen();
            },
          ),
          GoRoute(
            path: 'StatsScreen',
            name: 'statsScreen',
            builder: (context, state) => const LeaderboardScreen(),
          ),

          // ────────────────────────────────────
          // DAY & WEEK TASKS
          // ────────────────────────────────────
          GoRoute(
            path: 'DayScheduleScreen',
            name: 'dayScheduleScreen',
            builder: (context, state) => const DayScheduleScreen(),
          ),
          GoRoute(
            path: 'WeeklyScheduleScreen',
            name: 'weeklyScheduleScreen',
            builder: (context, state) => const WeeklyScheduleScreen(),
          ),
          GoRoute(
            path: 'addWeeklyTask',
            name: 'addWeeklyTask',
            builder: (context, state) {
              final extra = state.extra;
              WeekTaskModel? existingTask;
              if (extra is Map<String, dynamic>) {
                existingTask = extra['existingTask'] as WeekTaskModel?;
              } else if (extra is WeekTaskModel) {
                existingTask = extra;
              }
              return AddEditWeeklyTaskScreen(existingTask: existingTask);
            },
          ),
          GoRoute(
            path: 'day-task/:taskId',
            name: 'dayTaskDetailScreen',
            builder: (context, state) {
              final taskId = state.pathParameters['taskId']!;
              DayTaskModel? taskExtra;
              if (state.extra is DayTaskModel) {
                taskExtra = state.extra as DayTaskModel;
              } else if (state.extra is Map<String, dynamic>) {
                try {
                  taskExtra = DayTaskModel.fromJson(
                    state.extra as Map<String, dynamic>,
                  );
                } catch (_) {}
              }

              return _DayTaskRouteLoader(
                taskId: taskId,
                initialTask: taskExtra,
              );
            },
          ),
          GoRoute(
            path: 'week-task/:taskId',
            name: 'weekTaskDetailScreen',
            builder: (context, state) {
              final taskId = state.pathParameters['taskId']!;
              WeekTaskModel? taskExtra;
              if (state.extra is WeekTaskModel) {
                taskExtra = state.extra as WeekTaskModel;
              } else if (state.extra is Map<String, dynamic>) {
                try {
                  taskExtra = WeekTaskModel.fromJson(
                    state.extra as Map<String, dynamic>,
                  );
                } catch (_) {}
              }

              return _WeekTaskRouteLoader(
                taskId: taskId,
                initialTask: taskExtra,
              );
            },
          ),

          // ────────────────────────────────────
          // LONG GOALS
          // ────────────────────────────────────
          GoRoute(
            path: 'LongGoalsHomeScreen',
            name: 'longGoalsHomeScreen',
            builder: (context, state) => const LongGoalsHomeScreen(),
          ),
          GoRoute(
            path: 'AddEditLongGoalScreen',
            name: 'AddEditLongGoalScreen',
            builder: (context, state) {
              LongGoalModel? initialGoal;
              if (state.extra is LongGoalModel) {
                initialGoal = state.extra as LongGoalModel;
              } else if (state.extra is Map<String, dynamic>) {
                try {
                  initialGoal = LongGoalModel.fromJson(
                    state.extra as Map<String, dynamic>,
                  );
                } catch (_) {}
              }
              return AddEditLongGoalScreen(initialGoal: initialGoal);
            },
          ),
          GoRoute(
            path: 'LongGoalDetailScreen/:goalId',
            name: 'longGoalDetailScreen',
            builder: (context, state) {
              final goalId = state.pathParameters['goalId']!;
              LongGoalModel? goalExtra;
              if (state.extra is LongGoalModel) {
                goalExtra = state.extra as LongGoalModel;
              } else if (state.extra is Map<String, dynamic>) {
                try {
                  goalExtra = LongGoalModel.fromJson(
                    state.extra as Map<String, dynamic>,
                  );
                } catch (_) {}
              }

              return _LongGoalRouteLoader(
                goalId: goalId,
                initialGoal: goalExtra,
              );
            },
          ),

          GoRoute(
            path: 'diary-entry/:entryId',
            name: 'diaryEntryDetailScreen',
            builder: (context, state) {
              final entryId = state.pathParameters['entryId']!;
              DiaryEntryModel? entry;
              if (state.extra is DiaryEntryModel) {
                entry = state.extra as DiaryEntryModel;
              } else if (state.extra is Map<String, dynamic>) {
                try {
                  entry = DiaryEntryModel.fromJson(
                    state.extra as Map<String, dynamic>,
                  );
                } catch (_) {}
              }
              return DiaryEntryDetailScreen(entryId: entryId, entry: entry);
            },
          ),

          // ────────────────────────────────────
          // BUCKETS
          // ────────────────────────────────────
          GoRoute(
            path: 'AddEditBucketScreen',
            name: 'AddEditBucketScreen',
            builder: (context, state) => const AddEditBucketScreen(),
          ),
          GoRoute(
            path: 'AddEditBucketScreen/:bucketId',
            name: 'editBucketPage',
            builder: (context, state) {
              final bucketId = state.pathParameters['bucketId']!;
              final initialBucket = state.extra is BucketModel
                  ? state.extra as BucketModel
                  : null;
              return AddEditBucketScreen(
                bucketId: bucketId,
                initialBucket: initialBucket,
              );
            },
          ),
          GoRoute(
            path: 'BucketListScreen',
            name: 'bucketListScreen',
            builder: (context, state) => const BucketListScreen(),
          ),
          GoRoute(
            path: 'BucketDetailScreen',
            builder: (context, state) => const BucketListScreen(),
          ),
          GoRoute(
            path: 'BucketDetailScreen/:bucketId',
            name: 'bucketDetailScreen',
            builder: (context, state) {
              final bucketId = state.pathParameters['bucketId']!;
              BucketModel? extraBucket;
              if (state.extra is BucketModel) {
                extraBucket = state.extra as BucketModel;
              } else if (state.extra is Map<String, dynamic>) {
                try {
                  extraBucket = BucketModel.fromJson(
                    state.extra as Map<String, dynamic>,
                  );
                } catch (_) {}
              }
              return _BucketRouteLoader(
                bucketId: bucketId,
                initialBucket: extraBucket,
              );
            },
          ),

          // ────────────────────────────────────
          // CHAT — HOME SCREENS
          // ────────────────────────────────────
          GoRoute(
            path: 'ChatHubScreen',
            name: 'chatHubScreen',
            builder: (context, state) => const ChatHubScreen(),
          ),
          GoRoute(
            path: 'GroupHomeScreen',
            name: 'groupHomeScreen',
            builder: (context, state) =>
                const ChatHubScreen(initialTab: ChatHubTab.groups),
          ),
          GoRoute(
            path: 'CommunityHomeScreen',
            name: 'communityHomeScreen',
            builder: (context, state) =>
                const ChatHubScreen(initialTab: ChatHubTab.communities),
          ),
          GoRoute(
            path: 'ArchivedChatsScreen',
            name: 'archivedChatsScreen',
            builder: (context, state) => const ArchivedChatsScreen(),
          ),

          // ────────────────────────────────────
          // CHAT — CONVERSATIONS
          // ────────────────────────────────────
          GoRoute(
            path: 'NewChatScreen',
            name: 'newChatScreen',
            builder: (context, state) => const NewChatScreen(),
          ),
          GoRoute(
            path: 'ChatConversationScreen/:chatId',
            name: 'chatConversationScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatConversationScreen(
                chatId: chatId,
                initialTargetMessageId: extra?['targetMessageId'] as String?,
                onTapSharedDayTasks: () => context.pushNamed(
                  'chatSharedDayTasksScreen',
                  pathParameters: {'chatId': chatId},
                ),
              );
            },
          ),
          GoRoute(
            path: 'PersonalChatScreen/:chatId',
            name: 'personalChatScreen',
            redirect: (context, state) =>
                '/personalNav/ChatConversationScreen/${state.pathParameters['chatId']}',
          ),
          GoRoute(
            path: 'CommunityChatScreen/:chatId',
            name: 'communityChatScreen',
            redirect: (context, state) =>
                '/personalNav/ChatConversationScreen/${state.pathParameters['chatId']}',
          ),
          GoRoute(
            path: 'GroupChatScreen/:chatId',
            name: 'groupChatScreen',
            redirect: (context, state) =>
                '/personalNav/ChatConversationScreen/${state.pathParameters['chatId']}',
          ),

          GoRoute(
            path: 'ChatRoomScreen/:chatId',
            name: 'chatRoomScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              return ChatDispatcherScreen(chatId: chatId);
            },
          ),
          GoRoute(
            path: 'CallScreen',
            name: 'callScreen',
            builder: (context, state) => const CallScreen(),
          ),
          GoRoute(
            path: 'GroupCallScreen',
            name: 'groupCallScreen',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return GroupCallScreen(
                callTitle: extra?['callTitle'] as String? ?? 'Group Call',
                channelId: extra?['channelId'] as String? ?? 'group_channel',
                isHost: extra?['isHost'] as bool? ?? true,
                isVideo: extra?['isVideo'] as bool? ?? true,
                initialParticipants:
                    extra?['initialParticipants']
                        as List<GroupCallParticipant>?,
                currentUserId: extra?['currentUserId'] as String?,
                currentUserName: extra?['currentUserName'] as String?,
                currentUserAvatar: extra?['currentUserAvatar'] as String?,
              );
            },
          ),

          // ────────────────────────────────────
          // CHAT — MEMBERS & USERS
          // ────────────────────────────────────
          GoRoute(
            path: 'InChatSearchScreen/:chatId',
            name: 'inChatSearchScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final chatName = state.uri.queryParameters['chatName'];
              return InChatSearchScreen(chatId: chatId, chatName: chatName);
            },
          ),
          GoRoute(
            path: 'ChatSearchFiltersScreen',
            name: 'chatSearchFiltersScreen',
            builder: (context, state) => const ChatSearchFiltersScreen(),
          ),
          GoRoute(
            path: 'SearchUsersScreen',
            name: 'searchUsersScreen',
            builder: (context, state) => const GlobalSearchScreen(),
          ),
          GoRoute(
            path: 'ReportedContentScreen',
            name: 'reportedContentScreen',
            builder: (context, state) => const ReportedContentScreen(),
          ),
          GoRoute(
            path: 'BlockedUsersScreen',
            name: 'blockedUsersScreen',
            builder: (context, state) => const BlockedUsersScreen(),
          ),
          GoRoute(
            path: 'BlockedChatsScreen',
            name: 'blockedChatsScreen',
            builder: (context, state) => const BlockedChatsScreen(),
          ),
          GoRoute(
            path: 'ModerationQueueScreen',
            name: 'moderationQueueScreen',
            builder: (context, state) => const ModerationQueueScreen(),
          ),

          // ────────────────────────────────────
          // CHAT — INVITES
          // ────────────────────────────────────
          // Removed redundant invitesScreen
          GoRoute(
            path: 'QrCodeScreen/:chatId',
            name: 'qrCodeScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              return QrCodeScreen(chatId: chatId);
            },
          ),
          GoRoute(
            path: 'QrScannerScreen',
            name: 'qrScannerScreen',
            builder: (context, state) => const QrScannerScreen(),
          ),

          // ────────────────────────────────────
          // CHAT — CONTENT (Pinned, Shared, etc.)
          // ────────────────────────────────────

          // ────────────────────────────────────
          // CHAT — MEDIA & SHARED CONTENT
          // ────────────────────────────────────
          // Shared Content sub-routes consolidated here
          GoRoute(
            path: 'ChatSharedContentScreen/:chatId',
            name: 'chatSharedContentScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: extra?['initialIndex'] as int? ?? 0,
              );
            },
          ),
          GoRoute(
            path: 'ChatMediaScreen/:chatId',
            name: 'chatMediaScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 0,
              );
            },
          ),
          GoRoute(
            path: 'ChatDocumentsScreen/:chatId',
            name: 'chatDocumentsScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 1,
              );
            },
          ),
          GoRoute(
            path: 'ChatLinksScreen/:chatId',
            name: 'chatLinksScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 2,
              );
            },
          ),
          GoRoute(
            path: 'ChatSharedBucketsScreen/:chatId',
            name: 'chatSharedBucketsScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 3,
              );
            },
          ),
          GoRoute(
            path: 'ChatSharedDiariesScreen/:chatId',
            name: 'chatSharedDiariesScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 3,
              );
            },
          ),
          GoRoute(
            path: 'ChatSharedPostsScreen/:chatId',
            name: 'chatSharedPostsScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 3,
              );
            },
          ),
          GoRoute(
            path: 'ChatSharedDayTasksScreen/:chatId',
            name: 'chatSharedDayTasksScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 3,
              );
            },
          ),
          GoRoute(
            path: 'ChatSharedWeekTasksScreen/:chatId',
            name: 'chatSharedWeekTasksScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 3,
              );
            },
          ),
          GoRoute(
            path: 'ChatSharedGoalsScreen/:chatId',
            name: 'chatSharedGoalsScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              final extra = state.extra as Map<String, dynamic>?;
              return ChatSharedContentScreen(
                chatId: chatId,
                chatName: extra?['chatName'],
                initialIndex: 3,
              );
            },
          ),
          // This entire section was redundant and is now consolidated above or removed

          // ────────────────────────────────────
          // CHAT — DATA MANAGEMENT
          // ────────────────────────────────────

          // ────────────────────────────────────
          // CHAT — MODERATION
          // ────────────────────────────────────
          GoRoute(
            path: 'CommunityRulesPage/:communityId',
            name: 'communityRulesPage',
            builder: (context, state) {
              return CommunityPermissionsScreen(
                communityId: state.pathParameters['communityId'],
              );
            },
          ),
          GoRoute(
            path: 'GroupRulesScreen/:groupId',
            name: 'groupRulesScreen',
            builder: (context, state) {
              return GroupPermissionsScreen(
                groupId: state.pathParameters['groupId'],
              );
            },
          ),
          GoRoute(
            path: 'ReportContentScreen',
            name: 'reportContentScreen',
            builder: (context, state) {
              return ReportedContentScreen(
                // type: extra?['type'] as ReportType? ?? ReportType.message, // Assuming type is not used or different
                // Fixed args based on what works likely
              );
            },
          ),

          // ────────────────────────────────────
          // CHAT — MODERATION
          // ────────────────────────────────────
          GoRoute(
            path: 'ReportUserScreen',
            name: 'reportUserScreen',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return ReportUserScreen(
                userId:
                    extra?['userId'] as String? ??
                    extra?['targetId'] as String? ??
                    '',
                userName:
                    extra?['userName'] as String? ??
                    extra?['targetName'] as String?,
                userAvatar: extra?['userAvatar'] as String?,
                chatId: extra?['chatId'] as String?,
                reportedContent: extra?['reportedContent'] as String?,
                messageId: extra?['messageId'] as String?,
                reportType: extra?['reportType'] as String?,
              );
            },
          ),

          // ────────────────────────────────────
          // CHAT — CREATE GROUP / COMMUNITY
          // ────────────────────────────────────
          GoRoute(
            path: 'CreateGroupScreen',
            name: 'createGroupScreen',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return CreateGroupScreen(
                existingGroup: extra?['existingGroup'] as ChatModel?,
              );
            },
          ),
          GoRoute(
            path: 'CreateCommunityScreen',
            name: 'createCommunityScreen',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return CreateCommunityScreen(
                existingCommunity: extra?['existingCommunity'] as ChatModel?,
              );
            },
          ),
          GoRoute(
            path: 'CreateBroadcastChannelScreen',
            name: 'createBroadcastChannelScreen',
            builder: (context, state) => const CreateBroadcastChannelScreen(),
          ),
          GoRoute(
            path: 'SecretVaultScreen',
            name: 'secretVaultScreen',
            builder: (context, state) => const SecretVaultScreen(),
          ),

          GoRoute(
            path: 'ChatMembersScreen/:chatId',
            name: 'chatMembersScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              return ChatMembersScreen(chatId: chatId);
            },
          ),
          GoRoute(
            path: 'GroupPermissionsScreen',
            name: 'groupPermissionsScreen',
            builder: (context, state) => const GroupPermissionsScreen(),
          ),
          GoRoute(
            path: 'ChatThemeScreen/:chatId',
            name: 'chatThemeScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              return ChatThemeScreen(chatId: chatId);
            },
          ),
          GoRoute(
            path: 'ChatWallpaperScreen/:chatId',
            name: 'chatWallpaperScreen',
            builder: (context, state) {
              final chatId = state.pathParameters['chatId']!;
              return ChatWallpaperScreen(chatId: chatId);
            },
          ),

          // ────────────────────────────────────
          // CHAT — DISCOVER COMMUNITIES
          // ────────────────────────────────────
          GoRoute(
            path: 'DiscoverCommunitiesScreen',
            name: 'discoverCommunitiesScreen',
            builder: (context, state) => const DiscoverCommunitiesScreen(),
          ),
          GoRoute(
            path: 'CommunityPreviewScreen/:communityId',
            name: 'communityPreviewScreen',
            builder: (context, state) {
              final communityId = state.pathParameters['communityId']!;
              final community = state.extra as ChatModel?;
              return CommunityPreviewScreen(
                communityId: communityId,
                community: community,
              );
            },
          ),

          // ────────────────────────────────────
          // DIARY
          // ────────────────────────────────────
          GoRoute(
            path: 'DiaryDashboardScreen',
            name: 'diaryDashboardScreen',
            builder: (context, state) => const DiaryDashboardScreen(),
          ),
          GoRoute(
            path: 'DiaryListScreen',
            name: 'diaryListScreen',
            builder: (context, state) => const DiaryListScreen(),
          ),
          GoRoute(
            path: 'DiaryEntryScreen',
            name: 'diaryEntryScreen',
            builder: (context, state) {
              final extra = state.extra;
              DateTime? selectedDate;
              DiaryEntryModel? entry;

              if (extra is Map<String, dynamic>) {
                selectedDate = extra['selectedDate'] as DateTime?;
                entry = extra['entry'] as DiaryEntryModel?;
              } else if (extra is DateTime) {
                selectedDate = extra;
              } else if (extra is DiaryEntryModel) {
                entry = extra;
                selectedDate = extra.entryDate;
              }

              return DiaryEntryScreen(selectedDate: selectedDate, entry: entry);
            },
          ),

          // ────────────────────────────────────
          // TIME PROMO & TIMEKEEPER
          // ────────────────────────────────────
          GoRoute(
            path: 'FocusTimekeeperScreen',
            name: 'focusTimekeeperScreen',
            builder: (context, state) {
              int initialIndex = 0;
              if (state.extra is int) {
                initialIndex = state.extra as int;
              } else if (state.extra is Map) {
                final raw = (state.extra as Map)['initialIndex'];
                if (raw is int) initialIndex = raw;
              }
              return PomodoroTimekeeperHomeScreen(initialIndex: initialIndex);
            },
          ),
          GoRoute(
            path: 'PomodoroScreen',
            name: 'pomodoroScreen',
            builder: (context, state) =>
                const PomodoroScreen(isEmbedded: false),
          ),
          GoRoute(
            path: 'TimekeeperHomeScreen',
            name: 'timekeeperHomeScreen',
            builder: (context, state) =>
                const TimekeeperHomeScreen(isEmbedded: false),
          ),
        ],
      ),

      // ============================================================
      // SOCIAL NAVIGATION
      // ============================================================
      GoRoute(
        path: '/socialNav',
        name: 'socialNav',
        pageBuilder: (context, state) => _slidePage(state, const SocialNav()),
        routes: [
          GoRoute(
            path: 'comments',
            name: 'comments',
            builder: (context, state) {
              final params = state.extra as Map<String, dynamic>?;
              if (params == null) return _invalidParams();
              return CommentsBottomSheet(
                targetType: params['targetType'],
                targetId: params['targetId'],
                currentUserId: params['currentUserId'],
                isBottomSheet: false,
              );
            },
          ),
          GoRoute(
            path: 'createPost',
            name: 'createPost',
            builder: (context, state) {
              final extracted = _extractPostRouteData(state.extra);
              return CreatePostScreen(
                currentUserId: extracted.currentUserId,
                editPost: extracted.editPost,
              );
            },
          ),
          GoRoute(
            path: 'editPost/:postId',
            name: 'editPost',
            builder: (context, state) {
              final extracted = _extractPostRouteData(state.extra);
              return CreatePostScreen(
                currentUserId: extracted.currentUserId,
                editPost: extracted.editPost,
              );
            },
          ),
          GoRoute(
            path: 'postBGDW',
            name: 'postBGDW',
            builder: (context, state) {
              final params = state.extra as Map<String, dynamic>?;
              if (params == null) return _invalidParams();
              return PostBGDWScreen(
                currentUserId: params['currentUserId'],
                item: params['item'],
                postType: params['postType'],
                editPost: params['editPost'],
              );
            },
          ),
          GoRoute(
            path: 'viewAnalytics',
            name: 'viewAnalytics',
            builder: (context, state) {
              final params = state.extra as Map<String, dynamic>?;
              if (params == null) return _invalidParams();
              return PostAnalyticsBottomSheet(
                postId: params['targetId'] ?? '',
                postOwnerId: params['targetOwnerId'] ?? '',
                currentUserId: params['currentUserId'] ?? '',
                isBottomSheet: false,
              );
            },
          ),
          GoRoute(
            path: 'recentViewers',
            name: 'recentViewers',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              if (extra == null) return _invalidParams();
              return RecentViewersBottomSheet(
                postId: extra['postId'] ?? '',
                postOwnerId: extra['postOwnerId'] ?? '',
                currentUserId: extra['currentUserId'] ?? '',
                isBottomSheet: false,
              );
            },
          ),
        ],
      ),

      // ============================================================
      // USER PROFILE (Top-level)
      // ============================================================
      GoRoute(
        path: '/otherUserProfileScreen/:userId',
        name: 'otherUserProfileScreen',
        pageBuilder: (context, state) {
          final userId = state.pathParameters['userId']!;
          return _slidePage(state, UserProfileScreen(userId: userId));
        },
      ),
      GoRoute(
        path: '/profile',
        name: 'myProfileRoute',
        redirect: (context, state) {
          final currentUid = Supabase.instance.client.auth.currentUser?.id;
          if (currentUid != null && currentUid.isNotEmpty) {
            return '/profile/$currentUid';
          }
          return '/personalNav';
        },
      ),
      GoRoute(
        path: '/profile/:userId',
        name: 'publicProfile',
        pageBuilder: (context, state) {
          final userId = state.pathParameters['userId']!;
          return _slidePage(state, UserProfileScreen(userId: userId));
        },
      ),
      GoRoute(
        path: '/post/:postId',
        name: 'publicPost',
        pageBuilder: (context, state) {
          final postId = state.pathParameters['postId']!;
          return _slidePage(state, PostDeepLinkLoader(postId: postId));
        },
      ),
      GoRoute(
        path: '/explore',
        name: 'explore',
        pageBuilder: (context, state) => _slidePage(state, const SearchPage()),
      ),
      GoRoute(
        path: '/hashtag/:tag',
        name: 'hashtagFeed',
        pageBuilder: (context, state) => _slidePage(state, const SearchPage()),
      ),
      GoRoute(
        path: '/join/:chatId',
        name: 'publicJoinChat',
        pageBuilder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          return _slidePage(state, CommunityPreviewScreen(communityId: chatId));
        },
      ),
      GoRoute(
        path: '/verify/:userId',
        name: 'publicVerify',
        pageBuilder: (context, state) {
          final userId = state.pathParameters['userId']!;
          return _slidePage(state, UserProfileScreen(userId: userId));
        },
      ),
      // ────────────────────────────────────
      // PUBLIC DEEP LINKS (Task, Goal, Bucket, Diary, Shared, Squad, Auth)
      // ────────────────────────────────────
      GoRoute(
        path: '/task/:taskId',
        name: 'publicTask',
        pageBuilder: (context, state) {
          final taskId = state.pathParameters['taskId']!;
          return _slidePage(state, TaskDeepLinkLoader(taskId: taskId));
        },
      ),
      GoRoute(
        path: '/goal/:goalId',
        name: 'publicGoal',
        pageBuilder: (context, state) {
          final goalId = state.pathParameters['goalId']!;
          return _slidePage(state, GoalDeepLinkLoader(goalId: goalId));
        },
      ),
      GoRoute(
        path: '/bucket/:bucketId',
        name: 'publicBucket',
        pageBuilder: (context, state) {
          final bucketId = state.pathParameters['bucketId']!;
          return _slidePage(state, BucketDeepLinkLoader(bucketId: bucketId));
        },
      ),
      GoRoute(
        path: '/diary/:diaryId',
        name: 'publicDiary',
        pageBuilder: (context, state) {
          final diaryId = state.pathParameters['diaryId']!;
          return _slidePage(state, DiaryDeepLinkLoader(diaryId: diaryId));
        },
      ),
      GoRoute(
        path: '/shared/:postType/:itemId',
        name: 'publicSharedItem',
        pageBuilder: (context, state) {
          final postType = state.pathParameters['postType']!;
          final itemId = state.pathParameters['itemId']!;
          return _slidePage(
            state,
            SharedItemDeepLinkDispatcher(postType: postType, itemId: itemId),
          );
        },
      ),
      GoRoute(
        path: '/squad',
        name: 'publicSquad',
        pageBuilder: (context, state) =>
            _slidePage(state, const AllPlansScreen()),
      ),
      GoRoute(
        path: '/login-callback',
        name: 'loginCallback',
        pageBuilder: (context, state) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              AuthNavigationHelper.checkProfileAndNavigate(context);
            }
          });
          return _fadePage(
            state,
            const Scaffold(body: Center(child: FuturisticLoadingIndicator())),
          );
        },
      ),
      GoRoute(
        path: '/notificationsScreen',
        name: 'notificationsScreen',
        pageBuilder: (context, state) =>
            _slidePage(state, const NotificationsScreen()),
      ),
      GoRoute(
        path: '/settingsScreen',
        name: 'settingsScreen',
        pageBuilder: (context, state) =>
            _slidePage(state, const SettingsScreen()),
      ),
      GoRoute(
        path: '/allPlansScreen',
        name: 'allPlansScreen',
        pageBuilder: (context, state) =>
            _slidePage(state, const AllPlansScreen()),
      ),
      GoRoute(
        path: '/feedbackScreen',
        name: 'feedbackScreen',
        pageBuilder: (context, state) =>
            _slidePage(state, const FeedbackScreen()),
      ),
      GoRoute(
        path: '/aboutScreen',
        name: 'aboutScreen',
        pageBuilder: (context, state) => _slidePage(state, const AboutScreen()),
      ),
      GoRoute(
        path: '/termsAndConditionsScreen',
        name: 'termsAndConditionsScreen',
        pageBuilder: (context, state) =>
            _slidePage(state, const TermsAndConditionsScreen()),
      ),
      GoRoute(
        path: '/profileSearchPage',
        name: 'profileSearchPage',
        pageBuilder: (context, state) => _slidePage(state, const SearchPage()),
      ),

      // ============================================================
      // SOCIAL RELATIONS (Top-level)
      // ============================================================
      GoRoute(
        path: '/followers/:userId',
        name: 'followersScreen',
        pageBuilder: (context, state) {
          final userId = state.pathParameters['userId']!;
          final extra = state.extra as Map<String, dynamic>? ?? {};
          return _slidePage(
            state,
            FollowersScreen(
              userId: userId,
              currentUserId: extra['currentUserId'] ?? '',
            ),
          );
        },
      ),
      GoRoute(
        path: '/following/:userId',
        name: 'followingScreen',
        pageBuilder: (context, state) {
          final userId = state.pathParameters['userId']!;
          final extra = state.extra as Map<String, dynamic>? ?? {};
          return _slidePage(
            state,
            FollowingScreen(
              userId: userId,
              currentUserId: extra['currentUserId'] ?? '',
            ),
          );
        },
      ),

      // ============================================================
      // OVERLAY ROUTES (Outside Shell)
      // ============================================================
      GoRoute(
        path: '/themeMode',
        name: 'themeMode',
        pageBuilder: (context, state) =>
            _fadePage(state, const ModeBottomSheet()),
      ),
      GoRoute(
        path: '/scratchCard',
        name: 'scratchCard',
        pageBuilder: (context, state) {
          final params = state.extra as Map<String, dynamic>?;
          if (params == null) {
            return const MaterialPage(
              child: Scaffold(body: Center(child: Text('Invalid parameters'))),
            );
          }
          return CustomTransitionPage(
            key: state.pageKey,
            opaque: false,
            barrierColor: Colors.black87,
            barrierDismissible: true,
            transitionDuration: const Duration(milliseconds: 400),
            reverseTransitionDuration: const Duration(milliseconds: 300),
            child: PremiumScratchCardPopup(
              taskId: params['taskId'],
              taskType: params['taskType'],
              taskTitle: params['taskTitle'],
              rewardPackage: params['rewardPackage'],
              wasAlreadyScratched: params['wasAlreadyScratched'] ?? false,
              onRewardClaimed: params['onRewardClaimed'],
            ),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.8, end: 1.0).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        ),
                      ),
                      child: child,
                    ),
                  );
                },
          );
        },
      ),
      GoRoute(
        path: '/fullScreenMedia',
        name: 'fullScreenMedia',
        builder: (context, state) {
          final params = state.extra as Map<String, dynamic>?;
          if (params == null) {
            return const Scaffold(
              body: Center(child: Text('Error: No params')),
            );
          }
          return FullScreenViewer(
            mediaFiles: params['mediaFiles'],
            initialIndex: params['initialIndex'] ?? 0,
            config: params['config'] ?? const MediaDisplayConfig(),
          );
        },
      ),
    ],
  );

  // ============================================================
  // HELPERS
  // ============================================================

  static Widget _invalidParams() =>
      const Scaffold(body: Center(child: Text('Invalid parameters')));

  static CustomTransitionPage _fadePage(
    GoRouterState state,
    Widget page, {
    int duration = 200,
  }) => CustomTransitionPage(
    key: state.pageKey,
    child: page,
    transitionDuration: Duration(milliseconds: duration),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      child: child,
    ),
  );

  static CustomTransitionPage _slidePage(GoRouterState state, Widget page) =>
      CustomTransitionPage(
        key: state.pageKey,
        child: page,
        transitionDuration: const Duration(milliseconds: 200),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: child,
        ),
      );
}

// ============================================================
// ERROR SCREEN
// ============================================================
// ignore: unused_element
class _ErrorScreen extends StatelessWidget {
  final Exception? error;

  // ignore: unused_element_parameter
  const _ErrorScreen({this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Route not found',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  error.toString(),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.goNamed(AppRoutes.mainNavigation),
              child: const Text('Go Home'),
            ),
          ],
        ),
      ),
    );
  }
}

class PostDeepLinkLoader extends StatefulWidget {
  final String postId;
  const PostDeepLinkLoader({super.key, required this.postId});

  @override
  State<PostDeepLinkLoader> createState() => _PostDeepLinkLoaderState();
}

class _PostDeepLinkLoaderState extends State<PostDeepLinkLoader> {
  FeedPost? _feedPost;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchPost();
  }

  Future<void> _fetchPost() async {
    try {
      final feedPost = await PostRepository()
          .getFeedPostById(widget.postId)
          .timeout(const Duration(seconds: 15), onTimeout: () => null);
      if (!mounted) return;
      if (feedPost != null) {
        setState(() {
          _feedPost = feedPost;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Post not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load post';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                context.go('/personalNav');
              }
            },
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: const Center(child: FuturisticLoadingIndicator()),
      );
    }
    if (_error != null || _feedPost == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                context.go('/personalNav');
              }
            },
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Post not found',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _fetchPost();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    return UserPostFeedScreen(
      userId: _feedPost!.post.userId,
      initialPostId: _feedPost!.post.id,
      preloadedPosts: [_feedPost!.post],
    );
  }
}

// ============================================================
// DEEP LINK & ROUTE LOADERS (Task, Goal, Bucket, Diary, Shared)
// ============================================================

Widget _buildNotFoundScaffold(BuildContext context, GoRouterState state) {
  return _buildItemNotFoundScaffold(
    context,
    title: 'Page Not Found',
    message: 'The link you opened is invalid, expired, or unavailable.',
    onRetry: () => context.go('/personalNav'),
  );
}

Widget _buildItemNotFoundScaffold(
  BuildContext context, {
  required String title,
  required String message,
  VoidCallback? onRetry,
}) {
  final theme = Theme.of(context);
  return Scaffold(
    appBar: AppBar(
      title: Text(title),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () {
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            context.go('/personalNav');
          }
        },
      ),
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 56,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (onRetry != null) ...[
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                  const SizedBox(width: 12),
                ],
                FilledButton.icon(
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    } else {
                      context.go('/personalNav');
                    }
                  },
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Go Back'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _WeekTaskRouteLoader extends StatefulWidget {
  final String taskId;
  final WeekTaskModel? initialTask;

  const _WeekTaskRouteLoader({required this.taskId, this.initialTask});

  @override
  State<_WeekTaskRouteLoader> createState() => _WeekTaskRouteLoaderState();
}

class _WeekTaskRouteLoaderState extends State<_WeekTaskRouteLoader> {
  WeekTaskModel? _task;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    if (widget.initialTask != null) {
      _task = widget.initialTask;
      return;
    }
    final provider = context.read<WeekTaskProvider>();
    _task = provider.tasks.cast<WeekTaskModel?>().firstWhere(
      (t) => t?.id == widget.taskId,
      orElse: () => null,
    );
    if (_task == null) {
      _loading = true;
      _loadTask();
    }
  }

  Future<void> _loadTask() async {
    try {
      final task = await context.read<WeekTaskProvider>().getWeekTask(
        widget.taskId,
      );
      if (!mounted) return;
      if (task != null) {
        setState(() {
          _task = task;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Weekly task not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load weekly task';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_task != null) {
      return Consumer<WeekTaskProvider>(
        builder: (context, provider, _) {
          final liveTask =
              provider.tasks.cast<WeekTaskModel?>().firstWhere(
                (t) => t?.id == widget.taskId,
                orElse: () => null,
              ) ??
              _task!;
          return WeekTaskDetailScreen(task: liveTask);
        },
      );
    }
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    return _buildItemNotFoundScaffold(
      context,
      title: 'Weekly Task',
      message: _error ?? 'Weekly task data unavailable',
      onRetry: () {
        setState(() {
          _loading = true;
          _error = null;
        });
        _loadTask();
      },
    );
  }
}

class _DayTaskRouteLoader extends StatefulWidget {
  final String taskId;
  final DayTaskModel? initialTask;

  const _DayTaskRouteLoader({required this.taskId, this.initialTask});

  @override
  State<_DayTaskRouteLoader> createState() => _DayTaskRouteLoaderState();
}

class _DayTaskRouteLoaderState extends State<_DayTaskRouteLoader> {
  DayTaskModel? _task;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    if (widget.initialTask != null) {
      _task = widget.initialTask;
      return;
    }
    final provider = context.read<DayTaskProvider>();
    _task = provider.tasks.cast<DayTaskModel?>().firstWhere(
      (t) => t?.id == widget.taskId,
      orElse: () => null,
    );
    if (_task == null) {
      _loading = true;
      _loadTask();
    }
  }

  Future<void> _loadTask() async {
    try {
      final task = await context.read<DayTaskProvider>().getDayTask(
        widget.taskId,
      );
      if (!mounted) return;
      if (task != null) {
        setState(() {
          _task = task;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Daily task not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load daily task';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_task != null) {
      return Consumer<DayTaskProvider>(
        builder: (context, provider, _) {
          final liveTask =
              provider.tasks.cast<DayTaskModel?>().firstWhere(
                (t) => t?.id == widget.taskId,
                orElse: () => null,
              ) ??
              _task!;
          return DayTaskDetailScreen(task: liveTask);
        },
      );
    }
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    return _buildItemNotFoundScaffold(
      context,
      title: 'Daily Task',
      message: _error ?? 'Daily task data unavailable',
      onRetry: () {
        setState(() {
          _loading = true;
          _error = null;
        });
        _loadTask();
      },
    );
  }
}

class _LongGoalRouteLoader extends StatefulWidget {
  final String goalId;
  final LongGoalModel? initialGoal;

  const _LongGoalRouteLoader({required this.goalId, this.initialGoal});

  @override
  State<_LongGoalRouteLoader> createState() => _LongGoalRouteLoaderState();
}

class _LongGoalRouteLoaderState extends State<_LongGoalRouteLoader> {
  LongGoalModel? _goal;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    if (widget.initialGoal != null) {
      _goal = widget.initialGoal;
      context.read<LongGoalsProvider>().getLongGoal(widget.goalId);
      return;
    }
    final provider = context.read<LongGoalsProvider>();
    _goal = provider.goals.cast<LongGoalModel?>().firstWhere(
      (g) => g?.id == widget.goalId || g?.goalId == widget.goalId,
      orElse: () => null,
    );
    if (_goal != null) {
      provider.getLongGoal(widget.goalId);
    } else {
      _loading = true;
      _loadGoal();
    }
  }

  Future<void> _loadGoal() async {
    try {
      final goal = await context.read<LongGoalsProvider>().getLongGoal(
        widget.goalId,
      );
      if (!mounted) return;
      if (goal != null) {
        setState(() {
          _goal = goal;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Long-term goal not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load long-term goal';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_goal != null) {
      return Consumer<LongGoalsProvider>(
        builder: (context, provider, _) {
          final liveGoal =
              provider.goals.cast<LongGoalModel?>().firstWhere(
                (g) => g?.id == widget.goalId || g?.goalId == widget.goalId,
                orElse: () => null,
              ) ??
              _goal!;
          return LongGoalDetailScreen(goal: liveGoal);
        },
      );
    }
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    return _buildItemNotFoundScaffold(
      context,
      title: 'Long-Term Goal',
      message: _error ?? 'Goal data unavailable',
      onRetry: () {
        setState(() {
          _loading = true;
          _error = null;
        });
        _loadGoal();
      },
    );
  }
}

class _BucketRouteLoader extends StatefulWidget {
  final String bucketId;
  final BucketModel? initialBucket;

  const _BucketRouteLoader({required this.bucketId, this.initialBucket});

  @override
  State<_BucketRouteLoader> createState() => _BucketRouteLoaderState();
}

class _BucketRouteLoaderState extends State<_BucketRouteLoader> {
  BucketModel? _bucket;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    if (widget.initialBucket != null) {
      _bucket = widget.initialBucket;
      context.read<BucketProvider>().refreshBucket(widget.bucketId);
      return;
    }
    final provider = context.read<BucketProvider>();
    _bucket = provider.buckets.cast<BucketModel?>().firstWhere(
      (b) => b?.id == widget.bucketId,
      orElse: () => null,
    );
    if (_bucket != null) {
      provider.refreshBucket(widget.bucketId);
    } else {
      _loading = true;
      _loadBucket();
    }
  }

  Future<void> _loadBucket() async {
    try {
      final bucket = await context.read<BucketProvider>().refreshBucket(
        widget.bucketId,
      );
      if (!mounted) return;
      if (bucket != null) {
        setState(() {
          _bucket = bucket;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Bucket list item not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load bucket item';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bucket != null) {
      return Consumer<BucketProvider>(
        builder: (context, provider, _) {
          final liveBucket =
              provider.buckets.cast<BucketModel?>().firstWhere(
                (b) => b?.id == widget.bucketId,
                orElse: () => null,
              ) ??
              _bucket!;
          return BucketDetailScreen(bucket: liveBucket);
        },
      );
    }
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    return _buildItemNotFoundScaffold(
      context,
      title: 'Bucket List',
      message: _error ?? 'Bucket item unavailable',
      onRetry: () {
        setState(() {
          _loading = true;
          _error = null;
        });
        _loadBucket();
      },
    );
  }
}

class TaskDeepLinkLoader extends StatefulWidget {
  final String taskId;
  const TaskDeepLinkLoader({super.key, required this.taskId});

  @override
  State<TaskDeepLinkLoader> createState() => _TaskDeepLinkLoaderState();
}

class _TaskDeepLinkLoaderState extends State<TaskDeepLinkLoader> {
  DayTaskModel? _dayTask;
  WeekTaskModel? _weekTask;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchTask();
  }

  Future<void> _fetchTask() async {
    try {
      final dayTask = await context.read<DayTaskProvider>().getDayTask(
        widget.taskId,
      );
      if (!mounted) return;
      if (dayTask != null) {
        setState(() {
          _dayTask = dayTask;
          _loading = false;
        });
        return;
      }
      final weekTask = await context.read<WeekTaskProvider>().getWeekTask(
        widget.taskId,
      );
      if (!mounted) return;
      if (weekTask != null) {
        setState(() {
          _weekTask = weekTask;
          _loading = false;
        });
        return;
      }
      setState(() {
        _error = 'Task not found';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load task';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    if (_dayTask != null) {
      return DayTaskDetailScreen(task: _dayTask!);
    }
    if (_weekTask != null) {
      return WeekTaskDetailScreen(task: _weekTask!);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Milestone Task'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go('/personalNav');
            }
          },
        ),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.task_alt_rounded, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Task not found',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/personalNav'),
              child: const Text('Go Home'),
            ),
          ],
        ),
      ),
    );
  }
}

class GoalDeepLinkLoader extends StatefulWidget {
  final String goalId;
  const GoalDeepLinkLoader({super.key, required this.goalId});

  @override
  State<GoalDeepLinkLoader> createState() => _GoalDeepLinkLoaderState();
}

class _GoalDeepLinkLoaderState extends State<GoalDeepLinkLoader> {
  LongGoalModel? _goal;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchGoal();
  }

  Future<void> _fetchGoal() async {
    try {
      final goal = await context.read<LongGoalsProvider>().getLongGoal(
        widget.goalId,
      );
      if (!mounted) return;
      if (goal != null) {
        setState(() {
          _goal = goal;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Goal not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load goal';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    if (_goal != null) {
      return LongGoalDetailScreen(goal: _goal!);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Long-Term Goal'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go('/personalNav');
            }
          },
        ),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.flag_rounded, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Goal not found',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/personalNav'),
              child: const Text('Go Home'),
            ),
          ],
        ),
      ),
    );
  }
}

class BucketDeepLinkLoader extends StatefulWidget {
  final String bucketId;
  const BucketDeepLinkLoader({super.key, required this.bucketId});

  @override
  State<BucketDeepLinkLoader> createState() => _BucketDeepLinkLoaderState();
}

class _BucketDeepLinkLoaderState extends State<BucketDeepLinkLoader> {
  BucketModel? _bucket;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchBucket();
  }

  Future<void> _fetchBucket() async {
    try {
      final bucket = await context.read<BucketProvider>().refreshBucket(
        widget.bucketId,
      );
      if (!mounted) return;
      if (bucket != null) {
        setState(() {
          _bucket = bucket;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Bucket item not found';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load bucket item';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }
    if (_bucket != null) {
      return BucketDetailScreen(bucket: _bucket!);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bucket Item'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go('/personalNav');
            }
          },
        ),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.beach_access_rounded,
              size: 64,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Bucket item not found',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/personalNav'),
              child: const Text('Go Home'),
            ),
          ],
        ),
      ),
    );
  }
}

class DiaryDeepLinkLoader extends StatelessWidget {
  final String diaryId;
  const DiaryDeepLinkLoader({super.key, required this.diaryId});

  @override
  Widget build(BuildContext context) {
    return DiaryEntryDetailScreen(entryId: diaryId);
  }
}

class SharedItemDeepLinkDispatcher extends StatelessWidget {
  final String postType;
  final String itemId;

  const SharedItemDeepLinkDispatcher({
    super.key,
    required this.postType,
    required this.itemId,
  });

  @override
  Widget build(BuildContext context) {
    final lower = postType.toLowerCase();
    if (lower.contains('goal')) {
      return GoalDeepLinkLoader(goalId: itemId);
    } else if (lower.contains('bucket')) {
      return BucketDeepLinkLoader(bucketId: itemId);
    } else if (lower.contains('diary')) {
      return DiaryDeepLinkLoader(diaryId: itemId);
    } else {
      return TaskDeepLinkLoader(taskId: itemId);
    }
  }
}
