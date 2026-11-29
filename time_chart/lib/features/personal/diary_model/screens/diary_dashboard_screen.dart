import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/diary_model/widgets/diary_calendar_widget.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'dart:math' as math;

import '../../../../../widgets/logger.dart';
import '../../../../../widgets/metric_indicators.dart';
import '../../../../../reward_tags/reward_scratch_card.dart';
import '../../task_model/personal_sidebar.dart';
import '../models/diary_entry_model.dart';
import '../providers/diary_provider.dart';

import '../../../../widgets/feature_info_widgets.dart';
import '../../../../core/utils/security_service.dart';
import '../../../../config/pin_entry_screen.dart';
import 'package:flutter/foundation.dart'; // For compute
import '../../../../../widgets/circular_progress_indicator.dart';
import '../../../../../widgets/bar_progress_indicator.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';
import 'package:time_chart/core/theme/app_layout.dart';

class DiaryDashboardScreen extends StatefulWidget {
  const DiaryDashboardScreen({super.key});

  @override
  State<DiaryDashboardScreen> createState() => _DiaryDashboardScreenState();
}

class _DiaryDashboardScreenState extends State<DiaryDashboardScreen>
    with TickerProviderStateMixin {
  final _scrollController = ScrollController();

  List<DiaryEntryModel> _allEntries = [];
  bool _isLoading = true;
  bool _hasTodayEntry = false;
  DiaryEntryModel? _todayEntry;

  // Statistics
  int _totalEntries = 0;
  int _currentStreak = 0;
  int _longestStreak = 0;
  double _averageMood = 0;
  Map<String, int> _moodDistribution = {};
  int _totalWords = 0;
  double _consistencyScore = 0.0;

  late AnimationController _pulseController;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _pulseAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool _isDiaryLocked = false;
  bool _isCheckingAuth = true;
  String? _lastStatsSignature;

  @override
  void initState() {
    super.initState();
    logI('📊 Initializing DiaryDashboardScreen');

    _initAnimations();
    _checkDiaryAuth();
  }

  Future<void> _checkDiaryAuth() async {
    final hasPin = await SecurityService().hasPinSet();
    final isDiaryLockDirect = await SecurityService().isDiaryLockEnabled();
    if (!mounted) return;

    final security = context.read<SettingsProvider>().security;
    final bool requireLock =
        hasPin && (security.requireAuthFor.diary || isDiaryLockDirect);

    if (!requireLock) {
      if (mounted) {
        setState(() {
          _isDiaryLocked = false;
          _isCheckingAuth = false;
        });
      }
      return;
    }

    // Diary Lock is active - we just set the flag.
    // The build method will render the PinEntryScreen inline!
    if (mounted) {
      setState(() {
        _isDiaryLocked = true;
        _isCheckingAuth = false;
      });
    }
  }

  void _onDiaryUnlocked() {
    if (mounted) {
      setState(() {
        _isDiaryLocked = false;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<DiaryProvider>(context);

    _allEntries = List.from(provider.entries);
    _isLoading = provider.isLoading;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    try {
      _todayEntry = _allEntries.firstWhere(
        (e) => _isSameDay(e.entryDate, today),
      );
      _hasTodayEntry = true;
      _consistencyScore = _todayEntry?.metadata?.consistencyScore ?? 0.0;
    } catch (_) {
      _todayEntry = null;
      _hasTodayEntry = false;
      if (_allEntries.isNotEmpty) {
        _consistencyScore = _allEntries.first.metadata?.consistencyScore ?? 0.0;
      }
    }

    final statsSignature = _allEntries
        .map((e) => '${e.id}:${e.updatedAt.millisecondsSinceEpoch}')
        .join('|');
    if (statsSignature != _lastStatsSignature) {
      _lastStatsSignature = statsSignature;
      _calculateStatistics(_allEntries);
    }

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _pulseController.stop();
      _pulseController.value = 0.0;
      _fadeController.value = 1.0;
      _slideController.value = 1.0;
    } else {
      if (_hasTodayEntry) {
        _pulseController.stop();
        _pulseController.value = 0.0;
      } else if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
      if (!_fadeController.isAnimating &&
          !_fadeController.isCompleted &&
          !_isLoading) {
        _fadeController.forward();
        _slideController.forward();
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _initAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _fadeAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );
  }

  Future<void> _calculateStatistics(List<DiaryEntryModel> entries) async {
    // Scalability: Move heavy processing to background thread
    final stats = await compute(_heavyStatsCalculation, entries);

    if (!mounted) return;

    setState(() {
      _totalEntries = stats.totalEntries;
      _currentStreak = stats.currentStreak;
      _longestStreak = stats.longestStreak;
      _averageMood = stats.averageMood;
      _moodDistribution = stats.moodDistribution;
      _totalWords = stats.totalWords;

      // Update entry-specific derived values
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      try {
        _todayEntry = entries.firstWhere((e) => _isSameDay(e.entryDate, today));
        _hasTodayEntry = true;
        _consistencyScore = _todayEntry?.metadata?.consistencyScore ?? 0.0;
      } catch (e) {
        _todayEntry = null;
        _hasTodayEntry = false;
        if (entries.isNotEmpty) {
          final latest = entries.first;
          _consistencyScore = latest.metadata?.consistencyScore ?? 0.0;
        }
      }
    });

    logD('Stats calculation completed in Isolate');
  }

  bool _isSameDay(DateTime a, DateTime b) {
    final aLocal = a.toLocal();
    final bLocal = b.toLocal();
    return aLocal.year == bLocal.year &&
        aLocal.month == bLocal.month &&
        aLocal.day == bLocal.day;
  }

  void _navigateToNewEntry() {
    final now = DateTime.now();
    final entriesThisMonth = _allEntries
        .where(
          (e) => e.entryDate.year == now.year && e.entryDate.month == now.month,
        )
        .length;

    if (!EntitlementGuard.canAccessDiary(
      context: context,
      currentMonthEntryCount: entriesThisMonth,
    )) {
      return;
    }

    logD('Navigating to new entry');
    HapticFeedback.mediumImpact();
    context.pushNamed('diaryEntryScreen');
  }

  void _navigateToEntry(DiaryEntryModel entry) {
    logD('Navigating to entry: ${entry.id}');
    context.pushNamed(
      'diaryEntryDetailScreen',
      pathParameters: {'entryId': entry.id},
      extra: entry,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isCheckingAuth) {
      return Scaffold(body: const Center(child: FuturisticLoadingIndicator()));
    }

    if (_isDiaryLocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Diary Locked'), elevation: 0),
        body: PinEntryScreen(
          title: 'Diary Locked',
          message: 'Enter 4-digit PIN to access private diary',
          isSettingPin: false,
          onSuccess: _onDiaryUnlocked,
        ),
      );
    }

    return Scaffold(
      appBar: _buildAppBar(theme),
      body: SafeArea(
        top: false,
        child: Consumer<DiaryProvider>(
          builder: (context, diaryProvider, _) {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            DiaryEntryModel? liveTodayEntry;
            try {
              liveTodayEntry = diaryProvider.entries.firstWhere(
                (e) => _isSameDay(e.entryDate, today),
              );
            } catch (_) {}

            final bool hasToday = liveTodayEntry != null || _hasTodayEntry;
            final activeTodayEntry = liveTodayEntry ?? _todayEntry;

            return Stack(
              children: [
                Container(
                  child: diaryProvider.isLoading
                      ? _buildLoadingState(theme)
                      : CustomScrollView(
                          controller: _scrollController,
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          slivers: [
                            SliverToBoxAdapter(
                              child: SlideTransition(
                                position: _slideAnimation,
                                child: FadeTransition(
                                  opacity: _fadeAnimation,
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Today's Status Card
                                        _buildTodayStatusCard(
                                          theme,
                                          todayEntry: activeTodayEntry,
                                          hasTodayEntry: hasToday,
                                        ),
                                        const SizedBox(height: 20),

                                        // Scratch Card Reward (if earned today)
                                        if (hasToday &&
                                            activeTodayEntry != null &&
                                            activeTodayEntry.hasReward) ...[
                                          Center(
                                            child: PremiumRewardBox(
                                              taskId: activeTodayEntry.id,
                                              taskType: 'diary',
                                              taskTitle:
                                                  'Diary Entry: ${DateFormat('MMM d').format(activeTodayEntry.entryDate)}',
                                              rewardPackage: activeTodayEntry
                                                  .rewardPackage!,
                                              width:
                                                  MediaQuery.of(
                                                    context,
                                                  ).size.width *
                                                  0.9,
                                              height: 120,
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                        ],

                                        // Quick Stats Row
                                        _buildQuickStatsRow(theme),
                                        const SizedBox(height: 20),

                                        // Consistency Card (Attendance)
                                        RepaintBoundary(
                                          child: _buildConsistencyCard(theme),
                                        ),
                                        const SizedBox(height: 20),

                                        // Streak Card
                                        RepaintBoundary(
                                          child: _buildStreakCard(theme),
                                        ),
                                        const SizedBox(height: 20),

                                        // Mood Analytics Card
                                        RepaintBoundary(
                                          child: _buildMoodAnalyticsCard(theme),
                                        ),
                                        const SizedBox(height: 20),

                                        // Writing Stats Card
                                        _buildWritingStatsCard(theme),
                                        const SizedBox(height: 20),

                                        // Weekly Calendar
                                        _buildWeeklyCalendar(
                                          theme,
                                          entries: diaryProvider.entries,
                                        ),
                                        const SizedBox(height: 100),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              shape: BoxShape.circle,
            ),
            child: FuturisticLoadingIndicator(
              color: theme.colorScheme.primary,
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '📖 Loading your diary...',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Fetching your memories',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  User? get _tryCurrentUser {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme) {
    return AppBar(
      title: const Text('Diary Dashboard'),
      centerTitle: false,
      leading:
          (GoRouter.maybeOf(context)?.canPop() ?? Navigator.canPop(context))
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () {
                if (GoRouter.maybeOf(context) != null) {
                  context.pop();
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            )
          : IconButton(
              icon: const Icon(
                Icons.dashboard_outlined,
                color: Colors.blueAccent,
                size: 22,
              ),
              onPressed: () => TaskSidebarController.to.toggleSidebar(),
            ),
      actions: [
        IconButton(
          onPressed: () {
            final user = _tryCurrentUser;
            final signupDate = user?.createdAt != null
                ? DateTime.tryParse(user!.createdAt)
                : null;

            DiaryCalendarWidget.show(
              context,
              entries: _allEntries,
              userSignupDate: signupDate,
            );
          },
          icon: Icon(
            Icons.calendar_month_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
            size: 24,
          ),
          tooltip: 'Diary Calendar',
        ),
        IconButton(
          onPressed: () => context.pushNamed('diaryListScreen'),
          icon: Icon(
            Icons.list_alt_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
            size: 24,
          ),
          tooltip: 'View All Entries',
        ),
        IconButton(
          onPressed: () =>
              FeatureInfoCard.showEliteDialog(context, EliteFeatures.diary),
          icon: Icon(
            Icons.help_outline_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            size: 22,
          ),
          tooltip: 'How It Works',
        ),
      ],
    );
  }

  Widget _buildTodayStatusCard(
    ThemeData theme, {
    DiaryEntryModel? todayEntry,
    bool hasTodayEntry = false,
  }) {
    final now = DateTime.now();
    final colorScheme = theme.colorScheme;
    final isDone = hasTodayEntry || _hasTodayEntry;
    final currentEntry = todayEntry ?? _todayEntry;

    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: isDone ? 1.0 : _pulseAnimation.value,
          child: child,
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            colors: isDone
                ? [const Color(0xFF4CAF50), const Color(0xFF2E7D32)]
                : [colorScheme.primary, colorScheme.secondary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: (isDone ? Colors.green : colorScheme.primary).withValues(
                alpha: 0.3,
              ),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: isDone && currentEntry != null
                ? () => _navigateToEntry(currentEntry)
                : _navigateToNewEntry,
            child: Padding(
              padding: EdgeInsets.all(context.isCompact ? 16 : 24),
              child: Row(
                children: [
                  // Left Side - Date and Status
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            DateFormat('EEEE').format(now),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          DateFormat('MMMM d').format(now),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: context.isCompact ? 22 : 28,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          '${now.year}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.isCompact ? 10 : 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isDone
                                    ? Icons.check_circle
                                    : Icons.pending_actions,
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  isDone
                                      ? 'Entry Complete! ✨'
                                      : 'Waiting for your story',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: context.isCompact ? 10 : 14),
                  // Right Side - Action Button
                  SizedBox(
                    width: context.isCompact ? 76 : 92,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: context.isCompact ? 60 : 80,
                          height: context.isCompact ? 60 : 80,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 15,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Icon(
                            isDone ? Icons.visibility : Icons.add,
                            color: isDone ? Colors.green : colorScheme.primary,
                            size: context.isCompact ? 28 : 36,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isDone ? 'View Entry' : 'Write Now',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickStatsRow(ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            theme,
            icon: Icons.numbers_rounded,
            value: '$_totalEntries',
            label: 'Total Entries',
            color: theme.colorScheme.primary,
            gradient: [
              theme.colorScheme.primary.withValues(alpha: 0.1),
              theme.colorScheme.primary.withValues(alpha: 0.05),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            theme,
            icon: Icons.verified_user_rounded,
            value: '${_consistencyScore.toStringAsFixed(1)}%',
            label: 'Consistency',
            color: Colors.orange,
            gradient: [
              Colors.orange.withValues(alpha: 0.1),
              Colors.orange.withValues(alpha: 0.05),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            theme,
            icon: Icons.text_fields_rounded,
            value: _totalWords.toString(),
            label: 'Words',
            color: theme.colorScheme.secondary,
            gradient: [
              theme.colorScheme.secondary.withValues(alpha: 0.1),
              theme.colorScheme.secondary.withValues(alpha: 0.05),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConsistencyCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final isGood = _consistencyScore >= 75;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isGood
              ? Colors.green.withValues(alpha: 0.3)
              : colorScheme.outlineVariant,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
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
                      'Attendance Rate',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Your diary consistency score',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isGood
                        ? Colors.green.withValues(alpha: 0.1)
                        : Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isGood ? 'Excellent' : 'Needs Improvement',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isGood ? Colors.green : Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Center(
            child: AdvancedProgressIndicator(
              progress: _consistencyScore / 100,
              size: 120,
              strokeWidth: 12,
              shape: ProgressShape.circular,
              futuristicStyle: true,
              foregroundColor: isGood ? Colors.green : Colors.orange,
              backgroundColor: colorScheme.surfaceContainerHighest,
              labelStyle: ProgressLabelStyle.percentage,
              labelTextStyle: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isGood ? Colors.green : Colors.orange,
              ),
              name: 'Consistency',
              namePosition: ProgressLabelPosition.bottom,
              nameTextStyle: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              animated:
                  !(MediaQuery.maybeDisableAnimationsOf(context) ?? false),
              animationDuration: const Duration(milliseconds: 1000),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Keep writing every day to maintain a 100% attendance record, just like a star student! 🌟',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    ThemeData theme, {
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required List<Color> gradient,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStreakCard(ThemeData theme) {
    final streakPercentage = (_currentStreak % 7) / 7;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF9800), Color(0xFFFF5722)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          children: [
            // Streak Fire Icon
            Container(
              width: context.isCompact ? 64 : 90,
              height: context.isCompact ? 64 : 90,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  '🔥',
                  style: TextStyle(fontSize: context.isCompact ? 28 : 40),
                ),
              ),
            ),
            SizedBox(width: context.isCompact ? 12 : 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Current Streak',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _currentStreak == 1
                        ? '1 Day Strong!'
                        : '$_currentStreak Days Strong! 💪',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Next milestone: 7 days',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${7 - (_currentStreak % 7)} days to go',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      CustomProgressIndicator(
                        progress: streakPercentage,
                        progressBarName: '',
                        progressColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.3),
                        baseHeight: 8,
                        progressLabelDisplay: ProgressLabelDisplay.none,
                        borderRadius: 8,
                        padding: EdgeInsets.zero,
                        margin: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.emoji_events,
                        color: Colors.amber,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Best: $_longestStreak days',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMoodAnalyticsCard(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.purple.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.insights,
                  size: 24,
                  color: Colors.purple,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mood Analytics',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Your emotional patterns',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_moodDistribution.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.purple.withValues(alpha: 0.06),
                    theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.25,
                    ),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.3,
                  ),
                ),
              ),
              child: Column(
                children: [
                  // 5 Mood Emojis Preview
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: ['Amazing', 'Good', 'Okay', 'Sad', 'Rough'].map((
                      mood,
                    ) {
                      final color = _getMoodColor(mood);
                      return Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: EdgeInsets.all(
                                context.isCompact ? 6 : 9,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: color.withValues(alpha: 0.25),
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                _getMoodEmoji(mood),
                                style: TextStyle(
                                  fontSize: context.isCompact ? 16 : 20,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                mood,
                                maxLines: 1,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Mood Data Yet',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Select your mood when writing entries to unlock insights & emotional patterns.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _hasTodayEntry && _todayEntry != null
                          ? () => _navigateToEntry(_todayEntry!)
                          : _navigateToNewEntry,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.purple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.purple.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_reaction_outlined,
                              size: 16,
                              color: Colors.purple,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _hasTodayEntry
                                    ? 'Add Mood to Today\'s Entry'
                                    : 'Record Today\'s Mood',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.purple,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // Average Mood Score
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _getMoodColor(
                      _getMoodLabel(_averageMood),
                    ).withValues(alpha: 0.1),
                    _getMoodColor(
                      _getMoodLabel(_averageMood),
                    ).withValues(alpha: 0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Text(
                    _getMoodEmoji(_getMoodLabel(_averageMood)),
                    style: const TextStyle(fontSize: 36),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Average Mood',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${_averageMood.toStringAsFixed(1)}/10',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: _getMoodColor(_getMoodLabel(_averageMood)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TaskMetricIndicator(
                    type: TaskMetricType.rating,
                    value: _averageMood / 2,
                    size: 20,
                    showLabel: false,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Mood Distribution
            ...['Amazing', 'Good', 'Okay', 'Sad', 'Rough'].map((mood) {
              final count = _moodDistribution[mood] ?? 0;
              final total = _moodDistribution.values.fold<int>(
                0,
                (a, b) => a + b,
              );
              final percentage = total > 0 ? count / total : 0.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Text(
                      _getMoodEmoji(mood),
                      style: const TextStyle(fontSize: 22),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 55,
                      child: Text(
                        mood,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Expanded(
                      child: CustomProgressIndicator(
                        progress: percentage.clamp(0.0, 1.0),
                        progressBarName: '',
                        baseHeight: 10,
                        borderRadius: 5,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        gradientColors: [
                          _getMoodColor(mood).withValues(alpha: 0.7),
                          _getMoodColor(mood),
                        ],
                        animationDuration: const Duration(milliseconds: 600),
                        animated:
                            !(MediaQuery.maybeDisableAnimationsOf(context) ??
                                false),
                        progressLabelDisplay: ProgressLabelDisplay.none,
                        padding: EdgeInsets.zero,
                        margin: EdgeInsets.zero,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 30,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '$count',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _getMoodColor(mood),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildWritingStatsCard(ThemeData theme) {
    final avgWords = _totalEntries > 0
        ? (_totalWords / _totalEntries).round()
        : 0;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_note,
                  size: 24,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Writing Stats',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Your writing journey',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _buildWritingStat(
                  theme,
                  icon: Icons.article,
                  value: _formatNumber(_totalWords),
                  label: 'Total Words',
                  color: Colors.blue,
                ),
              ),
              Container(
                height: 60,
                width: 1,
                color: theme.colorScheme.outline.withValues(alpha: 0.2),
              ),
              Expanded(
                child: _buildWritingStat(
                  theme,
                  icon: Icons.text_fields,
                  value: '$avgWords',
                  label: 'Avg/Entry',
                  color: Colors.green,
                ),
              ),
              Container(
                height: 60,
                width: 1,
                color: theme.colorScheme.outline.withValues(alpha: 0.2),
              ),
              Expanded(
                child: _buildWritingStat(
                  theme,
                  icon: Icons.auto_stories,
                  value: '${(_totalWords / 250).round()}',
                  label: 'Pages',
                  color: Colors.purple,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // FIXED: Changed '\$number' to '\$number'
  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(1)}K';
    }
    return '$number';
  }

  Widget _buildWritingStat(
    ThemeData theme, {
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 10),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildWeeklyCalendar(
    ThemeData theme, {
    List<DiaryEntryModel>? entries,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final activeEntries = entries ?? _allEntries;

    // Get the start of the current week (Monday)
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.calendar_today,
                  size: 24,
                  color: Colors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This Week',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${DateFormat('MMM d').format(weekStart)} - ${DateFormat('MMM d').format(weekStart.add(const Duration(days: 6)))}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: weekDays.map((day) {
              final hasEntry = activeEntries.any(
                (e) => _isSameDay(e.entryDate, day),
              );
              final isToday = _isSameDay(day, today);
              final isFuture = day.isAfter(today);
              final double circleSize = context.isCompact ? 30 : 38;

              return Expanded(
                child: GestureDetector(
                  onTap: hasEntry
                      ? () {
                          final entry = activeEntries.firstWhere(
                            (e) => _isSameDay(e.entryDate, day),
                          );
                          _navigateToEntry(entry);
                        }
                      : isToday || !isFuture
                      ? _navigateToNewEntry
                      : null,
                  child: Column(
                    children: [
                      Text(
                        DateFormat('E').format(day).substring(0, 2),
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isToday
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: isToday
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 10),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: circleSize,
                        height: circleSize,
                        decoration: BoxDecoration(
                          gradient: hasEntry
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFF4CAF50),
                                    Color(0xFF2E7D32),
                                  ],
                                )
                              : isToday
                              ? LinearGradient(
                                  colors: [
                                    theme.colorScheme.primary,
                                    theme.colorScheme.primary.withValues(
                                      alpha: 0.8,
                                    ),
                                  ],
                                )
                              : null,
                          color: isToday || hasEntry
                              ? null
                              : isFuture
                              ? theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.5)
                              : theme.colorScheme.errorContainer.withValues(
                                  alpha: 0.3,
                                ),
                          shape: BoxShape.circle,
                          border: isToday && !hasEntry
                              ? Border.all(
                                  color: theme.colorScheme.primary,
                                  width: 2,
                                )
                              : null,
                          boxShadow: (isToday || hasEntry)
                              ? [
                                  BoxShadow(
                                    color:
                                        (hasEntry
                                                ? Colors.green
                                                : theme.colorScheme.primary)
                                            .withValues(alpha: 0.3),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: Center(
                          child: hasEntry
                              ? Icon(
                                  Icons.check,
                                  color: Colors.white,
                                  size: context.isCompact ? 16 : 20,
                                )
                              : Text(
                                  '${day.day}',
                                  style: TextStyle(
                                    color: isToday
                                        ? Colors.white
                                        : isFuture
                                        ? theme.colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.5)
                                        : theme.colorScheme.error,
                                    fontWeight: isToday
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    fontSize: context.isCompact ? 12 : 14,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          // Legend
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 6,
              children: [
                _buildLegendItem(theme, Colors.green, 'Completed'),
                _buildLegendItem(theme, theme.colorScheme.primary, 'Today'),
                _buildLegendItem(
                  theme,
                  theme.colorScheme.error.withValues(alpha: 0.5),
                  'Missed',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(ThemeData theme, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  String _getMoodEmoji(String mood) {
    switch (mood.toLowerCase()) {
      case 'amazing':
        return '😄';
      case 'great':
        return '😄';
      case 'good':
        return '😊';
      case 'okay':
        return '😐';
      case 'sad':
        return '😔';
      case 'bad':
        return '😔';
      case 'rough':
        return '😢';
      case 'terrible':
        return '😢';
      default:
        return '😊';
    }
  }

  Color _getMoodColor(String mood) {
    switch (mood.toLowerCase()) {
      case 'amazing':
        return const Color(0xFF4CAF50);
      case 'great':
        return const Color(0xFF4CAF50);
      case 'good':
        return const Color(0xFF8BC34A);
      case 'okay':
        return const Color(0xFFFFC107);
      case 'sad':
        return const Color(0xFFFF9800);
      case 'bad':
        return const Color(0xFFFF9800);
      case 'rough':
        return const Color(0xFFF44336);
      case 'terrible':
        return const Color(0xFFF44336);
      default:
        return Colors.grey;
    }
  }

  String _getMoodLabel(double averageMood) {
    if (averageMood >= 9) return 'Amazing';
    if (averageMood >= 7) return 'Good';
    if (averageMood >= 5) return 'Okay';
    if (averageMood >= 3) return 'Sad';
    return 'Rough';
  }
}

// ============================================================
// 📊 STATS ISOLATE LOGIC
// ============================================================

class DiaryStats {
  final int totalEntries;
  final int weeklyEntries;
  final int monthlyEntries;
  final int currentStreak;
  final int longestStreak;
  final double averageMood;
  final Map<String, int> moodDistribution;
  final int totalWords;

  DiaryStats({
    required this.totalEntries,
    required this.weeklyEntries,
    required this.monthlyEntries,
    required this.currentStreak,
    required this.longestStreak,
    required this.averageMood,
    required this.moodDistribution,
    required this.totalWords,
  });
}

DiaryStats _heavyStatsCalculation(List<DiaryEntryModel> entries) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final weekAgo = today.subtract(const Duration(days: 7));
  final monthAgo = today.subtract(const Duration(days: 30));

  final totalEntries = entries.length;

  final weeklyEntries = entries
      .where(
        (e) =>
            e.entryDate.isAfter(weekAgo) ||
            _isSameDayStatic(e.entryDate, weekAgo),
      )
      .length;

  final monthlyEntries = entries
      .where(
        (e) =>
            e.entryDate.isAfter(monthAgo) ||
            _isSameDayStatic(e.entryDate, monthAgo),
      )
      .length;

  // Streak Calculation
  int currentStreak = 0;
  int longestStreak = 0;

  if (entries.isNotEmpty) {
    final sorted = List<DiaryEntryModel>.from(entries)
      ..sort((a, b) => b.entryDate.compareTo(a.entryDate));

    // Current Streak
    bool foundStart = false;
    DateTime checkDate = today;
    for (final entry in sorted) {
      final entryDate = DateTime(
        entry.entryDate.year,
        entry.entryDate.month,
        entry.entryDate.day,
      );
      if (_isSameDayStatic(entryDate, today) ||
          _isSameDayStatic(
            entryDate,
            today.subtract(const Duration(days: 1)),
          )) {
        foundStart = true;
        checkDate = entryDate;
        break;
      }
    }

    if (foundStart) {
      int streak = 0;
      while (true) {
        final dateToSearch = checkDate;
        final hasEntry = sorted.any(
          (e) => _isSameDayStatic(e.entryDate, dateToSearch),
        );
        if (hasEntry) {
          streak++;
          checkDate = checkDate.subtract(const Duration(days: 1));
        } else {
          break;
        }
      }
      currentStreak = streak;
    }

    // Longest Streak
    int longest = 0;
    int current = 0;
    DateTime? lastDate;
    for (final entry in sorted.reversed) {
      final entryDate = DateTime(
        entry.entryDate.year,
        entry.entryDate.month,
        entry.entryDate.day,
      );
      if (lastDate == null ||
          entryDate.difference(lastDate).inDays == 1 ||
          _isSameDayStatic(entryDate, lastDate)) {
        current++;
      } else {
        longest = math.max(longest, current);
        current = 1;
      }
      lastDate = entryDate;
    }
    longestStreak = math.max(longest, current);
  }

  // Mood Stats
  final entriesWithMood = entries
      .where((e) => e.mood != null && e.mood!.label != null)
      .toList();
  double averageMood = 0;
  Map<String, int> moodDistribution = {};

  if (entriesWithMood.isNotEmpty) {
    final totalMoodRating = entriesWithMood.fold<double>(
      0,
      (sum, e) => sum + e.mood!.rating.toDouble(),
    );
    averageMood = totalMoodRating / entriesWithMood.length;
    for (final entry in entriesWithMood) {
      final label = entry.mood!.label ?? 'Unknown';
      moodDistribution[label] = (moodDistribution[label] ?? 0) + 1;
    }
  }

  // Word Count
  final totalWords = entries.fold<int>(0, (sum, e) {
    if (e.content == null || e.content!.isEmpty) return sum;
    return sum +
        e.content!.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length;
  });

  return DiaryStats(
    totalEntries: totalEntries,
    weeklyEntries: weeklyEntries,
    monthlyEntries: monthlyEntries,
    currentStreak: currentStreak,
    longestStreak: longestStreak,
    averageMood: averageMood,
    moodDistribution: moodDistribution,
    totalWords: totalWords,
  );
}

bool _isSameDayStatic(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

// ============================================================
// 🎨 OPTIMIZED UI COMPONENTS
// ============================================================

class DashboardHeaderBackground extends StatelessWidget {
  const DashboardHeaderBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
            theme.colorScheme.secondaryContainer.withValues(alpha: 0.2),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -30,
            right: -30,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
              ),
            ),
          ),
          Positioned(
            bottom: -20,
            left: -20,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.secondary.withValues(alpha: 0.1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
