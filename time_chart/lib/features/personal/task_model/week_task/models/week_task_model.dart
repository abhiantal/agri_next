// lib/features/personal/task_model/week_task/models/week_task_model.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../shared_widgets/helper_widgets/section_view_data.dart';

dynamic _parseJsonb(dynamic value) {
  if (value == null) return <String, dynamic>{};
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is String && value.isNotEmpty) {
    try {
      final decoded = json.decode(value);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  return <String, dynamic>{};
}

List<T> _parseJsonbList<T>(dynamic value, T Function(dynamic) parser) {
  if (value == null) return [];
  if (value is Map && value.containsKey('items')) {
    final items = value['items'];
    if (items is List) return items.map((e) => parser(e)).toList();
  }
  if (value is List) return value.map((e) => parser(e)).toList();
  if (value is String && value.isNotEmpty) {
    try {
      final decoded = json.decode(value);
      if (decoded is Map && decoded.containsKey('items')) {
        final items = decoded['items'];
        if (items is List) return items.map((e) => parser(e)).toList();
      }
      if (decoded is List) return decoded.map((e) => parser(e)).toList();
    } catch (_) {}
  }
  return [];
}

class WeekTaskModel {
  final String? id;
  final String? userId;
  final String? categoryId;
  final String? categoryType;
  final String? subTypes;
  final AboutTask? aboutTask;
  final Indicators? indicators;
  final Timeline? timeline;
  final WeeklyInfo? weeklyInfo;
  final Metadata? metadata;
  final Feedback? feedback;
  final WeeklyTaskSocialInfo? socialInfo;
  final WeeklyTaskShareInfo? shareInfo;
  final String? createdAt;
  final String? updatedAt;

  TaskLocationModel? get location => aboutTask?.location;

  const WeekTaskModel({
    this.id,
    this.userId,
    this.categoryId,
    this.categoryType,
    this.subTypes,
    this.aboutTask,
    this.indicators,
    this.timeline,
    this.weeklyInfo,
    this.metadata,
    this.feedback,
    this.socialInfo,
    this.shareInfo,
    this.createdAt,
    this.updatedAt,
  });

  // ─────────────────────────────────────────────────────────────────────
  // Convenience Getters
  // ─────────────────────────────────────────────────────────────────────

  String get title => aboutTask?.taskName ?? '';
  String? get description => aboutTask?.taskDescription;

  bool get isActive {
    final now = DateTime.now();
    final start = timeline?.startDate != null
        ? DateTime.tryParse(timeline!.startDate!)
        : null;
    final end = timeline?.endDate != null
        ? DateTime.tryParse(timeline!.endDate!)
        : null;
    if (start == null || end == null) return false;
    return now.isAfter(start.subtract(const Duration(days: 1))) &&
        now.isBefore(end.add(const Duration(days: 1)));
  }

  bool get isCompleted => indicators?.status == 'completed';

  bool isTaskLocked() {
    final status = indicators?.status?.toLowerCase();
    if (status == 'completed' ||
        status == 'missed' ||
        status == 'failed' ||
        status == 'cancelled') {
      return true;
    }
    final end = timeline?.endDate != null
        ? DateTime.tryParse(timeline!.endDate!)
        : null;
    if (end == null) return false;
    final deadline = DateTime(end.year, end.month, end.day, 23, 59, 59, 999);
    return DateTime.now().isAfter(deadline);
  }

  bool isEndDatePassed() {
    final end = timeline?.endDate != null
        ? DateTime.tryParse(timeline!.endDate!)
        : null;
    if (end == null) return false;
    return DateTime.now().isAfter(
      DateTime(end.year, end.month, end.day, 23, 59, 59),
    );
  }

  Metadata get summary => metadata ?? Metadata.empty;
  List<DailyFeedback> get dailyProgress =>
      feedback?.dailyProgressList?.dailyFeedbacks ?? [];
  int get totalCompletedDays => metadata?.completedDays ?? 0;
  int get totalFeedbacks =>
      dailyProgress.fold<int>(0, (sum, d) => sum + (d.feedbackCount ?? 0));
  int get taskStack =>
      weeklyInfo?.weeks?.where((w) => w.isCompleted == true).length ?? 0;
  int get estimatedHoursPerDay => timeline?.hoursPerDay ?? 0;

  Indicators get safeIndicators => indicators ?? const Indicators();
  AboutTask get safeAboutTask => aboutTask ?? const AboutTask();
  Timeline get safeTimeline => timeline ?? const Timeline();

  bool isDateScheduled(DateTime date) {
    return timeline?.isScheduledDate(date) ?? false;
  }

  DailyFeedback? getProgressForDate(DateTime date) {
    final list = feedback?.dailyProgressList?.dailyFeedbacks;
    if (list == null) return null;
    return list.cast<DailyFeedback?>().firstWhere((d) {
      if (d == null || d.scheduledDate == null) return false;
      final parsed = DateTime.tryParse(d.scheduledDate!);
      if (parsed != null) {
        return parsed.year == date.year &&
            parsed.month == date.month &&
            parsed.day == date.day;
      }
      final parts = d.scheduledDate!.split('-');
      if (parts.length == 3) {
        final day = int.tryParse(parts[0]);
        final month = int.tryParse(parts[1]);
        final year = int.tryParse(parts[2]);
        if (day == date.day && month == date.month && year == date.year) {
          return true;
        }
      }
      return false;
    }, orElse: () => null);
  }

  DateTime getSessionStartTime(DateTime date) {
    final slot = timeline?.dailyTimeSlot;
    final parts = slot?.startTime?.split(':') ?? ['09', '00'];
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts[0]) ?? 9,
      parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
  }

  DateTime getSessionEndTime(DateTime date) {
    final slot = timeline?.dailyTimeSlot;
    final parts = slot?.endTime?.split(':') ?? ['17', '00'];
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts[0]) ?? 17,
      parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
  }

  bool isWithinDailyWindow(DateTime date) {
    final now = DateTime.now();
    final start = getSessionStartTime(date);
    final end = getSessionEndTime(date);
    return now.isAfter(start) && now.isBefore(end);
  }

  bool isDayPastEndTime(DateTime date) {
    final now = DateTime.now();
    final end = getSessionEndTime(date);
    return now.isAfter(end);
  }

  bool isDayBeforeStartTime(DateTime date) {
    final now = DateTime.now();
    final start = getSessionStartTime(date);
    return now.isBefore(start);
  }

  bool isDateOpenForFeedback(DateTime date) {
    if (isTaskLocked()) return false;
    if (!isDateScheduled(date)) return false;
    return isWithinDailyWindow(date);
  }

  bool isDateLocked(DateTime date) {
    if (isTaskLocked()) return true;
    return isDayPastEndTime(date);
  }

  // ============================================================
  // STATUS CALCULATION (Native, Independent)
  // ============================================================

  /// Calculates status for the weekly task or a specific scheduled date.
  /// Strict lifecycle requirements from Week_Task.md:
  /// 1. More than 1 day before startDate -> 'pending'.
  /// 2. Within 1 day before startDate -> 'upcoming'.
  /// 3. Between startDate and endDate -> Strictly 'inProgress'.
  /// 4. At or past endDate -> 'completed' if rating >= 3.5 and progress >= 70% (or all scheduled days done).
  ///    Otherwise 'failed' (high priority) or 'missed'.
  /// 5. Daily session: Strictly 'inProgress' during window, 'completed' or 'missed' past window.
  /// 6. Absolutely NO OVERDUE state exists for weekly tasks.
  String calculateStatus({DateTime? now, DateTime? date}) {
    if (date != null) {
      return calculateDayStatus(date, now: now);
    }

    final currentStatus = indicators?.status;
    const statusOverrides = ['cancelled', 'skipped', 'onhold', 'hold'];
    if (currentStatus != null &&
        statusOverrides.contains(currentStatus.toLowerCase())) {
      return currentStatus;
    }

    final currentTime = now ?? DateTime.now();
    final startDt = timeline?.startDate != null
        ? DateTime.tryParse(timeline!.startDate!)
        : null;
    final endDt = timeline?.endDate != null
        ? DateTime.tryParse(timeline!.endDate!)
        : null;

    // 1. Overall sprint end check
    if (endDt != null) {
      final endOfTask = DateTime(
        endDt.year,
        endDt.month,
        endDt.day,
        23,
        59,
        59,
        999,
      );
      if (currentTime.isAfter(endOfTask)) {
        final completedDays = metadata?.completedDays ?? 0;
        final totalScheduled = metadata?.totalScheduledDays ?? 0;
        final allDone = totalScheduled > 0 && completedDays >= totalScheduled;
        final progress = metadata?.progress ?? 0;
        final rating = metadata?.rating ?? 0.0;
        final completionRateMet = totalScheduled > 0
            ? (completedDays / totalScheduled) >= 0.70
            : true;
        final meetsThresholds =
            progress >= 80 && rating >= 3.5 && completionRateMet;

        if (allDone || meetsThresholds) {
          return 'completed';
        }
        final isHigh = indicators?.priority?.toLowerCase() == 'high';
        return isHigh ? 'failed' : 'missed';
      }
    }

    // 2. Overall sprint start check
    if (startDt != null) {
      final startOfTask = DateTime(startDt.year, startDt.month, startDt.day);
      if (currentTime.isBefore(startOfTask)) {
        final diffHours = startOfTask.difference(currentTime).inHours;
        return diffHours <= 24 ? 'upcoming' : 'pending';
      }
    }

    return 'inProgress';
  }

  /// Calculates the day session status for a specific scheduled date.
  String calculateDayStatus(DateTime date, {DateTime? now}) {
    final dayProgress = getProgressForDate(date);
    final currentStatus = dayProgress?.metrics?.status;
    if (currentStatus == 'skipped') return 'skipped';
    if (!isDateScheduled(date)) return 'restDay';

    final currentTime = now ?? DateTime.now();
    final sessionStart = getSessionStartTime(date);
    final sessionEnd = getSessionEndTime(date);
    final feedbackCount = dayProgress?.feedbackCount ?? 0;

    // 1. Before session window
    if (currentTime.isBefore(sessionStart)) {
      final diffHours = sessionStart.difference(currentTime).inHours;
      return diffHours <= 1 ? 'upcoming' : 'pending';
    }

    // 2. Between startingTime and endingTime -> Strictly In Progress
    if (currentTime.isBefore(sessionEnd)) {
      return 'inProgress';
    }

    // 3. Past endingTime -> Completed if feedback present, Missed/Failed if absent.
    // Absolutely NO OVERDUE!
    if (feedbackCount > 0) {
      return 'completed';
    }
    final isHigh = indicators?.priority?.toLowerCase() == 'high';
    return isHigh ? 'failed' : 'missed';
  }

  static DateTime? _parseWeekDateOnly(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (m != null) {
      final y = int.tryParse(m.group(1)!);
      final mo = int.tryParse(m.group(2)!);
      final d = int.tryParse(m.group(3)!);
      if (y != null && mo != null && d != null) {
        return DateTime(y, mo, d);
      }
    }
    final parsed = DateTime.tryParse(trimmed);
    return parsed != null
        ? DateTime(parsed.year, parsed.month, parsed.day)
        : null;
  }

  /// Builds day-by-day status items for a single [week] of this weekly task.
  List<WeekDayPlanItem> buildWeekDayPlans(Week week, {DateTime? now}) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);

    var wStart = _parseWeekDateOnly(week.startDate);
    var wEnd = _parseWeekDateOnly(week.endDate);
    final taskStart = _parseWeekDateOnly(timeline?.startDate);
    if (wStart == null && taskStart != null && (week.weekNumber ?? 0) > 0) {
      wStart = DateTime(
        taskStart.year,
        taskStart.month,
        taskStart.day + ((week.weekNumber! - 1) * 7),
      );
      wEnd ??= DateTime(wStart.year, wStart.month, wStart.day + 6);
    }
    if (wStart == null || wEnd == null || wStart.isAfter(wEnd)) {
      return const [];
    }

    final missedDateSet = (metadata?.missedDates ?? const <String>[])
        .map(_parseWeekDateOnly)
        .whereType<DateTime>()
        .map((d) => DateFormat('yyyy-MM-dd').format(d))
        .toSet();

    final weekHasLogs =
        (feedback?.dailyProgressList?.dailyFeedbacks ?? const <DailyFeedback>[])
            .any((f) {
              final d = _parseWeekDateOnly(f.scheduledDate);
              return d != null && !d.isBefore(wStart!) && !d.isAfter(wEnd!);
            });
    final m = week.metrics;
    final syntheticCompletedWeek =
        !weekHasLogs &&
        week.isCompleted == true &&
        (m?.missedDays ?? 0) == 0 &&
        (m?.totalScheduledDays ?? 0) > 0 &&
        (m?.completedDays ?? 0) >= (m?.totalScheduledDays ?? 0);

    final taskName = (aboutTask?.taskName ?? '').trim();
    final items = <WeekDayPlanItem>[];
    var cursor = wStart;
    var guard = 0;

    while (!cursor.isAfter(wEnd) && guard < 31) {
      guard++;
      final dayName = DateFormat('EEEE').format(cursor);
      final key = DateFormat('yyyy-MM-dd').format(cursor);
      final scheduled = isDateScheduled(cursor);
      final fb = getProgressForDate(cursor);
      final fbCount = fb?.feedbackCount ?? 0;
      final isToday = cursor == today;

      if (!scheduled) {
        items.add(
          WeekDayPlanItem(
            dayName: dayName,
            date: cursor,
            status: WeekDayPlanStatus.restDay,
            note: 'Rest / off day',
            isToday: isToday,
            isScheduled: false,
          ),
        );
      } else if (fbCount > 0 || fb?.isComplete == true) {
        final prog = (fb?.metrics?.progress ?? 100).clamp(0, 100);
        final status = fb?.metrics?.status?.toLowerCase() == 'inprogress'
            ? WeekDayPlanStatus.inProgress
            : WeekDayPlanStatus.completed;
        final rawText = (fb?.content?.feedbackText ?? '').trim();
        items.add(
          WeekDayPlanItem(
            dayName: dayName,
            date: cursor,
            status: status,
            planText: taskName.isNotEmpty ? taskName : null,
            note: rawText.isNotEmpty
                ? (rawText.length > 72
                      ? '${rawText.substring(0, 71)}…'
                      : rawText)
                : 'Completed',
            pointsEarned: fb?.metrics?.pointsEarned ?? 0,
            penaltyPoints: fb?.metrics?.penaltyPoints ?? 0,
            progress: prog,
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
            planText: taskName.isNotEmpty ? taskName : null,
            note: 'Week completed',
            progress: 100,
            isToday: isToday,
            isScheduled: true,
          ),
        );
      } else {
        final rawSt = missedDateSet.contains(key)
            ? 'missed'
            : calculateDayStatus(cursor, now: refNow);
        final WeekDayPlanStatus mappedStatus;
        if (rawSt == 'missed' || rawSt == 'failed') {
          mappedStatus = WeekDayPlanStatus.missed;
        } else if (rawSt == 'skipped') {
          mappedStatus = WeekDayPlanStatus.skipped;
        } else if (rawSt == 'restDay') {
          mappedStatus = WeekDayPlanStatus.restDay;
        } else if (cursor.isAfter(today)) {
          mappedStatus = WeekDayPlanStatus.upcoming;
        } else {
          mappedStatus = switch (rawSt) {
            'completed' => WeekDayPlanStatus.completed,
            'inProgress' => WeekDayPlanStatus.inProgress,
            'pending' || 'upcoming' => WeekDayPlanStatus.pending,
            _ => WeekDayPlanStatus.restDay,
          };
        }
        final note = switch (mappedStatus) {
          WeekDayPlanStatus.missed => 'Missed scheduled session',
          WeekDayPlanStatus.inProgress => 'Active session in progress',
          WeekDayPlanStatus.pending => isToday ? 'Pending today' : 'Pending',
          WeekDayPlanStatus.upcoming => 'Scheduled ahead',
          WeekDayPlanStatus.skipped => 'Day skipped',
          _ => null,
        };
        items.add(
          WeekDayPlanItem(
            dayName: dayName,
            date: cursor,
            status: mappedStatus,
            planText: taskName.isNotEmpty ? taskName : null,
            note: note,
            penaltyPoints: fb?.metrics?.penaltyPoints ?? 0,
            progress: (fb?.metrics?.progress ?? 0).clamp(0, 100),
            isToday: isToday,
            isScheduled: true,
          ),
        );
      }

      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }

    return items;
  }

  /// Maps all weeks of this weekly task into [WeekViewData] objects for
  /// [WeeklyInfoSection].
  List<WeekViewData> buildWeekViewDataList({DateTime? now}) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final weeks = weeklyInfo?.weeks ?? const <Week>[];
    final taskLocked = isTaskLocked();

    return weeks.map((w) {
      final m = w.metrics;
      final wStart = _parseWeekDateOnly(w.startDate);
      final wEnd = _parseWeekDateOnly(w.endDate);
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
      final isLocked = (w.isCompleted == true) || isWeekPast || taskLocked;
      final isCurrentWeek =
          wStart != null &&
          wEnd != null &&
          !today.isBefore(wStart) &&
          !today.isAfter(wEnd);

      final achievementTitles = (w.weeklyInsights?.achievements ?? [])
          .map((a) => a.title ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      final goalText = w.weeklyInsights?.milestones?.isNotEmpty == true
          ? w.weeklyInsights!.milestones!.join(', ')
          : null;

      final dayPlans = buildWeekDayPlans(w, now: refNow);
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
      final pendingDates = scheduledPlans
          .where(
            (d) =>
                d.date != null &&
                (d.status == WeekDayPlanStatus.pending ||
                    d.status == WeekDayPlanStatus.inProgress),
          )
          .map((d) => DateFormat('yyyy-MM-dd').format(d.date!))
          .toList();

      return WeekViewData(
        weekLabel: w.weekNumber != null ? 'Week ${w.weekNumber}' : 'Week',
        weekNumber: w.weekNumber ?? 0,
        startDate: wStart,
        endDate: wEnd,
        isCompleted: w.isCompleted == true,
        isLocked: isLocked,
        isCurrentWeek: isCurrentWeek,
        mood: null,
        goalText: goalText,
        dayPlans: dayPlans,
        bestDay: w.weeklyInsights?.patterns?.bestDay,
        challengingDay: w.weeklyInsights?.patterns?.challengingDay,
        progress: m?.progress ?? 0,
        pointsEarned: m?.pointsEarned ?? 0,
        penaltyPoints: m?.penaltyPoints ?? 0,
        netPoints: m?.netPoints ?? 0,
        rating: m?.rating ?? 0.0,
        completedDays: scheduledPlans.isNotEmpty
            ? calcCompleted
            : (m?.completedDays ?? 0),
        missedDays: scheduledPlans.isNotEmpty
            ? calcMissed
            : (m?.missedDays ?? 0),
        overdueDays: calcOverdue,
        pendingDays: calcPending,
        totalScheduledDays: (m?.totalScheduledDays ?? 0) > 0
            ? m!.totalScheduledDays!
            : scheduledPlans.length,
        streakDays: m?.streakDays ?? 0,
        consistencyPercentage: m?.consistencyPercentage ?? 0,
        pendingDates: pendingDates,
        strengths: w.weeklyInsights?.strengths ?? [],
        recommendations: w.weeklyInsights?.recommendations ?? [],
        areasForImprovement: w.weeklyInsights?.areasForImprovement ?? [],
        achievements: achievementTitles,
        isVisibleToPublic: m?.isVisibleToPublic ?? true,
      );
    }).toList();
  }

  // ============================================================
  // RATING & PROGRESS OPTIMIZED CALCULATOR (0 to 5, 0 to 100)
  // ============================================================

  /// Calculates optimized rating (0.0 to 5.0) and progress (0 to 100) from final score.
  static Map<String, dynamic> calculateRatingAndProgress(
    int finalScore, {
    int maxPossiblePoints = 50,
  }) {
    if (finalScore <= 0) {
      return {'rating': 0.0, 'progress': 0};
    }

    final int progress = ((finalScore / maxPossiblePoints) * 100).round().clamp(
      0,
      100,
    );

    double rating;
    if (finalScore < 10) {
      rating = 1.0;
    } else if (finalScore < 20) {
      rating = 2.0;
    } else if (finalScore < 35) {
      rating = 3.0;
    } else if (finalScore < 45) {
      rating = 4.0;
    } else if (finalScore < 50) {
      rating = 4.5;
    } else {
      rating = 5.0;
    }

    final clampedRating = (rating * 10).roundToDouble() / 10.0;
    return {'rating': clampedRating.clamp(0.0, 5.0), 'progress': progress};
  }

  /// Duration Bonus credited ONE TIME directly to task metadata based on scheduled hoursPerDay.
  static int calculateDurationBonus(int hoursPerDay) {
    if (hoursPerDay < 1) return 5;
    if (hoursPerDay <= 2) return 10;
    if (hoursPerDay <= 3) return 15;
    if (hoursPerDay <= 4) return 20;
    if (hoursPerDay <= 5) return 30;
    if (hoursPerDay <= 6) return 40;
    if (hoursPerDay <= 7) return 50;
    if (hoursPerDay <= 8) return 70;
    if (hoursPerDay <= 9) return 80;
    return 100;
  }

  factory WeekTaskModel.fromJson(Map<String, dynamic> json) {
    return WeekTaskModel(
      id: json['id']?.toString(),
      userId: (json['user_id'] ?? json['userId'])?.toString(),
      categoryId: (json['category_id'] ?? json['categoryId'])?.toString(),
      categoryType: (json['category_type'] ?? json['categoryType'])?.toString(),
      subTypes: (json['sub_types'] ?? json['subTypes'])?.toString(),
      aboutTask: json['about_task'] != null
          ? AboutTask.fromJson(_parseJsonb(json['about_task']))
          : null,
      indicators: json['indicators'] != null
          ? Indicators.fromJson(_parseJsonb(json['indicators']))
          : null,
      timeline: json['timeline'] != null
          ? Timeline.fromJson(_parseJsonb(json['timeline']))
          : null,
      weeklyInfo: (json['weekly_info'] ?? json['weeklyInfo']) != null
          ? WeeklyInfo.fromJson(
              _parseJsonb(json['weekly_info'] ?? json['weeklyInfo']),
            )
          : null,
      metadata: json['metadata'] != null
          ? Metadata.fromJson(_parseJsonb(json['metadata']))
          : null,
      feedback: json['feedback'] != null
          ? Feedback.fromJson(_parseJsonb(json['feedback']))
          : null,
      socialInfo: (json['social_info'] ?? json['socialInfo']) != null
          ? WeeklyTaskSocialInfo.fromJson(
              _parseJsonb(json['social_info'] ?? json['socialInfo']),
            )
          : null,
      shareInfo: (json['share_info'] ?? json['shareInfo']) != null
          ? WeeklyTaskShareInfo.fromJson(
              _parseJsonb(json['share_info'] ?? json['shareInfo']),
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
    if (aboutTask != null) data['about_task'] = jsonEncode(aboutTask!.toJson());
    if (indicators != null) {
      data['indicators'] = jsonEncode(indicators!.toJson());
    }
    if (timeline != null) data['timeline'] = jsonEncode(timeline!.toJson());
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
    'title': aboutTask?.taskName ?? 'Weekly Task',
    'category': categoryType ?? '',
    'category_id': categoryId ?? '',
    'date': timeline?.startDate ?? timeline?.endDate ?? '',
    'priority': indicators?.priority ?? '',
    'status': indicators?.status ?? '',
    'checklist_total': weeklyInfo?.totalWeeks ?? 0,
    'checklist_done': metadata?.completedDays ?? 0,
    'weekly_task_url': aboutTask?.mediaUrl ?? '',
  };

  WeekTaskModel copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? categoryType,
    String? subTypes,
    AboutTask? aboutTask,
    Indicators? indicators,
    Timeline? timeline,
    WeeklyInfo? weeklyInfo,
    Metadata? metadata,
    Feedback? feedback,
    WeeklyTaskSocialInfo? socialInfo,
    WeeklyTaskShareInfo? shareInfo,
    String? createdAt,
    String? updatedAt,
  }) {
    return WeekTaskModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryId: categoryId ?? this.categoryId,
      categoryType: categoryType ?? this.categoryType,
      subTypes: subTypes ?? this.subTypes,
      aboutTask: aboutTask ?? this.aboutTask,
      indicators: indicators ?? this.indicators,
      timeline: timeline ?? this.timeline,
      weeklyInfo: weeklyInfo ?? this.weeklyInfo,
      metadata: metadata ?? this.metadata,
      feedback: feedback ?? this.feedback,
      socialInfo: socialInfo ?? this.socialInfo,
      shareInfo: shareInfo ?? this.shareInfo,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  List<Color> getCardGradient({required bool isDarkMode}) {
    return CardColorHelper.getTaskCardGradient(
      priority: indicators?.priority ?? 'normal',
      status: indicators?.status ?? 'pending',
      progress: metadata?.progress ?? 0,
      isDarkMode: isDarkMode,
    );
  }

  /// Formats a [Duration] as H:MM:SS (e.g. 1:05:30).
  static String formatDurationHMS(Duration duration) {
    final h = duration.inHours;
    final m = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

// ============================================================
// ABOUT TASK
// ============================================================

class AboutTask {
  final String? taskName;
  final String? taskDescription;
  final String? mediaUrl;
  final TaskLocationModel? location;

  const AboutTask({
    this.taskName,
    this.taskDescription,
    this.mediaUrl,
    this.location,
  });

  factory AboutTask.fromJson(Map<String, dynamic> json) => AboutTask(
    taskName: json['task_name']?.toString(),
    taskDescription: json['task_description']?.toString(),
    mediaUrl: json['media_url']?.toString(),
    location: json['location'] != null
        ? TaskLocationModel.fromJson(json['location'])
        : null,
  );

  Map<String, dynamic> toJson() => {
    'task_name': taskName,
    'task_description': taskDescription,
    'media_url': mediaUrl,
    if (location != null && location!.isNotEmpty)
      'location': location!.toJson(),
  };

  AboutTask copyWith({
    String? taskName,
    String? taskDescription,
    String? mediaUrl,
    TaskLocationModel? location,
  }) => AboutTask(
    taskName: taskName ?? this.taskName,
    taskDescription: taskDescription ?? this.taskDescription,
    mediaUrl: mediaUrl ?? this.mediaUrl,
    location: location ?? this.location,
  );
}

// ============================================================
// INDICATORS
// ============================================================

class Indicators {
  final String? status;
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
    currentStreak: (json['current_streak'] as num?)?.toInt(),
    bestStreak: (json['best_streak'] as num?)?.toInt(),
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

// ============================================================
// TIMELINE
// ============================================================

class Timeline {
  final bool? isUnspecified;
  final List<String>? workingDays;
  final int? hoursPerDay;
  final String? startDate;
  final String? endDate;
  final DailyTimeSlot? dailyTimeSlot;
  final int? totalWeeks;
  final int? totalDays;
  final String? timezone;

  const Timeline({
    this.isUnspecified,
    this.workingDays,
    this.hoursPerDay,
    this.startDate,
    this.endDate,
    this.dailyTimeSlot,
    this.totalWeeks,
    this.totalDays,
    this.timezone,
  });

  bool isScheduledDate(DateTime date) {
    if (startDate == null || endDate == null) return false;
    final start = DateTime.tryParse(startDate!);
    final end = DateTime.tryParse(endDate!);
    if (start == null || end == null) return false;

    final normDate = DateTime(date.year, date.month, date.day);
    final normStart = DateTime(start.year, start.month, start.day);
    final normEnd = DateTime(end.year, end.month, end.day);

    if (normDate.isBefore(normStart) || normDate.isAfter(normEnd)) return false;

    final weekdayStr = DateFormat('EEEE').format(date).toLowerCase();
    return workingDays?.any((d) => d.trim().toLowerCase() == weekdayStr) ??
        false;
  }

  DateTime get startingDate => startDate != null
      ? DateTime.tryParse(startDate!) ?? DateTime.now()
      : DateTime.now();
  DateTime get expectedEndingDate => endDate != null
      ? DateTime.tryParse(endDate!) ?? DateTime.now()
      : DateTime.now();
  String get startingTime => dailyTimeSlot?.startTime ?? '09:00';
  String get endingTime => dailyTimeSlot?.endTime ?? '17:00';
  List<String> get taskDays => workingDays ?? [];
  Duration get taskDuration => Duration(hours: hoursPerDay ?? 1);
  List<String> get scheduledDays => workingDays ?? [];
  int get totalScheduledDays => totalDays ?? 0;

  int get computedTotalDays {
    if (totalDays != null && totalDays! > 0) return totalDays!;
    if (startDate == null || endDate == null) return 0;
    final start = DateTime.tryParse(startDate!);
    final end = DateTime.tryParse(endDate!);
    if (start == null || end == null) return 0;
    return end.difference(start).inDays.abs() + 1;
  }

  int get computedTotalWeeks {
    if (totalWeeks != null && totalWeeks! > 0) return totalWeeks!;
    final d = computedTotalDays;
    return (d / 7).ceil();
  }

  int get estimatedHoursPerDay => hoursPerDay ?? 0;

  Timeline copyWith({
    bool? isUnspecified,
    List<String>? workingDays,
    int? hoursPerDay,
    String? startDate,
    String? endDate,
    DailyTimeSlot? dailyTimeSlot,
    int? totalWeeks,
    int? totalDays,
    String? timezone,
  }) {
    return Timeline(
      isUnspecified: isUnspecified ?? this.isUnspecified,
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

  factory Timeline.fromJson(Map<String, dynamic> json) {
    final rawWorkingDays = json['working_days'] ?? json['workingDays'];
    final rawDailySlot = json['daily_time_slot'] ?? json['dailyTimeSlot'];
    return Timeline(
      isUnspecified: (json['is_unspecified'] ?? json['isUnspecified']) as bool?,
      workingDays: (rawWorkingDays as List?)?.map((e) => e.toString()).toList(),
      hoursPerDay: ((json['hours_per_day'] ?? json['hoursPerDay']) as num?)
          ?.toInt(),
      startDate: (json['start_date'] ?? json['startDate'])?.toString(),
      endDate: (json['end_date'] ?? json['endDate'])?.toString(),
      dailyTimeSlot: rawDailySlot != null
          ? DailyTimeSlot.fromJson(_parseJsonb(rawDailySlot))
          : null,
      totalWeeks: ((json['total_weeks'] ?? json['totalWeeks']) as num?)
          ?.toInt(),
      totalDays: ((json['total_days'] ?? json['totalDays']) as num?)?.toInt(),
      timezone: json['timezone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'is_unspecified': isUnspecified,
    'working_days': workingDays,
    'hours_per_day': hoursPerDay,
    'start_date': startDate,
    'end_date': endDate,
    if (dailyTimeSlot != null) 'daily_time_slot': dailyTimeSlot!.toJson(),
    'total_weeks': totalWeeks,
    'total_days': totalDays,
    'timezone': timezone,
  };
}

class DailyTimeSlot {
  final String? startTime;
  final String? endTime;

  const DailyTimeSlot({this.startTime, this.endTime});

  factory DailyTimeSlot.fromJson(Map<String, dynamic> json) => DailyTimeSlot(
    startTime: (json['start_time'] ?? json['startTime'])?.toString(),
    endTime: (json['end_time'] ?? json['endTime'])?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'start_time': startTime,
    'end_time': endTime,
  };
}

// ============================================================
// WEEKLY INFO & WEEK
// ============================================================

class WeeklyInfo {
  final String? currentWeek;
  final int? totalWeeks;
  final List<Week>? weeks;

  const WeeklyInfo({this.currentWeek, this.totalWeeks, this.weeks});

  factory WeeklyInfo.fromJson(Map<String, dynamic> json) => WeeklyInfo(
    currentWeek: json['current_week']?.toString(),
    totalWeeks: (json['total_weeks'] as num?)?.toInt(),
    weeks: json['weeks'] != null
        ? _parseJsonbList(json['weeks'], (e) => Week.fromJson(e))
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
    List<Week>? weeks,
  }) => WeeklyInfo(
    currentWeek: currentWeek ?? this.currentWeek,
    totalWeeks: totalWeeks ?? this.totalWeeks,
    weeks: weeks ?? this.weeks,
  );
}

class Week {
  final String? weekId;
  final int? weekNumber;
  final String? startDate;
  final String? endDate;
  final bool? isCompleted;
  final WeekMetrics? metrics;
  final WeeklyInsights? weeklyInsights;

  const Week({
    this.weekId,
    this.weekNumber,
    this.startDate,
    this.endDate,
    this.isCompleted,
    this.metrics,
    this.weeklyInsights,
  });

  factory Week.fromJson(Map<String, dynamic> json) => Week(
    weekId: json['week_id']?.toString(),
    weekNumber: (json['week_number'] as num?)?.toInt(),
    startDate: json['start_date']?.toString(),
    endDate: json['end_date']?.toString(),
    isCompleted: json['is_completed'] as bool?,
    metrics: json['metrics'] != null
        ? WeekMetrics.fromJson(_parseJsonb(json['metrics']))
        : null,
    weeklyInsights: json['weekly_insights'] != null
        ? WeeklyInsights.fromJson(_parseJsonb(json['weekly_insights']))
        : null,
  );

  Week copyWith({
    String? weekId,
    int? weekNumber,
    String? startDate,
    String? endDate,
    bool? isCompleted,
    WeekMetrics? metrics,
    WeeklyInsights? weeklyInsights,
  }) {
    return Week(
      weekId: weekId ?? this.weekId,
      weekNumber: weekNumber ?? this.weekNumber,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isCompleted: isCompleted ?? this.isCompleted,
      metrics: metrics ?? this.metrics,
      weeklyInsights: weeklyInsights ?? this.weeklyInsights,
    );
  }

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['week_id'] = weekId;
    data['week_number'] = weekNumber;
    data['start_date'] = startDate;
    data['end_date'] = endDate;
    data['is_completed'] = isCompleted;
    if (metrics != null) data['metrics'] = metrics!.toJson();
    if (weeklyInsights != null) {
      data['weekly_insights'] = weeklyInsights!.toJson();
    }
    return data;
  }
}

class WeekMetrics {
  final int? progress;
  final int? pointsEarned;
  final int? penaltyPoints;
  final int? netPoints;
  final double? rating;
  final int? completedDays;
  final int? totalScheduledDays;
  final int? missedDays;
  final int? streakDays;
  final int? consistencyPercentage;
  final bool isVisibleToPublic;

  const WeekMetrics({
    this.progress,
    this.pointsEarned,
    this.penaltyPoints,
    this.netPoints,
    this.rating,
    this.completedDays,
    this.totalScheduledDays,
    this.missedDays,
    this.streakDays,
    this.consistencyPercentage,
    this.isVisibleToPublic = true,
  });

  factory WeekMetrics.fromJson(Map<String, dynamic> json) => WeekMetrics(
    progress: (json['progress'] as num?)?.toInt(),
    pointsEarned: (json['points_earned'] as num?)?.toInt(),
    penaltyPoints: (json['penalty_points'] as num?)?.toInt(),
    netPoints: (json['net_points'] as num?)?.toInt(),
    rating: (json['rating'] as num?)?.toDouble(),
    completedDays: (json['completed_days'] as num?)?.toInt(),
    totalScheduledDays: (json['total_scheduled_days'] as num?)?.toInt(),
    missedDays: (json['missed_days'] as num?)?.toInt(),
    streakDays: (json['streak_days'] as num?)?.toInt(),
    consistencyPercentage: (json['consistency_percentage'] as num?)?.toInt(),
    isVisibleToPublic: json['is_visible_to_public'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'progress': progress,
    'points_earned': pointsEarned,
    'penalty_points': penaltyPoints,
    'net_points': netPoints,
    'rating': rating,
    'completed_days': completedDays,
    'total_scheduled_days': totalScheduledDays,
    'missed_days': missedDays,
    'streak_days': streakDays,
    'consistency_percentage': consistencyPercentage,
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
    int? missedDays,
    int? streakDays,
    int? consistencyPercentage,
    bool? isVisibleToPublic,
  }) {
    return WeekMetrics(
      progress: progress ?? this.progress,
      pointsEarned: pointsEarned ?? this.pointsEarned,
      penaltyPoints: penaltyPoints ?? this.penaltyPoints,
      netPoints: netPoints ?? this.netPoints,
      rating: rating ?? this.rating,
      completedDays: completedDays ?? this.completedDays,
      totalScheduledDays: totalScheduledDays ?? this.totalScheduledDays,
      missedDays: missedDays ?? this.missedDays,
      streakDays: streakDays ?? this.streakDays,
      consistencyPercentage:
          consistencyPercentage ?? this.consistencyPercentage,
      isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
    );
  }
}

// ============================================================
// FEEDBACK & DAILY FEEDBACK
// ============================================================

class Feedback {
  final DailyProgressList? dailyProgressList;
  final int? totalEntries;
  final double? averageQualityScore;

  const Feedback({
    this.dailyProgressList,
    this.totalEntries,
    this.averageQualityScore,
  });

  factory Feedback.fromJson(Map<String, dynamic> json) => Feedback(
    dailyProgressList: json['daily_progress_list'] != null
        ? DailyProgressList.fromJson(_parseJsonb(json['daily_progress_list']))
        : null,
    totalEntries: (json['total_entries'] as num?)?.toInt(),
    averageQualityScore: (json['average_quality_score'] as num?)?.toDouble(),
  );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    if (dailyProgressList != null) {
      data['daily_progress_list'] = dailyProgressList!.toJson();
    }
    if (totalEntries != null) data['total_entries'] = totalEntries;
    if (averageQualityScore != null) {
      data['average_quality_score'] = averageQualityScore;
    }
    return data;
  }

  Feedback copyWith({
    DailyProgressList? dailyProgressList,
    int? totalEntries,
    double? averageQualityScore,
  }) => Feedback(
    dailyProgressList: dailyProgressList ?? this.dailyProgressList,
    totalEntries: totalEntries ?? this.totalEntries,
    averageQualityScore: averageQualityScore ?? this.averageQualityScore,
  );
}

class DailyProgressList {
  final List<DailyFeedback>? dailyFeedbacks;

  const DailyProgressList({this.dailyFeedbacks});

  factory DailyProgressList.fromJson(Map<String, dynamic> json) =>
      DailyProgressList(
        dailyFeedbacks: json['daily_feedbacks'] != null
            ? _parseJsonbList(
                json['daily_feedbacks'],
                (e) => DailyFeedback.fromJson(e),
              )
            : null,
      );

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    if (dailyFeedbacks != null) {
      data['daily_feedbacks'] = dailyFeedbacks!.map((e) => e.toJson()).toList();
    }
    return data;
  }

  DailyProgressList copyWith({List<DailyFeedback>? dailyFeedbacks}) =>
      DailyProgressList(dailyFeedbacks: dailyFeedbacks ?? this.dailyFeedbacks);
}

class DailyFeedback {
  final String? dayId;
  final String? dayOfWeek;
  final String? scheduledDate;
  final int? feedbackCount;
  final List<String>? feedbackTimestamps;
  final FeedbackContent? content;
  final DailyMetrics? metrics;
  final DayInsights? dayInsights;

  const DailyFeedback({
    this.dayId,
    this.dayOfWeek,
    this.scheduledDate,
    this.feedbackCount,
    this.feedbackTimestamps,
    this.content,
    this.metrics,
    this.dayInsights,
  });

  factory DailyFeedback.fromJson(Map<String, dynamic> json) => DailyFeedback(
    dayId: json['day_id']?.toString(),
    dayOfWeek: json['day_of_week']?.toString(),
    scheduledDate: json['scheduled_date']?.toString(),
    feedbackCount: (json['feedback_count'] as num?)?.toInt(),
    feedbackTimestamps: (json['feedback_timestamps'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    content: json['content'] != null
        ? FeedbackContent.fromJson(_parseJsonb(json['content']))
        : null,
    metrics: json['metrics'] != null
        ? DailyMetrics.fromJson(_parseJsonb(json['metrics']))
        : null,
    dayInsights: json['day_insights'] != null
        ? DayInsights.fromJson(_parseJsonb(json['day_insights']))
        : null,
  );

  Map<String, dynamic> toJson() => {
    'day_id': dayId,
    'day_of_week': dayOfWeek,
    'scheduled_date': scheduledDate,
    'feedback_count': feedbackCount,
    if (feedbackTimestamps != null) 'feedback_timestamps': feedbackTimestamps,
    if (content != null) 'content': content!.toJson(),
    if (metrics != null) 'metrics': metrics!.toJson(),
    if (dayInsights != null) 'day_insights': dayInsights!.toJson(),
  };

  List<FeedbackCheckIn> get feedbacks {
    final list = <FeedbackCheckIn>[];
    final text = content?.feedbackText ?? '';
    final mediaUrlsList = content?.mediaUrls ?? [];
    final count = feedbackCount ?? 0;
    if (count == 0 && text.isEmpty && mediaUrlsList.isEmpty) return [];

    if (mediaUrlsList.isNotEmpty) {
      for (int i = 0; i < mediaUrlsList.length; i++) {
        list.add(
          FeedbackCheckIn(
            feedbackCount: i + 1,
            mediaUrl: mediaUrlsList[i].url,
            hasMedia: true,
            finalText: i == 0 ? text : '',
          ),
        );
      }
    } else if (text.isNotEmpty || count > 0) {
      list.add(
        FeedbackCheckIn(
          feedbackCount: 1,
          mediaUrl: null,
          hasMedia: false,
          finalText: text,
        ),
      );
    }
    return list;
  }

  DailyMetrics get dailyMetrics =>
      metrics ??
      const DailyMetrics(
        progress: 0,
        pointsEarned: 0,
        penaltyPoints: 0,
        netPoints: 0,
        rating: 0.0,
        timeSpentHours: 0.0,
        isComplete: false,
        status: '',
      );

  bool get isComplete {
    if (metrics?.status == 'inProgress') return false;
    return (metrics?.isComplete == true) || (metrics?.status == 'completed');
  }

  String get taskDate => scheduledDate ?? '';
  String get dayName => dayOfWeek ?? '';

  DailyFeedback copyWith({
    String? dayId,
    String? dayOfWeek,
    String? scheduledDate,
    int? feedbackCount,
    List<String>? feedbackTimestamps,
    FeedbackContent? content,
    DailyMetrics? metrics,
    DayInsights? dayInsights,
  }) => DailyFeedback(
    dayId: dayId ?? this.dayId,
    dayOfWeek: dayOfWeek ?? this.dayOfWeek,
    scheduledDate: scheduledDate ?? this.scheduledDate,
    feedbackCount: feedbackCount ?? this.feedbackCount,
    feedbackTimestamps: feedbackTimestamps ?? this.feedbackTimestamps,
    content: content ?? this.content,
    metrics: metrics ?? this.metrics,
    dayInsights: dayInsights ?? this.dayInsights,
  );
}

class FeedbackCheckIn {
  final int feedbackCount;
  final String? mediaUrl;
  final bool hasMedia;
  final String finalText;
  const FeedbackCheckIn({
    required this.feedbackCount,
    this.mediaUrl,
    required this.hasMedia,
    required this.finalText,
  });
}

typedef DailyProgress = DailyFeedback;

class FeedbackContent {
  final String? feedbackText;
  final List<MediaUrl>? mediaUrls;
  final List<String>? keyLearnings;
  final List<String>? challengesFaced;

  const FeedbackContent({
    this.feedbackText,
    this.mediaUrls,
    this.keyLearnings,
    this.challengesFaced,
  });

  factory FeedbackContent.fromJson(Map<String, dynamic> json) =>
      FeedbackContent(
        feedbackText: json['feedback_text']?.toString(),
        mediaUrls: json['media_urls'] != null
            ? _parseJsonbList(json['media_urls'], (e) => MediaUrl.fromJson(e))
            : null,
        keyLearnings: (json['key_learnings'] as List?)
            ?.map((e) => e.toString())
            .toList(),
        challengesFaced: (json['challenges_faced'] as List?)
            ?.map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
    'feedback_text': feedbackText,
    if (mediaUrls != null)
      'media_urls': mediaUrls!.map((e) => e.toJson()).toList(),
    'key_learnings': keyLearnings,
    'challenges_faced': challengesFaced,
  };

  FeedbackContent copyWith({
    String? feedbackText,
    List<MediaUrl>? mediaUrls,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
  }) {
    return FeedbackContent(
      feedbackText: feedbackText ?? this.feedbackText,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      keyLearnings: keyLearnings ?? this.keyLearnings,
      challengesFaced: challengesFaced ?? this.challengesFaced,
    );
  }
}

class MediaUrl {
  final String? type;
  final String? url;

  const MediaUrl({this.type, this.url});

  factory MediaUrl.fromJson(Map<String, dynamic> json) =>
      MediaUrl(type: json['type']?.toString(), url: json['url']?.toString());

  Map<String, dynamic> toJson() => {'type': type, 'url': url};
}

class DailyMetrics {
  final int? progress;
  final int? pointsEarned;
  final int? penaltyPoints;
  final String? penaltyReason;
  final int? netPoints;
  final double? rating;
  final double? timeSpentHours;
  final bool? isComplete;
  final String? status;
  final String? submissionQuality;
  final bool isVisibleToPublic;

  static const DailyMetrics empty = DailyMetrics();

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
    progress: (json['progress'] as num?)?.toInt(),
    pointsEarned: (json['points_earned'] as num?)?.toInt(),
    penaltyPoints: (json['penalty_points'] as num?)?.toInt(),
    penaltyReason: json['penalty_reason']?.toString(),
    netPoints: (json['net_points'] as num?)?.toInt(),
    rating: (json['rating'] as num?)?.toDouble(),
    timeSpentHours: (json['time_spent_hours'] as num?)?.toDouble(),
    isComplete: json['is_complete'] as bool?,
    status: json['status']?.toString(),
    submissionQuality: json['submission_quality']?.toString(),
    isVisibleToPublic: json['is_visible_to_public'] as bool? ?? true,
  );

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
  }) {
    return DailyMetrics(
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
}

// ============================================================
// METADATA & REWARDS
// ============================================================

class Metadata {
  final int progress;
  final int pointsEarned;
  final int durationBonus;
  final int penaltyPoints;
  final int netTotalPoints;
  final double rating;
  final double consistencyScore;
  final int totalScheduledDays;
  final int completedDays;
  final int missedDays;
  final List<String> missedDates;
  final String bestDay;
  final String worstDay;
  final String status;
  final RewardPackage? rewardPackage;
  final RewardsSummary? rewardsSummary;
  final TaskInsights? taskInsights;

  const Metadata({
    this.progress = 0,
    this.pointsEarned = 0,
    this.durationBonus = 0,
    this.penaltyPoints = 0,
    this.netTotalPoints = 0,
    this.rating = 0.0,
    this.consistencyScore = 0.0,
    this.totalScheduledDays = 0,
    this.completedDays = 0,
    this.missedDays = 0,
    this.missedDates = const [],
    this.bestDay = '',
    this.worstDay = '',
    this.status = '',
    this.rewardPackage,
    this.rewardsSummary,
    this.taskInsights,
  });

  static const empty = Metadata();

  int get missedTaskDays => missedDays;
  String get bestTag => bestDay;

  Metadata copyWith({
    int? progress,
    int? pointsEarned,
    int? durationBonus,
    int? penaltyPoints,
    int? netTotalPoints,
    double? rating,
    double? consistencyScore,
    int? totalScheduledDays,
    int? completedDays,
    int? missedDays,
    List<String>? missedDates,
    String? bestDay,
    String? worstDay,
    String? status,
    RewardPackage? rewardPackage,
    bool clearRewardPackage = false,
    RewardsSummary? rewardsSummary,
    TaskInsights? taskInsights,
  }) {
    return Metadata(
      progress: progress ?? this.progress,
      pointsEarned: pointsEarned ?? this.pointsEarned,
      durationBonus: durationBonus ?? this.durationBonus,
      penaltyPoints: penaltyPoints ?? this.penaltyPoints,
      netTotalPoints: netTotalPoints ?? this.netTotalPoints,
      rating: rating ?? this.rating,
      consistencyScore: consistencyScore ?? this.consistencyScore,
      totalScheduledDays: totalScheduledDays ?? this.totalScheduledDays,
      completedDays: completedDays ?? this.completedDays,
      missedDays: missedDays ?? this.missedDays,
      missedDates: missedDates ?? this.missedDates,
      bestDay: bestDay ?? this.bestDay,
      worstDay: worstDay ?? this.worstDay,
      status: status ?? this.status,
      rewardPackage: clearRewardPackage
          ? null
          : (rewardPackage ?? this.rewardPackage),
      rewardsSummary: rewardsSummary ?? this.rewardsSummary,
      taskInsights: taskInsights ?? this.taskInsights,
    );
  }

  factory Metadata.fromJson(Map<String, dynamic> json) => Metadata(
    progress: (json['progress'] as num?)?.toInt() ?? 0,
    pointsEarned: (json['points_earned'] as num?)?.toInt() ?? 0,
    durationBonus: (json['duration_bonus'] as num?)?.toInt() ?? 0,
    penaltyPoints: (json['penalty_points'] as num?)?.toInt() ?? 0,
    netTotalPoints: (json['net_total_points'] as num?)?.toInt() ?? 0,
    rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
    consistencyScore: (json['consistency_score'] as num?)?.toDouble() ?? 0.0,
    totalScheduledDays: (json['total_scheduled_days'] as num?)?.toInt() ?? 0,
    completedDays: (json['completed_days'] as num?)?.toInt() ?? 0,
    missedDays: (json['missed_days'] as num?)?.toInt() ?? 0,
    missedDates:
        (json['missed_dates'] as List?)?.map((e) => e.toString()).toList() ??
        const [],
    bestDay: json['best_day']?.toString() ?? '',
    worstDay: json['worst_day']?.toString() ?? '',
    status: json['status']?.toString() ?? '',
    rewardPackage: json['reward_package'] != null
        ? RewardPackage.fromJson(_parseJsonb(json['reward_package']))
        : null,
    rewardsSummary: json['rewards_summary'] != null
        ? RewardsSummary.fromJson(_parseJsonb(json['rewards_summary']))
        : null,
    taskInsights: json['task_insights'] != null
        ? TaskInsights.fromJson(_parseJsonb(json['task_insights']))
        : null,
  );

  Map<String, dynamic> toJson() => {
    'progress': progress,
    'points_earned': pointsEarned,
    'duration_bonus': durationBonus,
    'penalty_points': penaltyPoints,
    'net_total_points': netTotalPoints,
    'rating': rating,
    'consistency_score': consistencyScore,
    'total_scheduled_days': totalScheduledDays,
    'completed_days': completedDays,
    'missed_days': missedDays,
    'missed_dates': missedDates,
    'best_day': bestDay,
    'worst_day': worstDay,
    'status': status,
    'reward_package': rewardPackage?.toJson(),
    if (rewardsSummary != null) 'rewards_summary': rewardsSummary!.toJson(),
    if (taskInsights != null) 'task_insights': taskInsights!.toJson(),
  };

  bool get hasReward => rewardPackage?.earned ?? false;
  String get tagName => rewardPackage?.tagName ?? '';
  String get rewardDisplayName => rewardPackage?.rewardDisplayName ?? '';
  RewardTier get tier => rewardPackage?.tier ?? RewardTier.spark;
  int get tierLevel => rewardPackage?.tierLevel ?? 0;
}

typedef WeeklySummary = Metadata;

class RewardPackage {
  final bool earned;
  final String tagName;
  final String rewardDisplayName;
  final RewardTier tier;
  final int tierLevel;
  final Color primaryColor;

  const RewardPackage({
    required this.earned,
    required this.tagName,
    required this.rewardDisplayName,
    required this.tier,
    required this.tierLevel,
    required this.primaryColor,
  });

  factory RewardPackage.fromJson(Map<String, dynamic> json) {
    final tierStr = json['tier']?.toString() ?? 'spark';
    final tier = RewardTier.values.firstWhere(
      (e) => e.toString().split('.').last == tierStr.toLowerCase(),
      orElse: () => RewardTier.spark,
    );
    return RewardPackage(
      earned: json['earned'] as bool? ?? false,
      tagName: json['tag_name']?.toString() ?? '',
      rewardDisplayName: json['reward_display_name']?.toString() ?? '',
      tier: tier,
      tierLevel: (json['tier_level'] as num?)?.toInt() ?? 0,
      primaryColor: Color(
        (json['primary_color'] as num?)?.toInt() ?? 0xFF667EEA,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'earned': earned,
    'tag_name': tagName,
    'reward_display_name': rewardDisplayName,
    'tier': tier.toString().split('.').last,
    'tier_level': tierLevel,
    'primary_color': primaryColor.toARGB32(),
  };
}

enum RewardTier { spark, flame, ember, blaze, crystal, prism, radiant, nova }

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
    totalRewardsEarned: (json['total_rewards_earned'] as num?)?.toInt(),
    highestTierAchieved: json['highest_tier_achieved']?.toString(),
    highestTierLevel: (json['highest_tier_level'] as num?)?.toInt(),
    totalRewardPoints: (json['total_reward_points'] as num?)?.toInt(),
    totalAchievementBonus: (json['total_achievement_bonus'] as num?)?.toInt(),
    rewardTiersUnlocked: (json['reward_tiers_unlocked'] as List?)
        ?.map((e) => e.toString())
        .toList(),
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
}

// ============================================================
// INSIGHTS
// ============================================================

class TaskInsights {
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final TaskPatterns? patterns;
  final LearningMetrics? learningMetrics;
  final Predictions? predictions;
  final List<String>? recommendations;
  final ComparisonToPeers? comparisonToPeers;

  const TaskInsights({
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.learningMetrics,
    this.predictions,
    this.recommendations,
    this.comparisonToPeers,
  });

  factory TaskInsights.fromJson(Map<String, dynamic> json) => TaskInsights(
    strengths: (json['strengths'] as List?)?.map((e) => e.toString()).toList(),
    areasForImprovement: (json['areas_for_improvement'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    patterns: json['patterns'] != null
        ? TaskPatterns.fromJson(_parseJsonb(json['patterns']))
        : null,
    learningMetrics: json['learning_metrics'] != null
        ? LearningMetrics.fromJson(_parseJsonb(json['learning_metrics']))
        : null,
    predictions: json['predictions'] != null
        ? Predictions.fromJson(_parseJsonb(json['predictions']))
        : null,
    recommendations: (json['recommendations'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    comparisonToPeers: json['comparison_to_peers'] != null
        ? ComparisonToPeers.fromJson(_parseJsonb(json['comparison_to_peers']))
        : null,
  );

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    if (learningMetrics != null) 'learning_metrics': learningMetrics!.toJson(),
    if (predictions != null) 'predictions': predictions!.toJson(),
    'recommendations': recommendations,
    if (comparisonToPeers != null)
      'comparison_to_peers': comparisonToPeers!.toJson(),
  };
}

class TaskPatterns {
  final String? mostProductiveDay;
  final String? challengingDay;
  final String? optimalTimeSlot;
  final String? averageSessionDuration;
  final String? bestTimePerformance;
  final String? vocabularyRetentionRate;
  final String? pronunciationImprovement;
  final String? consistencyTrend;

  const TaskPatterns({
    this.mostProductiveDay,
    this.challengingDay,
    this.optimalTimeSlot,
    this.averageSessionDuration,
    this.bestTimePerformance,
    this.vocabularyRetentionRate,
    this.pronunciationImprovement,
    this.consistencyTrend,
  });

  factory TaskPatterns.fromJson(Map<String, dynamic> json) => TaskPatterns(
    mostProductiveDay: json['most_productive_day']?.toString(),
    challengingDay: json['challenging_day']?.toString(),
    optimalTimeSlot: json['optimal_time_slot']?.toString(),
    averageSessionDuration: json['average_session_duration']?.toString(),
    bestTimePerformance: json['best_time_performance']?.toString(),
    vocabularyRetentionRate: json['vocabulary_retention_rate']?.toString(),
    pronunciationImprovement: json['pronunciation_improvement']?.toString(),
    consistencyTrend: json['consistency_trend']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'most_productive_day': mostProductiveDay,
    'challenging_day': challengingDay,
    'optimal_time_slot': optimalTimeSlot,
    'average_session_duration': averageSessionDuration,
    'best_time_performance': bestTimePerformance,
    'vocabulary_retention_rate': vocabularyRetentionRate,
    'pronunciation_improvement': pronunciationImprovement,
    'consistency_trend': consistencyTrend,
  };
}

class LearningMetrics {
  final int? totalWordsLearned;
  final int? wordsRetained;
  final int? retentionRate;
  final int? pronunciationScore;
  final int? conversationFluency;
  final int? grammarAccuracy;
  final List<String>? topicsCovered;

  const LearningMetrics({
    this.totalWordsLearned,
    this.wordsRetained,
    this.retentionRate,
    this.pronunciationScore,
    this.conversationFluency,
    this.grammarAccuracy,
    this.topicsCovered,
  });

  factory LearningMetrics.fromJson(Map<String, dynamic> json) =>
      LearningMetrics(
        totalWordsLearned: (json['total_words_learned'] as num?)?.toInt(),
        wordsRetained: (json['words_retained'] as num?)?.toInt(),
        retentionRate: (json['retention_rate'] as num?)?.toInt(),
        pronunciationScore: (json['pronunciation_score'] as num?)?.toInt(),
        conversationFluency: (json['conversation_fluency'] as num?)?.toInt(),
        grammarAccuracy: (json['grammar_accuracy'] as num?)?.toInt(),
        topicsCovered: (json['topics_covered'] as List?)
            ?.map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
    'total_words_learned': totalWordsLearned,
    'words_retained': wordsRetained,
    'retention_rate': retentionRate,
    'pronunciation_score': pronunciationScore,
    'conversation_fluency': conversationFluency,
    'grammar_accuracy': grammarAccuracy,
    'topics_covered': topicsCovered,
  };
}

class Predictions {
  final String? nextWeekForecast;
  final int? estimatedCompletionRate;
  final bool? readinessForDifficultyIncrease;
  final String? recommendedNextChallenge;

  const Predictions({
    this.nextWeekForecast,
    this.estimatedCompletionRate,
    this.readinessForDifficultyIncrease,
    this.recommendedNextChallenge,
  });

  factory Predictions.fromJson(Map<String, dynamic> json) => Predictions(
    nextWeekForecast: json['next_week_forecast']?.toString(),
    estimatedCompletionRate: (json['estimated_completion_rate'] as num?)
        ?.toInt(),
    readinessForDifficultyIncrease:
        json['readiness_for_difficulty_increase'] as bool?,
    recommendedNextChallenge: json['recommended_next_challenge']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'next_week_forecast': nextWeekForecast,
    'estimated_completion_rate': estimatedCompletionRate,
    'readiness_for_difficulty_increase': readinessForDifficultyIncrease,
    'recommended_next_challenge': recommendedNextChallenge,
  };
}

class ComparisonToPeers {
  final int? percentile;
  final String? message;
  final List<String>? topCategories;

  const ComparisonToPeers({this.percentile, this.message, this.topCategories});

  factory ComparisonToPeers.fromJson(Map<String, dynamic> json) =>
      ComparisonToPeers(
        percentile: (json['percentile'] as num?)?.toInt(),
        message: json['message']?.toString(),
        topCategories: (json['top_categories'] as List?)
            ?.map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
    'percentile': percentile,
    'message': message,
    'top_categories': topCategories,
  };
}

class WeeklyInsights {
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final WeeklyPatterns? patterns;
  final List<String>? recommendations;
  final List<Achievement>? achievements;
  final List<String>? milestones;

  const WeeklyInsights({
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.recommendations,
    this.achievements,
    this.milestones,
  });

  factory WeeklyInsights.fromJson(Map<String, dynamic> json) => WeeklyInsights(
    strengths: (json['strengths'] as List?)?.map((e) => e.toString()).toList(),
    areasForImprovement: (json['areas_for_improvement'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    patterns: json['patterns'] != null
        ? WeeklyPatterns.fromJson(_parseJsonb(json['patterns']))
        : null,
    recommendations: (json['recommendations'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    achievements: (json['achievements'] as List?)
        ?.map((e) => Achievement.fromJson(e as Map<String, dynamic>))
        .toList(),
    milestones: (json['milestones'] as List?)
        ?.map((e) => e.toString())
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    'recommendations': recommendations,
    if (achievements != null)
      'achievements': achievements!.map((e) => e.toJson()).toList(),
    'milestones': milestones,
  };
}

class WeeklyPatterns {
  final String? bestDay;
  final String? challengingDay;
  final String? averageSessionDuration;
  final String? peakPerformanceTime;
  final int? totalWordsLearned;
  final String? vocabularyRetentionRate;
  final int? averageDailyPoints;

  const WeeklyPatterns({
    this.bestDay,
    this.challengingDay,
    this.averageSessionDuration,
    this.peakPerformanceTime,
    this.totalWordsLearned,
    this.vocabularyRetentionRate,
    this.averageDailyPoints,
  });

  factory WeeklyPatterns.fromJson(Map<String, dynamic> json) => WeeklyPatterns(
    bestDay: json['best_day']?.toString(),
    challengingDay: json['challenging_day']?.toString(),
    averageSessionDuration: json['average_session_duration']?.toString(),
    peakPerformanceTime: json['peak_performance_time']?.toString(),
    totalWordsLearned: (json['total_words_learned'] as num?)?.toInt(),
    vocabularyRetentionRate: json['vocabulary_retention_rate']?.toString(),
    averageDailyPoints: (json['average_daily_points'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'best_day': bestDay,
    'challenging_day': challengingDay,
    'average_session_duration': averageSessionDuration,
    'peak_performance_time': peakPerformanceTime,
    'total_words_learned': totalWordsLearned,
    'vocabulary_retention_rate': vocabularyRetentionRate,
    'average_daily_points': averageDailyPoints,
  };
}

class Achievement {
  final String? type;
  final String? title;
  final String? description;
  final String? icon;
  final int? pointsBonus;
  final String? earnedAt;

  const Achievement({
    this.type,
    this.title,
    this.description,
    this.icon,
    this.pointsBonus,
    this.earnedAt,
  });

  factory Achievement.fromJson(Map<String, dynamic> json) => Achievement(
    type: json['type']?.toString(),
    title: json['title']?.toString(),
    description: json['description']?.toString(),
    icon: json['icon']?.toString(),
    pointsBonus: (json['points_bonus'] as num?)?.toInt(),
    earnedAt: json['earned_at']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'type': type,
    'title': title,
    'description': description,
    'icon': icon,
    'points_bonus': pointsBonus,
    'earned_at': earnedAt,
  };
}

class DayInsights {
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final DayPatterns? patterns;
  final List<String>? recommendations;
  final String? tomorrowFocus;

  const DayInsights({
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.recommendations,
    this.tomorrowFocus,
  });

  factory DayInsights.fromJson(Map<String, dynamic> json) => DayInsights(
    strengths: (json['strengths'] as List?)?.map((e) => e.toString()).toList(),
    areasForImprovement: (json['areas_for_improvement'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    patterns: json['patterns'] != null
        ? DayPatterns.fromJson(_parseJsonb(json['patterns']))
        : null,
    recommendations: (json['recommendations'] as List?)
        ?.map((e) => e.toString())
        .toList(),
    tomorrowFocus: json['tomorrow_focus']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    'recommendations': recommendations,
    if (tomorrowFocus != null) 'tomorrow_focus': tomorrowFocus,
  };
}

class DayPatterns {
  final String? energyLevel;
  final String? focusQuality;
  final String? completionTime;
  final String? learningStyleEffectiveness;
  final String? learningProgress;
  final String? breakthroughMoment;
  final String? weeklyGrowth;

  const DayPatterns({
    this.energyLevel,
    this.focusQuality,
    this.completionTime,
    this.learningStyleEffectiveness,
    this.learningProgress,
    this.breakthroughMoment,
    this.weeklyGrowth,
  });

  factory DayPatterns.fromJson(Map<String, dynamic> json) => DayPatterns(
    energyLevel: json['energy_level']?.toString(),
    focusQuality: json['focus_quality']?.toString(),
    completionTime: json['completion_time']?.toString(),
    learningStyleEffectiveness: json['learning_style_effectiveness']
        ?.toString(),
    learningProgress: json['learning_progress']?.toString(),
    breakthroughMoment: json['breakthrough_moment']?.toString(),
    weeklyGrowth: json['weekly_growth']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'energy_level': energyLevel,
    'focus_quality': focusQuality,
    'completion_time': completionTime,
    'learning_style_effectiveness': learningStyleEffectiveness,
    'learning_progress': learningProgress,
    'breakthrough_moment': breakthroughMoment,
    'weekly_growth': weeklyGrowth,
  };
}

// ============================================================
// SOCIAL & SHARE INFO
// ============================================================

class WeeklyTaskSocialInfo {
  final bool? isPosted;
  final String? visibility;
  final String? postId;
  final int? likesCount;
  final int? commentsCount;
  final int? sharesCount;
  final String? postedAt;
  final PostInsights? postInsights;
  final SectionVisibilitySettings? visibilitySettings;

  const WeeklyTaskSocialInfo({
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

  factory WeeklyTaskSocialInfo.fromJson(Map<String, dynamic> json) =>
      WeeklyTaskSocialInfo(
        isPosted: json['is_posted'] as bool?,
        visibility: json['visibility']?.toString(),
        postId: json['post_id']?.toString(),
        likesCount: (json['likes_count'] as num?)?.toInt(),
        commentsCount: (json['comments_count'] as num?)?.toInt(),
        sharesCount: (json['shares_count'] as num?)?.toInt(),
        postedAt: json['posted_at']?.toString(),
        postInsights: json['post_insights'] != null
            ? PostInsights.fromJson(json['post_insights'])
            : null,
        visibilitySettings: json['visibility_settings'] != null
            ? SectionVisibilitySettings.fromJson(
                Map<String, dynamic>.from(json['visibility_settings']),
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

  WeeklyTaskSocialInfo copyWith({
    bool? isPosted,
    String? visibility,
    String? postId,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    String? postedAt,
    PostInsights? postInsights,
    SectionVisibilitySettings? visibilitySettings,
  }) => WeeklyTaskSocialInfo(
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
    reach: (json['reach'] as num?)?.toInt(),
    audienceSentiment: json['audience_sentiment']?.toString(),
    topComments: (json['top_comments'] as List?)
        ?.map((e) => TopComment.fromJson(e as Map<String, dynamic>))
        .toList(),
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

class WeeklyTaskShareInfo {
  final bool? isShared;
  final String? shareType;
  final String? shareLink;
  final int? shareCount;
  final String? lastSharedAt;
  final ShareAnalytics? shareAnalytics;
  final bool? isVisibleToPublic;

  const WeeklyTaskShareInfo({
    this.isShared,
    this.shareType,
    this.shareLink,
    this.shareCount,
    this.lastSharedAt,
    this.shareAnalytics,
    this.isVisibleToPublic = true,
  });

  factory WeeklyTaskShareInfo.fromJson(Map<String, dynamic> json) =>
      WeeklyTaskShareInfo(
        isShared: json['is_shared'] as bool?,
        shareType: json['share_type']?.toString(),
        shareLink: json['share_link']?.toString(),
        shareCount: (json['share_count'] as num?)?.toInt(),
        lastSharedAt: json['last_shared_at']?.toString(),
        shareAnalytics: json['share_analytics'] != null
            ? ShareAnalytics.fromJson(json['share_analytics'])
            : null,
        isVisibleToPublic: json['is_visible_to_public'] as bool? ?? true,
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

  WeeklyTaskShareInfo copyWith({
    bool? isShared,
    String? shareType,
    String? shareLink,
    int? shareCount,
    String? lastSharedAt,
    ShareAnalytics? shareAnalytics,
    bool? isVisibleToPublic,
  }) => WeeklyTaskShareInfo(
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
    final json = _parseJsonb(v);
    return SharedWithUser(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
      profileImage: json['profile_image']?.toString(),
      sharedAt: json['shared_at'] != null
          ? (DateTime.tryParse(json['shared_at'].toString()) ?? DateTime.now())
                .toLocal()
          : DateTime.now(),
      shareDuration: json['share_duration']?.toString() ?? 'always',
      isRevoked: json['is_revoked'] == true || json['is_revoked'] == 1,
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
    views: (json['views'] as num?)?.toInt(),
    uniqueViewers: (json['unique_viewers'] as num?)?.toInt(),
    clickThroughRate: json['click_through_rate']?.toString() ?? '0%',
    sharedByOthers: (json['shared_by_others'] as num?)?.toInt(),
    sharesPerRecipient:
        (json['shares_per_recipient'] as num?)?.toDouble() ?? 0.0,
    sharedWithUsers: json['shared_with_users'] != null
        ? _parseJsonbList(
            json['shared_with_users'],
            (e) => SharedWithUser.fromJson(e),
          )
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
