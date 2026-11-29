// ============================================================
// FILE: lib/features/mentoring/screen/view_mentee_screen.dart
// Screen to view a mentee's progress with their allowed screen
// Shows their data filtered by permissions granted
// ============================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../bottom_sheet/mentee_permissions_bottom_sheet.dart';
import '../bottom_sheet/mentee_connection_info_bottom_sheet.dart';

import '../models/mentorship_model.dart';
import '../providers/mentorship_provider.dart';
import '../../dashboard/repositories/user_dashboard_repository.dart';
import '../../dashboard/providers/user_dashboard_provider.dart';
import '../../dashboard/models/dashboard_model.dart';
import '../../competition/providers/competition_provider.dart';
import '../../dashboard/screens/active_items_detail_screen.dart';
import '../../dashboard/screens/category_stats_detail_screen.dart';
import '../../dashboard/screens/dashboard_home_screen.dart';
import '../../dashboard/screens/mood_detail_screen.dart';
import '../../dashboard/screens/progress_history_detail_screen.dart';
import '../../dashboard/screens/recent_activity_detail_screen.dart';
import '../../dashboard/screens/rewards_detail_screen.dart';
import '../../dashboard/screens/streaks_detail_screen.dart';
import '../../dashboard/screens/today_detail_screen.dart';
import '../../dashboard/screens/weekly_history_detail_screen.dart';
import '../widgets/mentoring_utils.dart';
import 'send_encouragement_screen.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../chats/widgets/common/user_avatar_cached.dart';
import '../../../../subscription/services/entitlement_guard.dart';

class ViewMenteeScreen extends StatefulWidget {
  final MentorshipConnection connection;

  const ViewMenteeScreen({super.key, required this.connection});

  @override
  State<ViewMenteeScreen> createState() => _ViewMenteeScreenState();
}

class _ViewMenteeScreenState extends State<ViewMenteeScreen> {
  late MentorshipConnection _connection;
  List<AccessibleScreen> _navScreens = [];

  // Mentee data (would come from their profile/leaderboard)
  Map<String, dynamic> _menteeData = {};

  // Auto-refresh timer for live mode
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _connection = widget.connection;

    // Hub create_post_screens (ensure dashboard is first if not present)
    final baseScreens = List<AccessibleScreen>.from(
      _connection.allowedScreens.screens,
    );
    if (!baseScreens.contains(AccessibleScreen.dashboard)) {
      baseScreens.insert(0, AccessibleScreen.dashboard);
    }
    _navScreens = baseScreens;

    _logView();

