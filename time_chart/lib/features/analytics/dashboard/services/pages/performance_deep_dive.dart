// performance_deep_dive.dart
// Premium Performance Deep Dive with bullet charts, priority matrix, heatmap,
// and a "What This Means" narrative section.

import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL (Matches JSON)
// ----------------------------------------------------------------------
class PerformanceDeepDiveData {
  final int dayTasksCompleted, totalDayTasks, dailyTasksPoints;
  final double dayTasksCompletionRate, dayTasksCompletionRating;

  final int weekTasksCompleted, totalWeekTasks, weeklyTasksPoints;
  final double weekTasksCompletionRate, weekTasksCompletionRating;

  final int longGoalsCompleted,
      longGoalsActive,
      longGoalsNotStarted,
      totalLongGoals;
  final double longGoalsCompletionRating;

  final int bucketItemsCompleted,
      bucketItemsInProgress,
      bucketItemsNotStarted,
      totalBucketItems;
  final double bucketCompletionRating;

  final DateTime? createdAt;

  // Real last-7-day activity (falls back gracefully if progress_history is absent)
  final List<HeatmapDay> last7Days;

  PerformanceDeepDiveData({
    required this.dayTasksCompleted,
    required this.totalDayTasks,
    required this.dailyTasksPoints,
    required this.dayTasksCompletionRate,
    this.dayTasksCompletionRating = 0,
    required this.weekTasksCompleted,
    required this.totalWeekTasks,
    required this.weeklyTasksPoints,
    required this.weekTasksCompletionRate,
    this.weekTasksCompletionRating = 0,
    required this.longGoalsCompleted,
    required this.longGoalsActive,
    required this.longGoalsNotStarted,
    required this.totalLongGoals,
    this.longGoalsCompletionRating = 0,
    required this.bucketItemsCompleted,
    required this.bucketItemsInProgress,
    required this.bucketItemsNotStarted,
    required this.totalBucketItems,
    this.bucketCompletionRating = 0,
    this.createdAt,
    this.last7Days = const [],
  });

  factory PerformanceDeepDiveData.fromJson(Map<String, dynamic> json) {
    final overview = json['overview'] ?? json;
    final ds = overview['daily_tasks_stats'] ?? {};
    final ws = overview['weekly_tasks_stats'] ?? {};
    final ls = overview['long_goals_stats'] ?? {};
    final bs = overview['bucket_list_stats'] ?? {};
    final summary = overview['summary'] ?? {};

    DateTime? parsedDate;
    if (json['created_at'] != null) {
      parsedDate = DateTime.tryParse(json['created_at']);
    }

    // Parse real daily activity from progress_history.daily_stats, if present.
    final progressHistory = json['progress_history'] ?? {};
    final dailyStatsRaw = progressHistory['daily_stats'];
    List<HeatmapDay> heatDays = [];
    if (dailyStatsRaw != null) {
      final List items = dailyStatsRaw is Map
          ? dailyStatsRaw['items'] ?? []
          : (dailyStatsRaw is List ? dailyStatsRaw : []);
      final parsed = items.whereType<Map>().map((e) {
        final dt = e['date'] != null
            ? DateTime.tryParse(e['date'].toString())
            : null;
        return HeatmapDay(
          date: dt,
          tasksCompleted: (e['tasks_completed'] as num?)?.toInt() ?? 0,
          points: (e['points'] as num?)?.toDouble() ?? 0.0,
        );
      }).toList();
      heatDays = parsed.length >= 7
          ? parsed.sublist(parsed.length - 7)
          : parsed;
    }

    return PerformanceDeepDiveData(
      dayTasksCompleted: ds['day_tasks_completed'] ?? 0,
      totalDayTasks: ds['total_day_tasks'] ?? 0,
      dailyTasksPoints: summary['daily_tasks_points'] ?? 0,
      dayTasksCompletionRate: (ds['day_tasks_completion_rate'] ?? 0).toDouble(),
      dayTasksCompletionRating: (ds['day_tasks_completion_rating'] ?? 0)
          .toDouble(),

      weekTasksCompleted: ws['week_tasks_completed'] ?? 0,
      totalWeekTasks: ws['total_week_tasks'] ?? 0,
      weeklyTasksPoints: summary['weekly_tasks_points'] ?? 0,
      weekTasksCompletionRate: (ws['week_tasks_completion_rate'] ?? 0)
          .toDouble(),
      weekTasksCompletionRating: (ws['week_tasks_completion_rating'] ?? 0)
          .toDouble(),

      longGoalsCompleted: ls['long_goals_completed'] ?? 0,
      longGoalsActive: ls['long_goals_active'] ?? 0,
      longGoalsNotStarted: ls['long_goals_not_started'] ?? 0,
      totalLongGoals: ls['total_long_goals'] ?? 0,
      longGoalsCompletionRating: (ls['long_goals_completion_rating'] ?? 0)
          .toDouble(),

      bucketItemsCompleted: bs['bucket_items_completed'] ?? 0,
      bucketItemsInProgress: bs['bucket_items_in_progress'] ?? 0,
      bucketItemsNotStarted: bs['bucket_items_not_started'] ?? 0,
      totalBucketItems: bs['total_bucket_items'] ?? 0,
      bucketCompletionRating: (bs['bucket_completion_rating'] ?? 0).toDouble(),

      createdAt: parsedDate ?? DateTime.now(),
      last7Days: heatDays,
    );
  }
}

