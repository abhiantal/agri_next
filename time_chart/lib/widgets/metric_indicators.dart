// message_bubbles/task_metric_indicators.dart
import 'package:time_chart/widgets/bar_progress_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'package:time_chart/widgets/circular_progress_indicator.dart';

// ============================================================
// ENUMS
// ============================================================

/// Represents the different states a task can be in.
enum TaskStatus {
  pending,
  inProgress,
  completed,
  missed,
  cancelled,
  postponed,
  skipped,
  upcoming,
  failed,
  hold,
  unknown,
}

/// Dedicated enum for post/share states
enum PostShareState { livePost, snapshotPost, liveShared, snapshotShared }

/// Represents different measurable or descriptive attributes of a task
enum TaskMetricType {
  status,
  priority,
  rating,
  efficiency,
  progress,
  posted,
  shared,
  mediaCount,
  feedbackCount,
  startingTime,
  endingTime,
  completionTime,
  timeOnComplete,
  overdue,
  category,
  subCategory,
}

// ============================================================
// SHARED STATE SYSTEM
// ============================================================

/// Configuration for dull/active states
class _MetricStateConfig {
  final Color activeLightColor;
  final Color activeDarkColor;
  final Color dullLightColor;
  final Color dullDarkColor;
  final IconData activeIcon;
  final IconData dullIcon;
  final bool hasLoopAnimation;

  const _MetricStateConfig({
    required this.activeLightColor,
    required this.activeDarkColor,
    required this.dullLightColor,
    required this.dullDarkColor,
    required this.activeIcon,
    IconData? dullIcon,
    this.hasLoopAnimation = false,
  }) : dullIcon = dullIcon ?? activeIcon;

  Color getActiveColor(bool isDark) =>
      isDark ? activeDarkColor : activeLightColor;
  Color getDullColor(bool isDark) => isDark ? dullDarkColor : dullLightColor;
}

/// Base wrapper for all metrics implementing dull/active states
class _MetricStateWrapper extends StatefulWidget {
  final bool isActive;
  final _MetricStateConfig config;
  final double size;
  final Widget child;
  final bool animate;
  final String activeLabel;
  final String dullLabel;

  const _MetricStateWrapper({
    required this.isActive,
    required this.config,
    required this.size,
    required this.child,
    this.animate = true,
    required this.activeLabel,
    required this.dullLabel,
  });

  @override
  State<_MetricStateWrapper> createState() => _MetricStateWrapperState();
}

class _MetricStateWrapperState extends State<_MetricStateWrapper>
    with SingleTickerProviderStateMixin {
  late AnimationController _transitionController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;
  final GlobalKey<TooltipState> _tooltipKey = GlobalKey<TooltipState>();

  @override
  void initState() {
    super.initState();
    _transitionController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _transitionController, curve: Curves.elasticOut),
    );

    _opacityAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _transitionController, curve: Curves.easeOut),
    );

    if (widget.isActive && widget.animate) {
      _transitionController.forward();
    } else if (!widget.isActive) {
      _transitionController.value = 0.0;
    } else {
      _transitionController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(_MetricStateWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive && widget.animate) {
        HapticFeedback.selectionClick();
        _transitionController.forward(from: 0.0);
      } else {
        _transitionController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _transitionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Widget child = widget.child;

    if (widget.animate) {
      child = AnimatedBuilder(
        animation: _transitionController,
        builder: (context, child) {
          return Opacity(
            opacity: widget.isActive ? _opacityAnimation.value : 0.6,
            child: Transform.scale(
              scale: widget.isActive ? _scaleAnimation.value : 1.0,
              child: child,
            ),
          );
        },
        child: child,
      );
    } else if (!widget.isActive) {
      child = Opacity(opacity: 0.6, child: child);
    }

    return Tooltip(
      key: _tooltipKey,
      message: widget.isActive ? widget.activeLabel : widget.dullLabel,
      triggerMode: TooltipTriggerMode.manual,
      preferBelow: true,
      verticalOffset: widget.size / 2 + 4,
      textStyle: theme.textTheme.labelSmall?.copyWith(
        color: isDark ? Colors.white : Colors.black87,
        fontWeight: FontWeight.w600,
        fontSize: 10,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color:
              (widget.isActive
                      ? widget.config.getActiveColor(isDark)
                      : Colors.grey)
                  .withValues(alpha: 0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _tooltipKey.currentState?.ensureTooltipVisible();
        },
        behavior: HitTestBehavior.opaque,
        child: child,
      ),
    );
  }
}

/// Helper for consistent "live" ripple animation
class _LiveRippleEffect extends StatefulWidget {
  final Widget child;
  final Color color;
  final double size;

  const _LiveRippleEffect({
    required this.child,
    required this.color,
    required this.size,
  });

  @override
  State<_LiveRippleEffect> createState() => _LiveRippleEffectState();
}

class _LiveRippleEffectState extends State<_LiveRippleEffect>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnims = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnims && _controller.isAnimating) {
      _controller.stop();
    } else if (!disableAnims && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final opacity = 1.0 - _controller.value;
            final scale = 1.0 + (_controller.value * 0.5);
            return Transform.scale(
              scale: scale,
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: opacity * 0.6),
                    width: 2,
                  ),
                ),
              ),
            );
          },
        ),
        widget.child,
      ],
    );
  }
}

