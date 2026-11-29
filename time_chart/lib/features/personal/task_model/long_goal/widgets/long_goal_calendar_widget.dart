// FILE: lib/features/personal/task_model/long_goal/widgets/long_goal_calendar_widget.dart
// v2.0 – Fully compatible with LongGoalModel v2.0 (using weeklyInfo, feedback, etc.)

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/shared_widgets/add_edit_widgets/daily_feedback_summary_viewer.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

enum WeekDayStatus {
  scheduled,
  completed,
  overdue,
  missed,
  inProgress,
  partial,
  restDay,
  outOfRange,
}

class _Tok {
  const _Tok._();

  static const double br = 24.0;
  static const double cr = 14.0;
  static const double gap = 6.0;

  static const dayShort = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  static const Map<WeekDayStatus, List<Color>> sg = {
    WeekDayStatus.scheduled: [
      Color(0xFFFF9500),
      Color(0xFFFFAB40),
      Color(0xFFFFCC02),
    ],
    WeekDayStatus.completed: [
      Color(0xFF10B981),
      Color(0xFF059669),
      Color(0xFF69F0AE),
    ],
    WeekDayStatus.overdue: [
      Color(0xFFF97316),
      Color(0xFFEA580C),
      Color(0xFFFFAB40),
    ],
    WeekDayStatus.missed: [
      Color(0xFFEF4444),
      Color(0xFFDC2626),
      Color(0xFFFF8A80),
    ],
    WeekDayStatus.inProgress: [
      Color(0xFF3B82F6),
      Color(0xFF2563EB),
      Color(0xFF82B1FF),
    ],
    WeekDayStatus.partial: [
      Color(0xFFFFD600),
      Color(0xFFFFEA00),
      Color(0xFFFFF59D),
    ],
    WeekDayStatus.restDay: [
      Color(0xFF546E7A),
      Color(0xFF78909C),
      Color(0xFF90A4AE),
    ],
    WeekDayStatus.outOfRange: [
      Colors.transparent,
      Colors.transparent,
      Colors.transparent,
    ],
  };
}

extension _SC on WeekDayStatus {
  List<Color> get g => _Tok.sg[this] ?? [Colors.grey, Colors.grey, Colors.grey];
  Color get primary => g.first;
}

class _Cell {
  final DateTime date;
  final WeekDayStatus status;
  final DailyFeedbackEntry? feedbackEntry;
  final bool isCurMonth, isToday, isScheduled, inTimeline;
  final bool isStartDate, isEndDate;

  const _Cell({
    required this.date,
    required this.status,
    this.feedbackEntry,
    required this.isCurMonth,
    required this.isToday,
    required this.isScheduled,
    required this.inTimeline,
    this.isStartDate = false,
    this.isEndDate = false,
  });

  bool get hasFeedback =>
      feedbackEntry != null && (feedbackEntry!.metrics?.pointsEarned ?? 0) > 0;
  int get feedbackCount => feedbackEntry != null ? 1 : 0;
  bool get isComplete => feedbackEntry?.metrics?.isComplete ?? false;
  int get dayProgress => feedbackEntry?.metrics?.progress ?? 0;
  bool get canTap => isCurMonth && inTimeline;
}

class LongGoalCalendarWidget extends StatefulWidget {
  final LongGoalModel goal;
  final bool showAsDialog;
  final VoidCallback? onClose;
  final void Function(DateTime date, DailyFeedbackEntry? feedback)? onDayTap;
  final void Function(DateTime date)? onAddFeedback;

  const LongGoalCalendarWidget({
    super.key,
    required this.goal,
    this.showAsDialog = true,
    this.onClose,
    this.onDayTap,
    this.onAddFeedback,
  });

  static Future<void> showAsBottomSheet(
    BuildContext context, {
    required LongGoalModel goal,
    void Function(DateTime date, DailyFeedbackEntry? feedback)? onDayTap,
    void Function(DateTime date)? onAddFeedback,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => LongGoalCalendarWidget(
        goal: goal,
        onDayTap: onDayTap,
        onAddFeedback: onAddFeedback,
      ),
    );
  }

  static Future<void> show(
    BuildContext context, {
    required LongGoalModel goal,
    void Function(DateTime date, DailyFeedbackEntry? feedback)? onDayTap,
    void Function(DateTime date)? onAddFeedback,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'LongGoalCalendar',
      barrierColor: Colors.black.withValues(alpha: 0.75),
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (ctx, _, _) => LongGoalCalendarWidget(
        goal: goal,
        showAsDialog: true,
        onClose: () => Navigator.of(ctx).pop(),
        onDayTap: onDayTap,
        onAddFeedback: onAddFeedback,
      ),
      transitionBuilder: (_, anim, _, child) {
        final c = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return Transform.scale(
          scale: 0.82 + (0.18 * c.value),
          child: Opacity(opacity: anim.value.clamp(0.0, 1.0), child: child),
        );
      },
    );
  }

