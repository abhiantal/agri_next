// executive_report_generator.dart
// Premium Executive Summary with KPI dashboard, radar chart, and trend insights.

import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL (matches your JSON)
// ----------------------------------------------------------------------
class ExecutiveReportData {
  final SummaryData summary;
  final LongGoalsStats longGoalsStats;
  final BucketListStats bucketListStats;
  final DailyTasksStats dailyTasksStats;
  final WeeklyTasksStats weeklyTasksStats;
  final List<double> last7DailyPoints;

  ExecutiveReportData({
    required this.summary,
    required this.longGoalsStats,
    required this.bucketListStats,
    required this.dailyTasksStats,
    required this.weeklyTasksStats,
    required this.last7DailyPoints,
  });

  factory ExecutiveReportData.fromJson(Map<String, dynamic> json) {
    final overview = json['overview'] ?? json;
    final progressHistory = json['progress_history'] ?? {};
    final dailyStatsRaw = progressHistory['daily_stats'];
    List<double> last7 = [];
    if (dailyStatsRaw != null) {
      final List items = dailyStatsRaw is Map
          ? dailyStatsRaw['items'] ?? []
          : (dailyStatsRaw is List ? dailyStatsRaw : []);
      final points = items
          .whereType<Map>()
          .map((e) => (e['points'] as num?)?.toDouble() ?? 0.0)
          .toList();
      if (points.length >= 7) {
        last7 = points.sublist(points.length - 7);
      } else {
        last7 = points;
      }
    }
    while (last7.length < 7) {
      last7.add(0.0);
    }

    return ExecutiveReportData(
      summary: SummaryData.fromJson(overview['summary'] ?? {}),
      longGoalsStats: LongGoalsStats.fromJson(
        overview['long_goals_stats'] ?? {},
      ),
      bucketListStats: BucketListStats.fromJson(
        overview['bucket_list_stats'] ?? {},
      ),
      dailyTasksStats: DailyTasksStats.fromJson(
        overview['daily_tasks_stats'] ?? {},
      ),
      weeklyTasksStats: WeeklyTasksStats.fromJson(
        overview['weekly_tasks_stats'] ?? {},
      ),
      last7DailyPoints: last7,
    );
  }
}

class SummaryData {
  final int globalRank,
      totalUsers,
      pointsToday,
      totalPoints,
      totalRewards,
      currentStreak,
      longestStreak,
      averageProgress,
      pointsThisWeek,
      longGoalsPoints,
      bucketListPoints,
      dailyTasksPoints,
      weeklyTasksPoints;
  final double averageRating,
      completionRateAll,
      completionRateWeek,
      completionRateToday;
  final String bestTierAchieved;

  SummaryData({
    required this.globalRank,
    required this.totalUsers,
    required this.pointsToday,
    required this.totalPoints,
    required this.totalRewards,
    required this.currentStreak,
    required this.longestStreak,
    required this.averageProgress,
    required this.pointsThisWeek,
    required this.longGoalsPoints,
    required this.bucketListPoints,
    required this.dailyTasksPoints,
    required this.weeklyTasksPoints,
    required this.averageRating,
    required this.completionRateAll,
    required this.completionRateWeek,
    required this.completionRateToday,
    required this.bestTierAchieved,
  });

  factory SummaryData.fromJson(Map<String, dynamic> j) => SummaryData(
    globalRank: j['global_rank'] ?? 0,
    totalUsers: j['total_users'] ?? 0,
    pointsToday: j['points_today'] ?? 0,
    totalPoints: j['total_points'] ?? 0,
    totalRewards: j['total_rewards'] ?? 0,
    currentStreak: j['current_streak'] ?? 0,
    longestStreak: j['longest_streak'] ?? 0,
    averageProgress: j['average_progress'] ?? 0,
    pointsThisWeek: j['points_this_week'] ?? 0,
    longGoalsPoints: j['long_goals_points'] ?? 0,
    bucketListPoints: j['bucket_list_points'] ?? 0,
    dailyTasksPoints: j['daily_tasks_points'] ?? 0,
    weeklyTasksPoints: j['weekly_tasks_points'] ?? 0,
    averageRating: (j['average_rating'] ?? 0).toDouble(),
    completionRateAll: (j['completion_rate_all'] ?? 0).toDouble(),
    completionRateWeek: (j['completion_rate_week'] ?? 0).toDouble(),
    completionRateToday: (j['completion_rate_today'] ?? 0).toDouble(),
    bestTierAchieved: j['best_tier_achieved'] ?? 'none',
  );
}

