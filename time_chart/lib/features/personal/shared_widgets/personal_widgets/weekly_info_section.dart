// FILE: lib/shared/widgets/weekly_info_section.dart
//
// Fully reusable "Weekly Info" tab body. Works for BucketModel,
// LongGoalModel, WeekTaskModel — or anything else — as long as the
// screen maps its data into a `List<WeekViewData>` first (see
// lib/shared/adapters/*_view_adapter.dart for ready-made mappers).

import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import '../helper_widgets/mini_charts.dart';
import '../helper_widgets/section_view_data.dart';
import '../helper_widgets/section_visibility_toggle.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class WeeklyInfoSection extends StatelessWidget {
  final List<WeekViewData> weeks;
  final Color accent;
  final bool isVisible;
  final bool isOwner;
  final String? currentWeekLabel;
  final void Function(WeekViewData week, bool isVisible)? onVisibilityToggled;

  const WeeklyInfoSection({
    super.key,
    required this.weeks,
    required this.accent,
    this.isVisible = true,
    this.isOwner = false,
    this.currentWeekLabel,
    this.onVisibilityToggled,
  });

  @override
  Widget build(BuildContext context) {
    if (!isVisible && !isOwner) {
      return LockedSectionPlaceholder(
        sectionName: 'Weekly info',
        icon: Icons.calendar_view_week_rounded,
        accent: accent,
      );
    }

    final visibleWeeks = isOwner
        ? weeks
        : weeks.where((w) => w.isVisibleToPublic).toList();

    if (visibleWeeks.isEmpty) return _Empty(accent: accent);

    final totalWeeks = visibleWeeks.length;
    final completedWeeks = visibleWeeks.where((w) => w.isCompleted).length;
    final sparkData = visibleWeeks.map((w) => w.progress.toDouble()).toList();
    final bars = visibleWeeks
        .map(
          (w) => ChartBar(
            'W${w.weekNumber}',
            w.progress.toDouble(),
            _progressColor(w.progress),
          ),
        )
        .toList();

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      child: Column(
        children: [
          if (!isVisible && isOwner)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ChipTag(
                'Hidden from other viewers',
                color: Colors.grey,
                icon: Icons.visibility_off_rounded,
              ),
            ),

          // ── summary strip ─────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                StatBox(
                  icon: Icons.calendar_view_week_rounded,
                  value: '$totalWeeks',
                  label: 'Total Weeks',
                  color: accent,
                ),
                const SizedBox(width: 10),
                StatBox(
                  icon: Icons.check_circle_rounded,
                  value: '$completedWeeks',
                  label: 'Completed',
                  color: const Color(0xFF4CAF50),
                ),
                const SizedBox(width: 10),
                StatBox(
                  icon: Icons.pending_rounded,
                  value: '${totalWeeks - completedWeeks}',
                  label: 'Remaining',
                  color: const Color(0xFFFF9800),
                ),
              ],
            ),
          ),

          if (currentWeekLabel != null)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.today_rounded, color: accent, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Current: $currentWeekLabel',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),

          // ── bar chart: progress per week ──────────────────────────
          SectionCard(
            title: 'Progress Per Week',
            icon: Icons.bar_chart_rounded,
            color: accent,
            children: [MiniBarChart(bars: bars, height: 130)],
          ),

          // ── sparkline: momentum trend across weeks ────────────────
          if (sparkData.length > 1)
            SectionCard(
              title: 'Momentum Trend',
              icon: Icons.show_chart_rounded,
              color: const Color(0xFF00BCD4),
              children: [
                MiniSparkline(
                  data: sparkData,
                  color: const Color(0xFF00BCD4),
                  height: 70,
                ),
              ],
            ),

          // ── expandable week cards ─────────────────────────────────
          ...visibleWeeks.map(
            (w) => _WeekCard(
              key: ValueKey(w.weekNumber.toString()),
              week: w,
              accent: accent,
              isOwner: isOwner,
              onVisibilityToggled: onVisibilityToggled,
            ),
          ),
        ],
      ),
    );
  }

  Color _progressColor(int p) {
    if (p >= 80) return const Color(0xFF4CAF50);
    if (p >= 50) return const Color(0xFFFFB300);
    if (p >= 25) return const Color(0xFFFF7043);
    return const Color(0xFFF44336);
  }
}

