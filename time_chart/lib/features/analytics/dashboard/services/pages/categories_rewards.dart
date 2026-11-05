// categories_rewards.dart
// Premium Categories & Rewards with treemap, progression timeline, and next reward tracker.
// Redesigned to match the beautiful flutter app dashboard UI.

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL (Matches JSON)
// ----------------------------------------------------------------------
class CategoryItemData {
  final String categoryName;
  final String categoryType;
  final String icon;
  final int points;
  final int tasksCompleted;
  final int totalTasks;
  final double completionRate;

  CategoryItemData({
    required this.categoryName,
    required this.categoryType,
    required this.icon,
    required this.points,
    required this.tasksCompleted,
    required this.totalTasks,
    required this.completionRate,
  });
}

class CategoriesRewardsData {
  final List<CategoryItemData> categories;
  final Map<String, int> earnedRewards;
  final String bestTier;
  final String nextReward;
  final int totalRewardsEarned;
  final int allRewardsPoints;

  CategoriesRewardsData({
    required this.categories,
    required this.earnedRewards,
    required this.bestTier,
    required this.nextReward,
    required this.totalRewardsEarned,
    required this.allRewardsPoints,
  });

  factory CategoriesRewardsData.fromJson(Map<String, dynamic> json) {
    final catStatsRaw = json['category_stats'] ?? {};
    final statsListRaw = catStatsRaw['stats'];
    List<CategoryItemData> catList = [];

    if (statsListRaw is Map && statsListRaw['items'] is List) {
      for (var c in statsListRaw['items']) {
        if (c is Map) {
          catList.add(
            CategoryItemData(
              categoryName: c['category_name'] as String? ?? 'Unknown',
              categoryType: c['category_type'] as String? ?? 'General',
              icon: c['icon'] as String? ?? '📌',
              points: (c['points'] as num?)?.toInt() ?? 0,
              totalTasks: (c['total_tasks'] as num?)?.toInt() ?? 0,
              tasksCompleted: (c['tasks_completed'] as num?)?.toInt() ?? 0,
              completionRate: (c['completion_rate'] as num?)?.toDouble() ?? 0,
            ),
          );
        }
      }
    } else if (statsListRaw is List) {
      for (var c in statsListRaw) {
        if (c is Map) {
          catList.add(
            CategoryItemData(
              categoryName: c['category_name'] as String? ?? 'Unknown',
              categoryType: c['category_type'] as String? ?? 'General',
              icon: c['icon'] as String? ?? '📌',
              points: (c['points'] as num?)?.toInt() ?? 0,
              totalTasks: (c['total_tasks'] as num?)?.toInt() ?? 0,
              tasksCompleted: (c['tasks_completed'] as num?)?.toInt() ?? 0,
              completionRate: (c['completion_rate'] as num?)?.toDouble() ?? 0,
            ),
          );
        }
      }
    }

    final rewardsRaw = json['rewards'] ?? {};
    final summaryRaw = rewardsRaw['summary'] ?? {};
    final earnedRaw = rewardsRaw['earned_rewards_no'];
    Map<String, int> earnedMap = {};
    if (earnedRaw is Map) {
      earnedRaw.forEach((k, v) {
        final val = (v as num?)?.toInt() ?? 0;
        if (val > 0) {
          earnedMap[k.toString()] = val;
        }
      });
    }

    String fixTier(String tier) {
      switch (tier.toLowerCase()) {
        case 'lame':
          return 'flame';
        case 'alaze':
          return 'blaze';
        default:
          return tier;
      }
    }

    return CategoriesRewardsData(
      categories: catList,
      earnedRewards: earnedMap,
      bestTier: fixTier(summaryRaw['best_tier_achieved'] as String? ?? 'none'),
      nextReward: fixTier(summaryRaw['next_rewards'] as String? ?? 'none'),
      totalRewardsEarned:
          (summaryRaw['total_rewards_earned'] as num?)?.toInt() ?? 0,
      allRewardsPoints:
          (summaryRaw['all_rewards_points'] as num?)?.toInt() ?? 0,
    );
  }
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class CategoriesRewardsService {
  CategoriesRewardsService._();

  static pw.Widget buildContent(
    Map<String, pw.Font> fonts,
    Map<String, dynamic> dataJson,
    String userName,
  ) {
    final data = CategoriesRewardsData.fromJson(dataJson);
    final topCategory = data.categories.isNotEmpty
        ? data.categories.first
        : null;
    final totalPoints = data.categories.fold<int>(
      0,
      (sum, cat) => sum + cat.points,
    );
    final progressToNext = data.nextReward != 'none'
        ? (data.allRewardsPoints / _getNextRewardPoints(data.nextReward)) * 100
        : 100.0;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _header(fonts, 'CATEGORIES & REWARDS', userName),
        pw.SizedBox(height: 16),
        _quickStatsStrip(fonts, data),
        pw.SizedBox(height: 16),
        _sectionLabel(fonts, 'The Rewards Journey'),
        pw.SizedBox(height: 12),
        _bestTierSpotlightCard(fonts, data, progressToNext),
        pw.SizedBox(height: 12),
        _rewardTimeline(fonts, data.earnedRewards),
        pw.SizedBox(height: 20),
        _sectionLabel(fonts, 'Category Performance'),
        pw.SizedBox(height: 12),
        if (topCategory != null) ...[
          _topCategorySpotlightCard(fonts, topCategory, totalPoints),
          pw.SizedBox(height: 12),
        ],
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 3,
              child: _categoryTreemap(fonts, data.categories, totalPoints),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              flex: 2,
              child: _categoryGridCards(fonts, data.categories, totalPoints),
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        _whatThisMeansPanel(
          fonts,
          data,
          topCategory,
          totalPoints,
          progressToNext,
        ),
      ],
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
                fontSize: 18,
                color: _C.navy,
              ),
            ),
            pw.Text(
              userName,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: 8,
                color: _C.goldDark,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 2),
        pw.Container(height: 1, color: _C.gold),
      ],
    );
  }

  static pw.Widget _quickStatsStrip(
    Map<String, pw.Font> fonts,
    CategoriesRewardsData data,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: pw.BoxDecoration(
        color: _C.navy,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: _heroStatItem(
              fonts,
              'Earned',
              '${data.totalRewardsEarned}',
              '💎',
            ),
          ),
          _heroDiv(),
          pw.Expanded(
            child: _heroStatItem(fonts, 'Pts', '${data.allRewardsPoints}', '⭐'),
          ),
          _heroDiv(),
          pw.Expanded(
            child: _heroStatItem(
              fonts,
              'Tiers',
              '${data.earnedRewards.length}',
              '📌',
            ),
          ),
          _heroDiv(),
          pw.Expanded(
            child: _heroStatItem(
              fonts,
              'Best',
              data.bestTier.toUpperCase(),
              '👑',
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _heroStatItem(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    String icon,
  ) {
    return pw.Column(
      children: [
        pw.Text(
          icon,
          style: pw.TextStyle(
            fontFallback: [fonts['emoji']!, fonts['fallback']!],
            fontSize: 12,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(
            font: fonts['bold'],
            fontSize: 12,
            color: PdfColors.white,
          ),
          maxLines: 1,
        ),
        pw.Text(
          label,
          style: pw.TextStyle(
            font: fonts['regular'],
            fontSize: 7,
            color: PdfColor.fromInt(0xFFCBD5E1),
          ),
        ),
      ],
    );
  }

  static pw.Widget _heroDiv() {
    return pw.Container(
      width: 1,
      height: 24,
      color: PdfColor.fromInt(0xFF4A6278),
    );
  }

  static pw.Widget _sectionLabel(Map<String, pw.Font> fonts, String label) {
    return pw.Row(
      children: [
        pw.Container(width: 2, height: 10, color: _C.sapphire),
        pw.SizedBox(width: 6),
        pw.Text(
          label.toUpperCase(),
          style: pw.TextStyle(font: fonts['bold'], fontSize: 8, color: _C.navy),
        ),
      ],
    );
  }

  static pw.Widget _cardShell({
    required pw.Widget child,
    PdfColor? bgColor,
    PdfColor? borderColor,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: bgColor ?? PdfColors.white,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: borderColor ?? _C.divider),
      ),
      child: child,
    );
  }

  static pw.Widget _customProgressBar(
    double fraction,
    double height,
    PdfColor color, {
    double width = 466,
  }) {
    final pct = fraction.clamp(0.0, 1.0);
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.Stack(
        children: [
          pw.Container(
            width: width,
            height: height,
            decoration: pw.BoxDecoration(
              color: color.lighten(0.85),
              borderRadius: pw.BorderRadius.circular(height / 2),
            ),
          ),
          pw.Container(
            width: width * pct,
            height: height,
            decoration: pw.BoxDecoration(
              color: color,
              borderRadius: pw.BorderRadius.circular(height / 2),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _bestTierSpotlightCard(
    Map<String, pw.Font> fonts,
    CategoriesRewardsData data,
    double progressToNext,
  ) {
    final best = data.bestTier;
    final color = _getTierColor(best);
    return _cardShell(
      bgColor: color.lighten(0.95),
      borderColor: color.lighten(0.7),
      child: pw.Column(
        children: [
          pw.Row(
            children: [
              pw.Text(
                _getTierEmoji(best),
                style: pw.TextStyle(
                  fontFallback: [fonts['emoji']!, fonts['fallback']!],
                  fontSize: 20,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'BEST TIER',
                      style: pw.TextStyle(
                        font: fonts['bold'],
                        fontSize: 7,
                        color: color,
                      ),
                    ),
                    pw.Text(
                      best.toUpperCase(),
                      style: pw.TextStyle(
                        font: fonts['bold'],
                        fontSize: 14,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Text(
                '${progressToNext.toInt()}%',
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 10,
                  color: color,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          _customProgressBar(progressToNext / 100.0, 6, color),
        ],
      ),
    );
  }

  static pw.Widget _rewardTimeline(
    Map<String, pw.Font> fonts,
    Map<String, int> rewards,
  ) {
    final entries = rewards.entries.toList();
    return _cardShell(
      child: pw.Wrap(
        spacing: 6,
        runSpacing: 6,
        children: entries
            .map(
              (e) => pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: pw.BoxDecoration(
                  color: _C.divider,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Row(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.Text(
                      _getTierEmoji(e.key),
                      style: pw.TextStyle(
                        fontFallback: [fonts['emoji']!, fonts['fallback']!],
                        fontSize: 8,
                      ),
                    ),
                    pw.SizedBox(width: 4),
                    pw.Text(
                      '${e.key.toUpperCase()} x${e.value}',
                      style: pw.TextStyle(font: fonts['bold'], fontSize: 7),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  static pw.Widget _topCategorySpotlightCard(
    Map<String, pw.Font> fonts,
    CategoryItemData top,
    int totalPoints,
  ) {
    final displayColor = _C.emerald;
    return _cardShell(
      bgColor: displayColor.lighten(0.92),
      borderColor: displayColor.lighten(0.7),
      child: pw.Row(
        children: [
          pw.Text(
            top.icon,
            style: pw.TextStyle(
              fontFallback: [fonts['emoji']!, fonts['fallback']!],
              fontSize: 16,
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Category Name: ${top.categoryName}',
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 10,
                    color: displayColor,
                  ),
                ),
                pw.Text(
                  'Category Type: ${top.categoryType}',
                  style: pw.TextStyle(
                    font: fonts['regular'],
                    fontSize: 7,
                    color: displayColor.lighten(0.2),
                  ),
                ),
              ],
            ),
          ),
          pw.Text(
            '+${top.points} pts',
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: 9,
              color: displayColor,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _categoryGridCards(
    Map<String, pw.Font> fonts,
    List<CategoryItemData> categories,
    int totalPoints,
  ) {
    return pw.Column(
      children: categories
          .take(5)
          .map(
            (cat) => pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _C.divider),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Category Name: ${cat.categoryName}',
                          style: pw.TextStyle(font: fonts['bold'], fontSize: 8),
                          maxLines: 1,
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Category Type: ${cat.categoryType}',
                          style: pw.TextStyle(
                            font: fonts['regular'],
                            fontSize: 6,
                            color: _C.textMist,
                          ),
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                  pw.Text(
                    '${cat.points} pts',
                    style: pw.TextStyle(font: fonts['bold'], fontSize: 8),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }

  static pw.Widget _categoryTreemap(
    Map<String, pw.Font> fonts,
    List<CategoryItemData> categories,
    int totalPoints,
  ) {
    const boxHeight = 220.0;
    const boxWidth = 237.0;

    if (categories.isEmpty || totalPoints == 0) {
      return pw.Container(
        height: boxHeight,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: _C.divider),
        ),
        child: pw.Text(
          'No category data',
          style: pw.TextStyle(
            font: fonts['italic'],
            fontSize: 9,
            color: _C.textMist,
          ),
        ),
      );
    }

    final displayCats = categories.take(6).toList();
    final remaining = categories.length - displayCats.length;
    final remainingPoints = categories.skip(6).fold(0, (s, c) => s + c.points);
    final displayTotal =
        displayCats.fold(0, (sum, c) => sum + c.points) + remainingPoints;

    final cells = <_TreemapCell>[];
    double x = 0, y = 0;
    double remW = boxWidth, remH = boxHeight;
    for (int i = 0; i < displayCats.length; i++) {
      final cat = displayCats[i];
      final share = displayTotal > 0 ? (cat.points / displayTotal) : 0.0;
      double w, h;
      if (i % 2 == 0) {
        w = remW * share;
        h = remH;
        cells.add(
          _TreemapCell(
            cat.categoryName,
            (cat.icon.isNotEmpty && cat.icon.length < 5) ? cat.icon : '📌',
            cat.points,
            x,
            y,
            w,
            h,
            _C.chartPalette[i % _C.chartPalette.length],
          ),
        );
        x += w;
        remW -= w;
      } else {
        w = remW;
        h = remH * share;
        cells.add(
          _TreemapCell(
            cat.categoryName,
            (cat.icon.isNotEmpty && cat.icon.length < 5) ? cat.icon : '📌',
            cat.points,
            x,
            y,
            w,
            h,
            _C.chartPalette[i % _C.chartPalette.length],
          ),
        );
        y += h;
        remH -= h;
      }
    }
    if (remaining > 0) {
      cells.add(
        _TreemapCell(
          '+$remaining more',
          '➕',
          remainingPoints,
          x,
          y,
          remW,
          remH,
          _C.textMist,
        ),
      );
    }

    return _cardShell(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '📈 Point Distribution',
            style: pw.TextStyle(
              fontFallback: [fonts['emoji']!, fonts['fallback']!],
              font: fonts['bold'],
              fontSize: 10,
              color: _C.navy,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.SizedBox(
            width: boxWidth,
            height: boxHeight,
            child: pw.Stack(
              children: [
                pw.CustomPaint(
                  size: const PdfPoint(boxWidth, boxHeight),
                  painter: (canvas, size) {
                    for (final cell in cells) {
                      if (cell.w <= 0 || cell.h <= 0) continue;
                      canvas.setFillColor(cell.color);
                      canvas.drawRect(
                        cell.x,
                        size.y - cell.y - cell.h,
                        cell.w,
                        cell.h,
                      );
                      canvas.fillPath();
                      canvas.setStrokeColor(PdfColors.white);
                      canvas.setLineWidth(1.5);
                      canvas.drawRect(
                        cell.x,
                        size.y - cell.y - cell.h,
                        cell.w,
                        cell.h,
                      );
                      canvas.strokePath();
                    }
                  },
                ),
                ...cells.where((c) => c.w > 26 && c.h > 20).map((cell) {
                  final showText = cell.h >= 30 && cell.w >= 40;
                  final txtColor = cell.color == _C.textMist
                      ? _C.navy
                      : PdfColors.white;

                  return pw.Positioned(
                    left: cell.x + 4,
                    top: cell.y + 4,
                    child: pw.SizedBox(
                      width: (cell.w - 8).clamp(0.0, boxWidth),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        mainAxisAlignment: pw.MainAxisAlignment.start,
                        children: [
                          pw.Text(
                            cell.icon,
                            style: pw.TextStyle(
                              fontFallback: [
                                fonts['emoji']!,
                                fonts['fallback']!,
                              ],
                              fontSize: showText ? 10 : 8,
                            ),
                          ),
                          if (showText) ...[
                            pw.SizedBox(height: 2),
                            pw.Text(
                              cell.name,
                              style: pw.TextStyle(
                                font: fonts['bold'],
                                fontSize: 7,
                                color: txtColor,
                              ),
                              maxLines: 1,
                            ),
                            pw.Text(
                              '${cell.points} pts',
                              style: pw.TextStyle(
                                font: fonts['regular'],
                                fontSize: 6,
                                color: txtColor.lighten(0.3),
                              ),
                              maxLines: 1,
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // WHAT THIS MEANS (INSIGHTS) — fully rewritten
  // ------------------------------------------------------------------
  static pw.Widget _whatThisMeansPanel(
    Map<String, pw.Font> fonts,
    CategoriesRewardsData data,
    CategoryItemData? topCategory,
    int totalPoints,
    double progressToNext,
  ) {
    // ---- Balance ----
    final topShare = (topCategory != null && totalPoints > 0)
        ? (topCategory.points / totalPoints * 100)
        : 0.0;
    final balanceNote = topShare >= 60
        ? '"${topCategory?.categoryName}" alone makes up ${topShare.toStringAsFixed(0)}% of your points — a strong focus area, but other categories may be getting neglected.'
        : data.categories.length <= 1
        ? 'You only have activity in one category so far — branching out will build a more well-rounded routine.'
        : 'Your points are reasonably spread across categories — no single area is dominating your time.';

    // ---- Reward tier ----
    final tierNote = data.totalRewardsEarned == 0
        ? 'You haven\'t earned a reward yet — completing your first few tasks will unlock your first tier.'
        : 'You\'ve earned ${data.totalRewardsEarned} reward${data.totalRewardsEarned == 1 ? '' : 's'} so far, topping out at "${data.bestTier.toUpperCase()}".';

    // ---- Next milestone ----
    final nextTier = data.nextReward;
    final nextPoints = _getNextRewardPoints(nextTier);
    final earned = data.allRewardsPoints;
    final remaining = (nextPoints - earned).clamp(0, nextPoints);
    String milestoneNote;
    if (nextTier.toLowerCase() == 'none') {
      milestoneNote = 'You have reached the highest tier! Congratulations! 🎉';
    } else if (earned >= nextPoints) {
      final nextAfter = _getNextTier(nextTier);
      if (nextAfter.toLowerCase() == 'none') {
        milestoneNote =
            'You have reached ${nextTier.toUpperCase()}! You are at the top tier! 🏆';
      } else {
        milestoneNote =
            'You have reached ${nextTier.toUpperCase()}! The next tier is ${nextAfter.toUpperCase()}. Keep going!';
      }
    } else {
      milestoneNote =
          'Earn $remaining more points to unlock ${nextTier.toUpperCase()}. '
          'You are at ${(earned / nextPoints * 100).toStringAsFixed(0)}% progress.';
    }

    // ---- Suggestion ----
    final suggestion = data.categories.length > 1
        ? 'Try directing a few sessions toward your smallest category this week to round out the treemap.'
        : 'Add a task in a new category to start diversifying your points.';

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
                '📊 CATEGORIES & REWARDS INSIGHTS',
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
                  '⚡ AI REWARD AUDIT',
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
          _explainRow(fonts, '⚖ Domain Balance:', balanceNote),
          _explainRow(fonts, '🏅 Tier Status:', tierNote),
          _explainRow(fonts, '🎯 Next Milestone:', milestoneNote),
          _explainRow(fonts, '🧭 Optimization:', suggestion),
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
                    'Strategic Directive: Cross-domain balance stimulates cognitive agility. Diversifying effort into lagging categories triggers higher multi-category reward multipliers.',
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
    String desc,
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
                fontFallback: [fonts['emoji']!, fonts['fallback']!],
                font: fonts['bold'],
                fontSize: 8,
                color: _C.goldDark,
              ),
            ),
          ),
          pw.SizedBox(width: 4),
          pw.Expanded(
            child: pw.Text(
              desc,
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
  // REWARD HELPERS (corrected with full tier list)
  // ------------------------------------------------------------------
  static PdfColor _getTierColor(String tier) {
    switch (tier.toLowerCase()) {
      case 'nova':
        return PdfColor.fromInt(0xFFBE123C);
      case 'radiant':
        return PdfColor.fromInt(0xFFF59E0B);
      case 'prism':
        return PdfColor.fromInt(0xFFEC4899);
      case 'crystal':
        return PdfColor.fromInt(0xFF3B82F6);
      case 'blaze':
        return PdfColor.fromInt(0xFF06B6D4);
      case 'ember':
        return PdfColor.fromInt(0xFF059669);
      case 'flame':
        return PdfColor.fromInt(0xFFF97316);
      case 'spark':
        return PdfColor.fromInt(0xFFEAB308);
      // fallback for dashboard/rank tiers
      default:
        return PdfColor.fromInt(0xFF94A3B8);
    }
  }

  static String _getTierEmoji(String tier) {
    switch (tier.toLowerCase()) {
      case 'nova':
        return '🌟';
      case 'radiant':
        return '👑';
      case 'prism':
        return '🏆';
      case 'crystal':
        return '💎';
      case 'blaze':
        return '⚡';
      case 'ember':
        return '🌿';
      case 'flame':
        return '🔥';
      case 'spark':
        return '✨';
      default:
        return '✨';
    }
  }

  static int _getNextRewardPoints(String reward) {
    switch (reward.toLowerCase()) {
      case 'spark':
        return 10;
      case 'flame':
        return 25;
      case 'ember':
        return 50;
      case 'blaze':
        return 80;
      case 'crystal':
        return 120;
      case 'prism':
        return 180;
      case 'radiant':
        return 250;
      case 'nova':
        return 350;
      default:
        return 100; // fallback
    }
  }

  static String _getNextTier(String current) {
    const tierOrder = [
      'spark',
      'flame',
      'ember',
      'blaze',
      'crystal',
      'prism',
      'radiant',
      'nova',
    ];
    final idx = tierOrder.indexOf(current.toLowerCase());
    if (idx == -1 || idx == tierOrder.length - 1) return 'none';
    return tierOrder[idx + 1];
  }
}

// ----------------------------------------------------------------------
// Treemap cell helper
// ----------------------------------------------------------------------
class _TreemapCell {
  final String name;
  final String icon;
  final int points;
  final double x, y, w, h;
  final PdfColor color;

  _TreemapCell(
    this.name,
    this.icon,
    this.points,
    this.x,
    this.y,
    this.w,
    this.h,
    this.color,
  );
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
  static const chart1 = PdfColor.fromInt(0xFFFFD166);
  static const chart2 = PdfColor.fromInt(0xFF2563EB);
  static const chart3 = PdfColor.fromInt(0xFF059669);
  static const chart4 = PdfColor.fromInt(0xFFEA580C);
  static const chartPalette = [
    chart1,
    chart2,
    chart3,
    chart4,
    PdfColor.fromInt(0xFF8B5CF6),
    PdfColor.fromInt(0xFF06B6D4),
    PdfColor.fromInt(0xFFEC4899),
    PdfColor.fromInt(0xFF14B8A6),
  ];
  static const textSlate = PdfColor.fromInt(0xFF4A5568);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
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
