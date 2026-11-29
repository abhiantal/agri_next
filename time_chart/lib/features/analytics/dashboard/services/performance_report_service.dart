// performance_report_service.dart - Premium Redesign v4.0
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';

import 'pages/executive_report_generator.dart';
import 'pages/performance_deep_dive.dart';
import 'pages/progress_history.dart';
import 'pages/active_portfolio.dart';
import 'pages/categories_rewards.dart';
import 'pages/streaks_mood.dart';
import 'pages/ai_psychological_analysis.dart';
import 'pages/certificate_service.dart' hide logI, logE;
import 'package:time_chart/ai_services/features/analytics/report_ai_service.dart';
import 'package:time_chart/widgets/logger.dart';

// ============================================================
// COLOR PALETTE
// ============================================================
class _C {
  // -- Brand ------------------------------------------
  static const navy = PdfColor.fromInt(0xFF1E2A3E); // Standardized to UI navy
  static const gold = PdfColor.fromInt(0xFFD4A843); // Standardized to UI gold
  static const pageWarm = PdfColor.fromInt(0xFFFDFBF7);
  static const textMist = PdfColor.fromInt(0xFFA0AEC0);
}

class PerformanceReportService {
  PerformanceReportService._();

  static Future<Uint8List> generate({
    required UserDashboard dashboard,
    required String userName,
    String? userEmail,
    bool generateAiAnalysis = true,
    String? singlePageName,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
    void Function(int step, int total, String msg)? onProgress,
  }) async {
    logI('📄 [Report] Generating premium report for "$userName"');
    onProgress?.call(1, 6, 'Starting report generation...');

    Uint8List? logoBytes = appLogoBytes;
    if (logoBytes == null) {
      try {
        final data = await rootBundle.load('assets/icons/splash_logo.png');
        logoBytes = data.buffer.asUint8List();
      } catch (_) {}
    }

    String aiAnalysis = '';
    if (generateAiAnalysis &&
        (singlePageName == null ||
            singlePageName == 'AI Psychological Analysis')) {
      onProgress?.call(2, 6, 'Generating AI mindset analysis...');
      try {
        aiAnalysis = await _generateMindsetAnalysis(dashboard, userName);
      } catch (e) {
        logE('AI analysis failed: $e');
        aiAnalysis = _fallbackAnalysis(userName, dashboard);
      }
    }

    onProgress?.call(3, 6, 'Loading premium fonts...');
    final fonts = await _loadFonts();

    onProgress?.call(4, 6, 'Building pages...');
    final pdf = pw.Document(
      title: '$userName - Performance Report',
      author: 'Time Chart',
    );

    final theme = pw.ThemeData.withFont(
      base: fonts['regular']!,
      bold: fonts['bold']!,
      italic: fonts['italic']!,
      boldItalic: fonts['boldItalic']!,
      fontFallback: [fonts['fallback']!, fonts['emoji']!],
    );

    // Generate all pages
    final json = dashboard.toJson();
    final pt = _contentTheme(
      theme,
      fonts,
      dashboard.createdAt,
      userName,
      userEmail,
    );

    void addPage(pw.Page page) {
      pdf.addPage(page);
    }

    void addReportPage(pw.Widget content) {
      pdf.addPage(
        pw.Page(pageTheme: pt, build: (pw.Context context) => content),
      );
    }

    if (singlePageName == null || singlePageName == 'Certificate') {
      addPage(
        CertificateService.buildPdfPage(
          pt,
          fonts,
          json,
          userName,
          profileImageBytes: profileImageBytes,
          appLogoBytes: logoBytes,
        ),
      );
    }

    if (singlePageName == null || singlePageName == 'Executive Summary') {
      addReportPage(ExecutiveReportService.buildContent(fonts, json, userName));
    }
    if (singlePageName == null || singlePageName == 'Performance Deep Dive') {
      pdf.addPage(
        pw.MultiPage(
          pageTheme: pt,
          build: (pw.Context context) =>
              PerformanceDeepDiveService.buildContent(fonts, json, userName),
        ),
      );
    }
    if (singlePageName == null || singlePageName == 'Progress History') {
      addReportPage(ProgressHistoryService.buildContent(fonts, json, userName));
    }
    if (singlePageName == null || singlePageName == 'Active Portfolio') {
      pdf.addPage(
        pw.MultiPage(
          pageTheme: pt,
          build: (pw.Context context) =>
              ActivePortfolioService.buildContent(fonts, json, userName),
        ),
      );
    }
    if (singlePageName == null || singlePageName == 'Categories & Rewards') {
      pdf.addPage(
        pw.MultiPage(
          pageTheme: pt,
          build: (pw.Context context) => [
            CategoriesRewardsService.buildContent(fonts, json, userName),
          ],
        ),
      );
    }
    if (singlePageName == null || singlePageName == 'Streaks & Mood') {
      pdf.addPage(
        pw.MultiPage(
          pageTheme: pt,
          build: (pw.Context context) =>
              StreaksMoodService.buildContent(fonts, json, userName),
        ),
      );
    }

    if (generateAiAnalysis && aiAnalysis.isNotEmpty) {
      if (singlePageName == null ||
          singlePageName == 'AI Psychological Analysis') {
        final contentList = AiPsychologicalAnalysisService.buildContentPages(
          fonts,
          aiAnalysis,
          userName,
        );
        pdf.addPage(
          pw.MultiPage(
            pageTheme: pt,
            build: (pw.Context context) => contentList,
          ),
        );
      }
    }

    onProgress?.call(6, 6, 'Finalizing PDF...');
    final result = await pdf.save();
    return result;
  }

