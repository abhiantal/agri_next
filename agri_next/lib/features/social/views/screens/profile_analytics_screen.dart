// lib/features/social/views/screens/profile_analytics_screen.dart
import 'package:flutter/material.dart';
import 'package:agri_next/core/theme/app_layout.dart';
import 'package:agri_next/features/social/views/models/post_views_model.dart';
import 'package:agri_next/widgets/logger.dart';
import '../widgets/analytics_chart.dart';

class ProfileAnalyticsScreen extends StatefulWidget {
  final String userId;
  final String? userName;

  const ProfileAnalyticsScreen({
    super.key,
    required this.userId,
    this.userName,
  });

  @override
  State<ProfileAnalyticsScreen> createState() => _ProfileAnalyticsScreenState();
}

class _ProfileAnalyticsScreenState extends State<ProfileAnalyticsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  int _selectedDays = 30;
  final int _totalViews = 0;
  final int _totalUniqueViews = 0;
  final Map<ViewSource, int> _viewsBySource = {};
  final Map<DeviceType, int> _viewsByDevice = {};
  String? _error;

  final List<_TimeRangeOption> _timeRanges = const [
    _TimeRangeOption(label: '7 Days', days: 7),
    _TimeRangeOption(label: '30 Days', days: 30),
    _TimeRangeOption(label: '90 Days', days: 90),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAnalytics();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAnalytics() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // final provider = context.read<PostViewProvider>();
      // These would be repository methods called via provider
      // For now, we'll simulate the data loading

      // In a real implementation:
      // _totalViews = await provider.getTotalViewsForUser(widget.userId);
      // _viewsBySource = await provider.getViewsBySource(userId: widget.userId, days: _selectedDays);

      logI('Analytics loaded for user: ${widget.userId}');

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      logE('Error loading analytics', error: e);
      if (mounted) {
        setState(() {
          _error = 'Failed to load analytics';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Profile Analytics'),
        centerTitle: true,
        elevation: 0,
        actions: [
          PopupMenuButton<int>(
            icon: const Icon(Icons.calendar_today),
            onSelected: (days) {
              setState(() => _selectedDays = days);
              _loadAnalytics();
            },
            itemBuilder: (context) => _timeRanges.map((range) {
              return PopupMenuItem(
                value: range.days,
                child: Row(
                  children: [
                    if (_selectedDays == range.days)
                      Icon(
                        Icons.check,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                    SizedBox(width: _selectedDays == range.days ? 8 : 18),
                    Text(range.label),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? _buildLoadingState(theme)
          : _error != null
          ? _buildErrorState(theme)
          : _buildContent(theme, isDark),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Skeleton for header metrics
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: context.responsive(standard: 0.95, compact: 0.88, tablet: 1.1),
              children: List.generate(4, (_) => AnalyticsSkeleton(height: 150)),
            ),
            const SizedBox(height: 24),
            AnalyticsSkeleton(height: 250),
            const SizedBox(height: 24),
            AnalyticsSkeleton(height: 200),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(ThemeData theme) {
    return AnalyticsEmptyState(
      title: 'Unable to Load Analytics',
      description: _error ?? 'An unexpected error occurred',
      icon: Icons.analytics_outlined,
      onRetry: _loadAnalytics,
      isError: true,
    );
  }

  Widget _buildContent(ThemeData theme, bool isDark) {
    return CustomScrollView(
      slivers: [
        // Header Section
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        theme.colorScheme.primary.withValues(alpha: 0.2),
                        theme.colorScheme.secondary.withValues(alpha: 0.1),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.analytics,
                            size: 28,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Profile Performance',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Last $_selectedDays days',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Track your profile views, audience engagement, and content performance across all your posts.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Main Metrics Grid
                Text(
                  'Overview',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),

                _buildMetricsGrid(theme, isDark),
              ],
            ),
          ),
        ),

        // Tabs Section
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabBarDelegate(
            tabBar: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: const [
                Tab(text: 'By Source'),
                Tab(text: 'By Device'),
                Tab(text: 'Insights'),
              ],
            ),
          ),
        ),

        // Tab Content
        SliverFillRemaining(
          child: TabBarView(
            controller: _tabController,
            children: [
              // Tab 1: By Source
              _buildSourceBreakdown(theme),

              // Tab 2: By Device
              _buildDeviceBreakdown(theme),

              // Tab 3: Insights
              _buildInsights(theme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetricsGrid(ThemeData theme, bool isDark) {
    return AnalyticsMetricGrid(
      metrics: [
        (
          label: 'Total Views',
          value: _totalViews.toString(),
          icon: Icons.visibility,
          color: theme.colorScheme.primary,
          subtitle: 'All profile views',
          trend: 12.5,
        ),
        (
          label: 'Unique Viewers',
          value: _totalUniqueViews.toString(),
          icon: Icons.people,
          color: theme.colorScheme.secondary,
          subtitle: 'Individual users',
          trend: null,
        ),
        (
          label: 'Repeat Rate',
          value: _totalViews > 0
              ? '${((_totalViews - _totalUniqueViews) / _totalViews * 100).toStringAsFixed(1)}%'
              : '0%',
          icon: Icons.repeat,
          color: const Color(0xFFFF9800),
          subtitle: 'Returning viewers',
          trend: null,
        ),
        (
          label: 'Avg. Views/Day',
          value: (_totalViews ~/ (_selectedDays > 0 ? _selectedDays : 1))
              .toString(),
          icon: Icons.trending_up,
          color: const Color(0xFF4CAF50),
          subtitle: 'Daily average',
          trend: null,
        ),
      ],
    );
  }

  Widget _buildSourceBreakdown(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          AnalyticsChartContainer(
            title: 'Views by Source',
            icon: Icons.pie_chart,
            child: _viewsBySource.isEmpty
                ? AnalyticsEmptyState(
                    title: 'No data available',
                    description:
                        'Views from different sources will appear here',
                    icon: Icons.pie_chart_outline,
                  )
                : Column(
                    children: [
                      ..._viewsBySource.entries.map((entry) {
                        final total = _viewsBySource.values.fold(
                          0,
                          (a, b) => a + b,
                        );
                        final percentage = total > 0
                            ? (entry.value / total * 100)
                            : 0.0;

                        return AnalyticsBreakdownItem(
                          label: entry.key.label,
                          value: entry.value.toString(),
                          percentage: '${percentage.toStringAsFixed(1)}%',
                          color: Color(
                            int.parse(
                                  entry.key.colorHex.substring(1),
                                  radix: 16,
                                ) +
                                0xFF000000,
                          ),
                          emoji: entry.key.emoji,
                        );
                      }),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _buildSourceStats(theme),
        ],
      ),
    );
  }

  Widget _buildSourceStats(ThemeData theme) {
    final topSource = _viewsBySource.isEmpty
        ? null
        : _viewsBySource.entries.reduce((a, b) => a.value > b.value ? a : b);

    return AnalyticsChartContainer(
      title: 'Top Source',
      icon: Icons.trending_up,
      child: topSource == null
          ? AnalyticsEmptyState(
              title: 'No data',
              icon: Icons.trending_up_outlined,
            )
          : Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(
                          int.parse(
                                topSource.key.colorHex.substring(1),
                                radix: 16,
                              ) +
                              0xFF000000,
                        ).withValues(alpha: 0.2),
                        Color(
                          int.parse(
                                topSource.key.colorHex.substring(1),
                                radix: 16,
                              ) +
                              0xFF000000,
                        ).withValues(alpha: 0.05),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Color(
                        int.parse(
                              topSource.key.colorHex.substring(1),
                              radix: 16,
                            ) +
                            0xFF000000,
                      ).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        topSource.key.emoji,
                        style: const TextTheme().displaySmall,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              topSource.key.label,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${topSource.value} views',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Color(
                            int.parse(
                                  topSource.key.colorHex.substring(1),
                                  radix: 16,
                                ) +
                                0xFF000000,
                          ).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${(topSource.value / (_viewsBySource.values.fold(0, (a, b) => a + b)) * 100).toStringAsFixed(0)}%',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Color(
                              int.parse(
                                    topSource.key.colorHex.substring(1),
                                    radix: 16,
                                  ) +
                                  0xFF000000,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDeviceBreakdown(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          AnalyticsChartContainer(
            title: 'Views by Device',
            icon: Icons.devices,
            child: _viewsByDevice.isEmpty
                ? AnalyticsEmptyState(
                    title: 'No data available',
                    description:
                        'Views from different devices will appear here',
                    icon: Icons.devices_other,
                  )
                : Column(
                    children: [
                      ..._viewsByDevice.entries.map((entry) {
                        final total = _viewsByDevice.values.fold(
                          0,
                          (a, b) => a + b,
                        );
                        final percentage = total > 0
                            ? (entry.value / total * 100)
                            : 0.0;

                        return AnalyticsBreakdownItem(
                          label: entry.key.label,
                          value: entry.value.toString(),
                          percentage: '${percentage.toStringAsFixed(1)}%',
                          color: Color(
                            int.parse(
                                  entry.key.colorHex.substring(1),
                                  radix: 16,
                                ) +
                                0xFF000000,
                          ),
                          emoji: entry.key.emoji,
                        );
                      }),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _buildDeviceStats(theme),
        ],
      ),
    );
  }

  Widget _buildDeviceStats(ThemeData theme) {
    return AnalyticsChartContainer(
      title: 'Platform Distribution',
      icon: Icons.pie_chart,
      child: _viewsByDevice.isEmpty
          ? AnalyticsEmptyState(title: 'No data', icon: Icons.pie_chart_outline)
          : Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              children: _viewsByDevice.entries.map((entry) {
                return EngagementStatItem(
                  label: entry.key.label,
                  value: entry.value.toString(),
                  icon: Icons.device_unknown,
                  color: Color(
                    int.parse(entry.key.colorHex.substring(1), radix: 16) +
                        0xFF000000,
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildInsights(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          // Key Insights Card
          AnalyticsChartContainer(
            title: 'Key Insights',
            icon: Icons.lightbulb,
            child: Column(
              children: [
                _buildInsightItem(
                  theme,
                  'Peak Viewing Time',
                  'Most of your viewers come from ${_viewsBySource.isEmpty ? "multiple sources" : _viewsBySource.entries.reduce((a, b) => a.value > b.value ? a : b).key.label.toLowerCase()}',
                  Icons.schedule,
                  theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                _buildInsightItem(
                  theme,
                  'Preferred Device',
                  'Users prefer viewing on ${_viewsByDevice.isEmpty ? "various devices" : _viewsByDevice.entries.reduce((a, b) => a.value > b.value ? a : b).key.label.toLowerCase()}',
                  Icons.device_unknown,
                  theme.colorScheme.secondary,
                ),
                const SizedBox(height: 16),
                _buildInsightItem(
                  theme,
                  'Growth Trend',
                  'Your profile views have shown consistent growth',
                  Icons.trending_up,
                  const Color(0xFF4CAF50),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Recommendations
          AnalyticsChartContainer(
            title: 'Recommendations',
            icon: Icons.auto_awesome,
            child: Column(
              children: [
                _buildRecommendation(
                  theme,
                  'Increase Content Sharing',
                  'Share more content on ${_viewsBySource.isEmpty ? "social platforms" : _viewsBySource.entries.reduce((a, b) => a.value > b.value ? a : b).key.label.toLowerCase()} to reach more viewers',
                  Icons.share,
                ),
                const SizedBox(height: 16),
                _buildRecommendation(
                  theme,
                  'Optimize for Mobile',
                  'Ensure your content is optimized for ${_viewsByDevice.isEmpty ? "all devices" : _viewsByDevice.entries.reduce((a, b) => a.value > b.value ? a : b).key.label.toLowerCase()}',
                  Icons.mobile_screen_share,
                ),
                const SizedBox(height: 16),
                _buildRecommendation(
                  theme,
                  'Engage Regularly',
                  'Post consistently to maintain viewer engagement',
                  Icons.update,
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildInsightItem(
    ThemeData theme,
    String title,
    String description,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.1), color.withValues(alpha: 0.05)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendation(
    ThemeData theme,
    String title,
    String description,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HELPER CLASSES
// ============================================================

class _TimeRangeOption {
  final String label;
  final int days;

  const _TimeRangeOption({required this.label, required this.days});
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _TabBarDelegate({required this.tabBar});

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) => false;
}
