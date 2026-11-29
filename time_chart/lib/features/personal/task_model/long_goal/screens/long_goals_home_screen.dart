// lib/features/personal/task_model/long_goal/create_post_screens/long_goals_home_screen.dart
// v4.1 – Premium App Bar with Overall Progress dial & 4 stat cards,
// matched UI for filter & search with bucket_list_screen & stats_screen.

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';

import '../../../../../widgets/error_handler.dart';
import '../../../../../widgets/feature_info_widgets.dart';
import '../../personal_sidebar.dart';
import '../models/long_goal_model.dart';
import '../providers/long_goals_provider.dart';
import '../widgets/long_goal_card.dart';
import '../widgets/long_goals_options_menu.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';

/// Filter model to hold all filter and search values for long goals
class GoalFilterModel {
  final String? filterType;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? category;
  final String? priority;
  final String? status;
  final String searchQuery;

  const GoalFilterModel({
    this.filterType,
    this.startDate,
    this.endDate,
    this.category,
    this.priority,
    this.status,
    this.searchQuery = '',
  });

  static const empty = GoalFilterModel();

  GoalFilterModel copyWith({
    String? filterType,
    DateTime? startDate,
    DateTime? endDate,
    String? category,
    String? priority,
    String? status,
    String? searchQuery,
    bool clearFilterType = false,
    bool clearStartDate = false,
    bool clearEndDate = false,
    bool clearCategory = false,
    bool clearPriority = false,
    bool clearStatus = false,
  }) {
    return GoalFilterModel(
      filterType: clearFilterType ? null : (filterType ?? this.filterType),
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      category: clearCategory ? null : (category ?? this.category),
      priority: clearPriority ? null : (priority ?? this.priority),
      status: clearStatus ? null : (status ?? this.status),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  bool get hasActiveFilters =>
      (filterType != null && filterType != 'all') ||
      startDate != null ||
      endDate != null ||
      category != null ||
      priority != null ||
      status != null ||
      searchQuery.isNotEmpty;
}

class LongGoalsHomeScreen extends StatefulWidget {
  const LongGoalsHomeScreen({super.key});

  @override
  State<LongGoalsHomeScreen> createState() => _LongGoalsHomeScreenState();
}

class _LongGoalsHomeScreenState extends State<LongGoalsHomeScreen>
    with TickerProviderStateMixin {
  GoalFilterModel _currentFilter = GoalFilterModel.empty;
  late AnimationController _fabAnimationController;
  late Animation<double> _fabAnimation;
  final ScrollController _scrollController = ScrollController();
  bool _showBackToTop = false;
  bool _showTitle = false;

  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _fabAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _fabAnimation = CurvedAnimation(
      parent: _fabAnimationController,
      curve: Curves.easeInOut,
    );

    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _initializeController(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _fabAnimationController.value = 1.0;
    } else if (_fabAnimationController.status == AnimationStatus.dismissed) {
      _fabAnimationController.forward();
    }
  }

  @override
  void dispose() {
    _fabAnimationController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted || !_scrollController.hasClients) return;
    final showTitle = _scrollController.offset > 150;
    if (showTitle != _showTitle) {
      setState(() => _showTitle = showTitle);
    }

    if (_scrollController.offset > 200 && !_showBackToTop) {
      setState(() => _showBackToTop = true);
    } else if (_scrollController.offset <= 200 && _showBackToTop) {
      setState(() => _showBackToTop = false);
    }
  }

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _initializeController({bool forceRefresh = false}) async {
    try {
      final provider = context.read<LongGoalsProvider>();
      final userId = provider.userId ?? _safeCurrentUserId();
      if (userId == null || userId.trim().isEmpty) {
        if (mounted) AppSnackbar.error('Authentication Required');
        return;
      }
      await provider.initialize(userId, forceRefresh: forceRefresh);
    } catch (e) {
      ErrorHandler.handleError(e, null, 'Init error');
      if (mounted) AppSnackbar.error('Initialization Failed');
    }
  }

  void _clearFilters() {
    HapticFeedback.selectionClick();
    setState(() {
      _currentFilter = GoalFilterModel.empty;
      _searchController.clear();
      _isSearching = false;
    });
  }