/// Pulse animation helper
class _PulseAnimation extends StatefulWidget {
  final Widget child;
  const _PulseAnimation({required this.child});

  @override
  State<_PulseAnimation> createState() => _PulseAnimationState();
}

class _PulseAnimationState extends State<_PulseAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _animation = Tween<double>(
      begin: 1.0,
      end: 1.5,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnims = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnims && _controller.isAnimating) {
      _controller.stop();
    } else if (!disableAnims && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(scale: _animation, child: widget.child);
  }
}

// ============================================================
// MAIN WIDGET
// ============================================================

class TaskMetricIndicator extends StatefulWidget {
  final TaskMetricType type;
  final dynamic value;
  final Map<String, dynamic>? additionalData;
  final double size;
  final bool showLabel;
  final String? customLabel;
  final VoidCallback? onTap;
  final bool animate;
  final bool adaptToTheme;
  final Color? customColor;
  final String? recordId;

  const TaskMetricIndicator({
    super.key,
    required this.type,
    this.value,
    this.additionalData,
    this.size = 32,
    this.showLabel = false,
    this.customLabel,
    this.onTap,
    this.animate = true,
    this.adaptToTheme = true,
    this.customColor,
    this.recordId,
  });

  @override
  State<TaskMetricIndicator> createState() => _TaskMetricIndicatorState();
}

class _TaskMetricIndicatorState extends State<TaskMetricIndicator> {
  PostShareState? _parsePostShareState(dynamic value) {
    if (value is PostShareState) return value;

    if (value is Map) {
      final isLive = value['live'] == true;

      if (widget.type == TaskMetricType.posted) {
        if (value['posted'] == false) return null;
        return isLive ? PostShareState.livePost : PostShareState.snapshotPost;
      } else {
        if (value['shared'] == false) return null;
        return isLive
            ? PostShareState.liveShared
            : PostShareState.snapshotShared;
      }
    }

    if (value is bool) {
      if (!value) return null;
      return widget.type == TaskMetricType.posted
          ? PostShareState.snapshotPost
          : PostShareState.snapshotShared;
    }

    return null;
  }

  TaskStatus _parseTaskStatus(dynamic value) {
    if (value is TaskStatus) return value;
    if (value is String) {
      final normalized = value.toLowerCase().replaceAll(
        RegExp(r'[\s_\-]+'),
        '',
      );

      switch (normalized) {
        case 'pending':
          return TaskStatus.pending;
        case 'inprogress':
        case 'progress':
          return TaskStatus.inProgress;
        case 'completed':
        case 'complete':
          return TaskStatus.completed;
        case 'missed':
          return TaskStatus.missed;
        case 'cancelled':
        case 'canceled':
          return TaskStatus.cancelled;
        case 'postponed':
          return TaskStatus.postponed;
        case 'onhold':
        case 'hold':
          return TaskStatus.hold;
        case 'skipped':
          return TaskStatus.skipped;
        case 'upcoming':
          return TaskStatus.upcoming;
        case 'failed':
          return TaskStatus.failed;
        case 'overdue':
          return TaskStatus.missed;
        default:
          return TaskStatus.unknown;
      }
    }
    return TaskStatus.unknown;
  }

  @override
  Widget build(BuildContext context) {
    return _buildIndicator(context);
  }

