// lib/features/social/views/screens/profile_analytics_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/ai_services/features/social/social_view_ai_service.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/widgets/logger.dart';
import '../widgets/analytics_chart.dart';

/// Ultra-Futuristic Dual-Perspective Social Analytics Screen.
/// Provides:
/// - Creator Studio (when viewed by the content owner) with deep telemetry,
///   traffic acquisition, format velocity, DoD growth, and Nova AI Creator Studio Audit.
/// - Public Creator Pulse (when viewed by viewers/community) with privacy-safe
///   virality gauge, public impact scores, and Nova AI Community Spotlight.
class ProfileAnalyticsScreen extends StatefulWidget {
  final String userId;
  final String? userName;
  final bool? isOwner;
  final String? currentUserId;

  const ProfileAnalyticsScreen({
    super.key,
    required this.userId,
    this.userName,
    this.isOwner,
    this.currentUserId,
  });

  @override
  State<ProfileAnalyticsScreen> createState() => _ProfileAnalyticsScreenState();
}

class _ProfileAnalyticsScreenState extends State<ProfileAnalyticsScreen> {
  int _selectedDays = 30;
  bool _isLoading = true;
  String? _error;
  ProfileAnalyticsData? _data;
  NovaProfileAiInsight? _aiInsight;
  bool _isLoadingAi = false;
  bool _previewAsViewer = false;

  final SocialViewAIService _aiService = SocialViewAIService();

  final List<int> _timeRanges = const [7, 30, 90];

  bool get _isEffectiveOwner {
    if (_previewAsViewer) return false;
    if (widget.isOwner != null) return widget.isOwner!;
    final current =
        widget.currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    return current != null && current == widget.userId;
  }

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final provider = context.read<PostViewProvider>();
      final data = await provider.loadProfileAnalytics(
        userId: widget.userId,
        userName: widget.userName,
        days: _selectedDays,
        forceRefresh: forceRefresh,
      );