  List<LongGoalModel> _filterGoals(List<LongGoalModel> goals) {
    var filtered = goals;
    if (_currentFilter.searchQuery.isNotEmpty) {
      final q = _currentFilter.searchQuery.toLowerCase().trim();
      filtered = filtered
          .where(
            (g) =>
                (g.title?.toLowerCase().contains(q) == true) ||
                (g.description?.need?.toLowerCase().contains(q) == true) ||
                (g.description?.motivation?.toLowerCase().contains(q) ==
                    true) ||
                (g.description?.outcome?.toLowerCase().contains(q) == true) ||
                (g.categoryType?.toLowerCase().contains(q) == true) ||
                (g.subTypes?.toLowerCase().contains(q) == true),
          )
          .toList();
    }
    // Filter Type (from quick chips)
    if (_currentFilter.filterType != null &&
        _currentFilter.filterType != 'all') {
      switch (_currentFilter.filterType) {
        case 'active':
          filtered = filtered.where((g) => g.isActive).toList();
          break;
        case 'urgent':
          filtered = filtered
              .where(
                (g) => (g.indicators?.priority ?? '').toLowerCase() == 'urgent',
              )
              .toList();
          break;
        case 'high':
          filtered = filtered
              .where(
                (g) => (g.indicators?.priority ?? '').toLowerCase() == 'high',
              )
              .toList();
          break;
        case 'completed':
          filtered = filtered
              .where(
                (g) =>
                    (g.indicators?.status ?? '').toLowerCase() == 'completed',
              )
              .toList();
          break;
      }
    }
    if (_currentFilter.startDate != null && _currentFilter.endDate != null) {
      filtered = filtered.where((g) {
        final start = g.timeline?.startDate != null
            ? DateTime.tryParse(g.timeline!.startDate!)
            : null;
        final end = g.timeline?.endDate != null
            ? DateTime.tryParse(g.timeline!.endDate!)
            : null;
        if (start == null || end == null) return false;
        return start.isBefore(
              _currentFilter.endDate!.add(const Duration(days: 1)),
            ) &&
            end.isAfter(
              _currentFilter.startDate!.subtract(const Duration(days: 1)),
            );
      }).toList();
    }
    if (_currentFilter.category != null) {
      filtered = filtered
          .where((g) => g.categoryType == _currentFilter.category)
          .toList();
    }
    if (_currentFilter.priority != null) {
      filtered = filtered
          .where(
            (g) =>
                (g.indicators?.priority ?? '').toLowerCase() ==
                _currentFilter.priority!.toLowerCase(),
          )
          .toList();
    }
    if (_currentFilter.status != null) {
      if (_currentFilter.status == 'active') {
        filtered = filtered.where((g) => g.isActive).toList();
      } else {
        filtered = filtered
            .where(
              (g) =>
                  (g.indicators?.status ?? '').toLowerCase() ==
                  _currentFilter.status!.toLowerCase(),
            )
            .toList();
      }
    }
    return filtered;
  }

  int _bestStreak(List<LongGoalModel> goals) {
    var best = 0;
    for (final g in goals) {
      final s = g.indicators?.bestStreak ?? 0;
      if (s > best) best = s;
    }
    return best;
  }

  String? _highestTier(List<LongGoalModel> goals) {
    var bestLevel = 0;
    String? bestName;
    for (final g in goals) {
      final level = g.metadata?.rewardsSummary?.highestTierLevel ?? 0;
      final name = g.metadata?.rewardsSummary?.highestTierAchieved;
      if (level > bestLevel && name != null && name.isNotEmpty) {
        bestLevel = level;
        bestName = name;
      }
    }
    return bestName;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Consumer<LongGoalsProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return const SafeArea(
            top: false,
            child: Scaffold(body: _LoadingState()),
          );
        }

