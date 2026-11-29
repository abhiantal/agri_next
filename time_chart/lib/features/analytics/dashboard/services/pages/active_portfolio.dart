// active_portfolio.dart
// Premium Active Portfolio with grouped items, urgency indicators, and balance gauge.

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL (Matches JSON)
// ----------------------------------------------------------------------
class PortfolioItem {
  final String title;
  final String type;
  final double progress;
  final String priority;
  final bool isOverdue;
  final DateTime? dueDate;

  PortfolioItem({
    required this.title,
    required this.type,
    required this.progress,
    this.priority = 'medium',
    this.isOverdue = false,
    this.dueDate,
  });
}

class ActivePortfolioData {
  final List<PortfolioItem> items;
  final int activeGoalsCount;
  final int activeDayTasksCount;
  final int activeWeekTasksCount;
  final int activeBucketsCount;

  ActivePortfolioData({
    required this.items,
    required this.activeGoalsCount,
    required this.activeDayTasksCount,
    required this.activeWeekTasksCount,
    required this.activeBucketsCount,
  });

  factory ActivePortfolioData.fromJson(Map<String, dynamic> json) {
    final activeItemsRaw = json['active_items'] ?? {};

    List<PortfolioItem> parseList(String key, String type) {
      final listRaw = activeItemsRaw[key];
      final List<PortfolioItem> result = [];
      if (listRaw is Map && listRaw['items'] is List) {
        for (var i in listRaw['items']) {
          if (i is Map) {
            result.add(
              PortfolioItem(
                title: i['title'] as String? ?? 'Untitled',
                type: type,
                progress: (i['progress'] as num?)?.toDouble() ?? 0.0,
                priority: i['priority'] as String? ?? 'medium',
                isOverdue: i['is_overdue'] == true,
                dueDate: DateTime.tryParse(
                  (i['endinge_date'] ?? i['ending_date'] ?? i['time_end'] ?? '')
                      .toString(),
                ),
              ),
            );
          }
        }
      } else if (listRaw is List) {
        for (var i in listRaw) {
          if (i is Map) {
            result.add(
              PortfolioItem(
                title: i['title'] as String? ?? 'Untitled',
                type: type,
                progress: (i['progress'] as num?)?.toDouble() ?? 0.0,
                priority: i['priority'] as String? ?? 'medium',
                isOverdue: i['is_overdue'] == true,
                dueDate: DateTime.tryParse(
                  (i['endinge_date'] ?? i['ending_date'] ?? i['time_end'] ?? '')
                      .toString(),
                ),
              ),
            );
          }
        }
      }
      return result;
    }

    final goals = parseList('active_long_goals', 'Goal');
    final dayTasks = parseList('active_day_tasks', 'Daily');
    final weekTasks = parseList('active_week_tasks', 'Weekly');
    final buckets = parseList('active_buckets', 'Bucket');

    // Combine with explicit type mapping
    final allItems = [...goals, ...dayTasks, ...weekTasks, ...buckets];

    return ActivePortfolioData(
      items: allItems,
      activeGoalsCount: goals.length,
      activeDayTasksCount: dayTasks.length,
      activeWeekTasksCount: weekTasks.length,
      activeBucketsCount: buckets.length,
    );
  }
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class ActivePortfolioService {
  ActivePortfolioService._();

  static List<pw.Widget> buildContent(
    Map<String, pw.Font> fonts,
    Map<String, dynamic> jsonData,
    String userName,
  ) {
    final data = ActivePortfolioData.fromJson(jsonData);
    return _buildPage(fonts, data, userName);
  }

  static List<pw.Widget> _buildPage(
    Map<String, pw.Font> fonts,
    ActivePortfolioData data,
    String userName,
  ) {
    // Group items by type
    final grouped = <String, List<PortfolioItem>>{
      'Daily': [],
      'Weekly': [],
      'Goal': [],
      'Bucket': [],
    };
    for (var item in data.items) {
      if (grouped.containsKey(item.type)) {
        grouped[item.type]!.add(item);
      } else {
        grouped['Daily']!.add(item); // fallback
      }
    }

    // Compute workload balance percentages
    final total = data.items.length;
    final dailyPct = total > 0 ? (data.activeDayTasksCount / total * 100) : 0;
    final weeklyPct = total > 0 ? (data.activeWeekTasksCount / total * 100) : 0;
    final goalPct = total > 0 ? (data.activeGoalsCount / total * 100) : 0;
    final bucketPct = total > 0 ? (data.activeBucketsCount / total * 100) : 0;

    // Identify overdue items
    final overdueCount = data.items.where((i) => i.isOverdue).length;

    return [
      _header(fonts, 'ACTIVE PORTFOLIO', userName),
      pw.SizedBox(height: 10),

      // Metric cards (counts)
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
        children: [
          _metricCard(
            fonts,
            '🎯 Goals',
            '${data.activeGoalsCount}',
            _C.emerald,
          ),
          _metricCard(
            fonts,
            '📌 Daily',
            '${data.activeDayTasksCount}',
            _C.goldDark,
          ),
          _metricCard(
            fonts,
            '📅 Weekly',
            '${data.activeWeekTasksCount}',
            _C.sapphire,
          ),
          _metricCard(
            fonts,
            '🧳 Bucket',
            '${data.activeBucketsCount}',
            _C.teal,
          ),
        ],
      ),
      pw.SizedBox(height: 8),

      // Workload Balance Gauge (horizontal bar)
      _workloadBalance(
        fonts,
        dailyPct.toDouble(),
        weeklyPct.toDouble(),
        goalPct.toDouble(),
        bucketPct.toDouble(),
      ),
      pw.SizedBox(height: 8),

      if (data.items.isEmpty)
        pw.Container(
          padding: const pw.EdgeInsets.all(24),
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: _C.divider),
          ),
          child: pw.Text(
            'No active items found.',
            style: pw.TextStyle(
              font: fonts['italic'],
              fontSize: 10,
              color: _C.textMist,
            ),
          ),
        )
      else
        ...grouped.entries.map((entry) {
          final type = entry.key;
          final items = entry.value;
          if (items.isEmpty) return pw.SizedBox.shrink();
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(height: 4),
              pw.Text(
                '$type (${items.length})',
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 10,
                  color: _C.navyLight,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Table(
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(1),
                  3: const pw.FlexColumnWidth(2),
                },
                children: [
                  // Header
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: _C.navyMid,
                      borderRadius: const pw.BorderRadius.vertical(
                        top: pw.Radius.circular(4),
                      ),
                    ),
                    children: [
                      _tableHeader(fonts, 'Item'),
                      _tableHeader(fonts, 'Priority'),
                      _tableHeader(fonts, 'Status'),
                      _tableHeader(fonts, 'Progress'),
                    ],
                  ),
                  // Rows
                  ...items.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final item = entry.value;
                    final name = item.title.length > 30
                        ? '${item.title.substring(0, 27)}...'
                        : item.title;
                    final pct = item.progress;

                    // Color for urgency
                    PdfColor urgencyColor;
                    String statusLabel;
                    if (item.isOverdue) {
                      urgencyColor = _C.danger;
                      statusLabel = '⚡ Overdue';
                    } else if (pct >= 80) {
                      urgencyColor = _C.emerald;
                      statusLabel = '🏁 Near done';
                    } else if (pct >= 50) {
                      urgencyColor = _C.sapphire;
                      statusLabel = '⏳ In progress';
                    } else {
                      urgencyColor = _C.gold;
                      statusLabel = '🔄 Started';
                    }

                    // Priority color
                    PdfColor priorityColor;
                    switch (item.priority.toLowerCase()) {
                      case 'high':
                        priorityColor = _C.coral;
                        break;
                      case 'medium':
                        priorityColor = _C.gold;
                        break;
                      case 'low':
                        priorityColor = _C.emerald;
                        break;
                      default:
                        priorityColor = _C.textMist;
                    }

                    return pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: idx % 2 == 0 ? _C.chipBg : _C.pageWarm,
                        border: pw.Border(
                          bottom: pw.BorderSide(color: _C.divider),
                        ),
                      ),
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            name,
                            style: pw.TextStyle(
                              font: fonts['regular'],
                              fontSize: 8,
                              color: _C.textInk,
                            ),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            decoration: pw.BoxDecoration(
                              color: PdfColor(
                                priorityColor.red,
                                priorityColor.green,
                                priorityColor.blue,
                                0.2,
                              ),
                              borderRadius: pw.BorderRadius.circular(4),
                            ),
                            child: pw.Text(
                              item.priority.toUpperCase(),
                              style: pw.TextStyle(
                                font: fonts['bold'],
                                fontSize: 7,
                                color: priorityColor,
                              ),
                            ),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            statusLabel,
                            style: pw.TextStyle(
                              font: fonts['regular'],
                              fontSize: 7,
                              color: urgencyColor,
                            ),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Row(
                            children: [
                              _progressBar(
                                pct,
                                urgencyColor,
                                width: 50,
                                height: 4,
                              ),
                              pw.SizedBox(width: 4),
                              pw.Text(
                                '${pct.toInt()}%',
                                style: pw.TextStyle(
                                  font: fonts['bold'],
                                  fontSize: 7,
                                  color: _C.navyLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ],
          );
        }),

      pw.SizedBox(height: 8),
      if (overdueCount > 0)
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: PdfColor(
              _C.danger.red,
              _C.danger.green,
              _C.danger.blue,
              0.1,
            ),
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: _C.danger, width: 1),
          ),
          child: pw.Text(
            '⚡ $overdueCount item(s) are overdue. Prioritize these immediately.',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 8,
              color: _C.danger,
            ),
          ),
        ),

      _explanationPanel(fonts, data, overdueCount),
    ];
  }

  // ------------------------------------------------------------------
  // WORKLOAD BALANCE GAUGE
  // ------------------------------------------------------------------
  static pw.Widget _workloadBalance(
    Map<String, pw.Font> fonts,
    double daily,
    double weekly,
    double goal,
    double bucket,
  ) {
    final segments = [
      {'label': 'Daily', 'pct': daily, 'color': _C.goldDark},
      {'label': 'Weekly', 'pct': weekly, 'color': _C.sapphire},
      {'label': 'Goals', 'pct': goal, 'color': _C.emerald},
      {'label': 'Bucket', 'pct': bucket, 'color': _C.teal},
    ];

    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _C.divider),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '⚖ Workload Balance',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 10,
              color: _C.navy,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            children: segments.where((s) => (s['pct'] as double) > 0).map((s) {
              final flexVal = (s['pct'] as double).round().clamp(1, 100);
              return pw.Expanded(
                flex: flexVal,
                child: pw.Container(
                  height: 8,
                  color: s['color'] as PdfColor,
                  margin: const pw.EdgeInsets.symmetric(horizontal: 1),
                ),
              );
            }).toList(),
          ),
          pw.SizedBox(height: 4),
          pw.Wrap(
            spacing: 8,
            children: segments.map((s) {
              final pct = s['pct'] as double;
              return pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Container(
                    width: 8,
                    height: 8,
                    color: s['color'] as PdfColor,
                  ),
                  pw.SizedBox(width: 4),
                  pw.Text(
                    '${s['label']} ${pct.toInt()}%',
                    style: pw.TextStyle(
                      font: fonts['regular'],
                      fontSize: 7,
                      color: _C.textSlate,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // EXPLANATION PANEL
  // ------------------------------------------------------------------
  static pw.Widget _explanationPanel(
    Map<String, pw.Font> fonts,
    ActivePortfolioData data,
    int overdueCount,
  ) {
    final total = data.items.length;
    final completedEstimate = data.items.where((i) => i.progress >= 80).length;
    final startedEstimate = data.items
        .where((i) => i.progress > 0 && i.progress < 80)
        .length;
    final notStarted = data.items.where((i) => i.progress == 0).length;

    final shortTerm = data.activeDayTasksCount + data.activeWeekTasksCount;
    final longTerm = data.activeGoalsCount + data.activeBucketsCount;

    final String balanceNote;
    if (total == 0) {
      balanceNote =
          'No active items currently tracked. Allocate new commitments to generate forward momentum.';
    } else if (longTerm == 0) {
      balanceNote =
          'Portfolio is 100% tactical (${data.activeDayTasksCount} daily, ${data.activeWeekTasksCount} weekly). Introduce a strategic goal to build long-term leverage.';
    } else {
      balanceNote =
          'Well-balanced: $shortTerm tactical items (${data.activeDayTasksCount} daily, ${data.activeWeekTasksCount} weekly) aligned with $longTerm strategic commitments (${data.activeGoalsCount} goals, ${data.activeBucketsCount} buckets).';
    }

    final String velocityNote;
    if (total == 0) {
      velocityNote = 'Pipeline is clear and ready for task allocation.';
    } else if (completedEstimate > 0) {
      velocityNote =
          '$completedEstimate item(s) near completion (≥80%), $startedEstimate in active progress, $notStarted pending. Finalizing near-complete items will quickly free mental bandwidth.';
    } else {
      velocityNote =
          '$startedEstimate item(s) underway, $notStarted pending initiation. Focus on advancing primary items past the 50% threshold.';
    }

    final String cognitiveNote = total > 10
        ? 'High concurrent load ($total items). Risk of context-switching friction—batch related work together.'
        : (total >= 5
              ? 'Moderate workload ($total items). Maintain structured focus blocks to preserve execution depth.'
              : 'Focused active workload ($total items). Clear bandwidth for deep execution.');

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
                '📊 PORTFOLIO INSIGHTS',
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
                  '⚡ AI VELOCITY AUDIT',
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
          _explainRow(fonts, '📦 Pipeline Velocity:', velocityNote),
          _explainRow(
            fonts,
            '🚦 Overdue Status:',
            overdueCount > 0
                ? '$overdueCount item(s) are overdue. Triage these immediately to prevent score and streak penalties.'
                : 'Zero overdue items. Execution latency is optimal with high delivery punctuality.',
            textColor: overdueCount > 0 ? _C.danger : _C.emerald,
          ),
          _explainRow(fonts, '⚖ Strategic Balance:', balanceNote),
          _explainRow(fonts, '🧠 Bandwidth & Focus:', cognitiveNote),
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
                    'Strategic Tip: Close out near-complete items (≥80%) first to trigger the Zeigarnik effect and free up mental energy for demanding priorities.',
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
    String text, {
    PdfColor? textColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 100,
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
  // REUSABLE UI COMPONENTS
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

  static pw.Widget _metricCard(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    PdfColor color,
  ) {
    return pw.Container(
      width: 90,
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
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
              fontSize: 20,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _tableHeader(Map<String, pw.Font> fonts, String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          font: fonts['bold'],
          fontSize: 8,
          color: _C.goldBright,
        ),
      ),
    );
  }

  static pw.Widget _progressBar(
    double pct,
    PdfColor color, {
    double width = 80,
    double height = 6,
  }) {
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.CustomPaint(
        painter: (canvas, size) {
          canvas.setFillColor(_C.progressBg);
          canvas.drawRect(0, 0, size.x, size.y);
          canvas.fillPath();
          canvas.setFillColor(color);
          canvas.drawRect(0, 0, size.x * (pct / 100).clamp(0.0, 1.0), size.y);
          canvas.fillPath();
        },
      ),
    );
  }
}

// ----------------------------------------------------------------------
// COLOR PALETTE
// ----------------------------------------------------------------------
class _C {
  static const navy = PdfColor.fromInt(0xFF1E2A3E);
  static const navyLight = PdfColor.fromInt(0xFF3B4E68);
  static const navyMid = PdfColor.fromInt(0xFF2C3E50);
  static const gold = PdfColor.fromInt(0xFFD4A843);
  static const goldBright = PdfColor.fromInt(0xFFFFD166);
  static const goldDark = PdfColor.fromInt(0xFFAA7C2A);
  static const goldPale = PdfColor.fromInt(0xFFFDF6E3);
  static const pageWarm = PdfColor.fromInt(0xFFF5F0E8);
  static const chipBg = PdfColor.fromInt(0xFFFFFFFF);
  static const sapphire = PdfColor.fromInt(0xFF2563EB);
  static const emerald = PdfColor.fromInt(0xFF059669);
  static const teal = PdfColor.fromInt(0xFF0D9488);
  static const coral = PdfColor.fromInt(0xFFEA580C);
  static const danger = PdfColor.fromInt(0xFFE11D48);
  static const textSlate = PdfColor.fromInt(0xFF4A5568);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
  static const textInk = PdfColor.fromInt(0xFF1A202C);
  static const progressBg = PdfColor.fromInt(0xFFE2E8F0);
  static const divider = PdfColor.fromInt(0xFFE2E8F0);
}
