import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

// ============================================================
// METRIC CARD WIDGET
// ============================================================

class AnalyticsMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final double? trend;
  final bool isTrending;
  final VoidCallback? onTap;

  const AnalyticsMetricCard({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.color,
    this.trend,
    this.isTrending = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.withValues(alpha: isDark ? 0.15 : 0.1),
              color.withValues(alpha: isDark ? 0.05 : 0.02),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.08),
              blurRadius: 16,
              spreadRadius: 2,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Header with icon and trend
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: color.withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: Icon(icon, size: 22, color: color),
                ),
                if (trend != null && trend != 0)
                  _buildTrendBadge(theme, trend!),
              ],
            ),
            const SizedBox(height: 16),

            // Value
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: isDark ? Colors.white : Colors.black87,
                letterSpacing: -1,
              ),
            ),

            // Label
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),

            // Subtitle
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.3,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTrendBadge(ThemeData theme, double trend) {
    final isPositive = trend > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isPositive
            ? Colors.green.withValues(alpha: 0.15)
            : Colors.red.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPositive
              ? Colors.green.withValues(alpha: 0.3)
              : Colors.red.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.trending_up : Icons.trending_down,
            size: 14,
            color: isPositive ? Colors.green : Colors.red,
          ),
          const SizedBox(width: 4),
          Text(
            '${isPositive ? '+' : ''}${trend.toStringAsFixed(1)}%',
            style: theme.textTheme.labelSmall?.copyWith(
              color: isPositive ? Colors.green : Colors.red,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// METRIC GRID WIDGET
// ============================================================

class AnalyticsMetricGrid extends StatelessWidget {
  final List<
    ({
      String label,
      String value,
      IconData icon,
      Color color,
      String? subtitle,
      double? trend,
    })
  >
  metrics;
  final int crossAxisCount;
  final double spacing;

  const AnalyticsMetricGrid({
    super.key,
    required this.metrics,
    this.crossAxisCount = 2,
    this.spacing = 16,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
        childAspectRatio: context.responsive(
          standard: 0.95,
          compact: 0.88,
          tablet: 1.1,
        ),
      ),
      itemCount: metrics.length,
      itemBuilder: (context, index) {
        final metric = metrics[index];
        return AnalyticsMetricCard(
          label: metric.label,
          value: metric.value,
          icon: metric.icon,
          color: metric.color,
          subtitle: metric.subtitle,
          trend: metric.trend,
        );
      },
    );
  }
}

// ============================================================
// CHART CONTAINER WIDGET
// ============================================================

class AnalyticsChartContainer extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onRefresh;
  final bool isLoading;

  const AnalyticsChartContainer({
    super.key,
    required this.title,
    this.icon,
    required this.child,
    this.padding,
    this.onRefresh,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Padding(
        padding: padding ?? const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 22, color: theme.colorScheme.primary),
                      const SizedBox(width: 12),
                    ],
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (onRefresh != null && !isLoading)
                  IconButton(
                    icon: Icon(
                      Icons.refresh,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    onPressed: onRefresh,
                    tooltip: 'Refresh',
                  ),
                if (isLoading)
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: FuturisticLoadingIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(
                        theme.colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),

            // Content
            child,
          ],
        ),
      ),
    );
  }
}

// ============================================================
// BREAKDOWN ITEM WIDGET
// ============================================================

class AnalyticsBreakdownItem extends StatelessWidget {
  final String label;
  final String value;
  final String percentage;
  final Color color;
  final String? emoji;