        if (provider.goals.isEmpty) {
          return SafeArea(
            top: false,
            child: Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  icon: const Icon(
                    Icons.dashboard_outlined,
                    color: Colors.blueAccent,
                    size: 22,
                  ),
                  onPressed: () => TaskSidebarController.to.toggleSidebar(),
                ),
                title: Text(
                  'Long Goals',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: colorScheme.onSurface,
                  ),
                ),
                centerTitle: true,
                elevation: 0,
                scrolledUnderElevation: 8,
              ),
              body: provider.error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 48,
                              color: colorScheme.error,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              provider.error!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () =>
                                  _initializeController(forceRefresh: true),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _buildEmptyState(),
              floatingActionButton: _buildFloatingButtons(),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: Scaffold(
            body: _buildContent(provider),
            floatingActionButton: _buildFloatingButtons(),
          ),
        );
      },
    );
  }

  // ============================================================
  // Main Content
  // ============================================================
  Widget _buildContent(LongGoalsProvider provider) {
    final filteredGoals = _filterGoals(provider.goals);
    final hasNoGoalsAtAll = provider.goals.isEmpty;

    return CustomScrollView(
      controller: _scrollController,
      physics: const BouncingScrollPhysics(),
      slivers: [
        // Always show the beautiful redesigned app bar
        _buildRedesignedAppBar(provider),

        if (!hasNoGoalsAtAll) ...[
          // Active filters tags row
          if (_currentFilter.hasActiveFilters &&
              (_currentFilter.category != null ||
                  _currentFilter.priority != null ||
                  _currentFilter.status != null ||
                  _currentFilter.startDate != null ||
                  (_currentFilter.filterType != null &&
                      _currentFilter.filterType != 'all')))
            SliverToBoxAdapter(child: _buildActiveFiltersBar()),

          // Quick Filter Chips (All, Active, Urgent, High Priority, Completed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: _buildQuickFilters(provider),
            ),
          ),

          // Search Header with directory badge, count, and expandable search
          SliverToBoxAdapter(
            child: _buildSearchHeader(provider, filteredGoals.length),
          ),

          // Content body
          if (filteredGoals.isEmpty && _currentFilter.hasActiveFilters)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildNoResultsState(),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _buildHorizontalGoalsSection(filteredGoals),
              ),
            ),
        ] else ...[
          // Empty state when user has 0 goals
          SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState()),
        ],

        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  // ============================================================
  // APP BAR — radial gauge dial, decorative blobs, tier badge, pill stats
  // ============================================================
  Widget _buildRedesignedAppBar(LongGoalsProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bool showStats = provider.goals.isNotEmpty;
    final double expandedHeight = showStats ? 260.0 : 160.0;

    return SliverAppBar(
      expandedHeight: expandedHeight,
      floating: false,
      pinned: true,
      stretch: true,
      elevation: 0,
      scrolledUnderElevation: 4,
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.primary,

      leading: IconButton(
        icon: const Icon(Icons.dashboard_outlined, size: 24),
        color: colorScheme.primary,
        onPressed: () => TaskSidebarController.to.toggleSidebar(),
      ),

      title: AnimatedOpacity(
        opacity: _showBackToTop ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: Text(
          'Long-Term Goals',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [
          StretchMode.zoomBackground,
          StretchMode.blurBackground,
        ],
        background: _buildHeroBackground(
          provider,
          theme,
          colorScheme,
          showStats,
        ),
      ),
    );
  }

  Widget _buildHeroBackground(
    LongGoalsProvider provider,
    ThemeData theme,
    ColorScheme colorScheme,
    bool showStats,
  ) {
    return Container(
      color: colorScheme.surface,
      child: Stack(
        children: [
          // Decorative soft blobs — gives the bar depth without copying
          // any other screen's card treatment.
          Positioned(
            top: -50,
            right: -40,
            child: _blob(160, colorScheme.primary.withValues(alpha: 0.08)),
          ),
          Positioned(
            top: 60,
            left: -60,
            child: _blob(140, colorScheme.tertiary.withValues(alpha: 0.06)),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTitleRow(theme, colorScheme, provider),
                  if (showStats) ...[
                    const SizedBox(height: 4),
                    Expanded(
                      child: _buildDialAndPills(provider, theme, colorScheme),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _blob(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );

  Widget _buildTitleRow(
    ThemeData theme,
    ColorScheme colorScheme,
    LongGoalsProvider provider,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: 40),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'Long Goals',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
          ),
          if (provider.goals.isNotEmpty) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${provider.goals.length} '
                '${provider.goals.length == 1 ? 'goal' : 'goals'}',
                maxLines: 1,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Centerpiece: an open-arc "gauge" dial (not a closed circle) with an
  /// optional reward-tier badge, followed by a horizontally scrolling row
  /// of capsule pills. This is the part that makes the bar feel distinct
  /// from the Buckets screen's boxed stat-card layout.
  Widget _buildDialAndPills(
    LongGoalsProvider provider,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final progress = (provider.overallProgress / 100).clamp(0.0, 1.0);
    final total = provider.goals.length;
    final active = provider.activeGoals.length;
    final completed = provider.completedGoals.length;
    final onHold = provider.onHoldGoals.length;
    final pending = provider.pendingGoals.length;
    final streak = _bestStreak(provider.goals);
    final tier = _highestTier(provider.goals);
    final isNarrow = MediaQuery.sizeOf(context).width < 360;
    final dialSize = isNarrow ? 94.0 : 118.0;

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Row(
          children: [
            // Gauge dial
            AdvancedProgressIndicator(
              progress: progress,
              size: dialSize,
              strokeWidth: isNarrow ? 10 : 12,
              shape: ProgressShape.arc,
              arcStartAngle: 135,
              arcSweepAngle: 270,
              strokeCap: StrokeCap.round,
              gradientColors: [colorScheme.primary, colorScheme.tertiary],
              backgroundColor: colorScheme.onSurface.withValues(alpha: 0.07),
              showGlow: true,
              glowRadius: 14,
              labelStyle: ProgressLabelStyle.custom,
              customLabel: '${(progress * 100).toInt()}%',
              labelTextStyle: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: colorScheme.onSurface,
              ),
              animated:
                  !(MediaQuery.maybeDisableAnimationsOf(context) ?? false),
              animationDuration: const Duration(milliseconds: 1200),
            ),
            SizedBox(width: isNarrow ? 12 : 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$completed of $total complete',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (tier != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.amber.withValues(alpha: 0.22),
                            Colors.deepOrange.withValues(alpha: 0.14),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_fire_department_rounded,
                            size: 15,
                            color: Colors.deepOrange,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$tier Tier',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: Colors.deepOrange,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Text(
                      'Keep going to unlock reward tiers',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (streak > 0) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.whatshot_rounded,
                          size: 15,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Best streak: $streak days',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            children: [
              _StatPill(
                icon: Icons.trending_up_rounded,
                value: active,
                label: 'Active',
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              _StatPill(
                icon: Icons.hourglass_empty_rounded,
                value: pending,
                label: 'Pending',
                color: colorScheme.secondary,
              ),
              const SizedBox(width: 8),
              _StatPill(
                icon: Icons.pause_circle_outline_rounded,
                value: onHold,
                label: 'On Hold',
                color: colorScheme.tertiary,
              ),
              const SizedBox(width: 8),
              _StatPill(
                icon: Icons.flag_rounded,
                value: completed,
                label: 'Done',
                color: Colors.green,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // Search Header — Unified with bucket_list_screen & stats_screen
  // ============================================================
  Widget _buildSearchHeader(LongGoalsProvider provider, int filteredCount) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final totalCount = provider.goals.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _isSearching
            ? CustomTextField(
                key: const ValueKey('goal_search_active'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                hint: 'Search goals by title, category, outcome...',
                prefixIcon: Icons.search_rounded,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.search,
                showClearButton: true,
                isDense: true,
                borderRadius: BorderRadius.circular(22),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                suffixIcon: Icons.close_rounded,
                onSuffixIconTap: () {
                  _searchController.clear();
                  setState(() {
                    _isSearching = false;
                    _currentFilter = _currentFilter.copyWith(searchQuery: '');
                  });
                },
                onChanged: (val) {
                  setState(() {
                    _currentFilter = _currentFilter.copyWith(
                      searchQuery: val.trim(),
                    );
                  });
                },
              )
            : Row(
                key: const ValueKey('goal_search_inactive'),
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [colorScheme.primary, colorScheme.tertiary],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.35),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.track_changes_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          const Flexible(
                            child: Text(
                              'Goals Directory',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$filteredCount / $totalCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_currentFilter.hasActiveFilters) ...[
                    TextButton.icon(
                      onPressed: _clearFilters,
                      icon: const Icon(Icons.clear_all_rounded, size: 16),
                      label: const Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? Colors.white70
                            : Colors.black54,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  IconButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      setState(() => _isSearching = true);
                      Future.delayed(const Duration(milliseconds: 60), () {
                        if (mounted) _searchFocusNode.requestFocus();
                      });
                    },
                    icon: const Icon(Icons.search_rounded, size: 20),
                    tooltip: 'Search Goals',
                    style: IconButton.styleFrom(
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      foregroundColor: isDark ? Colors.white : Colors.black87,
                      padding: const EdgeInsets.all(8),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ============================================================
  // Filter & UI Components
  // ============================================================
  Widget _buildActiveFiltersBar() {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.12,
        ),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline.withValues(alpha: 0.12),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.filter_alt_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            if (_currentFilter.searchQuery.isNotEmpty)
              _buildFilterChip(
                Icons.search,
                '"${_currentFilter.searchQuery}"',
                () => setState(
                  () =>
                      _currentFilter = _currentFilter.copyWith(searchQuery: ''),
                ),
              ),
            if (_currentFilter.filterType != null &&
                _currentFilter.filterType != 'all')
              _buildFilterChip(
                Icons.tune_rounded,
                _currentFilter.filterType!.toUpperCase(),
                () => setState(
                  () => _currentFilter = _currentFilter.copyWith(
                    clearFilterType: true,
                  ),
                ),
              ),
            if (_currentFilter.startDate != null &&
                _currentFilter.endDate != null)
              _buildFilterChip(
                Icons.date_range,
                '${_formatDate(_currentFilter.startDate!)} - ${_formatDate(_currentFilter.endDate!)}',
                () => setState(
                  () => _currentFilter = _currentFilter.copyWith(
                    clearStartDate: true,
                    clearEndDate: true,
                  ),
                ),
              ),
            if (_currentFilter.category != null)
              _buildFilterChip(
                Icons.category,
                _currentFilter.category!,
                () => setState(
                  () => _currentFilter = _currentFilter.copyWith(
                    clearCategory: true,
                  ),
                ),
              ),
            if (_currentFilter.priority != null)
              _buildFilterChip(
                Icons.flag,
                _currentFilter.priority!.toUpperCase(),
                () => setState(
                  () => _currentFilter = _currentFilter.copyWith(
                    clearPriority: true,
                  ),
                ),
                color: _getPriorityColor(_currentFilter.priority!),
              ),
            if (_currentFilter.status != null)
              _buildFilterChip(
                Icons.timeline,
                _formatStatusLabel(_currentFilter.status!),
                () => setState(
                  () => _currentFilter = _currentFilter.copyWith(
                    clearStatus: true,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.clear_all, size: 16),
              label: const Text('Clear'),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    IconData icon,
    String label,
    VoidCallback onRemove, {
    Color? color,
  }) {
    final theme = Theme.of(context);
    final chipColor = color ?? theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InputChip(
        avatar: Icon(icon, size: 14, color: chipColor),
        label: Text(label, style: TextStyle(fontSize: 12, color: chipColor)),
        deleteIcon: Icon(Icons.close_rounded, size: 16, color: chipColor),
        onDeleted: onRemove,
        backgroundColor: chipColor.withValues(alpha: 0.04),
        side: BorderSide(color: chipColor.withValues(alpha: 0.24)),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildQuickFilters(LongGoalsProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    final urgentCount = provider.goals
        .where((g) => (g.indicators?.priority ?? '').toLowerCase() == 'urgent')
        .length;
    final highCount = provider.goals
        .where((g) => (g.indicators?.priority ?? '').toLowerCase() == 'high')
        .length;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _QuickFilterChip(
            label: 'All',
            icon: Icons.apps_rounded,
            isSelected:
                _currentFilter.filterType == null ||
                _currentFilter.filterType == 'all',
            count: provider.goals.length,
            color: colorScheme.primary,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.copyWith(clearFilterType: true);
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'Active',
            icon: Icons.play_circle_outline_rounded,
            isSelected: _currentFilter.filterType == 'active',
            count: provider.activeGoals.length,
            color: colorScheme.primary,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'active'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'active');
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'Urgent',
            icon: Icons.local_fire_department_rounded,
            isSelected: _currentFilter.filterType == 'urgent',
            count: urgentCount > 0 ? urgentCount : null,
            color: Colors.red,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'urgent'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'urgent');
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'High Priority',
            icon: Icons.arrow_upward_rounded,
            isSelected: _currentFilter.filterType == 'high',
            count: highCount > 0 ? highCount : null,
            color: Colors.orange,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'high'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'high');
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'Completed',
            icon: Icons.check_circle_outline_rounded,
            isSelected: _currentFilter.filterType == 'completed',
            count: provider.completedGoals.length,
            color: Colors.green,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'completed'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'completed');
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHorizontalGoalsSection(List<LongGoalModel> goals) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isSingle = goals.length == 1;
    final cardWidth = isSingle
        ? (screenWidth - 32).clamp(280.0, 520.0)
        : (screenWidth * 0.85).clamp(300.0, 420.0);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < goals.length; i++) ...[
            SizedBox(
              width: cardWidth,
              child: LongGoalCard(
                goal: goals[i],
                onTap: null,
                onCalendarTap: null,
                onAddFeedbackTap: goals[i].isWithinActivePeriod
                    ? () => _navigateToAddFeedback(goals[i])
                    : null,
              ),
            ),
            if (i < goals.length - 1) const SizedBox(width: 14),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // Empty / No Results States
  // ============================================================
  Widget _buildEmptyState() => SingleChildScrollView(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: FeatureInfoCard(feature: EliteFeatures.longGoals),
    ),
  );

  Widget _buildNoResultsState() {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 70,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 20),
            Text(
              'No Goals Found',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _currentFilter.searchQuery.isNotEmpty
                  ? 'No results matching "${_currentFilter.searchQuery}" for the selected filter.'
                  : 'Try adjusting your filters',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.clear_all_rounded),
              label: const Text('Clear Filters'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Floating Action Button
  // ============================================================
  Widget _buildFloatingButtons() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_showBackToTop)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FloatingActionButton.small(
              heroTag: 'backToTop',
              onPressed: () => _scrollController.animateTo(
                0,
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeInOut,
              ),
              backgroundColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.arrow_upward_rounded,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ScaleTransition(
          scale: _fabAnimation,
          child: FloatingActionButton.extended(
            heroTag: 'createGoal',
            onPressed: () => _navigateToCreate(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New Goal'),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // Navigation Helpers
  // ============================================================
  Future<void> _navigateToCreate() async {
    final activeCount = context.read<LongGoalsProvider>().activeGoalsCount;
    if (!EntitlementGuard.canCreateLongGoal(
      context: context,
      currentActiveGoals: activeCount,
    )) {
      return;
    }
    final result = await context.pushNamed('AddEditLongGoalScreen');
    if (result == true && mounted) await _initializeController();
  }

  void _navigateToAddFeedback(LongGoalModel goal, {DateTime? date}) =>
      LongGoalsOptionsMenu.navigateToAddFeedback(context, goal, date: date);

  String _formatDate(DateTime d) => '${d.day}/${d.month}';
  String _formatStatusLabel(String s) {
    if (s.isEmpty) return '';
    switch (s.toLowerCase()) {
      case 'inprogress':
      case 'in_progress':
        return 'In Progress';
      case 'onhold':
      case 'on_hold':
        return 'On Hold';
      default:
        return s[0].toUpperCase() + s.substring(1);
    }
  }

  Color _getPriorityColor(String p) {
    switch (p.toLowerCase()) {
      case 'urgent':
        return Colors.red;
      case 'high':
        return Colors.orange;
      case 'medium':
      case 'normal':
        return Colors.blue;
      case 'low':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}

// ============================================================
// Helper Widgets
// ============================================================
class _LoadingState extends StatelessWidget {
  const _LoadingState();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  theme.colorScheme.primaryContainer,
                  theme.colorScheme.secondaryContainer,
                ],
              ),
              shape: BoxShape.circle,
            ),
            child: FuturisticLoadingIndicator(
              strokeWidth: 3,
              valueColor: AlwaysStoppedAnimation(theme.colorScheme.primary),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Loading your goals...',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal capsule pill — icon + value + label all inline, single line.
/// Deliberately different from the boxed/stacked chip style used on the
/// Buckets screen.
class _StatPill extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  final Color color;

  const _StatPill({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            '$value',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Filter chip styled identically to `_LeaderboardFilterChip` in `stats_screen.dart`
class _QuickFilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final int? count;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _QuickFilterChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    this.count,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(colors: [color, color.withValues(alpha: 0.8)])
              : null,
          color: isSelected
              ? null
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? color
                : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.08)),
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.white70 : Colors.black87),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white70 : Colors.black87),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.25)
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : Colors.black.withValues(alpha: 0.08)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
