// FILE: lib/features/personal/shared_widgets/personal_widgets/weekly_info_section.dart
//
// Fully reusable "Weekly Info" tab body. Works for BucketModel,
// LongGoalModel, WeekTaskModel — or anything else — as long as the
// screen maps its data into a `List<WeekViewData>`.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import '../helper_widgets/mini_charts.dart';
import '../helper_widgets/section_view_data.dart';
import '../helper_widgets/section_visibility_toggle.dart';

class _DayStatusPalette {
  final String label;
  final String shortLabel;
  final String filterGroup;
  final IconData icon;
  final Color color;

  const _DayStatusPalette({
    required this.label,
    required this.shortLabel,
    required this.filterGroup,
    required this.icon,
    required this.color,
  });

  static _DayStatusPalette of(
    WeekDayPlanStatus status, {
    required bool isDark,
  }) {
    switch (status) {
      case WeekDayPlanStatus.completed:
        return _DayStatusPalette(
          label: 'Completed',
          shortLabel: 'Done',
          filterGroup: 'completed',
          icon: Icons.check_circle_rounded,
          color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
        );
      case WeekDayPlanStatus.missed:
        return _DayStatusPalette(
          label: 'Missed',
          shortLabel: 'Missed',
          filterGroup: 'missed',
          icon: Icons.cancel_rounded,
          color: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
        );
      case WeekDayPlanStatus.overdue:
        return _DayStatusPalette(
          label: 'Overdue',
          shortLabel: 'Overdue',
          filterGroup: 'overdue',
          icon: Icons.warning_amber_rounded,
          color: isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C),
        );
      case WeekDayPlanStatus.pending:
        return _DayStatusPalette(
          label: 'Pending',
          shortLabel: 'Pending',
          filterGroup: 'pending',
          icon: Icons.schedule_rounded,
          color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
        );
      case WeekDayPlanStatus.inProgress:
        return _DayStatusPalette(
          label: 'In Progress',
          shortLabel: 'Active',
          filterGroup: 'pending',
          icon: Icons.timelapse_rounded,
          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
        );
      case WeekDayPlanStatus.partial:
        return _DayStatusPalette(
          label: 'Partial',
          shortLabel: 'Partial',
          filterGroup: 'pending',
          icon: Icons.pie_chart_rounded,
          color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
        );
      case WeekDayPlanStatus.upcoming:
        return _DayStatusPalette(
          label: 'Upcoming',
          shortLabel: 'Planned',
          filterGroup: 'upcoming',
          icon: Icons.event_note_rounded,
          color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF4F46E5),
        );
      case WeekDayPlanStatus.skipped:
        return _DayStatusPalette(
          label: 'Skipped',
          shortLabel: 'Skipped',
          filterGroup: 'rest',
          icon: Icons.skip_next_rounded,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        );
      case WeekDayPlanStatus.restDay:
        return _DayStatusPalette(
          label: 'Rest Day',
          shortLabel: 'Rest',
          filterGroup: 'rest',
          icon: Icons.bedtime_rounded,
          color: isDark ? const Color(0xFF64748B) : const Color(0xFF64748B),
        );
    }
  }
}

class _DayTotals {
  final int completed;
  final int missed;
  final int overdue;
  final int pending;
  final int upcoming;
  final int rest;

  const _DayTotals({
    required this.completed,
    required this.missed,
    required this.overdue,
    required this.pending,
    required this.upcoming,
    required this.rest,
  });

  int get scheduled => completed + missed + overdue + pending + upcoming;
  int get total => scheduled + rest;

  factory _DayTotals.fromPlans(List<WeekDayPlanItem> plans) {
    int completed = 0;
    int missed = 0;
    int overdue = 0;
    int pending = 0;
    int upcoming = 0;
    int rest = 0;

    for (final d in plans) {
      switch (d.status) {
        case WeekDayPlanStatus.completed:
          completed++;
        case WeekDayPlanStatus.missed:
          missed++;
        case WeekDayPlanStatus.overdue:
          overdue++;
        case WeekDayPlanStatus.pending:
        case WeekDayPlanStatus.inProgress:
        case WeekDayPlanStatus.partial:
          pending++;
        case WeekDayPlanStatus.upcoming:
          upcoming++;
        case WeekDayPlanStatus.skipped:
        case WeekDayPlanStatus.restDay:
          rest++;
      }
    }

    return _DayTotals(
      completed: completed,
      missed: missed,
      overdue: overdue,
      pending: pending,
      upcoming: upcoming,
      rest: rest,
    );
  }
}