  Widget _buildIndicator(BuildContext context) {
    switch (widget.type) {
      case TaskMetricType.status:
        return _StatusMetric(
          status: _parseTaskStatus(widget.value),
          size: widget.size,
          customColor: widget.customColor,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.posted:
        return _PostedMetric(
          state: _parsePostShareState(widget.value),
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.shared:
        final state = _parsePostShareState(widget.value);
        final count = widget.value is Map ? (widget.value['count'] ?? 0) : 0;
        return _SharedMetric(
          state: state,
          count: count,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.subCategory:
        return _SubCategoryMetric(
          label: widget.value?.toString(),
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.priority:
        return _PriorityMetric(
          priority: widget.value?.toString(),
          size: widget.size,
          customColor: widget.customColor,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.rating:
        return _RatingMetric(
          rating: widget.value is num ? widget.value.toDouble() : 0.0,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.efficiency:
        return _EfficiencyMetric(
          efficiency: widget.value is num ? widget.value.toDouble() : 0.0,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.progress:
        return _ProgressMetric(
          progress: widget.value is num ? widget.value.toInt() : 0,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.mediaCount:
        return _MediaCountMetric(
          count: widget.value is int ? widget.value : 0,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.feedbackCount:
        return _FeedbackCountMetric(
          count: widget.value is int ? widget.value : 0,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.startingTime:
      case TaskMetricType.endingTime:
      case TaskMetricType.completionTime:
        return _TimeMetric(
          time: widget.value is DateTime ? widget.value : null,
          type: widget.type,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.timeOnComplete:
        return _TimeOnCompleteMetric(
          duration: widget.value is Duration ? widget.value : null,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.overdue:
        return _OverdueMetric(
          isOverdue: widget.value == true,
          size: widget.size,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );

      case TaskMetricType.category:
        return _CategoryMetric(
          category: widget.value?.toString() ?? '',
          size: widget.size,
          customColor: widget.customColor,
          adaptToTheme: widget.adaptToTheme,
          animate: widget.animate,
        );
    }
  }
}

// ============================================================
// INDIVIDUAL METRICS
// ============================================================

class _StatusMetric extends StatelessWidget {
  final TaskStatus status;
  final double size;
  final Color? customColor;
  final bool adaptToTheme;
  final bool animate;

  const _StatusMetric({
    required this.status,
    required this.size,
    this.customColor,
    this.adaptToTheme = true,
    this.animate = true,
  });

  (Color light, Color dark, IconData icon, IconData dullIcon) _getStatusConfig(
    ThemeData theme,
  ) {
    switch (status) {
      case TaskStatus.completed:
        return (
          theme.colorScheme.primary,
          theme.colorScheme.primary.withValues(alpha: 0.9),
          Icons.check_circle,
          Icons.check_circle_outline,
        );
      case TaskStatus.inProgress:
        return (
          theme.colorScheme.secondary,
          theme.colorScheme.secondary.withValues(alpha: 0.9),
          Icons.play_circle_filled,
          Icons.play_circle_outline,
        );
      case TaskStatus.pending:
        return (
          Colors.grey.shade600,
          Colors.grey.shade400,
          Icons.pending,
          Icons.pending_outlined,
        );
      case TaskStatus.postponed:
      case TaskStatus.hold:
        return (
          Colors.orange,
          Colors.orange.shade300,
          Icons.schedule_send,
          Icons.schedule_outlined,
        );
      case TaskStatus.upcoming:
        return (
          Colors.lightBlue,
          Colors.lightBlue.shade300,
          Icons.hourglass_top,
          Icons.hourglass_empty,
        );
      case TaskStatus.missed:
        return (
          theme.colorScheme.error,
          theme.colorScheme.error.withValues(alpha: 0.9),
          Icons.event_busy,
          Icons.event_busy_outlined,
        );
      case TaskStatus.failed:
        return (
          Colors.red.shade900,
          Colors.red.shade400,
          Icons.error,
          Icons.error_outline,
        );
      case TaskStatus.cancelled:
        return (
          Colors.blueGrey,
          Colors.blueGrey.shade300,
          Icons.cancel,
          Icons.cancel_outlined,
        );
      case TaskStatus.skipped:
        return (
          Colors.brown.shade500,
          Colors.brown.shade300,
          Icons.skip_next_rounded,
          Icons.skip_next_outlined,
        );
      case TaskStatus.unknown:
        return (
          Colors.grey,
          Colors.grey.shade400,
          Icons.help_outline,
          Icons.help_outline,
        );
    }
  }

  String _getStatusLabel() {
    String name = status.name;
    name = name.replaceAllMapped(
      RegExp(r'([A-Z])'),
      (match) => ' ${match.group(1)}',
    );
    return name[0].toUpperCase() + name.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive =
        status != TaskStatus.unknown && status != TaskStatus.pending;

    final config = _getStatusConfig(theme);
    final activeColor = customColor ?? (isDark ? config.$2 : config.$1);
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: isActive
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [activeColor, activeColor.withValues(alpha: 0.7)],
              )
            : null,
        color: isActive ? null : dullColor.withValues(alpha: 0.3),
        shape: BoxShape.circle,
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        isActive ? config.$3 : config.$4,
        color: isActive ? Colors.white : dullColor,
        size: size * 0.6,
      ),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: config.$1,
        activeDarkColor: config.$2,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: config.$3,
        dullIcon: config.$4,
      ),
      size: size,
      animate: animate,
      activeLabel: _getStatusLabel(),
      dullLabel: 'Pending',
      child: indicator,
    );
  }
}

class _PostedMetric extends StatelessWidget {
  final PostShareState? state;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _PostedMetric({
    required this.state,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  _MetricStateConfig _getConfig(ThemeData theme) {
    final isLive = state == PostShareState.livePost;
    return _MetricStateConfig(
      activeLightColor: isLive
          ? theme.colorScheme.primary
          : theme.colorScheme.tertiary,
      activeDarkColor: isLive
          ? theme.colorScheme.primary.withValues(alpha: 0.9)
          : theme.colorScheme.tertiary.withValues(alpha: 0.9),
      dullLightColor: Colors.grey.shade500,
      dullDarkColor: Colors.grey.shade400,
      activeIcon: isLive ? Icons.cell_tower : Icons.public,
      dullIcon: Icons.public,
      hasLoopAnimation: isLive,
    );
  }

  String _getActiveLabel() {
    switch (state) {
      case PostShareState.livePost:
        return 'Live • Broadcasting';
      case PostShareState.snapshotPost:
        return 'Posted';
      default:
        return 'Not Posted';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = state != null;
    final config = _getConfig(theme);

    Widget indicator = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: isActive
            ? LinearGradient(
                colors: [
                  config.getActiveColor(isDark),
                  config.getActiveColor(isDark).withValues(alpha: 0.7),
                ],
              )
            : null,
        color: isActive
            ? null
            : config.getDullColor(isDark).withValues(alpha: 0.3),
        shape: BoxShape.circle,
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: config.getActiveColor(isDark).withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        isActive ? config.activeIcon : config.dullIcon,
        color: isActive ? Colors.white : config.getDullColor(isDark),
        size: size * 0.6,
      ),
    );

    if (state == PostShareState.livePost) {
      indicator = _LiveRippleEffect(
        color: config.getActiveColor(isDark),
        size: size,
        child: indicator,
      );
    }

    return _MetricStateWrapper(
      isActive: isActive,
      config: config,
      size: size,
      animate: animate,
      activeLabel: _getActiveLabel(),
      dullLabel: 'Not Posted',
      child: indicator,
    );
  }
}

class _SharedMetric extends StatelessWidget {
  final PostShareState? state;
  final int count;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _SharedMetric({
    required this.state,
    this.count = 0,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  _MetricStateConfig _getConfig(ThemeData theme) {
    final isLive = state == PostShareState.liveShared;
    final isSnapshot = state == PostShareState.snapshotShared;
    return _MetricStateConfig(
      activeLightColor: isSnapshot
          ? theme.colorScheme.secondary.withValues(alpha: 0.7)
          : theme.colorScheme.secondary,
      activeDarkColor: isSnapshot
          ? theme.colorScheme.secondary.withValues(alpha: 0.6)
          : theme.colorScheme.secondary.withValues(alpha: 0.9),
      dullLightColor: Colors.grey.shade500,
      dullDarkColor: Colors.grey.shade400,
      activeIcon: isLive ? Icons.share_location : Icons.share,
      dullIcon: Icons.share,
      hasLoopAnimation: isLive,
    );
  }

  String _getActiveLabel() {
    final countStr = count > 0 ? ' ($count)' : '';
    switch (state) {
      case PostShareState.liveShared:
        return 'Live • Sharing$countStr';
      case PostShareState.snapshotShared:
        return 'Shared$countStr';
      default:
        return 'Not Shared';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = state != null;
    final config = _getConfig(theme);

    Widget indicator = Container(
      height: size,
      padding: count > 0 && isActive
          ? EdgeInsets.symmetric(horizontal: size * 0.3)
          : null,
      width: count > 0 && isActive ? null : size,
      decoration: BoxDecoration(
        gradient: isActive
            ? LinearGradient(
                colors: [
                  config.getActiveColor(isDark),
                  config.getActiveColor(isDark).withValues(alpha: 0.7),
                ],
              )
            : null,
        color: isActive
            ? null
            : config.getDullColor(isDark).withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(size / 2),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: config.getActiveColor(isDark).withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isActive ? config.activeIcon : config.dullIcon,
            color: isActive ? Colors.white : config.getDullColor(isDark),
            size: size * 0.6,
          ),
          if (count > 0 && isActive) ...[
            SizedBox(width: size * 0.15),
            Text(
              '$count',
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );

    if (state == PostShareState.liveShared) {
      indicator = _LiveRippleEffect(
        color: config.getActiveColor(isDark),
        size: size * 1.5,
        child: indicator,
      );
    }

    return _MetricStateWrapper(
      isActive: isActive,
      config: config,
      size: size,
      animate: animate,
      activeLabel: _getActiveLabel(),
      dullLabel: 'Not Shared',
      child: indicator,
    );
  }
}

class _SubCategoryMetric extends StatelessWidget {
  final String? label;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _SubCategoryMetric({
    this.label,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  _MetricStateConfig _getConfig(ThemeData theme) {
    return _MetricStateConfig(
      activeLightColor: theme.colorScheme.secondary,
      activeDarkColor: theme.colorScheme.secondaryContainer,
      dullLightColor: Colors.grey.shade500,
      dullDarkColor: Colors.grey.shade400,
      activeIcon: Icons.label,
      dullIcon: Icons.label_outline,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = label != null && label!.isNotEmpty;
    final config = _getConfig(theme);

    final indicator = Container(
      height: size,
      padding: isActive
          ? EdgeInsets.symmetric(horizontal: size * 0.4, vertical: size * 0.2)
          : null,
      width: isActive ? null : size,
      decoration: BoxDecoration(
        color: isActive
            ? config.getActiveColor(isDark)
            : config.getDullColor(isDark).withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(size / 2),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: config.getActiveColor(isDark).withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: isActive
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(config.activeIcon, color: Colors.white, size: size * 0.5),
                SizedBox(width: size * 0.15),
                Text(
                  label!,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            )
          : Icon(
              config.dullIcon,
              color: config.getDullColor(isDark),
              size: size * 0.6,
            ),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: config,
      size: size,
      animate: animate,
      activeLabel: label ?? 'No Sub-category',
      dullLabel: 'No Sub-category',
      child: indicator,
    );
  }
}

class _PriorityMetric extends StatelessWidget {
  final String? priority;
  final double size;
  final Color? customColor;
  final bool adaptToTheme;
  final bool animate;

  const _PriorityMetric({
    this.priority,
    required this.size,
    this.customColor,
    this.adaptToTheme = true,
    this.animate = true,
  });

  (Color light, Color dark, IconData icon, IconData dullIcon) _getConfig(
    ThemeData theme,
  ) {
    switch (priority?.toLowerCase()) {
      case 'urgent':
      case 'critical':
        return (
          theme.colorScheme.error,
          theme.colorScheme.error.withValues(alpha: 0.9),
          Icons.priority_high,
          Icons.priority_high_outlined,
        );
      case 'high':
        return (
          Colors.deepOrange,
          Colors.deepOrange.shade300,
          Icons.keyboard_double_arrow_up,
          Icons.keyboard_double_arrow_up_outlined,
        );
      case 'medium':
        return (
          Colors.orange,
          Colors.orange.shade300,
          Icons.remove,
          Icons.remove_outlined,
        );
      case 'low':
        return (
          Colors.green,
          Colors.green.shade300,
          Icons.keyboard_arrow_down,
          Icons.keyboard_arrow_down_outlined,
        );
      default:
        return (
          Colors.grey,
          Colors.grey.shade400,
          Icons.remove,
          Icons.remove_outlined,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = priority != null && priority!.isNotEmpty;
    final config = _getConfig(theme);
    final activeColor = customColor ?? (isDark ? config.$2 : config.$1);
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: isActive
            ? RadialGradient(
                colors: [activeColor, activeColor.withValues(alpha: 0.6)],
              )
            : null,
        color: isActive ? null : dullColor.withValues(alpha: 0.3),
        shape: BoxShape.circle,
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        isActive ? config.$3 : config.$4,
        color: isActive ? Colors.white : dullColor,
        size: size * 0.65,
      ),
    );

    final isUrgentOrCritical =
        priority?.toLowerCase() == 'urgent' ||
        priority?.toLowerCase() == 'critical';
    Widget finalIndicator = indicator;
    if (isUrgentOrCritical) {
      finalIndicator = _LiveRippleEffect(
        color: activeColor,
        size: size * 1.5,
        child: indicator,
      );
    }

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: config.$1,
        activeDarkColor: config.$2,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: config.$3,
        dullIcon: config.$4,
      ),
      size: size,
      animate: animate,
      activeLabel: '${priority ?? 'No'} Priority',
      dullLabel: 'No Priority',
      child: finalIndicator,
    );
  }
}

class _RatingMetric extends StatelessWidget {
  final double rating;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _RatingMetric({
    required this.rating,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = rating > 0;
    final fullStars = rating.floor();
    final hasHalfStar = (rating - fullStars) >= 0.5;

    final activeColor = adaptToTheme
        ? theme.colorScheme.tertiary
        : Colors.amber;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = SizedBox(
      height: size,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (index) {
          Widget star;
          if (index < fullStars) {
            star = Icon(Icons.star, color: activeColor, size: size * 0.9);
          } else if (index == fullStars && hasHalfStar) {
            star = Icon(Icons.star_half, color: activeColor, size: size * 0.9);
          } else {
            star = Icon(
              Icons.star_border,
              color: isActive
                  ? activeColor.withValues(alpha: 0.3)
                  : dullColor.withValues(alpha: 0.2),
              size: size * 0.9,
            );
          }
          if (animate) {
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 300 + (index * 100)),
              curve: Curves.elasticOut,
              builder: (context, value, child) {
                return Transform.scale(scale: value, child: child);
              },
              child: star,
            );
          }
          return star;
        }),
      ),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: activeColor,
        activeDarkColor: activeColor,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.star,
        dullIcon: Icons.star_border,
      ),
      size: size,
      animate: animate,
      activeLabel: 'Rating: ${rating.toStringAsFixed(1)}',
      dullLabel: 'No Rating',
      child: indicator,
    );
  }
}

class _EfficiencyMetric extends StatelessWidget {
  final double efficiency;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _EfficiencyMetric({
    required this.efficiency,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  (Color light, Color dark) _getColor(ThemeData theme) {
    if (!adaptToTheme) {
      if (efficiency >= 1.5) return (Colors.green, Colors.green.shade300);
      if (efficiency >= 1.0) {
        return (Colors.lightGreen, Colors.lightGreen.shade300);
      }
      if (efficiency >= 0.7) return (Colors.orange, Colors.orange.shade300);
      return (Colors.red, Colors.red.shade300);
    }

    if (efficiency >= 1.5) {
      return (
        theme.colorScheme.primary,
        theme.colorScheme.primary.withValues(alpha: 0.9),
      );
    }
    if (efficiency >= 1.0) {
      return (
        theme.colorScheme.secondary,
        theme.colorScheme.secondary.withValues(alpha: 0.9),
      );
    }
    if (efficiency >= 0.7) return (Colors.orange, Colors.orange.shade300);
    return (
      theme.colorScheme.error,
      theme.colorScheme.error.withValues(alpha: 0.9),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = efficiency > 0;
    final colorPair = _getColor(theme);
    final activeColor = isDark ? colorPair.$2 : colorPair.$1;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    Widget indicator;

    if (animate) {
      indicator = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: efficiency),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOut,
        builder: (context, value, child) {
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: isActive
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [activeColor, activeColor.withValues(alpha: 0.7)],
                    )
                  : null,
              color: isActive ? null : dullColor.withValues(alpha: 0.3),
              shape: BoxShape.circle,
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: activeColor.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: isActive
                  ? Text(
                      '${(value * 100).toInt()}',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: size * 0.4,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : Icon(
                      Icons.speed_outlined,
                      color: dullColor,
                      size: size * 0.6,
                    ),
            ),
          );
        },
      );
    } else {
      indicator = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: isActive
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [activeColor, activeColor.withValues(alpha: 0.7)],
                )
              : null,
          color: isActive ? null : dullColor.withValues(alpha: 0.3),
          shape: BoxShape.circle,
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: isActive
              ? Text(
                  '${(efficiency * 100).toInt()}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.bold,
                  ),
                )
              : Icon(Icons.speed_outlined, color: dullColor, size: size * 0.6),
        ),
      );
    }

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: colorPair.$1,
        activeDarkColor: colorPair.$2,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.speed,
        dullIcon: Icons.speed_outlined,
      ),
      size: size,
      animate: animate,
      activeLabel: '${(efficiency * 100).toInt()}% Efficiency',
      dullLabel: 'No Efficiency Data',
      child: indicator,
    );
  }
}

class _ProgressMetric extends StatelessWidget {
  final int progress;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _ProgressMetric({
    required this.progress,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = progress > 0;

    final gradientColors = adaptToTheme
        ? [
            theme.colorScheme.primary,
            theme.colorScheme.secondary,
            theme.colorScheme.primary,
          ]
        : const [Colors.blue, Colors.purple, Colors.blue];

    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final backgroundColor = isActive
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.8)
        : dullColor.withValues(alpha: 0.3);

    final indicator = AdvancedProgressIndicator(
      progress: progress / 100.0,
      size: size * 1.2,
      strokeWidth: size * 0.12,
      shape: ProgressShape.circular,
      backgroundColor: backgroundColor,
      gradientColors: isActive ? gradientColors : null,
      foregroundColor: isActive ? null : dullColor,
      animated: animate,
      showGlow: false,
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: gradientColors.first,
        activeDarkColor: gradientColors.first,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.donut_large,
        dullIcon: Icons.donut_large_outlined,
      ),
      size: size,
      animate: animate,
      activeLabel: '$progress% Complete',
      dullLabel: 'Not Started',
      child: indicator,
    );
  }
}

class _MediaCountMetric extends StatelessWidget {
  final int count;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _MediaCountMetric({
    required this.count,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = count > 0;

    final activeColor = adaptToTheme
        ? theme.colorScheme.tertiary
        : Colors.purple;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = Container(
      height: size,
      padding: EdgeInsets.symmetric(horizontal: size * 0.3),
      decoration: BoxDecoration(
        color: isActive ? activeColor : dullColor.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(size / 2),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isActive ? Icons.photo_library : Icons.photo_library_outlined,
            color: isActive ? Colors.white : dullColor,
            size: size * 0.6,
          ),
          SizedBox(width: size * 0.15),
          Text(
            '$count',
            style: TextStyle(
              color: isActive ? Colors.white : dullColor,
              fontSize: size * 0.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: activeColor,
        activeDarkColor: activeColor,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.photo_library,
        dullIcon: Icons.photo_library_outlined,
      ),
      size: size,
      animate: animate,
      activeLabel: '$count Media',
      dullLabel: 'No Media',
      child: indicator,
    );
  }
}

class _FeedbackCountMetric extends StatelessWidget {
  final int count;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _FeedbackCountMetric({
    required this.count,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = count > 0;

    final activeColor = Colors.cyan;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = Container(
      height: size,
      padding: EdgeInsets.symmetric(horizontal: size * 0.3),
      decoration: BoxDecoration(
        color: isActive ? activeColor : dullColor.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(size / 2),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: Colors.cyan.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isActive ? Icons.comment : Icons.comment_outlined,
            color: isActive ? Colors.white : dullColor,
            size: size * 0.6,
          ),
          SizedBox(width: size * 0.15),
          Text(
            '$count',
            style: TextStyle(
              color: isActive ? Colors.white : dullColor,
              fontSize: size * 0.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: activeColor,
        activeDarkColor: activeColor,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.comment,
        dullIcon: Icons.comment_outlined,
      ),
      size: size,
      animate: animate,
      activeLabel: '$count Feedback',
      dullLabel: 'No Feedback',
      child: indicator,
    );
  }
}

class _TimeMetric extends StatelessWidget {
  final DateTime? time;
  final TaskMetricType type;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _TimeMetric({
    this.time,
    required this.type,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  (IconData active, IconData dull) _getIcon() {
    switch (type) {
      case TaskMetricType.startingTime:
        return (Icons.play_arrow, Icons.play_arrow_outlined);
      case TaskMetricType.endingTime:
        return (Icons.stop, Icons.stop_outlined);
      case TaskMetricType.completionTime:
        return (Icons.check_circle_outline, Icons.check_circle_outline);
      default:
        return (Icons.schedule, Icons.schedule_outlined);
    }
  }

  (Color light, Color dark) _getColor(ThemeData theme) {
    switch (type) {
      case TaskMetricType.startingTime:
        return (Colors.green, Colors.green.shade300);
      case TaskMetricType.endingTime:
        return (Colors.orange, Colors.orange.shade300);
      case TaskMetricType.completionTime:
        return (
          theme.colorScheme.primary,
          theme.colorScheme.primary.withValues(alpha: 0.9),
        );
      default:
        return (Colors.grey, Colors.grey.shade400);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = time != null;

    final colorPair = _getColor(theme);
    final activeColor = isDark ? colorPair.$2 : colorPair.$1;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;
    final icons = _getIcon();

    final indicator = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isActive ? activeColor : dullColor.withValues(alpha: 0.3),
        shape: BoxShape.circle,
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        isActive ? icons.$1 : icons.$2,
        color: isActive ? Colors.white : dullColor,
        size: size * 0.6,
      ),
    );

    String label;
    switch (type) {
      case TaskMetricType.startingTime:
        label = isActive ? 'Started' : 'Not Started';
        break;
      case TaskMetricType.endingTime:
        label = isActive ? 'Ended' : 'Not Ended';
        break;
      case TaskMetricType.completionTime:
        label = isActive ? 'Completed' : 'Not Completed';
        break;
      default:
        label = isActive ? 'Time Set' : 'No Time';
    }

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: colorPair.$1,
        activeDarkColor: colorPair.$2,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: icons.$1,
        dullIcon: icons.$2,
      ),
      size: size,
      animate: animate,
      activeLabel: label,
      dullLabel: label,
      child: indicator,
    );
  }
}

class _TimeOnCompleteMetric extends StatelessWidget {
  final Duration? duration;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _TimeOnCompleteMetric({
    this.duration,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  String _formatDuration() {
    if (duration == null) return '';
    final hours = duration!.inHours;
    final minutes = duration!.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = duration != null;

    final activeColor = theme.colorScheme.primaryContainer;
    final textColor = theme.colorScheme.onPrimaryContainer;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = Container(
      padding: isActive ? EdgeInsets.symmetric(horizontal: size * 0.3) : null,
      height: size,
      width: isActive ? null : size,
      decoration: BoxDecoration(
        color: isActive ? activeColor : dullColor.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(size / 2),
      ),
      child: isActive
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer, color: textColor, size: size * 0.6),
                SizedBox(width: size * 0.15),
                Text(
                  _formatDuration(),
                  style: TextStyle(
                    color: textColor,
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            )
          : Icon(Icons.timer_outlined, color: dullColor, size: size * 0.6),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: activeColor,
        activeDarkColor: activeColor,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.timer,
        dullIcon: Icons.timer_outlined,
      ),
      size: size,
      animate: animate,
      activeLabel: isActive ? 'Time Spent: ${_formatDuration()}' : 'No Time',
      dullLabel: 'No Time Recorded',
      child: indicator,
    );
  }
}

class _OverdueMetric extends StatefulWidget {
  final bool isOverdue;
  final double size;
  final bool adaptToTheme;
  final bool animate;

  const _OverdueMetric({
    required this.isOverdue,
    required this.size,
    this.adaptToTheme = true,
    this.animate = true,
  });

  @override
  State<_OverdueMetric> createState() => _OverdueMetricState();
}

class _OverdueMetricState extends State<_OverdueMetric>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    if (widget.isOverdue && widget.animate) {
      _controller.repeat();
    } else if (widget.isOverdue) {
      _controller.value = 0.5;
    }
  }

  @override
  void didUpdateWidget(_OverdueMetric oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOverdue != widget.isOverdue) {
      if (widget.isOverdue && widget.animate) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    Widget indicator;

    if (widget.isOverdue) {
      if (widget.animate) {
        indicator = AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.error.withValues(
                  alpha:
                      0.8 + (0.2 * math.sin(_controller.value * 2 * math.pi)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.error.withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  Icons.warning_rounded,
                  color: Colors.white,
                  size: widget.size * 0.6,
                ),
              ),
            );
          },
        );
      } else {
        indicator = Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.colorScheme.error,
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.error.withValues(alpha: 0.4),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              Icons.warning_rounded,
              color: Colors.white,
              size: widget.size * 0.6,
            ),
          ),
        );
      }
    } else {
      indicator = Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: dullColor.withValues(alpha: 0.3),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.warning_outlined,
          color: dullColor,
          size: widget.size * 0.6,
        ),
      );
    }

    return _MetricStateWrapper(
      isActive: widget.isOverdue,
      config: _MetricStateConfig(
        activeLightColor: theme.colorScheme.error,
        activeDarkColor: theme.colorScheme.error,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: Icons.warning,
        dullIcon: Icons.warning_outlined,
        hasLoopAnimation: true,
      ),
      size: widget.size,
      animate: widget.animate,
      activeLabel: 'OVERDUE',
      dullLabel: 'On Time',
      child: indicator,
    );
  }
}

