// FILE: lib/features/personal/task_model/long_goal/models/long_goal_model.dart
// v3.0 — FULLY ALIGNED WITH BUSINESS RULES R1-R11
//
// CHANGELOG from v2.0:
// - Added typed insight classes: GoalInsights, WeeklyInsights, DayInsights (R3)
// - Changed Metadata.insights from List<dynamic> to GoalInsights? (R3)
// - Changed Weeks.weeklyInsights from List<dynamic> to WeeklyInsights? (R3)
// - Added DailyFeedbackEntry.dayInsights as DayInsights? (R3)
// - Added Weeks.weeklyPlan as WeeklyPlan? for detailed planning (R4)
// - Added WeekMetrics.totalScheduledDays computation support (R2)
// - All status enums now match R5/R9 exactly
// - Added TaskStack field to OverallStats for Blaze tier (R8)

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../shared_widgets/helper_widgets/section_view_data.dart';

export 'package:time_chart/reward_tags/reward_manager.dart'
    show RewardPackage, RewardTier, RewardColor;

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

Map<String, dynamic> _asMap(dynamic v) {
  if (v == null) return {};
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return Map<String, dynamic>.from(v);
  if (v is String && v.isNotEmpty) {
    try {
      final d = jsonDecode(v);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
  }
  return {};
}

dynamic _asRaw(dynamic v) {
  if (v == null) return null;
  if (v is Map || v is List) return v;
  if (v is String && v.isNotEmpty) {
    try {
      return jsonDecode(v);
    } catch (_) {}
  }
  return v;
}

List<T> _asList<T>(dynamic v, T Function(Map<String, dynamic>) fromJson) {
  final raw = _asRaw(v);
  if (raw is List) {
    return raw
        .map((e) => e is Map ? fromJson(Map<String, dynamic>.from(e)) : null)
        .whereType<T>()
        .toList();
  }
  if (raw is Map && raw.containsKey('items')) {
    final items = raw['items'];
    if (items is List) {
      return items
          .map((e) => e is Map ? fromJson(Map<String, dynamic>.from(e)) : null)
          .whereType<T>()
          .toList();
    }
  }
  return [];
}

List<String> _asStringList(dynamic v) {
  if (v == null) return [];
  if (v is List) return v.map((e) => e?.toString() ?? '').toList();
  return [];
}

int? _parseNullableInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) {
    final trimmed = v.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt();
  }
  return null;
}

double? _parseNullableDouble(dynamic v) {
  if (v == null) return null;
  if (v is double) return v;
  if (v is num) return v.toDouble();
  if (v is String) {
    final trimmed = v.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }
  return null;
}