class WeeklyInfoSection extends StatelessWidget {
  final List<WeekViewData> weeks;
  final Color accent;
  final bool isVisible;
  final bool isOwner;
  final String? currentWeekLabel;
  final void Function(WeekViewData week, bool isVisible)? onVisibilityToggled;
  final void Function(WeekViewData week, WeekDayPlanItem day)? onDayTap;

  const WeeklyInfoSection({
    super.key,
    required this.weeks,
    required this.accent,
    this.isVisible = true,
    this.isOwner = false,
    this.currentWeekLabel,
    this.onVisibilityToggled,
    this.onDayTap,
  });

  static const Map<String, int> _dayOrder = {
    'monday': 1,
    'mon': 1,
    'tuesday': 2,
    'tue': 2,
    'wednesday': 3,
    'wed': 3,
    'thursday': 4,
    'thu': 4,
    'friday': 5,
    'fri': 5,
    'saturday': 6,
    'sat': 6,
    'sunday': 7,
    'sun': 7,
  };

  static const List<String> _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Resolves day-by-day plan items for [week], preferring explicit [WeekViewData.dayPlans]
  /// and synthesizing status-aware items from [WeekViewData.dailyBreakdown] / dates when omitted.
  static List<WeekDayPlanItem> resolveDayPlans(
    WeekViewData week, {
    DateTime? now,
  }) {
    if (week.dayPlans.isNotEmpty) return week.dayPlans;

    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);

    final pendingDateKeys = <String>{};
    for (final raw in week.pendingDates) {
      final parsed = DateTime.tryParse(raw.trim());
      if (parsed != null) {
        pendingDateKeys.add(DateFormat('yyyy-MM-dd').format(parsed));
      } else {
        pendingDateKeys.add(raw.trim().toLowerCase());
      }
    }

    String? breakdownFor(String dayName) {
      final lower = dayName.trim().toLowerCase();
      final short = lower.length >= 3 ? lower.substring(0, 3) : lower;
      for (final e in week.dailyBreakdown.entries) {
        final k = e.key.trim().toLowerCase();
        if ((k == lower || k == short) && e.value.trim().isNotEmpty) {
          return e.value.trim();
        }
      }
      return null;
    }

    if (week.startDate != null && week.endDate != null) {
      final start = DateTime(
        week.startDate!.year,
        week.startDate!.month,
        week.startDate!.day,
      );
      final end = DateTime(
        week.endDate!.year,
        week.endDate!.month,
        week.endDate!.day,
      );
      if (!start.isAfter(end)) {
        final spanDays = end.difference(start).inDays;
        if (spanDays <= 14) {
          final items = <WeekDayPlanItem>[];
          var cursor = start;
          int remainingDone = week.completedDays;
          int remainingMissed = week.missedDays;
          int remainingOverdue = week.overdueDays;

          while (!cursor.isAfter(end)) {
            final dayName = _weekdayNames[cursor.weekday - 1];
            final dateKey = DateFormat('yyyy-MM-dd').format(cursor);
            final planText = breakdownFor(dayName);
            final isToday = cursor == today;
            final hasPendingMarker =
                pendingDateKeys.contains(dateKey) ||
                pendingDateKeys.contains(dayName.toLowerCase());
            final scheduled =
                planText != null ||
                week.totalScheduledDays >= spanDays + 1 ||
                hasPendingMarker;

            WeekDayPlanStatus status;
            if (!scheduled) {
              status = WeekDayPlanStatus.restDay;
            } else if (hasPendingMarker) {
              status = WeekDayPlanStatus.pending;
            } else if (week.isCompleted && remainingMissed <= 0) {
              status = WeekDayPlanStatus.completed;
            } else if (isToday) {
              status = WeekDayPlanStatus.pending;
            } else if (cursor.isBefore(today)) {
              if (remainingDone > 0) {
                remainingDone--;
                status = WeekDayPlanStatus.completed;
              } else if (remainingMissed > 0) {
                remainingMissed--;
                status = WeekDayPlanStatus.missed;
              } else if (remainingOverdue > 0) {
                remainingOverdue--;
                status = WeekDayPlanStatus.overdue;
              } else {
                status = week.isCompleted
                    ? WeekDayPlanStatus.completed
                    : WeekDayPlanStatus.missed;
              }
            } else {
              status = WeekDayPlanStatus.upcoming;
            }

            items.add(
              WeekDayPlanItem(
                dayName: dayName,
                date: cursor,
                status: status,
                planText: planText,
                isToday: isToday,
                isScheduled: scheduled,
              ),
            );
            cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
          }
          return items;
        }
      }
    }

    if (week.dailyBreakdown.isEmpty) return const [];

    final entries = week.dailyBreakdown.entries.toList()
      ..sort((a, b) {
        final oa = _dayOrder[a.key.toLowerCase().trim()] ?? 99;
        final ob = _dayOrder[b.key.toLowerCase().trim()] ?? 99;
        return oa.compareTo(ob);
      });

