// ============================================================
// FILE: lib/features/competition/create_post_screens/competition_overview_screen.dart
// Competition Overview Screen - Main Dashboard
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'dart:math' as math;

import '../../../../widgets/error_handler.dart';
import '../../../../widgets/feature_info_widgets.dart';
import '../providers/competition_provider.dart';
import '../widgets/common/competition_animations.dart';
import '../models/competition_model.dart';
import '../widgets/common/competition_shared_widgets.dart';
import '../widgets/screen_specific/overview_widgets.dart';
import '../widgets/screen_specific/competition_charts.dart';
import 'competition_detail_screen.dart';
import 'my_competition_data_screen.dart';
import 'competitions_list_screen.dart';
import '../bottom_sheets/add_competitor_bottom_sheet.dart';
import 'package:go_router/go_router.dart';
import '../../../../user_profile/view_profile/screens/user_profile_screen.dart';
import '../../../../user_profile/create_edit_profile/profile_provider.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../core/utils/security_service.dart';
import '../../../../user_settings/providers/settings_provider.dart';
import '../../../../config/pin_entry_screen.dart';

// ============================================================
// COMPETITION OVERVIEW SCREEN
// ============================================================
class CompetitionOverviewScreen extends StatefulWidget {
  final String? userId;

  const CompetitionOverviewScreen({super.key, this.userId});

  @override
  State<CompetitionOverviewScreen> createState() =>
      _CompetitionOverviewScreenState();
}

