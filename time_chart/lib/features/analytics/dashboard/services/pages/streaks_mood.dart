// streaks_mood.dart
// Premium Streaks & Mood with combined dashboard, milestone markers, and burnout risk.

import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL (Matches JSON)
// ----------------------------------------------------------------------
class StreaksMoodData {
  // Streaks
  final int currentStreak;
  final int longestStreak;
  final int totalActiveDays;
  final double averageStreak;
  final int totalBreaks;

  // Mood
  final double avgMood7Days;
  final double avgMood30Days;
  final String moodTrend;
  final List<double> moodHistory;
  final Map<String, int> moodFrequency;

  StreaksMoodData({
    required this.currentStreak,
    required this.longestStreak,
    required this.totalActiveDays,
    required this.averageStreak,
    required this.totalBreaks,
    required this.avgMood7Days,
    required this.avgMood30Days,
    required this.moodTrend,
    required this.moodHistory,
    required this.moodFrequency,
  });

  factory StreaksMoodData.fromJson(Map<String, dynamic> json) {
    // Streaks Parsing
    final streaksRaw = json['streaks'] ?? {};
    final curRaw = streaksRaw['current'] ?? {};
    final lngRaw = streaksRaw['longest'] ?? {};
    final statsRaw = streaksRaw['stats'] ?? {};
    final historyRaw = streaksRaw['history'] ?? {};

    final currentStreak = (curRaw['days'] as num?)?.toInt() ?? 0;
    final longestStreak = (lngRaw['days'] as num?)?.toInt() ?? 0;
    final totalActiveDays =
        (statsRaw['total_active_days_all_time'] as num?)?.toInt() ?? 0;
    final averageStreak =
        (statsRaw['average_streak'] as num?)?.toDouble() ?? 0.0;

    // Count breaks
    final breaksRaw = historyRaw['breaks_in_last_90_days'];
    int totalBreaks = 0;
    if (breaksRaw is List) totalBreaks = breaksRaw.length;

    // Mood Parsing
    final moodRaw = json['mood'] ?? {};
    final avg7 =
        (moodRaw['average_mood_last_7_days'] as num?)?.toDouble() ?? 0.0;
    final avg30 =
        (moodRaw['average_mood_last_30_days'] as num?)?.toDouble() ?? 0.0;
    final trend = moodRaw['trend'] as String? ?? 'Stable';

    final mhRaw = moodRaw['mood_history'];
    List<double> history = [];
    if (mhRaw is Map && mhRaw['items'] is List) {
      for (var m in mhRaw['items']) {
        if (m is Map) {
          history.add((m['value'] as num?)?.toDouble() ?? 0.0);
        }
      }
    } else if (mhRaw is List) {
      for (var m in mhRaw) {
        if (m is Map) {
          history.add((m['value'] as num?)?.toDouble() ?? 0.0);
        }
      }
    }

    // Mood frequency
    final freqRaw = moodRaw['mood_frequency'];
    Map<String, int> freq = {};
    if (freqRaw is Map) {
      freqRaw.forEach((k, v) => freq[k.toString()] = (v as num?)?.toInt() ?? 0);
    }

    return StreaksMoodData(
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      totalActiveDays: totalActiveDays,
      averageStreak: averageStreak,
      totalBreaks: totalBreaks,
      avgMood7Days: avg7,
      avgMood30Days: avg30,
      moodTrend: trend,
      moodHistory: history,
      moodFrequency: freq,
    );
  }
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class StreaksMoodService {
  StreaksMoodService._();

  static List<pw.Widget> buildContent(
    Map<String, pw.Font> fonts,
    Map<String, dynamic> jsonData,
    String userName,
  ) {
    final data = StreaksMoodData.fromJson(jsonData);
    return _buildPage(fonts, data, userName);
  }

  static List<pw.Widget> _buildPage(
    Map<String, pw.Font> fonts,
    StreaksMoodData data,
    String userName,
  ) {
    final cur = data.currentStreak;
    final lng = data.longestStreak;
    final pct = lng > 0 ? (cur / lng * 100) : 0.0;
    final milestones = [3, 7, 14, 21, 30, 60, 90];

    // Calculate burnout risk
    final burnoutRisk = _calculateBurnoutRisk(data);
    final burnoutColor = _getBurnoutColor(burnoutRisk);
    final burnoutLabel = _getBurnoutLabel(burnoutRisk);

    // Mood distribution
    final moodValues = data.moodHistory.toList();
    final hasMoodData = moodValues.isNotEmpty && moodValues.any((v) => v > 0);

    return [
      _header(fonts, 'STREAKS & MOOD', userName),
      pw.SizedBox(height: 14),

      // Row: Streak Stats (left) + Mood Stats (right)
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: _buildSectionBox(
              fonts,
              '🔥 Streak Stats',
              _C.goldDark,
              _C.goldLight,
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _streakRing(fonts, cur, lng, pct, size: 78),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _statRow(
                            fonts,
                            'Current',
                            '$cur days',
                            _C.goldBright,
                          ),
                          _statRow(fonts, 'Longest', '$lng days', _C.sapphire),
                          _statRow(
                            fonts,
                            'Total Active',
                            '${data.totalActiveDays} days',
                            _C.emerald,
                          ),
                          _statRow(
                            fonts,
                            'Avg Streak',
                            '${data.averageStreak.toStringAsFixed(1)}d',
                            _C.teal,
                          ),
                        ],
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  // Milestone progress bar — sized to the card, not a fixed 450pt
                  _milestoneBar(fonts, cur, milestones, width: 210),
                  pw.SizedBox(height: 12),
                  _statFooter(
                    fonts,
                    '${data.totalBreaks} break(s) in the last 90 days.',
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(width: 16),
          pw.Expanded(
            child: _buildSectionBox(
              fonts,
              '🧠 Mood Analytics',
              _C.emerald,
              _C.emeraldPale,
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _moodRing(fonts, data.avgMood7Days, size: 78),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _statRow(
                            fonts,
                            '7d Avg',
                            hasMoodData
                                ? '${data.avgMood7Days.toStringAsFixed(1)}/10 ${_moodEmoji(data.avgMood7Days)}'
                                : '0.0/10 (unlogged)',
                            _C.emerald,
                          ),
                          _statRow(
                            fonts,
                            '30d Avg',
                            '${data.avgMood30Days.toStringAsFixed(1)}/10',
                            _C.teal,
                          ),
                          _statRow(fonts, 'Trend', data.moodTrend, _C.sapphire),
                          if (hasMoodData)
                            _statRow(
                              fonts,
                              'Entries',
                              '${moodValues.length}',
                              _C.goldDark,
                            ),
                        ],
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  if (hasMoodData) ...[
                    pw.Text(
                      'MOOD DISTRIBUTION',
                      style: pw.TextStyle(
                        font: fonts['bold'],
                        fontSize: 7,
                        color: _C.textMist,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    _moodDistributionSection(fonts, data.moodFrequency),
                  ] else
                    _statFooter(
                      fonts,
                      'No mood entries yet — log today\'s mood to start tracking.',
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 14),

      // Burnout Risk Indicator
      _burnoutIndicator(
        fonts,
        burnoutRisk,
        burnoutLabel,
        burnoutColor,
        width: 490,
      ),
      pw.SizedBox(height: 14),

      // Mood History Line Chart (if data exists)
      if (hasMoodData) ...[
        _buildSectionBox(
          fonts,
          '📈 Mood History Trend',
          _C.emerald,
          _C.emeraldPale,
          pw.Column(
            children: [
              pw.Row(
                children: [
                  pw.Container(width: 10, height: 2, color: _C.emerald),
                  pw.SizedBox(width: 4),
                  pw.Text(
                    'Mood (1–10) per entry',
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 7,
                      color: _C.textSlate,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              _moodLineChart(moodValues, fonts, width: 490, height: 100),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  _miniChip(
                    fonts,
                    'Peak: ${moodValues.reduce(math.max).toStringAsFixed(1)}/10 ${_moodEmoji(moodValues.reduce(math.max))}',
                    _C.emerald,
                    _C.emeraldPale,
                  ),
                  _miniChip(
                    fonts,
                    'Low: ${moodValues.reduce(math.min).toStringAsFixed(1)}/10 ${_moodEmoji(moodValues.reduce(math.min))}',
                    _C.coral,
                    _C.coralPale,
                  ),
                  _miniChip(
                    fonts,
                    'Entries: ${moodValues.length}',
                    _C.sapphire,
                    _C.sapphirePale,
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),
      ],

      _explanationPanel(fonts, data, burnoutRisk, burnoutLabel),
    ];
  }

  // ------------------------------------------------------------------
  // MOOD EMOJI
  // ------------------------------------------------------------------
  static String _moodEmoji(double v) {
    if (v <= 0) return '';
    if (v >= 9) return '🤩';
    if (v >= 7.5) return '😄';
    if (v >= 6) return '😊';
    if (v >= 4.5) return '😐';
    if (v >= 3) return '😔';
    return '⚡';
  }

  // ------------------------------------------------------------------
  // STREAK RING
  // ------------------------------------------------------------------
  static pw.Widget _streakRing(
    Map<String, pw.Font> fonts,
    int current,
    int longest,
    double pct, {
    double size = 80,
  }) {
    return pw.SizedBox(
      width: size,
      height: size,
      child: pw.Stack(
        alignment: pw.Alignment.center,
        children: [
          pw.CustomPaint(
            size: PdfPoint(size, size),
            painter: (canvas, sz) {
              final cx = sz.x / 2;
              final cy = sz.y / 2;
              final r = sz.x / 2 - 4;
              // Background
              canvas.setStrokeColor(_C.progressBg);
              canvas.setLineWidth(6);
              canvas.drawEllipse(cx, cy, r, r);
              canvas.strokePath();

              // Progress
              if (pct > 0) {
                canvas.setStrokeColor(_C.goldBright);
                canvas.setLineWidth(6);
                final maxAngle = (pct / 100).clamp(0.0, 1.0) * math.pi * 2;
                final segments = (pct * 0.6).clamp(1, 120).toInt();
                canvas.moveTo(cx, cy + r);
                for (int i = 1; i <= segments; i++) {
                  final a = (i / segments) * maxAngle;
                  canvas.lineTo(cx + math.sin(a) * r, cy + math.cos(a) * r);
                }
                canvas.strokePath();
              }
            },
          ),
          pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Text(
                '$current',
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 18,
                  color: _C.goldBright,
                ),
              ),
              pw.Text(
                'days',
                style: pw.TextStyle(
                  font: fonts['regular'],
                  fontSize: 7,
                  color: _C.textMist,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // MOOD RING
  // ------------------------------------------------------------------
  static pw.Widget _moodRing(
    Map<String, pw.Font> fonts,
    double value, {
    double size = 80,
  }) {
    final pct = (value / 10 * 100).clamp(0.0, 100.0);
    final color = _moodColor(value);

    return pw.SizedBox(
      width: size,
      height: size,
      child: pw.Stack(
        alignment: pw.Alignment.center,
        children: [
          pw.CustomPaint(
            size: PdfPoint(size, size),
            painter: (canvas, sz) {
              final cx = sz.x / 2;
              final cy = sz.y / 2;
              final r = sz.x / 2 - 4;
              canvas.setStrokeColor(_C.progressBg);
              canvas.setLineWidth(6);
              canvas.drawEllipse(cx, cy, r, r);
              canvas.strokePath();

              if (pct > 0) {
                canvas.setStrokeColor(color);
                canvas.setLineWidth(6);
                final maxAngle = (pct / 100).clamp(0.0, 1.0) * math.pi * 2;
                final segments = (pct * 0.6).clamp(1, 120).toInt();
                canvas.moveTo(cx, cy + r);
                for (int i = 1; i <= segments; i++) {
                  final a = (i / segments) * maxAngle;
                  canvas.lineTo(cx + math.sin(a) * r, cy + math.cos(a) * r);
                }
                canvas.strokePath();
              }
            },
          ),
          pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Text(
                value.toStringAsFixed(1),
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 15,
                  color: color,
                ),
              ),
              pw.Text(
                '${_moodEmoji(value)}  / 10',
                style: pw.TextStyle(
                  font: fonts['regular'],
                  fontSize: 7,
                  color: _C.textMist,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // STAT ROW
  // ------------------------------------------------------------------
  static pw.Widget _statRow(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    PdfColor color,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              font: fonts['regular'],
              fontSize: 8,
              color: _C.textMist,
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Text(
            value,
            style: pw.TextStyle(font: fonts['bold'], fontSize: 8, color: color),
          ),
        ],
      ),
    );
  }

  // A small footer line used to fill day_feedback_card space with a useful note,
  // instead of leaving dead whitespace under the main content.
  static pw.Widget _statFooter(Map<String, pw.Font> fonts, String note) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _C.divider, width: 0.75)),
      ),
      child: pw.Text(
        note,
        style: pw.TextStyle(
          font: fonts['italic'],
          fontSize: 7,
          color: _C.textSlate,
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // MILESTONE BAR — sized to fit the day_feedback_card it lives in, instead of
  // a fixed 450pt bar inside a ~220pt column. Uses an explicit pixel
  // width for the fill (proven reliable in this pdf package, unlike
  // Expanded/flex tricks — see _burnoutIndicator below).
  // ------------------------------------------------------------------
  static pw.Widget _milestoneBar(
    Map<String, pw.Font> fonts,
    int current,
    List<int> milestones, {
    double width = 210,
  }) {
    final maxMilestone = milestones.last;
    final pct = (current / maxMilestone * 100).clamp(0.0, 100.0);

    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.SizedBox(
        width: width,
        height: 18,
        child: pw.Stack(
          children: [
            pw.Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: pw.Container(
                height: 6,
                decoration: pw.BoxDecoration(
                  color: _C.progressBg,
                  borderRadius: pw.BorderRadius.circular(3),
                ),
              ),
            ),
            pw.Positioned(
              top: 6,
              left: 0,
              child: pw.Container(
                width: (pct / 100) * width,
                height: 6,
                decoration: pw.BoxDecoration(
                  borderRadius: pw.BorderRadius.circular(3),
                  gradient: pw.LinearGradient(
                    colors: [_C.goldDark, _C.goldBright],
                  ),
                ),
              ),
            ),
            // Milestone markers
            ...milestones.where((m) => m <= maxMilestone).map((m) {
              final x = (m / maxMilestone) * width;
              final achieved = current >= m;
              return pw.Positioned(
                left: (x - 8).clamp(0.0, width - 16),
                top: 0,
                child: pw.Container(
                  width: 16,
                  height: 12,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    color: achieved ? _C.goldBright : PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(3),
                    border: pw.Border.all(
                      color: achieved ? _C.goldDark : _C.textMist,
                      width: 0.6,
                    ),
                  ),
                  child: pw.Text(
                    '${m}d',
                    style: pw.TextStyle(
                      font: fonts['bold'],
                      fontSize: 5,
                      color: achieved ? _C.navy : _C.textMist,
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
  // MOOD DISTRIBUTION — donut + color-matched legend, filling the
  // available day_feedback_card width instead of a cramped centered cluster.
  // ------------------------------------------------------------------
  static pw.Widget _moodDistributionSection(
    Map<String, pw.Font> fonts,
    Map<String, int> freq,
  ) {
    if (freq.isEmpty) return pw.SizedBox.shrink();

    final entries = freq.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final colors = [
      _C.emerald,
      _C.sapphire,
      _C.gold,
      _C.coral,
      _C.teal,
      _C.textMist,
    ];
    final total = entries.fold(0, (sum, e) => sum + e.value);
    final shown = entries.take(5).toList();

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(
          width: 54,
          height: 54,
          child: pw.CustomPaint(
            size: const PdfPoint(54, 54),
            painter: (canvas, size) {
              final center = PdfPoint(size.x / 2, size.y / 2);
              final radius = size.x / 2;
              final innerRadius = radius * 0.55;
              double startAngle = -math.pi / 2;
              for (int i = 0; i < entries.length; i++) {
                if (entries[i].value <= 0) continue;
                final pctShare = entries[i].value / total;
                final sweep = pctShare * math.pi * 2;
                canvas.setFillColor(colors[i % colors.length]);
                final steps = (sweep * 10).clamp(1, 50).toInt();
                canvas.moveTo(
                  center.x + math.cos(startAngle) * innerRadius,
                  center.y + math.sin(startAngle) * innerRadius,
                );
                for (int j = 0; j <= steps; j++) {
                  final a = startAngle + (j / steps) * sweep;
                  canvas.lineTo(
                    center.x + math.cos(a) * radius,
                    center.y + math.sin(a) * radius,
                  );
                }
                for (int j = steps; j >= 0; j--) {
                  final a = startAngle + (j / steps) * sweep;
                  canvas.lineTo(
                    center.x + math.cos(a) * innerRadius,
                    center.y + math.sin(a) * innerRadius,
                  );
                }
                canvas.closePath();
                canvas.fillPath();
                startAngle += sweep;
              }
            },
          ),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: List.generate(shown.length, (i) {
              final pctShare = total > 0
                  ? (shown[i].value / total * 100).round()
                  : 0;
              return pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Row(
                      children: [
                        pw.Container(
                          width: 7,
                          height: 7,
                          decoration: pw.BoxDecoration(
                            color: colors[i % colors.length],
                            shape: pw.BoxShape.circle,
                          ),
                        ),
                        pw.SizedBox(width: 5),
                        pw.Text(
                          shown[i].key,
                          style: pw.TextStyle(
                            font: fonts['regular'],
                            fontSize: 7.5,
                            color: _C.textSlate,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      '$pctShare%',
                      style: pw.TextStyle(
                        font: fonts['bold'],
                        fontSize: 7.5,
                        color: colors[i % colors.length],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------
  // MOOD LINE CHART — consistent top-left coordinate math, flipped
  // once at paint time, matching the rest of the report.
  // ------------------------------------------------------------------
  static pw.Widget _moodLineChart(
    List<double> values,
    Map<String, pw.Font> fonts, {
    double width = 480,
    double height = 110,
  }) {
    if (values.isEmpty || values.every((v) => v == 0)) {
      return pw.Container(
        height: height,
        alignment: pw.Alignment.center,
        child: pw.Text(
          'No mood data',
          style: pw.TextStyle(
            font: fonts['italic'],
            fontSize: 8,
            color: _C.textMist,
          ),
        ),
      );
    }
    const leftPad = 22.0;
    const rightPad = 4.0;
    const topPad = 6.0;
    const bottomPad = 4.0;
    final plotW = width - leftPad - rightPad;
    final plotH = height - topPad - bottomPad;
    final n = values.length;
    final stepX = n > 1 ? plotW / (n - 1) : 0.0;

    final localXs = List<double>.generate(n, (i) => i * stepX);
    final ysTopLeft = List<double>.generate(
      n,
      (i) => plotH - (values[i] / 10) * plotH,
    );

    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(
        children: [
          // Y-axis labels (own top-left space, no flip needed)
          ...[10, 8, 6, 4, 2].map((label) {
            final ty = topPad + plotH - (label / 10) * plotH;
            return pw.Positioned(
              left: 0,
              top: ty - 4,
              child: pw.SizedBox(
                width: leftPad - 4,
                child: pw.Text(
                  '$label',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    font: fonts['regular'],
                    fontSize: 6,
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

                // Grid
                canvas.setStrokeColor(_C.divider);
                canvas.setLineWidth(0.5);
                for (final label in [10, 8, 6, 4, 2]) {
                  final ty = plotH - (label / 10) * plotH;
                  canvas.moveTo(0, toCanvasY(ty));
                  canvas.lineTo(plotW, toCanvasY(ty));
                  canvas.strokePath();
                }

                // Line
                canvas.setStrokeColor(_C.emerald);
                canvas.setLineWidth(2);
                canvas.moveTo(localXs.first, toCanvasY(ysTopLeft.first));
                for (int i = 1; i < n; i++) {
                  canvas.lineTo(localXs[i], toCanvasY(ysTopLeft[i]));
                }
                canvas.strokePath();

                // Points
                for (int i = 0; i < n; i++) {
                  final cx = localXs[i];
                  final cy = toCanvasY(ysTopLeft[i]);
                  canvas.setFillColor(PdfColors.white);
                  canvas.drawEllipse(cx, cy, 2.6, 2.6);
                  canvas.fillPath();
                  canvas.setStrokeColor(_C.emerald);
                  canvas.setLineWidth(1.2);
                  canvas.drawEllipse(cx, cy, 2.6, 2.6);
                  canvas.strokePath();
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // BURNOUT INDICATOR — rebuilt using the SAME explicit-pixel-width
  // fill pattern as the milestone bar (proven to render correctly),
  // instead of the double.infinity / giant-flex tricks that produced
  // an always-full bar regardless of the real risk %.
  // ------------------------------------------------------------------
  static pw.Widget _burnoutIndicator(
    Map<String, pw.Font> fonts,
    double risk,
    String label,
    PdfColor color, {
    double width = 490,
  }) {
    final pct = risk.clamp(0.0, 100.0);
    final fillWidth = (pct / 100) * width;

    return pw.SizedBox(
      width: width,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Text(
                '⚡ Burnout Risk: ',
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 9,
                  color: _C.navy,
                ),
              ),
              pw.Text(
                label,
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 9,
                  color: color,
                ),
              ),
              pw.Spacer(),
              pw.Text(
                '${pct.toInt()}%',
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 9,
                  color: color,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.SizedBox(
            width: width,
            height: 7,
            child: pw.Stack(
              children: [
                pw.Container(
                  width: width,
                  height: 7,
                  decoration: pw.BoxDecoration(
                    color: _C.progressBg,
                    borderRadius: pw.BorderRadius.circular(3.5),
                  ),
                ),
                pw.Container(
                  width: fillWidth,
                  height: 7,
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(3.5),
                    gradient: pw.LinearGradient(
                      colors: [color, color.lighten(0.3)],
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            _getBurnoutTip(risk),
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
  // MINI CHIP
  // ------------------------------------------------------------------
  static pw.Widget _miniChip(
    Map<String, pw.Font> fonts,
    String text,
    PdfColor color,
    PdfColor bgColor,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: pw.BoxDecoration(
        color: bgColor,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: color, width: 0.5),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(font: fonts['regular'], fontSize: 7, color: color),
      ),
    );
  }

  // ------------------------------------------------------------------

  // ------------------------------------------------------------------
  // EXPLANATION PANEL
  // ------------------------------------------------------------------
  static pw.Widget _explanationPanel(
    Map<String, pw.Font> fonts,
    StreaksMoodData data,
    double risk,
    String riskLabel,
  ) {
    String moodInsight = data.avgMood7Days > data.avgMood30Days
        ? 'Your mood is currently higher than your 30‑day average. This indicates positive momentum.'
        : data.avgMood7Days < data.avgMood30Days
        ? 'Your mood recently dipped below your 30‑day average. Check your workload and stress levels.'
        : 'Your mood is incredibly stable, matching your 30‑day average.';

    String streakInsight = data.currentStreak > 0
        ? 'You have a ${data.currentStreak}‑day streak going. The goal is not perfection, but to keep showing up.'
        : 'Your streak is at 0. Remember that a new streak starts with just one small task today.';

    String correlation = _getCorrelationInsight(data);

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
                '📊 STREAKS & MOOD INSIGHTS',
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
                  color: _C.goldLight,
                  borderRadius: pw.BorderRadius.circular(4),
                  border: pw.Border.all(color: _C.goldDark, width: 0.5),
                ),
                child: pw.Text(
                  '⚡ AI WELLBEING AUDIT',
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
          _explainRow(fonts, '🔥 Streak Health:', streakInsight),
          _explainRow(
            fonts,
            '🧠 Mood Baseline:',
            '30-day average mood stands at ${data.avgMood30Days.toStringAsFixed(1)}/10. $moodInsight',
          ),
          _explainRow(fonts, '📉 Correlation:', correlation),
          _explainRow(
            fonts,
            '⚡ Burnout Assessment:',
            'Risk level: $riskLabel. ${risk >= 70 ? 'High exhaustion markers. Prioritize physical recovery immediately.' : (risk >= 40 ? 'Moderate tension detected. Modulate cognitive demands.' : 'Optimal wellbeing zone. High mental resilience.')}',
            textColor: risk >= 70
                ? _C.danger
                : (risk >= 40 ? _C.coral : _C.emerald),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFFDFBF7),
              border: pw.Border(
                left: pw.BorderSide(color: _C.gold, width: 3.5),
              ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '⚡ ',
                  style: pw.TextStyle(
                    fontFallback: [fonts['emoji']!, fonts['fallback']!],
                    fontSize: 8.5,
                    color: _C.goldDark,
                  ),
                ),
                pw.Expanded(
                  child: pw.RichText(
                    text: pw.TextSpan(
                      children: [
                        pw.TextSpan(
                          text: 'Strategic Directive: ',
                          style: pw.TextStyle(
                            font: fonts['bold'],
                            fontSize: 8,
                            color: _C.goldDark,
                          ),
                        ),
                        pw.TextSpan(
                          text:
                              'Never miss two consecutive days. A one-day pause is deliberate recovery; a two-day lapse is the genesis of a new counter-habit.',
                          style: pw.TextStyle(
                            font: fonts['regular'],
                            fontSize: 8,
                            color: _C.navy,
                            lineSpacing: 1.6,
                          ),
                        ),
                      ],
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
    String text, {
    PdfColor? textColor,
  }) {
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
                color: textColor ?? _C.textSlate,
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
      padding: const pw.EdgeInsets.all(12),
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
          pw.SizedBox(height: 8),
          content,
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // BURNOUT HELPERS
  // ------------------------------------------------------------------
  static double _calculateBurnoutRisk(StreaksMoodData data) {
    // Combine: long streak + dropping mood + high breaks = higher risk
    double risk = 0.0;
    if (data.currentStreak > 20) {
      risk += 30;
    } else if (data.currentStreak > 10) {
      risk += 15;
    }

    if (data.avgMood7Days < data.avgMood30Days - 1.0) {
      risk += 30;
    } else if (data.avgMood7Days < data.avgMood30Days - 0.5) {
      risk += 15;
    }

    if (data.totalBreaks > 10) {
      risk += 20;
    } else if (data.totalBreaks > 5) {
      risk += 10;
    }

    return risk.clamp(0.0, 100.0);
  }

  static PdfColor _getBurnoutColor(double risk) {
    if (risk >= 70) return _C.danger;
    if (risk >= 40) return _C.coral;
    return _C.sapphire;
  }

  static String _getBurnoutLabel(double risk) {
    if (risk >= 70) return '⚡ High - Take a break';
    if (risk >= 40) return '⚡ Moderate - Monitor';
    return '✅ Low - Healthy';
  }

  static String _getBurnoutTip(double risk) {
    if (risk >= 70) {
      return 'High risk: Schedule a rest day, reduce task load, and prioritize sleep.';
    }
    if (risk >= 40) {
      return 'Moderate risk: Ensure you\'re taking regular breaks and varying task types.';
    }
    return 'Low risk: You\'re in a healthy zone. Maintain balance and keep going!';
  }

  static PdfColor _moodColor(double value) {
    if (value >= 8) return PdfColor.fromInt(0xFF43E97B);
    if (value >= 6) return PdfColor.fromInt(0xFF4FACFE);
    if (value >= 4) return PdfColor.fromInt(0xFFFFD54F);
    if (value >= 2) return PdfColor.fromInt(0xFFFFA726);
    return PdfColor.fromInt(0xFFFF6B6B);
  }

  static String _getCorrelationInsight(StreaksMoodData data) {
    final highStreak = data.currentStreak > 10;
    final highMood = data.avgMood7Days > 6;

    if (highStreak && highMood) {
      return 'Your high streak coincides with great mood. This positive cycle reinforces consistency.';
    } else if (highStreak && !highMood) {
      return 'You\'re consistent but mood is low. Consider varying your tasks to maintain engagement.';
    } else if (!highStreak && highMood) {
      return 'You feel good but have a short streak. Start small – one task today builds momentum.';
    } else {
      return 'Both streak and mood need attention. Start with a single small win today.';
    }
  }
}

// ----------------------------------------------------------------------
// COLOR PALETTE
// ----------------------------------------------------------------------
class _C {
  static const navy = PdfColor.fromInt(0xFF1E2A3E);
  static const gold = PdfColor.fromInt(0xFFD4A843);
  static const goldBright = PdfColor.fromInt(0xFFFFD166);
  static const goldDark = PdfColor.fromInt(0xFFAA7C2A);
  static const goldLight = PdfColor.fromInt(0xFFFEF3C7);
  static const sapphire = PdfColor.fromInt(0xFF2563EB);
  static const emerald = PdfColor.fromInt(0xFF059669);
  static const emeraldPale = PdfColor.fromInt(0xFFD1FAE5);
  static const teal = PdfColor.fromInt(0xFF0D9488);
  static const coral = PdfColor.fromInt(0xFFEA580C);
  static const coralPale = PdfColor.fromInt(0xFFFFEDD5);
  static const danger = PdfColor.fromInt(0xFFE11D48);
  static const sapphirePale = PdfColor.fromInt(0xFFDBEAFE);
  static const textSlate = PdfColor.fromInt(0xFF4A5568);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
  static const progressBg = PdfColor.fromInt(0xFFE2E8F0);
  static const divider = PdfColor.fromInt(0xFFE2E8F0);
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
