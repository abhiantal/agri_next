// lib/features/bucket/screens_widgets/bucket_list_screen.dart

import 'dart:async';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_card_widget.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../../../../widgets/feature_info_widgets.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';
import '../../../../core/utils/security_service.dart';
import '../../../../user_settings/providers/settings_provider.dart';
import '../../../../config/pin_entry_screen.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';

/// Filter model to hold all filter and search values for buckets
class BucketFilterModel {
  final String? status;
  final String? priority;
  final String searchQuery;

  const BucketFilterModel({this.status, this.priority, this.searchQuery = ''});

  BucketFilterModel copyWith({
    String? status,
    String? priority,
    String? searchQuery,
    bool clearStatus = false,
    bool clearPriority = false,
  }) {
    return BucketFilterModel(
      status: clearStatus ? null : (status ?? this.status),
      priority: clearPriority ? null : (priority ?? this.priority),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  bool get hasActiveFilters =>
      status != null || priority != null || searchQuery.isNotEmpty;

  static const BucketFilterModel empty = BucketFilterModel();
}

class BucketListScreen extends StatefulWidget {
  /// Screen for displaying the list of user buckets with filtering and leaderboard
  const BucketListScreen({super.key});

  @override
  State<BucketListScreen> createState() => _BucketListScreenState();
}

class _BucketListScreenState extends State<BucketListScreen>
    with TickerProviderStateMixin {
  bool _isLoading = true;
  bool _isLocked = false;
  bool _isCheckingLock = true;
  bool _isGridView = false;
  late AnimationController _fabController;
  late AnimationController _headerController;
  final ScrollController _scrollController = ScrollController();
  bool _showTitle = false;

  BucketFilterModel _currentFilter = BucketFilterModel.empty;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _searchDebounce;
  bool _didStartAnimations = false;

  @override
  /// Initializes animations and loads bucket data
  void initState() {
    super.initState();
    _checkLockStatus();
    _fabController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _headerController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _scrollController.addListener(_onScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadBuckets();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didStartAnimations) {
      _didStartAnimations = true;
      final reduceMotion =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduceMotion) {
        _fabController.value = 1.0;
        _headerController.value = 1.0;
      } else {
        _fabController.forward();
        _headerController.forward();
      }
    }
  }

  Future<void> _checkLockStatus() async {
    if (SecurityService().isModuleUnlocked('bucket')) {
      if (mounted) setState(() => _isCheckingLock = false);
      return;
    }

    final hasPin = await SecurityService().hasPinForModule('bucket');
    final isDirectEnabled = await SecurityService().isModuleLockEnabled(
      'bucket',
    );
    if (!mounted) return;

    final security = context.read<SettingsProvider>().security;
    final bool requireLock =
        hasPin && (security.requireAuthFor.bucket || isDirectEnabled);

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
  /// Disposes controllers and listeners to prevent memory leaks
  void dispose() {
    _searchDebounce?.cancel();
    _fabController.dispose();
    _headerController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _clearFilters() {
    HapticFeedback.selectionClick();
    _searchController.clear();
    setState(() {
      _isSearching = false;
      _currentFilter = BucketFilterModel.empty;
    });
  }

  List<BucketModel> _filterBuckets(List<BucketModel> buckets) {
    var filtered = buckets;
    if (_currentFilter.searchQuery.isNotEmpty) {
      final q = _currentFilter.searchQuery.toLowerCase().trim();
      filtered = filtered
          .where(
            (b) =>
                b.title.toLowerCase().contains(q) ||
                (b.categoryType?.toLowerCase().contains(q) ?? false) ||
                (b.subTypes?.toLowerCase().contains(q) ?? false) ||
                b.details.motivation.toLowerCase().contains(q) ||
                b.details.description.toLowerCase().contains(q) ||
                b.details.outCome.toLowerCase().contains(q),
          )
          .toList();
    }
    if (_currentFilter.status != null) {
      if (_currentFilter.status == 'completed') {
        filtered = filtered.where((b) => b.isCompleted).toList();
      } else if (_currentFilter.status == 'active') {
        filtered = filtered
            .where((b) => b.isWithinActivePeriod && !b.isCompleted)
            .toList();
      } else if (_currentFilter.status == 'pending') {
        filtered = filtered
            .where((b) => !b.isCompleted && !b.isMissed)
            .toList();
      } else {
        filtered = filtered
            .where((b) => b.metadata.status == _currentFilter.status)
            .toList();
      }
    }
    if (_currentFilter.priority != null) {
      filtered = filtered
          .where((b) => b.metadata.priority == _currentFilter.priority)
          .toList();
    }
    return filtered;
  }

  /// Updates the scroll offset state for UI reactivity
  void _onScroll() {
    // Show title when scrolled past 150 pixels
    final showTitle =
        _scrollController.hasClients && _scrollController.offset > 150;
    if (showTitle != _showTitle) {
      setState(() => _showTitle = showTitle);
    }

    // Infinite scroll: Load more when reaching near the bottom (500px threshold)
    if (_scrollController.hasClients) {
      final threshold = _scrollController.position.maxScrollExtent - 500;
      if (_scrollController.offset >= threshold) {
        context.read<BucketProvider>().loadMoreBuckets();
      }
    }
  }

  /// Loads the user's buckets from the provider with error handling
  Future<void> _loadBuckets() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;

      if (userId == null) {
        logE('No user logged in');
        return;
      }

      final provider = context.read<BucketProvider>();
      await provider.loadBuckets(userId);
    } catch (e) {
      logE('Error loading buckets: $e');
      if (mounted) {
        AppSnackbar.error('Failed to load buckets. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  /// Builds the main scaffold with sliver app bar, list/grid view, and FAB
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_isCheckingLock) {
      return SafeArea(
        top: false,
        child: Scaffold(
          backgroundColor: colorScheme.surface,
          body: Center(child: FuturisticLoadingIndicator()),
        ),
      );
    }

    if (_isLocked) {
      return SafeArea(
        top: false,
        child: Scaffold(
          backgroundColor: colorScheme.surface,
          appBar: AppBar(title: const Text('Bucket List Locked'), elevation: 0),
          body: PinEntryScreen(
            title: 'Bucket List Locked',
            message: 'Enter 4-digit PIN to access private bucket list',
            isSettingPin: false,
            moduleKey: 'bucket',
            onSuccess: _onUnlocked,
          ),
        ),
      );
    }

    return Consumer<BucketProvider>(
      builder: (context, provider, _) {
        if (_isLoading) {
          return SafeArea(
            top: false,
            child: Scaffold(
              backgroundColor: colorScheme.surface,
              body: Center(child: _buildLoadingState(theme)),
            ),
          );
        }

        if (provider.buckets.isEmpty) {
          return SafeArea(
            top: false,
            child: Scaffold(
              appBar: AppBar(
                title: Text(
                  'Bucket List',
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
              body: _buildEmptyState(theme, colorScheme),
              floatingActionButton: _buildFAB(theme, colorScheme),
            ),
          );
        }

        final filteredBuckets = _filterBuckets(provider.buckets);

        return SafeArea(
          top: false,
          child: Scaffold(
            backgroundColor: colorScheme.surface,
            body: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                // SliverAppBar with Header and Stats
                _buildSliverAppBar(theme, colorScheme),

                // Active filter chips tag row
                if (_currentFilter.hasActiveFilters &&
                    (_currentFilter.priority != null ||
                        _currentFilter.status != null))
                  SliverToBoxAdapter(child: _buildActiveFiltersBar()),

                // Quick Filter Chips (All, Active, Completed, Pending)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _buildQuickFilters(provider),
                  ),
                ),

                // Search Header (Directory badge + Count + Search expander)
                SliverToBoxAdapter(
                  child: _buildSearchHeader(provider, filteredBuckets.length),
                ),

                // Content
                if (filteredBuckets.isEmpty && _currentFilter.hasActiveFilters)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildNoResultsState(theme),
                  )
                else if (_isGridView)
                  _buildGridSliver(filteredBuckets, theme, colorScheme)
                else
                  _buildListSliver(filteredBuckets, theme, colorScheme),

                // Loading more indicator
                if (provider.isLoading && provider.buckets.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),

                // Bottom Padding
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
            floatingActionButton: _buildFAB(theme, colorScheme),
          ),
        );
      },
    );
  }

  // ============================================================
  // SLIVER APP BAR - Contains Header and Stats
  // ============================================================
  /// Builds the collapsible sliver app bar with header and stats
  Widget _buildSliverAppBar(ThemeData theme, ColorScheme colorScheme) {
    return Consumer<BucketProvider>(
      builder: (context, provider, child) {
        const double expandedHeight = 340.0;

        return SliverAppBar(
          expandedHeight: expandedHeight,
          floating: false,
          pinned: true,
          stretch: true,
          elevation: 0,
          scrolledUnderElevation: 4,
          surfaceTintColor: colorScheme.primary,
          centerTitle: true,

          // Collapsed Title (shows when scrolled)
          title: AnimatedOpacity(
            opacity: _showTitle ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: Text(
              'My Buckets',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
          ),
          actions: [
            _buildViewToggle(theme, colorScheme),
            const SizedBox(width: 4),
            IconButton(
              onPressed: () => FeatureInfoCard.showEliteDialog(
                context,
                EliteFeatures.buckets,
              ),
              icon: Icon(
                Icons.help_outline_rounded,
                color: colorScheme.onSurface.withValues(alpha: 0.7),
                size: 22,
              ),
              tooltip: 'How It Works',
            ),
            const SizedBox(width: 8),
          ],
          flexibleSpace: FlexibleSpaceBar(
            stretchModes: const [
              StretchMode.zoomBackground,
              StretchMode.blurBackground,
            ],
            background: _buildExpandedContent(
              theme,
              colorScheme,
              provider,
              true,
            ),
          ),
        );
      },
    );
  }

  /// Builds the content within the expanded app bar area
  Widget _buildExpandedContent(
    ThemeData theme,
    ColorScheme colorScheme,
    BucketProvider provider,
    bool showStats,
  ) {
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(color: colorScheme.surface),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Geometric Ambient Background Design
              Positioned(
                top: -40,
                right: -30,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colorScheme.primary.withValues(alpha: 0.08),
                  ),
                ),
              ),
              Positioned(
                bottom: 40,
                left: -50,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colorScheme.tertiary.withValues(alpha: 0.08),
                  ),
                ),
              ),
              Positioned(
                top: 60,
                left: 50,
                child: Icon(
                  Icons.shopping_basket_rounded,
                  size: 80,
                  color: colorScheme.secondary.withValues(alpha: 0.05),
                ),
              ),
              // Main Content
              Positioned.fill(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final showFullStats = constraints.maxHeight > 190;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header Row
                            _buildHeaderRow(theme, colorScheme, provider),

                            if (showFullStats) ...[
                              const SizedBox(height: 12),
                              // Stats Section
                              Expanded(
                                child: _buildStatsContent(
                                  context,
                                  provider,
                                  theme,
                                  colorScheme,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the header row with title and count
  Widget _buildHeaderRow(
    ThemeData theme,
    ColorScheme colorScheme,
    BucketProvider provider,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'My Buckets',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${provider.totalBuckets} '
          '${provider.totalBuckets == 1 ? 'bucket' : 'buckets'}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  /// Builds the toggle button for switching between list and grid views
  Widget _buildViewToggle(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildToggleButton(
            icon: Icons.view_list_rounded,
            isSelected: !_isGridView,
            onTap: () => setState(() => _isGridView = false),
            colorScheme: colorScheme,
          ),
          _buildToggleButton(
            icon: Icons.grid_view_rounded,
            isSelected: _isGridView,
            onTap: () => setState(() => _isGridView = true),
            colorScheme: colorScheme,
          ),
        ],
      ),
    );
  }

  /// Builds a single toggle button with animation
  Widget _buildToggleButton({
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isSelected
              ? colorScheme.onPrimary
              : colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  // ============================================================
  // STATS CONTENT - Inside SliverAppBar
  // ============================================================
  /// Builds the statistics content area showing overall progress
  Widget _buildStatsContent(
    BuildContext context,
    BucketProvider provider,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final progress = (provider.averageProgress / 100).clamp(0.0, 1.0);
    final total = provider.totalBuckets;
    final active = provider.activeBuckets;
    final completed = provider.completedCount;
    final pending = (total - completed - active).clamp(0, total);

    return Column(
      children: [
        // Compact Progress Row
        Expanded(
          flex: 5,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colorScheme.primaryContainer,
                  colorScheme.primaryContainer.withValues(alpha: 0.7),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.3),
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.15),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                // Circular Progress Dial
                AdvancedProgressIndicator(
                  progress: progress,
                  size: 80,
                  strokeWidth: 8,
                  shape: ProgressShape.circular,
                  foregroundColor: colorScheme.primary,
                  backgroundColor: colorScheme.onPrimaryContainer.withValues(
                    alpha: 0.1,
                  ),
                  labelStyle: ProgressLabelStyle.percentage,
                  labelTextStyle: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onPrimaryContainer,
                  ),
                  animated: true,
                  animationDuration: const Duration(milliseconds: 1000),
                ),
                const SizedBox(width: 16),

                // Text Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Overall Progress',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        total > 0
                            ? '$completed of $total completed'
                            : 'Add items to begin tracking',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onPrimaryContainer.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: CustomProgressIndicator(
                          progress: progress,
                          progressBarName: '',
                          progressColor: colorScheme.primary,
                          backgroundColor: colorScheme.onPrimaryContainer
                              .withValues(alpha: 0.15),
                          baseHeight: 6,
                          progressLabelDisplay: ProgressLabelDisplay.none,
                          borderRadius: 4,
                          padding: EdgeInsets.zero,
                          margin: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Stats Row - 4 compact cards in a row
        SizedBox(
          height: 82,
          child: Row(
            children: [
              _buildCompactStatChip(
                value: '$total',
                label: 'Total',
                icon: Icons.folder_rounded,
                color: colorScheme.secondary,
                theme: theme,
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),
              _buildCompactStatChip(
                value: '$active',
                label: 'Active',
                icon: Icons.play_arrow_rounded,
                color: colorScheme.primary,
                theme: theme,
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),
              _buildCompactStatChip(
                value: '$completed',
                label: 'Done',
                icon: Icons.check_circle_rounded,
                color: Colors.green,
                theme: theme,
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),
              _buildCompactStatChip(
                value: '$pending',
                label: 'Pending',
                icon: Icons.schedule_rounded,
                color: Colors.orange,
                theme: theme,
                colorScheme: colorScheme,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Builds a compact statistic chip for the stats row
  Widget _buildCompactStatChip({
    required String value,
    required String label,
    required IconData icon,
    required Color color,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 2.5),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 6),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // Search Header — Unified with long_goals_home_screen & stats_screen
  // ============================================================
  Widget _buildSearchHeader(BucketProvider provider, int filteredCount) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final totalCount = provider.totalBuckets;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _isSearching
            ? CustomTextField(
                key: const ValueKey('bucket_search_active'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                hint: 'Search buckets by title, category, outcome...',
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
                  final trimmed = val.trim();
                  _searchDebounce?.cancel();
                  _searchDebounce = Timer(
                    const Duration(milliseconds: 180),
                    () {
                      if (!mounted) return;
                      setState(() {
                        _currentFilter = _currentFilter.copyWith(
                          searchQuery: trimmed,
                        );
                      });
                    },
                  );
                },
              )
            : Row(
                key: const ValueKey('bucket_search_inactive'),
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
                            Icons.folder_special_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          const Flexible(
                            child: Text(
                              'Buckets Directory',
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
                    tooltip: 'Search Buckets',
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

  Widget _buildQuickFilters(BucketProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    final total = provider.totalBuckets;
    final active = provider.activeBuckets;
    final completed = provider.completedCount;
    final pending = (total - completed - active).clamp(0, total);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _QuickFilterChip(
            label: 'All',
            icon: Icons.apps_rounded,
            isSelected: _currentFilter.status == null,
            count: total,
            color: colorScheme.primary,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.copyWith(clearStatus: true);
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'Active',
            icon: Icons.play_circle_outline_rounded,
            isSelected: _currentFilter.status == 'active',
            count: active,
            color: colorScheme.primary,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.status == 'active'
                    ? _currentFilter.copyWith(clearStatus: true)
                    : _currentFilter.copyWith(status: 'active');
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'Completed',
            icon: Icons.check_circle_outline_rounded,
            isSelected: _currentFilter.status == 'completed',
            count: completed,
            color: Colors.green,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.status == 'completed'
                    ? _currentFilter.copyWith(clearStatus: true)
                    : _currentFilter.copyWith(status: 'completed');
              });
            },
          ),
          const SizedBox(width: 8),
          _QuickFilterChip(
            label: 'Pending',
            icon: Icons.schedule_rounded,
            isSelected: _currentFilter.status == 'pending',
            count: pending,
            color: Colors.orange,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.status == 'pending'
                    ? _currentFilter.copyWith(clearStatus: true)
                    : _currentFilter.copyWith(status: 'pending');
              });
            },
          ),
        ],
      ),
    );
  }

  String _formatStatusLabel(String s) {
    final trimmed = s.trim();
    if (trimmed.isEmpty) return 'Pending';
    switch (trimmed.toLowerCase()) {
      case 'inprogress':
      case 'in_progress':
        return 'In Progress';
      case 'active':
        return 'Active';
      case 'completed':
        return 'Completed';
      case 'pending':
        return 'Pending';
      case 'missed':
        return 'Missed';
      case 'overdue':
        return 'Overdue';
      default:
        return trimmed[0].toUpperCase() + trimmed.substring(1);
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

  // ============================================================
  // LOADING STATE
  // ============================================================
  /// Builds the loading spinner when buckets are being fetched
  Widget _buildLoadingState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FuturisticLoadingIndicator(
            strokeWidth: 3,
            valueColor: AlwaysStoppedAnimation<Color>(
              theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Loading buckets...',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the empty state view when no buckets exist
  Widget _buildEmptyState(ThemeData theme, ColorScheme colorScheme) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: FeatureInfoCard(feature: EliteFeatures.buckets),
        ),
      ),
    );
  }

  // ============================================================
  // LIST VIEW - Using BucketCardWidget
  // ============================================================
  /// Builds the vertical list view of buckets
  Widget _buildListSliver(
    List<BucketModel> buckets,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final bucket = buckets[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: BucketCardWidget(
              key: ValueKey(bucket.bucketId),
              bucket: bucket,
              isListView: true,
              onTap: () {
                context.pushNamed(
                  'bucketDetailScreen',
                  pathParameters: {'bucketId': bucket.bucketId},
                  extra: bucket,
                );
              },
            ),
          );
        }, childCount: buckets.length),
      ),
    );
  }

