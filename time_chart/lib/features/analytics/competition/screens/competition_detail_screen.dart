// ============================================================
// FILE: lib/features/competition/create_post_screens/competition_detail_screen.dart
// Competition Detail Screen - 1v1 Comparison View
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/logger.dart';

import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/error_handler.dart';
import '../providers/competition_provider.dart';
import '../widgets/common/competition_animations.dart';
import '../widgets/common/competition_helpers.dart';
import '../models/competition_model.dart';
import '../widgets/common/competition_shared_widgets.dart';
import '../widgets/screen_specific/detail_widgets.dart';
import '../widgets/screen_specific/competition_charts.dart';

// ============================================================
// COMPETITION DETAIL SCREEN
// ============================================================
class CompetitionDetailScreen extends StatefulWidget {
  final String competitorId;
  final String? competitorName;

  const CompetitionDetailScreen({
    super.key,
    required this.competitorId,
    this.competitorName,
  });

  @override
  State<CompetitionDetailScreen> createState() =>
      _CompetitionDetailScreenState();
}

class _CompetitionDetailScreenState extends State<CompetitionDetailScreen>
    with TickerProviderStateMixin, CompetitionAnimationMixin {
  late AnimationController _bgController;
  ComparisonCategory _selectedCategory = ComparisonCategory.overall;
  final Set<String> _expandedMetrics = {};
  // Removed unused _currentUserId

  @override
  void initState() {
    super.initState();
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

  @override
  void dispose() {
    _bgController.dispose();
    disposeCompetitionAnimations();
    super.dispose();
  }

  void _showRemoveCompetitorDialog(CompetitionDetailData data) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_rounded, color: Color(0xFFEF4444)),
            const SizedBox(width: 12),
            const Text('Remove Competitor'),
          ],
        ),
        content: Text(
          'Are you sure you want to remove ${data.competitor.name} from your competition list?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _removeCompetitor();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  Future<void> _removeCompetitor() async {
    try {
      final provider = context.read<BattleChallengeProvider>();
      final ok = await provider.removeCompetitor(widget.competitorId);
      if (!mounted) return;
      if (ok) {
        SnackbarService().showSuccess('Competitor removed');
        if (GoRouter.maybeOf(context) != null) {
          context.pop();
        } else {
          Navigator.maybePop(context);
        }
      } else {
        SnackbarService().showError(
          provider.error ?? 'Failed to remove competitor',
        );
      }
    } catch (e) {
      logE('❌ Error removing competitor: $e');
      if (mounted) {
        SnackbarService().showError('Failed to remove competitor');
      }
    }
  }

  void _selectCategory(ComparisonCategory category) {
    HapticFeedback.selectionClick();
    setState(() => _selectedCategory = category);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              context.read<BattleChallengeProvider>().clearSelectedBattle();
              if (GoRouter.maybeOf(context) != null) {
                context.pop();
              } else {
                Navigator.maybePop(context);
              }
            },
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white10
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.arrow_back_rounded,
                color: isDark ? Colors.white : Colors.black87,
                size: 20,
              ),
            ),
          ),
        ),
        title: Consumer<BattleChallengeProvider>(
          builder: (context, provider, child) {
            final data = _buildDetailData(provider);
            if (data == null) return const Text('Battle Details');
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'You vs ${data.competitor.name}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                Text(
                  'Updated ${provider.lastRefreshed != null ? DateHelper.timeAgo(provider.lastRefreshed!) : 'never'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            );
          },
        ),
        actions: [],
      ),
      extendBodyBehindAppBar: true,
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
          SafeArea(
            child: Consumer<BattleChallengeProvider>(
              builder: (context, provider, child) {
                if (provider.isLoading && !provider.hasChallenge) {
                  return _buildLoadingState(isDark);
                }

                if (provider.error != null && !provider.hasChallenge) {
                  return _buildErrorState(isDark, provider.error!);
                }

                final data = _buildDetailData(provider);
                if (data == null) {
                  return _buildNotFoundState(isDark);
                }

                return AnimatedBuilder(
                  animation: entryAnimationsListenable,
                  builder: (context, child) {
                    return SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 32),
                      child: Opacity(
                        opacity: fadeIn,
                        child: Transform.translate(
                          offset: Offset(0, slideUp),
                          child: Column(
                            children: [
                              const SizedBox(
                                height: 10,
                              ), // Reduced space since AppBar is fixed now
                              // Epic Battle Header
                              EpicBattleHeader(
                                user: data.user,
                                competitor: data.competitor,
                              ),

                              const SizedBox(height: 20),

                              // Live Score Tracker
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: LiveScoreProgress(
                                  userScore: data.user.totalScore,
                                  competitorScore: data.competitor.totalScore,
                                  userName: 'You',
                                  competitorName: data.competitor.name,
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Category Selector
                              CategoryTabBar(
                                selectedCategory: _selectedCategory,
                                onCategorySelected: _selectCategory,
                              ),

                              const SizedBox(height: 24),

                              // Radar Chart
                              if (_selectedCategory ==
                                  ComparisonCategory.overall)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: _buildRadarChart(isDark, data),
                                ),

                              // Bar Chart for specific category
                              if (_selectedCategory !=
                                  ComparisonCategory.overall)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: _buildCategoryChart(isDark, data),
                                ),

                              const SizedBox(height: 24),

                              // Metric Cards
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: _buildMetricCards(data),
                              ),

                              const SizedBox(height: 24),

                              // Dual Progress Rings
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: GradientCard(
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Overall Completion',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      DualProgressRing(
                                        userProgress: data.user.completionRate,
                                        competitorProgress:
                                            data.competitor.completionRate,
                                        userLabel: 'You',
                                        competitorLabel: data.competitor.name
                                            .split(' ')
                                            .first,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Winner Badge
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: WinnerStatusBadge(
                                  isUserWinning: data.isUserWinning,
                                  isTied: data.isTied,
                                  pointDifference: data.pointDifference,
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Streak Comparison
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: GradientCard(
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Streak Battle',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      StreakCompareRow(
                                        userStreak: data.user.currentStreak,
                                        competitorStreak:
                                            data.competitor.currentStreak,
                                        userLongest: data.user.longestStreak,
                                        competitorLongest:
                                            data.competitor.longestStreak,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Action Buttons
                              _buildActionButtons(isDark, data),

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
          ),
        ],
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
            'Loading battle data...',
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
      child: Padding(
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

  Widget _buildNotFoundState(bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white10
                    : Colors.black.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_off_rounded,
                size: 48,
                color: isDark ? Colors.white24 : Colors.black26,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Competitor Not Found',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This competitor may have been removed from your list.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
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
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadarChart(bool isDark, CompetitionDetailData data) {
    final colorScheme = Theme.of(context).colorScheme;
    return GradientCard(
      child: Column(
        children: [
          const Text(
            'Performance Comparison',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Center(
            child: RadarComparisonChart(
              datasets: data.radarData,
              labels: data.radarLabels,
              size: 250,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildLegendItem('You', colorScheme.primary),
              _buildLegendItem(data.competitor.name, colorScheme.secondary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(width: 16, height: 16, color: color),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _buildCategoryChart(bool isDark, CompetitionDetailData data) {
    final colorScheme = Theme.of(context).colorScheme;
    ChartDataPoint userPoint;
    ChartDataPoint competitorPoint;

    switch (_selectedCategory) {
      case ComparisonCategory.tasks:
        userPoint = ChartDataPoint(
          label: 'You',
          value: data.user.tasksCompletionRate,
          color: colorScheme.primary,
        );
        competitorPoint = ChartDataPoint(
          label: data.competitor.name,
          value: data.competitor.tasksCompletionRate,
          color: colorScheme.secondary,
        );
        break;
      case ComparisonCategory.goals:
        userPoint = ChartDataPoint(
          label: 'You',
          value: data.user.goalsProgress,
          color: colorScheme.primary,
        );
        competitorPoint = ChartDataPoint(
          label: data.competitor.name,
          value: data.competitor.goalsProgress,
          color: colorScheme.secondary,
        );
        break;
      case ComparisonCategory.buckets:
        userPoint = ChartDataPoint(
          label: 'You',
          value: data.user.bucketCompletionRate,
          color: colorScheme.primary,
        );
        competitorPoint = ChartDataPoint(
          label: data.competitor.name,
          value: data.competitor.bucketCompletionRate,
          color: colorScheme.secondary,
        );
        break;
      case ComparisonCategory.diary:
        userPoint = ChartDataPoint(
          label: 'You',
          value: (data.user.diaryEntries / 30) * 100,
          color: colorScheme.primary,
        );
        competitorPoint = ChartDataPoint(
          label: data.competitor.name,
          value: (data.competitor.diaryEntries / 30) * 100,
          color: colorScheme.secondary,
        );
        break;
      case ComparisonCategory.streaks:
        userPoint = ChartDataPoint(
          label: 'You',
          value: (data.user.currentStreak / 30) * 100,
          color: colorScheme.primary,
        );
        competitorPoint = ChartDataPoint(
          label: data.competitor.name,
          value: (data.competitor.currentStreak / 30) * 100,
          color: colorScheme.secondary,
        );
        break;
      default:
        return const SizedBox();
    }

    return GradientCard(
      child: Column(
        children: [
          Text(
            _selectedCategory.toString().split('.').last.toUpperCase(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: Row(
              children: [
                Expanded(
                  child: _buildCategoryBar(
                    label: 'You',
                    value: userPoint.value,
                    color: userPoint.color,
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _buildCategoryBar(
                    label: data.competitor.name.split(' ').first,
                    value: competitorPoint.value,
                    color: competitorPoint.color,
                    isDark: isDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBar({
    required String label,
    required double value,
    required Color color,
    required bool isDark,
  }) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          height: 140,
          width: 60,
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white10
                : Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 140 * (value / 100).clamp(0.0, 1.0),
              width: 60,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [color, color.withValues(alpha: 0.7)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  '${value.toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCards(CompetitionDetailData data) {
    return Column(
      children: data.metricComparisons.map((metric) {
        return EntryAnimationWrapper(
          index: data.metricComparisons.indexOf(metric),
          child: MetricComparisonCard(
            metric: metric,
            initiallyExpanded: _expandedMetrics.contains(metric.category),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildActionButtons(bool isDark, CompetitionDetailData data) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => _showRemoveCompetitorDialog(data),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colorScheme.error, colorScheme.errorContainer],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.error.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.person_remove_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Remove',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  CompetitionDetailData? _buildDetailData(BattleChallengeProvider provider) {
    if (provider.userStats == null) return null;

    final userStats = provider.userStats!;

    // Find competitor stats safely (avoid throwing inside build)
    final matches = provider.competitorsWithProfiles.where(
      (c) => c.competitor.id == widget.competitorId,
    );
    if (matches.isEmpty) return null;
    final competitorMatch = matches.first;
    final competitorStats = competitorMatch.score;
    if (competitorStats == null) return null;

    return CompetitionDetailData(
      user: CompetitorData(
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
      competitor: CompetitorData(
        id: competitorStats.profile.id,
        name: competitorMatch.displayName,
        profileUrl: competitorMatch.profileUrl,
        totalScore: competitorStats.totalPoints,
        globalRank: competitorStats.globalRank,
        currentStreak: competitorStats.currentStreak,
        longestStreak: competitorStats.longestStreak,
        completionRate: competitorStats.completionRate,
        totalRewards: competitorStats.totalRewards,
        averageRating: competitorStats.ratingAverage,
        isOwner: false,
        dailyTasksCompleted: competitorStats.tasksCompletedToday,
        dailyTasksTotal: competitorStats.tasksTotalToday,
        weeklyTasksCompleted: competitorStats.weekTasksCompleted,
        weeklyTasksTotal: competitorStats.weekTasksTotal,
        dailyCompletionRate: competitorStats.todayCompletionRate,
        weeklyCompletionRate: competitorStats.weekTasksCompletionRate,
        activeGoals: competitorStats.activeGoals,
        completedGoals: competitorStats.completedGoals,
        goalsProgress: competitorStats.goalsProgress,
        bucketsCompleted: competitorStats.bucketsCompleted,
        bucketsTotal: competitorStats.bucketsTotal,
        bucketCompletionRate: competitorStats.bucketsCompletionRate,
        diaryEntries: competitorStats.diaryEntriesThisWeek,
        moodAverage: competitorStats.moodAverage,
        lastMoodEmoji: competitorStats.diaryStats.lastdayMood?.emoji ?? '😐',
        taskPoints: competitorStats.taskScore,
        goalPoints: competitorStats.goalScore,
        bucketPoints: competitorStats.bucketScore,
        diaryPoints: competitorStats.diaryScore,
        streakPoints: competitorStats.streakScore,
      ),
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