class _CategoryMetric extends StatelessWidget {
  final String category;
  final double size;
  final Color? customColor;
  final bool adaptToTheme;
  final bool animate;

  const _CategoryMetric({
    required this.category,
    required this.size,
    this.customColor,
    this.adaptToTheme = true,
    this.animate = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = category.isNotEmpty;

    final categoryLower = category.toLowerCase();

    IconData icon;
    IconData dullIcon;
    Color lightningColor;

    if (categoryLower.contains('week')) {
      icon = Icons.calendar_view_week_rounded;
      dullIcon = Icons.calendar_view_week_outlined;
      lightningColor = const Color(0xFF00E5FF);
    } else if (categoryLower.contains('day')) {
      icon = Icons.today_rounded;
      dullIcon = Icons.today_outlined;
      lightningColor = const Color(0xFFFFD600);
    } else if (categoryLower.contains('goal')) {
      icon = Icons.auto_awesome_rounded;
      dullIcon = Icons.auto_awesome_outlined;
      lightningColor = const Color(0xFF7C4DFF);
    } else if (categoryLower.contains('bucket')) {
      icon = Icons.shopping_basket_rounded;
      dullIcon = Icons.shopping_basket_outlined;
      lightningColor = const Color(0xFFFF4081);
    } else {
      icon = Icons.category_rounded;
      dullIcon = Icons.category_outlined;
      lightningColor = customColor ?? theme.colorScheme.primary;
    }

    final baseColor = lightningColor;
    final dullColor = isDark ? Colors.grey.shade400 : Colors.grey.shade500;

    final indicator = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isActive
            ? RadialGradient(
                colors: [
                  baseColor.withValues(alpha: 0.4),
                  baseColor.withValues(alpha: 0.1),
                ],
              )
            : null,
        color: isActive ? null : dullColor.withValues(alpha: 0.3),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: baseColor.withValues(alpha: 0.5),
                  blurRadius: size * 0.3,
                  spreadRadius: -2,
                ),
                BoxShadow(
                  color: baseColor.withValues(alpha: 0.25),
                  blurRadius: size * 0.5,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isActive)
            Container(
              width: size * 0.85,
              height: size * 0.85,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: baseColor.withValues(alpha: 0.6),
                  width: 2,
                ),
              ),
            ),
          Icon(
            isActive ? icon : dullIcon,
            size: size * 0.5,
            color: isActive ? Colors.white : dullColor,
            shadows: isActive
                ? [
                    Shadow(color: baseColor, blurRadius: 10),
                    const Shadow(
                      color: Colors.black26,
                      offset: Offset(0, 2),
                      blurRadius: 4,
                    ),
                  ]
                : null,
          ),
          if (isActive)
            Positioned(
              top: size * 0.2,
              right: size * 0.2,
              child: _PulseAnimation(
                child: Container(
                  width: size * 0.15,
                  height: size * 0.15,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: baseColor,
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return _MetricStateWrapper(
      isActive: isActive,
      config: _MetricStateConfig(
        activeLightColor: baseColor,
        activeDarkColor: baseColor,
        dullLightColor: dullColor,
        dullDarkColor: dullColor,
        activeIcon: icon,
        dullIcon: dullIcon,
      ),
      size: size,
      animate: animate,
      activeLabel: category,
      dullLabel: 'No Category',
      child: indicator,
    );
  }
}

// ============================================================
// INDICATOR ROW WIDGET
// ============================================================

class TaskMetricIndicatorRow extends StatelessWidget {
  final List<TaskMetricIndicator> indicators;
  final double spacing;
  final MainAxisAlignment alignment;
  final bool wrapInScroll;

  const TaskMetricIndicatorRow({
    super.key,
    required this.indicators,
    this.spacing = 8.0,
    this.alignment = MainAxisAlignment.start,
    this.wrapInScroll = false,
  });

  @override
  Widget build(BuildContext context) {
    if (wrapInScroll) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: alignment,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < indicators.length; i++) ...[
              indicators[i],
              if (i < indicators.length - 1) SizedBox(width: spacing),
            ],
          ],
        ),
      );
    }

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing,
      runSpacing: spacing,
      children: indicators,
    );
  }
}

