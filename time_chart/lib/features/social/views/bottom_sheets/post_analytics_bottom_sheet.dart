// lib/features/social/views/bottom_sheets/post_analytics_bottom_sheet.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/views/widgets/analytics_chart.dart';
import 'package:time_chart/features/social/views/bottom_sheets/public_post_telemetry_bottom_sheet.dart';
import 'package:time_chart/features/social/views/bottom_sheets/recent_viewers_bottom_sheet.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class PostAnalyticsBottomSheet extends StatefulWidget {
  final String postId;
  final String postOwnerId;
  final String currentUserId;
  final PostModel? post;
  final bool isBottomSheet;

  const PostAnalyticsBottomSheet({
    super.key,
    required this.postId,
    required this.postOwnerId,
    required this.currentUserId,
    this.post,
    this.isBottomSheet = true,
  });

  static Future<void> show({
    required BuildContext context,
    required String postId,
    required String postOwnerId,
    required String currentUserId,
    PostModel? post,
  }) {
    if (postOwnerId != currentUserId) {
      return PublicPostTelemetryBottomSheet.show(
        context: context,
        postId: postId,
      );
    }

    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => PostAnalyticsBottomSheet(
        postId: postId,
        postOwnerId: postOwnerId,
        currentUserId: currentUserId,
        post: post,
        isBottomSheet: true,
      ),
    );
  }

  @override
  State<PostAnalyticsBottomSheet> createState() =>
      _PostAnalyticsBottomSheetState();
}

typedef PostAnalyticsScreen = PostAnalyticsBottomSheet;

