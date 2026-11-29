// lib/features/social/views/bottom_sheets/public_post_telemetry_bottom_sheet.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/widgets/analytics_chart.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

/// Community & Viewer Telemetry Modal Bottom Sheet.
/// Strictly follows the app theme design system with DraggableScrollableSheet,
/// Material surfaces, StandardBottomSheetHeader, and dynamic light/dark theming.
class PublicPostTelemetryBottomSheet extends StatefulWidget {
  final String postId;

  const PublicPostTelemetryBottomSheet({super.key, required this.postId});

  /// Static entry helper for showing the bottom sheet.
  static Future<void> show({
    required BuildContext context,
    required String postId,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => PublicPostTelemetryBottomSheet(postId: postId),
    );
  }

  @override
  State<PublicPostTelemetryBottomSheet> createState() =>
      _PublicPostTelemetryBottomSheetState();
}

class _PublicPostTelemetryBottomSheetState
    extends State<PublicPostTelemetryBottomSheet> {
  bool _isLoading = true;
  PublicPostTelemetry? _telemetry;
  final int _selectedDays = 30;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadTelemetry();
    });
  }

  Future<void> _loadTelemetry({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    final provider = context.read<PostViewProvider>();
    final data = await provider.loadPublicTelemetry(
      postId: widget.postId,
      days: _selectedDays,
      forceRefresh: forceRefresh,
    );
    if (mounted) {
      setState(() {
        _telemetry = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  StandardBottomSheetHeader(
                    title: 'Post Pulse & Telemetry',
                    subtitle: 'Real-time virality & engagement dynamics',
                    icon: Icons.insights_rounded,
                    showDragHandle: true,
                    showDivider: true,
                    showCloseButton: true,
                    onClose: () => Navigator.of(context).pop(),
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: () => _loadTelemetry(forceRefresh: true),
                      tooltip: 'Refresh',
                    ),
                  ),
                  Expanded(
                    child: _isLoading
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const FuturisticLoadingIndicator(),
                                const SizedBox(height: 12),
                                Text(
                                  'Syncing telemetry...',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : _telemetry == null
                        ? Center(
                            child: Text(
                              'Telemetry unavailable',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : _buildContent(theme, colorScheme, scrollController),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(
    ThemeData theme,
    ColorScheme colorScheme,
    ScrollController scrollController,
  ) {
    final data = _telemetry!;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // ── Card 1: Virality Hologram Gauge & Key Metrics ──
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            children: [
              ViralityHologramGauge(
                viralityScore: data.viralityScore,
                tier: data.viralityTier,
                velocityPerHour: data.velocityPerHour,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Divider(
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              // Row of 3 mini stats
              Row(
                children: [
                  Expanded(
                    child: _buildMiniStat(
                      theme: theme,
                      colorScheme: colorScheme,
                      label: 'Total Views',
                      value: data.formattedTotalViews,
                      icon: Icons.visibility_outlined,
                      color: colorScheme.primary,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                  Expanded(
                    child: _buildMiniStat(
                      theme: theme,
                      colorScheme: colorScheme,
                      label: 'Unique Viewers',
                      value: data.formattedUniqueViews,
                      icon: Icons.group_outlined,
                      color: colorScheme.secondary,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                  Expanded(
                    child: _buildMiniStat(
                      theme: theme,
                      colorScheme: colorScheme,
                      label: 'Avg Completion',
                      value:
                          '${data.averageCompletionPercent.toStringAsFixed(0)}%',
                      icon: Icons.play_circle_outline_rounded,
                      color: colorScheme.tertiary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Card 2: Interactive Views Velocity Scrubber ──
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Icon(
                Icons.show_chart_rounded,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Views Velocity Timeline',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: FuturisticSparklineChart(
            timeline: data.timeline,
            primaryColor: colorScheme.primary,
            secondaryColor: colorScheme.secondary,
            height: 170,
          ),
        ),
        const SizedBox(height: 20),

        // ── Card 3: 24h & 7d Dynamics ──
        Row(
          children: [
            Expanded(
              child: _buildDynamicCard(
                theme: theme,
                colorScheme: colorScheme,
                title: 'Today Views',
                value: '${data.viewsToday}',
                deltaPercent: data.dayOverDayGrowthPercent,
                subtitle: 'vs yesterday (${data.viewsYesterday})',
                icon: Icons.trending_up_rounded,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildDynamicCard(
                theme: theme,
                colorScheme: colorScheme,
                title: '7-Day Volume',
                value: data.formattedViews7d,
                deltaPercent: null,
                subtitle: '30-Day: ${data.formattedViews30d}',
                icon: Icons.calendar_today_rounded,
                color: colorScheme.tertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // ── Card 4: Privacy & Community Trust Footnote ──
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, size: 20, color: colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Community view metrics are aggregate and anonymized to protect viewer privacy.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildMiniStat({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(height: 6),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildDynamicCard({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required String title,
    required String value,
    required double? deltaPercent,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 20, color: color),
              if (deltaPercent != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (deltaPercent >= 0
                                ? colorScheme.primary
                                : colorScheme.error)
                            .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${deltaPercent >= 0 ? '+' : ''}${deltaPercent.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: deltaPercent >= 0
                          ? colorScheme.primary
                          : colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              color: colorScheme.onSurface,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