// ============================================================
// QUICK ACCESS WIDGETS
// ============================================================

class QuickStatusIndicator extends StatelessWidget {
  final TaskStatus? status;
  final double size;
  final bool showLabel;
  final Color? customColor;

  const QuickStatusIndicator({
    super.key,
    this.status,
    this.size = 32,
    this.showLabel = false,
    this.customColor,
  });

  @override
  Widget build(BuildContext context) {
    return TaskMetricIndicator(
      type: TaskMetricType.status,
      value: status ?? TaskStatus.unknown,
      size: size,
      showLabel: showLabel,
      customColor: customColor,
    );
  }
}

class QuickProgressIndicator extends StatelessWidget {
  final int progress;
  final double size;
  final bool showLabel;

  const QuickProgressIndicator({
    super.key,
    required this.progress,
    this.size = 32,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 3, // Linear indicator width
      child: CustomProgressIndicator(
        progress: progress / 100.0,
        progressBarName: '',
        baseHeight: size * 0.3,
        progressLabelDisplay: showLabel
            ? ProgressLabelDisplay.box
            : ProgressLabelDisplay.none,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        progressColor: Theme.of(context).colorScheme.primary,
        animated: true,
      ),
    );
  }
}

class QuickPriorityIndicator extends StatelessWidget {
  final String? priority;
  final double size;
  final bool showLabel;

  const QuickPriorityIndicator({
    super.key,
    this.priority,
    this.size = 32,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    return TaskMetricIndicator(
      type: TaskMetricType.priority,
      value: priority,
      size: size,
      showLabel: showLabel,
    );
  }
}