    // Load mentee profile and data
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<MentorshipProvider>().loadProfilesForUsers([
          _connection.ownerId,
        ]);
      }
    });

    _loadMenteeData();

    // Start auto-refresh if live mode
    if (_connection.isLiveEnabled && _connection.isActive) {
      _startAutoRefresh();
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _navigateToScreen(
    AccessibleScreen screen,
    UserDashboardProvider provider,
  ) async {
    final isOnline = await MentoringUtils.ensureOnline(
      message:
          'You are offline. An internet connection is required to open the ${screen.label} dashboard.',
    );
    if (!isOnline) return;
    if (!mounted) return;

    if (!EntitlementGuard.canAccessMentorshipDetailScreen(
      context: context,
      screen: screen,
    )) {
      return;
    }

    HapticFeedback.selectionClick();
    _logView(screen: screen.value);

    Widget destination;
    switch (screen) {
      case AccessibleScreen.dashboard:
        destination = DashboardHomeScreen(
          menteeConnection: _connection,
          isMenteeView: true,
        );
        break;
      case AccessibleScreen.today:
        destination = const TodayDetailScreen();
        break;
      case AccessibleScreen.activeItems:
        destination = const ActiveItemsDetailScreen();
        break;
      case AccessibleScreen.progressHistory:
        destination = const ProgressHistoryDetailScreen();
        break;
      case AccessibleScreen.categoryStats:
        destination = const CategoryStatsDetailScreen();
        break;
      case AccessibleScreen.streaks:
        destination = const StreaksDetailScreen();
        break;
      case AccessibleScreen.mood:
        destination = const MoodDetailScreen();
        break;
      case AccessibleScreen.rewards:
        destination = const RewardsDetailScreen();
        break;
      case AccessibleScreen.weeklyHistory:
        destination = const WeeklyHistoryDetailScreen();
        break;
      case AccessibleScreen.recentActivity:
        destination = const RecentActivityDetailScreen();
        break;
    }

    if (!mounted) return;
    final battleProvider = context.read<BattleChallengeProvider>();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider.value(value: battleProvider),
          ],
          child: destination,
        ),
      ),
    );
  }

  void _startAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _loadMenteeData(silent: true),
    );
  }

  Future<void> _logView({String? screen}) async {
    final provider = context.read<MentorshipProvider>();
    final firstScreen = _connection.allowedScreens.isNotEmpty
        ? _connection.allowedScreens.first.value
        : 'dashboard';

    await provider.logScreenView(_connection.id, screen: screen ?? firstScreen);
  }

  Future<void> _loadMenteeData({bool silent = false}) async {
    final isOnline = await MentoringUtils.isOnline();
    if (!isOnline) {
      if (!silent) {
        AppSnackbar.warning(
          'You are offline',
          description: 'Live mentee data cannot be refreshed while offline.',
        );
      }
      return;
    }

    try {
      final dashboard = await UserDashboardRepository()
          .getUserDashboardByUserId(_connection.ownerId);

      if (dashboard == null) {
        return;
      }

      // Map dashboard data to the format expected by the UI components
      final data = <String, dynamic>{};

      if (_connection.permissions.showPoints) {
        data['points'] = dashboard.overview.summary.totalPoints;
      }
      if (_connection.permissions.showStreak) {
        data['streak'] = dashboard.overview.summary.currentStreak;
      }
      if (_connection.permissions.showRank) {
        data['rank'] = dashboard.overview.summary.globalRank;
      }

      // Tasks and Goals stats
      data['tasksCompleted'] = dashboard.today.summary.completed;
      data['tasksTotal'] = dashboard.today.summary.totalScheduledTask;
      data['goalsActive'] = dashboard.activeItems.activeLongGoals.length;
      data['goalsCompleted'] = dashboard.overview.summary.totalPoints > 0
          ? (dashboard.overview.summary.totalPoints / 100).floor()
          : 0;

      if (_connection.permissions.showTasks &&
          _connection.permissions.showTaskDetails) {
        data['recentTasks'] = dashboard.recentActivity
            .where((a) => a.type == 'task')
            .take(5)
            .map((a) => {'name': a.message, 'status': 'completed'})
            .toList();
      }

      if (_connection.permissions.showGoals &&
          _connection.permissions.showGoalDetails) {
        data['goals'] = [];
      }

      if (_connection.permissions.showMood) {
        data['currentMood'] = dashboard.mood.mostCommonMood;
        data['moodTrend'] = 'stable'; // Default mapping if no better logic
      }

      if (_connection.permissions.showRewards) {
        data['badges'] = dashboard.rewards.summary.totalRewardsEarned;
        data['achievements'] = dashboard.rewards.unlockedRewards.length;
      }

      if (_connection.permissions.showProgress) {
        data['overallProgress'] = dashboard.overview.summary.completionRateAll
            .round();
        data['weeklyProgress'] = dashboard.overview.summary.completionRateWeek
            .round();
      }

      // Add last active timestamp
      data['lastActive'] = dashboard.updatedAt?.toIso8601String();

      if (mounted) {
        setState(() {
          _menteeData = data;
        });

        // Update cached snapshot
        final provider = context.read<MentorshipProvider>();
        await provider.updateSnapshot(_connection.id, data);
      }
    } catch (e, stack) {
      logE('Error loading mentee data', error: e, stackTrace: stack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDarkMode = theme.brightness == Brightness.dark;

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) =>
              UserDashboardProvider(repository: UserDashboardRepository())
                ..initialize(_connection.ownerId),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              BattleChallengeProvider()..initialize(_connection.ownerId),
        ),
      ],
      child: Consumer2<UserDashboardProvider, MentorshipProvider>(
        builder: (context, dashboardProvider, mentorshipProvider, child) {
          final profile = mentorshipProvider.getUserProfile(
            _connection.ownerId,
          );
          final menteeName =
              (profile?.displayName.isNotEmpty == true
                  ? profile!.displayName
                  : _connection.relationshipLabel) ??
              'Mentee';
          final menteeAvatar = profile?.profileUrl;

          // Check if access is still valid
          if (!_connection.canAccess) {
            return _buildAccessExpiredScreen(theme, colorScheme);
          }

          return Scaffold(
            appBar: _buildAppBar(
              theme,
              colorScheme,
              isDarkMode,
              menteeName,
              menteeAvatar,
            ),
            body: Column(
              children: [
                // Live Status Banner
                if (_connection.isLiveEnabled)
                  _buildLiveBanner(theme, colorScheme),

                // Navigation Hub (Premium Grid)
                Expanded(
                  child: _navScreens.isEmpty
                      ? Center(
                          child: Text(
                            'No create_post_screens accessible',
                            style: theme.textTheme.bodyMedium,
                          ),
                        )
                      : _buildNavigationHub(
                          theme,
                          colorScheme,
                          dashboardProvider,
                        ),
                ),
              ],
            ),
            bottomNavigationBar: _buildBottomBar(theme, colorScheme),
          );
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDarkMode,
    String menteeName,
    String? menteeAvatar,
  ) {
    return AppBar(
      title: Row(
        children: [
          UserAvatarCached(name: menteeName, imageUrl: menteeAvatar, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  menteeName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Text(
                      _connection.relationshipType.emoji,
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _connection.displayLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          onSelected: _handleMenuAction,
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'encourage',
              child: Row(
                children: [
                  Icon(Icons.favorite, size: 20, color: Colors.pink),
                  SizedBox(width: 12),
                  Text('Send Boost'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'permissions',
              child: Row(
                children: [
                  Icon(Icons.visibility_outlined, size: 20),
                  SizedBox(width: 12),
                  Text('Permissions'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'info',
              child: Row(
                children: [
                  Icon(Icons.help_outline_rounded, size: 20),
                  SizedBox(width: 12),
                  Text('Connection Info'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLiveBanner(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.red.shade400, Colors.orange.shade400],
        ),
      ),
      child: Row(
        children: [
          // Pulsing dot
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.5, end: 1.0),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeInOut,
            builder: (context, value, child) {
              return Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha((255 * value).toInt()),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.white.withAlpha((127 * value).toInt()),
                      blurRadius: 4 * value,
                      spreadRadius: 1 * value,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          Text(
            'LIVE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              'Live • Updated: ${_getLastUpdateLabel()}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white.withAlpha(230),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // Connection status
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(50),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.signal_cellular_4_bar,
                  size: 12,
                  color: Colors.white.withAlpha(230),
                ),
                const SizedBox(width: 4),
                Text(
                  'Connected',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withAlpha(230),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationHub(
    ThemeData theme,
    ColorScheme colorScheme,
    UserDashboardProvider provider,
  ) {
    final dashboard = provider.userDashboard;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mentee Analytics',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Live metrics & detail screens for ${_connection.displayLabel}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (provider.isLoading) ...[
                const SizedBox(width: 8),
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: FuturisticLoadingIndicator(radius: 8, strokeWidth: 2),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GridView.builder(
              physics: const BouncingScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: context.responsive(
                  standard: 1.05,
                  compact: 0.98,
                  tablet: 1.2,
                ),
              ),
              itemCount: _navScreens.length,
              itemBuilder: (context, index) {
                final screen = _navScreens[index];
                final ent = EntitlementGuard.getEntitlements(context);
                final isLocked =
                    !screen.isOverview && !ent.hasMentorshipDetailScreens;
                final bgColor = screen.color;
                final subtitle = isLocked
                    ? 'Pro Achiever required'
                    : _getScreenSubtitle(screen, dashboard);

                return InkWell(
                  onTap: () => _navigateToScreen(screen, provider),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isLocked
                          ? colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.35,
                            )
                          : bgColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isLocked
                            ? const Color(0xFFCD7F32).withValues(alpha: 0.4)
                            : bgColor.withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isLocked
                                    ? colorScheme.surfaceContainerHighest
                                    : bgColor.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                screen.emoji,
                                style: TextStyle(
                                  fontSize: 22,
                                  color: isLocked
                                      ? colorScheme.onSurface.withValues(
                                          alpha: 0.5,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            if (isLocked)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFFCD7F32,
                                  ).withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(
                                      0xFFCD7F32,
                                    ).withValues(alpha: 0.6),
                                    width: 1,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.lock_rounded,
                                      size: 11,
                                      color: Color(0xFFCD7F32),
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      'PRO',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFCD7F32),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: colorScheme.surface.withValues(
                                    alpha: 0.5,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 12,
                                  color: bgColor,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              screen.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _getScreenSubtitle(AccessibleScreen screen, UserDashboard? dashboard) {
    if (dashboard == null) return 'Tap to view details';

    switch (screen) {
      case AccessibleScreen.dashboard:
        final pts = dashboard.overview.summary.totalPoints;
        final rank = dashboard.overview.summary.globalRank;
        return '$pts pts • Rank #${rank > 0 ? rank : '-'}';
      case AccessibleScreen.today:
        final done = dashboard.today.summary.completed;
        final total = dashboard.today.summary.totalScheduledTask;
        return '$done/$total tasks completed';
      case AccessibleScreen.activeItems:
        final count = dashboard.activeItems.totalActiveCount;
        return '$count active goals & tasks';
      case AccessibleScreen.progressHistory:
        final rate = dashboard.progressHistory.averageProgress;
        return '${rate.toStringAsFixed(0)}% avg progress';
      case AccessibleScreen.categoryStats:
        final count = dashboard.categoryStats.stats.length;
        final top = dashboard.categoryStats.topCategory;
        return top.isNotEmpty
            ? '$count categories • Top: $top'
            : '$count categories';
      case AccessibleScreen.streaks:
        final streak = dashboard.streaks.currentStreak;
        final longest = dashboard.streaks.longestStreak;
        return '$streak day streak (Best: $longest)';
      case AccessibleScreen.mood:
        final emoji =
            dashboard.mood.todayMood?.emoji ?? dashboard.mood.moodEmoji;
        final avg = dashboard.mood.averageMoodLast7Days;
        return 'Mood $emoji (Avg ${avg.toStringAsFixed(1)})';
      case AccessibleScreen.rewards:
        final count = dashboard.rewards.totalRewardsEarned;
        final tier = dashboard.rewards.bestTierAchieved;
        return tier != 'none'
            ? '$count earned • $tier tier'
            : '$count rewards earned';
      case AccessibleScreen.weeklyHistory:
        final done = dashboard.weeklyHistory.totalTasksCompleted;
        return '$done tasks completed';
      case AccessibleScreen.recentActivity:
        final count = dashboard.recentActivity.length;
        return '$count recent activities';
    }
  }

  Widget _buildBottomBar(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).viewPadding.bottom,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: colorScheme.outline.withAlpha((255 * 0.2).toInt()),
          ),
        ),
      ),
      child: Row(
        children: [
          // Encourage Button
          Builder(
            builder: (context) {
              final ent = EntitlementGuard.getEntitlements(context);
              final isVip = ent.canSendMentorshipEncouragement;
              return Expanded(
                child: FilledButton.icon(
                  onPressed: _showEncouragementDialog,
                  icon: Icon(
                    isVip ? Icons.favorite : Icons.lock_outline_rounded,
                    size: 18,
                  ),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Encourage',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (!isVip) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade700,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'VIP',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.pink,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 12),
          // Last Active Info
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.access_time,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Active ${_getLastActiveLabel()}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccessExpiredScreen(ThemeData theme, ColorScheme colorScheme) {
    return Scaffold(
      appBar: AppBar(title: const Text('Access Expired')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.red.withAlpha((255 * 0.1).toInt()),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.timer_off,
                  size: 64,
                  color: Colors.red.shade400,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Access Expired',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your access to view this person\'s progress has expired or been revoked.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.pop();
                  } else {
                    Navigator.maybePop(context);
                  }
                },
                icon: const Icon(Icons.arrow_back),
                label: const Text('Go Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HELPER METHODS
  // ============================================================

  String _getMenteeName() {
    final provider = context.read<MentorshipProvider>();
    final profile = provider.getUserProfile(_connection.ownerId);

    // If profile has a display name, use that and maybe add relationship label
    if (profile != null && profile.displayName.isNotEmpty) {
      final nameToUse = profile.displayName;
      if (_connection.relationshipLabel?.isNotEmpty ?? false) {
        return '$nameToUse (${_connection.relationshipLabel})';
      }
      return nameToUse;
    }

    // Fallback to relationship label if profile not available
    if (_connection.relationshipLabel?.isNotEmpty ?? false) {
      return _connection.relationshipLabel!;
    }

    return '${_connection.relationshipType.ownerLabel} (${_connection.ownerId.substring(0, math.min(6, _connection.ownerId.length))})';
  }

  String _getLastUpdateLabel() {
    if (_menteeData.isEmpty) return 'Never';
    return 'Just now';
  }

  String _getLastActiveLabel() {
    final lastActiveVal = _menteeData['lastActive'];
    if (lastActiveVal == null) return 'Unknown';

    DateTime? lastActive;
    if (lastActiveVal is String) {
      lastActive = DateTime.tryParse(lastActiveVal);
    } else if (lastActiveVal is DateTime) {
      lastActive = lastActiveVal;
    }

    if (lastActive == null) return 'Unknown';
    return MentoringHelpers.formatTimeAgo(lastActive);
  }

  void _handleMenuAction(String action) {
    switch (action) {
      case 'encourage':
        _showEncouragementDialog();
        break;
      case 'permissions':
        _showPermissionsDialog();
        break;
      case 'info':
        _showConnectionInfoDialog();
        break;
    }
  }

  Future<void> _showEncouragementDialog() async {
    if (!EntitlementGuard.canSendMentorshipEncouragement(context: context)) {
      return;
    }

    final mentorshipProvider = context.read<MentorshipProvider>();
    final profile = mentorshipProvider.getUserProfile(_connection.ownerId);
    final menteeName =
        (profile?.displayName.isNotEmpty == true
            ? profile!.displayName
            : null) ??
        _getMenteeName();
    final menteeAvatar = profile?.profileUrl;

    await SendEncouragementScreen.navigateTo(
      context,
      connection: _connection,
      menteeName: menteeName,
      menteeAvatar: menteeAvatar,
      onSend: (type, message) async {
        return await mentorshipProvider.sendEncouragement(
          _connection.id,
          type: type,
          message: message,
        );
      },
    );
  }

  void _showPermissionsDialog() {
    MenteePermissionsBottomSheet.show(context, connection: _connection);
  }

  void _showConnectionInfoDialog() {
    MenteeConnectionInfoBottomSheet.show(context, connection: _connection);
  }
}