    return entries.map((e) {
      final cleanDay = e.key.trim();
      final isPending = pendingDateKeys.contains(cleanDay.toLowerCase());
      final status = isPending
          ? WeekDayPlanStatus.pending
          : (week.isCompleted
                ? WeekDayPlanStatus.completed
                : WeekDayPlanStatus.upcoming);
      return WeekDayPlanItem(
        dayName: cleanDay,
        status: status,
        planText: e.value.trim(),
        isScheduled: true,
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (!isVisible && !isOwner) {
      return LockedSectionPlaceholder(
        sectionName: 'Weekly info',
        icon: Icons.calendar_view_week_rounded,
        accent: accent,
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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
            _progressColor(w.progress, isDark: isDark),
          ),
        )
        .toList();

    final resolvedPlansByWeek = <List<WeekDayPlanItem>>[
      for (final w in visibleWeeks) resolveDayPlans(w),
    ];

    final allPlans = resolvedPlansByWeek.expand((p) => p).toList();
    final aggregateTotals = _DayTotals.fromPlans(allPlans);

    final defaultExpandIndex = _chooseDefaultExpandIndex(visibleWeeks);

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

          // ── Summary KPI strip ─────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                StatBox(
                  icon: Icons.calendar_view_week_rounded,
                  value: '$totalWeeks',
                  label: 'Total Weeks',
                  color: _accessibleAccent(accent, isDark: isDark),
                ),
                const SizedBox(width: 10),
                StatBox(
                  icon: Icons.check_circle_rounded,
                  value: '$completedWeeks',
                  label: 'Completed',
                  color: _DayStatusPalette.of(
                    WeekDayPlanStatus.completed,
                    isDark: isDark,
                  ).color,
                ),
                const SizedBox(width: 10),
                StatBox(
                  icon: Icons.pending_rounded,
                  value: '${totalWeeks - completedWeeks}',
                  label: 'Remaining',
                  color: isDark
                      ? const Color(0xFFFB923C)
                      : const Color(0xFFD97706),
                ),
              ],
            ),
          ),

          if (currentWeekLabel != null)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.14 : 0.09),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: accent.withValues(alpha: isDark ? 0.35 : 0.28),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.today_rounded,
                    color: _accessibleAccent(accent, isDark: isDark),
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Current: $currentWeekLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _accessibleAccent(accent, isDark: isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── Overall day-by-day status health bar ─────────────────────
          if (aggregateTotals.scheduled > 0)
            _OverallDayHealthCard(
              totals: aggregateTotals,
              accent: _accessibleAccent(accent, isDark: isDark),
              isDark: isDark,
            ),

          // ── Bar chart: progress per week ─────────────────────────────
          SectionCard(
            title: 'Progress Per Week',
            icon: Icons.bar_chart_rounded,
            color: _accessibleAccent(accent, isDark: isDark),
            children: [MiniBarChart(bars: bars, height: 130)],
          ),

          // ── Sparkline: momentum trend across weeks ───────────────────
          if (sparkData.length > 1)
            SectionCard(
              title: 'Momentum Trend',
              icon: Icons.show_chart_rounded,
              color: isDark
                  ? const Color(0xFF22D3EE)
                  : const Color(0xFF0891B2),
              children: [
                MiniSparkline(
                  data: sparkData,
                  color: isDark
                      ? const Color(0xFF22D3EE)
                      : const Color(0xFF0891B2),
                  height: 70,
                ),
              ],
            ),

          // ── Expandable week cards with day-by-day plans ──────────────
          ...visibleWeeks.asMap().entries.map((entry) {
            final idx = entry.key;
            final w = entry.value;
            return _WeekCard(
              key: ValueKey('week_${w.weekNumber}_${w.weekLabel}_$idx'),
              week: w,
              resolvedDayPlans: resolvedPlansByWeek[idx],
              accent: accent,
              isOwner: isOwner,
              initiallyExpanded: idx == defaultExpandIndex,
              onVisibilityToggled: onVisibilityToggled,
              onDayTap: onDayTap != null ? (d) => onDayTap!(w, d) : null,
            );
          }),
        ],
      ),
    );
  }

  static int _chooseDefaultExpandIndex(List<WeekViewData> weeks) {
    final currentIdx = weeks.indexWhere((w) => w.isCurrentWeek);
    if (currentIdx >= 0) return currentIdx;
    if (weeks.length == 1) return 0;
    return -1;
  }

  static Color _accessibleAccent(Color base, {required bool isDark}) {
    if (isDark) return base;
    final hsl = HSLColor.fromColor(base);
    if (hsl.lightness > 0.45) {
      return hsl.withLightness(0.38).toColor();
    }
    return base;
  }

  static Color _progressColor(int p, {required bool isDark}) {
    if (p >= 80) {
      return isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    }
    if (p >= 50) {
      return isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    }
    if (p >= 25) {
      return isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C);
    }
    return isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  }
}