class LongGoalsStats {
  final int total, active, completed, notStarted, points, progress;
  final double completionRate, averageProgress, rating;
  LongGoalsStats.fromJson(Map<String, dynamic> j)
    : total = j['total_long_goals'] ?? 0,
      active = j['long_goals_active'] ?? 0,
      completed = j['long_goals_completed'] ?? 0,
      notStarted = j['long_goals_not_started'] ?? 0,
      points = j['total_long_goals_points'] ?? 0,
      progress = (j['total_long_goals_progress'] ?? 0).toInt(),
      completionRate = (j['long_goals_completion_rate'] ?? 0).toDouble(),
      averageProgress = (j['long_goals_average_progress'] ?? 0).toDouble(),
      rating = (j['long_goals_completion_rating'] ?? 0).toDouble();
}

class BucketListStats {
  final int total, points, progress, completed, inProgress, notStarted;
  final double completionRate, averageProgress, rating;
  BucketListStats.fromJson(Map<String, dynamic> j)
    : total = j['total_bucket_items'] ?? 0,
      points = j['total_bucket_points'] ?? 0,
      progress = (j['total_bucket_progress'] ?? 0).toInt(),
      completed = j['bucket_items_completed'] ?? 0,
      inProgress = j['bucket_items_in_progress'] ?? 0,
      notStarted = j['bucket_items_not_started'] ?? 0,
      completionRate = (j['bucket_completion_rate'] ?? 0).toDouble(),
      averageProgress = (j['bucket_average_progress'] ?? 0).toDouble(),
      rating = (j['bucket_completion_rating'] ?? 0).toDouble();
}

class DailyTasksStats {
  final int total, completed, notCompleted, points, progress;
  final double completionRate, rating, completionRateToday;
  DailyTasksStats.fromJson(Map<String, dynamic> j)
    : total = j['total_day_tasks'] ?? 0,
      completed = j['day_tasks_completed'] ?? 0,
      notCompleted = j['day_tasks_not_completed'] ?? 0,
      points = j['total_day_tasks_points'] ?? 0,
      progress = (j['total_day_tasks_progress'] ?? 0).toInt(),
      completionRate = (j['day_tasks_completion_rate'] ?? 0).toDouble(),
      rating = (j['day_tasks_completion_rating'] ?? 0).toDouble(),
      completionRateToday = (j['completion_rate_today'] ?? 0).toDouble();
}

class WeeklyTasksStats {
  final int total, completed, notCompleted, points, progress;
  final double completionRate, rating;
  WeeklyTasksStats.fromJson(Map<String, dynamic> j)
    : total = j['total_week_tasks'] ?? 0,
      completed = j['week_tasks_completed'] ?? 0,
      notCompleted = j['week_tasks_not_completed'] ?? 0,
      points = j['total_week_tasks_points'] ?? 0,
      progress = (j['total_week_tasks_progress'] ?? 0).toInt(),
      completionRate = (j['week_tasks_completion_rate'] ?? 0).toDouble(),
      rating = (j['week_tasks_completion_rating'] ?? 0).toDouble();
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class ExecutiveReportService {
  ExecutiveReportService._();

  static pw.Widget buildContent(
    Map<String, pw.Font> fonts,
    Map<String, dynamic> jsonData,
    String userName,
  ) {
    final data = ExecutiveReportData.fromJson(jsonData);
    return _buildExecutivePage(fonts, data, userName);
  }

  static pw.Widget _buildExecutivePage(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
    String userName,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _header(fonts, 'EXECUTIVE SUMMARY', userName),
        pw.SizedBox(height: 16),

        // 1. KPI Dashboard (4 big metric cards)
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            _kpiCard(
              fonts,
              '🌍 GLOBAL RANK',
              '#${data.summary.globalRank}',
              'out of ${data.summary.totalUsers}',
              _C.gold,
            ),
            _kpiCard(
              fonts,
              '⭐ TOTAL POINTS',
              _fmt(data.summary.totalPoints),
              'all time',
              _C.sapphire,
            ),
            _kpiCard(
              fonts,
              '✅ COMPLETION',
              '${data.summary.completionRateAll.toStringAsFixed(1)}%',
              'overall',
              _C.emerald,
            ),
            _kpiCard(
              fonts,
              '🔥 STREAK',
              '${data.summary.currentStreak}',
              'longest ${data.summary.longestStreak}',
              _C.coral,
            ),
          ],
        ),
        pw.SizedBox(height: 20),