class _PostAnalyticsBottomSheetState extends State<PostAnalyticsBottomSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  PostAnalytics? _analytics;
  PublicPostTelemetry? _telemetry;
  bool _isOwner = false;
  final int _selectedDays = 30;
  String? _error;

  @override
  void initState() {
    super.initState();
    _isOwner = widget.postOwnerId == widget.currentUserId;
    _tabController = TabController(length: 4, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isOwner) {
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
      final futures = await Future.wait([
        provider.loadAnalytics(
          postId: widget.postId,
          days: _selectedDays,
          forceRefresh: true,
        ),
        provider.loadPublicTelemetry(
          postId: widget.postId,
          days: _selectedDays,
          forceRefresh: true,
        ),
      ]);

      if (mounted) {
        setState(() {
          _analytics = futures[0] as PostAnalytics;
          _telemetry = futures[1] as PublicPostTelemetry;
          _isLoading = false;
        });
      }
    } catch (e) {
      logE('Error loading creator analytics', error: e);
      if (mounted) {
        setState(() {
          _error = 'Failed to load studio analytics';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // If not creator/owner, route to public telemetry
    if (!_isOwner) {
      return PublicPostTelemetryBottomSheet(postId: widget.postId);
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.90,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  StandardBottomSheetHeader(
                    title: 'Creator Studio Analytics',
                    subtitle:
                        'Deep telemetry, audience retention & Nova AI audit',
                    icon: Icons.auto_graph_rounded,
                    showDragHandle: true,
                    showDivider: true,
                    showCloseButton: true,
                    onClose: () => Navigator.of(context).pop(),
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: _loadAnalytics,
                      tooltip: 'Refresh',
                    ),
                  ),
                  // Professional Studio TabBar (Clean, Non-truncated)
                  Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      dividerColor: Colors.transparent,
                      indicatorSize: TabBarIndicatorSize.tab,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 18),
                      indicator: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00C6FF), Color(0xFF0072FF)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFF0072FF,
                            ).withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      labelColor: Colors.white,
                      unselectedLabelColor: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        letterSpacing: 0.2,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      tabs: const [
                        Tab(text: 'Overview'),
                        Tab(text: 'Viewers'),
                        Tab(text: 'Retention'),
                        Tab(text: 'Nova AI ✨'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FuturisticLoadingIndicator(),
                                SizedBox(height: 12),
                                Text('Synthesizing creator metrics...'),
                              ],
                            ),
                          )
                        : _error != null
                        ? Center(
                            child: AnalyticsEmptyState(
                              title: 'Telemetry Unavailable',
                              description: _error,
                              icon: Icons.error_outline,
                              onRetry: _loadAnalytics,
                              isError: true,
                            ),
                          )
                        : TabBarView(
                            controller: _tabController,
                            children: [
                              _buildOverviewTab(theme, isDark),
                              _buildViewersTab(theme, isDark),
                              _buildRetentionTab(theme, isDark),
                              _buildNovaAiTab(theme, isDark),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 1: OVERVIEW
  // ────────────────────────────────────────────────────────────
  Widget _buildOverviewTab(ThemeData theme, bool isDark) {
    final a = _analytics ?? PostAnalytics.empty(widget.postId);
    final t = _telemetry ?? PublicPostTelemetry.empty(widget.postId);
    final reachPercent = a.totalViews > 0
        ? (a.uniqueViews / a.totalViews * 100).toStringAsFixed(1)
        : '0';

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        // Virality Hologram Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF131924) : Colors.grey.shade100),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF00F0FF).withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              ViralityHologramGauge(
                viralityScore: t.viralityScore,
                tier: t.viralityTier,
                velocityPerHour: t.velocityPerHour,
                size: 150,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ALGORITHMIC REACH',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF00F0FF),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${t.formattedTotalViews} Views',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${t.uniqueViews} unique audiences reached across ${a.dailyViews.length} active reporting days.',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white70 : Colors.black87,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Key Metrics Grid
        AnalyticsMetricGrid(
          crossAxisCount: 2,
          spacing: 12,
          metrics: [
            (
              label: 'Unique Reach',
              value: a.formattedUniqueViews,
              icon: Icons.fingerprint,
              color: const Color(0xFF00F0FF),
              subtitle: '$reachPercent% of impressions',
              trend: a.viewsTrend,
            ),
            (
              label: 'Engagement Rate',
              value: '${a.engagementRate}%',
              icon: Icons.thumb_up_alt_outlined,
              color: const Color(0xFFFF007F),
              subtitle: '${a.reactionsTotal} interactions',
              trend: null,
            ),
            (
              label: 'Total Comments',
              value: '${a.commentsCount}',
              icon: Icons.chat_bubble_outline,
              color: const Color(0xFF00E676),
              subtitle: 'Discussion velocity',
              trend: null,
            ),
            (
              label: 'Shares & Reposts',
              value: '${a.sharesCount + a.repostsCount}',
              icon: Icons.share_outlined,
              color: const Color(0xFFFF9800),
              subtitle: 'Outbound virality',
              trend: null,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Acquisition Source Breakdown
        if (a.sourceBreakdown.isNotEmpty) ...[
          Text(
            'TRAFFIC ACQUISITION CHANNELS',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
              color: const Color(0xFF00F0FF),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (isDark ? const Color(0xFF131924) : Colors.grey.shade100),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: a.sourceBreakdown.map((item) {
                return AnalyticsBreakdownItem(
                  label: item.source.label,
                  value: '${item.count}',
                  percentage: '${item.percentage.toStringAsFixed(1)}%',
                  color: Color(
                    int.tryParse(
                          item.source.colorHex.replaceFirst('#', '0xFF'),
                        ) ??
                        0xFF6366F1,
                  ),
                  emoji: item.source.emoji,
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Device Distribution
        if (a.deviceBreakdown.isNotEmpty) ...[
          Text(
            'DEVICE DISTRIBUTION',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
              color: const Color(0xFF8A2BE2),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (isDark ? const Color(0xFF131924) : Colors.grey.shade100),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: a.deviceBreakdown.map((item) {
                return AnalyticsBreakdownItem(
                  label: item.device.label,
                  value: '${item.count}',
                  percentage: '${item.percentage.toStringAsFixed(1)}%',
                  color: Color(
                    int.tryParse(
                          item.device.colorHex.replaceFirst('#', '0xFF'),
                        ) ??
                        0xFF8A2BE2,
                  ),
                  emoji: item.device.emoji,
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 2: AUDIENCE VIEWERS
  // ────────────────────────────────────────────────────────────
  Widget _buildViewersTab(ThemeData theme, bool isDark) {
    return RecentViewersBottomSheet(
      postId: widget.postId,
      postOwnerId: widget.postOwnerId,
      currentUserId: widget.currentUserId,
      isBottomSheet: false,
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 3: RETENTION WATERFALL
  // ────────────────────────────────────────────────────────────
  Widget _buildRetentionTab(ThemeData theme, bool isDark) {
    final a = _analytics ?? PostAnalytics.empty(widget.postId);
    final completion = a.videoEngagement.completionRate;
    final avgDuration = a.videoEngagement.avgWatchTime.toInt();

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        FuturisticRetentionWaterfallChart(
          completionRate: completion,
          totalViews: a.totalViews,
          height: 220,
        ),
        const SizedBox(height: 16),

        // Key retention indicators
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                title: 'Avg Watch Time',
                value: '${avgDuration}s',
                subtitle: 'Audience dwell duration',
                icon: Icons.timer_outlined,
                color: const Color(0xFF00F0FF),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildMetricTile(
                title: 'Watch-Through %',
                value: '${completion.toStringAsFixed(1)}%',
                subtitle: completion >= 60
                    ? 'Viral Benchmark Met'
                    : 'Target: >60%',
                icon: Icons.task_alt,
                color: const Color(0xFF00E676),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Retention Hook Guide
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF131924) : Colors.grey.shade100),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF00E676).withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.psychology_outlined,
                    color: Color(0xFF00E676),
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'RETENTION DIAGNOSTICS',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: Color(0xFF00E676),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'The initial 3-second window accounts for 70% of algorithmic promotion decisions. Your post hook holds strong retention across initial impressions.',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white70 : Colors.black87,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 4: NOVA AI AUDIT
  // ────────────────────────────────────────────────────────────
  Widget _buildNovaAiTab(ThemeData theme, bool isDark) {
    final a = _analytics ?? PostAnalytics.empty(widget.postId);
    final t = _telemetry ?? PublicPostTelemetry.empty(widget.postId);

    final insight = NovaAiPostInsight.generate(
      totalViews: a.totalViews,
      uniqueViews: a.uniqueViews,
      reactionsCount: a.reactionsTotal,
      commentsCount: a.commentsCount,
      sharesCount: a.sharesCount,
      completionPercent: a.videoEngagement.completionRate,
      velocityPerHour: t.velocityPerHour,
    );

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        NovaAiInsightCard(
          insight: insight,
          onExecuteAction: () {
            if (Navigator.canPop(context)) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 11,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Builder(
            builder: (ctx) => Text(
              subtitle,
              style: TextStyle(
                fontSize: 9,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