  @override
  State<LongGoalCalendarWidget> createState() => _LGCalState();
}

class _LGCalState extends State<LongGoalCalendarWidget>
    with TickerProviderStateMixin {
  late PageController _pc;
  late List<DateTime> _months;
  int _pg = 0;

  late AnimationController _shimC, _pulC, _floC, _glC;
  late Animation<double> _shimA, _pulA, _floA, _glA;

  late DateTime _startDate;
  late DateTime _endDate;

  // ------------------------------------------------------------------------
  // v2.0 helpers
  // ------------------------------------------------------------------------
  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  bool _isDateScheduled(DateTime date) {
    final timeline = widget.goal.timeline;
    if (timeline == null) return false;
    final dayOnly = _dateOnly(date);
    final rawStart = timeline.startDate != null
        ? DateTime.tryParse(timeline.startDate!)
        : null;
    final rawEnd = timeline.endDate != null
        ? DateTime.tryParse(timeline.endDate!)
        : null;
    final start = rawStart != null ? _dateOnly(rawStart) : null;
    final end = rawEnd != null ? _dateOnly(rawEnd) : null;
    if (start != null && dayOnly.isBefore(start)) return false;
    if (end != null && dayOnly.isAfter(end)) return false;
    final workingDays = timeline.workingDays ?? [];
    if (workingDays.isEmpty) return true;
    final dayName = DateFormat('EEEE').format(dayOnly).toLowerCase();
    return workingDays.any((d) => d.toLowerCase() == dayName);
  }

  DailyFeedbackEntry? _getFeedbackForDate(DateTime date) {
    final targetDay = _dateOnly(date);
    final logs = widget.goal.feedback?.weeklyLogs ?? [];
    for (final week in logs) {
      for (final day in week.dailyFeedbacks ?? []) {
        final rawDate = day.feedbackDate ?? day.scheduledDate ?? day.dayId;
        if (rawDate != null) {
          final fbDate = DateTime.tryParse(rawDate);
          if (fbDate != null && _dateOnly(fbDate) == targetDay) {
            return day;
          }
        }
      }
    }
    return null;
  }

  WeekDayStatus _statusForDate(DateTime date) {
    final d = _dateOnly(date);
    final now = DateTime.now();
    final today = _dateOnly(now);

    if (d.isBefore(_startDate) || d.isAfter(_endDate)) {
      return WeekDayStatus.outOfRange;
    }

    final isScheduled = _isDateScheduled(date);
    final feedback = _getFeedbackForDate(date);
    final isComplete = feedback?.metrics?.isComplete ?? false;
    final hasPartial = (feedback?.metrics?.progress ?? 0) > 0;
    final fbStatus = feedback?.metrics?.status;

    // Check goal end date
    final goalEnd = widget.goal.timeline?.endDate != null
        ? DateTime.tryParse(widget.goal.timeline!.endDate!)
        : null;
    final goalEndOfDay = goalEnd != null
        ? DateTime(goalEnd.year, goalEnd.month, goalEnd.day, 23, 59, 59, 999)
        : null;
    final isGoalEnded = goalEndOfDay != null && now.isAfter(goalEndOfDay);

    // If day has feedback
    if (feedback != null) {
      if (isComplete ||
          (feedback.metrics?.pointsEarned ?? 0) > 0 ||
          fbStatus == 'completed') {
        return WeekDayStatus.completed;
      }
      if (fbStatus == 'overdue') {
        return WeekDayStatus.overdue;
      }
      if (fbStatus == 'missed') {
        return WeekDayStatus.missed;
      }
      if (hasPartial) {
        return WeekDayStatus.partial;
      }
    }

    if (!isScheduled) {
      return WeekDayStatus.restDay;
    }

    // Scheduled day without feedback
    if (d == today) {
      final endTimeStr = widget.goal.timeline?.dailyTimeSlot?.endTime;
      if (endTimeStr != null) {
        final parts = endTimeStr.split(':');
        if (parts.length >= 2) {
          final h = int.tryParse(parts[0]) ?? 23;
          final m = int.tryParse(parts[1]) ?? 59;
          final slotEndTime = DateTime(
            today.year,
            today.month,
            today.day,
            h,
            m,
          );
          if (now.isAfter(slotEndTime)) {
            return WeekDayStatus.overdue;
          }
        }
      }
      return WeekDayStatus.inProgress;
    }

    if (d.isBefore(today)) {
      // Past day with 0 feedback:
      // If goal has completely ended, it's missed
      // If goal is still ongoing, completion window is still open until goal endDate -> overdue!
      return isGoalEnded ? WeekDayStatus.missed : WeekDayStatus.overdue;
    }

    // future
    return WeekDayStatus.scheduled;
  }

  int get _completedWeeks =>
      widget.goal.weeklyInfo?.weeks
          ?.where((w) => w.isCompleted == true)
          .length ??
      0;
  int get _totalWeeks => widget.goal.weeklyInfo?.weeks?.length ?? 0;

  @override
  void initState() {
    super.initState();
    _computeDateRange();
    _months = _buildMonths();
    _pg = _todayPage();
    _pc = PageController(initialPage: _pg);
    _initAnims();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnims();
  }

  @override
  void didUpdateWidget(covariant LongGoalCalendarWidget old) {
    super.didUpdateWidget(old);
    if (old.goal.id != widget.goal.id ||
        old.goal.updatedAt != widget.goal.updatedAt) {
      _cachedStats = null;
      _computeDateRange();
      _months = _buildMonths();
      final p = _todayPage();
      if (p != _pg) {
        setState(() => _pg = p);
        _pc.jumpToPage(p);
      }
    }
  }

  @override
  void dispose() {
    _shimC.dispose();
    _pulC.dispose();
    _floC.dispose();
    _glC.dispose();
    _pc.dispose();
    super.dispose();
  }

  void _initAnims() {
    _shimC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _shimA = Tween<double>(
      begin: -1.5,
      end: 2.5,
    ).animate(CurvedAnimation(parent: _shimC, curve: Curves.easeInOut));
    _pulC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _pulA = Tween<double>(
      begin: 0.94,
      end: 1.08,
    ).animate(CurvedAnimation(parent: _pulC, curve: Curves.easeInOut));
    _floC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    _floA = Tween<double>(
      begin: -2.0,
      end: 2.0,
    ).animate(CurvedAnimation(parent: _floC, curve: Curves.easeInOut));
    _glC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _glA = Tween<double>(
      begin: 0.3,
      end: 0.8,
    ).animate(CurvedAnimation(parent: _glC, curve: Curves.easeInOut));
  }

  void _syncAnims() {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _shimC.stop();
      _shimC.value = 0.0;
      _pulC.stop();
      _pulC.value = 0.5;
      _floC.stop();
      _floC.value = 0.5;
      _glC.stop();
      _glC.value = 0.5;
    } else {
      if (!_shimC.isAnimating) _shimC.repeat();
      if (!_pulC.isAnimating) _pulC.repeat(reverse: true);
      if (!_floC.isAnimating) _floC.repeat(reverse: true);
      if (!_glC.isAnimating) _glC.repeat(reverse: true);
    }
  }

  void _computeDateRange() {
    final now = DateTime.now();
    final today = _dateOnly(now);
    final timeline = widget.goal.timeline;
    final parsedStart = timeline?.startDate != null
        ? DateTime.tryParse(timeline!.startDate!)
        : null;
    var start = parsedStart != null
        ? _dateOnly(parsedStart)
        : today.subtract(const Duration(days: 30));

    final parsedEnd = timeline?.endDate != null
        ? DateTime.tryParse(timeline!.endDate!)
        : null;
    var end = parsedEnd != null
        ? _dateOnly(parsedEnd)
        : today.add(const Duration(days: 30));

    final parsedCreated = widget.goal.createdAt != null
        ? DateTime.tryParse(widget.goal.createdAt!)
        : null;
    if (parsedCreated != null) {
      final createdAt = _dateOnly(parsedCreated);
      if (createdAt.isBefore(start)) start = createdAt;
    }

    final logs = widget.goal.feedback?.weeklyLogs ?? [];
    for (final week in logs) {
      for (final day in week.dailyFeedbacks ?? []) {
        if (day.feedbackDate != null) {
          final parsed = DateTime.tryParse(day.feedbackDate!);
          if (parsed != null) {
            final d = _dateOnly(parsed);
            if (d.isBefore(start)) start = d;
            if (d.isAfter(end)) end = d;
          }
        }
      }
    }

    if (widget.goal.isActive) {
      final upcoming = today.add(const Duration(days: 7));
      if (upcoming.isAfter(end)) end = upcoming;
    }

    if (end.difference(start).inDays < 6) {
      end = start.add(const Duration(days: 6));
    }
    _startDate = start;
    _endDate = end;
  }

  List<DateTime> _buildMonths() {
    final now = DateTime.now();
    // Strictly the start month of the goal — calendar NEVER goes back before this!
    final minMonth = DateTime(_startDate.year, _startDate.month);
    final endMonth = DateTime(_endDate.year, _endDate.month);
    final futureLimit = DateTime(now.year, now.month + 12);
    final maxMonth = endMonth.isAfter(futureLimit) ? endMonth : futureLimit;

    final months = <DateTime>[];
    var current = minMonth;
    while (!current.isAfter(maxMonth)) {
      months.add(current);
      current = DateTime(current.year, current.month + 1);
    }
    return months;
  }

  int _todayPage() {
    final now = DateTime.now();
    for (int i = 0; i < _months.length; i++) {
      if (_months[i].year == now.year && _months[i].month == now.month) {
        return i;
      }
    }
    for (int i = 0; i < _months.length; i++) {
      if (_months[i].year == _startDate.year &&
          _months[i].month == _startDate.month) {
        return i;
      }
    }
    return _months.isEmpty ? 0 : _months.length - 1;
  }

  /// Returns the actual number of grid rows needed for [month].
  int _rowCount(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    final lead = first.weekday % 7;
    final total = lead + last.day;
    return (total / 7).ceil();
  }

  List<_Cell> _cells(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    final dates = <DateTime>[];
    final lead = first.weekday % 7;
    for (int i = lead; i > 0; i--) {
      dates.add(first.subtract(Duration(days: i)));
    }
    for (int i = 0; i < last.day; i++) {
      dates.add(first.add(Duration(days: i)));
    }
    // Only pad to the next complete row — never always 6 rows.
    final rows = (dates.length / 7).ceil();
    final trail = (rows * 7) - dates.length;
    for (int i = 1; i <= trail; i++) {
      dates.add(last.add(Duration(days: i)));
    }

    final today = _dateOnly(DateTime.now());
    return dates.map((date) {
      final d = _dateOnly(date);
      final isCurrentMonth = date.month == month.month;
      if (!isCurrentMonth) {
        return _Cell(
          date: date,
          status: WeekDayStatus.outOfRange,
          isCurMonth: false,
          isToday: false,
          isScheduled: false,
          inTimeline: false,
        );
      }
      final inTimeline = !d.isBefore(_startDate) && !d.isAfter(_endDate);
      final isStart = d.isAtSameMomentAs(_startDate);
      final isEnd = d.isAtSameMomentAs(_endDate);
      return _Cell(
        date: date,
        status: _statusForDate(date),
        feedbackEntry: _getFeedbackForDate(date),
        isCurMonth: true,
        isToday: d == today,
        isScheduled: _isDateScheduled(date),
        inTimeline: inTimeline,
        isStartDate: isStart,
        isEndDate: isEnd,
      );
    }).toList();
  }

  Map<String, int>? _cachedStats;

  Map<String, int> _stats() {
    if (_cachedStats != null) return _cachedStats!;
    int comp = 0, active = 0, missed = 0, sched = 0;
    var cur = DateTime(_startDate.year, _startDate.month, _startDate.day);
    while (!cur.isAfter(_endDate)) {
      if (_isDateScheduled(cur)) {
        final s = _statusForDate(cur);
        switch (s) {
          case WeekDayStatus.completed:
            comp++;
            break;
          case WeekDayStatus.overdue:
          case WeekDayStatus.inProgress:
          case WeekDayStatus.partial:
            active++;
            break;
          case WeekDayStatus.missed:
            missed++;
            break;
          case WeekDayStatus.scheduled:
            sched++;
            break;
          default:
            break;
        }
      }
      cur = DateTime(cur.year, cur.month, cur.day + 1);
    }
    _cachedStats = {
      'completed': comp,
      'active': active,
      'missed': missed,
      'scheduled': sched,
    };
    return _cachedStats!;
  }

  DailyFeedbackSummaryData _buildSummaryData({
    required DateTime date,
    required DailyFeedbackEntry? feedback,
    required WeekDayStatus status,
    required bool isToday,
  }) {
    // Collect all feedback entries for the day
    final targetDay = _dateOnly(date);
    final logs = widget.goal.feedback?.weeklyLogs ?? [];
    final dailyEntries = <DailyFeedbackEntry>[];
    for (final week in logs) {
      for (final day in week.dailyFeedbacks ?? []) {
        final rawDate = day.feedbackDate ?? day.scheduledDate ?? day.dayId;
        if (rawDate != null) {
          final fbDate = DateTime.tryParse(rawDate);
          if (fbDate != null && _dateOnly(fbDate) == targetDay) {
            dailyEntries.add(day);
          }
        }
      }
    }
    final fb = dailyEntries.isNotEmpty ? dailyEntries.first : feedback;
    final metrics = fb?.metrics;
    final content = fb?.content;

    final isMissed = !isToday && status == WeekDayStatus.missed;
    final isComplete = metrics?.isComplete ?? false;
    final progress = metrics?.progress ?? 0;
    final pointsEarned = metrics?.pointsEarned ?? 0;
    final rating = metrics?.rating ?? 0.0;

    final feedbackTexts = <String>[];
    if (content?.feedbackText != null && content!.feedbackText!.isNotEmpty) {
      feedbackTexts.add(content.feedbackText!);
    }
    feedbackTexts.addAll(content?.keyLearnings ?? []);
    feedbackTexts.addAll(content?.challengesFaced ?? []);

    final mediaFiles = <Map<String, dynamic>>[];
    for (final media in content?.mediaUrls ?? []) {
      mediaFiles.add({
        'type': media.type ?? 'image',
        'url': media.url,
        'thumbnail': null,
        'duration': null,
      });
    }

    // Return the summary using the v2.0 constructor directly
    return DailyFeedbackSummaryData(
      taskId: widget.goal.id ?? '',
      taskTitle: widget.goal.title ?? '',
      date: date,
      statusData: {
        'status': widget.goal.indicators?.status ?? 'pending',
        'priority': widget.goal.indicators?.priority ?? 'normal',
      },
      onAddFeedback: widget.onAddFeedback != null
          ? () => widget.onAddFeedback!(date)
          : null,
      taskType: 'long_goal',
      progress: progress,
      pointsEarned: pointsEarned,
      rating: rating,
      isComplete: isComplete,
      isMissed: isMissed,
      isToday: isToday,
      statusLabel: _statusLabel(status),
      feedbackTexts: feedbackTexts,
      mediaFiles: mediaFiles,
      submissionQuality: metrics?.submissionQuality,
      penaltyPoints: metrics?.penaltyPoints,
      penaltyReason: (metrics?.penaltyPoints ?? 0) > 0
          ? 'Penalty applied for missed check-in'
          : null,
      strengths: fb?.dayInsights?.strengths,
      areasForImprovement: fb?.dayInsights?.areasForImprovement,
      recommendations: fb?.dayInsights?.recommendations,
    );
  }

  String _statusLabel(WeekDayStatus s) {
    switch (s) {
      case WeekDayStatus.completed:
        return 'Completed';
      case WeekDayStatus.overdue:
        return 'Overdue';
      case WeekDayStatus.inProgress:
        return 'In Progress';
      case WeekDayStatus.missed:
        return 'Missed';
      case WeekDayStatus.scheduled:
        return 'Scheduled';
      case WeekDayStatus.partial:
        return 'Partial Progress';
      case WeekDayStatus.restDay:
        return 'Rest Day';
      default:
        return 'Unknown';
    }
  }

  void _nav(int p) {
    if (p < 0 || p >= _months.length) return;
    HapticFeedback.selectionClick();
    _pc.animateToPage(
      p,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _tap(_Cell c) {
    if (!c.isCurMonth) return;
    HapticFeedback.mediumImpact();

    if (widget.onDayTap != null) {
      widget.onDayTap!(c.date, c.feedbackEntry);
      return;
    }

    if (c.isScheduled) {
      final summaryData = _buildSummaryData(
        date: c.date,
        feedback: c.feedbackEntry,
        status: c.status,
        isToday: c.isToday,
      );
      showDialog(
        context: context,
        builder: (_) => DailyFeedbackSummaryDialog(data: summaryData),
      );
      return;
    }

    _showDayInfo(c);
  }

  void _showDayInfo(_Cell c) {
    final today = _dateOnly(DateTime.now());
    String msg;
    Color color;

    if (!c.inTimeline) {
      msg = 'Outside goal timeline';
      color = Colors.grey;
    } else if (c.date.isAfter(today)) {
      msg =
          'Scheduled for ${DateFormat('EEEE').format(c.date)} — Stay focused!';
      color = Colors.orange;
    } else if (c.isScheduled) {
      msg = 'No feedback recorded for this day';
      color = Colors.red;
    } else {
      msg = 'Rest day — No goal activity scheduled';
      color = Colors.blueGrey;
    }

    if (!mounted) return;
    if (color == Colors.red) {
      AppSnackbar.error(msg);
    } else if (color == Colors.orange) {
      AppSnackbar.warning(msg);
    } else {
      AppSnackbar.info(title: msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context);
    final dk = th.brightness == Brightness.dark;
    final stats = _stats();
    final content = _buildContent(th, dk, stats);

    if (widget.showAsDialog) {
      return Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_Tok.br),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: Colors.transparent,
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 420,
                maxHeight: MediaQuery.sizeOf(context).height * 0.9,
              ),
              child: SingleChildScrollView(child: content),
            ),
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                if (widget.onClose != null) {
                  widget.onClose!.call();
                } else if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
              },
              child: Container(
                margin: const EdgeInsets.all(16),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: dk
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: dk ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(child: content),
    );
  }

  Widget _buildContent(ThemeData th, bool dk, Map<String, int> stats) {
    return AnimatedBuilder(
      animation: _glA,
      builder: (_, child) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dk
                ? [const Color(0xFF0F0F1E), const Color(0xFF1A1A2E)]
                : [const Color(0xFFF8F9FF), Colors.white],
          ),
          borderRadius: BorderRadius.circular(_Tok.br),
          border: Border.all(
            color: dk
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: th.colorScheme.primary.withValues(
                alpha: _glA.value * 0.15,
              ),
              blurRadius: 30,
              spreadRadius: -5,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: dk ? 0.5 : 0.12),
              blurRadius: 40,
              offset: const Offset(0, 20),
              spreadRadius: -10,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_Tok.br),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.showAsDialog)
                _header(th, dk)
              else
                StandardBottomSheetHeader(
                  title: 'Activity Calendar',
                  subtitle: 'Goal Timeline & Daily Check-ins',
                  icon: Icons.calendar_month_rounded,
                  onClose: () {
                    if (widget.onClose != null) {
                      widget.onClose!.call();
                    } else if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              _goalInfo(th, dk),
              _legend(th, dk),
              _monthNav(th, dk),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _wdHdr(th, dk),
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final gridWidth = width - 24; // 12 padding on each side
                  final cellWidth = (gridWidth - (6 * _Tok.gap)) / 7;
                  // Use the actual row count of the current month — no wasted row.
                  final rows = _rowCount(_months[_pg]);
                  final gridHeight =
                      (rows * cellWidth) + ((rows - 1) * _Tok.gap);
                  return SizedBox(
                    height: gridHeight,
                    child: PageView.builder(
                      controller: _pc,
                      onPageChanged: (p) => setState(() => _pg = p),
                      itemCount: _months.length,
                      itemBuilder: (_, i) => _grid(_cells(_months[i]), th, dk),
                    ),
                  );
                },
              ),
              if (_months.length > 1) ...[
                const SizedBox(height: 10),
                _dots(th),
              ],
              const SizedBox(height: 12),
              _statsSummary(th, dk, stats),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  // ---- UI components (identical to original but using v2.0 computed values) ----
  Widget _header(ThemeData th, bool dk) => Container(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 0),
    child: Row(
      children: [
        AnimatedBuilder(
          animation: _floA,
          builder: (_, child) =>
              Transform.translate(offset: Offset(0, _floA.value), child: child),
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [th.colorScheme.primary, th.colorScheme.secondary],
              ),
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: th.colorScheme.primary.withValues(alpha: 0.4),
                  blurRadius: 15,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GOAL TIMELINE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: th.colorScheme.primary,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Activity Calendar',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: dk ? Colors.white : Colors.black87,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _goalInfo(ThemeData th, bool dk) {
    final range =
        '${DateFormat('MMM d').format(_startDate)} – ${DateFormat('MMM d, yyyy').format(_endDate)}';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: widget.goal.getCardGradient(isDarkMode: dk).take(2).toList(),
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: widget.goal
                .getCardGradient(isDarkMode: dk)
                .first
                .withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.goal.title ?? '',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.flag_rounded,
                      size: 13,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '$_completedWeeks/$_totalWeeks Weeks · $range',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _miniProgress(
            widget.goal.metadata?.overallStats?.completionRate?.round() ?? 0,
          ),
        ],
      ),
    );
  }

  Widget _miniProgress(int progress) => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.2),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 2),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: AdvancedProgressIndicator(
            progress: progress / 100,
            size: 44,
            strokeWidth: 4,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            foregroundColor: Colors.white,
            shape: ProgressShape.circular,
            strokeCap: StrokeCap.round,
            showGlow: false,
            labelStyle: ProgressLabelStyle.none,
          ),
        ),
        Text(
          '$progress%',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );

  Widget _legend(ThemeData th, bool dk) {
    const items = [
      (WeekDayStatus.completed, 'Done', Icons.check_circle_rounded),
      (WeekDayStatus.inProgress, 'Today', Icons.play_circle_rounded),
      (WeekDayStatus.scheduled, 'Upcoming', Icons.schedule_rounded),
      (WeekDayStatus.missed, 'Missed', Icons.cancel_rounded),
      (WeekDayStatus.restDay, 'Rest', Icons.bedtime_rounded),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: dk
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dk
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 10,
            runSpacing: 6,
            children: items.map((it) {
              final isToday = it.$1 == WeekDayStatus.inProgress;
              return AnimatedBuilder(
                animation: _pulA,
                builder: (_, _) => Transform.scale(
                  scale: isToday ? _pulA.value : 1.0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: it.$1.g.take(2).toList(),
                          ),
                          borderRadius: BorderRadius.circular(5),
                          boxShadow: isToday
                              ? [
                                  BoxShadow(
                                    color: it.$1.primary.withValues(alpha: 0.5),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(it.$3, size: 10, color: Colors.white),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        it.$2,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: dk ? Colors.white54 : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF06B6D4), Color(0xFF0891B2)],
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'START',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Start Date',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: dk ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF43F5E), Color(0xFFE11D48)],
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'END',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'End Date',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: dk ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _monthNav(ThemeData th, bool dk) => AnimatedBuilder(
    animation: _floA,
    builder: (_, child) =>
        Transform.translate(offset: Offset(0, _floA.value * 0.3), child: child),
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            th.colorScheme.primary.withValues(alpha: 0.1),
            th.colorScheme.secondary.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: th.colorScheme.primary.withValues(alpha: 0.15),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          _navBtn(Icons.chevron_left_rounded, _pg > 0, () => _nav(_pg - 1), th),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
                  child: c,
                ),
              ),
              child: Text(
                DateFormat('MMMM yyyy').format(_months[_pg]),
                key: ValueKey(_months[_pg]),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  foreground: Paint()
                    ..shader = LinearGradient(
                      colors: [
                        th.colorScheme.primary,
                        th.colorScheme.secondary,
                      ],
                    ).createShader(const Rect.fromLTWH(0, 0, 200, 30)),
                ),
              ),
            ),
          ),
          _navBtn(
            Icons.chevron_right_rounded,
            _pg < _months.length - 1,
            () => _nav(_pg + 1),
            th,
          ),
        ],
      ),
    ),
  );

  Widget _navBtn(IconData icon, bool en, VoidCallback cb, ThemeData th) =>
      GestureDetector(
        onTap: en
            ? () {
                HapticFeedback.lightImpact();
                cb();
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: en
                ? th.colorScheme.primary.withValues(alpha: 0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            size: 24,
            color: en
                ? th.colorScheme.primary
                : th.colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
          ),
        ),
      );

  Widget _grid(List<_Cell> cells, ThemeData th, bool dk) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 1.0,
        crossAxisSpacing: _Tok.gap,
        mainAxisSpacing: _Tok.gap,
      ),
      itemCount: cells.length,
      itemBuilder: (_, i) => _cell(cells[i], i, th, dk),
    ),
  );

  Widget _wdHdr(ThemeData th, bool dk) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    decoration: BoxDecoration(
      color: dk
          ? Colors.white.withValues(alpha: 0.04)
          : Colors.black.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: List.generate(7, (i) {
        final now = DateTime.now();
        final date = now.subtract(Duration(days: (now.weekday % 7) - i));
        final isSched = _isDateScheduled(date);
        final isWe = i == 0 || i == 6;
        return Expanded(
          child: Center(
            child: Text(
              _Tok.dayShort[i],
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isSched
                    ? th.colorScheme.primary
                    : isWe
                    ? (dk
                          ? Colors.red.shade300.withValues(alpha: 0.6)
                          : Colors.red.shade400.withValues(alpha: 0.7))
                    : (dk ? Colors.white38 : Colors.black38),
              ),
            ),
          ),
        );
      }),
    ),
  );

  Widget _cell(_Cell c, int idx, ThemeData th, bool dk) =>
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
            ? Duration.zero
            : Duration(milliseconds: 200 + (idx % 14) * 15),
        curve: Curves.easeOutBack,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: GestureDetector(
          onTap: () => _tap(c),
          child: c.isToday
              ? AnimatedBuilder(
                  animation: _pulA,
                  builder: (_, child) =>
                      Transform.scale(scale: _pulA.value, child: child),
                  child: _cc(c, dk),
                )
              : _cc(c, dk),
        ),
      );

  Widget _cc(_Cell c, bool dk) {
    if (!c.isCurMonth) {
      return Center(
        child: Text(
          '${c.date.day}',
          style: TextStyle(
            fontSize: 10,
            color: dk
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      );
    }
    final st = c.status;
    if (st == WeekDayStatus.outOfRange) {
      return Container(
        decoration: BoxDecoration(
          color: dk
              ? Colors.white.withValues(alpha: 0.02)
              : Colors.black.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(_Tok.cr),
        ),
        child: Center(
          child: Text(
            '${c.date.day}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: dk
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.12),
            ),
          ),
        ),
      );
    }
    final isRest = st == WeekDayStatus.restDay;
    final colors = st.g;
    final op = isRest ? 0.15 : (c.isToday ? 1.0 : 0.85);
    final glow = c.isToday ? 0.6 : (isRest ? 0.0 : 0.18);
    return RepaintBoundary(
      child: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            decoration: BoxDecoration(
              gradient: isRest
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        colors[0].withValues(alpha: op),
                        colors[1].withValues(alpha: (op - 0.12).clamp(0, 1)),
                        colors[2].withValues(alpha: (op - 0.2).clamp(0, 1)),
                      ],
                    ),
              color: isRest
                  ? (dk
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.04))
                  : null,
              borderRadius: BorderRadius.circular(_Tok.cr),
              border: Border.all(
                color: c.isToday
                    ? colors[0].withValues(alpha: 0.9)
                    : (c.hasFeedback && !isRest)
                    ? colors[0].withValues(alpha: 0.3)
                    : Colors.transparent,
                width: c.isToday ? 2.5 : 1.0,
              ),
              boxShadow: glow > 0
                  ? [
                      BoxShadow(
                        color: colors[0].withValues(alpha: glow),
                        blurRadius: c.isToday ? 14 : 5,
                        spreadRadius: c.isToday ? 1 : -2,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Center(child: _inner(c, isRest, dk)),
          ),
          if (c.isToday || st == WeekDayStatus.inProgress)
            Positioned.fill(child: _Shimmer(a: _shimA)),
          if (c.hasFeedback)
            Positioned(
              bottom: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.forum_rounded,
                      size: 7,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${c.feedbackCount}',
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (c.isStartDate)
            Positioned(
              top: 2,
              left: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF06B6D4), Color(0xFF0891B2)],
                  ),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.cyan.withValues(alpha: 0.4),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Text(
                  'START',
                  style: TextStyle(
                    fontSize: 6.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          if (c.isEndDate)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF43F5E), Color(0xFFE11D48)],
                  ),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.pink.withValues(alpha: 0.4),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Text(
                  'END',
                  style: TextStyle(
                    fontSize: 6.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          if (c.isComplete)
            Positioned(
              top: c.isEndDate ? 14 : 3,
              right: 3,
              child: Container(
                padding: const EdgeInsets.all(1),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  size: 11,
                  color: Color(0xFF10B981),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _inner(_Cell c, bool rest, bool dk) {
    final textC = rest
        ? (dk
              ? Colors.white.withValues(alpha: 0.35)
              : Colors.black.withValues(alpha: 0.3))
        : Colors.white;
    return Text(
      '${c.date.day}',
      style: TextStyle(
        fontSize: 14,
        fontWeight: rest ? FontWeight.w500 : FontWeight.w800,
        color: textC,
        height: 1,
      ),
    );
  }

  Widget _dots(ThemeData th) {
    const maxDots = 9;
    final total = _months.length;
    int start = 0;
    int end = total;
    if (total > maxDots) {
      start = (_pg - (maxDots ~/ 2)).clamp(0, total - maxDots);
      end = start + maxDots;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = start; i < end; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _pg ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: i == _pg
                    ? LinearGradient(
                        colors: [
                          th.colorScheme.primary,
                          th.colorScheme.secondary,
                        ],
                      )
                    : null,
                color: i == _pg
                    ? null
                    : th.colorScheme.primary.withValues(alpha: 0.2),
              ),
            ),
          if (total > maxDots) ...[
            const SizedBox(width: 6),
            Text(
              '${_pg + 1}/$total',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: th.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statsSummary(ThemeData th, bool dk, Map<String, int> stats) {
    final total =
        (stats['completed'] ?? 0) +
        (stats['active'] ?? 0) +
        (stats['missed'] ?? 0) +
        (stats['scheduled'] ?? 0);

    final list = [
      (total, 'Total', const Color(0xFF9C88FF), Icons.calendar_month_rounded),
      (
        stats['scheduled'] ?? 0,
        'Upcoming',
        const Color(0xFFFF9500),
        Icons.schedule_rounded,
      ),
      (
        stats['missed'] ?? 0,
        'Missed',
        const Color(0xFFFF5252),
        Icons.cancel_rounded,
      ),
      (
        stats['completed'] ?? 0,
        'Done',
        const Color(0xFF00E676),
        Icons.check_circle_rounded,
      ),
      (
        stats['active'] ?? 0,
        'Pending',
        const Color(0xFF3B82F6),
        Icons.hourglass_empty_rounded,
      ),
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: dk
            ? Colors.white.withValues(alpha: 0.03)
            : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: dk ? Colors.white10 : Colors.black12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: list
            .map(
              (it) => Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: it.$3.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(it.$4, color: it.$3, size: 18),
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${it.$1}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: it.$3,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        it.$2,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: dk ? Colors.white54 : Colors.black54,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _Shimmer extends StatelessWidget {
  final Animation<double> a;
  const _Shimmer({required this.a});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: a,
    builder: (_, _) => Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_Tok.cr),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [
            (a.value - 0.4).clamp(0.0, 1.0),
            a.value.clamp(0.0, 1.0),
            (a.value + 0.4).clamp(0.0, 1.0),
          ],
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.15),
            Colors.white.withValues(alpha: 0),
          ],
        ),
      ),
    ),
  );
}