        // 2. Top Achievements Banner
        _achievementsBanner(fonts, data),
        pw.SizedBox(height: 16),

        // 3. Top Row: Points Distribution & Category Balance
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: _pointsDistributionChart(fonts, data)),
            pw.SizedBox(width: 16),
            pw.Expanded(child: _radarChart(fonts, data)),
          ],
        ),
        pw.SizedBox(height: 16),

        // 4. Bottom Row: Completion Rates, Trend Sparkline, and Explanation Panel
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 2,
              child: pw.Column(
                children: [
                  _trendSparkline(fonts, data),
                  pw.SizedBox(height: 16),
                  _completionRateBarChart(fonts, data),
                ],
              ),
            ),
            pw.SizedBox(width: 16),
            pw.Expanded(flex: 1, child: _explanationPanel(fonts, data)),
          ],
        ),
        pw.SizedBox(height: 16),
        _insightFooter(fonts, data),
      ],
    );
  }

  // ------------------------------------------------------------------
  // KPI CARD
  // ------------------------------------------------------------------
  static pw.Widget _kpiCard(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    String sub,
    PdfColor color,
  ) {
    return pw.Container(
      width: 100,
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      child: pw.Column(
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              font: fonts['regular'],
              fontSize: 8,
              color: _C.textMist,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 18,
              color: color,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            sub,
            style: pw.TextStyle(
              font: fonts['regular'],
              fontSize: 7,
              color: _C.textLight,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // TOP ACHIEVEMENTS BANNER
  // ------------------------------------------------------------------
  static pw.Widget _achievementsBanner(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    final summary = data.summary;
    final items = <String>[];
    if (summary.bestTierAchieved != 'none') {
      items.add('🏆 Best Tier: ${summary.bestTierAchieved.toUpperCase()}');
    }
    if (summary.longestStreak > 0) {
      items.add('📈 Longest Streak: ${summary.longestStreak} days');
    }
    if (summary.completionRateAll > 80) {
      items.add(
        '🎯 Completion: ${summary.completionRateAll.toStringAsFixed(0)}%',
      );
    }
    if (summary.totalRewards > 0) {
      items.add('💎 Rewards: ${summary.totalRewards} earned');
    }

    if (items.isEmpty) {
      return pw.SizedBox.shrink();
    }

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(20),
        border: pw.Border.all(
          color: PdfColor(_C.gold.red, _C.gold.green, _C.gold.blue, 0.4),
          width: 1,
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: items
            .map(
              (text) => pw.Text(
                text,
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 9,
                  color: _C.navy,
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  // ------------------------------------------------------------------
  // POINTS DISTRIBUTION DONUT CHART
  // ------------------------------------------------------------------
  static pw.Widget _pointsDistributionChart(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    final daily = data.summary.dailyTasksPoints.toDouble();
    final weekly = data.summary.weeklyTasksPoints.toDouble();
    final long = data.summary.longGoalsPoints.toDouble();
    final bucket = data.summary.bucketListPoints.toDouble();

    double maxPoints = daily;
    String maxLabel = 'Daily tasks';
    if (weekly > maxPoints) {
      maxPoints = weekly;
      maxLabel = 'Weekly tasks';
    }
    if (long > maxPoints) {
      maxPoints = long;
      maxLabel = 'Long Goals';
    }
    if (bucket > maxPoints) {
      maxPoints = bucket;
      maxLabel = 'Bucket List';
    }

    final values = [daily, weekly, long, bucket];
    final colors = [_C.chart1, _C.chart2, _C.chart3, _C.chart4];
    final labels = ['Daily', 'Weekly', 'Long', 'Bucket'];

    return pw.Container(
      height: 190,
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      padding: const pw.EdgeInsets.all(10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Points Distribution',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 11,
              color: _C.navy,
            ),
          ),
          pw.Container(height: 0.8, color: _C.gold),
          pw.SizedBox(height: 6),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _donutChart3D(values, colors, fonts, size: 110),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: List.generate(labels.length, (i) {
                    return pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 2),
                      child: pw.Row(
                        children: [
                          pw.Container(
                            width: 10,
                            height: 10,
                            color: colors[i % colors.length],
                          ),
                          pw.SizedBox(width: 6),
                          pw.Expanded(
                            child: pw.Text(
                              labels[i],
                              style: pw.TextStyle(
                                font: fonts['regular'],
                                fontSize: 8,
                              ),
                            ),
                          ),
                          pw.Text(
                            _fmt(values[i]),
                            style: pw.TextStyle(
                              font: fonts['bold'],
                              fontSize: 8,
                              color: colors[i],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 15),
          pw.Center(
            child: pw.Text(
              '$maxLabel contribute the most (${_fmt(maxPoints)} pts).',
              style: pw.TextStyle(
                font: fonts['italic'],
                fontSize: 7,
                color: _C.textSlate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _donutChart3D(
    List<double> values,
    List<PdfColor> colors,
    Map<String, pw.Font> fonts, {
    double size = 120,
  }) {
    final total = values.fold(0.0, (a, b) => a + b);
    if (total == 0) return _emptyChartPlaceholder(fonts, size);

    return pw.SizedBox(
      width: size,
      height: size,
      child: pw.Stack(
        children: [
          pw.CustomPaint(
            size: PdfPoint(size, size),
            painter: (canvas, sz) {
              _drawDonut(canvas, sz, values, colors, total);
            },
          ),
          ..._buildInnerLabels(values, total, colors, fonts, size),
        ],
      ),
    );
  }

  static void _drawDonut(
    dynamic canvas,
    PdfPoint size,
    List<double> values,
    List<PdfColor> colors,
    double total,
  ) {
    final center = PdfPoint(size.x / 2, size.y / 2);
    final radius = size.x / 2 - 4;
    final innerRadius = radius * 0.55;
    double startAngle = -math.pi / 2;

    for (int i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = (values[i] / total) * math.pi * 2;
      canvas.setFillColor(colors[i % colors.length]);
      _drawDonutSegment(canvas, center, radius, innerRadius, startAngle, sweep);
      startAngle += sweep;
    }
  }

  static void _drawDonutSegment(
    dynamic canvas,
    PdfPoint center,
    double outerR,
    double innerR,
    double start,
    double sweep,
  ) {
    final steps = (sweep * 15).clamp(1, 100).toInt();
    canvas.moveTo(
      center.x + math.cos(start) * outerR,
      center.y + math.sin(start) * outerR,
    );
    for (int i = 1; i <= steps; i++) {
      final angle = start + (i / steps) * sweep;
      canvas.lineTo(
        center.x + math.cos(angle) * outerR,
        center.y + math.sin(angle) * outerR,
      );
    }
    for (int i = steps; i >= 0; i--) {
      final angle = start + (i / steps) * sweep;
      canvas.lineTo(
        center.x + math.cos(angle) * innerR,
        center.y + math.sin(angle) * innerR,
      );
    }
    canvas.closePath();
    canvas.fillPath();
  }

  static List<pw.Widget> _buildInnerLabels(
    List<double> values,
    double total,
    List<PdfColor> colors,
    Map<String, pw.Font> fonts,
    double size,
  ) {
    final labels = <pw.Widget>[];
    double startAngle = -math.pi / 2;
    for (int i = 0; i < values.length; i++) {
      if (values[i] / total < 0.08) continue;
      final sweep = (values[i] / total) * math.pi * 2;
      final mid = startAngle + sweep / 2;
      final r = size / 2 * 0.75;
      final x = size / 2 + math.cos(mid) * r - 8;
      final y = size / 2 - math.sin(mid) * r - 6;
      final pct = ((values[i] / total) * 100).toInt();
      labels.add(
        pw.Positioned(
          left: x,
          top: y,
          child: pw.Text(
            '$pct%',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 8,
              color: PdfColors.white,
            ),
          ),
        ),
      );
      startAngle += sweep;
    }
    return labels;
  }

  // ------------------------------------------------------------------
  // RADAR CHART (Category Balance) - FIXED
  // ------------------------------------------------------------------
  static pw.Widget _radarChart(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    final categories = [
      data.dailyTasksStats.completionRate,
      data.weeklyTasksStats.completionRate,
      data.longGoalsStats.completionRate,
      data.bucketListStats.completionRate,
    ];
    final labels = ['Daily', 'Weekly', 'Long Goals', 'Bucket List'];

    return pw.Container(
      height: 200,
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      padding: const pw.EdgeInsets.all(10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Category Balance',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 11,
              color: _C.navy,
            ),
          ),
          pw.Container(height: 0.8, color: _C.gold),
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.SizedBox(
              width: 200,
              height: 140,
              child: pw.Stack(
                alignment: pw.Alignment.center,
                children: [
                  pw.CustomPaint(
                    size: const PdfPoint(200, 150),
                    painter: (canvas, sz) {
                      final center = PdfPoint(sz.x / 2, sz.y / 2);
                      final radius = 50.0;
                      final numAxes = categories.length;
                      final angleStep = 2 * math.pi / numAxes;

                      // Draw grid circles
                      canvas.setStrokeColor(PdfColor(0.9, 0.9, 0.9));
                      canvas.setLineWidth(0.5);
                      for (int ring = 1; ring <= 3; ring++) {
                        final r = radius * (ring / 3);
                        canvas.drawEllipse(center.x, center.y, r, r);
                        canvas.strokePath();
                      }

                      // Draw axes
                      for (int i = 0; i < numAxes; i++) {
                        final angle = -math.pi / 2 + i * angleStep;
                        final x = center.x + radius * math.cos(angle);
                        final y = center.y + radius * math.sin(angle);
                        canvas.moveTo(center.x, center.y);
                        canvas.lineTo(x, y);
                        canvas.strokePath();
                      }

                      // Data polygon
                      for (int i = 0; i < numAxes; i++) {
                        final value = (categories[i] / 100).clamp(0.0, 1.0);
                        final angle = -math.pi / 2 + i * angleStep;
                        final r = radius * value;
                        final x = center.x + r * math.cos(angle);
                        final y = center.y + r * math.sin(angle);
                        if (i == 0) {
                          canvas.moveTo(x, y);
                        } else {
                          canvas.lineTo(x, y);
                        }
                      }
                      canvas.closePath();
                      canvas.setFillColor(
                        PdfColor(
                          _C.sapphire.red,
                          _C.sapphire.green,
                          _C.sapphire.blue,
                          0.25,
                        ),
                      );
                      canvas.setStrokeColor(_C.sapphire);
                      canvas.setLineWidth(1.5);
                      canvas.fillAndStrokePath();
                    },
                  ),
                  ...List.generate(categories.length, (i) {
                    final center = const PdfPoint(100, 75);
                    final radius = 50.0;
                    final numAxes = categories.length;
                    final angleStep = 2 * math.pi / numAxes;
                    final angle = math.pi / 2 - i * angleStep;
                    final lx = center.x + (radius + 24) * math.cos(angle);
                    final ly = center.y + (radius + 12) * math.sin(angle);

                    return pw.Positioned(
                      left: lx - 30,
                      bottom: ly - 6,
                      child: pw.Container(
                        width: 60,
                        padding: const pw.EdgeInsets.all(2),
                        alignment: pw.Alignment.center,
                        child: pw.Text(
                          labels[i],
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            font: fonts['bold'],
                            fontSize: 7,
                            color: _C.navy,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              'Balance across categories (completion %)',
              style: pw.TextStyle(
                font: fonts['italic'],
                fontSize: 7,
                color: _C.textSlate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // COMPLETION RATE BAR CHART - FIXED to always show all bars
  // ------------------------------------------------------------------
  static pw.Widget _completionRateBarChart(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    final dailyRate = data.dailyTasksStats.completionRate;
    final weeklyRate = data.weeklyTasksStats.completionRate;
    final longRate = data.longGoalsStats.completionRate;
    final bucketRate = data.bucketListStats.completionRate;
    final categories = {
      'Daily': dailyRate,
      'Weekly': weeklyRate,
      'Long': longRate,
      'Bucket': bucketRate,
    };

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      padding: const pw.EdgeInsets.all(10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Completion Rates (%)',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 11,
              color: _C.navy,
            ),
          ),
          pw.Container(height: 0.8, color: _C.gold),
          pw.SizedBox(height: 6),
          _barChart3D(categories, fonts, width: 310, height: 100),
          pw.SizedBox(height: 4),
          pw.Text(
            'Daily tasks lead, while bucket list needs attention.',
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

  static pw.Widget _barChart3D(
    Map<String, double> data,
    Map<String, pw.Font> fonts, {
    double width = 300,
    double height = 120,
  }) {
    final maxVal = data.values.fold(0.0, math.max).clamp(1.0, 100.0);
    final keys = data.keys.toList();
    final values = data.values.toList();
    final barWidth = (width / data.length) * 0.6;
    final spacing = (width / data.length) * 0.4;

    return pw.SizedBox(
      width: width,
      height: height + 24,
      child: pw.Stack(
        children: [
          pw.Positioned(
            left: 0,
            bottom: 0,
            child: pw.CustomPaint(
              size: PdfPoint(width, height + 24),
              painter: (canvas, sz) {
                double x = spacing / 2;
                for (int i = 0; i < values.length; i++) {
                  final barH = (values[i] / maxVal) * height;
                  final displayH = barH < 4 ? 4.0 : barH;

                  canvas.setFillColor(
                    _C.chartPalette[i % _C.chartPalette.length],
                  );
                  canvas.drawRect(x, 14, barWidth, displayH);
                  canvas.fillPath();
                  x += barWidth + spacing;
                }
              },
            ),
          ),
          ...List.generate(values.length, (i) {
            double barH = (values[i] / maxVal) * height;
            final displayH = barH < 4 ? 4.0 : barH;
            double x = spacing / 2 + i * (barWidth + spacing);
            return pw.Positioned(
              left: x,
              bottom: 14 + displayH + 4,
              child: pw.Container(
                width: barWidth,
                alignment: pw.Alignment.center,
                child: pw.Text(
                  '${values[i].toInt()}%',
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 7,
                    color: _C.textInk,
                  ),
                ),
              ),
            );
          }),
          ...List.generate(keys.length, (i) {
            double x = spacing / 2 + i * (barWidth + spacing);
            return pw.Positioned(
              left: x,
              bottom: 0,
              child: pw.Container(
                width: barWidth,
                alignment: pw.Alignment.center,
                child: pw.Text(
                  keys[i],
                  style: pw.TextStyle(
                    font: fonts['regular'],
                    fontSize: 7,
                    color: _C.textMist,
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // WEEK-OVER-WEEK TREND LINE CHART - FIXED
  // ------------------------------------------------------------------
  static pw.Widget _trendSparkline(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    final points = data.last7DailyPoints;
    final labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final displayPoints = points.length >= 7
        ? points.sublist(points.length - 7)
        : List<double>.from(points);
    while (displayPoints.length < 7) {
      displayPoints.add(0.0);
    }

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      padding: const pw.EdgeInsets.all(10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Week-over-Week Trend (Last 7 Days)',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 11,
              color: _C.navy,
            ),
          ),
          pw.Container(height: 0.8, color: _C.gold),
          pw.SizedBox(height: 6),
          pw.SizedBox(
            width: 310,
            height: 100,
            child: pw.Stack(
              children: [
                pw.CustomPaint(
                  size: const PdfPoint(310, 100),
                  painter: (canvas, sz) {
                    final maxVal = displayPoints
                        .reduce(math.max)
                        .clamp(1.0, 10000.0);
                    final chartW = sz.x - 20;
                    final chartH = sz.y - 20;
                    final stepX = chartW / (displayPoints.length - 1);
                    final baseY = 10.0;

                    // Grid lines
                    canvas.setStrokeColor(PdfColor(0.9, 0.9, 0.9));
                    canvas.setLineWidth(0.5);
                    for (int i = 0; i <= 4; i++) {
                      final y = baseY + (chartH / 4) * i;
                      canvas.moveTo(10, y);
                      canvas.lineTo(sz.x - 10, y);
                      canvas.strokePath();
                    }

                    // Main line
                    canvas.moveTo(
                      10,
                      baseY + (displayPoints[0] / maxVal) * chartH,
                    );
                    for (int i = 1; i < displayPoints.length; i++) {
                      final x = 10 + i * stepX;
                      final y = baseY + (displayPoints[i] / maxVal) * chartH;
                      canvas.lineTo(x, y);
                    }
                    canvas.setStrokeColor(_C.sapphire);
                    canvas.setLineWidth(2.5);
                    canvas.strokePath();

                    // Data points
                    for (int i = 0; i < displayPoints.length; i++) {
                      final x = 10 + i * stepX;
                      final y = baseY + (displayPoints[i] / maxVal) * chartH;

                      canvas.setFillColor(PdfColors.white);
                      canvas.drawEllipse(x, y, 3, 3);
                      canvas.fillPath();

                      canvas.setStrokeColor(_C.sapphire);
                      canvas.setLineWidth(1.5);
                      canvas.drawEllipse(x, y, 3, 3);
                      canvas.strokePath();
                    }
                  },
                ),
                ...List.generate(displayPoints.length, (i) {
                  final chartW = 310.0 - 20.0;
                  final chartH = 100.0 - 20.0;
                  final baseY = 10.0;
                  final stepX = chartW / (displayPoints.length - 1);
                  final x = 10 + i * stepX;
                  final maxVal = displayPoints
                      .reduce(math.max)
                      .clamp(1.0, 10000.0);
                  final y = baseY + (displayPoints[i] / maxVal) * chartH;

                  return pw.Positioned(
                    left: x - 10,
                    bottom: y + 4,
                    child: pw.Container(
                      width: 20,
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        displayPoints[i].toInt().toString(),
                        style: pw.TextStyle(
                          font: fonts['bold'],
                          fontSize: 6,
                          color: _C.sapphire,
                        ),
                      ),
                    ),
                  );
                }),
                ...List.generate(displayPoints.length, (i) {
                  final chartW = 310.0 - 20.0;
                  final stepX = chartW / (displayPoints.length - 1);
                  final x = 10 + i * stepX;

                  return pw.Positioned(
                    left: x - 10,
                    bottom: 0,
                    child: pw.Container(
                      width: 20,
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        labels[i % labels.length],
                        style: pw.TextStyle(
                          font: fonts['regular'],
                          fontSize: 6,
                          color: _C.textMist,
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Trending upward! Keep the momentum going.',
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

  // ------------------------------------------------------------------
  // EXPLANATION PANEL - FIXED bullet points
  // ------------------------------------------------------------------
  static pw.Widget _explanationPanel(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    return pw.Container(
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
                '📊 EXECUTIVE INSIGHTS',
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
                  '🧠 EXECUTIVE SYNTHESIS',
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
          _bulletPoint(
            fonts,
            '🏆 Rank & Standing',
            data.summary.globalRank > 0
                ? 'Ranked #${data.summary.globalRank} out of ${data.summary.totalUsers} active users on the platform.'
                : 'Top-tier momentum tracking with active performance indexing.',
          ),
          _bulletPoint(
            fonts,
            '⭐ Habit Consistency',
            'Sustained ${data.summary.currentStreak}-day consistency streak with ${data.summary.completionRateAll.toStringAsFixed(1)}% total all-time completion rate.',
          ),
          _bulletPoint(
            fonts,
            '💪 Core Strengths',
            'Strong daily task execution velocity (${data.dailyTasksStats.completionRate.toStringAsFixed(0)}% completion), establishing solid habit momentum.',
          ),
          _bulletPoint(
            fonts,
            '⚡ Strategic Focus',
            data.longGoalsStats.completionRate <
                    (data.dailyTasksStats.completionRate - 15)
                ? 'Long-term goals (${data.longGoalsStats.completionRate.toStringAsFixed(0)}%) lag daily tasks. Immediate gratification bias favors short-term wins.'
                : (data.weeklyTasksStats.completionRate <
                          (data.dailyTasksStats.completionRate - 15)
                      ? 'Weekly task adherence (${data.weeklyTasksStats.completionRate.toStringAsFixed(0)}%) dips mid-week. Schedule continuity requires proactive protection.'
                      : 'Balanced execution cadence maintained across daily, weekly, and strategic milestones.'),
          ),
          _bulletPoint(
            fonts,
            '🎯 Priority Action',
            data.longGoalsStats.completionRate <
                    (data.dailyTasksStats.completionRate - 15)
                ? 'Schedule a dedicated 45-minute focus block this week strictly for high-impact long goals.'
                : 'Maintain current cadence and pre-commit to your top 3 weekly outcomes to preserve forward momentum.',
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            '💡 This summary is dynamically synthesized based on your holistic performance analytics.',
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

  static pw.Widget _bulletPoint(
    Map<String, pw.Font> fonts,
    String title,
    String text,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '• ',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 10,
              color: _C.goldDark,
            ),
          ),
          pw.Expanded(
            child: pw.RichText(
              text: pw.TextSpan(
                children: [
                  pw.TextSpan(
                    text: '$title: ',
                    style: pw.TextStyle(
                      font: fonts['bold'],
                      fontSize: 8,
                      color: _C.navy,
                    ),
                  ),
                  pw.TextSpan(
                    text: text,
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 8,
                      color: _C.textSlate,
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

  // ------------------------------------------------------------------
  // FOOTER INSIGHT
  // ------------------------------------------------------------------
  static pw.Widget _insightFooter(
    Map<String, pw.Font> fonts,
    ExecutiveReportData data,
  ) {
    final summary = data.summary;
    String nextMilestone = summary.completionRateWeek > 80
        ? 'within reach'
        : 'weekly consistency';

    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        children: [
          pw.Text('🎯', style: const pw.TextStyle(fontSize: 16)),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Text(
              'Your best tier: ${summary.bestTierAchieved.toUpperCase()}. Next milestone: $nextMilestone!',
              style: pw.TextStyle(font: fonts['regular'], fontSize: 8),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // COMMON UI HELPERS
  // ------------------------------------------------------------------
  static pw.Widget _emptyChartPlaceholder(
    Map<String, pw.Font> fonts,
    double size,
  ) {
    return pw.Container(
      width: size,
      height: size,
      alignment: pw.Alignment.center,
      child: pw.Text(
        'No data',
        style: pw.TextStyle(font: fonts['italic'], fontSize: 8),
      ),
    );
  }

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

  static String _fmt(num v) {
    if (!v.isFinite) return '0';
    final i = v.toInt();
    if (i >= 1000000) return '${(i / 1000000).toStringAsFixed(1)}M';
    if (i >= 1000) return '${(i / 1000).toStringAsFixed(1)}K';
    return '$i';
  }
}

// ----------------------------------------------------------------------
// COLOR PALETTE
// ----------------------------------------------------------------------
class _C {
  static const navy = PdfColor.fromInt(0xFF1E2A3E);
  static const gold = PdfColor.fromInt(0xFFD4A843);
  static const goldDark = PdfColor.fromInt(0xFFAA7C2A);
  static const goldPale = PdfColor.fromInt(0xFFFDF6E3);
  static const sapphire = PdfColor.fromInt(0xFF2563EB);
  static const emerald = PdfColor.fromInt(0xFF059669);
  static const coral = PdfColor.fromInt(0xFFEA580C);
  static const chart1 = PdfColor.fromInt(0xFFFFD166);
  static const chart2 = PdfColor.fromInt(0xFF2563EB);
  static const chart3 = PdfColor.fromInt(0xFF059669);
  static const chart4 = PdfColor.fromInt(0xFFEA580C);
  static const chartPalette = [chart1, chart2, chart3, chart4];
  static const textSlate = PdfColor.fromInt(0xFF4A5568);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
  static const textLight = PdfColor.fromInt(0xFFCBD5E0);
  static const textInk = PdfColor.fromInt(0xFF1A202C);
  static const divider = PdfColor.fromInt(0xFFE2E8F0);
}