class _CompetitionOverviewScreenState extends State<CompetitionOverviewScreen>
    with TickerProviderStateMixin, CompetitionAnimationMixin {
  late AnimationController _bgController;
  String? _selectedCompetitorId;
  bool _isLocked = false;
  bool _isCheckingLock = true;

  @override
  void initState() {
    super.initState();
    _checkLockStatus();
    _bgController = AnimationController(
      duration: const Duration(seconds: 20),
      vsync: this,
    );

    initCompetitionAnimations(enableFloat: true, enableGlow: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_bgController.isAnimating) _bgController.stop();
    } else if (!_bgController.isAnimating) {
      _bgController.repeat();
    }
  }

  Future<void> _checkLockStatus() async {
    if (SecurityService().isModuleUnlocked('battle')) {
      if (mounted) setState(() => _isCheckingLock = false);
      return;
    }

    final hasPin = await SecurityService().hasPinForModule('battle');
    final isDirectEnabled = await SecurityService().isModuleLockEnabled(
      'battle',
    );
    if (!mounted) return;

    final security = context.read<SettingsProvider>().security;
    final bool requireLock =
        hasPin && (security.requireAuthFor.battle || isDirectEnabled);

    if (mounted) {
      setState(() {
        _isLocked = requireLock;
        _isCheckingLock = false;
      });
    }
  }

  void _onUnlocked() {
    if (mounted) {
      setState(() => _isLocked = false);
    }
  }

  @override
  void dispose() {
    _bgController.dispose();
    disposeCompetitionAnimations();
    super.dispose();
  }

  void _navigateToDetail(String competitorId, String competitorName) {
    if (!EntitlementGuard.canViewCompetitionDetail(context: context)) {
      return;
    }
    if (GoRouter.maybeOf(context) != null) {
      context.pushNamed(
        'competitionDetailScreen',
        pathParameters: {'competitorId': competitorId},
        extra: {'competitorName': competitorName},
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CompetitionDetailScreen(
          competitorId: competitorId,
          competitorName: competitorName,
        ),
      ),
    );
  }

  void _navigateToMyData() {
    if (!EntitlementGuard.canViewMyCompetitionData(context: context)) {
      return;
    }
    if (widget.userId == null && GoRouter.maybeOf(context) != null) {
      context.pushNamed('myCompetitionDataScreen');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MyCompetitionDataScreen(userId: widget.userId),
      ),
    );
  }

  void _navigateToCompetitionsList() {
    final uid =
        widget.userId ?? Supabase.instance.client.auth.currentUser?.id ?? '';
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CompetitionsListScreen(userId: uid)),
    );
  }

  void _navigateToUserProfile(String targetUserId) {
    if (targetUserId.trim().isEmpty) return;

    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final myProfile = context.read<ProfileProvider>().myProfile;
    final isMe =
        (currentUserId != null && currentUserId == targetUserId.trim()) ||
        (myProfile != null &&
            (myProfile.id == targetUserId.trim() ||
                myProfile.userId == targetUserId.trim()));

    if (isMe) {
      try {
        context.push('/profile');
      } catch (_) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const UserProfileScreen()),
        );
      }
      return;
    }

    try {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': targetUserId.trim()},
      );
    } catch (_) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => UserProfileScreen(userId: targetUserId.trim()),
        ),
      );
    }
  }

  void _showAddCompetitorSheet() {
    final provider = context.read<BattleChallengeProvider>();
    final targetCount = provider.competitorCount + 1;
    if (!EntitlementGuard.canJoinOrCreateCompetition(
      context: context,
      targetMemberCount: targetCount,
    )) {
      return;
    }

    AddCompetitorSheet.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    if (_isCheckingLock) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }

    if (_isLocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Battle Arena Locked'), elevation: 0),
        body: PinEntryScreen(
          title: 'Battle Arena Locked',
          message: 'Enter 4-digit PIN to access Battle Arena',
          isSettingPin: false,
          moduleKey: 'battle',
          onSuccess: _onUnlocked,
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0,
          centerTitle: false,
          title: Text(
            'Battle Arena',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
              letterSpacing: -0.5,
            ),
          ),
          actions: [
            // Competitions List / Directory Button
            IconButton(
              icon: Icon(
                Icons.format_list_bulleted_rounded,
                color: isDark ? Colors.white70 : Colors.black54,
                size: 22,
              ),
              tooltip: 'Competitions Directory',
              onPressed: _navigateToCompetitionsList,
            ),
            // Help Button
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                icon: Icon(
                  Icons.help_outline_rounded,
                  color: isDark ? Colors.white70 : Colors.black54,
                  size: 22,
                ),
                onPressed: () => FeatureInfoCard.showEliteDialog(
                  context,
                  EliteFeatures.competition,
                ),
              ),
            ),
          ],
        ),
        extendBodyBehindAppBar: false,
        body: Stack(
          children: [
            // Animated Background
            AnimatedBuilder(
              animation: _bgController,
              builder: (context, child) {
                return CustomPaint(
                  size: MediaQuery.sizeOf(context),
                  painter: _BackgroundPainter(
                    animationValue: _bgController.value,
                    isDarkMode: isDark,
                    colorScheme: colorScheme,
                  ),
                );
              },
            ),

            // Main Content
            Consumer<BattleChallengeProvider>(
              builder: (context, provider, child) {
                if (provider.isLoading && !provider.hasChallenge) {
                  return _buildLoadingState(isDark);
                }

                if (provider.error != null && !provider.hasChallenge) {
                  return _buildErrorState(isDark, provider.error!);
                }

                final data = _buildOverviewData(provider);
                if (data == null || data.competitors.isEmpty) {
                  return _buildEmptyState(isDark, provider);
                }
                return AnimatedBuilder(
                  animation: entryAnimationsListenable,
                  builder: (context, child) {
                    return SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(top: 16, bottom: 32),
                      child: Opacity(
                        opacity: fadeIn,
                        child: Transform.translate(
                          offset: Offset(0, slideUp),
                          child: Column(
                            children: [
                              // Stats Summary
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 4,
                                        bottom: 12,
                                      ),
                                      child: Text(
                                        'Global Competition Stats',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    StatsSummaryCard(
                                      totalPoints:
                                          data.aggregateStats.totalPoints,
                                      totalRewards:
                                          data.aggregateStats.totalRewards,
                                      completionRate: data
                                          .aggregateStats
                                          .averageCompletionRate,
                                      currentStreak:
                                          data.aggregateStats.highestStreak,
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Score Comparison Chart
                              if (data.competitors.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: BarComparisonChart(
                                    data: data.scoreComparisonData,
                                    height: 250,
                                    title: 'Score Comparison',
                                    onBarTap: (index) {
                                      if (index == 0) {
                                        _navigateToMyData();
                                      } else if (index - 1 <
                                          data.topCompetitors.length) {
                                        final competitor =
                                            data.topCompetitors[index - 1];
                                        _navigateToDetail(
                                          competitor.id,
                                          competitor.name,
                                        );
                                      }
                                    },
                                  ),
                                ),

                              const SizedBox(height: 24),

                              // Competitor Avatars
                              if (data.competitors.isNotEmpty)
                                CompetitorAvatarStrip(
                                  competitors: data.competitors,
                                  selectedId: _selectedCompetitorId,
                                  onTap: (competitor) {
                                    setState(
                                      () =>
                                          _selectedCompetitorId = competitor.id,
                                    );
                                    _navigateToUserProfile(competitor.id);
                                  },
                                  onAddTap: _showAddCompetitorSheet,
                                  maxDisplay: 5,
                                ),

                              const SizedBox(height: 24),

                              // Progress Grid
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 4,
                                        bottom: 12,
                                      ),
                                      child: Text(
                                        'Global Progress',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    _buildProgressGrid(
                                      data,
                                      isDark,
                                      colorScheme,
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 18),

                              // Activity Timeline
                              if (data.recentActivities.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: _buildTimelineSection(
                                    data,
                                    isDark,
                                    colorScheme,
                                  ),
                                ),
                              const SizedBox(height: 32),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState(bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: FuturisticLoadingIndicator(
              strokeWidth: 3,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Loading your battle data...',
            style: TextStyle(
              fontSize: 16,
              color: isDark ? Colors.white54 : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(bool isDark, String error) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colorScheme.error.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: colorScheme.error,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Failed to load data',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ErrorHandler.formatErrorMessage(error),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                context.read<BattleChallengeProvider>().refresh();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, BattleChallengeProvider provider) {
    final colorScheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.only(
          top: 16,
          bottom: 60,
          left: 24,
          right: 24,
        ),
        child: Column(
          children: [
            FeatureInfoCard(feature: EliteFeatures.competition),
            const SizedBox(height: 48),
            ElevatedButton.icon(
              onPressed: _showAddCompetitorSheet,
              icon: const Icon(Icons.person_add_rounded),
              label: const Text(
                'Add Your First Competitor',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 18,
                ),
                elevation: 10,
                shadowColor: colorScheme.primary.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressGrid(
    CompetitionOverviewData data,
    bool isDark,
    ColorScheme colorScheme,
  ) {
    final stats = data.aggregateStats;

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: context.responsive(
        standard: 0.9,
        compact: 0.85,
        tablet: 1.05,
      ),
      children: [
        ProgressGridCard(
          title: 'Tasks',
          icon: Icons.task_alt_rounded,
          progress: stats.tasksCompletionRate,
          value: '${stats.totalTasksCompleted}/${stats.totalTasks}',
          subtitle: '${stats.tasksCompletionRate.toStringAsFixed(0)}% avg',
          gradientColors: [colorScheme.primary, colorScheme.tertiary],
          onTap: _navigateToMyData,
        ),
        ProgressGridCard(
          title: 'Goals',
          icon: Icons.flag_rounded,
          progress: stats.goalsProgress,
          value: '${stats.totalGoalsCompleted}/${stats.totalActiveGoals}',
          subtitle: '${stats.goalsProgress.toStringAsFixed(0)}% complete',
          gradientColors: [colorScheme.secondary, colorScheme.primaryContainer],
          onTap: _navigateToMyData,
        ),
        ProgressGridCard(
          title: 'Buckets',
          icon: Icons.inventory_2_rounded,
          progress: stats.bucketCompletionRate,
          value: '${stats.totalBucketsCompleted}/${stats.totalBuckets}',
          subtitle: '${stats.bucketCompletionRate.toStringAsFixed(0)}% done',
          gradientColors: [
            colorScheme.tertiary,
            colorScheme.secondaryContainer,
          ],
          onTap: _navigateToMyData,
        ),
        ProgressGridCard(
          title: 'Highest Streak',
          icon: Icons.local_fire_department_rounded,
          progress: (stats.highestStreak / 30) * 100,
          value: '${stats.highestStreak}d',
          subtitle: 'Historical: ${stats.longestHistoricalStreak}d',
          gradientColors: [colorScheme.error, colorScheme.primaryContainer],
          onTap: _navigateToMyData,
        ),
      ],
    );
  }

  Widget _buildTimelineSection(
    CompetitionOverviewData data,
    bool isDark,
    ColorScheme colorScheme,
  ) {
    return GradientCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, colorScheme.secondary],
                  ),
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Activity Timeline',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const Spacer(),
              const LiveIndicator(),
            ],
          ),
          const SizedBox(height: 20),
          ...data.recentActivities.take(5).toList().asMap().entries.map((
            entry,
          ) {
            final index = entry.key;
            final event = entry.value;
            return EntryAnimationWrapper(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ActivityTimelineTile(
                  event: event,
                  isSelected: false,
                  onAvatarTap: () => _navigateToUserProfile(event.userId),
                  onTap: () => _navigateToUserProfile(event.userId),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  CompetitionOverviewData? _buildOverviewData(
    BattleChallengeProvider provider,
  ) {
    if (provider.userStats == null) return null;

    final userStats = provider.userStats!;

    // Build competitors list
    final competitors = provider.competitorsWithProfiles.map((c) {
      final stats = c.score!;
      return CompetitorData(
        id: c.competitor.id,
        name: c.displayName,
        profileUrl: c.profileUrl,
        totalScore: stats.totalPoints,
        globalRank: stats.globalRank,
        currentStreak: stats.currentStreak,
        longestStreak: stats.longestStreak,
        completionRate: stats.completionRate,
        totalRewards: stats.totalRewards,
        averageRating: stats.ratingAverage,
        isOwner: false,
        dailyTasksCompleted: stats.tasksCompletedToday,
        dailyTasksTotal: stats.tasksTotalToday,
        weeklyTasksCompleted: stats.weekTasksCompleted,
        weeklyTasksTotal: stats.weekTasksTotal,
        dailyCompletionRate: stats.todayCompletionRate,
        weeklyCompletionRate: stats.weekTasksCompletionRate,
        activeGoals: stats.activeGoals,
        completedGoals: stats.completedGoals,
        goalsProgress: stats.goalsProgress,
        bucketsCompleted: stats.bucketsCompleted,
        bucketsTotal: stats.bucketsTotal,
        bucketCompletionRate: stats.bucketsCompletionRate,
        diaryEntries: stats.diaryEntriesThisWeek,
        moodAverage: stats.moodAverage,
        lastMoodEmoji: stats.diaryStats.lastdayMood?.emoji ?? '😐',
        taskPoints: stats.taskScore,
        goalPoints: stats.goalScore,
        bucketPoints: stats.bucketScore,
        diaryPoints: stats.diaryScore,
        streakPoints: stats.streakScore,
      );
    }).toList();

    return CompetitionOverviewData(
      currentUser: CompetitorData(
        id: userStats.profile.id,
        name: userStats.displayName,
        profileUrl: userStats.profileUrl,
        totalScore: userStats.totalPoints,
        globalRank: userStats.globalRank,
        currentStreak: userStats.currentStreak,
        longestStreak: userStats.longestStreak,
        completionRate: userStats.completionRate,
        totalRewards: userStats.totalRewards,
        averageRating: userStats.ratingAverage,
        isOwner: true,
        dailyTasksCompleted: userStats.tasksCompletedToday,
        dailyTasksTotal: userStats.tasksTotalToday,
        weeklyTasksCompleted: userStats.weekTasksCompleted,
        weeklyTasksTotal: userStats.weekTasksTotal,
        dailyCompletionRate: userStats.todayCompletionRate,
        weeklyCompletionRate: userStats.weekTasksCompletionRate,
        activeGoals: userStats.activeGoals,
        completedGoals: userStats.completedGoals,
        goalsProgress: userStats.goalsProgress,
        bucketsCompleted: userStats.bucketsCompleted,
        bucketsTotal: userStats.bucketsTotal,
        bucketCompletionRate: userStats.bucketsCompletionRate,
        diaryEntries: userStats.diaryEntriesThisWeek,
        moodAverage: userStats.moodAverage,
        lastMoodEmoji: userStats.diaryStats.lastdayMood?.emoji ?? '😐',
        taskPoints: userStats.taskScore,
        goalPoints: userStats.goalScore,
        bucketPoints: userStats.bucketScore,
        diaryPoints: userStats.diaryScore,
        streakPoints: userStats.streakScore,
      ),
      competitors: competitors,
      lastUpdated: DateTime.now(),
    );
  }
}

// ============================================================
// BACKGROUND PAINTER
// ============================================================
class _BackgroundPainter extends CustomPainter {
  final double animationValue;
  final bool isDarkMode;
  final ColorScheme colorScheme;

  _BackgroundPainter({
    required this.animationValue,
    required this.isDarkMode,
    required this.colorScheme,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!isDarkMode) return;

    final paint = Paint()
      ..color = const Color(0xFF0F0F16)
      ..style = PaintingStyle.fill;

    canvas.drawRect(Offset.zero & size, paint);

    // Ambient glows
    for (int i = 0; i < 3; i++) {
      final x = size.width * (0.2 + (i * 0.3));
      final y =
          size.height *
          (0.3 + math.sin(animationValue * math.pi * 2 + i) * 0.1);
      final radius = 200.0;

      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            (i == 0
                    ? colorScheme.primary
                    : i == 1
                    ? colorScheme.secondary
                    : colorScheme.tertiary)
                .withValues(alpha: 0.05),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset(x, y), radius: radius))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30);

      canvas.drawCircle(Offset(x, y), radius, glowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BackgroundPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.isDarkMode != isDarkMode;
  }
}