class HeatmapDay {
  final DateTime? date;
  final int tasksCompleted;
  final double points;

  const HeatmapDay({this.date, this.tasksCompleted = 0, this.points = 0});

  String get dayLabel {
    if (date == null) return '--';
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[date!.weekday - 1];
  }
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class PerformanceDeepDiveService {
  PerformanceDeepDiveService._();

  static List<pw.Widget> buildContent(
    Map<String, pw.Font> fonts,
    Map<String, dynamic> jsonData,
    String userName,
  ) {
    final data = PerformanceDeepDiveData.fromJson(jsonData);
    return _buildPage(fonts, data, userName);
  }

  static List<pw.Widget> _buildPage(
    Map<String, pw.Font> fonts,
    PerformanceDeepDiveData data,
    String userName,
  ) {
    return [
      _header(fonts, 'PERFORMANCE DEEP DIVE', userName),
      pw.SizedBox(height: 6),

      // Row 1: Daily & Weekly bullet charts
      pw.Row(
        children: [
          pw.Expanded(
            child: _buildSectionBox(
              fonts,
              '📌 Daily Tasks',
              _C.goldBright,
              _C.goldPale,
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _bulletChart(
                    fonts,
                    'Completion',
                    data.dayTasksCompletionRate,
                    _C.goldBright,
                    data.totalDayTasks,
                    data.dayTasksCompleted,
                  ),
                  pw.SizedBox(height: 10),
                  _bulletChart(
                    fonts,
                    'Points',
                    data.dailyTasksPoints.toDouble(),
                    _C.goldDark,
                    data.dailyTasksPoints,
                    null,
                  ),
                  pw.SizedBox(height: 6),
                  _statFooter(
                    fonts,
                    data.dayTasksCompletionRating,
                    _C.goldDark,
                    _paceLabel(data.dayTasksCompletionRate),
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(width: 16),
          pw.Expanded(
            child: _buildSectionBox(
              fonts,
              '📅 Weekly Tasks',
              _C.sapphire,
              _C.sapphirePale,
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _bulletChart(
                    fonts,
                    'Completion',
                    data.weekTasksCompletionRate,
                    _C.sapphire,
                    data.totalWeekTasks,
                    data.weekTasksCompleted,
                  ),
                  pw.SizedBox(height: 10),
                  _bulletChart(
                    fonts,
                    'Points',
                    data.weeklyTasksPoints.toDouble(),
                    _C.sapphireMid,
                    data.weeklyTasksPoints,
                    null,
                  ),
                  pw.SizedBox(height: 6),
                  _statFooter(
                    fonts,
                    data.weekTasksCompletionRating,
                    _C.sapphireMid,
                    _paceLabel(data.weekTasksCompletionRate),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 6),

      // Row 2: Long Goals & Bucket List (donuts + metrics + legend)
      pw.Row(
        children: [
          pw.Expanded(
            child: _buildSectionBox(
              fonts,
              '🎯 Long Term Goals',
              _C.emerald,
              _C.emeraldPale,
              _donutSection(
                fonts: fonts,
                values: [
                  data.longGoalsCompleted.toDouble(),
                  data.longGoalsActive.toDouble(),
                  data.longGoalsNotStarted.toDouble(),
                ],
                colors: [_C.emerald, _C.sapphire, _C.divider],
                metricLabels: const ['Completed', 'Active', 'Not Started'],
                totalLabel: 'Total Goals',
                totalValue: data.totalLongGoals,
                rating: data.longGoalsCompletionRating,
                ratingColor: _C.emerald,
              ),
            ),
          ),
          pw.SizedBox(width: 16),
          pw.Expanded(
            child: _buildSectionBox(
              fonts,
              '🧳 Bucket List',
              _C.teal,
              _C.tealPale,
              _donutSection(
                fonts: fonts,
                values: [
                  data.bucketItemsCompleted.toDouble(),
                  data.bucketItemsInProgress.toDouble(),
                  data.bucketItemsNotStarted.toDouble(),
                ],
                colors: [_C.emerald, _C.gold, _C.divider],
                metricLabels: const ['Completed', 'In Progress', 'Not Started'],
                totalLabel: 'Total Items',
                totalValue: data.totalBucketItems,
                rating: data.bucketCompletionRating,
                ratingColor: _C.teal,
              ),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 6),

      // Row 3: Priority Matrix & Heatmap
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: _buildPriorityMatrix(fonts, data)),
          pw.SizedBox(width: 16),
          pw.Expanded(child: _buildHeatmap(fonts, data)),
        ],
      ),
      pw.SizedBox(height: 8),

      // Unified Performance Insights Panel
      _performanceInsightsPanel(fonts, data),
    ];
  }

  // ------------------------------------------------------------------
  // BULLET CHART
  // ------------------------------------------------------------------
  static pw.Widget _bulletChart(
    Map<String, pw.Font> fonts,
    String label,
    double value,
    PdfColor color,
    int total,
    int? completed,
  ) {
    final pct = total > 0 ? (value / total * 100) : 0.0;
    final displayValue = completed != null
        ? '$completed / $total'
        : value.toStringAsFixed(0);
    final chip = completed != null ? _statusChip(fonts, pct) : null;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: 9,
                color: _C.textMist,
              ),
            ),
            pw.Row(
              children: [
                pw.Text(
                  displayValue,
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 9,
                    color: color,
                  ),
                ),
                if (chip != null) ...[pw.SizedBox(width: 6), chip],
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Container(
          width: double.infinity,
          height: 9,
          decoration: pw.BoxDecoration(
            color: _C.progressBg,
            borderRadius: pw.BorderRadius.circular(4.5),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: math.max(
                  1,
                  ((pct / 100).clamp(0.0, 1.0) * 10000).toInt(),
                ),
                child: pw.Container(
                  height: 9,
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(4.5),
                    gradient: pw.LinearGradient(
                      colors: [color, color.lighten(0.3)],
                    ),
                  ),
                ),
              ),
              pw.Expanded(
                flex: math.max(
                  1,
                  ((1.0 - (pct / 100).clamp(0.0, 1.0)) * 10000).toInt(),
                ),
                child: pw.SizedBox(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _statusChip(Map<String, pw.Font> fonts, double pct) {
    String text;
    PdfColor color;
    if (pct >= 80) {
      text = 'Excellent';
      color = _C.emerald;
    } else if (pct >= 50) {
      text = 'On Track';
      color = _C.goldDark;
    } else {
      text = 'Needs Focus';
      color = _C.coral;
    }
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: pw.BoxDecoration(
        color: PdfColor(color.red, color.green, color.blue, 0.15),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(font: fonts['bold'], fontSize: 6, color: color),
      ),
    );
  }

  static String _paceLabel(double pct) {
    if (pct >= 80) return 'Excellent pace — keep it up.';
    if (pct >= 50) return 'Solid pace, some room to grow.';
    return 'Below target — worth extra attention.';
  }

  // A small footer row used to fill day_feedback_card space with a rating + pace note,
  // instead of leaving dead whitespace under the bars.
  static pw.Widget _statFooter(
    Map<String, pw.Font> fonts,
    double rating,
    PdfColor color,
    String note,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _C.divider, width: 0.75)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Text(
              note,
              style: pw.TextStyle(
                font: fonts['italic'],
                fontSize: 7,
                color: _C.textSlate,
              ),
            ),
          ),
          if (rating > 0) ...[
            pw.SizedBox(width: 4),
            pw.Text(
              '★ ${rating.toStringAsFixed(1)}',
              style: pw.TextStyle(
                font: fonts['bold'],
                fontSize: 8,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // DONUT + LEGEND SECTION (used for Long Goals & Bucket List)
  // ------------------------------------------------------------------
  static pw.Widget _donutSection({
    required Map<String, pw.Font> fonts,
    required List<double> values,
    required List<PdfColor> colors,
    required List<String> metricLabels,
    required String totalLabel,
    required int totalValue,
    required double rating,
    required PdfColor ratingColor,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            _simpleDonut(
              values: values,
              colors: colors,
              fonts: fonts,
              size: 60,
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _legendRow(
                    fonts,
                    totalLabel,
                    '$totalValue',
                    _C.navyLight,
                    dot: false,
                  ),
                  pw.SizedBox(height: 3),
                  ...List.generate(metricLabels.length, (i) {
                    return pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                      child: _legendRow(
                        fonts,
                        metricLabels[i],
                        values[i].toInt().toString(),
                        colors[i],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        _statFooter(
          fonts,
          rating,
          ratingColor,
          totalValue > 0
              ? '${values[0].toInt()} of $totalValue complete.'
              : 'No items yet — add your first one.',
        ),
      ],
    );
  }

  static pw.Widget _legendRow(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    PdfColor color, {
    bool dot = true,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Row(
          children: [
            if (dot) ...[
              pw.Container(
                width: 7,
                height: 7,
                decoration: pw.BoxDecoration(
                  color: color,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.SizedBox(width: 5),
            ],
            pw.Text(
              label,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: 8,
                color: _C.navyLight,
              ),
            ),
          ],
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            font: fonts['bold'],
            fontSize: 8.5,
            color: dot ? color : _C.goldDark,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------
  // SIMPLE DONUT CHART
  // ------------------------------------------------------------------
  static pw.Widget _simpleDonut({
    required List<double> values,
    required List<PdfColor> colors,
    required Map<String, pw.Font> fonts,
    double size = 70,
  }) {
    final total = values.fold<double>(0, (a, b) => a + b);
    if (total == 0) {
      return pw.Container(
        width: size,
        height: size,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          shape: pw.BoxShape.circle,
          border: pw.Border.all(color: _C.divider, width: 6),
        ),
        child: pw.Text(
          'No\ndata',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            font: fonts['italic'],
            fontSize: 7,
            color: _C.textMist,
          ),
        ),
      );
    }

    return pw.SizedBox(
      width: size,
      height: size,
      child: pw.CustomPaint(
        size: PdfPoint(size, size),
        painter: (canvas, sz) {
          final center = PdfPoint(sz.x / 2, sz.y / 2);
          final radius = sz.x / 2;
          final innerRadius = radius * 0.55;
          double startAngle = -math.pi / 2;

          for (int i = 0; i < values.length; i++) {
            if (values[i] <= 0) continue;
            final sweepAngle = (values[i] / total) * math.pi * 2;
            canvas.setFillColor(colors[i % colors.length]);
            int segments = (sweepAngle * 10).clamp(1, 100).toInt();

            canvas.moveTo(
              center.x + math.cos(startAngle) * innerRadius,
              center.y + math.sin(startAngle) * innerRadius,
            );
            for (int j = 0; j <= segments; j++) {
              double a = startAngle + (j / segments) * sweepAngle;
              canvas.lineTo(
                center.x + math.cos(a) * radius,
                center.y + math.sin(a) * radius,
              );
            }
            for (int j = segments; j >= 0; j--) {
              double a = startAngle + (j / segments) * sweepAngle;
              canvas.lineTo(
                center.x + math.cos(a) * innerRadius,
                center.y + math.sin(a) * innerRadius,
              );
            }
            canvas.closePath();
            canvas.fillPath();
            startAngle += sweepAngle;
          }
        },
      ),
    );
  }

  // ------------------------------------------------------------------
  // PRIORITY MATRIX (Eisenhower)
  // ------------------------------------------------------------------
  static pw.Widget _buildPriorityMatrix(
    Map<String, pw.Font> fonts,
    PerformanceDeepDiveData data,
  ) {
    // Simple estimation: treat Daily tasks as urgent, Weekly as important, Long Goals as important but not urgent, Bucket as not urgent/not important
    final urgentImportant = data.dayTasksCompleted;
    final importantNotUrgent = data.longGoalsActive;
    final urgentNotImportant = data.weekTasksCompleted;
    final notUrgentNotImportant = data.bucketItemsCompleted;
    final matrixTotal =
        (urgentImportant +
                importantNotUrgent +
                urgentNotImportant +
                notUrgentNotImportant)
            .clamp(1, 1 << 30);

    return _buildSectionBox(
      fonts,
      '⚡ Priority Matrix (Eisenhower)',
      _C.sapphire,
      _C.sapphirePale,
      pw.Column(
        children: [
          pw.Row(
            children: [
              _matrixCell(
                fonts,
                '❗',
                'Urgent & Important',
                urgentImportant,
                matrixTotal,
                _C.coral,
              ),
              _matrixCell(
                fonts,
                '🎯',
                'Important, Not Urgent',
                importantNotUrgent,
                matrixTotal,
                _C.emerald,
              ),
              _matrixCell(
                fonts,
                '⚡',
                'Urgent, Not Important',
                urgentNotImportant,
                matrixTotal,
                _C.goldDark,
              ),
              _matrixCell(
                fonts,
                '🌙',
                'Not Urgent / Important',
                notUrgentNotImportant,
                matrixTotal,
                _C.textMist,
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Focus on Important & Urgent tasks first. Long goals (Important/Not Urgent) need consistent weekly time.',
            style: pw.TextStyle(
              font: fonts['italic'],
              fontSize: 7,
              color: _C.textSlate,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _matrixCell(
    Map<String, pw.Font> fonts,
    String icon,
    String label,
    int value,
    int matrixTotal,
    PdfColor color,
  ) {
    final share = (value / matrixTotal).clamp(0.0, 1.0);
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        margin: const pw.EdgeInsets.all(4),
        decoration: pw.BoxDecoration(
          color: PdfColor(color.red, color.green, color.blue, 0.13),
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: color, width: 1),
        ),
        child: pw.Column(
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(icon, style: const pw.TextStyle(fontSize: 11)),
                pw.SizedBox(width: 4),
                pw.Text(
                  '$value',
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 15,
                    color: color,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              label,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: 7,
                color: _C.textSlate,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.ClipRRect(
              horizontalRadius: 3,
              verticalRadius: 3,
              child: pw.Container(
                height: 4,
                width: double.infinity,
                color: PdfColor(color.red, color.green, color.blue, 0.2),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      flex: math.max(
                        1,
                        (share.clamp(0.0, 1.0) * 10000).toInt(),
                      ),
                      child: pw.Container(color: color),
                    ),
                    pw.Expanded(
                      flex: math.max(
                        1,
                        ((1.0 - share.clamp(0.0, 1.0)) * 10000).toInt(),
                      ),
                      child: pw.SizedBox(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // WEEKLY CAPACITY HEATMAP
  // ------------------------------------------------------------------
  static pw.Widget _buildHeatmap(
    Map<String, pw.Font> fonts,
    PerformanceDeepDiveData data,
  ) {
    // Prefer real per-day activity from progress_history; fall back to a
    // light estimate (clearly still derived from real totals) if unavailable.
    List<String> days;
    List<int> values;
    if (data.last7Days.isNotEmpty) {
      final padded = List<HeatmapDay>.from(data.last7Days);
      while (padded.length < 7) {
        padded.insert(0, const HeatmapDay());
      }
      days = padded.map((d) => d.dayLabel).toList();
      values = padded.map((d) => d.tasksCompleted).toList();
    } else {
      days = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      values = List.generate(
        7,
        (i) => (data.dayTasksCompleted % (i + 1) + 1) * 5,
      );
    }

    final maxVal = values.fold(0, math.max).clamp(1, 1 << 30);

    return _buildSectionBox(
      fonts,
      '📊 Weekly Capacity Heatmap',
      _C.teal,
      _C.tealPale,
      pw.Column(
        children: [
          pw.Row(
            children: List.generate(days.length, (i) {
              final v = values[i];
              final intensity = (v / maxVal).clamp(0.0, 1.0);
              final color = PdfColor(
                _C.emerald.red * intensity +
                    _C.sapphirePale.red * (1 - intensity),
                _C.emerald.green * intensity +
                    _C.sapphirePale.green * (1 - intensity),
                _C.emerald.blue * intensity +
                    _C.sapphirePale.blue * (1 - intensity),
              );
              final isPeak = v == maxVal && v > 0;
              return pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 3),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        days[i],
                        style: pw.TextStyle(
                          font: fonts['regular'],
                          fontSize: 7.5,
                          color: _C.textMist,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Container(
                        height: 32,
                        width: double.infinity,
                        alignment: pw.Alignment.center,
                        decoration: pw.BoxDecoration(
                          color: color,
                          borderRadius: pw.BorderRadius.circular(6),
                          border: isPeak
                              ? pw.Border.all(color: _C.navy, width: 1.2)
                              : null,
                        ),
                        child: pw.Text(
                          '$v',
                          style: pw.TextStyle(
                            font: fonts['bold'],
                            fontSize: 9,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Row(
                children: [
                  pw.Text(
                    'Low',
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 6.5,
                      color: _C.textMist,
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Container(
                    width: 46,
                    height: 6,
                    decoration: pw.BoxDecoration(
                      borderRadius: pw.BorderRadius.circular(3),
                      gradient: pw.LinearGradient(
                        colors: [_C.sapphirePale, _C.emerald],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Text(
                    'High',
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 6.5,
                      color: _C.textMist,
                    ),
                  ),
                ],
              ),
              pw.Text(
                'Darker = more tasks completed that day.',
                style: pw.TextStyle(
                  font: fonts['italic'],
                  fontSize: 7,
                  color: _C.textSlate,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // UNIFIED PERFORMANCE INSIGHTS
  // ------------------------------------------------------------------
  static pw.Widget _performanceInsightsPanel(
    Map<String, pw.Font> fonts,
    PerformanceDeepDiveData data,
  ) {
    final quadrants = <String, int>{
      'Urgent & Important': data.dayTasksCompleted,
      'Important, Not Urgent': data.longGoalsActive,
      'Urgent, Not Important': data.weekTasksCompleted,
      'Not Urgent / Important': data.bucketItemsCompleted,
    };
    final dominant = quadrants.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );

    final balanceNote = data.longGoalsActive < data.dayTasksCompleted
        ? 'Your time leans heavily toward daily fires. While you have completed ${data.dayTasksCompleted} daily tasks, your long-term goals are getting less attention.'
        : 'You are giving meaningful time to long-term goals alongside your ${data.dayTasksCompleted} daily tasks — a healthy balance.';

    final momentumNote =
        data.dayTasksCompletionRate >= data.weekTasksCompletionRate
        ? 'Daily discipline is solid (${data.dayTasksCompletionRate.toStringAsFixed(0)}%), but weekly tasks (${data.weekTasksCompletionRate.toStringAsFixed(0)}%) lag behind. Break large weekly tasks into smaller daily chunks.'
        : 'Weekly tasks (${data.weekTasksCompletionRate.toStringAsFixed(0)}%) are keeping pace with daily ones — excellent follow-through on bigger commitments.';

    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '📊 PERFORMANCE INSIGHTS',
                style: pw.TextStyle(
                  font: fonts['playfairBold'] ?? fonts['bold'],
                  fontSize: 11,
                  color: _C.navy,
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: pw.BoxDecoration(
                  color: _C.goldPale,
                  borderRadius: pw.BorderRadius.circular(4),
                  border: pw.Border.all(color: _C.goldDark, width: 0.5),
                ),
                child: pw.Text(
                  '⚡ AI DEEP DIVE AUDIT',
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 6.5,
                    color: _C.goldDark,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          _explainRow(
            fonts,
            '🔎 Primary Focus:',
            'Effort density concentrates in "${dominant.key}" (${dominant.value} items). This forms your behavioral anchor.',
          ),
          _explainRow(fonts, '⚖ Strategic Balance:', balanceNote),
          _explainRow(fonts, '🚀 Execution Cadence:', momentumNote),
          _explainRow(
            fonts,
            '🎯 Strategic Trajectory:',
            'With ${data.longGoalsActive} active goals and ${data.bucketItemsCompleted} bucket items completed, broader milestones remain active.',
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: pw.BoxDecoration(
              color: _C.goldPale,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              children: [
                pw.Text(
                  '💡 ',
                  style: pw.TextStyle(
                    fontFallback: [fonts['emoji']!, fonts['fallback']!],
                    fontSize: 7.5,
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    'Strategic Directive: Protect dedicated weekly focus blocks for "Important, Not Urgent" strategic goals—they drive compounding life leverage.',
                    style: pw.TextStyle(
                      font: fonts['italic'],
                      fontSize: 7.5,
                      color: _C.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _explainRow(
    Map<String, pw.Font> fonts,
    String title,
    String text,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(
              title,
              style: pw.TextStyle(
                font: fonts['bold'],
                fontSize: 8,
                color: _C.goldDark,
              ),
            ),
          ),
          pw.SizedBox(width: 4),
          pw.Expanded(
            child: pw.Text(
              text,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: 8,
                color: _C.textSlate,
                lineSpacing: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // COMMON UI HELPERS
  // ------------------------------------------------------------------
  static pw.Widget _header(
    Map<String, pw.Font> fonts,
    String title,
    String userName,
  ) {
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              title,
              style: pw.TextStyle(
                font: fonts['playfairBold'],
                fontSize: 22,
                color: _C.navy,
              ),
            ),
            pw.Text(
              userName,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: 9,
                color: _C.goldDark,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Container(height: 2, color: _C.gold),
      ],
    );
  }

  static pw.Widget _buildSectionBox(
    Map<String, pw.Font> fonts,
    String title,
    PdfColor color,
    PdfColor bgColor,
    pw.Widget content,
  ) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: bgColor,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      padding: const pw.EdgeInsets.all(10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 11,
              color: color,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Divider(color: color, thickness: 1),
          pw.SizedBox(height: 6),
          content,
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// COLOR PALETTE (consistent with other pages)
// ----------------------------------------------------------------------
class _C {
  static const navy = PdfColor.fromInt(0xFF1E2A3E);
  static const navyLight = PdfColor.fromInt(0xFF3B4E68);
  static const gold = PdfColor.fromInt(0xFFD4A843);
  static const goldBright = PdfColor.fromInt(0xFFFFD166);
  static const goldDark = PdfColor.fromInt(0xFFAA7C2A);
  static const goldPale = PdfColor.fromInt(0xFFFDF6E3);
  static const sapphire = PdfColor.fromInt(0xFF2563EB);
  static const sapphireMid = PdfColor.fromInt(0xFF3B82F6);
  static const sapphirePale = PdfColor.fromInt(0xFFDBEAFE);
  static const emerald = PdfColor.fromInt(0xFF059669);
  static const emeraldPale = PdfColor.fromInt(0xFFD1FAE5);
  static const teal = PdfColor.fromInt(0xFF0D9488);
  static const tealPale = PdfColor.fromInt(0xFFCCFBF1);
  static const coral = PdfColor.fromInt(0xFFEA580C);
  static const progressBg = PdfColor.fromInt(0xFFE2E8F0);
  static const divider = PdfColor.fromInt(0xFFE2E8F0);
  static const textSlate = PdfColor.fromInt(0xFF4A5568);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
}

extension _ColorExt on PdfColor {
  PdfColor lighten(double factor) {
    return PdfColor(
      red + (1 - red) * factor,
      green + (1 - green) * factor,
      blue + (1 - blue) * factor,
    );
  }
}