class _OverallDayHealthCard extends StatelessWidget {
  final _DayTotals totals;
  final Color accent;
  final bool isDark;

  const _OverallDayHealthCard({
    required this.totals,
    required this.accent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = <(WeekDayPlanStatus, int)>[
      (WeekDayPlanStatus.completed, totals.completed),
      (WeekDayPlanStatus.overdue, totals.overdue),
      (WeekDayPlanStatus.missed, totals.missed),
      (WeekDayPlanStatus.pending, totals.pending),
      (WeekDayPlanStatus.upcoming, totals.upcoming),
    ].where((e) => e.$2 > 0).toList();

    return SectionCard(
      title: 'Day-by-Day Status Overview',
      icon: Icons.grid_view_rounded,
      color: accent,
      children: [
        _SegmentedDayBar(totals: totals, isDark: isDark, height: 10),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          Text(
            'No scheduled days tracked yet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in entries)
                _StatusTallyPill(
                  status: item.$1,
                  count: item.$2,
                  isDark: isDark,
                ),
              if (totals.rest > 0)
                _StatusTallyPill(
                  status: WeekDayPlanStatus.restDay,
                  count: totals.rest,
                  isDark: isDark,
                ),
            ],
          ),
      ],
    );
  }
}

class _SegmentedDayBar extends StatelessWidget {
  final _DayTotals totals;
  final bool isDark;
  final double height;