  // ============================================================
  // GRID VIEW - Using BucketCardWidget
  // ============================================================
  /// Builds the grid view of buckets
  Widget _buildGridSliver(
    List<BucketModel> buckets,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final crossAxisCount = context.isTablet ? 3 : 2;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          childAspectRatio: 0.65,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final bucket = buckets[index];
          return BucketCardWidget(
            key: ValueKey(bucket.bucketId),
            bucket: bucket,
            isListView: false,
            onTap: () {
              context.pushNamed(
                'bucketDetailScreen',
                pathParameters: {'bucketId': bucket.bucketId},
                extra: bucket,
              );
            },
          );
        }, childCount: buckets.length),
      ),
    );
  }

  Widget _buildNoResultsState(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 60,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'No Buckets Found',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _currentFilter.searchQuery.isNotEmpty
                  ? 'No results matching "${_currentFilter.searchQuery}" for the selected filter.'
                  : 'Try adjusting your search or filters',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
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

  void _navigateToCreateBucket() {
    final activeCount = context
        .read<BucketProvider>()
        .buckets
        .where((b) => !b.isLocked)
        .length;
    if (!EntitlementGuard.canCreateBucketItem(
      context: context,
      currentActiveBuckets: activeCount,
    )) {
      return;
    }
    context.pushNamed('AddEditBucketScreen');
  }

  // ============================================================
  // FAB
  // ============================================================
  /// Builds the animated floating action button for creating new buckets
  Widget _buildFAB(ThemeData theme, ColorScheme colorScheme) {
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    if (isKeyboardOpen) return const SizedBox.shrink();

    return ScaleTransition(
      scale: CurvedAnimation(parent: _fabController, curve: Curves.elasticOut),
      child: FloatingActionButton.extended(
        heroTag: 'bucket_list_add_fab',
        onPressed: _navigateToCreateBucket,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Bucket'),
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