class _WeekCard extends StatefulWidget {
  final WeekViewData week;
  final Color accent;
  final bool isOwner;
  final void Function(WeekViewData week, bool isVisible)? onVisibilityToggled;

  const _WeekCard({
    super.key,
    required this.week,
    required this.accent,
    required this.isOwner,
    this.onVisibilityToggled,
  });

  @override
  State<_WeekCard> createState() => _WeekCardState();
}

class _WeekCardState extends State<_WeekCard> {
  static const _moodEmoji = {
    'happy': '😄',
    'excited': '🤩',
    'focused': '🎯',
    'tired': '😴',
    'stressed': '😰',
    'motivated': '💪',
    'calm': '😌',
    'sad': '😢',
  };

  late bool _isVisible;

  @override
  void initState() {
    super.initState();
    _isVisible = widget.week.isVisibleToPublic;
  }

  @override
  void didUpdateWidget(covariant _WeekCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.week.isVisibleToPublic != oldWidget.week.isVisibleToPublic) {
      _isVisible = widget.week.isVisibleToPublic;
    }
  }

  @override
  Widget build(BuildContext context) {
    final week = widget.week;
    final theme = Theme.of(context);
    final isDone = week.isCompleted;
    final color = isDone ? const Color(0xFF4CAF50) : widget.accent;
    final emoji = _moodEmoji[week.mood?.toLowerCase()] ?? '';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.surface,
            theme.colorScheme.surface.withValues(alpha: 0.9),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.12),
            blurRadius: 20,
            spreadRadius: -2,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          collapsedShape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          leading: SizedBox(
            width: 50,
            height: 50,
            child: AdvancedProgressIndicator(
              progress: widget.week.progress / 100,
              size: 50,
              strokeWidth: 5,
              shape: ProgressShape.circular,
              gradientColors: [color.withValues(alpha: 0.4), color],
              backgroundColor: color.withValues(alpha: 0.1),
              labelStyle: ProgressLabelStyle.percentage,
              labelTextStyle: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  widget.week.weekLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              if (widget.week.mood != null && widget.week.mood!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: widget.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: widget.accent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (emoji.isNotEmpty) ...[
                          Text(emoji, style: const TextStyle(fontSize: 11)),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          widget.week.mood![0].toUpperCase() +
                              widget.week.mood!.substring(1),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: widget.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (widget.isOwner) ...[
                const SizedBox(width: 4),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    _isVisible
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 16,
                    color: _isVisible
                        ? widget.accent
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () {
                    setState(() {
                      _isVisible = !_isVisible;
                    });
                    if (widget.onVisibilityToggled != null) {
                      widget.onVisibilityToggled!(widget.week, _isVisible);
                    } else {
                      AppSnackbar.info(
                        title:
                            '${widget.week.weekLabel} visibility set to ${_isVisible ? "Public" : "Private"}',
                      );
                    }
                  },
                  tooltip: _isVisible
                      ? 'Publicly visible'
                      : 'Hidden from public',
                ),
              ],
              const SizedBox(width: 6),
              if (isDone)
                const Flexible(
                  flex: 0,
                  child: ChipTag(
                    '✓ Done',
                    color: Color(0xFF4CAF50),
                    icon: Icons.check_circle_rounded,
                  ),
                )
              else if (week.isLocked)
                const Flexible(
                  flex: 0,
                  child: ChipTag(
                    'Locked',
                    color: Colors.blueGrey,
                    icon: Icons.lock_rounded,
                  ),
                ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (week.startDate != null && week.endDate != null)
                      Text(
                        '${DateFormat('MMM dd').format(week.startDate!)} → ${DateFormat('MMM dd').format(week.endDate!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (week.totalScheduledDays > 0) ...[
                      Text(
                        '•',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        '${week.totalScheduledDays} scheduled days',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
                if (week.goalText != null && week.goalText!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      week.goalText!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.8,
                        ),
                        height: 1.25,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 12),

            // 1. Weekly Goal & Milestone Card
            if (week.goalText != null && week.goalText!.isNotEmpty)
              _buildWeeklyGoalCard(theme, color),

            // 2. Focus Areas Chips
            if (week.focusAreas.isNotEmpty) _buildFocusAreas(theme),

            // 3. Daily Action Breakdown
            if (week.dailyBreakdown.isNotEmpty) _buildDailyBreakdown(theme),

            // 4. Target Metrics
            if (week.targetMetrics.isNotEmpty) _buildTargetMetrics(theme),

            // 5. Motivational Note Banner
            if (week.motivationalNote != null &&
                week.motivationalNote!.isNotEmpty)
              _buildMotivationalNote(theme),

            // 6. Schedule Progress Tracker
            if (week.totalScheduledDays > 0)
              _buildScheduleProgressBar(theme, color),

            const SizedBox(height: 6),

            // 7. Stat Tiles
            Row(
              children: [
                StatBox(
                  icon: Icons.check_circle_rounded,
                  value: '${week.completedDays}',
                  label: 'Done',
                  color: const Color(0xFF4CAF50),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.cancel_rounded,
                  value: '${week.missedDays}',
                  label: 'Missed',
                  color: const Color(0xFFF44336),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.local_fire_department_rounded,
                  value: '${week.streakDays}',
                  label: 'Streak',
                  color: const Color(0xFFFF5722),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                StatBox(
                  icon: Icons.add_circle_rounded,
                  value: '+${week.pointsEarned}',
                  label: 'Earned',
                  color: const Color(0xFF7C4DFF),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.remove_circle_rounded,
                  value: '-${week.penaltyPoints}',
                  label: 'Penalty',
                  color: const Color(0xFFF44336),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.bolt_rounded,
                  value: '${week.netPoints}',
                  label: 'Net Pts',
                  color: const Color(0xFF009688),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (week.rating > 0) ...[
                  ...List.generate(
                    5,
                    (i) => Icon(
                      i < week.rating.floor()
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 15,
                      color: const Color(0xFFFFB300),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    week.rating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFB300),
                    ),
                  ),
                ],
                const Spacer(),
                if (week.consistencyPercentage > 0)
                  ChipTag(
                    '${week.consistencyPercentage}% consistent',
                    color: const Color(0xFF00BCD4),
                  ),
              ],
            ),
            if (week.pendingDates.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Pending Dates',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: week.pendingDates.map((d) {
                  final dt = DateTime.tryParse(d);
                  return ChipTag(
                    dt != null ? DateFormat('MMM dd').format(dt) : d,
                    color: const Color(0xFFFF7043),
                    icon: Icons.schedule_rounded,
                  );
                }).toList(),
              ),
            ],
            if (week.bestDay != null && week.bestDay!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: Color(0xFF4CAF50),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Best Day: ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      week.bestDay!,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (week.challengingDay != null &&
                week.challengingDay!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.warning_rounded,
                      size: 14,
                      color: Color(0xFFF44336),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Challenging Day: ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      week.challengingDay!,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (week.strengths.isNotEmpty)
              ..._insightBlock(
                context,
                'Strengths',
                week.strengths,
                Icons.fitness_center_rounded,
                const Color(0xFF4CAF50),
              ),
            if (week.achievements.isNotEmpty)
              ..._insightBlock(
                context,
                'Achievements',
                week.achievements,
                Icons.star_rounded,
                const Color(0xFF4CAF50),
              ),
            if (week.recommendations.isNotEmpty)
              ..._insightBlock(
                context,
                'Recommendations',
                week.recommendations,
                Icons.lightbulb_rounded,
                const Color(0xFF3F51B5),
              ),
            if (week.areasForImprovement.isNotEmpty)
              ..._insightBlock(
                context,
                'Areas for Improvement',
                week.areasForImprovement,
                Icons.build_rounded,
                const Color(0xFFFF7043),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyGoalCard(ThemeData theme, Color color) {
    final week = widget.week;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                'WEEKLY GOAL',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            week.goalText!,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (week.milestone != null &&
              week.milestone!.isNotEmpty &&
              week.milestone != week.goalText) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.emoji_events_rounded,
                    size: 15,
                    color: Colors.amber,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Milestone: ${week.milestone}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.brightness == Brightness.dark
                            ? Colors.amber.shade200
                            : Colors.amber.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFocusAreas(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.center_focus_strong_rounded,
                size: 14,
                color: widget.accent,
              ),
              const SizedBox(width: 6),
              Text(
                'Focus Areas',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: widget.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: widget.week.focusAreas.map((fa) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: widget.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: widget.accent.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      fa,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyBreakdown(ThemeData theme) {
    const dayOrder = {
      'monday': 1,
      'tuesday': 2,
      'wednesday': 3,
      'thursday': 4,
      'friday': 5,
      'saturday': 6,
      'sunday': 7,
    };

    final entries = widget.week.dailyBreakdown.entries.toList()
      ..sort((a, b) {
        final orderA = dayOrder[a.key.toLowerCase().trim()] ?? 99;
        final orderB = dayOrder[b.key.toLowerCase().trim()] ?? 99;
        return orderA.compareTo(orderB);
      });

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 14,
                color: Color(0xFF4FC3F7),
              ),
              SizedBox(width: 6),
              Text(
                'Daily Action Plan',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: Color(0xFF4FC3F7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...entries.map((e) {
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.3,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.outline.withValues(alpha: 0.1),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: widget.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: widget.accent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      e.key,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: widget.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      e.value,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.9,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTargetMetrics(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune_rounded, size: 14, color: Color(0xFFFFB74D)),
              SizedBox(width: 6),
              Text(
                'Target Metrics',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: Color(0xFFFFB74D),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.week.targetMetrics.entries.map((e) {
              final keyFormatted = e.key
                  .replaceAll('_', ' ')
                  .split(' ')
                  .map(
                    (w) => w.isNotEmpty
                        ? '${w[0].toUpperCase()}${w.substring(1)}'
                        : '',
                  )
                  .join(' ');
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB74D).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFFFB74D).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$keyFormatted: ',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.brightness == Brightness.dark
                            ? const Color(0xFFFFB74D)
                            : const Color(0xFFB45309),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '${e.value}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildMotivationalNote(ThemeData theme) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFFFB300).withValues(alpha: 0.12),
            const Color(0xFFFF8F00).withValues(alpha: 0.04),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFFFB300).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.format_quote_rounded,
            size: 20,
            color: Color(0xFFFFB300),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MOTIVATIONAL NOTE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Color(0xFFFFB300),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.week.motivationalNote!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.95),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleProgressBar(ThemeData theme, Color color) {
    final week = widget.week;
    final progressRatio = week.totalScheduledDays > 0
        ? (week.completedDays / week.totalScheduledDays).clamp(0.0, 1.0)
        : 0.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.25,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.event_available_rounded, size: 14, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Scheduled Days',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${week.completedDays} / ${week.totalScheduledDays} Completed',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FuturisticLinearLoadingIndicator(
            value: progressRatio,
            minHeight: 5,
            backgroundColor: color.withValues(alpha: 0.15),
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }

  List<Widget> _insightBlock(
    BuildContext context,
    String title,
    List<String> items,
    IconData icon,
    Color color,
  ) {
    final theme = Theme.of(context);
    return [
      const SizedBox(height: 12),
      Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      const SizedBox(height: 4),
      ...items.map(
        (a) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 6),
              Expanded(child: Text(a, style: theme.textTheme.bodySmall)),
            ],
          ),
        ),
      ),
    ];
  }
}

class _Empty extends StatelessWidget {
  final Color accent;
  const _Empty({required this.accent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.calendar_view_week_rounded,
                size: 44,
                color: accent.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No Weekly Data',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Weekly stats will appear once this starts.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