      if (mounted) {
        setState(() {
          _data = data;
          _isLoading = false;
        });
        _loadAiInsights(data, forceRefresh: forceRefresh);
      }
    } catch (e, stack) {
      logE('Failed to load profile analytics', error: e, stackTrace: stack);
      if (mounted) {
        setState(() {
          _error = 'Unable to synchronize telemetry metrics';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadAiInsights(
    ProfileAnalyticsData data, {
    bool forceRefresh = false,
  }) async {
    if (_isLoadingAi) return;
    setState(() => _isLoadingAi = true);

    try {
      final currentId =
          widget.currentUserId ??
          Supabase.instance.client.auth.currentUser?.id ??
          data.userId;
      final insight = _isEffectiveOwner
          ? await _aiService.generateCreatorStudioAudit(
              data: data,
              currentUserId: currentId,
              forceRefresh: forceRefresh,
            )
          : await _aiService.generatePublicCommunityPulse(
              data: data,
              currentUserId: currentId,
              forceRefresh: forceRefresh,
            );

      if (mounted) {
        setState(() {
          _aiInsight = insight;
          _isLoadingAi = false;
        });
      }
    } catch (e) {
      logE('Nova AI analytics generation failed', error: e);
      if (mounted) {
        setState(() => _isLoadingAi = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isOwner = _isEffectiveOwner;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: _buildAppBar(theme, isOwner),
      body: _isLoading
          ? _buildLoadingSkeleton(theme)
          : _error != null
          ? _buildErrorView(theme)
          : RefreshIndicator(
              onRefresh: () => _loadProfileData(forceRefresh: true),
              color: theme.colorScheme.primary,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        if (isOwner) ...[
                          _buildCreatorStudioHeader(theme, isDark),
                          const SizedBox(height: 16),
                          _buildTimeRangeSelector(theme),
                          const SizedBox(height: 16),
                          _buildCreatorKeyMetrics(theme),
                          const SizedBox(height: 20),
                          _buildFormatVelocityBreakdown(theme, isDark),
                          const SizedBox(height: 20),
                          _buildVelocityTimelineCard(theme, isDark),
                          const SizedBox(height: 20),
                          _buildTrafficSourceMatrix(theme, isDark),
                          const SizedBox(height: 20),
                          _buildNovaAiAuditCard(theme, isDark, isOwner: true),
                          const SizedBox(height: 20),
                          _buildTopContentSection(theme, isDark),
                        ] else ...[
                          _buildPublicPulseHeader(theme, isDark),
                          const SizedBox(height: 16),
                          _buildViralityGaugeSection(theme, isDark),
                          const SizedBox(height: 20),
                          _buildPublicImpactMetrics(theme),
                          const SizedBox(height: 20),
                          _buildPublicFormatReach(theme, isDark),
                          const SizedBox(height: 20),
                          _buildNovaAiAuditCard(theme, isDark, isOwner: false),
                          const SizedBox(height: 20),
                          _buildPublicTopPosts(theme, isDark),
                          const SizedBox(height: 24),
                          _buildPrivacyGuaranteeBanner(theme),
                        ],
                        const SizedBox(height: 32),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme, bool isOwner) {
    final canTogglePreview =
        (widget.isOwner == true) ||
        (widget.currentUserId == widget.userId) ||
        (Supabase.instance.client.auth.currentUser?.id == widget.userId);

    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: theme.scaffoldBackgroundColor,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOwner ? Icons.insights_rounded : Icons.radar_rounded,
            color: theme.colorScheme.primary,
            size: 22,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              isOwner ? 'Creator Studio' : 'Creator Pulse',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isOwner
                    ? [
                        theme.colorScheme.primary.withValues(alpha: 0.2),
                        theme.colorScheme.secondary.withValues(alpha: 0.2),
                      ]
                    : [
                        const Color(0xFF00F0FF).withValues(alpha: 0.15),
                        const Color(0xFF7000FF).withValues(alpha: 0.15),
                      ],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color:
                    (isOwner
                            ? theme.colorScheme.primary
                            : const Color(0xFF00F0FF))
                        .withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Text(
              isOwner ? 'STUDIO PRO' : 'PUBLIC PULSE',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isOwner
                    ? theme.colorScheme.primary
                    : const Color(0xFF00F0FF),
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (canTogglePreview)
          IconButton(
            tooltip: _previewAsViewer
                ? 'Switch to Creator Studio'
                : 'Preview Public View',
            icon: Icon(
              _previewAsViewer
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: _previewAsViewer
                  ? theme.colorScheme.secondary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: () {
              setState(() {
                _previewAsViewer = !_previewAsViewer;
              });
              if (_data != null) {
                _loadAiInsights(_data!, forceRefresh: false);
              }
            },
          ),
        IconButton(
          tooltip: 'Refresh Telemetry',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => _loadProfileData(forceRefresh: true),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  // ============================================================
  // CREATOR STUDIO (OWNER VIEW) COMPONENTS
  // ============================================================

  Widget _buildCreatorStudioHeader(ThemeData theme, bool isDark) {
    final d = _data;
    final userName = d?.userName.isNotEmpty == true
        ? d!.userName
        : (widget.userName ?? 'Creator');
    final growthPct = d?.growthPercentage ?? 0.0;
    final isPositive = growthPct >= 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.1),
            theme.colorScheme.secondary.withValues(alpha: isDark ? 0.12 : 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(
            alpha: isDark ? 0.25 : 0.15,
          ),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: theme.colorScheme.primary.withValues(
                  alpha: 0.2,
                ),
                child: Text(
                  userName
                      .substring(0, userName.isNotEmpty ? 1 : 0)
                      .toUpperCase(),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            userName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.verified,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Live Creator Telemetry & Studio Insights',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color:
                      (isPositive
                              ? const Color(0xFF00E676)
                              : const Color(0xFFFF5252))
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        (isPositive
                                ? const Color(0xFF00E676)
                                : const Color(0xFFFF5252))
                            .withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 14,
                      color: isPositive
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFF5252),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${isPositive ? '+' : ''}${growthPct.toStringAsFixed(1)}% DoD',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isPositive
                            ? const Color(0xFF00E676)
                            : const Color(0xFFFF5252),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildMiniHeaderStat(
                theme,
                label: 'Today',
                value: '${d?.viewsToday ?? 0} views',
              ),
              const SizedBox(width: 12),
              _buildMiniHeaderStat(
                theme,
                label: 'Yesterday',
                value: '${d?.viewsYesterday ?? 0} views',
              ),
              const SizedBox(width: 12),
              _buildMiniHeaderStat(
                theme,
                label: 'Hourly Rate',
                value: '${(d?.velocityPerHour ?? 0).toStringAsFixed(1)}/hr',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniHeaderStat(
    ThemeData theme, {
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: theme.colorScheme.outline.withValues(alpha: 0.08),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeRangeSelector(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: _timeRanges.map((days) {
          final isSelected = _selectedDays == days;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (_selectedDays != days) {
                  setState(() => _selectedDays = days);
                  _loadProfileData();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.3,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$days Days',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCreatorKeyMetrics(ThemeData theme) {
    final d = _data;
    final totalViews = d?.totalViews ?? 0;
    final totalEngagements =
        (d?.totalReactions ?? 0) +
        (d?.totalComments ?? 0) +
        (d?.totalShares ?? 0) +
        (d?.totalSaves ?? 0);
    final engRate = d?.avgEngagementRate ?? 0.0;
    final reelsViews = d?.reelsViews ?? 0;
    final reelsPct = totalViews > 0 ? ((reelsViews / totalViews) * 100) : 0.0;

    return AnalyticsMetricGrid(
      metrics: [
        (
          label: 'Total Views',
          value: totalViews.toString(),
          icon: Icons.visibility_rounded,
          color: theme.colorScheme.primary,
          subtitle: 'Last $_selectedDays days cumulative',
          trend: d?.growthPercentage,
        ),
        (
          label: 'Engagements',
          value: totalEngagements.toString(),
          icon: Icons.favorite_rounded,
          color: const Color(0xFFFF4081),
          subtitle: '${engRate.toStringAsFixed(1)}% audience response',
          trend: null,
        ),
        (
          label: 'Reels Impact',
          value: '${reelsPct.toStringAsFixed(0)}%',
          icon: Icons.play_circle_fill_rounded,
          color: const Color(0xFF00E5FF),
          subtitle: '$reelsViews views from reels',
          trend: null,
        ),
        (
          label: 'Virality Momentum',
          value: (d?.viralityTier.title ?? 'Steady').toUpperCase(),
          icon: Icons.bolt_rounded,
          color: const Color(0xFFFFB300),
          subtitle: 'Score: ${(d?.viralityScore ?? 0).toStringAsFixed(0)}/100',
          trend: null,
        ),
      ],
    );
  }

  Widget _buildFormatVelocityBreakdown(ThemeData theme, bool isDark) {
    final d = _data;
    final totalViews = (d?.totalViews ?? 0) > 0 ? d!.totalViews : 1;
    final reelsViews = d?.reelsViews ?? 0;
    final postsViews = d?.postsViews ?? 0;
    final storiesViews = d?.storiesViews ?? 0;

    final reelsPct = (reelsViews / totalViews).clamp(0.0, 1.0);
    final postsPct = (postsViews / totalViews).clamp(0.0, 1.0);
    final storiesPct = (storiesViews / totalViews).clamp(0.0, 1.0);

    return AnalyticsChartContainer(
      title: 'Content Format Velocity',
      icon: Icons.pie_chart_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Views distribution by content type across your profile',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 14,
              child: Row(
                children: [
                  if (reelsPct > 0)
                    Expanded(
                      flex: (reelsPct * 1000).toInt().clamp(1, 1000),
                      child: Container(color: const Color(0xFF00F0FF)),
                    ),
                  if (postsPct > 0)
                    Expanded(
                      flex: (postsPct * 1000).toInt().clamp(1, 1000),
                      child: Container(color: const Color(0xFF7000FF)),
                    ),
                  if (storiesPct > 0)
                    Expanded(
                      flex: (storiesPct * 1000).toInt().clamp(1, 1000),
                      child: Container(color: const Color(0xFFFF9100)),
                    ),
                  if (reelsViews == 0 && postsViews == 0 && storiesViews == 0)
                    Expanded(
                      child: Container(
                        color: theme.colorScheme.outline.withValues(alpha: 0.2),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildFormatLegendChip(
                theme,
                color: const Color(0xFF00F0FF),
                label: 'Reels',
                count: '${d?.totalReels ?? 0}',
                views: '$reelsViews',
              ),
              _buildFormatLegendChip(
                theme,
                color: const Color(0xFF7000FF),
                label: 'Posts',
                count: '${d?.totalPosts ?? 0}',
                views: '$postsViews',
              ),
              _buildFormatLegendChip(
                theme,
                color: const Color(0xFFFF9100),
                label: 'Stories',
                count: '${d?.totalStories ?? 0}',
                views: '$storiesViews',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormatLegendChip(
    ThemeData theme, {
    required Color color,
    required String label,
    required String count,
    required String views,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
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
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$count items • $views views',
          style: TextStyle(
            fontSize: 11,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildVelocityTimelineCard(ThemeData theme, bool isDark) {
    final d = _data;
    final timeline = d?.viewsTimeline ?? [];

    return AnalyticsChartContainer(
      title: 'Views Velocity Curve',
      icon: Icons.show_chart_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Daily trajectory trend over $_selectedDays days',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${d?.totalViews ?? 0} total',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FuturisticSparklineChart(
            timeline: timeline,
            primaryColor: theme.colorScheme.primary,
            secondaryColor: theme.colorScheme.secondary,
            height: 170,
          ),
        ],
      ),
    );
  }

  Widget _buildTrafficSourceMatrix(ThemeData theme, bool isDark) {
    final d = _data;
    final sources = d?.viewsBySource ?? {};
    final total = sources.values.fold(0, (a, b) => a + b);

    return AnalyticsChartContainer(
      title: 'Traffic Discovery Sources',
      icon: Icons.hub_rounded,
      child: sources.isEmpty || total == 0
          ? const AnalyticsEmptyState(
              title: 'No Traffic Source Data',
              description:
                  'Telemetry channels will show feed and explore discovery here',
              icon: Icons.radar_outlined,
            )
          : Column(
              children: sources.entries.map((entry) {
                final pct = total > 0 ? (entry.value / total * 100) : 0.0;
                final parsedHex = entry.key.colorHex.length > 1
                    ? int.tryParse(entry.key.colorHex.substring(1), radix: 16)
                    : null;
                return AnalyticsBreakdownItem(
                  label: entry.key.label,
                  value: '${entry.value} views',
                  percentage: '${pct.toStringAsFixed(1)}%',
                  color: Color((parsedHex ?? 0x6366F1) + 0xFF000000),
                  emoji: entry.key.emoji,
                );
              }).toList(),
            ),
    );
  }

  Widget _buildNovaAiAuditCard(
    ThemeData theme,
    bool isDark, {
    required bool isOwner,
  }) {
    final ai = _aiInsight;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF673AB7).withValues(alpha: isDark ? 0.22 : 0.1),
            const Color(0xFF00BCD4).withValues(alpha: isDark ? 0.14 : 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(
            0xFF8A2BE2,
          ).withValues(alpha: isDark ? 0.35 : 0.25),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF673AB7).withValues(alpha: 0.12),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF8A2BE2).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  size: 20,
                  color: Color(0xFF00F0FF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOwner
                          ? 'Nova Creator Studio Audit'
                          : 'Nova Community Spotlight',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      isOwner
                          ? 'Cognitive performance audit & strategic recommendations'
                          : 'Public resonance & community momentum analysis',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (_isLoadingAi)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  tooltip: 'Re-analyze with Nova AI',
                  icon: const Icon(Icons.sync, size: 18),
                  onPressed: () {
                    if (_data != null) {
                      _loadAiInsights(_data!, forceRefresh: true);
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (ai == null && _isLoadingAi) ...[
            const AnalyticsSkeleton(height: 100),
          ] else if (ai != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.outline.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.psychology,
                        size: 16,
                        color: Color(0xFF00E5FF),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Key Takeaway',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ai.keyTakeaway,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ai.summary,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (ai.strengths.isNotEmpty) ...[
              Text(
                'Key Strengths',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              ...ai.strengths.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 15,
                        color: Color(0xFF00E676),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (isOwner && ai.growthOpportunities.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Growth Opportunities',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              ...ai.growthOpportunities.map(
                (o) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.rocket_launch_rounded,
                        size: 15,
                        color: Color(0xFFFF9100),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          o,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (ai.suggestedNextAction.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      theme.colorScheme.primary.withValues(alpha: 0.15),
                      theme.colorScheme.secondary.withValues(alpha: 0.1),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isOwner
                          ? Icons.tips_and_updates_rounded
                          : Icons.star_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        ai.suggestedNextAction,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ] else ...[
            const Text('Nova AI insight unavailable at this moment.'),
          ],
        ],
      ),
    );
  }

  Widget _buildTopContentSection(ThemeData theme, bool isDark) {
    final d = _data;
    final topContent = d?.topContent ?? [];

    return AnalyticsChartContainer(
      title: 'Top Performing Content',
      icon: Icons.leaderboard_rounded,
      child: topContent.isEmpty
          ? const AnalyticsEmptyState(
              title: 'No Content Recorded',
              description:
                  'Create posts and reels to see top ranking analytics here',
              icon: Icons.post_add_rounded,
            )
          : Column(
              children: topContent.asMap().entries.map((entry) {
                final index = entry.key;
                final item = entry.value;
                return _buildTopContentTile(theme, isDark, index + 1, item);
              }).toList(),
            ),
    );
  }

  Widget _buildTopContentTile(
    ThemeData theme,
    bool isDark,
    int rank,
    TopPostSummary item,
  ) {
    final isReel = item.postType == 'reel';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rank == 1
                  ? const Color(0xFFFFD700).withValues(alpha: 0.2)
                  : rank == 2
                  ? const Color(0xFFC0C0C0).withValues(alpha: 0.2)
                  : rank == 3
                  ? const Color(0xFFCD7F32).withValues(alpha: 0.2)
                  : theme.colorScheme.surfaceContainerHighest,
            ),
            alignment: Alignment.center,
            child: Text(
              '#$rank',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: rank == 1
                    ? const Color(0xFFFFD700)
                    : rank == 2
                    ? const Color(0xFFB0BEC5)
                    : rank == 3
                    ? const Color(0xFFFFB74D)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color:
                  (isReel ? const Color(0xFF00F0FF) : const Color(0xFF7000FF))
                      .withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              item.postType.toUpperCase(),
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: isReel
                    ? const Color(0xFF00E5FF)
                    : const Color(0xFF9C27B0),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.caption.isNotEmpty
                      ? item.caption
                      : 'Untitled ${item.postType}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      Icons.visibility,
                      size: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${item.viewsCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      Icons.favorite,
                      size: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${item.reactionsCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      Icons.chat_bubble,
                      size: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${item.commentsCount}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PUBLIC CREATOR PULSE (VIEWER VIEW) COMPONENTS
  // ============================================================

  Widget _buildPublicPulseHeader(ThemeData theme, bool isDark) {
    final d = _data;
    final userName = d?.userName.isNotEmpty == true
        ? d!.userName
        : (widget.userName ?? 'Creator');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF00F0FF).withValues(alpha: isDark ? 0.15 : 0.08),
            const Color(0xFF7000FF).withValues(alpha: isDark ? 0.12 : 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFF00F0FF).withValues(alpha: isDark ? 0.3 : 0.2),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: const Color(0xFF00F0FF).withValues(alpha: 0.2),
            child: Text(
              userName.substring(0, userName.isNotEmpty ? 1 : 0).toUpperCase(),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: Color(0xFF00F0FF),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        userName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.verified,
                      size: 16,
                      color: Color(0xFF00F0FF),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Public Performance Telemetry & Reach Impact',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF00F0FF).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF00F0FF).withValues(alpha: 0.35),
              ),
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.shield_outlined, size: 14, color: Color(0xFF00F0FF)),
                SizedBox(height: 2),
                Text(
                  'VERIFIED',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: Color(0xFF00F0FF),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViralityGaugeSection(ThemeData theme, bool isDark) {
    final d = _data;
    final score = d?.viralityScore ?? 0.0;
    final tier = d?.viralityTier ?? ViralityTier.steady;
    final velocity = d?.velocityPerHour ?? 0.0;

    return Center(
      child: ViralityHologramGauge(
        viralityScore: score,
        tier: tier,
        velocityPerHour: velocity,
        size: 190,
      ),
    );
  }

  Widget _buildPublicImpactMetrics(ThemeData theme) {
    final d = _data;
    final totalViews = d?.totalViews ?? 0;
    final reactions = d?.totalReactions ?? 0;
    final comments = d?.totalComments ?? 0;

    return Row(
      children: [
        Expanded(
          child: _buildPublicStatCard(
            theme,
            icon: Icons.visibility_rounded,
            color: const Color(0xFF00F0FF),
            label: 'Public Views',
            value: '$totalViews',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildPublicStatCard(
            theme,
            icon: Icons.favorite_rounded,
            color: const Color(0xFFFF4081),
            label: 'Reactions',
            value: '$reactions',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildPublicStatCard(
            theme,
            icon: Icons.chat_bubble_rounded,
            color: const Color(0xFFFFB300),
            label: 'Comments',
            value: '$comments',
          ),
        ),
      ],
    );
  }

  Widget _buildPublicStatCard(
    ThemeData theme, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPublicFormatReach(ThemeData theme, bool isDark) {
    final d = _data;
    final totalViews = (d?.totalViews ?? 0) > 0 ? d!.totalViews : 1;
    final reelsViews = d?.reelsViews ?? 0;
    final postsViews = d?.postsViews ?? 0;

    return AnalyticsChartContainer(
      title: 'Audience Format Velocity',
      icon: Icons.stream_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reels vs. Standard Posts public reach footprint',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 10,
              child: Row(
                children: totalViews <= 0
                    ? [
                        Expanded(
                          child: Container(
                            color: Colors.grey.withValues(alpha: 0.25),
                          ),
                        ),
                      ]
                    : [
                        if (reelsViews > 0)
                          Expanded(
                            flex: ((reelsViews / totalViews) * 100)
                                .toInt()
                                .clamp(1, 100),
                            child: Container(color: const Color(0xFF00F0FF)),
                          ),
                        if (postsViews > 0)
                          Expanded(
                            flex: ((postsViews / totalViews) * 100)
                                .toInt()
                                .clamp(1, 100),
                            child: Container(color: const Color(0xFF7000FF)),
                          ),
                      ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Reels Reach: ${((reelsViews / totalViews) * 100).toStringAsFixed(0)}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Posts Reach: ${((postsViews / totalViews) * 100).toStringAsFixed(0)}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPublicTopPosts(ThemeData theme, bool isDark) {
    final d = _data;
    final topContent = (d?.topContent ?? []).take(3).toList();

    return AnalyticsChartContainer(
      title: 'Trending Public Content',
      icon: Icons.local_fire_department_rounded,
      child: topContent.isEmpty
          ? const AnalyticsEmptyState(
              title: 'No Trending Posts Yet',
              description:
                  'Public posts will appear here when telemetry records views',
              icon: Icons.trending_up_rounded,
            )
          : Column(
              children: topContent.asMap().entries.map((entry) {
                return _buildTopContentTile(
                  theme,
                  isDark,
                  entry.key + 1,
                  entry.value,
                );
              }).toList(),
            ),
    );
  }

  Widget _buildPrivacyGuaranteeBanner(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Public Telemetry Privacy Shield',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Individual viewer identities, traffic routes, and device diagnostics are strictly private to the creator. Only aggregated public engagement telemetry is displayed.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // COMMON SKELETON & ERROR STATES
  // ============================================================

  Widget _buildLoadingSkeleton(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const AnalyticsSkeleton(height: 120),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: context.responsive(
              standard: 0.95,
              compact: 0.88,
              tablet: 1.1,
            ),
            children: List.generate(
              4,
              (_) => const AnalyticsSkeleton(height: 140),
            ),
          ),
          const SizedBox(height: 20),
          const AnalyticsSkeleton(height: 180),
          const SizedBox(height: 20),
          const AnalyticsSkeleton(height: 160),
        ],
      ),
    );
  }

  Widget _buildErrorView(ThemeData theme) {
    return AnalyticsEmptyState(
      title: 'Telemetry Synchronization Error',
      description:
          _error ?? 'Unable to establish connection to analytics stream',
      icon: Icons.sync_problem_rounded,
      onRetry: () => _loadProfileData(forceRefresh: true),
      isError: true,
    );
  }
}

/// Convenience alias to launch Public Creator Pulse directly from a public profile screen
class PublicCreatorPulseScreen extends StatelessWidget {
  final String userId;
  final String? userName;

  const PublicCreatorPulseScreen({
    super.key,
    required this.userId,
    this.userName,
  });

  @override
  Widget build(BuildContext context) {
    return ProfileAnalyticsScreen(
      userId: userId,
      userName: userName,
      isOwner: false,
    );
  }
}