  const _SegmentedDayBar({
    required this.totals,
    required this.isDark,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final segments = <(Color, int)>[
      (
        _DayStatusPalette.of(WeekDayPlanStatus.completed, isDark: isDark).color,
        totals.completed,
      ),
      (
        _DayStatusPalette.of(WeekDayPlanStatus.overdue, isDark: isDark).color,
        totals.overdue,
      ),
      (
        _DayStatusPalette.of(WeekDayPlanStatus.missed, isDark: isDark).color,
        totals.missed,
      ),
      (
        _DayStatusPalette.of(WeekDayPlanStatus.pending, isDark: isDark).color,
        totals.pending,
      ),
      (
        _DayStatusPalette.of(WeekDayPlanStatus.upcoming, isDark: isDark).color,
        totals.upcoming,
      ),
    ].where((s) => s.$2 > 0).toList();

    if (segments.isEmpty) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: theme.colorScheme.outline.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(height),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: segments[i].$2,
                child: Container(color: segments[i].$1),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusTallyPill extends StatelessWidget {
  final WeekDayPlanStatus status;
  final int count;
  final bool isDark;
  final bool compact;

  const _StatusTallyPill({
    required this.status,
    required this.count,
    required this.isDark,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = _DayStatusPalette.of(status, isDark: isDark);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: p.color.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: p.color.withValues(alpha: isDark ? 0.42 : 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(p.icon, size: compact ? 12 : 14, color: p.color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              compact ? '$count ${p.shortLabel}' : '$count ${p.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                color: p.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekCard extends StatefulWidget {
  final WeekViewData week;
  final List<WeekDayPlanItem> resolvedDayPlans;
  final Color accent;
  final bool isOwner;
  final bool initiallyExpanded;
  final void Function(WeekViewData week, bool isVisible)? onVisibilityToggled;
  final void Function(WeekDayPlanItem day)? onDayTap;

  const _WeekCard({
    super.key,
    required this.week,
    required this.resolvedDayPlans,
    required this.accent,
    required this.isOwner,
    this.initiallyExpanded = false,
    this.onVisibilityToggled,
    this.onDayTap,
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
  String _selectedDayFilter = 'all';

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
    final isDark = theme.brightness == Brightness.dark;
    final plans = widget.resolvedDayPlans;
    final totals = _DayTotals.fromPlans(plans);
    final isDone = week.isCompleted;
    final doneColor = _DayStatusPalette.of(
      WeekDayPlanStatus.completed,
      isDark: isDark,
    ).color;
    final missedColor = _DayStatusPalette.of(
      WeekDayPlanStatus.missed,
      isDark: isDark,
    ).color;
    final overdueColor = _DayStatusPalette.of(
      WeekDayPlanStatus.overdue,
      isDark: isDark,
    ).color;
    final accentColor = WeeklyInfoSection._accessibleAccent(
      widget.accent,
      isDark: isDark,
    );
    final cardColor = isDone
        ? doneColor
        : (totals.missed > 0 && totals.completed == 0 && week.isLocked
              ? missedColor
              : accentColor);
    final emoji = _moodEmoji[week.mood?.toLowerCase()] ?? '';

    final displayCompleted = plans.isNotEmpty
        ? totals.completed
        : week.completedDays;
    final displayMissed = plans.isNotEmpty ? totals.missed : week.missedDays;
    final displayOverdue = plans.isNotEmpty
        ? totals.overdue
        : week.overdueDays;
    final displayPending = plans.isNotEmpty
        ? (totals.pending + totals.upcoming)
        : week.pendingDays;
    final displayScheduled = week.totalScheduledDays > 0
        ? week.totalScheduledDays
        : totals.scheduled;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.surface,
            theme.colorScheme.surface.withValues(alpha: isDark ? 0.92 : 0.98),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: week.isCurrentWeek
              ? cardColor.withValues(alpha: 0.55)
              : cardColor.withValues(alpha: 0.25),
          width: week.isCurrentWeek ? 1.8 : 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: cardColor.withValues(alpha: isDark ? 0.14 : 0.08),
            blurRadius: 18,
            spreadRadius: -2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: widget.initiallyExpanded,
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
              progress: (week.progress / 100).clamp(0.0, 1.0),
              size: 50,
              strokeWidth: 5,
              shape: ProgressShape.circular,
              gradientColors: [cardColor.withValues(alpha: 0.45), cardColor],
              backgroundColor: cardColor.withValues(alpha: 0.12),
              labelStyle: ProgressLabelStyle.percentage,
              labelTextStyle: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: cardColor,
              ),
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      week.weekLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if (week.isCurrentWeek)
                      ChipTag(
                        'Active',
                        color: _DayStatusPalette.of(
                          WeekDayPlanStatus.pending,
                          isDark: isDark,
                        ).color,
                        icon: Icons.bolt_rounded,
                      ),
                    if (week.mood != null && week.mood!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (emoji.isNotEmpty) ...[
                              Text(emoji, style: const TextStyle(fontSize: 11)),
                              const SizedBox(width: 3),
                            ],
                            Flexible(
                              child: Text(
                                week.mood![0].toUpperCase() +
                                    week.mood!.substring(1),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.isOwner) ...[
                const SizedBox(width: 4),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    _isVisible
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 16,
                    color: _isVisible
                        ? accentColor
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
                Flexible(
                  child: ChipTag(
                    'Done',
                    color: doneColor,
                    icon: Icons.check_circle_rounded,
                  ),
                )
              else if (week.isLocked)
                const Flexible(
                  child: ChipTag(
                    'Locked',
                    color: Colors.blueGrey,
                    icon: Icons.lock_rounded,
                  ),
                ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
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
                        '${DateFormat('MMM dd').format(week.startDate!)} -> ${DateFormat('MMM dd').format(week.endDate!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    if (displayScheduled > 0) ...[
                      Text(
                        '•',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        '$displayScheduled scheduled days',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
                if (week.goalText != null && week.goalText!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      week.goalText!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.82,
                        ),
                        height: 1.3,
                      ),
                    ),
                  ),
                if (plans.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _WeekMiniDayStrip(plans: plans, isDark: isDark),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      if (displayCompleted > 0)
                        _StatusTallyPill(
                          status: WeekDayPlanStatus.completed,
                          count: displayCompleted,
                          isDark: isDark,
                          compact: true,
                        ),
                      if (displayOverdue > 0)
                        _StatusTallyPill(
                          status: WeekDayPlanStatus.overdue,
                          count: displayOverdue,
                          isDark: isDark,
                          compact: true,
                        ),
                      if (displayMissed > 0)
                        _StatusTallyPill(
                          status: WeekDayPlanStatus.missed,
                          count: displayMissed,
                          isDark: isDark,
                          compact: true,
                        ),
                      if (totals.pending > 0)
                        _StatusTallyPill(
                          status: WeekDayPlanStatus.pending,
                          count: totals.pending,
                          isDark: isDark,
                          compact: true,
                        ),
                      if (totals.upcoming > 0)
                        _StatusTallyPill(
                          status: WeekDayPlanStatus.upcoming,
                          count: totals.upcoming,
                          isDark: isDark,
                          compact: true,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 12),

            // 1. Weekly Goal & Milestone Card
            if (week.goalText != null && week.goalText!.isNotEmpty)
              _buildWeeklyGoalCard(theme, cardColor, isDark),

            // 2. Day-by-Day Weekly Plan & Completion Timeline
            if (plans.isNotEmpty) _buildDayByDayPlan(theme, plans, isDark),

            // 3. Focus Areas Chips
            if (week.focusAreas.isNotEmpty)
              _buildFocusAreas(theme, accentColor, isDark),

            // 4. Target Metrics
            if (week.targetMetrics.isNotEmpty)
              _buildTargetMetrics(theme, isDark),

            // 5. Motivational Note Banner
            if (week.motivationalNote != null &&
                week.motivationalNote!.isNotEmpty)
              _buildMotivationalNote(theme, isDark),

            // 6. Schedule Progress Tracker
            if (displayScheduled > 0)
              _buildScheduleProgressBar(
                theme: theme,
                color: cardColor,
                totals: totals,
                completedCount: displayCompleted,
                totalScheduled: displayScheduled,
                isDark: isDark,
              ),

            const SizedBox(height: 8),

            // 7. Day Status Stat Tiles
            Row(
              children: [
                StatBox(
                  icon: Icons.check_circle_rounded,
                  value: '$displayCompleted',
                  label: 'Done',
                  color: doneColor,
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.cancel_rounded,
                  value: '$displayMissed',
                  label: 'Missed',
                  color: missedColor,
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: displayOverdue > 0
                      ? Icons.warning_amber_rounded
                      : Icons.schedule_rounded,
                  value: displayOverdue > 0
                      ? '$displayOverdue'
                      : '$displayPending',
                  label: displayOverdue > 0 ? 'Overdue' : 'Pending',
                  color: displayOverdue > 0
                      ? overdueColor
                      : _DayStatusPalette.of(
                          WeekDayPlanStatus.pending,
                          isDark: isDark,
                        ).color,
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
                  color: isDark
                      ? const Color(0xFFA78BFA)
                      : const Color(0xFF6D28D9),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.remove_circle_rounded,
                  value: '-${week.penaltyPoints}',
                  label: 'Penalty',
                  color: missedColor,
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.local_fire_department_rounded,
                  value: '${week.streakDays}',
                  label: 'Streak',
                  color: isDark
                      ? const Color(0xFFFB923C)
                      : const Color(0xFFEA580C),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (week.rating > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ...List.generate(
                          5,
                          (i) => Icon(
                            i < week.rating.floor()
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            size: 15,
                            color: isDark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFD97706),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          week.rating.toStringAsFixed(1),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFD97706),
                          ),
                        ),
                      ],
                    ),
                  if (week.consistencyPercentage > 0)
                    ChipTag(
                      '${week.consistencyPercentage}% consistent',
                      color: isDark
                          ? const Color(0xFF22D3EE)
                          : const Color(0xFF0891B2),
                    ),
                ],
              ),
            ),
            if (week.pendingDates.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Pending Dates',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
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
                    color: _DayStatusPalette.of(
                      WeekDayPlanStatus.pending,
                      isDark: isDark,
                    ).color,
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
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.star_rounded, size: 14, color: doneColor),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Best Day: ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          TextSpan(
                            text: week.bestDay!,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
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
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.warning_rounded,
                      size: 14,
                      color: missedColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Challenging Day: ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          TextSpan(
                            text: week.challengingDay!,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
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
                doneColor,
              ),
            if (week.achievements.isNotEmpty)
              ..._insightBlock(
                context,
                'Achievements',
                week.achievements,
                Icons.star_rounded,
                doneColor,
              ),
            if (week.recommendations.isNotEmpty)
              ..._insightBlock(
                context,
                'Recommendations',
                week.recommendations,
                Icons.lightbulb_rounded,
                isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA),
              ),
            if (week.areasForImprovement.isNotEmpty)
              ..._insightBlock(
                context,
                'Areas for Improvement',
                week.areasForImprovement,
                Icons.build_rounded,
                overdueColor,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyGoalCard(ThemeData theme, Color color, bool isDark) {
    final week = widget.week;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.1 : 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'WEEKLY GOAL',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: color,
                  ),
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
                color: Colors.amber.withValues(alpha: isDark ? 0.14 : 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.32)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.emoji_events_rounded,
                    size: 15,
                    color: isDark
                        ? const Color(0xFFFBBF24)
                        : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Milestone: ${week.milestone}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFF92400E),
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

  Widget _buildDayByDayPlan(
    ThemeData theme,
    List<WeekDayPlanItem> allPlans,
    bool isDark,
  ) {
    final headerColor = isDark
        ? const Color(0xFF38BDF8)
        : const Color(0xFF0369A1);

    final counts = <String, int>{
      'completed': allPlans
          .where((d) => d.status == WeekDayPlanStatus.completed)
          .length,
      'overdue': allPlans
          .where((d) => d.status == WeekDayPlanStatus.overdue)
          .length,
      'missed': allPlans
          .where((d) => d.status == WeekDayPlanStatus.missed)
          .length,
      'pending': allPlans
          .where(
            (d) =>
                d.status == WeekDayPlanStatus.pending ||
                d.status == WeekDayPlanStatus.inProgress ||
                d.status == WeekDayPlanStatus.partial,
          )
          .length,
      'upcoming': allPlans
          .where((d) => d.status == WeekDayPlanStatus.upcoming)
          .length,
    };

    final activeFilter =
        (_selectedDayFilter != 'all' && (counts[_selectedDayFilter] ?? 0) == 0)
        ? 'all'
        : _selectedDayFilter;

    final filtered = activeFilter == 'all'
        ? allPlans
        : allPlans.where((d) {
            final group = _DayStatusPalette.of(
              d.status,
              isDark: isDark,
            ).filterGroup;
            return group == activeFilter;
          }).toList();

    final nonZeroGroups = counts.entries.where((e) => e.value > 0).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 16,
                color: headerColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Daily Action Plan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: headerColor,
                  ),
                ),
              ),
              Flexible(
                flex: 0,
                child: ChipTag(
                  '${allPlans.length} days',
                  color: headerColor,
                ),
              ),
            ],
          ),
          if (nonZeroGroups.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _DayFilterChip(
                  label: 'All (${allPlans.length})',
                  selected: activeFilter == 'all',
                  color: headerColor,
                  isDark: isDark,
                  onTap: () => setState(() => _selectedDayFilter = 'all'),
                ),
                for (final g in nonZeroGroups)
                  _DayFilterChip(
                    label: '${_filterLabelFor(g.key)} (${g.value})',
                    selected: activeFilter == g.key,
                    color: _filterColorFor(g.key, isDark: isDark),
                    isDark: isDark,
                    onTap: () => setState(() => _selectedDayFilter = g.key),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          ...filtered.map(
            (day) => _DayPlanCard(
              day: day,
              isDark: isDark,
              onTap: widget.onDayTap != null ? () => widget.onDayTap!(day) : null,
            ),
          ),
        ],
      ),
    );
  }

  static String _filterLabelFor(String key) {
    switch (key) {
      case 'completed':
        return 'Completed';
      case 'overdue':
        return 'Overdue';
      case 'missed':
        return 'Missed';
      case 'pending':
        return 'Pending';
      case 'upcoming':
        return 'Upcoming';
      default:
        return key;
    }
  }

  static Color _filterColorFor(String key, {required bool isDark}) {
    switch (key) {
      case 'completed':
        return _DayStatusPalette.of(
          WeekDayPlanStatus.completed,
          isDark: isDark,
        ).color;
      case 'overdue':
        return _DayStatusPalette.of(
          WeekDayPlanStatus.overdue,
          isDark: isDark,
        ).color;
      case 'missed':
        return _DayStatusPalette.of(
          WeekDayPlanStatus.missed,
          isDark: isDark,
        ).color;
      case 'pending':
        return _DayStatusPalette.of(
          WeekDayPlanStatus.pending,
          isDark: isDark,
        ).color;
      default:
        return _DayStatusPalette.of(
          WeekDayPlanStatus.upcoming,
          isDark: isDark,
        ).color;
    }
  }

  Widget _buildFocusAreas(ThemeData theme, Color accentColor, bool isDark) {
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
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Focus Areas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: accentColor,
                  ),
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
                  color: accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.25),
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
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        fa,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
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

  Widget _buildTargetMetrics(ThemeData theme, bool isDark) {
    final metricColor = isDark
        ? const Color(0xFFFFB74D)
        : const Color(0xFFB45309);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 14, color: metricColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Target Metrics',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: metricColor,
                  ),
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
                  color: metricColor.withValues(alpha: isDark ? 0.12 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: metricColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$keyFormatted: ',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: metricColor,
                        ),
                      ),
                      TextSpan(
                        text: '${e.value}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildMotivationalNote(ThemeData theme, bool isDark) {
    final noteColor = isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            noteColor.withValues(alpha: isDark ? 0.14 : 0.1),
            noteColor.withValues(alpha: 0.03),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: noteColor.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.format_quote_rounded,
            size: 20,
            color: noteColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MOTIVATIONAL NOTE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: noteColor,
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

  Widget _buildScheduleProgressBar({
    required ThemeData theme,
    required Color color,
    required _DayTotals totals,
    required int completedCount,
    required int totalScheduled,
    required bool isDark,
  }) {
    final effectiveTotals = totals.scheduled > 0
        ? totals
        : _DayTotals(
            completed: completedCount,
            missed: widget.week.missedDays,
            overdue: widget.week.overdueDays,
            pending: (totalScheduled - completedCount - widget.week.missedDays)
                .clamp(0, totalScheduled),
            upcoming: 0,
            rest: 0,
          );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.25 : 0.45,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_available_rounded, size: 14, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Scheduled Days',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  '$completedCount / $totalScheduled Completed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _SegmentedDayBar(
            totals: effectiveTotals,
            isDark: isDark,
            height: 7,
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
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 12, color: color),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(a, style: theme.textTheme.bodySmall)),
            ],
          ),
        ),
      ),
    ];
  }
}