  const AnalyticsBreakdownItem({
    super.key,
    required this.label,
    required this.value,
    required this.percentage,
    required this.color,
    this.emoji,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Label with emoji
            Expanded(
              child: Row(
                children: [
                  if (emoji != null) ...[
                    Text(emoji!, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

            // Value and percentage
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  percentage,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Progress bar
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: FuturisticLinearLoadingIndicator(
            value:
                ((double.tryParse(percentage.replaceAll('%', '')) ?? 0) / 100)
                    .clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation(color.withValues(alpha: 0.7)),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ============================================================
// ENGAGEMENT STAT WIDGET
// ============================================================

class EngagementStatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const EngagementStatItem({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Icon(icon, size: 24, color: color),
        ),
        const SizedBox(height: 12),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

// ============================================================
// EMPTY STATE WIDGET
// ============================================================

class AnalyticsEmptyState extends StatelessWidget {
  final String title;
  final String? description;
  final IconData icon;
  final VoidCallback? onRetry;
  final bool isError;

  const AnalyticsEmptyState({
    super.key,
    required this.title,
    this.description,
    required this.icon,
    this.onRetry,
    this.isError = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: isError
                    ? theme.colorScheme.errorContainer.withValues(alpha: 0.3)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 64,
                color: isError
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            if (description != null) ...[
              const SizedBox(height: 12),
              Text(
                description!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try Again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// SKELETON LOADER WIDGET
// ============================================================

class AnalyticsSkeleton extends StatefulWidget {
  final double height;

  const AnalyticsSkeleton({super.key, this.height = 200});

  @override
  State<AnalyticsSkeleton> createState() => _AnalyticsSkeletonState();
}

class _AnalyticsSkeletonState extends State<AnalyticsSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_animationController.isAnimating) _animationController.stop();
    } else if (!_animationController.isAnimating) {
      _animationController.repeat();
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, _) {
        return Container(
          height: widget.height,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.3,
            ),
          ),
          child: Column(
            children: [
              // Header skeleton
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 12,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FractionallySizedBox(
                          widthFactor: 0.6,
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Bars skeleton
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(5, (i) {
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.0),
                        child: FractionallySizedBox(
                          heightFactor: 0.4 + (i * 0.15),
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
// QUALITY INDICATOR WIDGET
// ============================================================

class QualityIndicator extends StatelessWidget {
  final String label;
  final String quality;
  final double value; // 0.0 to 1.0
  final Color color;

  const QualityIndicator({
    super.key,
    required this.label,
    required this.quality,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Text(
                quality,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: FuturisticLinearLoadingIndicator(
            value: value.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// COMPARISON CARD WIDGET
// ============================================================

class ComparisonCard extends StatelessWidget {
  final String title;
  final String current;
  final String previous;
  final String? unit;
  final Color color;

  const ComparisonCard({
    super.key,
    required this.title,
    required this.current,
    required this.previous,
    this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentNum = double.tryParse(current) ?? 0;
    final previousNum = double.tryParse(previous) ?? 0;
    final change = previousNum != 0
        ? ((currentNum - previousNum) / previousNum * 100)
        : 0.0;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$current${unit ?? ''}',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Previous',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$previous${unit ?? ''}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (change != 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: change > 0
                        ? Colors.green.withValues(alpha: 0.15)
                        : Colors.red.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${change > 0 ? '+' : ''}${change.toStringAsFixed(1)}%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: change > 0 ? Colors.green : Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 🚀 FUTURISTIC CYBERPUNK CHARTS & TELEMETRY WIDGETS
// ============================================================

/// ────────────────────────────────────────────────────────────
/// 1. FUTURISTIC SPARKLINE TELEMETRY CHART (Interactive Scrubber)
/// ────────────────────────────────────────────────────────────
class FuturisticSparklineChart extends StatefulWidget {
  final List<PublicTimelinePoint> timeline;
  final Color primaryColor;
  final Color secondaryColor;
  final double height;

  const FuturisticSparklineChart({
    super.key,
    required this.timeline,
    this.primaryColor = const Color(0xFF00F0FF),
    this.secondaryColor = const Color(0xFF8A2BE2),
    this.height = 180,
  });

  @override
  State<FuturisticSparklineChart> createState() =>
      _FuturisticSparklineChartState();
}

class _FuturisticSparklineChartState extends State<FuturisticSparklineChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (widget.timeline.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'Awaiting telemetry data...',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final points = widget.timeline;
    final maxViews = points.map((p) => p.views).reduce(math.max);
    final activeIndex = _hoveredIndex ?? (points.length - 1);
    final activePoint = points[activeIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Interactive Scrub Readout Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${activePoint.views} views',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: widget.primaryColor,
                    letterSpacing: -0.5,
                  ),
                ),
                Text(
                  _formatDate(activePoint.date),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: widget.primaryColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.primaryColor.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.touch_app_outlined,
                    size: 12,
                    color: widget.primaryColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Touch to scrub',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: widget.primaryColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Interactive Canvas
        GestureDetector(
          onPanDown: (details) => _updateScrub(details.localPosition.dx),
          onPanUpdate: (details) => _updateScrub(details.localPosition.dx),
          onPanEnd: (_) => setState(() => _hoveredIndex = null),
          onPanCancel: () => setState(() => _hoveredIndex = null),
          child: Container(
            height: widget.height,
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F141C).withValues(alpha: 0.8)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: widget.primaryColor.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: CustomPaint(
                painter: _SparklinePainter(
                  points: points,
                  maxViews: maxViews,
                  primaryColor: widget.primaryColor,
                  secondaryColor: widget.secondaryColor,
                  selectedIndex: _hoveredIndex,
                  isDark: isDark,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _updateScrub(double localX) {
    if (widget.timeline.isEmpty) return;
    if (widget.timeline.length == 1) {
      if (_hoveredIndex != 0) setState(() => _hoveredIndex = 0);
      return;
    }
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final width = box.size.width;
    if (width <= 0) return;

    final step = width / (widget.timeline.length - 1);
    final index = (localX / step).round().clamp(0, widget.timeline.length - 1);
    if (index != _hoveredIndex) {
      setState(() => _hoveredIndex = index);
    }
  }

  String _formatDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}

class _SparklinePainter extends CustomPainter {
  final List<PublicTimelinePoint> points;
  final int maxViews;
  final Color primaryColor;
  final Color secondaryColor;
  final int? selectedIndex;
  final bool isDark;

  _SparklinePainter({
    required this.points,
    required this.maxViews,
    required this.primaryColor,
    required this.secondaryColor,
    required this.selectedIndex,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final effectiveMax = maxViews > 0 ? maxViews.toDouble() : 1.0;
    final count = points.length;
    final stepX = count > 1 ? size.width / (count - 1) : size.width;

    // Draw horizontal grid lines
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (int i = 1; i <= 3; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final path = Path();
    final fillPath = Path();
    final pointOffsets = <Offset>[];

    for (int i = 0; i < count; i++) {
      final x = i * stepX;
      final normalized = points[i].views / effectiveMax;
      final y = size.height - (normalized * (size.height * 0.75)) - 15;
      pointOffsets.add(Offset(x, y));
    }

    path.moveTo(pointOffsets.first.dx, pointOffsets.first.dy);
    fillPath.moveTo(pointOffsets.first.dx, size.height);
    fillPath.lineTo(pointOffsets.first.dx, pointOffsets.first.dy);

    for (int i = 0; i < pointOffsets.length - 1; i++) {
      final p0 = pointOffsets[i];
      final p1 = pointOffsets[i + 1];
      final controlX = (p0.dx + p1.dx) / 2;
      path.cubicTo(controlX, p0.dy, controlX, p1.dy, p1.dx, p1.dy);
      fillPath.cubicTo(controlX, p0.dy, controlX, p1.dy, p1.dx, p1.dy);
    }

    fillPath.lineTo(pointOffsets.last.dx, size.height);
    fillPath.close();

    // Fill Gradient under curve
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          primaryColor.withValues(alpha: 0.35),
          secondaryColor.withValues(alpha: 0.08),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    // Neon Glow Stroke
    final glowPaint = Paint()
      ..shader = LinearGradient(
        colors: [primaryColor, secondaryColor],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 4);
    canvas.drawPath(path, glowPaint);

    // Core Crisp Stroke (dark-contrast on light surfaces, crisp white on dark surfaces)
    final linePaint = Paint()
      ..color = isDark ? Colors.white : primaryColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);

    // Render Scrubber if active
    if (selectedIndex != null && selectedIndex! < pointOffsets.length) {
      final target = pointOffsets[selectedIndex!];

      // Vertical guide line
      final scrubLinePaint = Paint()
        ..color = primaryColor.withValues(alpha: 0.6)
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(target.dx, 0),
        Offset(target.dx, size.height),
        scrubLinePaint,
      );

      // Outer glow pulse circle
      final pulsePaint = Paint()
        ..color = primaryColor.withValues(alpha: 0.4)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(target, 12, pulsePaint);

      // Core anchor dot
      final dotPaint = Paint()..color = isDark ? Colors.white : primaryColor;
      canvas.drawCircle(target, 5, dotPaint);

      final ringPaint = Paint()
        ..color = isDark ? primaryColor : Colors.white
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(target, 5, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.maxViews != maxViews ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.isDark != isDark ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor ||
      oldDelegate.points.length != points.length ||
      !listEquals(oldDelegate.points, points);
}

/// ────────────────────────────────────────────────────────────
/// 2. FUTURISTIC RETENTION WATERFALL CHART (Video Drop-off Curve)
/// ────────────────────────────────────────────────────────────
class FuturisticRetentionWaterfallChart extends StatelessWidget {
  final double completionRate;
  final int totalViews;
  final double height;

  const FuturisticRetentionWaterfallChart({
    super.key,
    required this.completionRate,
    required this.totalViews,
    this.height = 190,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Synthesize retention curve points based on completion rate
    // 0s: 100%, 3s hook: (70 - 95%), 50%: (40 - 75%), 100%: completionRate
    final hookRetention = math.min(100.0, completionRate + 25.0);
    final midRetention = math.min(100.0, completionRate + 12.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F141C) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF00E676).withValues(alpha: 0.25),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00E676).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.waterfall_chart,
                        size: 18,
                        color: Color(0xFF00E676),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Audience Retention Waterfall',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: completionRate >= 60
                      ? Colors.green.withValues(alpha: 0.15)
                      : Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${completionRate.toStringAsFixed(1)}% Completed',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: completionRate >= 60 ? Colors.green : Colors.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Retention Graph Canvas
          SizedBox(
            height: height - 80,
            width: double.infinity,
            child: CustomPaint(
              painter: _RetentionWaterfallPainter(
                hookRetention: hookRetention,
                midRetention: midRetention,
                finalRetention: completionRate,
                isDark: isDark,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Axis Labels
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '0s (Start)',
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
              ),
              Text(
                '3s (Hook)',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF00E676),
                ),
              ),
              Text(
                '50% Watch',
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
              ),
              Text(
                '100% Finish',
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RetentionWaterfallPainter extends CustomPainter {
  final double hookRetention;
  final double midRetention;
  final double finalRetention;
  final bool isDark;

  _RetentionWaterfallPainter({
    required this.hookRetention,
    required this.midRetention,
    required this.finalRetention,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      Offset(0, size.height * 0.05), // 100%
      Offset(size.width * 0.25, size.height * (1.0 - (hookRetention / 100.0))),
      Offset(size.width * 0.60, size.height * (1.0 - (midRetention / 100.0))),
      Offset(size.width, size.height * (1.0 - (finalRetention / 100.0))),
    ];

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    final fillPath = Path()
      ..moveTo(points.first.dx, size.height)
      ..lineTo(points.first.dx, points.first.dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      fillPath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    // Fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF00E676).withValues(alpha: 0.3),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    // Stroke
    final strokePaint = Paint()
      ..color = const Color(0xFF00E676)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, strokePaint);

    // Hook Highlight Marker at 3s
    final hookPoint = points[1];
    final markerPaint = Paint()..color = Colors.white;
    canvas.drawCircle(hookPoint, 5, markerPaint);
    final ringPaint = Paint()
      ..color = const Color(0xFF00E676)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(hookPoint, 5, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _RetentionWaterfallPainter oldDelegate) =>
      oldDelegate.hookRetention != hookRetention ||
      oldDelegate.midRetention != midRetention ||
      oldDelegate.finalRetention != finalRetention ||
      oldDelegate.isDark != isDark;
}

/// ────────────────────────────────────────────────────────────
/// 3. VIRALITY HOLOGRAM GAUGE (Circular Velocity & Virality)
/// ────────────────────────────────────────────────────────────
class ViralityHologramGauge extends StatelessWidget {
  final double viralityScore;
  final ViralityTier tier;
  final double velocityPerHour;
  final double size;

  const ViralityHologramGauge({
    super.key,
    required this.viralityScore,
    required this.tier,
    required this.velocityPerHour,
    this.size = 190,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tierColor = _hexToColor(tier.hexColor);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _GaugeArcPainter(
              score: viralityScore,
              accentColor: tierColor,
              isDark: isDark,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tier.emoji, style: const TextStyle(fontSize: 28)),
              const SizedBox(height: 2),
              Text(
                viralityScore.toStringAsFixed(1),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : Colors.black87,
                  letterSpacing: -1,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tierColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  tier.label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: tierColor,
                    fontSize: 9,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${velocityPerHour.toStringAsFixed(1)} views/hr',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Color _hexToColor(String hex) {
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.tryParse(buffer.toString(), radix: 16) ?? 0xFF6366F1);
  }
}

class _GaugeArcPainter extends CustomPainter {
  final double score;
  final Color accentColor;
  final bool isDark;

  _GaugeArcPainter({
    required this.score,
    required this.accentColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 14;

    const startAngle = 135 * (math.pi / 180);
    const totalSweep = 270 * (math.pi / 180);
    final progressSweep = totalSweep * (score / 100.0).clamp(0.0, 1.0);

    // Track
    final trackPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      totalSweep,
      false,
      trackPaint,
    );

    // Progress Arc with Gradient
    final progressPaint = Paint()
      ..shader = SweepGradient(
        startAngle: startAngle,
        endAngle: startAngle + totalSweep,
        colors: [accentColor.withValues(alpha: 0.5), accentColor],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      progressSweep,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugeArcPainter oldDelegate) =>
      oldDelegate.score != score ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.isDark != isDark;
}

/// ────────────────────────────────────────────────────────────
/// 4. NOVA AI INSIGHT CARD (Real-time Synthesis & Action Advice)
/// ────────────────────────────────────────────────────────────
class NovaAiInsightCard extends StatelessWidget {
  final NovaAiPostInsight insight;
  final VoidCallback? onExecuteAction;

  const NovaAiInsightCard({
    super.key,
    required this.insight,
    this.onExecuteAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final hookColor = insight.hookRetentionScore >= 75
        ? const Color(0xFF00E676)
        : insight.hookRetentionScore >= 50
        ? const Color(0xFFFFB300)
        : const Color(0xFFFF5252);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF673AB7).withValues(alpha: isDark ? 0.25 : 0.12),
            const Color(0xFF00BCD4).withValues(alpha: isDark ? 0.15 : 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF8A2BE2).withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF673AB7).withValues(alpha: 0.15),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Nova AI Header Banner
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8A2BE2).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Color(0xFF00F0FF),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'NOVA AI POST AUDIT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                          color: const Color(0xFF00F0FF),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hookColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: hookColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt, color: hookColor, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      'Hook ${insight.hookRetentionScore.toStringAsFixed(0)}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: hookColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Virality Diagnosis
          Text(
            insight.viralityDiagnosis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.95)
                  : Colors.black87,
            ),
          ),
          const SizedBox(height: 14),

          // Key Strength & Drop-Off
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (isDark ? Colors.black : Colors.white).withValues(
                alpha: 0.35,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      color: Color(0xFF00E676),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        insight.keyStrength,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Color(0xFFFFB300),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        insight.dropOffPointDescription,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Actionable Vectors
          Text(
            'Recommended Next Steps:',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          ...insight.actionableRecommendations.map(
            (rec) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '✦ ',
                    style: TextStyle(color: Color(0xFF00F0FF), fontSize: 13),
                  ),
                  Expanded(
                    child: Text(
                      rec,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.3,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Suggested Action CTA
          InkWell(
            onTap: onExecuteAction,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF8A2BE2), Color(0xFF00BCD4)],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.flash_on, color: Colors.white, size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      insight.suggestedNextAction,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