  static Future<void> share({
    required UserDashboard dashboard,
    required String userName,
    String? userEmail,
    bool generateAiAnalysis = true,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
  }) async {
    final bytes = await generate(
      dashboard: dashboard,
      userName: userName,
      userEmail: userEmail,
      generateAiAnalysis: generateAiAnalysis,
      profileImageBytes: profileImageBytes,
      appLogoBytes: appLogoBytes,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${userName.replaceAll(' ', '_')}_performance_report.pdf',
    );
  }

  static Future<void> printOrSave({
    required UserDashboard dashboard,
    required String userName,
    String? userEmail,
    bool generateAiAnalysis = true,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
  }) async {
    final bytes = await generate(
      dashboard: dashboard,
      userName: userName,
      userEmail: userEmail,
      generateAiAnalysis: generateAiAnalysis,
      profileImageBytes: profileImageBytes,
      appLogoBytes: appLogoBytes,
    );
    await Printing.layoutPdf(onLayout: (PdfPageFormat format) async => bytes);
  }

  // ============================================================
  // PAGE THEME BUILDER
  // ============================================================
  static pw.PageTheme _contentTheme(
    pw.ThemeData theme,
    Map<String, pw.Font> fonts,
    DateTime? createdAt,
    String userName,
    String? userEmail,
  ) {
    return pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      theme: theme,
      margin: const pw.EdgeInsets.only(
        left: 32,
        right: 32,
        top: 72,
        bottom: 48,
      ),
      buildBackground: (context) =>
          _pageFrame(context, fonts, createdAt, userName, userEmail),
    );
  }

  static pw.Widget _pageFrame(
    pw.Context context,
    Map<String, pw.Font> fonts,
    DateTime? createdAt,
    String userName,
    String? userEmail,
  ) {
    final nowStr = DateFormat('dd MMMM yyyy').format(DateTime.now());
    final memberSinceStr = createdAt != null
        ? DateFormat('dd MMMM yyyy').format(createdAt)
        : nowStr;

    return pw.FullPage(
      ignoreMargins: true,
      child: pw.Stack(
        children: [
          // Background Color
          pw.Container(color: _C.pageWarm),

          // Inner Gold Border (Thick)
          pw.Positioned(
            left: 16,
            top: 16,
            right: 16,
            bottom: 16,
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _C.gold, width: 3.0),
              ),
            ),
          ),

          // Outer Navy Border (Thin)
          pw.Positioned(
            left: 12,
            top: 12,
            right: 12,
            bottom: 12,
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _C.navy, width: 1.0),
              ),
            ),
          ),
          // Another very Outer Navy Border (Thin) to match image's double border styling
          pw.Positioned(
            left: 20,
            top: 20,
            right: 20,
            bottom: 20,
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _C.navy, width: 0.5),
              ),
            ),
          ),

          // Header
          pw.Positioned(
            left: 28,
            top: 28,
            right: 28,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Top Left: TIMECHART • Member since [Date]
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'TIMECHART',
                      style: pw.TextStyle(
                        color: _C.gold,
                        fontSize: 8,
                        letterSpacing: 2,
                        font: fonts['bold'],
                      ),
                    ),
                    pw.SizedBox(width: 6),
                    pw.Container(
                      width: 3,
                      height: 3,
                      decoration: const pw.BoxDecoration(
                        color: _C.gold,
                        shape: pw.BoxShape.circle,
                      ),
                    ),
                    pw.SizedBox(width: 6),
                    pw.Text(
                      'Member since $memberSinceStr',
                      style: pw.TextStyle(
                        color: _C.gold,
                        fontSize: 8,
                        letterSpacing: 1,
                        font: fonts['bold'],
                      ),
                    ),
                  ],
                ),
                // Top Right: PERFORMANCE REPORT \n 04 / 08
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'PERFORMANCE REPORT',
                      style: pw.TextStyle(
                        color: _C.textMist,
                        fontSize: 8,
                        letterSpacing: 1.5,
                        font: fonts['bold'],
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      '${context.pageNumber.toString().padLeft(2, '0')} / ${context.pagesCount.toString().padLeft(2, '0')}',
                      style: pw.TextStyle(
                        color: _C.textMist,
                        fontSize: 10,
                        font: fonts['bold'],
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Footer
          pw.Positioned(
            left: 28,
            bottom: 28,
            right: 28,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                // Bottom Left: Generated Date
                pw.Text(
                  'Generated: $nowStr',
                  style: pw.TextStyle(
                    color: _C.textMist,
                    fontSize: 7,
                    font: fonts['regular'],
                  ),
                ),
                // Bottom Right: Email
                pw.Text(
                  userEmail ?? userName,
                  style: pw.TextStyle(
                    color: _C.gold,
                    fontSize: 7,
                    font: fonts['regular'],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================
  static Future<String> _generateMindsetAnalysis(
    UserDashboard dash,
    String name,
  ) async {
    try {
      return await ReportAiService.generateMindsetAnalysis(
        dashboard: dash,
        userName: name,
      );
    } catch (e) {
      logE('Mindset analysis generation error: $e');
      return _fallbackAnalysis(name, dash);
    }
  }

  static String _fallbackAnalysis(String name, UserDashboard dash) {
    return ReportAiService.generateDynamicFallback(
      dashboard: dash,
      userName: name,
    );
  }

  static Future<Map<String, pw.Font>> _loadFonts() async {
    Future<pw.Font> loadOrFallback(
      Future<pw.Font> Function() loader,
      pw.Font Function() fallback,
    ) async {
      try {
        return await loader();
      } catch (_) {
        return fallback();
      }
    }

    final regular = await loadOrFallback(
      PdfGoogleFonts.interRegular,
      pw.Font.helvetica,
    );
    final bold = await loadOrFallback(
      PdfGoogleFonts.interBold,
      pw.Font.helveticaBold,
    );
    final italic = await loadOrFallback(
      PdfGoogleFonts.interItalic,
      pw.Font.helveticaOblique,
    );
    final boldItalic = await loadOrFallback(
      PdfGoogleFonts.interMedium,
      pw.Font.helveticaBoldOblique,
    );
    final emoji = await loadOrFallback(
      PdfGoogleFonts.notoColorEmoji,
      () => regular,
    );
    final fallback = await loadOrFallback(
      PdfGoogleFonts.notoSansRegular,
      () => regular,
    );
    final playfairBold = await loadOrFallback(
      PdfGoogleFonts.playfairDisplayBold,
      () => bold,
    );
    final playfairItalic = await loadOrFallback(
      PdfGoogleFonts.playfairDisplayItalic,
      () => italic,
    );

    return {
      'regular': regular,
      'bold': bold,
      'italic': italic,
      'boldItalic': boldItalic,
      'emoji': emoji,
      'fallback': fallback,
      'playfairBold': playfairBold,
      'playfairItalic': playfairItalic,
    };
  }
}
