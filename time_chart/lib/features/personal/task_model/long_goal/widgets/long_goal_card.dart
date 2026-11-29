// lib/features/long_goals/message_bubbles/long_goal_card.dart
// v2.0 — Premium goal day_feedback_card using TaskMetricIndicator and CardColorHelper

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:time_chart/features/personal/task_model/long_goal/screens/long_goal_detail_screen.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../../../widgets/metric_indicators.dart';
import '../models/long_goal_model.dart';
import 'long_goal_calendar_widget.dart';
import '../../../../../media_utility/universal_media_service.dart';
import '../../../../../media_utility/media_display.dart';
import 'long_goals_options_menu.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';

class LongGoalCard extends StatefulWidget {
  final LongGoalModel goal;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onCalendarTap;
  final VoidCallback? onAddFeedbackTap;

  const LongGoalCard({
    super.key,
    required this.goal,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onCalendarTap,
    this.onAddFeedbackTap,
  });

  @override
  State<LongGoalCard> createState() => _LongGoalCardState();
}

class _LongGoalCardState extends State<LongGoalCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  bool _isExpanded = false;

  String get _statusString => widget.goal.indicators?.status ?? 'pending';
  String get _priority => widget.goal.indicators?.priority ?? 'medium';
  int get _totalWeeks => widget.goal.weeklyInfo?.weeks?.length ?? 0;
  int get _completedWeeks =>
      widget.goal.weeklyInfo?.weeks
          ?.where((w) => w.isCompleted == true)
          .length ??
      0;
  int get _totalDays => widget.goal.timeline?.totalDays ?? 0;
  int get _completedDays =>
      widget.goal.metadata?.overallStats?.totalCompletedDays ?? 0;
  int get _progressPercent =>
      widget.goal.metadata?.overallStats?.totalProgress ?? 0;
  double get _averageRating =>
      widget.goal.metadata?.overallStats?.averageRating ?? 0.0;
  int get _totalPoints =>
      widget.goal.metadata?.overallStats?.netTotalPoints ?? 0;

  bool get _hasDescription =>
      (widget.goal.description?.need?.isNotEmpty ?? false) ||
      (widget.goal.description?.motivation?.isNotEmpty ?? false) ||
      (widget.goal.description?.outcome?.isNotEmpty ?? false);

  bool get _hasTimeline =>
      widget.goal.timeline?.startDate != null &&
      widget.goal.timeline?.endDate != null;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _scaleAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutBack,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _animController.value = 1.0;
    } else if (_animController.status == AnimationStatus.dismissed) {
      _animController.forward();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _handleCalendarTap() {
    HapticFeedback.mediumImpact();
    if (widget.onCalendarTap != null) {
      widget.onCalendarTap!();
      return;
    }
    LongGoalCalendarWidget.showAsBottomSheet(
      context,
      goal: widget.goal,
      onAddFeedback: widget.goal.isWithinActivePeriod
          ? (date) => LongGoalsOptionsMenu.navigateToAddFeedback(
              context,
              widget.goal,
              date: date,
            )
          : null,
    );
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    HapticFeedback.selectionClick();
  }

  void _showWeeklyChecklist() {
    HapticFeedback.lightImpact();
    ItemMediaGallerySheet.show(context, longGoal: widget.goal);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final gradientColors = CardColorHelper.getTaskCardGradient(
      priority: _priority,
      status: _statusString,
      progress: _progressPercent,
      isDarkMode: isDark,
    );

    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        margin: const EdgeInsets.only(bottom: 24),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: colors.primary.withAlpha(40), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withAlpha(20),
              blurRadius: 20,
              offset: const Offset(0, 8),
              spreadRadius: -4,
            ),
            BoxShadow(
              color: colors.secondary.withAlpha(13),
              blurRadius: 40,
              offset: const Offset(0, 16),
              spreadRadius: -8,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(theme, gradientColors),
            const SizedBox(height: 8),
            _buildProgressSection(theme),
            if (_hasDescription) _buildDescriptionSection(theme),
            if (_hasTimeline) _buildTimelineSection(theme),
            _buildActionButtons(theme),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Header
  // --------------------------------------------------------------------------
  Widget _buildHeader(ThemeData theme, List<Color> gradientColors) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(30),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.goal.description?.mediaUrl != null &&
                  widget.goal.description!.mediaUrl!.isNotEmpty) ...[
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(50),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withAlpha(75),
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: EnhancedMediaDisplay(
                      mediaFiles: [
                        EnhancedMediaFile.fromUrl(
                          id: widget.goal.description!.mediaUrl!,
                          url: widget.goal.description!.mediaUrl!,
                        ),
                      ],
                      config: const MediaDisplayConfig(
                        layoutMode: MediaLayoutMode.single,
                        mediaBucket: MediaBucket.longGoalsMedia,
                        allowDelete: false,
                        allowFullScreen: true,
                        showFileName: false,
                        showFileSize: false,
                        showDate: false,
                        borderRadius: 10,
                        imageFit: BoxFit.cover,
                        enableAnimations: false,
                        showDetails: false,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.goal.title ?? 'Untitled Goal',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if ((widget.goal.description?.need ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.goal.description!.need!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withAlpha(230),
                          fontSize: 12.0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (widget.goal.location != null &&
                        widget.goal.location!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 11,
                            color: Colors.white.withAlpha(230),
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              '${widget.goal.location!.name} (±${widget.goal.location!.radiusMeters.toInt()}m)',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  LongGoalsOptionsMenu.showFromContext(
                    context: context,
                    goal: widget.goal,
                  );
                },
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(25),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withAlpha(50),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.more_vert_rounded,
                    size: 22,
                    color: Colors.white,
                  ),
                ),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shadowColor: Colors.transparent,
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: TaskMetricIndicatorRow(
                  wrapInScroll: true,
                  indicators: [
                    if ((widget.goal.categoryType ?? '').isNotEmpty)
                      TaskMetricIndicator(
                        type: TaskMetricType.category,
                        value: widget.goal.categoryType,
                        size: 24,
                        adaptToTheme: true,
                      ),
                    if ((widget.goal.subTypes ?? '').isNotEmpty)
                      TaskMetricIndicator(
                        type: TaskMetricType.subCategory,
                        value: widget.goal.subTypes,
                        size: 24,
                        adaptToTheme: true,
                      ),
                    TaskMetricIndicator(
                      type: TaskMetricType.priority,
                      value: widget.goal.indicators?.priority ?? 'medium',
                      size: 24,
                      adaptToTheme: true,
                    ),
                    TaskMetricIndicator(
                      type: TaskMetricType.status,
                      value: widget.goal.indicators?.status ?? 'in_progress',
                      size: 24,
                      adaptToTheme: true,
                    ),
                    TaskMetricIndicator(
                      type: TaskMetricType.rating,
                      value:
                          widget.goal.metadata?.overallStats?.averageRating ??
                          0.0,
                      size: 24,
                      adaptToTheme: true,
                    ),
                    TaskMetricIndicator(
                      type: TaskMetricType.feedbackCount,
                      value: widget.goal.feedback?.totalEntries ?? 0,
                      size: 24,
                      adaptToTheme: true,
                    ),
                    TaskMetricIndicator(
                      type: TaskMetricType.shared,
                      value: {
                        'shared': widget.goal.shareInfo?.isShared ?? false,
                        'live': widget.goal.shareInfo?.shareType == 'public',
                        'count': widget.goal.shareInfo?.shareCount ?? 0,
                      },
                      size: 24,
                      adaptToTheme: true,
                    ),
                    TaskMetricIndicator(
                      type: TaskMetricType.posted,
                      value: {
                        'posted': widget.goal.socialInfo?.isPosted ?? false,
                        'live': widget.goal.socialInfo?.isPosted ?? false,
                      },
                      size: 24,
                      adaptToTheme: true,
                    ),
                  ],
                  spacing: 8.0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Progress Section
  // --------------------------------------------------------------------------
  Widget _buildProgressSection(ThemeData theme) {
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              colors.primary.withAlpha(13),
              colors.secondary.withAlpha(8),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Overall Progress',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$_completedDays of $_totalDays days',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TaskMetricIndicator(
                  type: TaskMetricType.progress,
                  value: _progressPercent,
                  size: 60,
                  showLabel: false,
                  recordId: widget.goal.id,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: _buildStat(
                    theme,
                    'Weeks',
                    '$_completedWeeks/$_totalWeeks',
                  ),
                ),
                Expanded(
                  child: _buildStat(
                    theme,
                    'Rating',
                    _averageRating.toStringAsFixed(1),
                  ),
                ),
                Expanded(
                  child: _buildStat(theme, 'Points', _totalPoints.toString()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(ThemeData theme, String label, String value) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // Description Section (Expandable)
  // --------------------------------------------------------------------------
  Widget _buildDescriptionSection(ThemeData theme) {
    final desc = widget.goal.description!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: GestureDetector(
        onTap: _toggleExpanded,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withAlpha(30),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withAlpha(80),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Goal Details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ],
              ),
              if (!_isExpanded) ...[
                const SizedBox(height: 8),
                Text(
                  desc.outcome?.isNotEmpty == true
                      ? desc.outcome!
                      : desc.need ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              if (_isExpanded) ...[
                const SizedBox(height: 12),
                if (desc.need?.isNotEmpty == true)
                  _buildDetailRow(
                    Icons.flag_rounded,
                    'Need',
                    desc.need!,
                    theme,
                  ),
                if (desc.motivation?.isNotEmpty == true)
                  _buildDetailRow(
                    Icons.emoji_events_rounded,
                    'Motivation',
                    desc.motivation!,
                    theme,
                  ),
                if (desc.outcome?.isNotEmpty == true)
                  _buildDetailRow(
                    Icons.track_changes_rounded,
                    'Outcome',
                    desc.outcome!,
                    theme,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    IconData icon,
    String title,
    String content,
    ThemeData theme,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withAlpha(20),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(content, style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Timeline Section
  // --------------------------------------------------------------------------
  Widget _buildTimelineSection(ThemeData theme) {
    final timeline = widget.goal.timeline!;
    final start = DateTime.tryParse(timeline.startDate ?? '') ?? DateTime.now();
    final end = DateTime.tryParse(timeline.endDate ?? '') ?? start;
    final now = DateTime.now();
    final totalDays = end.difference(start).inDays;
    final elapsed = totalDays > 0
        ? now.difference(start).inDays.clamp(0, totalDays)
        : 0;
    final remaining = end.difference(now).inDays;
    final progress = totalDays > 0
        ? (elapsed / totalDays).clamp(0.0, 1.0)
        : 0.0;
    final isOverdue = remaining < 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              theme.colorScheme.secondary.withAlpha(20),
              theme.colorScheme.primary.withAlpha(10),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Timeline',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (isOverdue)
                  const TaskMetricIndicator(
                    type: TaskMetricType.overdue,
                    value: true,
                    size: 28,
                    showLabel: false,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${DateFormat('MMM d, yyyy').format(start)} \u2192 ${DateFormat('MMM d, yyyy').format(end)}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            CustomProgressIndicator(
              progress: progress,
              progressBarName: '',
              progressColor: theme.colorScheme.secondary,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              baseHeight: 6,
              progressLabelDisplay: ProgressLabelDisplay.none,
              borderRadius: 6,
              padding: EdgeInsets.zero,
              margin: EdgeInsets.zero,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: _buildTimelineStat(
                    theme,
                    Icons.hourglass_top_rounded,
                    'Elapsed',
                    '$elapsed d',
                  ),
                ),
                Expanded(
                  child: _buildTimelineStat(
                    theme,
                    Icons.schedule_rounded,
                    'Hours/Day',
                    '${timeline.hoursPerDay ?? 0}h',
                  ),
                ),
                if (timeline.dailyTimeSlot?.startTime != null)
                  Expanded(
                    child: _buildTimelineStat(
                      theme,
                      Icons.access_time_rounded,
                      'Preferred',
                      _formatTime(timeline.dailyTimeSlot!.startTime!),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineStat(
    ThemeData theme,
    IconData icon,
    String label,
    String value,
  ) {
    return Column(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.secondary),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall,
          ),
        ),
      ],
    );
  }

  String _formatTime(String time) => TimePickerHelper.formatTimeString(time);

  // --------------------------------------------------------------------------
  // Action Buttons
  // --------------------------------------------------------------------------
  Widget _buildActionButtons(ThemeData theme) {
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _handleCalendarTap,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.primary),
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.calendar_view_month_rounded, size: 18),
                      SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Calendar',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: _showWeeklyChecklist,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.secondary,
                    side: BorderSide(color: colors.secondary),
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.photo_library_outlined, size: 18),
                      SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Gallery',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                if (widget.onTap != null) {
                  widget.onTap!();
                } else if (GoRouter.maybeOf(context) != null &&
                    (widget.goal.id?.isNotEmpty ?? false)) {
                  context.pushNamed(
                    'longGoalDetailScreen',
                    pathParameters: {'goalId': widget.goal.id!},
                    extra: widget.goal,
                  );
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LongGoalDetailScreen(goal: widget.goal),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.open_in_new_rounded, size: 18),
                  SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'View Full Details',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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