bool? _parseNullableBool(dynamic v) {
  if (v == null) return null;
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final lower = v.trim().toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN MODEL
// ─────────────────────────────────────────────────────────────────────────────

class LongGoalModel {
  final String? id;
  final String? userId;
  final String? categoryId;
  final String? categoryType;
  final String? subTypes;
  final String? title;
  final Description? description;
  final Timeline? timeline;
  final Indicators? indicators;
  final WeeklyInfo? weeklyInfo;
  final Metadata? metadata;
  final Feedback? feedback;
  final LongGoalSocialInfo? socialInfo;
  final LongGoalShareInfo? shareInfo;
  final String? createdAt;
  final String? updatedAt;

  TaskLocationModel? get location => description?.location;

  const LongGoalModel({
    this.id,
    this.userId,
    this.categoryId,
    this.categoryType,
    this.subTypes,
    this.title,
    this.description,
    this.timeline,
    this.indicators,
    this.weeklyInfo,
    this.metadata,
    this.feedback,
    this.socialInfo,
    this.shareInfo,
    this.createdAt,
    this.updatedAt,
  });

  // R9: Goal status helpers
  String get goalId => id ?? '';
  bool get isActive => indicators?.status == 'in_progress';
  bool get isCompleted => indicators?.status == 'completed';
  bool get isOnHold =>
      indicators?.status == 'on_hold' || indicators?.status == 'paused';
  bool get isPending => indicators?.status == 'pending';
  bool get isUpcoming => indicators?.status == 'upcoming';
  bool get isMissed => indicators?.status == 'missed';

  bool get isOverdue {
    if (indicators?.status == 'overdue') return true;
    final end = timeline?.endDate;
    if (end == null || end.isEmpty) return false;
    final endDt = DateTime.tryParse(end);
    if (endDt == null) return false;
    final deadline = DateTime(
      endDt.year,
      endDt.month,
      endDt.day,
      23,
      59,
      59,
      999,
    );
    return DateTime.now().isAfter(deadline) && !isCompleted;
  }

  /// Completion deadline: calculated from goal endDate (or fallback to created date + 1 year)
  DateTime get completionDeadline {
    final end = timeline?.endDate;
    if (end != null && end.isNotEmpty) {
      final endDt = DateTime.tryParse(end);
      if (endDt != null) {
        return DateTime(endDt.year, endDt.month, endDt.day, 23, 59, 59, 999);
      }
    }
    final created =
        DateTime.tryParse(createdAt ?? '') ??
        DateTime.tryParse(timeline?.startDate ?? '') ??
        DateTime.now();
    return DateTime(
      created.year + 1,
      created.month,
      created.day,
      23,
      59,
      59,
      999,
    );
  }

  static const List<String> _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Returns canonical English weekday name ("Monday" .. "Sunday").
  static String weekdayName(int weekday) {
    if (weekday >= 1 && weekday <= 7) {
      return _weekdayNames[weekday - 1];
    }
    return '';
  }

  /// Parses an ISO date, `yyyy-MM-dd`, `yyyyMMdd`, or `day_Y_M_D` string into a
  /// timezone-stable local calendar date `(year, month, day)`.
  static DateTime? parseDateOnly(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 1. Prefer leading YYYY-MM-DD so calendar dates never shift across UTC offsets
    final isoPrefix = RegExp(
      r'^(\d{4})-(\d{1,2})-(\d{1,2})',
    ).firstMatch(trimmed);
    if (isoPrefix != null) {
      final y = int.tryParse(isoPrefix.group(1)!);
      final m = int.tryParse(isoPrefix.group(2)!);
      final d = int.tryParse(isoPrefix.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime(y, m, d);
      }
    }

    // 2. Compact dayId format "yyyyMMdd"
    final compact = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(trimmed);
    if (compact != null) {
      final y = int.tryParse(compact.group(1)!);
      final m = int.tryParse(compact.group(2)!);
      final d = int.tryParse(compact.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime(y, m, d);
      }
    }

    // 3. Reconcile dayId format "day_YYYY_M_D"
    final dayUnderscore = RegExp(
      r'^day_(\d{4})_(\d{1,2})_(\d{1,2})$',
    ).firstMatch(trimmed);
    if (dayUnderscore != null) {
      final y = int.tryParse(dayUnderscore.group(1)!);
      final m = int.tryParse(dayUnderscore.group(2)!);
      final d = int.tryParse(dayUnderscore.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime(y, m, d);
      }
    }

    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return null;
  }

  /// Formats a calendar date as `yyyy-MM-dd`.
  static String formatDateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Resolves the daily submission cutoff for [dayOnly]. When [endTimeStr] is
  /// absent/flexible, falls back to the end of that calendar day.
  static DateTime slotDeadlineForDate(DateTime dayOnly, String? endTimeStr) {
    final tod = TimePickerHelper.parseTimeString(endTimeStr);
    if (tod != null) {
      return DateTime(
        dayOnly.year,
        dayOnly.month,
        dayOnly.day,
        tod.hour,
        tod.minute,
      );
    }
    return DateTime(dayOnly.year, dayOnly.month, dayOnly.day, 23, 59, 59, 999);
  }

  /// True when [entry] represents actual user submission/completion rather than
  /// an auto-generated unsubmitted `overdue` / `missed` / `pending` placeholder.
  static bool hasRealFeedbackContent(DailyFeedbackEntry? entry) {
    if (entry == null) return false;
    final st = entry.metrics?.status?.trim().toLowerCase();
    if (st == 'completed' || entry.metrics?.isComplete == true) return true;
    if ((entry.content?.feedbackCount ?? 0) > 0) return true;
    if ((entry.content?.feedbackText?.trim().isNotEmpty ?? false)) return true;
    if ((entry.content?.keyLearnings?.isNotEmpty ?? false)) return true;
    if ((entry.content?.challengesFaced?.isNotEmpty ?? false)) return true;
    if ((entry.content?.mediaUrls?.isNotEmpty ?? false)) return true;
    return false;
  }

  /// Computes the daily overdue/missed penalty for [scheduledDate]:
  /// - While the goal is still within its completion window (`!isGoalEnded`),
  ///   each overdue day incurs -10 pts per overdue day (day 1 = -10, day 2 = -20, ...),
  ///   capped at a maximum of -100 pts per daily feedback.
  /// - Once the goal's endDate has passed without feedback (`isGoalEnded`),
  ///   the day permanently misses at the original -100 pts maximum penalty.
  static int calculateDailyOverduePenalty(
    DateTime scheduledDate, {
    required DateTime referenceNow,
    bool isGoalEnded = false,
  }) {
    if (isGoalEnded) return 100;
    final schedDay = DateTime(
      scheduledDate.year,
      scheduledDate.month,
      scheduledDate.day,
    );
    final refDay = DateTime(
      referenceNow.year,
      referenceNow.month,
      referenceNow.day,
    );
    final overdueDays = refDay.difference(schedDay).inDays + 1;
    return (overdueDays * 10).clamp(10, 100);
  }

  /// Finds the planned [Weeks] block covering [date].
  Weeks? weekForDate(DateTime date) {
    final weeks = weeklyInfo?.weeks ?? const <Weeks>[];
    if (weeks.isEmpty) return null;
    final target = DateTime(date.year, date.month, date.day);

    for (final w in weeks) {
      final wStart = parseDateOnly(w.startDate);
      final wEnd = parseDateOnly(w.endDate);
      if (wStart != null &&
          wEnd != null &&
          !target.isBefore(wStart) &&
          !target.isAfter(wEnd)) {
        return w;
      }
    }

    final goalStart = parseDateOnly(timeline?.startDate);
    if (goalStart != null) {
      final diff = target.difference(goalStart).inDays;
      final weekNum = diff < 0 ? 1 : (diff ~/ 7) + 1;
      for (final w in weeks) {
        if (w.weekNumber == weekNum) return w;
      }
    }

    return weeks.first;
  }

  static String? _breakdownTextForWeek(Weeks? week, String dayName) {
    final breakdown = week?.weeklyPlan?.dailyBreakdown;
    if (breakdown == null || breakdown.isEmpty) return null;
    final lower = dayName.trim().toLowerCase();
    final short = lower.length >= 3 ? lower.substring(0, 3) : lower;
    for (final entry in breakdown.entries) {
      final k = entry.key.trim().toLowerCase();
      if ((k == lower || k == short) && entry.value.trim().isNotEmpty) {
        return entry.value.trim();
      }
    }
    return null;
  }

  /// Resolves the scheduled daily task action text for [date] from the week's
  /// `dailyBreakdown`, falling back to `weeklyGoal` or goal title/hours.
  String? dailyTaskForDate(DateTime date) {
    final week = weekForDate(date);
    final dayName = weekdayName(date.weekday);
    final breakdownText = _breakdownTextForWeek(week, dayName);
    if (breakdownText != null) return breakdownText;
    final milestone = week?.weeklyPlan?.milestone?.trim();
    final weeklyGoal = week?.weeklyGoal?.trim();
    if (weeklyGoal != null && weeklyGoal.isNotEmpty) {
      return weeklyGoal;
    }
    if (milestone != null && milestone.isNotEmpty) {
      return milestone;
    }
    final hrs = timeline?.hoursPerDay ?? 0;
    if (hrs > 0 && (title?.trim().isNotEmpty ?? false)) {
      return '${title!.trim()} (${hrs}h daily session)';
    }
    return title?.trim().isNotEmpty == true ? title!.trim() : null;
  }

  ({Map<String, DailyFeedbackEntry> byDate, List<DailyFeedbackEntry> unkeyed})
  _indexPersistedFeedback() {
    // Index persisted entries by normalized date key (preferring real entries
    // over unsubmitted placeholders if both exist for the same day).
    final persistedByDate = <String, DailyFeedbackEntry>{};
    final unkeyedEntries = <DailyFeedbackEntry>[];

    for (final wLog in feedback?.weeklyLogs ?? const <WeeklyLog>[]) {
      for (final d in wLog.dailyFeedbacks ?? const <DailyFeedbackEntry>[]) {
        DateTime? parsed =
            parseDateOnly(d.scheduledDate) ??
            parseDateOnly(d.feedbackDate) ??
            parseDateOnly(d.dayId);
        if (parsed == null && d.dayId != null) {
          final offset = int.tryParse(d.dayId!.trim().replaceFirst('day_', ''));
          if (offset != null) {
            final matchingWeek = weeklyInfo?.weeks
                ?.where(
                  (w) =>
                      w.weekId == wLog.weekId ||
                      w.weekNumber == wLog.weekNumber,
                )
                .firstOrNull;
            final ws = parseDateOnly(
              matchingWeek?.startDate ?? timeline?.startDate,
            );
            if (ws != null) {
              parsed = DateTime(ws.year, ws.month, ws.day + offset);
            }
          }
        }
        if (parsed == null) {
          unkeyedEntries.add(d);
          continue;
        }
        final key = formatDateKey(parsed);
        final prev = persistedByDate[key];
        if (prev == null ||
            (!hasRealFeedbackContent(prev) && hasRealFeedbackContent(d))) {
          persistedByDate[key] = d;
        }
      }
    }
    return (byDate: persistedByDate, unkeyed: unkeyedEntries);
  }

  ({DateTime? start, DateTime? end}) _resolveWeekRange(Weeks week) {
    var wStart = parseDateOnly(week.startDate);
    var wEnd = parseDateOnly(week.endDate);
    final goalStart = parseDateOnly(timeline?.startDate);
    final goalEnd = parseDateOnly(timeline?.endDate);

    if (wStart == null && goalStart != null && (week.weekNumber ?? 0) > 0) {
      wStart = DateTime(
        goalStart.year,
        goalStart.month,
        goalStart.day + ((week.weekNumber! - 1) * 7),
      );
    }
    if (wStart != null && wEnd == null) {
      wEnd = DateTime(wStart.year, wStart.month, wStart.day + 6);
      if (goalEnd != null && wEnd.isAfter(goalEnd)) {
        wEnd = goalEnd;
      }
    } else if (wEnd != null && wStart == null) {
      wStart = DateTime(wEnd.year, wEnd.month, wEnd.day - 6);
      if (goalStart != null && wStart.isBefore(goalStart)) {
        wStart = goalStart;
      }
    }
    return (start: wStart, end: wEnd);
  }

  static WeekDayPlanStatus _statusForRealFeedback(DailyFeedbackEntry entry) {
    final raw = (entry.metrics?.status ?? '').trim().toLowerCase();
    if (raw == 'skipped') return WeekDayPlanStatus.skipped;
    if (raw == 'in_progress' || raw == 'inprogress') {
      return WeekDayPlanStatus.inProgress;
    }
    if (raw == 'partial' ||
        (entry.metrics?.isComplete == false &&
            (entry.metrics?.progress ?? 0) > 0 &&
            raw != 'completed')) {
      return WeekDayPlanStatus.partial;
    }
    return WeekDayPlanStatus.completed;
  }

  static String? _truncateSnippet(String? raw, {int maxChars = 72}) {
    if (raw == null) return null;
    final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return null;
    if (clean.length <= maxChars) return clean;
    return '${clean.substring(0, maxChars - 1)}…';
  }

  /// Builds day-by-day plan and completion status items for [week], combining
  /// `weekly_plan.daily_breakdown`, schedule working days, and feedback logs.
  List<WeekDayPlanItem> buildWeekDayPlans(
    Weeks week, {
    DateTime? now,
    Map<String, DailyFeedbackEntry>? indexedByDate,
  }) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final persistedByDate = indexedByDate ?? _indexPersistedFeedback().byDate;

    final endOnly = parseDateOnly(timeline?.endDate);
    final endOfGoal = endOnly != null
        ? DateTime(endOnly.year, endOnly.month, endOnly.day, 23, 59, 59, 999)
        : null;
    final isGoalEnded = endOfGoal != null && refNow.isAfter(endOfGoal);

    final range = _resolveWeekRange(week);
    final wStart = range.start;
    final wEnd = range.end;

    if (wStart == null || wEnd == null || wStart.isAfter(wEnd)) {
      // Date-less fallback: build items from dailyBreakdown keys ordered Mon-Sun
      const order = {
        'monday': 1,
        'tuesday': 2,
        'wednesday': 3,
        'thursday': 4,
        'friday': 5,
        'saturday': 6,
        'sunday': 7,
      };
      final entries =
          (week.weeklyPlan?.dailyBreakdown ?? const <String, String>{}).entries
              .toList()
            ..sort((a, b) {
              final oa = order[a.key.trim().toLowerCase()] ?? 99;
              final ob = order[b.key.trim().toLowerCase()] ?? 99;
              return oa.compareTo(ob);
            });
      final defaultStatus = week.isCompleted == true
          ? WeekDayPlanStatus.completed
          : WeekDayPlanStatus.upcoming;
      return entries
          .map(
            (e) => WeekDayPlanItem(
              dayName: e.key.trim(),
              status: defaultStatus,
              planText: e.value.trim(),
              progress: defaultStatus == WeekDayPlanStatus.completed ? 100 : 0,
            ),
          )
          .toList();
    }

    // Detect if this week has any persisted feedback entries in range or matching week log
    bool weekHasPersistedEntries = false;
    for (final wl in feedback?.weeklyLogs ?? const <WeeklyLog>[]) {
      if ((wl.weekId != null && wl.weekId == week.weekId) ||
          (wl.weekNumber != null && wl.weekNumber == week.weekNumber)) {
        if ((wl.dailyFeedbacks ?? const <DailyFeedbackEntry>[]).isNotEmpty) {
          weekHasPersistedEntries = true;
          break;
        }
      }
    }
    if (!weekHasPersistedEntries) {
      var probe = wStart;
      var probeGuard = 0;
      while (!probe.isAfter(wEnd) && probeGuard < 31) {
        probeGuard++;
        if (persistedByDate.containsKey(formatDateKey(probe))) {
          weekHasPersistedEntries = true;
          break;
        }
        probe = DateTime(probe.year, probe.month, probe.day + 1);
      }
    }

    final m = week.metrics;
    final syntheticCompletedWeek =
        !weekHasPersistedEntries &&
        week.isCompleted == true &&
        (m?.missedDays ?? 0) == 0 &&
        (m?.totalScheduledDays ?? 0) > 0 &&
        (m?.completedDays ?? 0) >= (m?.totalScheduledDays ?? 0);

    final items = <WeekDayPlanItem>[];
    var cursor = wStart;
    var guard = 0;
    final dueTimeFormatted = timeline?.dailyTimeSlot?.endTime != null
        ? TimePickerHelper.formatTimeString(timeline!.dailyTimeSlot!.endTime)
        : '';

    while (!cursor.isAfter(wEnd) && guard < 31) {
      guard++;
      final key = formatDateKey(cursor);
      final dayName = weekdayName(cursor.weekday);
      final isToday = cursor == today;
      final scheduled = isDateScheduled(cursor);
      final persisted = persistedByDate[key];
      final hasReal = hasRealFeedbackContent(persisted);
      final customPlan = _breakdownTextForWeek(week, dayName);
      final fallbackTask = scheduled
          ? (week.weeklyGoal?.trim().isNotEmpty == true
                ? week.weeklyGoal!.trim()
                : (title?.trim().isNotEmpty == true ? title!.trim() : null))
          : null;
      final planText = customPlan ?? fallbackTask;

      if (hasReal && persisted != null) {
        final st = _statusForRealFeedback(persisted);
        final earned = persisted.metrics?.pointsEarned ?? 0;
        final penalty = persisted.metrics?.penaltyPoints ?? 0;
        final prog =
            (persisted.metrics?.progress ??
                    (st == WeekDayPlanStatus.completed ? 100 : 0))
                .clamp(0, 100);
        final fbSnippet = _truncateSnippet(persisted.content?.feedbackText);
        final note =
            fbSnippet ??
            (penalty > 0
                ? 'Late submission · -$penalty pts'
                : (st == WeekDayPlanStatus.completed
                      ? 'Completed on schedule'
                      : null));
        items.add(
          WeekDayPlanItem(
            dayName: dayName,
            date: cursor,
            status: st,
            planText: planText,
            note: note,
            pointsEarned: earned,
            penaltyPoints: penalty,
            progress: prog,
            isToday: isToday,
            isScheduled: scheduled,
          ),
        );
      } else if (!scheduled) {
        final explicitSt = persisted?.metrics?.status?.trim().toLowerCase();
        final st = switch (explicitSt) {
          'missed' || 'failed' => WeekDayPlanStatus.missed,
          'overdue' => WeekDayPlanStatus.overdue,
          'skipped' => WeekDayPlanStatus.skipped,
          _ => WeekDayPlanStatus.restDay,
        };
        items.add(
          WeekDayPlanItem(
            dayName: dayName,
            date: cursor,
            status: st,
            planText: planText,
            note: customPlan != null ? null : 'Rest / off day',
            penaltyPoints: persisted?.metrics?.penaltyPoints ?? 0,
            isToday: isToday,
            isScheduled: false,
          ),
        );
      } else {
        final explicitSt = persisted?.metrics?.status?.trim().toLowerCase();
        final deadline = slotDeadlineForDate(
          cursor,
          timeline?.dailyTimeSlot?.endTime,
        );
        final hasSlotEnded = refNow.isAfter(deadline);

        if (explicitSt == 'skipped') {
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: WeekDayPlanStatus.skipped,
              planText: planText,
              note: 'Day skipped',
              isToday: isToday,
              isScheduled: true,
            ),
          );
        } else if (explicitSt == 'missed' || explicitSt == 'failed') {
          final penalty = persisted?.metrics?.penaltyPoints ?? 100;
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: WeekDayPlanStatus.missed,
              planText: planText,
              note: 'Missed · -$penalty pts',
              penaltyPoints: penalty,
              isToday: isToday,
              isScheduled: true,
            ),
          );
        } else if (syntheticCompletedWeek) {
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: WeekDayPlanStatus.completed,
              planText: planText,
              note: 'Week completed',
              progress: 100,
              isToday: isToday,
              isScheduled: true,
            ),
          );
        } else if (isGoalEnded &&
            (cursor.isBefore(today) || isToday || hasSlotEnded)) {
          final penalty = persisted?.metrics?.penaltyPoints ?? 100;
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: WeekDayPlanStatus.missed,
              planText: planText,
              note: 'Missed · Goal ended (-$penalty pts)',
              penaltyPoints: penalty,
              isToday: isToday,
              isScheduled: true,
            ),
          );
        } else if (cursor.isBefore(today) || (isToday && hasSlotEnded)) {
          final penalty =
              persisted?.metrics?.penaltyPoints ??
              calculateDailyOverduePenalty(
                cursor,
                referenceNow: refNow,
                isGoalEnded: isGoalEnded,
              );
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: WeekDayPlanStatus.overdue,
              planText: planText,
              note: 'Overdue · -$penalty pts (late submit available)',
              penaltyPoints: penalty,
              isToday: isToday,
              isScheduled: true,
            ),
          );
        } else if (isToday) {
          final partialProg = (persisted?.metrics?.progress ?? 0).clamp(0, 100);
          final isPartial =
              explicitSt == 'in_progress' ||
              explicitSt == 'inprogress' ||
              explicitSt == 'partial' ||
              partialProg > 0;
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: isPartial
                  ? WeekDayPlanStatus.inProgress
                  : WeekDayPlanStatus.pending,
              planText: planText,
              note: dueTimeFormatted.isNotEmpty
                  ? 'Pending today · due by $dueTimeFormatted'
                  : 'Pending today',
              progress: partialProg,
              isToday: true,
              isScheduled: true,
            ),
          );
        } else {
          items.add(
            WeekDayPlanItem(
              dayName: dayName,
              date: cursor,
              status: WeekDayPlanStatus.upcoming,
              planText: planText,
              note: 'Upcoming scheduled session',
              isToday: false,
              isScheduled: true,
            ),
          );
        }
      }

      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }

    return items;
  }

  /// Maps all weeks of this goal into [WeekViewData] objects enriched with
  /// day-by-day plan & completion states for [WeeklyInfoSection].
  List<WeekViewData> buildWeekViewDataList({DateTime? now}) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final endOnly = parseDateOnly(timeline?.endDate);
    final endOfGoal = endOnly != null
        ? DateTime(endOnly.year, endOnly.month, endOnly.day, 23, 59, 59, 999)
        : null;
    final indexed = _indexPersistedFeedback();
    final weeks = weeklyInfo?.weeks ?? const <Weeks>[];

    if (weeks.isNotEmpty) {
      return weeks.map((w) {
        final m = w.metrics;
        final wp = w.weeklyPlan;
        final wi = w.weeklyInsights;
        final range = _resolveWeekRange(w);
        final wStart = range.start;
        final wEnd = range.end;
        final isWeekPast =
            wEnd != null &&
            refNow.isAfter(
              DateTime(
                wEnd.year,
                wEnd.month,
                wEnd.day,
                23,
                59,
                59,
                999,
              ).add(const Duration(days: 1)),
            );
        final isGoalPast = endOfGoal != null && refNow.isAfter(endOfGoal);
        final isLocked = (w.isCompleted == true) || isWeekPast || isGoalPast;

        final inDateRange =
            wStart != null &&
            wEnd != null &&
            !today.isBefore(wStart) &&
            !today.isAfter(wEnd);
        final curTag = weeklyInfo?.currentWeek?.trim().toLowerCase();
        final matchesTag =
            curTag != null &&
            curTag.isNotEmpty &&
            (curTag == w.weekId?.trim().toLowerCase() ||
                (w.weekNumber != null &&
                    (curTag == 'week_${w.weekNumber}' ||
                        curTag == '${w.weekNumber}' ||
                        curTag == 'week ${w.weekNumber}')));
        final isCurrentWeek = inDateRange || (wStart == null && matchesTag);

        final dayPlans = buildWeekDayPlans(
          w,
          now: refNow,
          indexedByDate: indexed.byDate,
        );
        final scheduledPlans = dayPlans.where((d) => d.isScheduled).toList();
        final calcCompleted = scheduledPlans
            .where((d) => d.status == WeekDayPlanStatus.completed)
            .length;
        final calcMissed = scheduledPlans
            .where((d) => d.status == WeekDayPlanStatus.missed)
            .length;
        final calcOverdue = scheduledPlans
            .where((d) => d.status == WeekDayPlanStatus.overdue)
            .length;
        final calcPending = scheduledPlans
            .where(
              (d) =>
                  d.status == WeekDayPlanStatus.pending ||
                  d.status == WeekDayPlanStatus.inProgress ||
                  d.status == WeekDayPlanStatus.partial ||
                  d.status == WeekDayPlanStatus.upcoming,
            )
            .length;

        final derivedPendingDates = scheduledPlans
            .where(
              (d) =>
                  d.date != null &&
                  (d.status == WeekDayPlanStatus.pending ||
                      d.status == WeekDayPlanStatus.overdue ||
                      d.status == WeekDayPlanStatus.inProgress ||
                      d.status == WeekDayPlanStatus.partial),
            )
            .map((d) => formatDateKey(d.date!))
            .toList();

        final totalScheduled = (m?.totalScheduledDays ?? 0) > 0
            ? m!.totalScheduledDays!
            : scheduledPlans.length;
        final completedCount = scheduledPlans.isNotEmpty
            ? calcCompleted
            : (m?.completedDays ?? 0);
        final missedCount = scheduledPlans.isNotEmpty
            ? calcMissed
            : (m?.missedDays ?? 0);
        final pendingCount = scheduledPlans.isNotEmpty
            ? calcPending
            : (m?.pendingDays ?? 0);
        final progress = (m?.progress ?? 0) > 0
            ? m!.progress!
            : (totalScheduled > 0
                  ? ((completedCount / totalScheduled) * 100).round().clamp(
                      0,
                      100,
                    )
                  : 0);

        return WeekViewData(
          weekLabel: w.weekNumber != null ? 'Week ${w.weekNumber}' : 'Week',
          weekNumber: w.weekNumber ?? 0,
          startDate: wStart,
          endDate: wEnd,
          isCompleted: w.isCompleted == true,
          isLocked: isLocked,
          isCurrentWeek: isCurrentWeek,
          mood: w.mood,
          goalText: w.weeklyGoal,
          milestone: wp?.milestone,
          focusAreas: wp?.focusAreas ?? const [],
          dailyBreakdown: wp?.dailyBreakdown ?? const {},
          dayPlans: dayPlans,
          targetMetrics: wp?.targetMetrics ?? const {},
          motivationalNote: wp?.motivationalNote,
          bestDay: wi?.patterns?.bestDay,
          challengingDay: wi?.patterns?.challengingDay,
          progress: progress,
          pointsEarned: m?.pointsEarned ?? 0,
          penaltyPoints: m?.penaltyPoints ?? 0,
          netPoints: m?.netPoints ?? 0,
          rating: m?.rating ?? 0.0,
          completedDays: completedCount,
          missedDays: missedCount,
          overdueDays: calcOverdue,
          pendingDays: pendingCount,
          totalScheduledDays: totalScheduled,
          streakDays: m?.streakDays ?? 0,
          consistencyPercentage: m?.consistencyPercentage ?? 0,
          pendingDates: (m?.pendingDates?.isNotEmpty ?? false)
              ? m!.pendingDates!
              : derivedPendingDates,
          strengths: wi?.strengths ?? const [],
          recommendations: wi?.recommendations ?? const [],
          areasForImprovement: wi?.areasForImprovement ?? const [],
          achievements: wi?.achievements ?? const [],
          isVisibleToPublic: m?.isVisibleToPublic ?? true,
        );
      }).toList();
    }

    // Fallback if weeklyInfo is missing but we have feedback weeklyLogs
    if (feedback?.weeklyLogs?.isNotEmpty ?? false) {
      return feedback!.weeklyLogs!.map((wl) {
        final entries = wl.dailyFeedbacks ?? const <DailyFeedbackEntry>[];
        final dayPlans = <WeekDayPlanItem>[];
        for (final d in entries) {
          final parsed =
              parseDateOnly(d.scheduledDate) ??
              parseDateOnly(d.feedbackDate) ??
              parseDateOnly(d.dayId);
          final hasReal = hasRealFeedbackContent(d);
          final rawSt = (d.metrics?.status ?? '').trim().toLowerCase();
          final st = hasReal
              ? _statusForRealFeedback(d)
              : switch (rawSt) {
                  'missed' || 'failed' => WeekDayPlanStatus.missed,
                  'overdue' => WeekDayPlanStatus.overdue,
                  'skipped' => WeekDayPlanStatus.skipped,
                  _ => WeekDayPlanStatus.pending,
                };
          dayPlans.add(
            WeekDayPlanItem(
              dayName:
                  d.dayOfWeek ??
                  (parsed != null ? weekdayName(parsed.weekday) : 'Day'),
              date: parsed,
              status: st,
              planText: parsed != null ? dailyTaskForDate(parsed) : null,
              note: _truncateSnippet(d.content?.feedbackText),
              pointsEarned: d.metrics?.pointsEarned ?? 0,
              penaltyPoints: d.metrics?.penaltyPoints ?? 0,
              progress: (d.metrics?.progress ?? 0).clamp(0, 100),
              isToday: parsed == today,
              isScheduled: true,
            ),
          );
        }
        return WeekViewData(
          weekLabel: wl.weekNumber != null ? 'Week ${wl.weekNumber}' : 'Week',
          weekNumber: wl.weekNumber ?? 0,
          dayPlans: dayPlans,
          completedDays: dayPlans
              .where((d) => d.status == WeekDayPlanStatus.completed)
              .length,
          missedDays: dayPlans
              .where((d) => d.status == WeekDayPlanStatus.missed)
              .length,
          overdueDays: dayPlans
              .where((d) => d.status == WeekDayPlanStatus.overdue)
              .length,
          pendingDays: dayPlans
              .where((d) => d.status == WeekDayPlanStatus.pending)
              .length,
          totalScheduledDays: dayPlans.length,
        );
      }).toList();
    }

    return const [];
  }

  /// Builds the full list of [FeedbackEntryViewData] cards for this goal up to
  /// [now], combining persisted entries with synthesized past-due/missed/today
  /// scheduled entries so every past scheduled date and its daily task & penalty
  /// is visible in `FeedbackSection`.
  List<FeedbackEntryViewData> buildFeedbackEntries({DateTime? now}) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);

    final indexed = _indexPersistedFeedback();
    final persistedByDate = indexed.byDate;
    final unkeyedEntries = indexed.unkeyed;

    final startOnly = parseDateOnly(timeline?.startDate);
    final endOnly = parseDateOnly(timeline?.endDate);
    final endOfGoal = endOnly != null
        ? DateTime(endOnly.year, endOnly.month, endOnly.day, 23, 59, 59, 999)
        : null;
    final isGoalEnded = endOfGoal != null && refNow.isAfter(endOfGoal);

    final result = <FeedbackEntryViewData>[];
    final consumedKeys = <String>{};

    String resolveMediaType(MediaUrl mu) {
      final t = (mu.type ?? '').trim().toLowerCase();
      final lowerUrl = (mu.url ?? '').toLowerCase();
      if (lowerUrl.contains('.pdf') || t == 'pdf' || t == 'document') {
        return 'document';
      }
      if (t.isNotEmpty) return t;
      if (lowerUrl.endsWith('.mp4') ||
          lowerUrl.endsWith('.mov') ||
          lowerUrl.endsWith('.webm')) {
        return 'video';
      }
      if (lowerUrl.endsWith('.mp3') ||
          lowerUrl.endsWith('.wav') ||
          lowerUrl.endsWith('.m4a')) {
        return 'audio';
      }
      return 'image';
    }

    FeedbackEntryViewData mapPersisted(
      DailyFeedbackEntry d,
      DateTime? dateOnly, {
      required String statusOverride,
      required int penaltyOverride,
      required int netOverride,
      required String? reasonOverride,
      required int feedbackCountOverride,
    }) {
      final c = d.content;
      final m = d.metrics;
      final di = d.dayInsights;
      final displayDate =
          dateOnly ??
          parseDateOnly(d.scheduledDate) ??
          parseDateOnly(d.feedbackDate) ??
          parseDateOnly(d.dayId);
      final taskDate = dateOnly ?? displayDate;
      final earned = m?.pointsEarned ?? 0;
      final breakdown = <String, int>{};
      if (earned > 0) breakdown['Earned'] = earned;
      if (penaltyOverride > 0) breakdown['Penalty'] = -penaltyOverride;
      final p = di?.patterns;
      final metaSignals = <String, String>{};
      if ((p?.energyLevel ?? '').isNotEmpty) {
        metaSignals['Energy'] = p!.energyLevel!;
      }
      if ((p?.completionTime ?? '').isNotEmpty) {
        metaSignals['Completed At'] = p!.completionTime!;
      }
      if ((p?.perceivedDifficulty ?? '').isNotEmpty) {
        metaSignals['Difficulty'] = p!.perceivedDifficulty!;
      }
      if ((p?.weatherConditions ?? '').isNotEmpty) {
        metaSignals['Conditions'] = p!.weatherConditions!;
      }
      final submittedAt = d.feedbackDate != null
          ? DateTime.tryParse(d.feedbackDate!)?.toLocal()
          : null;
      return FeedbackEntryViewData(
        date: displayDate,
        submittedAt: submittedAt,
        feedbackNumber: d.dayId,
        dayOfWeek:
            d.dayOfWeek ??
            (taskDate != null ? weekdayName(taskDate.weekday) : null),
        dailyTask: taskDate != null ? dailyTaskForDate(taskDate) : null,
        feedbackText: c?.feedbackText ?? '',
        keyLearnings: c?.keyLearnings ?? const [],
        challengesFaced: c?.challengesFaced ?? const [],
        media: (c?.mediaUrls ?? const <MediaUrl>[])
            .map(
              (mu) => FeedbackMediaViewData(
                type: resolveMediaType(mu),
                url: mu.url ?? '',
              ),
            )
            .where((mu) => mu.url.isNotEmpty)
            .toList(),
        progress: m?.progress ?? 0,
        pointsEarned: earned,
        netPoints: netOverride,
        penaltyPoints: penaltyOverride,
        penaltyReason: reasonOverride,
        rating: m?.rating ?? 0.0,
        timeSpentHours: m?.timeSpentHours ?? 0.0,
        status: statusOverride,
        isOnTime: d.isOnTime,
        submissionDelayMinutes: d.submissionDelayMinutes,
        submissionQuality: m?.submissionQuality,
        aiVerified: m?.submissionQuality == null
            ? null
            : m!.submissionQuality != 'insufficient' &&
                  m.submissionQuality != 'verified:fail',
        aiFeedback: di?.milestoneAlert,
        specialRecognition: di?.milestoneAlert,
        performanceScore: di?.performanceScore,
        comparedToPlan: di?.comparedToPlan,
        pointsBreakdown: breakdown,
        insightsMetadata: metaSignals,
        feedbackCount: feedbackCountOverride,
        strengths: di?.strengths ?? const [],
        recommendations: di?.recommendations ?? const [],
        areasForImprovement: di?.areasForImprovement ?? const [],
        tomorrowFocus: di?.tomorrowFocus,
        isVisibleToPublic: m?.isVisibleToPublic ?? true,
      );
    }

    if (startOnly != null && endOnly != null && !startOnly.isAfter(endOnly)) {
      final scanLimit = endOnly.isBefore(today) ? endOnly : today;
      var cursor = startOnly;
      while (!cursor.isAfter(scanLimit)) {
        final key = formatDateKey(cursor);
        final persisted = persistedByDate[key];
        final scheduled = isDateScheduled(cursor);

        if (persisted != null && hasRealFeedbackContent(persisted)) {
          consumedKeys.add(key);
          final m = persisted.metrics;
          final rawStatus = (m?.status ?? 'completed').toLowerCase();
          final normStatus =
              rawStatus == 'inprogress' || rawStatus == 'in_progress'
              ? 'pending'
              : rawStatus;
          final p = m?.penaltyPoints ?? 0;
          final e = m?.pointsEarned ?? 0;
          final n = m?.netPoints ?? (e - p);
          final reason =
              m?.penaltyReason ??
              (p > 0 ? 'Late submission after scheduled window' : null);
          result.add(
            mapPersisted(
              persisted,
              cursor,
              statusOverride: normStatus,
              penaltyOverride: p,
              netOverride: n,
              reasonOverride: reason,
              feedbackCountOverride: persisted.content?.feedbackCount ?? 1,
            ),
          );
        } else if (scheduled || persisted != null) {
          if (persisted != null) consumedKeys.add(key);
          final deadline = slotDeadlineForDate(
            cursor,
            timeline?.dailyTimeSlot?.endTime,
          );
          final hasSlotEnded = refNow.isAfter(deadline);

          if (hasSlotEnded) {
            final status = isGoalEnded ? 'missed' : 'overdue';
            final computedPenalty = calculateDailyOverduePenalty(
              cursor,
              referenceNow: refNow,
              isGoalEnded: isGoalEnded,
            );
            final persistedPenalty = persisted?.metrics?.penaltyPoints ?? 0;
            final penalty = isGoalEnded
                ? 100
                : (persistedPenalty > computedPenalty
                      ? persistedPenalty.clamp(0, 100)
                      : computedPenalty);
            final overdueDays = (penalty ~/ 10).clamp(1, 10);
            final reason = isGoalEnded
                ? 'Missed — goal period ended without feedback (-100 pts)'
                : 'Overdue ($overdueDays day${overdueDays > 1 ? 's' : ''}) — -$penalty pts (-10 pts/day, max -100)';
            if (persisted != null) {
              result.add(
                mapPersisted(
                  persisted,
                  cursor,
                  statusOverride: status,
                  penaltyOverride: penalty,
                  netOverride: -penalty,
                  reasonOverride: reason,
                  feedbackCountOverride: 0,
                ),
              );
            } else {
              result.add(
                FeedbackEntryViewData(
                  date: cursor,
                  feedbackNumber: formatDateKey(cursor),
                  dayOfWeek: weekdayName(cursor.weekday),
                  dailyTask: dailyTaskForDate(cursor),
                  feedbackText: '',
                  progress: 0,
                  pointsEarned: 0,
                  penaltyPoints: penalty,
                  netPoints: -penalty,
                  penaltyReason: reason,
                  rating: 0.0,
                  status: status,
                  isOnTime: false,
                  submissionQuality: 'insufficient',
                  pointsBreakdown: {
                    isGoalEnded ? 'Missed Penalty' : 'Overdue Penalty':
                        -penalty,
                  },
                  feedbackCount: 0,
                ),
              );
            }
          } else if (cursor == today && !isGoalEnded) {
            // Today's active scheduled task (window has not ended yet)
            result.add(
              FeedbackEntryViewData(
                date: cursor,
                dayOfWeek: weekdayName(cursor.weekday),
                dailyTask: dailyTaskForDate(cursor),
                feedbackText: '',
                progress: persisted?.metrics?.progress ?? 0,
                pointsEarned: persisted?.metrics?.pointsEarned ?? 0,
                penaltyPoints: 0,
                netPoints: persisted?.metrics?.netPoints ?? 0,
                rating: persisted?.metrics?.rating ?? 0.0,
                status: 'pending',
                feedbackCount: 0,
              ),
            );
          }
        }

        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
    }

    // Preserve any remaining persisted entries (e.g., goals missing timeline bounds
    // or feedback logged on non-working days)
    for (final entry in persistedByDate.entries) {
      if (consumedKeys.contains(entry.key)) continue;
      final d = entry.value;
      final parsed = parseDateOnly(entry.key);
      final m = d.metrics;
      final p = m?.penaltyPoints ?? 0;
      final e = m?.pointsEarned ?? 0;
      final isReal = hasRealFeedbackContent(d);
      result.add(
        mapPersisted(
          d,
          parsed,
          statusOverride: (m?.status ?? (isReal ? 'completed' : 'overdue'))
              .toLowerCase(),
          penaltyOverride: p,
          netOverride: m?.netPoints ?? (e - p),
          reasonOverride: m?.penaltyReason,
          feedbackCountOverride: isReal ? (d.content?.feedbackCount ?? 1) : 0,
        ),
      );
    }

    for (final d in unkeyedEntries) {
      final m = d.metrics;
      final p = m?.penaltyPoints ?? 0;
      final e = m?.pointsEarned ?? 0;
      final isReal = hasRealFeedbackContent(d);
      result.add(
        mapPersisted(
          d,
          null,
          statusOverride: (m?.status ?? (isReal ? 'completed' : 'pending'))
              .toLowerCase(),
          penaltyOverride: p,
          netOverride: m?.netPoints ?? (e - p),
          reasonOverride: m?.penaltyReason,
          feedbackCountOverride: isReal ? (d.content?.feedbackCount ?? 1) : 0,
        ),
      );
    }

    result.sort((a, b) {
      if (a.date == null && b.date == null) return 0;
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!);
    });

    return result;
  }

  /// Calculates status for the long goal based on the strict startDate to endDate lifecycle.
  String calculateStatus({DateTime? now}) {
    return calculateGoalStatus(
      startDate: timeline?.startDate != null
          ? DateTime.tryParse(timeline!.startDate!)
          : null,
      endDate: timeline?.endDate != null
          ? DateTime.tryParse(timeline!.endDate!)
          : null,
      createdDate: DateTime.tryParse(createdAt ?? '') ?? DateTime.now(),
      totalScheduledDays: metadata?.overallStats?.totalScheduledDays ?? 0,
      totalCompletedDays: metadata?.overallStats?.totalCompletedDays ?? 0,
      avgProgress: (metadata?.overallStats?.totalProgress ?? 0).toInt(),
      avgRating: metadata?.overallStats?.averageRating ?? 0.0,
      completionRate: (metadata?.overallStats?.completionRate ?? 0).toInt(),
      currentStatus: indicators?.status,
      now: now,
    );
  }

  static String calculateGoalStatus({
    required DateTime? startDate,
    required DateTime? endDate,
    required DateTime createdDate,
    required int totalScheduledDays,
    required int totalCompletedDays,
    required int avgProgress,
    required double avgRating,
    required int completionRate,
    String? currentStatus,
    DateTime? now,
  }) {
    if (currentStatus != null) {
      final normalized = currentStatus.toLowerCase();
      const statusOverrides = ['cancelled', 'skipped', 'on_hold', 'paused'];
      if (statusOverrides.contains(normalized)) {
        return currentStatus;
      }
    }

    final currentTime = now ?? DateTime.now();

    // 1. Goal end check (strict startDate to endDate)
    if (endDate != null) {
      final endOfTask = DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        23,
        59,
        59,
        999,
      );
      if (currentTime.isAfter(endOfTask)) {
        final allDone =
            totalScheduledDays > 0 && totalCompletedDays >= totalScheduledDays;
        final meetsThresholds =
            avgProgress >= 80 && avgRating >= 3.5 && completionRate >= 70;

        if (allDone || meetsThresholds) {
          return 'completed';
        }
        return 'missed';
      }
    }

    // 2. Goal start check
    if (startDate != null) {
      final startOfTask = DateTime(
        startDate.year,
        startDate.month,
        startDate.day,
      );
      if (currentTime.isBefore(startOfTask)) {
        final diffDays = startOfTask.difference(currentTime).inDays;
        return diffDays <= 7 ? 'upcoming' : 'pending';
      }
    }

    return 'in_progress';
  }

  static Map<String, dynamic> calculateRewardTiers({
    required int avgProgress,
    required double avgRating,
    required int totalCompletedDays,
    required int completionRate,
    int taskStack = 0,
  }) {
    final List<String> unlockedTiers = ['Spark'];
    int highestLevel = 1;
    String highestName = 'Spark';

    if (totalCompletedDays >= 7 || avgProgress >= 15) {
      unlockedTiers.add('Flame');
      highestLevel = 2;
      highestName = 'Flame';
    }
    if (totalCompletedDays >= 14 || avgProgress >= 30) {
      unlockedTiers.add('Flare');
      highestLevel = 3;
      highestName = 'Flare';
    }
    if (totalCompletedDays >= 30 || avgProgress >= 50 || taskStack >= 4) {
      unlockedTiers.add('Blaze');
      highestLevel = 4;
      highestName = 'Blaze';
    }
    if (totalCompletedDays >= 60 || avgProgress >= 70) {
      unlockedTiers.add('Inferno');
      highestLevel = 5;
      highestName = 'Inferno';
    }
    if (totalCompletedDays >= 90 || (avgProgress >= 80 && avgRating >= 3.5)) {
      unlockedTiers.add('Supernova');
      highestLevel = 6;
      highestName = 'Supernova';
    }
    if (totalCompletedDays >= 120 ||
        (avgProgress >= 90 && completionRate >= 70)) {
      unlockedTiers.add('Hypernova');
      highestLevel = 7;
      highestName = 'Hypernova';
    }
    if (totalCompletedDays >= 150 ||
        (avgProgress >= 95 && completionRate >= 85 && avgRating >= 4.5)) {
      unlockedTiers.add('Nova Legend');
      highestLevel = 8;
      highestName = 'Nova Legend';
    }

    return {
      'highestTierLevel': highestLevel,
      'highestTierName': highestName,
      'unlockedTiers': unlockedTiers,
    };
  }

  /// Check if goal is within active period
  bool get isWithinActivePeriod {
    final now = DateTime.now();
    return !now.isAfter(completionDeadline);
  }

  bool isDateScheduled(DateTime date) {
    final timeline = this.timeline;
    if (timeline == null) return false;
    final start = timeline.startDate != null
        ? DateTime.tryParse(timeline.startDate!)
        : null;
    final end = timeline.endDate != null
        ? DateTime.tryParse(timeline.endDate!)
        : null;
    final targetDay = DateTime(date.year, date.month, date.day);
    if (start != null) {
      final startDay = DateTime(start.year, start.month, start.day);
      if (targetDay.isBefore(startDay)) return false;
    }
    if (end != null) {
      final endDay = DateTime(end.year, end.month, end.day);
      if (targetDay.isAfter(endDay)) return false;
    }
    final workingDays = timeline.workingDays ?? [];
    if (workingDays.isEmpty) return true;
    final dayName = _getWeekdayName(date);
    return workingDays.any((d) => d.toLowerCase() == dayName.toLowerCase());
  }

  static String _getWeekdayName(DateTime date) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return days[date.weekday - 1];
  }

  // R2: Computed from metadata (aggregated from weeks)
  double get overallProgress =>
      (metadata?.overallStats?.totalProgress ?? 0).toDouble();
  double get overallRating => metadata?.overallStats?.averageRating ?? 0.0;
  int get totalPointsEarned => metadata?.overallStats?.netTotalPoints ?? 0;

  Color get statusColor =>
      CardColorHelper.getStatusColor(indicators?.status ?? 'pending');
  Color get priorityColor =>
      CardColorHelper.getPriorityColor(indicators?.priority ?? 'normal');
  Color get progressColor =>
      CardColorHelper.getProgressColor(overallProgress.round());

  List<Color> getCardGradient({required bool isDarkMode}) =>
      CardColorHelper.getTaskCardGradient(
        priority: indicators?.priority ?? 'normal',
        status: indicators?.status ?? 'pending',
        progress: overallProgress.round(),
        isDarkMode: isDarkMode,
      );

  BoxDecoration getCardDecoration({
    required bool isDarkMode,
    double borderRadius = 16.0,
  }) => CardColorHelper.getCardDecoration(
    priority: indicators?.priority ?? 'normal',
    status: indicators?.status ?? 'pending',
    progress: overallProgress.round(),
    isDarkMode: isDarkMode,
    borderRadius: borderRadius,
  );

  factory LongGoalModel.fromJson(Map<String, dynamic> json) {
    return LongGoalModel(
      id: json['id']?.toString(),
      userId: (json['user_id'] ?? json['userId'])?.toString(),
      categoryId: (json['category_id'] ?? json['categoryId'])?.toString(),
      categoryType: (json['category_type'] ?? json['categoryType'])?.toString(),
      subTypes: (json['sub_types'] ?? json['subTypes'])?.toString(),
      title: json['title']?.toString(),
      description: json['description'] != null
          ? Description.fromJson(_asMap(json['description']))
          : null,
      timeline: json['timeline'] != null
          ? Timeline.fromJson(_asMap(json['timeline']))
          : null,
      indicators: json['indicators'] != null
          ? Indicators.fromJson(_asMap(json['indicators']))
          : null,
      weeklyInfo: (json['weekly_info'] ?? json['weeklyInfo']) != null
          ? WeeklyInfo.fromJson(
              _asMap(json['weekly_info'] ?? json['weeklyInfo']),
            )
          : null,
      metadata: json['metadata'] != null
          ? Metadata.fromJson(_asMap(json['metadata']))
          : null,
      feedback: json['feedback'] != null
          ? Feedback.fromJson(_asMap(json['feedback']))
          : null,
      socialInfo: (json['social_info'] ?? json['socialInfo']) != null
          ? LongGoalSocialInfo.fromJson(
              _asMap(json['social_info'] ?? json['socialInfo']),
            )
          : null,
      shareInfo: (json['share_info'] ?? json['shareInfo']) != null
          ? LongGoalShareInfo.fromJson(
              _asMap(json['share_info'] ?? json['shareInfo']),
            )
          : null,
      createdAt: (json['created_at'] ?? json['createdAt'])?.toString(),
      updatedAt: (json['updated_at'] ?? json['updatedAt'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['id'] = id;
    data['user_id'] = userId;
    data['category_id'] = categoryId;
    data['category_type'] = categoryType;
    data['sub_types'] = subTypes;
    data['title'] = title;
    if (description != null) {
      data['description'] = jsonEncode(description!.toJson());
    }
    if (timeline != null) data['timeline'] = jsonEncode(timeline!.toJson());
    if (indicators != null) {
      data['indicators'] = jsonEncode(indicators!.toJson());
    }
    if (weeklyInfo != null) {
      data['weekly_info'] = jsonEncode(weeklyInfo!.toJson());
    }
    if (metadata != null) data['metadata'] = jsonEncode(metadata!.toJson());
    if (feedback != null) data['feedback'] = jsonEncode(feedback!.toJson());
    if (socialInfo != null) {
      data['social_info'] = jsonEncode(socialInfo!.toJson());
    }
    if (shareInfo != null) data['share_info'] = jsonEncode(shareInfo!.toJson());
    data['created_at'] = createdAt;
    data['updated_at'] = updatedAt;
    return data;
  }

  Map<String, dynamic> toShareSnapshot() => {
    'title': title ?? 'Long Term Goal',
    'category': categoryType ?? '',
    'category_id': categoryId ?? '',
    'date': timeline?.endDate ?? timeline?.startDate ?? '',
    'priority': indicators?.priority ?? '',
    'status': indicators?.status ?? '',
    'progress': metadata?.overallStats?.totalProgress ?? 0,
    'long_goal_url': description?.mediaUrl ?? '',
  };

  LongGoalModel copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? categoryType,
    String? subTypes,
    String? title,
    Description? description,
    Timeline? timeline,
    Indicators? indicators,
    WeeklyInfo? weeklyInfo,
    Metadata? metadata,
    Feedback? feedback,
    LongGoalSocialInfo? socialInfo,
    LongGoalShareInfo? shareInfo,
    String? createdAt,
    String? updatedAt,
  }) {
    return LongGoalModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryId: categoryId ?? this.categoryId,
      categoryType: categoryType ?? this.categoryType,
      subTypes: subTypes ?? this.subTypes,
      title: title ?? this.title,
      description: description ?? this.description,
      timeline: timeline ?? this.timeline,
      indicators: indicators ?? this.indicators,
      weeklyInfo: weeklyInfo ?? this.weeklyInfo,
      metadata: metadata ?? this.metadata,
      feedback: feedback ?? this.feedback,
      socialInfo: socialInfo ?? this.socialInfo,
      shareInfo: shareInfo ?? this.shareInfo,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DESCRIPTION
// ─────────────────────────────────────────────────────────────────────────────

class Description {
  final String? need;
  final String? motivation;
  final String? outcome;
  final String? mediaUrl;
  final TaskLocationModel? location;

  const Description({
    this.need,
    this.motivation,
    this.outcome,
    this.mediaUrl,
    this.location,
  });

  factory Description.fromJson(Map<String, dynamic> json) => Description(
    need: json['need']?.toString(),
    motivation: json['motivation']?.toString(),
    outcome: json['outcome']?.toString(),
    mediaUrl: json['media_url']?.toString(),
    location: json['location'] != null
        ? TaskLocationModel.fromJson(json['location'])
        : null,
  );

  Map<String, dynamic> toJson() => {
    'need': need,
    'motivation': motivation,
    'outcome': outcome,
    'media_url': mediaUrl,
    if (location != null && location!.isNotEmpty)
      'location': location!.toJson(),
  };

  Description copyWith({
    String? need,
    String? motivation,
    String? outcome,
    String? mediaUrl,
    TaskLocationModel? location,
  }) => Description(
    need: need ?? this.need,
    motivation: motivation ?? this.motivation,
    outcome: outcome ?? this.outcome,
    mediaUrl: mediaUrl ?? this.mediaUrl,
    location: location ?? this.location,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TIMELINE
// ─────────────────────────────────────────────────────────────────────────────

class Timeline {
  final List<String>? workingDays;
  final int? hoursPerDay;
  final String? startDate;
  final String? endDate;
  final DailyTimeSlot? dailyTimeSlot;
  final int? totalWeeks;
  final int? totalDays;
  final String? timezone;

  const Timeline({
    this.workingDays,
    this.hoursPerDay,
    this.startDate,
    this.endDate,
    this.dailyTimeSlot,
    this.totalWeeks,
    this.totalDays,
    this.timezone,
  });

  factory Timeline.fromJson(Map<String, dynamic> json) => Timeline(
    workingDays: _asStringList(json['working_days']),
    hoursPerDay: _parseNullableInt(json['hours_per_day']),
    startDate: json['start_date']?.toString(),
    endDate: json['end_date']?.toString(),
    dailyTimeSlot: json['daily_time_slot'] != null
        ? DailyTimeSlot.fromJson(_asMap(json['daily_time_slot']))
        : null,
    totalWeeks: _parseNullableInt(json['total_weeks']),
    totalDays: _parseNullableInt(json['total_days']),
    timezone: json['timezone']?.toString(),
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['working_days'] = workingDays;
    data['hours_per_day'] = hoursPerDay;
    data['start_date'] = startDate;
    data['end_date'] = endDate;
    if (dailyTimeSlot != null) {
      data['daily_time_slot'] = dailyTimeSlot!.toJson();
    }
    data['total_weeks'] = totalWeeks;
    data['total_days'] = totalDays;
    data['timezone'] = timezone;
    return data;
  }

  Timeline copyWith({
    List<String>? workingDays,
    int? hoursPerDay,
    String? startDate,
    String? endDate,
    DailyTimeSlot? dailyTimeSlot,
    int? totalWeeks,
    int? totalDays,
    String? timezone,
  }) => Timeline(
    workingDays: workingDays ?? this.workingDays,
    hoursPerDay: hoursPerDay ?? this.hoursPerDay,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    dailyTimeSlot: dailyTimeSlot ?? this.dailyTimeSlot,
    totalWeeks: totalWeeks ?? this.totalWeeks,
    totalDays: totalDays ?? this.totalDays,
    timezone: timezone ?? this.timezone,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DAILY TIME SLOT
// ─────────────────────────────────────────────────────────────────────────────

class DailyTimeSlot {
  final String? startTime;
  final String? endTime;

  const DailyTimeSlot({this.startTime, this.endTime});

  factory DailyTimeSlot.fromJson(Map<String, dynamic> json) => DailyTimeSlot(
    startTime: json['start_time']?.toString(),
    endTime: json['end_time']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'start_time': startTime,
    'end_time': endTime,
  };

  DailyTimeSlot copyWith({String? startTime, String? endTime}) => DailyTimeSlot(
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// INDICATORS
// ─────────────────────────────────────────────────────────────────────────────

class Indicators {
  final String? status; // R9: pending|upcoming|in_progress|completed|missed
  final String? priority;
  final String? difficulty;
  final String? visibility;
  final int? currentStreak;
  final int? bestStreak;

  const Indicators({
    this.status,
    this.priority,
    this.difficulty,
    this.visibility,
    this.currentStreak,
    this.bestStreak,
  });

  factory Indicators.fromJson(Map<String, dynamic> json) => Indicators(
    status: json['status']?.toString(),
    priority: json['priority']?.toString(),
    difficulty: json['difficulty']?.toString(),
    visibility: json['visibility']?.toString(),
    currentStreak: _parseNullableInt(json['current_streak']),
    bestStreak: _parseNullableInt(json['best_streak']),
  );

  Map<String, dynamic> toJson() => {
    'status': status,
    'priority': priority,
    'difficulty': difficulty,
    'visibility': visibility,
    'current_streak': currentStreak,
    'best_streak': bestStreak,
  };

  Indicators copyWith({
    String? status,
    String? priority,
    String? difficulty,
    String? visibility,
    int? currentStreak,
    int? bestStreak,
  }) => Indicators(
    status: status ?? this.status,
    priority: priority ?? this.priority,
    difficulty: difficulty ?? this.difficulty,
    visibility: visibility ?? this.visibility,
    currentStreak: currentStreak ?? this.currentStreak,
    bestStreak: bestStreak ?? this.bestStreak,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// WEEKLY INFO
// ─────────────────────────────────────────────────────────────────────────────

class WeeklyInfo {
  final String? currentWeek;
  final int? totalWeeks;
  final List<Weeks>? weeks;

  const WeeklyInfo({this.currentWeek, this.totalWeeks, this.weeks});

  factory WeeklyInfo.fromJson(Map<String, dynamic> json) => WeeklyInfo(
    currentWeek: json['current_week']?.toString(),
    totalWeeks: _parseNullableInt(json['total_weeks']),
    weeks: json['weeks'] != null
        ? _asList(json['weeks'], Weeks.fromJson)
        : null,
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['current_week'] = currentWeek;
    data['total_weeks'] = totalWeeks;
    if (weeks != null) data['weeks'] = weeks!.map((e) => e.toJson()).toList();
    return data;
  }

  WeeklyInfo copyWith({
    String? currentWeek,
    int? totalWeeks,
    List<Weeks>? weeks,
  }) => WeeklyInfo(
    currentWeek: currentWeek ?? this.currentWeek,
    totalWeeks: totalWeeks ?? this.totalWeeks,
    weeks: weeks ?? this.weeks,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// WEEKS
// ─────────────────────────────────────────────────────────────────────────────

class Weeks {
  final String? weekId;
  final int? weekNumber;
  final String? weeklyGoal; // Simple text milestone (kept for backward compat)
  final WeeklyPlan? weeklyPlan; // R4: Detailed structured plan
  final String? startDate;
  final String? endDate;
  final String? mood;
  final bool? isCompleted;
  final String? completionDate;
  final WeekMetrics? metrics;
  final WeeklyInsights? weeklyInsights; // R3: Changed from List<dynamic>

  const Weeks({
    this.weekId,
    this.weekNumber,
    this.weeklyGoal,
    this.weeklyPlan,
    this.startDate,
    this.endDate,
    this.mood,
    this.isCompleted,
    this.completionDate,
    this.metrics,
    this.weeklyInsights,
  });

  factory Weeks.fromJson(Map<String, dynamic> json) => Weeks(
    weekId: json['week_id']?.toString(),
    weekNumber: _parseNullableInt(json['week_number']),
    weeklyGoal: json['weekly_goal']?.toString(),
    weeklyPlan: json['weekly_plan'] != null
        ? WeeklyPlan.fromJson(_asMap(json['weekly_plan']))
        : null,
    startDate: json['start_date']?.toString(),
    endDate: json['end_date']?.toString(),
    mood: json['mood']?.toString(),
    isCompleted: _parseNullableBool(json['is_completed']),
    completionDate: json['completion_date']?.toString(),
    metrics: json['metrics'] != null
        ? WeekMetrics.fromJson(_asMap(json['metrics']))
        : null,
    weeklyInsights: json['weekly_insights'] != null
        ? WeeklyInsights.fromJson(_asMap(json['weekly_insights']))
        : null,
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['week_id'] = weekId;
    data['week_number'] = weekNumber;
    data['weekly_goal'] = weeklyGoal;
    if (weeklyPlan != null) data['weekly_plan'] = weeklyPlan!.toJson();
    data['start_date'] = startDate;
    data['end_date'] = endDate;
    data['mood'] = mood;
    data['is_completed'] = isCompleted;
    data['completion_date'] = completionDate;
    if (metrics != null) data['metrics'] = metrics!.toJson();
    if (weeklyInsights != null) {
      data['weekly_insights'] = weeklyInsights!.toJson();
    }
    return data;
  }

  Weeks copyWith({
    String? weekId,
    int? weekNumber,
    String? weeklyGoal,
    WeeklyPlan? weeklyPlan,
    String? startDate,
    String? endDate,
    String? mood,
    bool? isCompleted,
    String? completionDate,
    WeekMetrics? metrics,
    WeeklyInsights? weeklyInsights,
  }) => Weeks(
    weekId: weekId ?? this.weekId,
    weekNumber: weekNumber ?? this.weekNumber,
    weeklyGoal: weeklyGoal ?? this.weeklyGoal,
    weeklyPlan: weeklyPlan ?? this.weeklyPlan,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    mood: mood ?? this.mood,
    isCompleted: isCompleted ?? this.isCompleted,
    completionDate: completionDate ?? this.completionDate,
    metrics: metrics ?? this.metrics,
    weeklyInsights: weeklyInsights ?? this.weeklyInsights,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// WEEKLY PLAN (R4: Detailed structured plan)
// ─────────────────────────────────────────────────────────────────────────────

class WeeklyPlan {
  final String? milestone;
  final List<String>? focusAreas;
  final Map<String, String>?
  dailyBreakdown; // e.g. {"Monday": "...", "Wednesday": "..."}
  final Map<String, dynamic>?
  targetMetrics; // e.g. {"distance": "20 miles", "pace": "8:30 min/mile"}
  final String? motivationalNote;

  const WeeklyPlan({
    this.milestone,
    this.focusAreas,
    this.dailyBreakdown,
    this.targetMetrics,
    this.motivationalNote,
  });

  factory WeeklyPlan.fromJson(Map<String, dynamic> json) => WeeklyPlan(
    milestone: json['milestone']?.toString(),
    focusAreas: _asStringList(json['focus_areas']),
    dailyBreakdown: json['daily_breakdown'] != null
        ? _asMap(
            json['daily_breakdown'],
          ).map((k, v) => MapEntry(k, v?.toString() ?? ''))
        : null,
    targetMetrics: json['target_metrics'] != null
        ? _asMap(json['target_metrics'])
        : null,
    motivationalNote: json['motivational_note']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'milestone': milestone,
    'focus_areas': focusAreas,
    'daily_breakdown': dailyBreakdown,
    'target_metrics': targetMetrics,
    'motivational_note': motivationalNote,
  };

  WeeklyPlan copyWith({
    String? milestone,
    List<String>? focusAreas,
    Map<String, String>? dailyBreakdown,
    Map<String, dynamic>? targetMetrics,
    String? motivationalNote,
  }) => WeeklyPlan(
    milestone: milestone ?? this.milestone,
    focusAreas: focusAreas ?? this.focusAreas,
    dailyBreakdown: dailyBreakdown ?? this.dailyBreakdown,
    targetMetrics: targetMetrics ?? this.targetMetrics,
    motivationalNote: motivationalNote ?? this.motivationalNote,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// WEEK METRICS (R2: includes totalScheduledDays computation)
// ─────────────────────────────────────────────────────────────────────────────

class WeekMetrics {
  final int? progress;
  final int? pointsEarned;
  final int? penaltyPoints;
  final int? netPoints;
  final double? rating;
  final int? completedDays;
  final int?
  totalScheduledDays; // R2: Must be computed from working_days × week range
  final int? pendingDays;
  final int? missedDays;
  final int? streakDays;
  final int? consistencyPercentage;
  final List<String>? pendingDates;
  final bool isVisibleToPublic;

  const WeekMetrics({
    this.progress,
    this.pointsEarned,
    this.penaltyPoints,
    this.netPoints,
    this.rating,
    this.completedDays,
    this.totalScheduledDays,
    this.pendingDays,
    this.missedDays,
    this.streakDays,
    this.consistencyPercentage,
    this.pendingDates,
    this.isVisibleToPublic = true,
  });

  factory WeekMetrics.fromJson(Map<String, dynamic> json) => WeekMetrics(
    progress: _parseNullableInt(json['progress']),
    pointsEarned: _parseNullableInt(json['points_earned']),
    penaltyPoints: _parseNullableInt(json['penalty_points']),
    netPoints: _parseNullableInt(json['net_points']),
    rating: _parseNullableDouble(json['rating']),
    completedDays: _parseNullableInt(json['completed_days']),
    totalScheduledDays: _parseNullableInt(json['total_scheduled_days']),
    pendingDays: _parseNullableInt(json['pending_days']),
    missedDays: _parseNullableInt(json['missed_days']),
    streakDays: _parseNullableInt(json['streak_days']),
    consistencyPercentage: _parseNullableInt(json['consistency_percentage']),
    pendingDates: _asStringList(json['pending_dates']),
    isVisibleToPublic: _parseNullableBool(json['is_visible_to_public']) ?? true,
  );

  Map<String, dynamic> toJson() => {
    'progress': progress,
    'points_earned': pointsEarned,
    'penalty_points': penaltyPoints,
    'net_points': netPoints,
    'rating': rating,
    'completed_days': completedDays,
    'total_scheduled_days': totalScheduledDays,
    'pending_days': pendingDays,
    'missed_days': missedDays,
    'streak_days': streakDays,
    'consistency_percentage': consistencyPercentage,
    'pending_dates': pendingDates,
    'is_visible_to_public': isVisibleToPublic,
  };

  WeekMetrics copyWith({
    int? progress,
    int? pointsEarned,
    int? penaltyPoints,
    int? netPoints,
    double? rating,
    int? completedDays,
    int? totalScheduledDays,
    int? pendingDays,
    int? missedDays,
    int? streakDays,
    int? consistencyPercentage,
    List<String>? pendingDates,
    bool? isVisibleToPublic,
  }) => WeekMetrics(
    progress: progress ?? this.progress,
    pointsEarned: pointsEarned ?? this.pointsEarned,
    penaltyPoints: penaltyPoints ?? this.penaltyPoints,
    netPoints: netPoints ?? this.netPoints,
    rating: rating ?? this.rating,
    completedDays: completedDays ?? this.completedDays,
    totalScheduledDays: totalScheduledDays ?? this.totalScheduledDays,
    pendingDays: pendingDays ?? this.pendingDays,
    missedDays: missedDays ?? this.missedDays,
    streakDays: streakDays ?? this.streakDays,
    consistencyPercentage: consistencyPercentage ?? this.consistencyPercentage,
    pendingDates: pendingDates ?? this.pendingDates,
    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// METADATA
// ─────────────────────────────────────────────────────────────────────────────

class Metadata {
  final OverallStats? overallStats;
  final String status;
  final RewardPackage? rewardPackage;
  final RewardsSummary? rewardsSummary;
  final GoalInsights? goalInsights; // R3: Changed from List<dynamic>

  const Metadata({
    this.overallStats,
    this.status = '',
    this.rewardPackage,
    this.rewardsSummary,
    this.goalInsights,
  });

  factory Metadata.fromJson(Map<String, dynamic> json) => Metadata(
    overallStats: json['overall_stats'] != null
        ? OverallStats.fromJson(_asMap(json['overall_stats']))
        : null,
    status: json['status']?.toString() ?? '',
    rewardPackage: json['reward_package'] != null
        ? RewardPackage.fromJson(_asMap(json['reward_package']))
        : null,
    rewardsSummary: json['rewards_summary'] != null
        ? RewardsSummary.fromJson(_asMap(json['rewards_summary']))
        : null,
    goalInsights: json['goal_insights'] != null
        ? GoalInsights.fromJson(_asMap(json['goal_insights']))
        : null,
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    if (overallStats != null) data['overall_stats'] = overallStats!.toJson();
    data['status'] = status;
    if (rewardPackage != null) data['reward_package'] = rewardPackage!.toJson();
    if (rewardsSummary != null) {
      data['rewards_summary'] = rewardsSummary!.toJson();
    }
    if (goalInsights != null) data['goal_insights'] = goalInsights!.toJson();
    return data;
  }

  Metadata copyWith({
    OverallStats? overallStats,
    String? status,
    RewardPackage? rewardPackage,
    RewardsSummary? rewardsSummary,
    GoalInsights? goalInsights,
  }) => Metadata(
    overallStats: overallStats ?? this.overallStats,
    status: status ?? this.status,
    rewardPackage: rewardPackage ?? this.rewardPackage,
    rewardsSummary: rewardsSummary ?? this.rewardsSummary,
    goalInsights: goalInsights ?? this.goalInsights,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// OVERALL STATS (R2: Aggregated from all weeks, R8: includes TaskStack)
// ─────────────────────────────────────────────────────────────────────────────

class OverallStats {
  final int? totalProgress;
  final int? averageWeeklyProgress;
  final double? averageRating;
  final int? totalPointsEarned;
  final int? totalPenaltyPoints;
  final int? netTotalPoints;
  final int? consistencyScore;
  final int? overallStreak;
  final int? bestStreak;
  final int? totalCompletedDays;
  final int? totalScheduledDays;
  final int? totalMissedDays;
  final int? completionRate; // completedDays / scheduledDays * 100
  final int? taskStack; // R8: For Blaze tier OR-condition (# of stacked tasks)

  const OverallStats({
    this.totalProgress,
    this.averageWeeklyProgress,
    this.averageRating,
    this.totalPointsEarned,
    this.totalPenaltyPoints,
    this.netTotalPoints,
    this.consistencyScore,
    this.overallStreak,
    this.bestStreak,
    this.totalCompletedDays,
    this.totalScheduledDays,
    this.totalMissedDays,
    this.completionRate,
    this.taskStack,
  });

  factory OverallStats.fromJson(Map<String, dynamic> json) => OverallStats(
    totalProgress: _parseNullableInt(json['total_progress']),
    averageWeeklyProgress: _parseNullableInt(json['average_weekly_progress']),
    averageRating: _parseNullableDouble(json['average_rating']),
    totalPointsEarned: _parseNullableInt(json['total_points_earned']),
    totalPenaltyPoints: _parseNullableInt(json['total_penalty_points']),
    netTotalPoints: _parseNullableInt(json['net_total_points']),
    consistencyScore: _parseNullableInt(json['consistency_score']),
    overallStreak: _parseNullableInt(json['overall_streak']),
    bestStreak: _parseNullableInt(json['best_streak']),
    totalCompletedDays: _parseNullableInt(json['total_completed_days']),
    totalScheduledDays: _parseNullableInt(json['total_scheduled_days']),
    totalMissedDays: _parseNullableInt(json['total_missed_days']),
    completionRate: _parseNullableInt(json['completion_rate']),
    taskStack: _parseNullableInt(json['task_stack']),
  );

  Map<String, dynamic> toJson() => {
    'total_progress': totalProgress,
    'average_weekly_progress': averageWeeklyProgress,
    'average_rating': averageRating,
    'total_points_earned': totalPointsEarned,
    'total_penalty_points': totalPenaltyPoints,
    'net_total_points': netTotalPoints,
    'consistency_score': consistencyScore,
    'overall_streak': overallStreak,
    'best_streak': bestStreak,
    'total_completed_days': totalCompletedDays,
    'total_scheduled_days': totalScheduledDays,
    'total_missed_days': totalMissedDays,
    'completion_rate': completionRate,
    'task_stack': taskStack,
  };

  OverallStats copyWith({
    int? totalProgress,
    int? averageWeeklyProgress,
    double? averageRating,
    int? totalPointsEarned,
    int? totalPenaltyPoints,
    int? netTotalPoints,
    int? consistencyScore,
    int? overallStreak,
    int? bestStreak,
    int? totalCompletedDays,
    int? totalScheduledDays,
    int? totalMissedDays,
    int? completionRate,
    int? taskStack,
  }) => OverallStats(
    totalProgress: totalProgress ?? this.totalProgress,
    averageWeeklyProgress: averageWeeklyProgress ?? this.averageWeeklyProgress,
    averageRating: averageRating ?? this.averageRating,
    totalPointsEarned: totalPointsEarned ?? this.totalPointsEarned,
    totalPenaltyPoints: totalPenaltyPoints ?? this.totalPenaltyPoints,
    netTotalPoints: netTotalPoints ?? this.netTotalPoints,
    consistencyScore: consistencyScore ?? this.consistencyScore,
    overallStreak: overallStreak ?? this.overallStreak,
    bestStreak: bestStreak ?? this.bestStreak,
    totalCompletedDays: totalCompletedDays ?? this.totalCompletedDays,
    totalScheduledDays: totalScheduledDays ?? this.totalScheduledDays,
    totalMissedDays: totalMissedDays ?? this.totalMissedDays,
    completionRate: completionRate ?? this.completionRate,
    taskStack: taskStack ?? this.taskStack,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// REWARDS SUMMARY (R8: 8-tier system)
// ─────────────────────────────────────────────────────────────────────────────

class RewardsSummary {
  final int? totalRewardsEarned;
  final String? highestTierAchieved;
  final int? highestTierLevel;
  final int? totalRewardPoints;
  final int? totalAchievementBonus;
  final List<String>? rewardTiersUnlocked;
  final String? lastRewardEarned;

  const RewardsSummary({
    this.totalRewardsEarned,
    this.highestTierAchieved,
    this.highestTierLevel,
    this.totalRewardPoints,
    this.totalAchievementBonus,
    this.rewardTiersUnlocked,
    this.lastRewardEarned,
  });

  factory RewardsSummary.fromJson(Map<String, dynamic> json) => RewardsSummary(
    totalRewardsEarned: _parseNullableInt(json['total_rewards_earned']),
    highestTierAchieved: json['highest_tier_achieved']?.toString(),
    highestTierLevel: _parseNullableInt(json['highest_tier_level']),
    totalRewardPoints: _parseNullableInt(json['total_reward_points']),
    totalAchievementBonus: _parseNullableInt(json['total_achievement_bonus']),
    rewardTiersUnlocked: _asStringList(json['reward_tiers_unlocked']),
    lastRewardEarned: json['last_reward_earned']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'total_rewards_earned': totalRewardsEarned,
    'highest_tier_achieved': highestTierAchieved,
    'highest_tier_level': highestTierLevel,
    'total_reward_points': totalRewardPoints,
    'total_achievement_bonus': totalAchievementBonus,
    'reward_tiers_unlocked': rewardTiersUnlocked,
    'last_reward_earned': lastRewardEarned,
  };

  RewardsSummary copyWith({
    int? totalRewardsEarned,
    String? highestTierAchieved,
    int? highestTierLevel,
    int? totalRewardPoints,
    int? totalAchievementBonus,
    List<String>? rewardTiersUnlocked,
    String? lastRewardEarned,
  }) => RewardsSummary(
    totalRewardsEarned: totalRewardsEarned ?? this.totalRewardsEarned,
    highestTierAchieved: highestTierAchieved ?? this.highestTierAchieved,
    highestTierLevel: highestTierLevel ?? this.highestTierLevel,
    totalRewardPoints: totalRewardPoints ?? this.totalRewardPoints,
    totalAchievementBonus: totalAchievementBonus ?? this.totalAchievementBonus,
    rewardTiersUnlocked: rewardTiersUnlocked ?? this.rewardTiersUnlocked,
    lastRewardEarned: lastRewardEarned ?? this.lastRewardEarned,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// GOAL INSIGHTS (R3: Single structured object, not List)
// ─────────────────────────────────────────────────────────────────────────────

class GoalInsights {
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final GoalPatterns? patterns;
  final Predictions? predictions;
  final List<String>? recommendations;
  final List<String>? achievements;
  final ComparisonToPeers? comparisonToPeers;

  const GoalInsights({
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.predictions,
    this.recommendations,
    this.achievements,
    this.comparisonToPeers,
  });

  factory GoalInsights.fromJson(Map<String, dynamic> json) => GoalInsights(
    strengths: _asStringList(json['strengths']),
    areasForImprovement: _asStringList(json['areas_for_improvement']),
    patterns: json['patterns'] != null
        ? GoalPatterns.fromJson(_asMap(json['patterns']))
        : null,
    predictions: json['predictions'] != null
        ? Predictions.fromJson(_asMap(json['predictions']))
        : null,
    recommendations: _asStringList(json['recommendations']),
    achievements: _asStringList(json['achievements']),
    comparisonToPeers: json['comparison_to_peers'] != null
        ? ComparisonToPeers.fromJson(_asMap(json['comparison_to_peers']))
        : null,
  );

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    if (predictions != null) 'predictions': predictions!.toJson(),
    'recommendations': recommendations,
    'achievements': achievements,
    if (comparisonToPeers != null)
      'comparison_to_peers': comparisonToPeers!.toJson(),
  };

  GoalInsights copyWith({
    List<String>? strengths,
    List<String>? areasForImprovement,
    GoalPatterns? patterns,
    Predictions? predictions,
    List<String>? recommendations,
    List<String>? achievements,
    ComparisonToPeers? comparisonToPeers,
  }) => GoalInsights(
    strengths: strengths ?? this.strengths,
    areasForImprovement: areasForImprovement ?? this.areasForImprovement,
    patterns: patterns ?? this.patterns,
    predictions: predictions ?? this.predictions,
    recommendations: recommendations ?? this.recommendations,
    achievements: achievements ?? this.achievements,
    comparisonToPeers: comparisonToPeers ?? this.comparisonToPeers,
  );
}

class GoalPatterns {
  final String? mostProductiveDay;
  final String? challengingDay;
  final String? averageSessionDuration;
  final String? bestTimePerformance;
  final List<String>? peakPerformanceWeeks;
  final String? weatherPreference;
  final String? consistencyTrend;

  const GoalPatterns({
    this.mostProductiveDay,
    this.challengingDay,
    this.averageSessionDuration,
    this.bestTimePerformance,
    this.peakPerformanceWeeks,
    this.weatherPreference,
    this.consistencyTrend,
  });

  factory GoalPatterns.fromJson(Map<String, dynamic> json) => GoalPatterns(
    mostProductiveDay: json['most_productive_day']?.toString(),
    challengingDay: json['challenging_day']?.toString(),
    averageSessionDuration: json['average_session_duration']?.toString(),
    bestTimePerformance: json['best_time_performance']?.toString(),
    peakPerformanceWeeks: _asStringList(json['peak_performance_weeks']),
    weatherPreference: json['weather_preference']?.toString(),
    consistencyTrend: json['consistency_trend']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'most_productive_day': mostProductiveDay,
    'challenging_day': challengingDay,
    'average_session_duration': averageSessionDuration,
    'best_time_performance': bestTimePerformance,
    'peak_performance_weeks': peakPerformanceWeeks,
    'weather_preference': weatherPreference,
    'consistency_trend': consistencyTrend,
  };
}

class Predictions {
  final String? estimatedGoalCompletion;
  final String? projectedMarathonTime;
  final int? successProbability;
  final double? readinessScore;

  const Predictions({
    this.estimatedGoalCompletion,
    this.projectedMarathonTime,
    this.successProbability,
    this.readinessScore,
  });

  factory Predictions.fromJson(Map<String, dynamic> json) => Predictions(
    estimatedGoalCompletion: json['estimated_goal_completion']?.toString(),
    projectedMarathonTime: json['projected_marathon_time']?.toString(),
    successProbability: _parseNullableInt(json['success_probability']),
    readinessScore: _parseNullableDouble(json['readiness_score']),
  );

  Map<String, dynamic> toJson() => {
    'estimated_goal_completion': estimatedGoalCompletion,
    'projected_marathon_time': projectedMarathonTime,
    'success_probability': successProbability,
    'readiness_score': readinessScore,
  };
}

class ComparisonToPeers {
  final int? percentile;
  final String? message;
  final List<String>? topCategories;

  const ComparisonToPeers({this.percentile, this.message, this.topCategories});

  factory ComparisonToPeers.fromJson(Map<String, dynamic> json) =>
      ComparisonToPeers(
        percentile: _parseNullableInt(json['percentile']),
        message: json['message']?.toString(),
        topCategories: _asStringList(json['top_categories']),
      );

  Map<String, dynamic> toJson() => {
    'percentile': percentile,
    'message': message,
    'top_categories': topCategories,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// WEEKLY INSIGHTS (R3: Single structured object)
// ─────────────────────────────────────────────────────────────────────────────

class WeeklyInsights {
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final WeeklyPatterns? patterns;
  final List<String>? recommendations;
  final List<String>? achievements;

  const WeeklyInsights({
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.recommendations,
    this.achievements,
  });

  factory WeeklyInsights.fromJson(Map<String, dynamic> json) => WeeklyInsights(
    strengths: _asStringList(json['strengths']),
    areasForImprovement: _asStringList(json['areas_for_improvement']),
    patterns: json['patterns'] != null
        ? WeeklyPatterns.fromJson(_asMap(json['patterns']))
        : null,
    recommendations: _asStringList(json['recommendations']),
    achievements: _asStringList(json['achievements']),
  );

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    'recommendations': recommendations,
    'achievements': achievements,
  };

  WeeklyInsights copyWith({
    List<String>? strengths,
    List<String>? areasForImprovement,
    WeeklyPatterns? patterns,
    List<String>? recommendations,
    List<String>? achievements,
  }) => WeeklyInsights(
    strengths: strengths ?? this.strengths,
    areasForImprovement: areasForImprovement ?? this.areasForImprovement,
    patterns: patterns ?? this.patterns,
    recommendations: recommendations ?? this.recommendations,
    achievements: achievements ?? this.achievements,
  );
}

class WeeklyPatterns {
  final String? bestDay;
  final String? challengingDay;
  final String? averagePace;
  final String? totalDistance;

  const WeeklyPatterns({
    this.bestDay,
    this.challengingDay,
    this.averagePace,
    this.totalDistance,
  });

  factory WeeklyPatterns.fromJson(Map<String, dynamic> json) => WeeklyPatterns(
    bestDay: json['best_day']?.toString(),
    challengingDay: json['challenging_day']?.toString(),
    averagePace: json['average_pace']?.toString(),
    totalDistance: json['total_distance']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'best_day': bestDay,
    'challenging_day': challengingDay,
    'average_pace': averagePace,
    'total_distance': totalDistance,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// FEEDBACK
// ─────────────────────────────────────────────────────────────────────────────

class Feedback {
  final int? totalEntries;
  final List<WeeklyLog>? weeklyLogs;

  const Feedback({this.totalEntries, this.weeklyLogs});

  factory Feedback.fromJson(Map<String, dynamic> json) => Feedback(
    totalEntries: _parseNullableInt(json['total_entries']),
    weeklyLogs: json['weekly_logs'] != null
        ? _asList(json['weekly_logs'], WeeklyLog.fromJson)
        : null,
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['total_entries'] = totalEntries;
    if (weeklyLogs != null) {
      data['weekly_logs'] = weeklyLogs!.map((e) => e.toJson()).toList();
    }
    return data;
  }

  Feedback copyWith({int? totalEntries, List<WeeklyLog>? weeklyLogs}) =>
      Feedback(
        totalEntries: totalEntries ?? this.totalEntries,
        weeklyLogs: weeklyLogs ?? this.weeklyLogs,
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// WEEKLY LOG
// ─────────────────────────────────────────────────────────────────────────────

class WeeklyLog {
  final String? weekId;
  final int? weekNumber;
  final int? totalDailyFeedbacks;
  final List<DailyFeedbackEntry>? dailyFeedbacks;

  const WeeklyLog({
    this.weekId,
    this.weekNumber,
    this.totalDailyFeedbacks,
    this.dailyFeedbacks,
  });

  factory WeeklyLog.fromJson(Map<String, dynamic> json) => WeeklyLog(
    weekId: json['week_id']?.toString(),
    weekNumber: _parseNullableInt(json['week_number']),
    totalDailyFeedbacks: _parseNullableInt(json['total_daily_feedbacks']),
    dailyFeedbacks: json['daily_feedbacks'] != null
        ? _asList(json['daily_feedbacks'], DailyFeedbackEntry.fromJson)
        : null,
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['week_id'] = weekId;
    data['week_number'] = weekNumber;
    data['total_daily_feedbacks'] = totalDailyFeedbacks;
    if (dailyFeedbacks != null) {
      data['daily_feedbacks'] = dailyFeedbacks!.map((e) => e.toJson()).toList();
    }
    return data;
  }

  WeeklyLog copyWith({
    String? weekId,
    int? weekNumber,
    int? totalDailyFeedbacks,
    List<DailyFeedbackEntry>? dailyFeedbacks,
  }) => WeeklyLog(
    weekId: weekId ?? this.weekId,
    weekNumber: weekNumber ?? this.weekNumber,
    totalDailyFeedbacks: totalDailyFeedbacks ?? this.totalDailyFeedbacks,
    dailyFeedbacks: dailyFeedbacks ?? this.dailyFeedbacks,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DAILY FEEDBACK ENTRY (R5: status logic, R6: quality evaluation)
// ─────────────────────────────────────────────────────────────────────────────

class DailyFeedbackEntry {
  final String? dayId;
  final String? dayOfWeek;
  final String? feedbackDate;
  final String? scheduledDate;
  final bool? isOnTime;
  final int? submissionDelayMinutes;
  final FeedbackContent? content;
  final DailyMetrics? metrics;
  final DayInsights? dayInsights; // R3: Changed from Map<String, dynamic>

  const DailyFeedbackEntry({
    this.dayId,
    this.dayOfWeek,
    this.feedbackDate,
    this.scheduledDate,
    this.isOnTime,
    this.submissionDelayMinutes,
    this.content,
    this.metrics,
    this.dayInsights,
  });

  factory DailyFeedbackEntry.fromJson(Map<String, dynamic> json) =>
      DailyFeedbackEntry(
        dayId: json['day_id']?.toString(),
        dayOfWeek: json['day_of_week']?.toString(),
        feedbackDate: json['feedback_date']?.toString(),
        scheduledDate: json['scheduled_date']?.toString(),
        isOnTime: _parseNullableBool(json['is_on_time']),
        submissionDelayMinutes: _parseNullableInt(
          json['submission_delay_minutes'],
        ),
        content: json['content'] != null
            ? FeedbackContent.fromJson(_asMap(json['content']))
            : null,
        metrics: json['metrics'] != null
            ? DailyMetrics.fromJson(_asMap(json['metrics']))
            : null,
        dayInsights: json['day_insights'] != null
            ? DayInsights.fromJson(_asMap(json['day_insights']))
            : null,
      );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['day_id'] = dayId;
    data['day_of_week'] = dayOfWeek;
    data['feedback_date'] = feedbackDate;
    data['scheduled_date'] = scheduledDate;
    data['is_on_time'] = isOnTime;
    data['submission_delay_minutes'] = submissionDelayMinutes;
    if (content != null) data['content'] = content!.toJson();
    if (metrics != null) data['metrics'] = metrics!.toJson();
    if (dayInsights != null) data['day_insights'] = dayInsights!.toJson();
    return data;
  }

  DailyFeedbackEntry copyWith({
    String? dayId,
    String? dayOfWeek,
    String? feedbackDate,
    String? scheduledDate,
    bool? isOnTime,
    int? submissionDelayMinutes,
    FeedbackContent? content,
    DailyMetrics? metrics,
    DayInsights? dayInsights,
  }) => DailyFeedbackEntry(
    dayId: dayId ?? this.dayId,
    dayOfWeek: dayOfWeek ?? this.dayOfWeek,
    feedbackDate: feedbackDate ?? this.feedbackDate,
    scheduledDate: scheduledDate ?? this.scheduledDate,
    isOnTime: isOnTime ?? this.isOnTime,
    submissionDelayMinutes:
        submissionDelayMinutes ?? this.submissionDelayMinutes,
    content: content ?? this.content,
    metrics: metrics ?? this.metrics,
    dayInsights: dayInsights ?? this.dayInsights,
  );

  bool get hasMedia =>
      content?.mediaUrls != null && content!.mediaUrls!.isNotEmpty;
  bool get hasText =>
      content?.feedbackText != null && content!.feedbackText!.isNotEmpty;
}

// ─────────────────────────────────────────────────────────────────────────────
// FEEDBACK CONTENT
// ─────────────────────────────────────────────────────────────────────────────

class FeedbackContent {
  final int? feedbackCount;
  final String? feedbackText;
  final List<String>? keyLearnings;
  final List<String>? challengesFaced;
  final List<MediaUrl>? mediaUrls;

  const FeedbackContent({
    this.feedbackCount,
    this.feedbackText,
    this.keyLearnings,
    this.challengesFaced,
    this.mediaUrls,
  });

  factory FeedbackContent.fromJson(Map<String, dynamic> json) =>
      FeedbackContent(
        feedbackCount: _parseNullableInt(json['feedback_count']),
        feedbackText: json['feedback_text']?.toString(),
        keyLearnings: _asStringList(json['key_learnings']),
        challengesFaced: _asStringList(json['challenges_faced']),
        mediaUrls: json['media_urls'] != null
            ? _asList(json['media_urls'], MediaUrl.fromJson)
            : null,
      );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['feedback_count'] = feedbackCount;
    data['feedback_text'] = feedbackText;
    data['key_learnings'] = keyLearnings;
    data['challenges_faced'] = challengesFaced;
    if (mediaUrls != null) {
      data['media_urls'] = mediaUrls!.map((e) => e.toJson()).toList();
    }
    return data;
  }

  FeedbackContent copyWith({
    int? feedbackCount,
    String? feedbackText,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
    List<MediaUrl>? mediaUrls,
  }) => FeedbackContent(
    feedbackCount: feedbackCount ?? this.feedbackCount,
    feedbackText: feedbackText ?? this.feedbackText,
    keyLearnings: keyLearnings ?? this.keyLearnings,
    challengesFaced: challengesFaced ?? this.challengesFaced,
    mediaUrls: mediaUrls ?? this.mediaUrls,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MEDIA URL
// ─────────────────────────────────────────────────────────────────────────────

class MediaUrl {
  final String? type;
  final String? url;

  const MediaUrl({this.type, this.url});

  factory MediaUrl.fromJson(Map<String, dynamic> json) =>
      MediaUrl(type: json['type']?.toString(), url: json['url']?.toString());

  Map<String, dynamic> toJson() => {'type': type, 'url': url};
}

// ─────────────────────────────────────────────────────────────────────────────
// DAILY METRICS (R2: Source of truth for all calculations, R5: status, R6: quality)
// ─────────────────────────────────────────────────────────────────────────────

class DailyMetrics {
  final int? progress;
  final int? pointsEarned;
  final int? penaltyPoints;
  final String? penaltyReason;
  final int? netPoints;
  final double? rating;
  final double? timeSpentHours;
  final bool? isComplete;
  final String? status; // R5: completed|overdue|missed
  final String?
  submissionQuality; // R6: exceptional|excellent|good|fair|poor|insufficient
  final bool isVisibleToPublic;

  const DailyMetrics({
    this.progress,
    this.pointsEarned,
    this.penaltyPoints,
    this.penaltyReason,
    this.netPoints,
    this.rating,
    this.timeSpentHours,
    this.isComplete,
    this.status,
    this.submissionQuality,
    this.isVisibleToPublic = true,
  });

  factory DailyMetrics.fromJson(Map<String, dynamic> json) => DailyMetrics(
    progress: _parseNullableInt(json['progress']),
    pointsEarned: _parseNullableInt(json['points_earned']),
    penaltyPoints: _parseNullableInt(json['penalty_points']),
    penaltyReason: json['penalty_reason']?.toString(),
    netPoints: _parseNullableInt(json['net_points']),
    rating: _parseNullableDouble(json['rating']),
    timeSpentHours: _parseNullableDouble(json['time_spent_hours']),
    isComplete: _parseNullableBool(json['is_complete']),
    status: json['status']?.toString(),
    submissionQuality: json['submission_quality']?.toString(),
    isVisibleToPublic: _parseNullableBool(json['is_visible_to_public']) ?? true,
  );

  Map<String, dynamic> toJson() => {
    'progress': progress,
    'points_earned': pointsEarned,
    'penalty_points': penaltyPoints,
    if (penaltyReason != null) 'penalty_reason': penaltyReason,
    'net_points': netPoints,
    'rating': rating,
    'time_spent_hours': timeSpentHours,
    'is_complete': isComplete,
    'status': status,
    'submission_quality': submissionQuality,
    'is_visible_to_public': isVisibleToPublic,
  };

  DailyMetrics copyWith({
    int? progress,
    int? pointsEarned,
    int? penaltyPoints,
    String? penaltyReason,
    int? netPoints,
    double? rating,
    double? timeSpentHours,
    bool? isComplete,
    String? status,
    String? submissionQuality,
    bool? isVisibleToPublic,
  }) => DailyMetrics(
    progress: progress ?? this.progress,
    pointsEarned: pointsEarned ?? this.pointsEarned,
    penaltyPoints: penaltyPoints ?? this.penaltyPoints,
    penaltyReason: penaltyReason ?? this.penaltyReason,
    netPoints: netPoints ?? this.netPoints,
    rating: rating ?? this.rating,
    timeSpentHours: timeSpentHours ?? this.timeSpentHours,
    isComplete: isComplete ?? this.isComplete,
    status: status ?? this.status,
    submissionQuality: submissionQuality ?? this.submissionQuality,
    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DAY INSIGHTS (R3: Single structured object, R10: generated once at end_time)
// ─────────────────────────────────────────────────────────────────────────────

class DayInsights {
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final DayPatterns? patterns;
  final List<String>? recommendations;
  final double? performanceScore;
  final String? comparedToPlan;
  final String? tomorrowFocus;
  final String? milestoneAlert;

  const DayInsights({
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.recommendations,
    this.performanceScore,
    this.comparedToPlan,
    this.tomorrowFocus,
    this.milestoneAlert,
  });

  factory DayInsights.fromJson(Map<String, dynamic> json) => DayInsights(
    strengths: _asStringList(json['strengths']),
    areasForImprovement: _asStringList(json['areas_for_improvement']),
    patterns: json['patterns'] != null
        ? DayPatterns.fromJson(_asMap(json['patterns']))
        : null,
    recommendations: _asStringList(json['recommendations']),
    performanceScore: _parseNullableDouble(json['performance_score']),
    comparedToPlan: json['compared_to_plan']?.toString(),
    tomorrowFocus: json['tomorrow_focus']?.toString(),
    milestoneAlert: json['milestone_alert']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    'recommendations': recommendations,
    'performance_score': performanceScore,
    'compared_to_plan': comparedToPlan,
    'tomorrow_focus': tomorrowFocus,
    'milestone_alert': milestoneAlert,
  };

  DayInsights copyWith({
    List<String>? strengths,
    List<String>? areasForImprovement,
    DayPatterns? patterns,
    List<String>? recommendations,
    double? performanceScore,
    String? comparedToPlan,
    String? tomorrowFocus,
    String? milestoneAlert,
  }) => DayInsights(
    strengths: strengths ?? this.strengths,
    areasForImprovement: areasForImprovement ?? this.areasForImprovement,
    patterns: patterns ?? this.patterns,
    recommendations: recommendations ?? this.recommendations,
    performanceScore: performanceScore ?? this.performanceScore,
    comparedToPlan: comparedToPlan ?? this.comparedToPlan,
    tomorrowFocus: tomorrowFocus ?? this.tomorrowFocus,
    milestoneAlert: milestoneAlert ?? this.milestoneAlert,
  );
}

class DayPatterns {
  final String? energyLevel;
  final String? completionTime;
  final String? weatherConditions;
  final String? perceivedDifficulty;

  const DayPatterns({
    this.energyLevel,
    this.completionTime,
    this.weatherConditions,
    this.perceivedDifficulty,
  });

  factory DayPatterns.fromJson(Map<String, dynamic> json) => DayPatterns(
    energyLevel: json['energy_level']?.toString(),
    completionTime: json['completion_time']?.toString(),
    weatherConditions: json['weather_conditions']?.toString(),
    perceivedDifficulty: json['perceived_difficulty']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'energy_level': energyLevel,
    'completion_time': completionTime,
    'weather_conditions': weatherConditions,
    'perceived_difficulty': perceivedDifficulty,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// SOCIAL INFO
// ─────────────────────────────────────────────────────────────────────────────

class LongGoalSocialInfo {
  final bool? isPosted;
  final String? visibility;
  final String? postId;
  final int? likesCount;
  final int? commentsCount;
  final int? sharesCount;
  final String? postedAt;
  final PostInsights? postInsights;
  final SectionVisibilitySettings? visibilitySettings;

  const LongGoalSocialInfo({
    this.isPosted,
    this.visibility,
    this.postId,
    this.likesCount,
    this.commentsCount,
    this.sharesCount,
    this.postedAt,
    this.postInsights,
    this.visibilitySettings,
  });

  factory LongGoalSocialInfo.fromJson(Map<String, dynamic> json) =>
      LongGoalSocialInfo(
        isPosted: _parseNullableBool(json['is_posted']),
        visibility: json['visibility']?.toString(),
        postId: json['post_id']?.toString(),
        likesCount: _parseNullableInt(json['likes_count']),
        commentsCount: _parseNullableInt(json['comments_count']),
        sharesCount: _parseNullableInt(json['shares_count']),
        postedAt: json['posted_at']?.toString(),
        postInsights: json['post_insights'] != null
            ? PostInsights.fromJson(_asMap(json['post_insights']))
            : null,
        visibilitySettings: json['visibility_settings'] != null
            ? SectionVisibilitySettings.fromJson(
                _asMap(json['visibility_settings']),
              )
            : null,
      );

  Map<String, dynamic> toJson() => {
    'is_posted': isPosted,
    'visibility': visibility,
    'post_id': postId,
    'likes_count': likesCount,
    'comments_count': commentsCount,
    'shares_count': sharesCount,
    'posted_at': postedAt,
    'post_insights': postInsights?.toJson(),
    if (visibilitySettings != null)
      'visibility_settings': visibilitySettings!.toJson(),
  };

  LongGoalSocialInfo copyWith({
    bool? isPosted,
    String? visibility,
    String? postId,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    String? postedAt,
    PostInsights? postInsights,
    SectionVisibilitySettings? visibilitySettings,
  }) => LongGoalSocialInfo(
    isPosted: isPosted ?? this.isPosted,
    visibility: visibility ?? this.visibility,
    postId: postId ?? this.postId,
    likesCount: likesCount ?? this.likesCount,
    commentsCount: commentsCount ?? this.commentsCount,
    sharesCount: sharesCount ?? this.sharesCount,
    postedAt: postedAt ?? this.postedAt,
    postInsights: postInsights ?? this.postInsights,
    visibilitySettings: visibilitySettings ?? this.visibilitySettings,
  );
}

class PostInsights {
  final String? engagementRate;
  final int? reach;
  final String? audienceSentiment;
  final List<TopComment>? topComments;

  const PostInsights({
    this.engagementRate,
    this.reach,
    this.audienceSentiment,
    this.topComments,
  });

  factory PostInsights.fromJson(Map<String, dynamic> json) => PostInsights(
    engagementRate: json['engagement_rate']?.toString(),
    reach: _parseNullableInt(json['reach']),
    audienceSentiment: json['audience_sentiment']?.toString(),
    topComments: _asList(json['top_comments'], TopComment.fromJson),
  );

  Map<String, dynamic> toJson() => {
    'engagement_rate': engagementRate,
    'reach': reach,
    'audience_sentiment': audienceSentiment,
    'top_comments': topComments?.map((c) => c.toJson()).toList(),
  };
}

class TopComment {
  final String? user;
  final String? text;
  final String? timestamp;

  const TopComment({this.user, this.text, this.timestamp});

  factory TopComment.fromJson(Map<String, dynamic> json) => TopComment(
    user: json['user']?.toString(),
    text: json['text']?.toString(),
    timestamp: json['timestamp']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'user': user,
    'text': text,
    'timestamp': timestamp,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARE INFO
// ─────────────────────────────────────────────────────────────────────────────

class LongGoalShareInfo {
  final bool? isShared;
  final String? shareType;
  final String? shareLink;
  final int? shareCount;
  final String? lastSharedAt;
  final ShareAnalytics? shareAnalytics;
  final bool? isVisibleToPublic;

  const LongGoalShareInfo({
    this.isShared,
    this.shareType,
    this.shareLink,
    this.shareCount,
    this.lastSharedAt,
    this.shareAnalytics,
    this.isVisibleToPublic = true,
  });

  factory LongGoalShareInfo.fromJson(Map<String, dynamic> json) =>
      LongGoalShareInfo(
        isShared: _parseNullableBool(json['is_shared']),
        shareType: json['share_type']?.toString(),
        shareLink: json['share_link']?.toString(),
        shareCount: _parseNullableInt(json['share_count']),
        lastSharedAt: json['last_shared_at']?.toString(),
        shareAnalytics: json['share_analytics'] != null
            ? ShareAnalytics.fromJson(_asMap(json['share_analytics']))
            : null,
        isVisibleToPublic:
            _parseNullableBool(json['is_visible_to_public']) ?? true,
      );

  Map<String, dynamic> toJson() => {
    'is_shared': isShared,
    'share_type': shareType,
    'share_link': shareLink,
    'share_count': shareCount,
    'last_shared_at': lastSharedAt,
    'share_analytics': shareAnalytics?.toJson(),
    'is_visible_to_public': isVisibleToPublic,
  };

  LongGoalShareInfo copyWith({
    bool? isShared,
    String? shareType,
    String? shareLink,
    int? shareCount,
    String? lastSharedAt,
    ShareAnalytics? shareAnalytics,
    bool? isVisibleToPublic,
  }) => LongGoalShareInfo(
    isShared: isShared ?? this.isShared,
    shareType: shareType ?? this.shareType,
    shareLink: shareLink ?? this.shareLink,
    shareCount: shareCount ?? this.shareCount,
    lastSharedAt: lastSharedAt ?? this.lastSharedAt,
    shareAnalytics: shareAnalytics ?? this.shareAnalytics,
    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );
}

class SharedWithUser {
  final String userId;
  final String displayName;
  final String? profileImage;
  final DateTime sharedAt;
  final String shareDuration;
  final bool isRevoked;

  SharedWithUser({
    required this.userId,
    required this.displayName,
    this.profileImage,
    required this.sharedAt,
    this.shareDuration = 'always',
    this.isRevoked = false,
  });

  factory SharedWithUser.fromJson(dynamic v) {
    final json = _asMap(v);
    return SharedWithUser(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
      profileImage: json['profile_image']?.toString(),
      sharedAt: json['shared_at'] != null
          ? (DateTime.tryParse(json['shared_at'].toString())?.toLocal() ??
                DateTime.now())
          : DateTime.now(),
      shareDuration: json['share_duration']?.toString() ?? 'always',
      isRevoked: _parseNullableBool(json['is_revoked']) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'display_name': displayName,
    if (profileImage != null) 'profile_image': profileImage,
    'shared_at': sharedAt.toUtc().toIso8601String(),
    'share_duration': shareDuration,
    'is_revoked': isRevoked,
  };

  SharedWithUser copyWith({
    String? userId,
    String? displayName,
    String? profileImage,
    DateTime? sharedAt,
    String? shareDuration,
    bool? isRevoked,
  }) => SharedWithUser(
    userId: userId ?? this.userId,
    displayName: displayName ?? this.displayName,
    profileImage: profileImage ?? this.profileImage,
    sharedAt: sharedAt ?? this.sharedAt,
    shareDuration: shareDuration ?? this.shareDuration,
    isRevoked: isRevoked ?? this.isRevoked,
  );
}

class ShareAnalytics {
  final int? views;
  final int? uniqueViewers;
  final String? clickThroughRate;
  final int? sharedByOthers;
  final double? sharesPerRecipient;
  final List<SharedWithUser>? sharedWithUsers;

  const ShareAnalytics({
    this.views,
    this.uniqueViewers,
    this.clickThroughRate,
    this.sharedByOthers,
    this.sharesPerRecipient,
    this.sharedWithUsers = const [],
  });

  factory ShareAnalytics.fromJson(Map<String, dynamic> json) => ShareAnalytics(
    views: _parseNullableInt(json['views']),
    uniqueViewers: _parseNullableInt(json['unique_viewers']),
    clickThroughRate: json['click_through_rate']?.toString() ?? '0%',
    sharedByOthers: _parseNullableInt(json['shared_by_others']),
    sharesPerRecipient:
        _parseNullableDouble(json['shares_per_recipient']) ?? 0.0,
    sharedWithUsers: json['shared_with_users'] != null
        ? _asList(json['shared_with_users'], (e) => SharedWithUser.fromJson(e))
        : const [],
  );

  Map<String, dynamic> toJson() => {
    'views': views,
    'unique_viewers': uniqueViewers,
    'click_through_rate': clickThroughRate,
    'shared_by_others': sharedByOthers,
    'shares_per_recipient': sharesPerRecipient,
    'shared_with_users': sharedWithUsers?.map((e) => e.toJson()).toList(),
  };

  ShareAnalytics copyWith({
    int? views,
    int? uniqueViewers,
    String? clickThroughRate,
    int? sharedByOthers,
    double? sharesPerRecipient,
    List<SharedWithUser>? sharedWithUsers,
  }) => ShareAnalytics(
    views: views ?? this.views,
    uniqueViewers: uniqueViewers ?? this.uniqueViewers,
    clickThroughRate: clickThroughRate ?? this.clickThroughRate,
    sharedByOthers: sharedByOthers ?? this.sharedByOthers,
    sharesPerRecipient: sharesPerRecipient ?? this.sharesPerRecipient,
    sharedWithUsers: sharedWithUsers ?? this.sharedWithUsers,
  );
}
