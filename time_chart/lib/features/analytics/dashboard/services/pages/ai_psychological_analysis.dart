// ai_psychological_analysis.dart
// Premium AI Psychological Analysis with dynamic layout, side-by-side comparisons, and actionable insights.

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// ----------------------------------------------------------------------
// 1. DATA MODEL
// ----------------------------------------------------------------------
enum SectionType { hero, strengths, growth, action, standard }

class _AnalysisSection {
  final String title;
  final String body;
  final String? icon;
  final SectionType type;

  _AnalysisSection({
    required this.title,
    required this.body,
    this.icon,
    required this.type,
  });
}

// ----------------------------------------------------------------------
// 2. PDF GENERATOR SERVICE
// ----------------------------------------------------------------------
class AiPsychologicalAnalysisService {
  AiPsychologicalAnalysisService._();

  static List<pw.Widget> buildContentPages(
    Map<String, pw.Font> fonts,
    String analysisText,
    String userName,
  ) {
    final sections = _parseSections(analysisText);
    final confidenceScore = _calculateConfidence(sections);

    // Group sections
    final hero = sections.where((s) => s.type == SectionType.hero).firstOrNull;
    final strengths = sections
        .where((s) => s.type == SectionType.strengths)
        .firstOrNull;
    final growth = sections
        .where((s) => s.type == SectionType.growth)
        .firstOrNull;
    final action = sections
        .where((s) => s.type == SectionType.action)
        .firstOrNull;

    // Any section that wasn't explicitly pulled out above, OR was standard
    final usedSections = [
      hero,
      strengths,
      growth,
      action,
    ].whereType<_AnalysisSection>().toSet();
    final remaining = sections.where((s) => !usedSections.contains(s)).toList();

    return [
      _header(fonts, 'AI PSYCHOLOGICAL ANALYSIS', userName),
      pw.SizedBox(height: 12),
      _introBanner(fonts, confidenceScore),
      pw.SizedBox(height: 16),

      if (hero != null) ...[_heroBlock(fonts, hero), pw.SizedBox(height: 16)],

      if (strengths != null && growth != null) ...[
        // Side-by-side comparison
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: _strengthsBlock(fonts, strengths)),
            pw.SizedBox(width: 8),
            pw.Expanded(child: _growthBlock(fonts, growth)),
          ],
        ),
        pw.SizedBox(height: 16),
      ] else ...[
        if (strengths != null) ...[
          _strengthsBlock(fonts, strengths),
          pw.SizedBox(height: 16),
        ],
        if (growth != null) ...[
          _growthBlock(fonts, growth),
          pw.SizedBox(height: 16),
        ],
      ],

      ...remaining.map(
        (s) => pw.Column(
          children: [_standardCard(fonts, s), pw.SizedBox(height: 16)],
        ),
      ),

      if (action != null) ...[
        _actionPlanBlock(fonts, action),
        pw.SizedBox(height: 16),
      ],

      _explanationPanel(fonts),
      pw.SizedBox(height: 16),
      _disclaimer(fonts),
    ];
  }

  static List<_AnalysisSection> _parseSections(String text) {
    // Clean up markdown, variation selectors, and special characters
    text = text
        .replaceAll('\uFE0F', '')
        .replaceAll('\uFE0E', '')
        .replaceAll('•', '-')
        .replaceAll('·', '-')
        .replaceAll('◦', '-')
        .replaceAll('➢', '-')
        .replaceAll('✔', '-')
        .replaceAll('✅', '-')
        .replaceAll('📌', '-')
        .replaceAll('💡', '-');

    final lines = text.split('\n');
    final sections = <_AnalysisSection>[];
    String title = '';
    final body = <String>[];

    final iconMap = {
      'executive': '📊',
      'summary': '📊',
      'overview': '📊',
      'deep dive': '🔍',
      'behavioral': '🧠',
      'patterns': '🧠',
      'mindset': '🧠',
      'strengths': '💪',
      'weaknesses': '⚡',
      'recommendations': '🎯',
      'suggestions': '🎯',
      'action': '✅',
      'insights': '💡',
      'growth': '🌱',
      'focus': '🎯',
    };

    SectionType determineType(String t) {
      final lower = t.toLowerCase();
      if (lower.contains('executive') ||
          lower.contains('summary') ||
          lower.contains('overview')) {
        return SectionType.hero;
      }
      if (lower.contains('strengths')) return SectionType.strengths;
      if (lower.contains('growth') || lower.contains('weaknesses')) {
        return SectionType.growth;
      }
      if (lower.contains('action') ||
          lower.contains('recommend') ||
          lower.contains('suggestions')) {
        return SectionType.action;
      }
      return SectionType.standard;
    }

    String? determineIcon(String t) {
      final lower = t.toLowerCase();
      for (final entry in iconMap.entries) {
        if (lower.contains(entry.key)) return entry.value;
      }
      return null;
    }

    String cleanTitleStr(String t) {
      int firstAlphaNum = t.indexOf(RegExp(r'[a-zA-Z0-9]'));
      if (firstAlphaNum != -1) {
        return t.substring(firstAlphaNum).trim();
      }
      return t.trim();
    }

    for (final line in lines) {
      if (line.startsWith('## ')) {
        if (body.isNotEmpty) {
          final cleanTitle = cleanTitleStr(title);
          sections.add(
            _AnalysisSection(
              title: cleanTitle,
              body: body.join('\n').trim(), // keep line breaks for bullets
              icon: determineIcon(cleanTitle),
              type: determineType(cleanTitle),
            ),
          );
          body.clear();
        }
        title = line.replaceFirst('## ', '').trim();
      } else if (line.trim().isNotEmpty) {
        body.add(line.trim());
      }
    }
    if (body.isNotEmpty) {
      final cleanTitle = cleanTitleStr(title);
      sections.add(
        _AnalysisSection(
          title: cleanTitle.isEmpty ? 'Analysis' : cleanTitle,
          body: body.join('\n').trim(),
          icon: determineIcon(cleanTitle.isEmpty ? 'Analysis' : cleanTitle),
          type: determineType(cleanTitle.isEmpty ? 'Analysis' : cleanTitle),
        ),
      );
    }

    // If we couldn't parse anything meaningful, just wrap it all in standard
    if (sections.isEmpty) {
      return [
        _AnalysisSection(
          title: 'Analysis',
          body: text.trim(),
          icon: '📊',
          type: SectionType.standard,
        ),
      ];
    }

    return sections;
  }

  static double _calculateConfidence(List<_AnalysisSection> sections) {
    if (sections.isEmpty) return 0.0;
    double score = 0.0;
    int totalWords = 0;
    for (final section in sections) {
      totalWords += section.body.split(RegExp(r'\s+')).length;
    }
    if (sections.length >= 6) {
      score += 30;
    } else if (sections.length >= 4) {
      score += 20;
    } else if (sections.length >= 2) {
      score += 10;
    }

    if (totalWords > 500) {
      score += 30;
    } else if (totalWords > 300) {
      score += 20;
    } else if (totalWords > 150) {
      score += 10;
    }

    final allText = sections.map((s) => s.body).join(' ').toLowerCase();
    final keyTerms = [
      'because',
      'therefore',
      'however',
      'analysis',
      'pattern',
      'trend',
      'correlation',
    ];
    int found = 0;
    for (final term in keyTerms) {
      if (allText.contains(term)) found++;
    }
    score += (found / keyTerms.length * 20);
    return score.clamp(0.0, 98.0); // Never 100% sure
  }

  // ------------------------------------------------------------------
  // UI COMPONENTS
  // ------------------------------------------------------------------
  static pw.Widget _introBanner(Map<String, pw.Font> fonts, double confidence) {
    final color = confidence >= 70
        ? _C.emerald
        : (confidence >= 40 ? _C.gold : _C.coral);
    final label = confidence >= 70
        ? 'High Confidence'
        : (confidence >= 40 ? 'Moderate Confidence' : 'Low Confidence');

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _C.navy,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '🧠 Personalized Behavioral Insights',
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 11,
                    color: _C.goldBright,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Synthesized from your performance data, mood trends, and habit streaks.',
                  style: pw.TextStyle(
                    font: fonts['italic'],
                    fontSize: 8,
                    color: _C.textMist,
                  ),
                ),
              ],
            ),
          ),
          pw.Container(
            width: 1,
            height: 30,
            color: _C.navyLight,
            margin: const pw.EdgeInsets.symmetric(horizontal: 12),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'AI Confidence',
                style: pw.TextStyle(
                  font: fonts['regular'],
                  fontSize: 7,
                  color: _C.textMist,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    '${confidence.toInt()}%',
                    style: pw.TextStyle(
                      font: fonts['bold'],
                      fontSize: 14,
                      color: color,
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Container(
                    width: 40,
                    height: 6,
                    margin: const pw.EdgeInsets.only(bottom: 3),
                    decoration: pw.BoxDecoration(
                      color: _C.navyLight,
                      borderRadius: pw.BorderRadius.circular(3),
                    ),
                    child: pw.Container(
                      width: 40 * (confidence / 100).clamp(0.0, 1.0),
                      alignment: pw.Alignment.centerLeft,
                      child: pw.Container(
                        decoration: pw.BoxDecoration(
                          color: color,
                          borderRadius: pw.BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              pw.Text(
                label,
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 6,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 1. HERO BLOCK (Executive Summary)
  static pw.Widget _heroBlock(
    Map<String, pw.Font> fonts,
    _AnalysisSection section,
  ) {
    final cleanBody = section.body
        .replaceAll('**', '')
        .replaceAll('*', '')
        .replaceAll('\n', ' ')
        .trim();

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: pw.BoxDecoration(
        color: _C.goldPale,
        border: pw.Border(left: pw.BorderSide(color: _C.gold, width: 4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            (section.icon != null ? '${section.icon} ' : '') +
                section.title.toUpperCase(),
            style: pw.TextStyle(
              fontFallback: [fonts['emoji']!, fonts['fallback']!],
              font: fonts['bold'],
              fontSize: 9,
              color: _C.goldDark,
              letterSpacing: 1.2,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            cleanBody,
            style: pw.TextStyle(
              font: fonts['playfairItalic'] ?? fonts['italic'],
              fontSize: 10.5,
              color: _C.navy,
              lineSpacing: 2.6,
            ),
          ),
        ],
      ),
    );
  }

  // 2. STRENGTHS BLOCK
  static pw.Widget _strengthsBlock(
    Map<String, pw.Font> fonts,
    _AnalysisSection section,
  ) {
    return _themedBlock(
      fonts,
      title: section.title,
      icon: section.icon ?? '💪',
      body: section.body,
      bgColor: _C.emeraldPale,
      borderColor: _C.emerald.lighten(0.5),
      titleColor: _C.emerald,
      bulletIcon: '✅',
    );
  }

  // 3. GROWTH BLOCK
  static pw.Widget _growthBlock(
    Map<String, pw.Font> fonts,
    _AnalysisSection section,
  ) {
    return _themedBlock(
      fonts,
      title: section.title,
      icon: section.icon ?? '🌱',
      body: section.body,
      bgColor: _C.coralPale,
      borderColor: _C.coral.lighten(0.5),
      titleColor: _C.coral,
      bulletIcon: '⚡',
    );
  }

  // 4. ACTION PLAN BLOCK
  static pw.Widget _actionPlanBlock(
    Map<String, pw.Font> fonts,
    _AnalysisSection section,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _C.navy,
        borderRadius: pw.BorderRadius.circular(8),
        boxShadow: [
          pw.BoxShadow(
            blurRadius: 4,
            color: PdfColor.fromInt(0x33000000),
            offset: const PdfPoint(2, 2),
          ),
        ],
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Text(
                '🎯',
                style: pw.TextStyle(
                  fontFallback: [fonts['emoji']!, fonts['fallback']!],
                  fontSize: 16,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Text(
                section.title.toUpperCase(),
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 12,
                  color: _C.goldBright,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          ..._parseBullets(section.body).map((text) {
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '⚡',
                    style: pw.TextStyle(
                      fontFallback: [fonts['emoji']!, fonts['fallback']!],
                      fontSize: 10,
                      color: _C.goldBright,
                    ),
                  ),
                  pw.SizedBox(width: 6),
                  pw.Expanded(
                    child: _buildRichBullet(
                      text,
                      fonts,
                      titleColor: _C.goldBright,
                      defaultColor: PdfColors.white,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // 5. STANDARD CARD
  static pw.Widget _standardCard(
    Map<String, pw.Font> fonts,
    _AnalysisSection section,
  ) {
    final icon = section.icon ?? '📌';
    final cleanBody = section.body
        .replaceAll('**', '')
        .replaceAll('*', '')
        .trim();

    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: _C.divider),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Text(
                icon,
                style: pw.TextStyle(
                  fontFallback: [fonts['emoji']!, fonts['fallback']!],
                  fontSize: 13,
                ),
              ),
              pw.SizedBox(width: 6),
              pw.Expanded(
                child: pw.Text(
                  section.title,
                  style: pw.TextStyle(
                    font: fonts['bold'],
                    fontSize: 10,
                    color: _C.navy,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          _renderMarkdownSpans(
            cleanBody,
            fonts,
            fontSize: 8.5,
            textColor: _C.textSlate,
            boldColor: _C.navy,
          ),
        ],
      ),
    );
  }

  // Helper for themed blocks (Strengths/Growth)
  static pw.Widget _themedBlock(
    Map<String, pw.Font> fonts, {
    required String title,
    required String icon,
    required String body,
    required PdfColor bgColor,
    required PdfColor borderColor,
    required PdfColor titleColor,
    required String bulletIcon,
  }) {
    final items = _parseBullets(body);
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: bgColor,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: borderColor),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Text(
                icon,
                style: pw.TextStyle(
                  fontFallback: [fonts['emoji']!, fonts['fallback']!],
                  fontSize: 12,
                ),
              ),
              pw.SizedBox(width: 6),
              pw.Text(
                title.toUpperCase(),
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: 9,
                  color: titleColor,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          if (items.length == 1)
            _buildRichBullet(
              items.first,
              fonts,
              titleColor: titleColor,
              defaultColor: _C.textSlate,
              fontSize: 8.5,
            )
          else
            ...items.map(
              (text) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 5),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      bulletIcon,
                      style: pw.TextStyle(
                        fontFallback: [fonts['emoji']!, fonts['fallback']!],
                        fontSize: 8,
                      ),
                    ),
                    pw.SizedBox(width: 4),
                    pw.Expanded(
                      child: _buildRichBullet(
                        text,
                        fonts,
                        titleColor: _C.navy,
                        defaultColor: _C.textSlate,
                        fontSize: 8.5,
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

  static pw.Widget _buildRichBullet(
    String rawText,
    Map<String, pw.Font> fonts, {
    PdfColor? titleColor,
    PdfColor? defaultColor,
    double fontSize = 8.5,
  }) {
    String text = rawText.trim();
    if (text.startsWith('- ')) text = text.substring(2).trim();
    if (text.startsWith('* ')) text = text.substring(2).trim();

    // Check for bold title pattern: **Title**: Body OR **Title:** Body OR Title: Body
    final colonIndex = text.indexOf(':');
    if (colonIndex > 0 && colonIndex < 40) {
      final potentialTitle = text
          .substring(0, colonIndex)
          .replaceAll('*', '')
          .trim();
      final body = text
          .substring(colonIndex + 1)
          .replaceAll('**', '')
          .replaceAll('*', '')
          .trim();

      if (potentialTitle.isNotEmpty && body.isNotEmpty) {
        return pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '$potentialTitle: ',
                style: pw.TextStyle(
                  font: fonts['bold'],
                  fontSize: fontSize,
                  color: titleColor ?? _C.navy,
                ),
              ),
              pw.TextSpan(
                text: body,
                style: pw.TextStyle(
                  font: fonts['regular'],
                  fontSize: fontSize,
                  color: defaultColor ?? _C.textSlate,
                  lineSpacing: 1.8,
                ),
              ),
            ],
          ),
        );
      }
    }

    return _renderMarkdownSpans(
      text,
      fonts,
      fontSize: fontSize,
      textColor: defaultColor ?? _C.textSlate,
      boldColor: titleColor ?? _C.navy,
    );
  }

  static pw.Widget _renderMarkdownSpans(
    String text,
    Map<String, pw.Font> fonts, {
    double fontSize = 8.5,
    PdfColor? textColor,
    PdfColor? boldColor,
  }) {
    final spans = <pw.TextSpan>[];
    final regex = RegExp(r'\*\*(.*?)\*\*');
    int lastEnd = 0;

    for (final m in regex.allMatches(text)) {
      if (m.start > lastEnd) {
        final plain = text.substring(lastEnd, m.start).replaceAll('*', '');
        if (plain.isNotEmpty) {
          spans.add(
            pw.TextSpan(
              text: plain,
              style: pw.TextStyle(
                font: fonts['regular'],
                fontSize: fontSize,
                color: textColor ?? _C.textSlate,
                lineSpacing: 1.8,
              ),
            ),
          );
        }
      }
      final boldText = m.group(1)!.replaceAll('*', '');
      if (boldText.isNotEmpty) {
        spans.add(
          pw.TextSpan(
            text: boldText,
            style: pw.TextStyle(
              font: fonts['bold'],
              fontSize: fontSize,
              color: boldColor ?? _C.navy,
              lineSpacing: 1.8,
            ),
          ),
        );
      }
      lastEnd = m.end;
    }

    if (lastEnd < text.length) {
      final plain = text.substring(lastEnd).replaceAll('*', '');
      if (plain.isNotEmpty) {
        spans.add(
          pw.TextSpan(
            text: plain,
            style: pw.TextStyle(
              font: fonts['regular'],
              fontSize: fontSize,
              color: textColor ?? _C.textSlate,
              lineSpacing: 1.8,
            ),
          ),
        );
      }
    }

    if (spans.isEmpty) {
      return pw.Text(
        text.replaceAll('*', ''),
        style: pw.TextStyle(
          font: fonts['regular'],
          fontSize: fontSize,
          color: textColor ?? _C.textSlate,
          lineSpacing: 1.8,
        ),
      );
    }

    return pw.RichText(text: pw.TextSpan(children: spans));
  }

  static List<String> _parseBullets(String text) {
    final lines = text.split('\n');
    final results = <String>[];
    for (final l in lines) {
      final clean = l.trim();
      if (clean.isEmpty) continue;
      if (clean.startsWith('- ')) {
        results.add(clean.substring(2).trim());
      } else if (clean.startsWith('* ')) {
        results.add(clean.substring(2).trim());
      } else if (RegExp(r'^\d+\.\s').hasMatch(clean)) {
        results.add(clean.replaceFirst(RegExp(r'^\d+\.\s'), '').trim());
      } else {
        results.add(clean);
      }
    }
    if (results.isEmpty) return [text.trim()];
    return results;
  }

  // ------------------------------------------------------------------
  // EXPLANATION & DISCLAIMER
  // ------------------------------------------------------------------
  static pw.Widget _explanationPanel(Map<String, pw.Font> fonts) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(color: _C.divider, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '📊 PSYCHOLOGICAL INSIGHTS',
            style: pw.TextStyle(
              font: fonts['playfairBold'] ?? fonts['bold'],
              fontSize: 12,
              color: _C.navy,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'This analysis examines your task completion rates, mood trends, streaks, and focus areas to uncover subconscious behavioral patterns. Review your strengths and focus on implementing ONE recommendation this week.',
            style: pw.TextStyle(
              font: fonts['regular'],
              fontSize: 8,
              color: _C.textSlate,
              lineSpacing: 2,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _disclaimer(Map<String, pw.Font> fonts) {
    return pw.Center(
      child: pw.Text(
        '🤖 AI analysis is for informational purposes only and is not a substitute for professional advice.',
        style: pw.TextStyle(
          fontFallback: [fonts['emoji']!, fonts['fallback']!],
          font: fonts['italic'],
          fontSize: 7,
          color: _C.textMist,
        ),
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
                font: fonts['playfairBold'] ?? fonts['bold'],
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
}

// ----------------------------------------------------------------------
// COLOR PALETTE
// ----------------------------------------------------------------------
class _C {
  static const navy = PdfColor.fromInt(0xFF1E2A3E);
  static const navyLight = PdfColor.fromInt(0xFF3B4E68);
  static const gold = PdfColor.fromInt(0xFFD4A843);
  static const goldBright = PdfColor.fromInt(0xFFFFD166);
  static const goldDark = PdfColor.fromInt(0xFFAA7C2A);
  static const goldPale = PdfColor.fromInt(0xFFFDFBF7);
  static const emerald = PdfColor.fromInt(0xFF059669);
  static const emeraldPale = PdfColor.fromInt(0xFFF0FDF4);
  static const coral = PdfColor.fromInt(0xFFEA580C);
  static const coralPale = PdfColor.fromInt(0xFFFFF7ED);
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
