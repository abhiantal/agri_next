import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/shared_widgets/add_edit_widgets/daily_feedback_summary_viewer.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';

enum WeekDayStatus {
  scheduled,
  completed,
  dueDate,
  missed,
  inProgress,
  feedbackVerified,
  feedbackNotVerified,
  restDay,
  outOfRange,
}

class _DF {
  static String daysLeft(DateTime? end) {
    if (end == null) return '—';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(end.year, end.month, end.day);
    final d = target.difference(today).inDays;
    if (d < 0) return '${-d}d overdue';
    if (d == 0) return 'Due today';
    return '${d}d left';
  }
}

class _Tok {
  const _Tok._();

  static const double br = 24.0;
  static const double cr = 14.0;
  static const double gap = 6.0;

  static const dayShort = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  static const Map<WeekDayStatus, List<Color>> sg = {
    WeekDayStatus.scheduled: [
      Color(0xFF3B82F6),
      Color(0xFF2563EB),
      Color(0xFF82B1FF),
    ], // Scheduled (in timeline)
    WeekDayStatus.completed: [
      Color(0xFF10B981),
      Color(0xFF059669),
      Color(0xFF69F0AE),
    ], // Complete Date
    WeekDayStatus.dueDate: [
      Color(0xFFF43F5E),
      Color(0xFFE11D48),
      Color(0xFFFDA4AF),
    ], // Target Due / End Date
    WeekDayStatus.missed: [
      Color(0xFFEF4444),
      Color(0xFFDC2626),
      Color(0xFFFF8A80),
    ], // Missed / Overdue
    WeekDayStatus.inProgress: [
      Color(0xFF06B6D4),
      Color(0xFF0891B2),
      Color(0xFF67E8F9),
    ], // Added / Start Date
    WeekDayStatus.feedbackVerified: [
      Color(0xFF4CAF50),
      Color(0xFF43A047),
      Color(0xFF81C784),
    ], // Verified Feedback
    WeekDayStatus.feedbackNotVerified: [
      Color(0xFFE53935),
      Color(0xFFD32F2F),
      Color(0xFFEF5350),
    ], // Unverified Feedback
    WeekDayStatus.restDay: [
      Color(0xFF64748B),
      Color(0xFF475569),
      Color(0xFF94A3B8),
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
}

class _Cell {
  final DateTime date;
  final WeekDayStatus status;
  final bool hasFeedbackEntry;
  final bool isFeedbackVerified;
  final bool isCurMonth, isToday, isScheduled, inTimeline, isDueDate;
  final bool isStartDate, isEndDate;

  const _Cell({
    required this.date,
    required this.status,
    this.hasFeedbackEntry = false,
    this.isFeedbackVerified = false,
    required this.isCurMonth,
    required this.isToday,
    required this.isScheduled,
    required this.inTimeline,
    this.isDueDate = false,
    this.isStartDate = false,
    this.isEndDate = false,
  });

  bool get hasFeedback => hasFeedbackEntry;
  int get feedbackCount => hasFeedbackEntry ? 1 : 0;
  bool get isComplete => status == WeekDayStatus.completed;
  bool get canTap =>
      isCurMonth &&
      (inTimeline || isDueDate || hasFeedbackEntry || isStartDate);
}

class BucketCalendarWidget extends StatefulWidget {
  final BucketModel bucket;
  final bool showAsDialog;
  final VoidCallback? onClose;
  final void Function(DateTime date)? onDayTap;

  const BucketCalendarWidget({
    super.key,
    required this.bucket,
    this.showAsDialog = true,
    this.onClose,
    this.onDayTap,
  });

  static Future<void> show(
    BuildContext context, {
    required BucketModel bucket,
    void Function(DateTime date)? onDayTap,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'BucketCalendar',
      barrierColor: Colors.black.withValues(alpha: 0.75),
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (ctx, _, _) => BucketCalendarWidget(
        bucket: bucket,
        showAsDialog: true,
        onClose: () => Navigator.of(ctx).pop(),
        onDayTap: onDayTap,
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
  State<BucketCalendarWidget> createState() => _BucketCalState();
}

class _BucketCalState extends State<BucketCalendarWidget>
    with TickerProviderStateMixin {
  late PageController _pc;
  late List<DateTime> _months;
  int _pg = 0;

  late AnimationController _shimC, _glC;
  late Animation<double> _shimA, _glA;

  late DateTime _startDate;
  late DateTime _endDate;

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  bool _isDateInRange(DateTime date) {
    final t = widget.bucket.timeline;
    final start = t.startDate ?? t.addedDate;
    final end = t.dueDate ?? (t.completeDate ?? DateTime.now());
    final d = _dateOnly(date);
    return !d.isBefore(_dateOnly(start)) && !d.isAfter(_dateOnly(end));
  }

  bool? _getFeedbackVerified(DateTime date) {
    final d = _dateOnly(date);
    bool? verified;
    for (final item in widget.bucket.checklist) {
      for (final fb in item.feedbacks) {
        if (_dateOnly(fb.timestamp) == d) {
          if (fb.isAiVerified == true) return true;
          verified = false;
        }
      }
    }
    return verified;
  }

  bool _isCompleteDate(DateTime date) {
    if (widget.bucket.timeline.completeDate == null) return false;
    return _dateOnly(widget.bucket.timeline.completeDate!) == _dateOnly(date);
  }

  bool _isDueDate(DateTime date) {
    if (widget.bucket.timeline.dueDate == null) return false;
    return _dateOnly(widget.bucket.timeline.dueDate!) == _dateOnly(date);
  }

  bool _isAddedDate(DateTime date) {
    return _dateOnly(widget.bucket.timeline.addedDate) == _dateOnly(date);
  }

  WeekDayStatus _statusForDate(DateTime date) {
    final d = _dateOnly(date);
    final today = _dateOnly(DateTime.now());

    // 1. Completed date
    if (_isCompleteDate(d)) return WeekDayStatus.completed;

    // 2. Due date
    if (_isDueDate(d)) {
      final isOverdue = d.isBefore(today) && !widget.bucket.isCompleted;
      return isOverdue ? WeekDayStatus.missed : WeekDayStatus.dueDate;
    }

    // 3. Added / Start date
    if (_isAddedDate(d) ||
        (widget.bucket.timeline.startDate != null &&
            _dateOnly(widget.bucket.timeline.startDate!) == d)) {
      return WeekDayStatus.inProgress;
    }

    // 4. Feedback dates
    final fbVerified = _getFeedbackVerified(d);
    if (fbVerified != null) {
      return fbVerified
          ? WeekDayStatus.feedbackVerified
          : WeekDayStatus.feedbackNotVerified;
    }

    // 5. In timeline range
    if (_isDateInRange(d)) return WeekDayStatus.scheduled;

    return WeekDayStatus.restDay;
  }

  bool _animsStarted = false;

  @override
  void initState() {
    super.initState();
    _computeDateRange();
    _months = _buildMonths();
    _pg = _todayPage();
    _pc = PageController(initialPage: _pg);
    _shimC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _shimA = Tween<double>(
      begin: -1.5,
      end: 2.5,
    ).animate(CurvedAnimation(parent: _shimC, curve: Curves.easeInOut));
    _glC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _glA = Tween<double>(
      begin: 0.3,
      end: 0.8,
    ).animate(CurvedAnimation(parent: _glC, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      if (_shimC.isAnimating) _shimC.stop();
      if (_glC.isAnimating) _glC.stop();
      _shimC.value = 0.0;
      _glC.value = 0.5;
    } else if (!_animsStarted) {
      _animsStarted = true;
      _shimC.repeat();
      _glC.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant BucketCalendarWidget old) {
    super.didUpdateWidget(old);
    if (old.bucket.id != widget.bucket.id ||
        old.bucket.updatedAt != widget.bucket.updatedAt) {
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
    _glC.dispose();
    _pc.dispose();
    super.dispose();
  }

  void _computeDateRange() {
    final now = DateTime.now();
    final today = _dateOnly(now);
    final t = widget.bucket.timeline;

    var start = _dateOnly(t.startDate ?? t.addedDate);
    var end = t.dueDate != null
        ? _dateOnly(t.dueDate!)
        : today.add(const Duration(days: 30));

    if (t.completeDate != null) {
      final comp = _dateOnly(t.completeDate!);
      if (comp.isAfter(end)) end = comp;
    }

    // Check feedbacks for any out of bounds dates
    for (final c in widget.bucket.checklist) {
      for (final f in c.feedbacks) {
        final d = _dateOnly(f.timestamp);
        if (d.isBefore(start)) start = d;
        if (d.isAfter(end)) end = d;
      }
    }

    if (end.difference(start).inDays < 6) {
      end = start.add(const Duration(days: 6));
    }

    _startDate = start;
    _endDate = end;
  }

  List<DateTime> _buildMonths() {
    final startMonth = DateTime(_startDate.year, _startDate.month, 1);
    final now = DateTime.now();
    var maxMonth = DateTime(now.year, now.month + 12, 1);
    if (_endDate.isAfter(maxMonth)) {
      maxMonth = DateTime(_endDate.year, _endDate.month + 1, 1);
    }
    final months = <DateTime>[];
    var current = startMonth;
    while (!current.isAfter(maxMonth)) {
      months.add(current);
      current = DateTime(current.year, current.month + 1, 1);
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
      final fbStatus = _getFeedbackVerified(date);
      final isDue = _isDueDate(date);
      final isStart = d == _startDate;
      final isEnd = d == _endDate || isDue;
      return _Cell(
        date: date,
        status: _statusForDate(date),
        hasFeedbackEntry: fbStatus != null,
        isFeedbackVerified: fbStatus == true,
        isCurMonth: true,
        isToday: d == today,
        isScheduled: _isDateInRange(date),
        inTimeline: inTimeline,
        isDueDate: isDue,
        isStartDate: isStart,
        isEndDate: isEnd,
      );
    }).toList();
  }

  Map<String, int> _stats() {
    int totalFeedbacks = 0;
    int checklistCompleted = 0;
    int checklistPending = 0;
    int aiVerified = 0;
    int notVerified = 0;

    for (final item in widget.bucket.checklist) {
      if (item.done) {
        checklistCompleted++;
      } else {
        checklistPending++;
      }
      for (final fb in item.feedbacks) {
        totalFeedbacks++;
        if (fb.isAiVerified == true) {
          aiVerified++;
        } else {
          notVerified++;
        }
      }
    }

    return {
      'feedbackCount': totalFeedbacks,
      'completed': checklistCompleted,
      'pending': checklistPending,
      'verified': aiVerified,
      'notVerified': notVerified,
    };
  }

  String _statusLabel(WeekDayStatus st) {
    switch (st) {
      case WeekDayStatus.completed:
        return 'Completed';
      case WeekDayStatus.dueDate:
        return 'Target Due Date';
      case WeekDayStatus.missed:
        return 'Missed / Overdue';
      case WeekDayStatus.inProgress:
        return 'In Progress';
      case WeekDayStatus.feedbackVerified:
        return 'Verified Feedback';
      case WeekDayStatus.feedbackNotVerified:
        return 'Unverified Feedback';
      case WeekDayStatus.scheduled:
        return 'In Timeline';
      case WeekDayStatus.restDay:
        return 'Rest Day';
      case WeekDayStatus.outOfRange:
        return 'Out of Range';
    }
  }

  DailyFeedbackSummaryData _buildSummaryData({
    required DateTime date,
    required WeekDayStatus status,
    required bool isToday,
  }) {
    final d = _dateOnly(date);
    final dailyFeedbacks = <ChecklistFeedback>[];
    for (final item in widget.bucket.checklist) {
      for (final fb in item.feedbacks) {
        if (_dateOnly(fb.timestamp) == d) {
          dailyFeedbacks.add(fb);
        }
      }
    }

    final fb = dailyFeedbacks.isNotEmpty ? dailyFeedbacks.first : null;

    final feedbackTexts = <String>[];
    if (fb?.content.feedbackText != null &&
        fb!.content.feedbackText.isNotEmpty) {
      feedbackTexts.add(fb.content.feedbackText);
    }
    feedbackTexts.addAll(fb?.content.keyLearnings ?? []);
    feedbackTexts.addAll(fb?.content.challengesFaced ?? []);

    final mediaFiles = <Map<String, dynamic>>[];
    for (final media in fb?.content.mediaUrls ?? []) {
      mediaFiles.add({
        'type': media.type,
        'url': media.url,
        'thumbnail': null,
        'duration': null,
      });
    }

    final isDue = _isDueDate(date);
    final isOverdue =
        isDue &&
        !isToday &&
        date.isBefore(_dateOnly(DateTime.now())) &&
        !widget.bucket.isCompleted;
    final isMissed = isOverdue || (!isToday && status == WeekDayStatus.missed);
    final isComplete = status == WeekDayStatus.completed || _isCompleteDate(d);

    String label = _statusLabel(status);
    if (isDue) {
      label = isOverdue ? 'Overdue Due Date' : 'Target Due Date';
    }

    return DailyFeedbackSummaryData(
      taskId: widget.bucket.id,
      taskTitle: widget.bucket.details.description,
      date: date,
      taskType: 'bucket',
      statusData: {'status': widget.bucket.metadata.status},
      progress: widget.bucket.metadata.pointsEarned,
      pointsEarned: widget.bucket.metadata.pointsEarned,
      rating: (fb?.feedbackInsights?.qualityScore.toDouble() ?? 0.0) / 20.0,
      isComplete: isComplete,
      isMissed: isMissed,
      isToday: isToday,
      statusLabel: label,
      feedbackTexts: feedbackTexts,
      mediaFiles: mediaFiles,
      submissionQuality: fb?.feedbackInsights?.submissionQuality,
      penaltyPoints: null,
      penaltyReason: null,
      strengths: null,
      areasForImprovement: null,
      recommendations: null,
      onAddFeedback: widget.onDayTap != null
          ? () => widget.onDayTap!(date)
          : null,
    );
  }

  void _handleDayTap(_Cell c) {
    if (!c.canTap) return;
    HapticFeedback.selectionClick();

    if (c.isScheduled || c.hasFeedbackEntry || c.isToday || c.isDueDate) {
      final summaryData = _buildSummaryData(
        date: c.date,
        status: c.status,
        isToday: c.isToday,
      );
      showDialog(
        context: context,
        builder: (_) => DailyFeedbackSummaryDialog(data: summaryData),
      );
      return;
    }

    if (widget.onDayTap != null) {
      widget.onDayTap!(c.date);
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
              constraints: const BoxConstraints(maxWidth: 420),
              child: content,
            ),
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                if (widget.onClose != null) {
                  widget.onClose!();
                } else if (widget.showAsDialog) {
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
    return content;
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
              if (widget.showAsDialog) _header(th, dk),
              _bucketInfo(th, dk),
              _legend(th, dk),
              _calendar(th, dk),
              _statsSummary(th, dk, stats),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData th, bool dk) => Container(
    padding: const EdgeInsets.fromLTRB(20, 20, 48, 20),
    decoration: BoxDecoration(
      color: dk
          ? Colors.white.withValues(alpha: 0.02)
          : Colors.black.withValues(alpha: 0.02),
      border: Border(
        bottom: BorderSide(color: dk ? Colors.white10 : Colors.black12),
      ),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: th.colorScheme.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: th.colorScheme.primary.withValues(alpha: 0.3),
                blurRadius: 10,
              ),
            ],
          ),
          child: Icon(
            Icons
                .view_timeline_rounded, // Changed from calendar_month_rounded to bucket-specific
            color: th.colorScheme.primary,
            size: 22,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'BUCKET TIMELINE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: th.colorScheme.primary,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Activity Calendar',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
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

  Widget _bucketInfo(ThemeData th, bool dk) {
    final progress = widget.bucket.metadata.progress;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            th.colorScheme.primary.withValues(alpha: 0.15),
            th.colorScheme.secondary.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: th.colorScheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.bucket.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: dk ? Colors.white : Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.flag_rounded,
                      size: 14,
                      color: widget.bucket.isOverdue
                          ? const Color(0xFFEF4444)
                          : (dk ? Colors.white54 : Colors.black54),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        widget.bucket.timeline.dueDate != null
                            ? 'Due: ${_formatDate(widget.bucket.timeline.dueDate!)} \u2022 ${_DF.daysLeft(widget.bucket.timeline.dueDate!)}'
                            : '${widget.bucket.checklist.length} Items \u2022 ${_formatDate(_startDate)} \u2013 ${_formatDate(_endDate)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: widget.bucket.isOverdue
                              ? const Color(0xFFEF4444)
                              : (dk ? Colors.white54 : Colors.black54),
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (widget.bucket.timeline.dueDate != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${widget.bucket.checklist.length} Items \u2022 Timeline: ${_formatDate(_startDate)} \u2013 ${_formatDate(_endDate)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: dk ? Colors.white38 : Colors.black38,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: AdvancedProgressIndicator(
                  progress: progress / 100.0,
                  size: 44,
                  strokeWidth: 4,
                  backgroundColor: dk ? Colors.white10 : Colors.black12,
                  foregroundColor: th.colorScheme.primary,
                  shape: ProgressShape.circular,
                  animated: true,
                  showGlow: false,
                  labelStyle: ProgressLabelStyle.none,
                ),
              ),
              Text(
                '${progress.toInt()}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: dk ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) => DateFormat('MMM d, yyyy').format(d);

  Widget _legend(ThemeData th, bool dk) {
    Widget item(String label, Color col, IconData ic) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: col.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(ic, size: 10, color: col),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: dk ? Colors.white70 : Colors.black87,
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          item('Start Date', const Color(0xFF06B6D4), Icons.play_arrow_rounded),
          item('Due Date', const Color(0xFFF43F5E), Icons.flag_rounded),
          item(
            'Completed',
            const Color(0xFF10B981),
            Icons.check_circle_rounded,
          ),
          item(
            'In Timeline',
            const Color(0xFF3B82F6),
            Icons.calendar_today_rounded,
          ),
          item('Missed/Overdue', const Color(0xFFEF4444), Icons.cancel_rounded),
          item('Verified', const Color(0xFF4CAF50), Icons.verified_rounded),
          item(
            'Unscheduled',
            const Color(0xFF64748B),
            Icons.pause_circle_outline_rounded,
          ),
        ],
      ),
    );
  }

  Widget _calendar(ThemeData th, bool dk) => Column(
    children: [
      _controls(th, dk),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dk
              ? Colors.white.withValues(alpha: 0.02)
              : Colors.black.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: dk ? Colors.white10 : Colors.black12),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: _Tok.dayShort
                  .map(
                    (d) => SizedBox(
                      width: 32,
                      child: Text(
                        d,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: d == 'S'
                              ? const Color(0xFFFF5252)
                              : th.colorScheme.primary.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, constraints) {
                // Calculate exact height needed for actual rows of dates
                final width = constraints.maxWidth;
                final cellWidth = (width - (6 * _Tok.gap)) / 7;
                final rows = _rowCount(_months[_pg]);
                final gridHeight = (rows * cellWidth) + ((rows - 1) * _Tok.gap);
                return SizedBox(
                  height: gridHeight,
                  child: PageView.builder(
                    controller: _pc,
                    onPageChanged: (i) => setState(() => _pg = i),
                    itemCount: _months.length,
                    itemBuilder: (ctx, i) {
                      final cells = _cells(_months[i]);
                      return GridView.builder(
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              mainAxisSpacing: _Tok.gap,
                              crossAxisSpacing: _Tok.gap,
                            ),
                        itemCount: cells.length,
                        itemBuilder: (ctx, idx) => _buildCell(cells[idx], dk),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _dots(th),
      const SizedBox(height: 20),
    ],
  );

  Widget _controls(ThemeData th, bool dk) {
    if (_months.isEmpty) return const SizedBox.shrink();
    final m = _months[_pg];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _btn(
            Icons.chevron_left_rounded,
            dk,
            _pg > 0
                ? () => _pc.previousPage(
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                  )
                : null,
          ),
          Text(
            DateFormat('MMMM yyyy').format(m),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: dk ? Colors.white : Colors.black87,
              letterSpacing: 0.5,
            ),
          ),
          _btn(
            Icons.chevron_right_rounded,
            dk,
            _pg < _months.length - 1
                ? () => _pc.nextPage(
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _btn(IconData ic, bool dk, VoidCallback? onT) => GestureDetector(
    onTap: () {
      if (onT != null) {
        HapticFeedback.lightImpact();
        onT();
      }
    },
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: dk
            ? Colors.white.withValues(alpha: onT == null ? 0.02 : 0.05)
            : Colors.black.withValues(alpha: onT == null ? 0.02 : 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dk ? Colors.white10 : Colors.black12),
      ),
      child: Icon(
        ic,
        color: onT == null
            ? (dk ? Colors.white24 : Colors.black26)
            : (dk ? Colors.white : Colors.black87),
        size: 20,
      ),
    ),
  );

  Widget _buildCell(_Cell c, bool dk) {
    if (!c.isCurMonth) {
      return Center(
        child: Text(
          '${c.date.day}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: dk ? Colors.white12 : Colors.black12,
          ),
        ),
      );
    }
    final st = c.status;
    final isRest =
        st == WeekDayStatus.restDay || st == WeekDayStatus.outOfRange;
    final colors = st.g;
    final op = c.isToday ? 1.0 : (c.canTap ? 0.85 : 0.5);
    final glow = c.isToday ? 0.4 : (st == WeekDayStatus.completed ? 0.2 : 0.0);

    return GestureDetector(
      onTap: () => _handleDayTap(c),
      child: Stack(
        alignment: Alignment.center,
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
                  color: c.isFeedbackVerified
                      ? Colors.green.withValues(alpha: 0.8)
                      : Colors.red.withValues(alpha: 0.8),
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
                      '${c.feedbackCount}', // Removed incorrect feedback count format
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
          if (c.isComplete)
            Positioned(
              top: 3,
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
          if ((c.isDueDate || c.isEndDate) && !c.isComplete)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFF43F5E),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 3,
                    ),
                  ],
                ),
                child: const Text(
                  'END',
                  style: TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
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
                  color: const Color(0xFF06B6D4),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 3,
                    ),
                  ],
                ),
                child: const Text(
                  'START',
                  style: TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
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

  Widget _dots(ThemeData th) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List.generate(_months.length, (i) {
      final act = i == _pg;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        width: act ? 18 : 6,
        height: 6,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          gradient: act
              ? LinearGradient(
                  colors: [th.colorScheme.primary, th.colorScheme.secondary],
                )
              : null,
          color: act ? null : th.colorScheme.primary.withValues(alpha: 0.2),
        ),
      );
    }),
  );

  Widget _statsSummary(ThemeData th, bool dk, Map<String, int> stats) {
    final list = [
      (
        stats['feedbackCount'] ?? 0,
        'Feedbacks',
        const Color(0xFF9C88FF),
        Icons.forum_rounded,
      ),
      (
        stats['completed'] ?? 0,
        'Done',
        const Color(0xFF00E676),
        Icons.check_circle_rounded,
      ),
      (
        stats['pending'] ?? 0,
        'Pending',
        const Color(0xFFFF9500),
        Icons.hourglass_empty_rounded,
      ),
      (
        stats['verified'] ?? 0,
        'AI Valid',
        const Color(0xFF3B82F6),
        Icons.verified_rounded,
      ),
      (
        stats['notVerified'] ?? 0,
        'Unverified',
        const Color(0xFFFF5252),
        Icons.gpp_maybe_rounded,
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
              (it) => Column(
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
                  Text(
                    '${it.$1}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: it.$3,
                      letterSpacing: -0.5,
                    ),
                  ),
                  Text(
                    it.$2,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: dk ? Colors.white54 : Colors.black54,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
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
          stops: [a.value - 0.4, a.value, a.value + 0.4],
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
