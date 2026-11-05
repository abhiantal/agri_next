// progress_history.dart
// Premium Progress & History with moving average, consistency score, and calendar heatmap.

import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL (Matches JSON)
// ----------------------------------------------------------------------
class ProgressHistoryData {
  final List<double> last30DailyPoints;
  final String trend;
  final Map<String, double> last12WeeklyPoints;
  final DateTime? createdAt;

  ProgressHistoryData({
    required this.last30DailyPoints,
    required this.trend,
    required this.last12WeeklyPoints,
    this.createdAt,
  });

  factory ProgressHistoryData.fromJson(Map<String, dynamic> json) {
    DateTime? parsedDate;
    if (json['created_at'] != null) {
      parsedDate = DateTime.tryParse(json['created_at']);
    }

    final progressHistory = json['progress_history'] ?? {};
    final dailyStatsRaw = progressHistory['daily_stats'];
    final List<double> dailyPoints = [];
    final List dailyItems = dailyStatsRaw is Map
        ? dailyStatsRaw['items'] ?? []
        : (dailyStatsRaw is List ? dailyStatsRaw : []);

    for (var item in dailyItems) {
      if (item is Map) {
        dailyPoints.add((item['points'] as num?)?.toDouble() ?? 0.0);
      }
    }

    // Take last 30
    final last30Daily = dailyPoints.length > 30
        ? dailyPoints.sublist(dailyPoints.length - 30)
        : dailyPoints;
    // Pad if necessary
    while (last30Daily.length < 30) {
      last30Daily.add(0.0);
    }

    final weeklyHistory = json['weekly_history'] ?? {};
    final weeklyStatsRaw = weeklyHistory['weekly_stats'];
    final Map<String, double> weeklyPoints = {};

    final List weeklyItems = weeklyStatsRaw is Map
        ? weeklyStatsRaw['items'] ?? []
        : (weeklyStatsRaw is List ? weeklyStatsRaw : []);

    if (weeklyItems.isNotEmpty) {
      final weeks = weeklyItems.length > 12
          ? weeklyItems.sublist(weeklyItems.length - 12)
          : weeklyItems;
      for (var w in weeks) {
        if (w is Map) {
          final weekNum = w['week_number'] ?? 'X';
          final pts = (w['points'] as num?)?.toDouble() ?? 0.0;
          weeklyPoints['Wk$weekNum'] = pts;
        }
      }
    }
    if (weeklyPoints.isEmpty) {
      weeklyPoints['Wk1'] = 0.0;
    }

    return ProgressHistoryData(
      last30DailyPoints: last30Daily,
      trend: progressHistory['trend'] as String? ?? 'Stable',
      last12WeeklyPoints: weeklyPoints,
      createdAt: parsedDate ?? DateTime.now(),
    );
  }
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class ProgressHistoryService {
  ProgressHistoryService._();

  static pw.Widget buildContent(
    Map<String, pw.Font> fonts,
    Map<String, dynamic> jsonData,
    String userName,
  ) {
    final data = ProgressHistoryData.fromJson(jsonData);
    return _buildPage(fonts, data, userName);
  }

  static pw.Widget _buildPage(
    Map<String, pw.Font> fonts,
    ProgressHistoryData data,
    String userName,
  ) {
    final points = data.last30DailyPoints;
    final maxPoint = points.reduce(math.max);
    final avg30 = points.fold<double>(0, (a, b) => a + b) / points.length;
    final activeDays = points.where((p) => p > 0).length;
    final consistencyScore = (activeDays / points.length * 100).round();

    // Best and worst day
    int bestIdx = 0, worstIdx = 0;
    double bestVal = -1, worstVal = double.infinity;
    for (int i = 0; i < points.length; i++) {
      if (points[i] > bestVal && points[i] > 0) {
        bestVal = points[i];
        bestIdx = i;
      }
      if (points[i] < worstVal && points[i] > 0) {
        worstVal = points[i];
        worstIdx = i;
      }
    }
    final bestDay = bestVal > 0 ? 'Day ${bestIdx + 1}' : 'None';
    final worstDay = worstVal < double.infinity
        ? 'Day ${worstIdx + 1}'
        : 'None';

    // Moving average (7‑day)
    final List<double> movingAvg = [];
    for (int i = 0; i < points.length; i++) {
      if (i < 6) {
        movingAvg.add(0.0);
      } else {
        final sum = points
            .sublist(i - 6, i + 1)
            .fold<double>(0, (a, b) => a + b);
        movingAvg.add(sum / 7);
      }
    }

    final lastWeekPts = data.last12WeeklyPoints.values.length >= 2
        ? data.last12WeeklyPoints.values.elementAt(
            data.last12WeeklyPoints.length - 2,
          )
        : 0.0;
    final thisWeekPts = data.last12WeeklyPoints.values.last;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _header(fonts, 'PROGRESS & HISTORY', userName),
        pw.SizedBox(height: 14),

        // 30‑day line chart with moving average
        _buildSectionBox(
          fonts,
          '📈 Daily Points — Last 30 Days',
          _C.sapphire,
          _C.sapphirePale,
          pw.Column(
            children: [
              _lineChartWithMA(
                fonts,
                points,
                movingAvg,
                maxPoint,
                width: 490,
                height: 110,
                bestDayIdx: bestIdx,
                worstDayIdx: worstIdx,
                bestVal: bestVal,
                worstVal: worstVal,
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _miniMetric(
                    fonts,
                    'Active Days',
                    '$activeDays/30',
                    _C.emerald,
                  ),
                  _miniMetric(
                    fonts,
                    'Avg/Day',
                    avg30.toStringAsFixed(0),
                    _C.goldBright,
                  ),
                  _miniMetric(fonts, 'Peak', '${maxPoint.toInt()}', _C.coral),
                  _miniMetric(fonts, 'Best Day', bestDay, _C.sapphire),
                  _miniMetric(fonts, 'Worst Day', worstDay, _C.textMist),
                  _miniMetric(fonts, 'Trend', data.trend, _C.navy),
                ],
              ),
              pw.SizedBox(height: 8),
              _consistencyBadge(fonts, consistencyScore),
            ],
          ),
        ),
        pw.SizedBox(height: 14),

        // Weekly Overview
        _buildSectionBox(
          fonts,
          'Weekly Overview',
          _C.gold,
          _C.goldLight,
          pw.Column(
            children: [
              _barChartWeek(
                data.last12WeeklyPoints,
                fonts,
                width: 490,
                height: 90,
              ),
              pw.SizedBox(height: 10),
              _comparisonBar(
                fonts,
                'This Week',
                thisWeekPts,
                'Last Week',
                lastWeekPts,
                color1: _C.emerald,
                color2: _C.coral,
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),

        // Row 2: Heatmap & What This Means
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 5,
              child: _buildSectionBox(
                fonts,
                'Activity Heatmap',
                _C.teal,
                _C.tealPale,
                pw.Column(
                  children: [
                    _heatmapCalendar(
                      points.sublist(0, math.min(35, points.length)),
                      maxPoint,
                      fonts,
                      width: 250,
                    ),
                    pw.SizedBox(height: 8),
                    // Legend
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        pw.Text(
                          'Low',
                          style: pw.TextStyle(
                            font: fonts['regular'],
                            fontSize: 7,
                            color: _C.textSlate,
                          ),
                        ),
                        pw.SizedBox(width: 4),
                        pw.Container(
                          width: 10,
                          height: 10,
                          decoration: pw.BoxDecoration(
                            color: _C.coral,
                            borderRadius: pw.BorderRadius.circular(2),
                          ),
                        ),
                        pw.Container(
                          width: 10,
                          height: 10,
                          decoration: pw.BoxDecoration(
                            color: _C.goldBright,
                            borderRadius: pw.BorderRadius.circular(2),
                          ),
                        ),
                        pw.Container(
                          width: 10,
                          height: 10,
                          decoration: pw.BoxDecoration(
                            color: _C.emerald,
                            borderRadius: pw.BorderRadius.circular(2),
                          ),
                        ),
                        pw.SizedBox(width: 4),
                        pw.Text(
                          'High',
                          style: pw.TextStyle(
                            font: fonts['regular'],
                            fontSize: 7,
                            color: _C.textSlate,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            pw.SizedBox(width: 14),
            pw.Expanded(
              flex: 6,
              child: _explanationPanel(
                fonts,
                data,
                consistencyScore,
                thisWeekPts,
                lastWeekPts,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------------
  // LINE CHART WITH MOVING AVERAGE — rewritten with consistent
  // top-left coordinate math, flipped once at paint time, so points,
  // grid lines, and labels can no longer drift apart or invert.
  // ------------------------------------------------------------------
  static pw.Widget _lineChartWithMA(
    Map<String, pw.Font> fonts,
    List<double> values,
    List<double> maValues,
    double maxVal, {
    double width = 480,
    double height = 150,
    int? bestDayIdx,
    int? worstDayIdx,
    double bestVal = 0,
    double worstVal = 0,
  }) {
    if (values.length < 2) {
      return pw.Container(
        height: height,
        alignment: pw.Alignment.center,
        child: pw.Text(
          'Not enough data',
          style: pw.TextStyle(
            font: fonts['italic'],
            fontSize: 9,
            color: _C.textMist,
          ),
        ),
      );
    }

    // 15% headroom above the peak so the top dot never touches the legend.
    final maxY = maxVal <= 0 ? 1.0 : maxVal * 1.15;
    const leftPad = 30.0;
    const rightPad = 4.0;
    const topPad = 18.0; // room for the legend
    const bottomPad = 4.0;
    final plotW = width - leftPad - rightPad;
    final plotH = height - topPad - bottomPad;
    final stepX = plotW / (values.length - 1);
    const gridLines = 5;

    // Local (top-left) coordinates for the CustomPaint, which is itself
    // positioned at left: leftPad, so x starts at 0 inside the painter.
    final localXs = List<double>.generate(values.length, (i) => i * stepX);
    final ysTopLeft = List<double>.generate(
      values.length,
      (i) => plotH - (values[i] / maxY) * plotH,
    );
    final maYsTopLeft = List<double?>.generate(
      maValues.length,
      (i) => maValues[i] > 0 ? plotH - (maValues[i] / maxY) * plotH : null,
    );

    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(
        children: [
          // Y‑axis labels (own top-left space, no flip needed)
          ...List.generate(gridLines, (i) {
            final val = maxY * (i / (gridLines - 1));
            final ty = topPad + plotH - (i / (gridLines - 1)) * plotH;
            return pw.Positioned(
              left: 0,
              top: ty - 5,
              child: pw.SizedBox(
                width: leftPad - 4,
                child: pw.Text(
                  _fmt(val),
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    font: fonts['regular'],
                    fontSize: 6.5,
                    color: _C.textMist,
                  ),
                ),
              ),
            );
          }),
          pw.Positioned(
            left: leftPad,
            top: topPad,
            child: pw.CustomPaint(
              size: PdfPoint(plotW, plotH),
              painter: (canvas, sz) {
                double toCanvasY(double topLeftY) => sz.y - topLeftY;

                // Grid lines
                canvas.setStrokeColor(_C.divider);
                canvas.setLineWidth(0.5);
                for (int i = 0; i < gridLines; i++) {
                  final ty = plotH - (i / (gridLines - 1)) * plotH;
                  canvas.moveTo(0, toCanvasY(ty));
                  canvas.lineTo(plotW, toCanvasY(ty));
                  canvas.strokePath();
                }

                // Area fill removed for cleaner line graph appearance.

                // Raw data line
                canvas.setStrokeColor(_C.sapphire);
                canvas.setLineWidth(1.6);
                canvas.moveTo(localXs.first, toCanvasY(ysTopLeft.first));
                for (var i = 1; i < values.length; i++) {
                  canvas.lineTo(localXs[i], toCanvasY(ysTopLeft[i]));
                }
                canvas.strokePath();

                // Moving average line (dashed) — only where it has data
                if (maYsTopLeft.where((v) => v != null).length > 1) {
                  canvas.setStrokeColor(_C.coral);
                  canvas.setLineWidth(1.6);
                  canvas.setLineDashPattern([4, 4]);
                  bool started = false;
                  for (var i = 0; i < maYsTopLeft.length; i++) {
                    final y = maYsTopLeft[i];
                    if (y == null) continue;
                    if (!started) {
                      canvas.moveTo(localXs[i], toCanvasY(y));
                      started = true;
                    } else {
                      canvas.lineTo(localXs[i], toCanvasY(y));
                    }
                  }
                  canvas.strokePath();
                  canvas.setLineDashPattern([]);
                }

                // Data points (best/worst highlighted)
                for (var i = 0; i < values.length; i++) {
                  final cx = localXs[i];
                  final cy = toCanvasY(ysTopLeft[i]);
                  if (i == bestDayIdx && bestVal > 0) {
                    canvas.setFillColor(_C.emerald);
                    canvas.drawEllipse(cx, cy, 3.2, 3.2);
                  } else if (i == worstDayIdx && worstVal > 0) {
                    canvas.setFillColor(_C.coral);
                    canvas.drawEllipse(cx, cy, 3.2, 3.2);
                  } else {
                    canvas.setFillColor(_C.sapphire);
                    canvas.drawEllipse(cx, cy, 1.8, 1.8);
                  }
                  canvas.fillPath();
                }
              },
            ),
          ),
          // Legend
          pw.Positioned(
            right: 0,
            top: 0,
            child: pw.Row(
              children: [
                pw.Container(width: 10, height: 2, color: _C.sapphire),
                pw.SizedBox(width: 4),
                pw.Text(
                  'Daily',
                  style: pw.TextStyle(
                    font: fonts['regular'],
                    fontSize: 7,
                    color: _C.textSlate,
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Container(width: 10, height: 2, color: _C.coral),
                pw.SizedBox(width: 4),
                pw.Text(
                  '7‑day MA',
                  style: pw.TextStyle(
                    font: fonts['regular'],
                    fontSize: 7,
                    color: _C.textSlate,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // CONSISTENCY BADGE
  // ------------------------------------------------------------------
  static pw.Widget _consistencyBadge(Map<String, pw.Font> fonts, int score) {
    final color = score >= 80 ? _C.emerald : (score >= 50 ? _C.gold : _C.coral);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: pw.BoxDecoration(
        color: PdfColor(color.red, color.green, color.blue, 0.15),
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(color: color, width: 1),
      ),
      child: pw.Text(
        'Consistency Score: $score% - ${score >= 80 ? 'Excellent' : (score >= 50 ? 'Good' : 'Needs work')}',
        style: pw.TextStyle(font: fonts['bold'], fontSize: 9, color: color),
      ),
    );
  }

  static pw.Widget _miniMetric(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    PdfColor color,
  ) {
    return pw.Column(
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            font: fonts['regular'],
            fontSize: 7,
            color: _C.textMist,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(font: fonts['bold'], fontSize: 9.5, color: color),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------
  // 12‑WEEK BAR CHART — rewritten so bars grow from a real baseline
  // instead of hanging from the top of the box.
  // ------------------------------------------------------------------
  static pw.Widget _barChartWeek(
    Map<String, double> data,
    Map<String, pw.Font> fonts, {
    double width = 480,
    double height = 130,
  }) {
    if (data.isEmpty) {
      return pw.Container(
        height: height,
        alignment: pw.Alignment.center,
        child: pw.Text(
          'No data',
          style: pw.TextStyle(
            font: fonts['italic'],
            fontSize: 9,
            color: _C.textMist,
          ),
        ),
      );
    }
    final maxVal = data.values.fold(0.0, math.max).clamp(1.0, double.infinity);
    final keys = data.keys.toList();
    final values = data.values.toList();
    final n = values.length;
    final barWidth = (width / n) * 0.55;
    final spacing = (width / n) * 0.45;
    const topPad = 16.0; // room for the value label above each bar
    const bottomPad = 16.0; // room for the week label below the baseline
    final plotH = height - topPad - bottomPad;

    double barHeightFor(double v) {
      var h = maxVal > 0 ? (v / maxVal) * plotH : 0.0;
      if (v > 0 && h < 2) h = 2;
      return h;
    }

    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(
        children: [
          pw.Positioned(
            left: 0,
            top: 0,
            child: pw.CustomPaint(
              size: PdfPoint(width, height),
              painter: (canvas, sz) {
                double x = spacing / 2;
                for (int i = 0; i < n; i++) {
                  final barH = barHeightFor(values[i]);
                  canvas.setFillColor(
                    _C.chartPalette[i % _C.chartPalette.length],
                  );
                  // Bars sit on the baseline (bottomPad from the true bottom)
                  // and grow upward — matches the canvas's bottom-left origin.
                  canvas.drawRect(x, bottomPad, barWidth, barH);
                  canvas.fillPath();
                  x += barWidth + spacing;
                }
              },
            ),
          ),
          ...List.generate(n, (i) {
            final barH = barHeightFor(values[i]);
            final topLeftBarTop = height - bottomPad - barH;
            final x = spacing / 2 + i * (barWidth + spacing);
            return pw.Positioned(
              left: x,
              top: (topLeftBarTop - 12).clamp(0.0, height),
              child: pw.Container(
                width: barWidth,
                alignment: pw.Alignment.center,
                child: pw.Text(
                  _fmt(values[i]),
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 7,
                    color: _C.textSlate,
                  ),
                ),
              ),
            );
          }),
          ...List.generate(n, (i) {
            final x = spacing / 2 + i * (barWidth + spacing);
            return pw.Positioned(
              left: x - spacing / 2,
              top: height - bottomPad + 4,
              child: pw.Container(
                width: barWidth + spacing,
                alignment: pw.Alignment.center,
                child: pw.Text(
                  keys[i],
                  maxLines: 1,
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
  // COMPARISON BAR (This Week vs Last Week)
  // ------------------------------------------------------------------
  static pw.Widget _comparisonBar(
    Map<String, pw.Font> fonts,
    String label1,
    num val1,
    String label2,
    num val2, {
    PdfColor color1 = _C.sapphire,
    PdfColor color2 = _C.textMist,
  }) {
    final total = (val1 + val2).toDouble();
    final pct1 = total > 0 ? (val1 / total) * 100.0 : 50.0;
    final pct2 = total > 0 ? (val2 / total) * 100.0 : 50.0;

    return pw.Row(
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    label1,
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 8,
                      color: _C.textMist,
                    ),
                  ),
                  pw.Text(
                    _fmt(val1),
                    style: pw.TextStyle(
                      font: fonts['bold'],
                      fontSize: 8,
                      color: color1,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 3),
              _progressBar(pct1, color1, height: 7),
            ],
          ),
        ),
        pw.SizedBox(width: 16),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    label2,
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 8,
                      color: _C.textMist,
                    ),
                  ),
                  pw.Text(
                    _fmt(val2),
                    style: pw.TextStyle(
                      font: fonts['bold'],
                      fontSize: 8,
                      color: color2,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 3),
              _progressBar(pct2, color2, height: 7),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _progressBar(
    double pct,
    PdfColor color, {
    double? width,
    double height = 6,
  }) {
    final ratio = (pct / 100).clamp(0.0, 1.0);
    return pw.Container(
      width: width,
      height: height,
      decoration: pw.BoxDecoration(
        color: _C.progressBg,
        borderRadius: pw.BorderRadius.circular(height / 2),
      ),
      child: pw.ClipRRect(
        horizontalRadius: height / 2,
        verticalRadius: height / 2,
        child: pw.Row(
          children: [
            if (ratio > 0)
              pw.Expanded(
                flex: math.max(1, (ratio * 10000).toInt()),
                child: pw.Container(color: color),
              ),
            if (ratio < 1.0)
              pw.Expanded(
                flex: math.max(1, ((1.0 - ratio) * 10000).toInt()),
                child: pw.SizedBox(),
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // CALENDAR HEATMAP (35 days = 5 weeks × 7 days)
  // ------------------------------------------------------------------
  static pw.Widget _heatmapCalendar(
    List<double> values,
    double maxVal,
    Map<String, pw.Font> fonts, {
    double width = 480,
  }) {
    final cellSize = 22.0;
    final rowHeight = cellSize + 4;
    // Days of week headers
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    final stackWidth = 7 * (cellSize + 2) + 4;

    return pw.Container(
      width: width,
      height: rowHeight * 5 + 24,
      alignment: pw.Alignment.center,
      child: pw.SizedBox(
        width: stackWidth,
        height: rowHeight * 5 + 24,
        child: pw.Stack(
          children: [
            // Day labels
            ...List.generate(7, (col) {
              return pw.Positioned(
                left: 4 + col * (cellSize + 2),
                top: 0,
                child: pw.SizedBox(
                  width: cellSize,
                  child: pw.Text(
                    days[col],
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 7,
                      color: _C.textMist,
                    ),
                  ),
                ),
              );
            }),
            // Heatmap cells
            ...List.generate(math.min(35, values.length), (i) {
              final col = i % 7;
              final row = i ~/ 7;
              final val = i < values.length ? values[i] : 0.0;
              PdfColor color;
              if (val == 0) {
                color = _C.progressBg;
              } else {
                final intensity = (val / maxVal).clamp(0.0, 1.0);
                color = PdfColor(
                  _C.emerald.red * intensity + _C.coral.red * (1 - intensity),
                  _C.emerald.green * intensity +
                      _C.coral.green * (1 - intensity),
                  _C.emerald.blue * intensity + _C.coral.blue * (1 - intensity),
                );
              }
              return pw.Positioned(
                left: 4 + col * (cellSize + 2),
                top: 18 + row * (cellSize + 2),
                child: pw.Container(
                  width: cellSize,
                  height: cellSize,
                  decoration: pw.BoxDecoration(
                    color: color,
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      val > 0 ? val.toInt().toString() : '',
                      style: pw.TextStyle(
                        font: fonts['bold'],
                        fontSize: 6,
                        color: PdfColors.white,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // EXPLANATION PANEL
  // ------------------------------------------------------------------
  static pw.Widget _explanationPanel(
    Map<String, pw.Font> fonts,
    ProgressHistoryData data,
    int consistencyScore,
    double thisWeek,
    double lastWeek,
  ) {
    final double weekDiff = thisWeek - lastWeek;
    final String weekChangeStr = lastWeek > 0
        ? "${weekDiff >= 0 ? '+' : ''}${((weekDiff / lastWeek) * 100).toStringAsFixed(1)}%"
        : (thisWeek > 0 ? "+100%" : "0%");

    final String weekInsight = thisWeek >= lastWeek
        ? "Outperforming prior week ($weekChangeStr velocity). Momentum is actively compounding."
        : "Trailing prior week ($weekChangeStr velocity). Focus on high-impact priorities to regain pace.";

    final String consistencyInsight = consistencyScore >= 80
        ? "Elite habit automaticity ($consistencyScore%). Neural execution pathways are locked in."
        : (consistencyScore >= 50
            ? "Steady cadence ($consistencyScore%). Minimizing mid-week variance will compound output."
            : "Volatile execution ($consistencyScore%). Anchor daily habits to fixed morning routines.");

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
                '📊 PROGRESS INSIGHTS',
                style: pw.TextStyle(
                  font: fonts['playfairBold'] ?? fonts['bold'],
                  fontSize: 11,
                  color: _C.navy,
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: pw.BoxDecoration(
                  color: _C.goldLight,
                  borderRadius: pw.BorderRadius.circular(4),
                  border: pw.Border.all(color: _C.goldDark, width: 0.5),
                ),
                child: pw.Text(
                  '⚡ AI MOMENTUM AUDIT',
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
            '📈 Trend Trajectory:',
            '30-day moving trajectory is "${data.trend}". Moving average dampens short-term daily volatility.',
          ),
          _explainRow(
            fonts,
            '⚡ Weekly Velocity:',
            weekInsight,
          ),
          _explainRow(
            fonts,
            '🎯 Habit Automaticity:',
            consistencyInsight,
          ),
          _explainRow(
            fonts,
            '🔥 Heatmap Balance:',
            'Darker blocks signal peak performance days. Consistent medium density outperforms sporadic extreme surges.',
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: pw.BoxDecoration(
              color: _C.goldLight,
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
                    'Strategic Directive: Consistency compounds exponentially. 5 predictable baseline days yield 3x greater psychological momentum than boom-and-bust cycles.',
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
            width: 105,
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

  static String _fmt(num v) {
    final i = v.toInt();
    if (i >= 1000000) return '${(i / 1000000).toStringAsFixed(1)}M';
    if (i >= 1000) return '${(i / 1000).toStringAsFixed(1)}K';
    return '$i';
  }
}

// ----------------------------------------------------------------------
// COLOR PALETTE (consistent)
// ----------------------------------------------------------------------
class _C {
  static const navy = PdfColor.fromInt(0xFF1E2A3E);
  static const gold = PdfColor.fromInt(0xFFD4A843);
  static const goldBright = PdfColor.fromInt(0xFFFFD166);
  static const goldDark = PdfColor.fromInt(0xFFAA7C2A);
  static const goldLight = PdfColor.fromInt(0xFFFEF3C7);
  static const sapphire = PdfColor.fromInt(0xFF2563EB);
  static const sapphirePale = PdfColor.fromInt(0xFFDBEAFE);
  static const emerald = PdfColor.fromInt(0xFF059669);
  static const coral = PdfColor.fromInt(0xFFEA580C);
  static const teal = PdfColor.fromInt(0xFF0D9488);
  static const tealPale = PdfColor.fromInt(0xFFCCFBF1);
  static const chart1 = PdfColor.fromInt(0xFFFFD166);
  static const chart2 = PdfColor.fromInt(0xFF2563EB);
  static const chart3 = PdfColor.fromInt(0xFF059669);
  static const chart4 = PdfColor.fromInt(0xFFEA580C);
  static const chartPalette = [chart1, chart2, chart3, chart4];
  static const textSlate = PdfColor.fromInt(0xFF4A5568);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
  static const progressBg = PdfColor.fromInt(0xFFE2E8F0);
  static const divider = PdfColor.fromInt(0xFFE2E8F0);
}