class _WeekMiniDayStrip extends StatelessWidget {
  final List<WeekDayPlanItem> plans;
  final bool isDark;

  const _WeekMiniDayStrip({required this.plans, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: plans.map((day) {
        final p = _DayStatusPalette.of(day.status, isDark: isDark);
        final letter = day.dayName.isNotEmpty
            ? day.dayName[0].toUpperCase()
            : '•';
        final isFilled = day.status == WeekDayPlanStatus.completed;
        final isEmphasized =
            day.isToday ||
            day.status == WeekDayPlanStatus.missed ||
            day.status == WeekDayPlanStatus.overdue ||
            day.status == WeekDayPlanStatus.pending;

        return Tooltip(
          message:
              '${day.dayName}${day.date != null ? ' (${DateFormat('MMM d').format(day.date!)})' : ''}: ${p.label}',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: isFilled
                  ? p.color.withValues(alpha: isDark ? 0.24 : 0.16)
                  : p.color.withValues(alpha: isDark ? 0.12 : 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: p.color.withValues(
                  alpha: day.isToday
                      ? 0.95
                      : (isEmphasized ? 0.55 : 0.28),
                ),
                width: day.isToday ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  letter,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: p.color,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(p.icon, size: 11, color: p.color),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DayFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _DayFilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: isDark ? 0.26 : 0.16)
              : color.withValues(alpha: isDark ? 0.08 : 0.05),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.75)
                : color.withValues(alpha: 0.24),
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _DayPlanCard extends StatelessWidget {
  final WeekDayPlanItem day;
  final bool isDark;
  final VoidCallback? onTap;

  const _DayPlanCard({
    required this.day,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = _DayStatusPalette.of(day.status, isDark: isDark);
    final dateStr = day.date != null
        ? DateFormat('MMM d').format(day.date!)
        : null;
    final hasPlan = day.planText != null && day.planText!.trim().isNotEmpty;
    final hasNote = day.note != null && day.note!.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: palette.color.withValues(alpha: isDark ? 0.1 : 0.055),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: palette.color.withValues(
            alpha: day.isToday ? 0.7 : (isDark ? 0.34 : 0.28),
          ),
          width: day.isToday ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Color-coded status spine
                  Container(width: 4, color: palette.color),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: palette.color.withValues(
                                    alpha: isDark ? 0.22 : 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  palette.icon,
                                  size: 14,
                                  color: palette.color,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      day.dayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    if (dateStr != null)
                                      Text(
                                        dateStr,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    if (day.isToday)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _DayStatusPalette.of(
                                            WeekDayPlanStatus.pending,
                                            isDark: isDark,
                                          ).color,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: const Text(
                                          'TODAY',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.4,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: ChipTag(
                                  palette.label,
                                  color: palette.color,
                                ),
                              ),
                            ],
                          ),
                          if (hasPlan) ...[
                            const SizedBox(height: 6),
                            Text(
                              day.planText!.trim(),
                              style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.38,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: day.status == WeekDayPlanStatus.restDay
                                      ? 0.65
                                      : 0.92,
                                ),
                              ),
                            ),
                          ],
                          if (hasNote ||
                              day.pointsEarned > 0 ||
                              day.penaltyPoints > 0 ||
                              day.progress > 0) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (hasNote)
                                  Text(
                                    day.note!.trim(),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color:
                                          day.status ==
                                                  WeekDayPlanStatus.missed ||
                                              day.status ==
                                                  WeekDayPlanStatus.overdue
                                          ? palette.color
                                          : theme.colorScheme.onSurfaceVariant,
                                      fontWeight:
                                          day.status ==
                                                  WeekDayPlanStatus.missed ||
                                              day.status ==
                                                  WeekDayPlanStatus.overdue
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                if (day.pointsEarned > 0)
                                  ChipTag(
                                    '+${day.pointsEarned} pts',
                                    color: _DayStatusPalette.of(
                                      WeekDayPlanStatus.completed,
                                      isDark: isDark,
                                    ).color,
                                  ),
                                if (day.penaltyPoints > 0)
                                  ChipTag(
                                    '-${day.penaltyPoints} pts',
                                    color: palette.color,
                                  ),
                                if (day.progress > 0 &&
                                    day.status != WeekDayPlanStatus.restDay)
                                  ChipTag(
                                    '${day.progress}%',
                                    color: palette.color,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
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
