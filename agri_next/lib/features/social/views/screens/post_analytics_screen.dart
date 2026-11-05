// lib/features/social/views/screens/post_analytics_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/core/theme/app_layout.dart';
import 'package:agri_next/features/social/views/models/post_views_model.dart';
import 'package:agri_next/features/social/views/providers/post_view_provider.dart';
import 'package:agri_next/features/social/post/models/post_model.dart';
import 'package:agri_next/widgets/logger.dart';

import '../widgets/analytics_chart.dart';

class PostAnalyticsScreen extends StatefulWidget {
  final String postId;
  final String postOwnerId;
  final String currentUserId;
  final PostModel? post;
  final bool isBottomSheet;

  const PostAnalyticsScreen({
    super.key,
    required this.postId,
    required this.postOwnerId,
    required this.currentUserId,
    this.post,
    this.isBottomSheet = false,
  });

  @override
  State<PostAnalyticsScreen> createState() => _PostAnalyticsScreenState();
}

class _PostAnalyticsScreenState extends State<PostAnalyticsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  PostAnalytics? _analytics;
  bool _isOwner = false;
  int _selectedDays = 30;
  String? _error;

  final List<_TimeRangeOption> _timeRanges = const [
    _TimeRangeOption(label: '7 Days', days: 7),
    _TimeRangeOption(label: '30 Days', days: 30),
    _TimeRangeOption(label: '90 Days', days: 90),
  ];

  @override
  void initState() {
    super.initState();
    _isOwner = widget.postOwnerId == widget.currentUserId;
    _tabController = TabController(length: _isOwner ? 4 : 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadAnalytics();
      }
    });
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
      final provider = context.read<PostViewProvider>();
      final analytics = await provider.loadAnalytics(
        postId: widget.postId,
        days: _selectedDays,
        forceRefresh: true,
      );

      if (mounted) {
        setState(() {
          _analytics = analytics;
          _isLoading = false;
        });
      }
    } catch (e) {
      logE('Error loading post analytics', error: e);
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

    if (widget.isBottomSheet) {
      return _buildBottomSheet(theme);
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Post Analytics'),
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
          : _buildContent(theme),
    );
  }

  Widget _buildBottomSheet(ThemeData theme) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            color: theme.scaffoldBackgroundColor,
            child: CustomScrollView(
              controller: scrollController,
              slivers: [
                // Handle
                SliverToBoxAdapter(
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 4),
                      height: 4,
                      width: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.3,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),

                // Header
                SliverAppBar(
                  automaticallyImplyLeading: false,
                  title: const Text('Post Insights'),
                  centerTitle: true,
                  pinned: true,
                  elevation: 0,
                  bottom: TabBar(
                    controller: _tabController,
                    indicatorSize: TabBarIndicatorSize.tab,
                    tabs: [
                      const Tab(text: 'Overview'),
                      const Tab(text: 'Engagement'),
                      if (_isOwner) const Tab(text: 'Audience'),
                      if (_isOwner) const Tab(text: 'Performance'),
                    ],
                  ),
                ),

                // Content
                if (_isLoading)
                  SliverFillRemaining(child: _buildLoadingState(theme))
                else if (_error != null)
                  SliverFillRemaining(child: _buildErrorState(theme))
                else
                  SliverFillRemaining(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildOverviewTab(theme),
                        _buildEngagementTab(theme),
                        if (_isOwner) _buildAudienceTab(theme),
                        if (_isOwner) _buildPerformanceTab(theme),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: context.responsive(standard: 0.95, compact: 0.88, tablet: 1.1),
              children: List.generate(4, (_) => AnalyticsSkeleton(height: 150)),
            ),
            const SizedBox(height: 12),
            AnalyticsSkeleton(height: 280),
            const SizedBox(height: 12),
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

  Widget _buildContent(ThemeData theme) {
    return CustomScrollView(
      slivers: [
        // Header Section
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        theme.colorScheme.primary.withValues(alpha: 0.15),
                        theme.colorScheme.secondary.withValues(alpha: 0.08),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.trending_up,
                        size: 28,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Post Performance',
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
                ),

                const SizedBox(height: 12),

                // Main Metrics Grid
                Text(
                  'Key Metrics',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),

                _buildKeyMetrics(theme),
              ],
            ),
          ),
        ),

        // Tabs
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabBarDelegate(
            tabBar: TabBar(
              controller: _tabController,
              tabs: [
                const Tab(text: 'Overview'),
                const Tab(text: 'Engagement'),
                if (_isOwner) const Tab(text: 'Audience'),
                if (_isOwner) const Tab(text: 'Performance'),
              ],
            ),
          ),
        ),

        // Tab Content
        SliverFillRemaining(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildOverviewTab(theme),
              _buildEngagementTab(theme),
              if (_isOwner) _buildAudienceTab(theme),
              if (_isOwner) _buildPerformanceTab(theme),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKeyMetrics(ThemeData theme) {
    if (_analytics == null) return const SizedBox.shrink();

    return AnalyticsMetricGrid(
      metrics: [
        (
          label: 'Total Views',
          value: _analytics!.formattedTotalViews,
          icon: Icons.visibility,
          color: theme.colorScheme.primary,
          subtitle: null,
          trend: 8.5,
        ),
        (
          label: 'Unique Views',
          value: _analytics!.formattedUniqueViews,
          icon: Icons.people,
          color: theme.colorScheme.secondary,
          subtitle: null,
          trend: null,
        ),
        (
          label: 'Engagement Rate',
          value: _analytics!.formattedEngagementRate,
          icon: Icons.favorite,
          color: const Color(0xFFFF6B6B),
          subtitle: null,
          trend: 5.2,
        ),
        (
          label: 'Total Engagement',
          value: _analytics!.formattedEngagement,
          icon: Icons.chat_bubble,
          color: const Color(0xFF4CAF50),
          subtitle: null,
          trend: null,
        ),
      ],
    );
  }

  Widget _buildOverviewTab(ThemeData theme) {
    if (_analytics == null) {
      return _buildEmptyTabState(theme, 'No analytics data', Icons.analytics);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          // Views Over Time Chart
          AnalyticsChartContainer(
            title: 'Views Over Time',
            icon: Icons.show_chart,
            child: _analytics!.dailyViews.isEmpty
                ? AnalyticsEmptyState(
                    title: 'No chart data',
                    description: 'Not enough data to display the chart',
                    icon: Icons.show_chart_outlined,
                  )
                : _buildViewsChart(theme),
          ),

          const SizedBox(height: 12),

          // Source Breakdown
          if (_analytics!.hasSourceData)
            AnalyticsChartContainer(
              title: 'Views by Source',
              icon: Icons.pie_chart,
              child: Column(
                children: [
                  ..._analytics!.sourceBreakdown.map((item) {
                    return AnalyticsBreakdownItem(
                      label: item.label,
                      value: item.formattedCount,
                      percentage: item.formattedPercentage,
                      color: Color(
                        int.parse(item.colorHex.substring(1), radix: 16) +
                            0xFF000000,
                      ),
                      emoji: item.emoji,
                    );
                  }),
                ],
              ),
            ),

          if (_analytics!.hasSourceData) const SizedBox(height: 12),

          // Device Breakdown
          if (_analytics!.hasDeviceData)
            AnalyticsChartContainer(
              title: 'Views by Device',
              icon: Icons.devices,
              child: Column(
                children: [
                  ..._analytics!.deviceBreakdown.map((item) {
                    return AnalyticsBreakdownItem(
                      label: item.label,
                      value: item.formattedCount,
                      percentage: item.formattedPercentage,
                      color: Color(
                        int.parse(item.colorHex.substring(1), radix: 16) +
                            0xFF000000,
                      ),
                      emoji: item.emoji,
                    );
                  }),
                ],
              ),
            ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildEngagementTab(ThemeData theme) {
    if (_analytics == null) {
      return _buildEmptyTabState(theme, 'No engagement data', Icons.favorite);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          // Engagement Metrics Grid
          AnalyticsMetricGrid(
            metrics: [
              (
                label: 'Reactions',
                value: _analytics!.formattedReactions,
                icon: Icons.favorite,
                color: Colors.red,
                subtitle: null,
                trend: null,
              ),
              (
                label: 'Comments',
                value: _analytics!.formattedComments,
                icon: Icons.chat_bubble,
                color: Colors.blue,
                subtitle: null,
                trend: null,
              ),
              (
                label: 'Reposts',
                value: _analytics!.formattedReposts,
                icon: Icons.repeat,
                color: Colors.green,
                subtitle: null,
                trend: null,
              ),
              (
                label: 'Saves',
                value: _analytics!.formattedSaves,
                icon: Icons.bookmark,
                color: Colors.amber,
                subtitle: null,
                trend: null,
              ),
              if (_analytics!.isAd)
                (
                  label: 'CTA Clicks',
                  value: _analytics!.formattedCtaClicks,
                  icon: Icons.touch_app,
                  color: Colors.orange,
                  subtitle: null,
                  trend: null,
                ),
              if (_analytics!.isAd)
                (
                  label: 'CTR',
                  value: _analytics!.formattedCtr,
                  icon: Icons.ads_click,
                  color: Colors.purple,
                  subtitle: null,
                  trend: null,
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Engagement Quality
          AnalyticsChartContainer(
            title: 'Engagement Quality',
            icon: Icons.analytics,
            child: QualityIndicator(
              label: 'Engagement Rate',
              quality: _analytics!.engagementQuality,
              value: (_analytics!.engagementRate / 20).clamp(0.0, 1.0),
              color: Color(
                int.parse(
                      _analytics!.engagementQualityColorHex.substring(1),
                      radix: 16,
                    ) +
                    0xFF000000,
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Video Engagement (if applicable)
          if (_analytics!.videoEngagement.hasData)
            AnalyticsChartContainer(
              title: 'Video Performance',
              icon: Icons.play_circle,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: EngagementStatItem(
                          label: 'Avg Watch Time',
                          value:
                              _analytics!.videoEngagement.formattedAvgWatchTime,
                          icon: Icons.timer,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Expanded(
                        child: EngagementStatItem(
                          label: 'Completion',
                          value: _analytics!
                              .videoEngagement
                              .formattedCompletionRate,
                          icon: Icons.check_circle,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  QualityIndicator(
                    label: 'Completion Rate',
                    quality: _analytics!.videoEngagement.completionQuality,
                    value: (_analytics!.videoEngagement.completionRate / 100)
                        .clamp(0.0, 1.0),
                    color: Color(
                      _getCompletionColor(
                        _analytics!.videoEngagement.completionRate,
                      ).toARGB32(),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildAudienceTab(ThemeData theme) {
    if (_analytics == null) {
      return _buildEmptyTabState(theme, 'No audience data', Icons.people);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          // Audience Size
          AnalyticsChartContainer(
            title: 'Audience Overview',
            icon: Icons.people,
            child: Row(
              children: [
                Expanded(
                  child: EngagementStatItem(
                    label: 'Total Views',
                    value: _analytics!.formattedTotalViews,
                    icon: Icons.visibility,
                    color: theme.colorScheme.primary,
                  ),
                ),
                Expanded(
                  child: EngagementStatItem(
                    label: 'Unique Viewers',
                    value: _analytics!.formattedUniqueViews,
                    icon: Icons.person,
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Device Distribution
          if (_analytics!.hasDeviceData)
            AnalyticsChartContainer(
              title: 'Device Distribution',
              icon: Icons.devices,
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                children: _analytics!.deviceBreakdown.map((item) {
                  return EngagementStatItem(
                    label: item.label,
                    value: item.formattedPercentage,
                    icon: Icons.device_unknown,
                    color: Color(
                      int.parse(item.colorHex.substring(1), radix: 16) +
                          0xFF000000,
                    ),
                  );
                }).toList(),
              ),
            ),

          const SizedBox(height: 12),

          // Source Distribution
          if (_analytics!.hasSourceData)
            AnalyticsChartContainer(
              title: 'Traffic Sources',
              icon: Icons.source,
              child: Column(
                children: [
                  ..._analytics!.sourceBreakdown.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: AnalyticsBreakdownItem(
                        label: item.label,
                        value: item.formattedCount,
                        percentage: item.formattedPercentage,
                        color: Color(
                          int.parse(item.colorHex.substring(1), radix: 16) +
                              0xFF000000,
                        ),
                        emoji: item.emoji,
                      ),
                    );
                  }),
                ],
              ),
            ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildPerformanceTab(ThemeData theme) {
    if (_analytics == null) {
      return _buildEmptyTabState(
        theme,
        'No performance data',
        Icons.trending_up,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          // Performance Summary
          AnalyticsChartContainer(
            title: 'Performance Summary',
            icon: Icons.trending_up,
            child: Column(
              children: [
                ComparisonCard(
                  title: 'Views Performance',
                  current: _analytics!.totalViews.toString(),
                  previous: (_analytics!.totalViews ~/ 2).toString(),
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                ComparisonCard(
                  title: 'Engagement Performance',
                  current: _analytics!.reactionsTotal.toString(),
                  previous: (_analytics!.reactionsTotal ~/ 2).toString(),
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                ComparisonCard(
                  title: 'Reach Performance',
                  current: _analytics!.uniqueViews.toString(),
                  previous: (_analytics!.uniqueViews ~/ 2).toString(),
                  color: theme.colorScheme.secondary,
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Performance Metrics
          AnalyticsChartContainer(
            title: 'Key Performance Indicators',
            icon: Icons.bar_chart,
            child: Column(
              children: [
                QualityIndicator(
                  label: 'Engagement Rate',
                  quality: _analytics!.engagementQuality,
                  value: (_analytics!.engagementRate / 20).clamp(0.0, 1.0),
                  color: Color(
                    int.parse(
                          _analytics!.engagementQualityColorHex.substring(1),
                          radix: 16,
                        ) +
                        0xFF000000,
                  ),
                ),
                const SizedBox(height: 24),
                if (_analytics!.isAd)
                  QualityIndicator(
                    label: 'Click-Through Rate',
                    quality: _analytics!.ctr > 5
                        ? 'Excellent'
                        : _analytics!.ctr > 2
                        ? 'Good'
                        : 'Average',
                    value: (_analytics!.ctr / 10).clamp(0.0, 1.0),
                    color: Colors.orange,
                  ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Recommendations
          AnalyticsChartContainer(
            title: 'Optimization Tips',
            icon: Icons.auto_awesome,
            child: Column(
              children: [
                _buildOptimizationTip(
                  theme,
                  'Optimal Posting Time',
                  'Post during peak hours when your audience is most active',
                  Icons.schedule,
                ),
                const SizedBox(height: 16),
                _buildOptimizationTip(
                  theme,
                  'Content Quality',
                  'Focus on creating high-quality content for better engagement',
                  Icons.high_quality,
                ),
                const SizedBox(height: 16),
                _buildOptimizationTip(
                  theme,
                  'Cross-Platform Share',
                  'Share your content across multiple platforms for wider reach',
                  Icons.share,
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildViewsChart(ThemeData theme) {
    // Simple bar chart representation
    return SizedBox(
      height: 200,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: _analytics!.dailyViews.asMap().entries.map((entry) {
                final data = entry.value;
                final maxViews = _analytics!.dailyViews
                    .map((d) => d.views)
                    .reduce((a, b) => a > b ? a : b);
                final height = (data.views / maxViews) * 150;

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Tooltip(
                          message: '${data.views} views',
                          child: Container(
                            height: height,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  theme.colorScheme.primary.withValues(
                                    alpha: 0.6,
                                  ),
                                  theme.colorScheme.primary.withValues(
                                    alpha: 0.3,
                                  ),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.5,
                                ),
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
          ),
          const SizedBox(height: 12),
          Row(
            children: _analytics!.dailyViews.map((data) {
              return Expanded(
                child: Center(
                  child: Text(
                    data.shortDate,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTabState(ThemeData theme, String title, IconData icon) {
    return Center(
      child: AnalyticsEmptyState(
        title: title,
        description: 'Check back later for more data',
        icon: icon,
      ),
    );
  }

  Widget _buildOptimizationTip(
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

  Color _getCompletionColor(double rate) {
    if (rate >= 70) return Colors.green;
    if (rate >= 40) return Colors.amber;
    if (rate >= 20) return Colors.orange;
    return Colors.red;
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
