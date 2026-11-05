// certificate_service.dart — Luxury Achievement Certificate
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/widgets/logger.dart';
export 'package:time_chart/widgets/logger.dart' show logI, logE;

// ─────────────────────────────────────────────────────────────────────────────
// COLORS — Royal Parchment & Deep Imperial Navy + Burnished Gold Palette
// Harmonizes seamlessly with the PDF Report Theme
// ─────────────────────────────────────────────────────────────────────────────
class _C {
  static const parchment = PdfColor.fromInt(
    0xFFFDFBF7,
  ); // Warm luxury parchment base (matches report theme)
  static const parchmentSoft = PdfColor.fromInt(
    0xFFF5EFE6,
  ); // Soft antique parchment shading
  static const cardBg = PdfColors.white; // Pure crisp white card background
  static const cardBgSoft = PdfColor.fromInt(0xFFFAF8F5); // Subtle ivory card
  static const navy = PdfColor.fromInt(
    0xFF0F172A,
  ); // Deep Imperial Slate Navy (primary text & title)
  static const navyLight = PdfColor.fromInt(0xFF334155); // Muted slate navy
  static const gold = PdfColor.fromInt(0xFFC59B27); // Burnished Metallic Gold
  static const goldDark = PdfColor.fromInt(0xFF9A7314); // Deep Antique Gold
  static const textMuted = PdfColor.fromInt(0xFF64748B); // Slate subtitle text
  static const borderLight = PdfColor.fromInt(
    0xFFE2E8F0,
  ); // Subtle inner divider
  static const white = PdfColors.white;

  static PdfColor tierColor(String t) {
    switch (t.toLowerCase()) {
      case 'nova':
        return const PdfColor.fromInt(0xFFFF4D6A);
      case 'radiant':
        return const PdfColor.fromInt(0xFFF59E0B);
      case 'prism':
        return const PdfColor.fromInt(0xFFAB47BC);
      case 'crystal':
        return const PdfColor.fromInt(0xFF29B6F6);
      case 'blaze':
        return const PdfColor.fromInt(0xFF06B6D4);
      case 'ember':
        return const PdfColor.fromInt(0xFF10B981);
      case 'flame':
        return const PdfColor.fromInt(0xFFF97316);
      case 'spark':
        return const PdfColor.fromInt(0xFFFFCA28);
      default:
        return const PdfColor.fromInt(0xFFFFCA28);
    }
  }
}

extension _Op on PdfColor {
  PdfColor op(double o) => PdfColor(red, green, blue, o);
}

// ─────────────────────────────────────────────────────────────────────────────
// SERVICE
// ─────────────────────────────────────────────────────────────────────────────
class CertificateService {
  CertificateService._();

  static Future<Uint8List> generate({
    required UserDashboard dashboard,
    required String userName,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
    void Function(int step, int total, String msg)? onProgress,
  }) async {
    logI('🎓 [Certificate] Generating luxury award for "$userName"');
    onProgress?.call(1, 3, 'Loading fonts & assets...');
    final fonts = await _loadFonts();

    Uint8List? resolvedLogo = appLogoBytes;
    if (resolvedLogo == null) {
      try {
        final data = await rootBundle.load('assets/icons/splash_logo.png');
        resolvedLogo = data.buffer.asUint8List();
      } catch (_) {}
    }

    onProgress?.call(2, 3, 'Building certificate layout...');
    final pdf = pw.Document(
      title: '$userName — Performance Certificate',
      author: 'Time Chart Platform',
    );

    final s = dashboard.overview.summary;
    final tier = _resolveTier(dashboard, s);
    final tc = _C.tierColor(tier);

    pdf.addPage(
      pw.Page(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4.landscape,
          theme: pw.ThemeData.withFont(
            base: _f(fonts, 'regular'),
            bold: _f(fonts, 'bold'),
            italic: _f(fonts, 'italic'),
          ),
          margin: pw.EdgeInsets.zero,
          buildBackground: (_) => _background(tc),
        ),
        build: (_) => _page(
          fonts,
          dashboard,
          userName,
          profileImageBytes,
          resolvedLogo,
          s,
          tier,
          tc,
        ),
      ),
    );

    onProgress?.call(3, 3, 'Done!');
    return pdf.save();
  }

  static pw.Page buildPdfPage(
    pw.PageTheme pageTheme,
    Map<String, pw.Font> fonts,
    Map<String, dynamic> jsonData,
    String userName, {
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
  }) {
    final dashboard = UserDashboard.fromJson(jsonData);
    final s = dashboard.overview.summary;
    final tier = _resolveTier(dashboard, s);
    final tc = _C.tierColor(tier);

    return pw.Page(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4.landscape,
        theme: pw.ThemeData.withFont(
          base: _f(fonts, 'regular'),
          bold: _f(fonts, 'bold'),
          italic: _f(fonts, 'italic'),
          fontFallback: [
            fonts['fallback'] ?? _f(fonts, 'regular'),
            fonts['emoji'] ?? _f(fonts, 'regular'),
          ],
        ),
        margin: pw.EdgeInsets.zero,
        buildBackground: (_) => _background(tc),
      ),
      build: (_) => _page(
        fonts,
        dashboard,
        userName,
        profileImageBytes,
        appLogoBytes,
        s,
        tier,
        tc,
      ),
    );
  }

  static Future<void> share({
    required UserDashboard dashboard,
    required String userName,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
  }) async {
    final bytes = await generate(
      dashboard: dashboard,
      userName: userName,
      profileImageBytes: profileImageBytes,
      appLogoBytes: appLogoBytes,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${userName.replaceAll(' ', '_')}_certificate.pdf',
    );
  }

  static Future<void> printOrSave({
    required UserDashboard dashboard,
    required String userName,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
  }) async {
    await Printing.layoutPdf(
      name: '$userName — Performance Certificate',
      onLayout: (_) => generate(
        dashboard: dashboard,
        userName: userName,
        profileImageBytes: profileImageBytes,
        appLogoBytes: appLogoBytes,
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────
  // BACKGROUND: LUXURY PARCHMENT WITH SUBTLE EMBOSSED WATERMARK
  // NO harsh criss-cross grid! Clean, authentic diploma texture.
  // ───────────────────────────────────────────────────────────────
  static pw.Widget _background(PdfColor tc) {
    return pw.Stack(
      children: [
        // 1. Royal Warm Parchment base gradient (matches PDF theme)
        pw.Positioned.fill(
          child: pw.Container(
            decoration: pw.BoxDecoration(
              gradient: pw.LinearGradient(
                colors: [_C.parchment, _C.parchmentSoft],
                begin: pw.Alignment.topLeft,
                end: pw.Alignment.bottomRight,
              ),
            ),
          ),
        ),

        // 2. Corner filigree arcs (strictly in outer corners, NO lines across text)
        pw.Positioned.fill(
          child: pw.CustomPaint(
            size: const PdfPoint(841.89, 595.28),
            painter: (canvas, sz) {
              // Delicate corner decorative curves
              canvas.setStrokeColor(_C.goldDark.op(0.12));
              canvas.setLineWidth(0.6);
              // Top-left corner decorative arc
              canvas.drawEllipse(24, sz.y - 24, 75, 75);
              // Top-right corner decorative arc
              canvas.drawEllipse(sz.x - 24, sz.y - 24, 75, 75);
              // Bottom-left corner decorative arc
              canvas.drawEllipse(24, 24, 75, 75);
              // Bottom-right corner decorative arc
              canvas.drawEllipse(sz.x - 24, 24, 75, 75);
              canvas.strokePath();
            },
          ),
        ),

        // 3. Primary outer burnished gold border
        pw.Positioned(
          left: 18,
          top: 18,
          right: 18,
          bottom: 18,
          child: pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _C.gold, width: 2.5),
            ),
          ),
        ),

        // 4. Secondary inset border
        pw.Positioned(
          left: 24,
          top: 24,
          right: 24,
          bottom: 24,
          child: pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _C.goldDark.op(0.4), width: 0.8),
            ),
          ),
        ),

        // 5. Inset hairline tier accent border
        pw.Positioned(
          left: 28,
          top: 28,
          right: 28,
          bottom: 28,
          child: pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: tc.op(0.35), width: 0.5),
            ),
          ),
        ),

        // 6. Corner rosettes
        pw.Positioned(left: 24, top: 24, child: _corner(54, false, false, tc)),
        pw.Positioned(right: 24, top: 24, child: _corner(54, true, false, tc)),
        pw.Positioned(
          left: 24,
          bottom: 24,
          child: _corner(54, false, true, tc),
        ),
        pw.Positioned(
          right: 24,
          bottom: 24,
          child: _corner(54, true, true, tc),
        ),

        // 7. Edge midpoint diamond flourishes
        pw.Positioned(top: 21, left: 841.89 / 2 - 8, child: _edgeDiamond(tc)),
        pw.Positioned(
          bottom: 21,
          left: 841.89 / 2 - 8,
          child: _edgeDiamond(tc),
        ),
      ],
    );
  }

  static pw.Widget _corner(double sz, bool fH, bool fV, PdfColor tc) {
    final l = !fH;
    final t = !fV;
    return pw.SizedBox(
      width: sz,
      height: sz,
      child: pw.Stack(
        children: [
          pw.Positioned(
            top: t ? 0 : null,
            bottom: t ? null : 0,
            left: l ? 0 : null,
            right: l ? null : 0,
            child: pw.Container(width: sz, height: 2.5, color: _C.gold),
          ),
          pw.Positioned(
            top: t ? 0 : null,
            bottom: t ? null : 0,
            left: l ? 0 : null,
            right: l ? null : 0,
            child: pw.Container(width: 2.5, height: sz, color: _C.gold),
          ),
          pw.Positioned(
            top: t ? 4 : null,
            bottom: t ? null : 4,
            left: l ? 4 : null,
            right: l ? null : 4,
            child: pw.Container(
              width: sz - 8,
              height: 0.8,
              color: _C.goldDark.op(0.5),
            ),
          ),
          pw.Positioned(
            top: t ? 4 : null,
            bottom: t ? null : 4,
            left: l ? 4 : null,
            right: l ? null : 4,
            child: pw.Container(
              width: 0.8,
              height: sz - 8,
              color: _C.goldDark.op(0.5),
            ),
          ),
          // Diamond stud ornament
          pw.Positioned(
            top: t ? 10 : null,
            bottom: t ? null : 10,
            left: l ? 10 : null,
            right: l ? null : 10,
            child: pw.Transform.rotate(
              angle: math.pi / 4,
              child: pw.Container(
                width: 9,
                height: 9,
                decoration: pw.BoxDecoration(
                  color: tc,
                  border: pw.Border.all(color: _C.gold, width: 0.8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _edgeDiamond(PdfColor tc) {
    return pw.Transform.rotate(
      angle: math.pi / 4,
      child: pw.Container(
        width: 11,
        height: 11,
        decoration: pw.BoxDecoration(
          color: tc,
          border: pw.Border.all(color: _C.gold, width: 1),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────
  // PAGE (A4 landscape = 841.89 × 595.28 pt)
  // Perfectly balanced layout using all available space
  // ───────────────────────────────────────────────────────────────
  static pw.Widget _page(
    Map<String, pw.Font> fonts,
    UserDashboard dashboard,
    String userName,
    Uint8List? profileImageBytes,
    Uint8List? appLogoBytes,
    DashboardSummary s,
    String tier,
    PdfColor tc,
  ) {
    final now = DateTime.now();

    // ── Pre-resolve all real display values ──
    final totalPoints = _resolvePoints(dashboard, s);
    final ptsStr = _fmt(totalPoints);
    final rankStr = _resolveRank(dashboard, s, totalPoints);
    final compRate = _resolveCompletionRate(dashboard, s);
    final rateStr = '${compRate.toStringAsFixed(0)}%';
    final curStreak = '${_resolveCurrentStreak(dashboard, s)} days';
    final bestStreak = '${_resolveLongestStreak(dashboard, s)} days';
    final ratingVal = _resolveRating(dashboard, s);
    final ratingStr = ratingVal.toStringAsFixed(
      1,
    ); // Always show real value, even 0.0
    final avgProgress = _resolveProgress(dashboard, s, compRate);
    final progressStr = '$avgProgress%';
    final tierLabel = tier.toUpperCase();

    // Display Name normalization & scaling
    final cleanName = userName.trim().isEmpty
        ? 'Valued Achiever'
        : userName.trim();
    double nameSize = 38;
    if (cleanName.length > 28) {
      nameSize = 24;
    } else if (cleanName.length > 18) {
      nameSize = 30;
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(54, 46, 54, 46),
      child: pw.Stack(
        children: [
          // ── Main Centered Presentation Body ──
          pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              // ============================================================
              // 1. BRAND + HEADER
              // ============================================================
              pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    'T I M E   C H A R T',
                    style: pw.TextStyle(
                      font: _f(fonts, 'ralewayBold', 'bold'),
                      fontSize: 11.5,
                      letterSpacing: 9,
                      color: _C.goldDark,
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  _ornamentRow(tc),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    'Certificate of Excellence',
                    style: pw.TextStyle(
                      font: _f(fonts, 'playfairBold', 'calligraphy'),
                      fontSize: 27,
                      color: _C.navy,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'PERFORMANCE & PRODUCTIVITY ACHIEVEMENT',
                    style: pw.TextStyle(
                      font: _f(fonts, 'ralewayMedium', 'regular'),
                      fontSize: 7.5,
                      letterSpacing: 3.5,
                      color: _C.goldDark,
                    ),
                  ),
                ],
              ),

              // ============================================================
              // 2. RECIPIENT PRESENTATION
              // ============================================================
              pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    'This certificate is proudly presented to',
                    style: pw.TextStyle(
                      font: _f(fonts, 'italic', 'regular'),
                      fontSize: 9.5,
                      color: _C.textMuted,
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    cleanName,
                    style: pw.TextStyle(
                      font: _f(fonts, 'playfairBold', 'calligraphy'),
                      fontSize: nameSize,
                      color: _C.navy,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.SizedBox(height: 6),
                  // Regal underline with diamond center
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Container(
                        width: 70,
                        height: 1.2,
                        decoration: pw.BoxDecoration(
                          gradient: pw.LinearGradient(
                            colors: [_C.parchmentSoft, _C.gold],
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 8),
                      pw.Transform.rotate(
                        angle: math.pi / 4,
                        child: pw.Container(
                          width: 7,
                          height: 7,
                          decoration: pw.BoxDecoration(
                            color: tc,
                            border: pw.Border.all(color: _C.gold, width: 0.8),
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 8),
                      pw.Container(
                        width: 70,
                        height: 1.2,
                        decoration: pw.BoxDecoration(
                          gradient: pw.LinearGradient(
                            colors: [_C.gold, _C.parchmentSoft],
                          ),
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 8),
                  pw.SizedBox(
                    width: 530,
                    child: pw.Text(
                      'In recognition of outstanding dedication to personal growth, '
                      'exceptional productivity, and consistent achievement demonstrated '
                      'across the Time Chart Platform.',
                      style: pw.TextStyle(
                        font: _f(fonts, 'italic', 'regular'),
                        fontSize: 8.5,
                        color: _C.navyLight,
                        lineSpacing: 2,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ],
              ),

              // ============================================================
              // 3. ACHIEVEMENT SUMMARY MATRIX (Width 590pt, White Card)
              // ============================================================
              pw.Container(
                width: 590,
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 9,
                  horizontal: 16,
                ),
                decoration: pw.BoxDecoration(
                  color: _C.cardBg,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: _C.gold.op(0.45), width: 1.2),
                ),
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    // Panel heading
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        pw.Container(width: 30, height: 0.6, color: _C.gold),
                        pw.SizedBox(width: 8),
                        pw.Text(
                          'ACHIEVEMENT & PRODUCTIVITY SUMMARY',
                          style: pw.TextStyle(
                            font: _f(fonts, 'ralewayBold', 'bold'),
                            fontSize: 7,
                            letterSpacing: 2.8,
                            color: _C.goldDark,
                          ),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Container(width: 30, height: 0.6, color: _C.gold),
                      ],
                    ),
                    pw.SizedBox(height: 7),
                    pw.Container(height: 0.5, color: _C.borderLight),
                    pw.SizedBox(height: 8),

                    // 6 Core Metrics Columns (Crisp High-Contrast Dark Text)
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        _statCell(fonts, 'GLOBAL RANK', rankStr, _C.navy),
                        _vDiv(),
                        _statCell(fonts, 'TOTAL POINTS', ptsStr, _C.navy),
                        _vDiv(),
                        _statCell(fonts, 'COMPLETION', rateStr, _C.navy),
                        _vDiv(),
                        _statCell(fonts, 'CUR. STREAK', curStreak, _C.navy),
                        _vDiv(),
                        _statCell(fonts, 'BEST STREAK', bestStreak, _C.navy),
                        _vDiv(),
                        _statCell(fonts, 'AVG RATING', ratingStr, _C.navy),
                      ],
                    ),

                    pw.SizedBox(height: 8),
                    pw.Container(height: 0.5, color: _C.borderLight),
                    pw.SizedBox(height: 6),

                    // Progress track row
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        // Tier badge
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: pw.BoxDecoration(
                            color: tc.op(0.15),
                            borderRadius: pw.BorderRadius.circular(3),
                            border: pw.Border.all(
                              color: tc.op(0.5),
                              width: 0.6,
                            ),
                          ),
                          child: pw.Text(
                            'TIER: $tierLabel',
                            style: pw.TextStyle(
                              font: _f(fonts, 'ralewayBold', 'bold'),
                              fontSize: 6,
                              letterSpacing: 1.2,
                              color: tc,
                            ),
                          ),
                        ),
                        pw.SizedBox(width: 14),
                        pw.Text(
                          'AVG PROGRESS',
                          style: pw.TextStyle(
                            font: _f(fonts, 'ralewayMedium', 'regular'),
                            fontSize: 6.5,
                            letterSpacing: 1.8,
                            color: _C.textMuted,
                          ),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Text(
                          progressStr,
                          style: pw.TextStyle(
                            font: _f(fonts, 'monoBold', 'bold'),
                            fontSize: 12.5,
                            color: tc,
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        // Mini progress bar
                        pw.Stack(
                          children: [
                            pw.Container(
                              width: 140,
                              height: 5,
                              decoration: pw.BoxDecoration(
                                color: _C.borderLight,
                                borderRadius: pw.BorderRadius.circular(3),
                              ),
                            ),
                            pw.Container(
                              width: 140 * (avgProgress / 100).clamp(0.0, 1.0),
                              height: 5,
                              decoration: pw.BoxDecoration(
                                color: tc,
                                borderRadius: pw.BorderRadius.circular(3),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ============================================================
              // 4. FOOTER: DATE | SEAL | TIME CHART PLATFORM + LOGO
              // ============================================================
              pw.SizedBox(
                width: 710,
                height: 94,
                child: pw.Stack(
                  alignment: pw.Alignment.center,
                  children: [
                    // ── Dead Center: Official Seal Medallion ──
                    pw.Align(
                      alignment: pw.Alignment.center,
                      child: pw.Column(
                        mainAxisSize: pw.MainAxisSize.min,
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.Container(
                            width: 76,
                            height: 76,
                            decoration: pw.BoxDecoration(
                              shape: pw.BoxShape.circle,
                              border: pw.Border.all(color: _C.gold, width: 2),
                              color: _C.cardBg,
                            ),
                            alignment: pw.Alignment.center,
                            child: pw.Container(
                              width: 66,
                              height: 66,
                              decoration: pw.BoxDecoration(
                                shape: pw.BoxShape.circle,
                                border: pw.Border.all(
                                  color: tc.op(0.7),
                                  width: 1,
                                ),
                                color: _C.cardBgSoft,
                              ),
                              child: pw.Column(
                                mainAxisAlignment: pw.MainAxisAlignment.center,
                                children: [
                                  pw.Transform.rotate(
                                    angle: math.pi / 4,
                                    child: pw.Container(
                                      width: 5,
                                      height: 5,
                                      color: _C.goldDark,
                                    ),
                                  ),
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    tier[0].toUpperCase(),
                                    style: pw.TextStyle(
                                      font: _f(fonts, 'playfairBold', 'bold'),
                                      fontSize: 18,
                                      color: tc,
                                    ),
                                  ),
                                  pw.Text(
                                    tierLabel,
                                    style: pw.TextStyle(
                                      font: _f(fonts, 'ralewayBold', 'bold'),
                                      fontSize: 5,
                                      letterSpacing: 1,
                                      color: _C.goldDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            'OFFICIAL SEAL',
                            style: pw.TextStyle(
                              font: _f(fonts, 'ralewayMedium', 'regular'),
                              fontSize: 5.5,
                              letterSpacing: 1.5,
                              color: _C.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Left: Date & Certificate ID ──
                    pw.Align(
                      alignment: pw.Alignment.centerLeft,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Text(
                            'DATE OF ISSUE',
                            style: pw.TextStyle(
                              font: _f(fonts, 'ralewayMedium', 'regular'),
                              fontSize: 6,
                              letterSpacing: 2,
                              color: _C.textMuted,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            _dateStr(now),
                            style: pw.TextStyle(
                              font: _f(fonts, 'monoBold', 'bold'),
                              fontSize: 10.5,
                              color: _C.navy,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            'CERT-${dashboard.userId.substring(0, math.min(8, dashboard.userId.length)).toUpperCase()}',
                            style: pw.TextStyle(
                              font: _f(fonts, 'mono', 'regular'),
                              fontSize: 7,
                              color: _C.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Right: Time Chart Platform with App Logo ──
                    pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          // App Logo + Platform Title
                          pw.Row(
                            mainAxisSize: pw.MainAxisSize.min,
                            crossAxisAlignment: pw.CrossAxisAlignment.center,
                            children: [
                              _safeImage(
                                appLogoBytes,
                                28,
                                28,
                                pw.BoxFit.contain,
                                4,
                                _vectorLogo(),
                              ),
                              pw.SizedBox(width: 8),
                              pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text(
                                    'Time Chart Platform',
                                    style: pw.TextStyle(
                                      font: _f(fonts, 'playfairBold', 'bold'),
                                      fontSize: 13,
                                      color: _C.navy,
                                    ),
                                  ),
                                  pw.Text(
                                    'VERIFIED BY PLATFORM',
                                    style: pw.TextStyle(
                                      font: _f(
                                        fonts,
                                        'ralewayMedium',
                                        'regular',
                                      ),
                                      fontSize: 5.5,
                                      letterSpacing: 1.8,
                                      color: _C.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          pw.SizedBox(height: 5),
                          // Signature line
                          pw.Container(
                            width: 140,
                            height: 0.8,
                            color: _C.gold.op(0.55),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            'AUTHENTICATED DIGITAL CREDENTIAL',
                            style: pw.TextStyle(
                              font: _f(fonts, 'ralewayMedium', 'regular'),
                              fontSize: 4.8,
                              letterSpacing: 1.2,
                              color: _C.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // ── Top Left: QR Code (76x76 square) ──
          pw.Positioned(
            left: 0,
            top: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  width: 76,
                  height: 76,
                  padding: const pw.EdgeInsets.all(3.5),
                  decoration: pw.BoxDecoration(
                    color: _C.white,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: _C.gold, width: 1.8),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: AppLinks.certificateVerifyUrl(dashboard.userId),
                    color: _C.navy,
                    drawText: false,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'SCAN TO VERIFY',
                  style: pw.TextStyle(
                    font: _f(fonts, 'ralewayBold', 'bold'),
                    fontSize: 5.8,
                    letterSpacing: 1.4,
                    color: _C.goldDark,
                  ),
                ),
                pw.Text(
                  'OFFICIAL CREDENTIAL',
                  style: pw.TextStyle(
                    font: _f(fonts, 'ralewayMedium', 'regular'),
                    fontSize: 4.5,
                    letterSpacing: 1,
                    color: _C.textMuted,
                  ),
                ),
              ],
            ),
          ),

          // ── Top Right: User Profile (Exact same 76x76 square!) ──
          pw.Positioned(
            right: 0,
            top: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  width: 76,
                  height: 76,
                  decoration: pw.BoxDecoration(
                    color: _C.cardBg,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: _C.gold, width: 1.8),
                  ),
                  alignment: pw.Alignment.center,
                  child: _safeImage(
                    profileImageBytes,
                    76,
                    76,
                    pw.BoxFit.cover,
                    5,
                    pw.Stack(
                      alignment: pw.Alignment.center,
                      children: [
                        pw.Container(
                          decoration: pw.BoxDecoration(
                            gradient: pw.LinearGradient(
                              colors: [_C.cardBg, _C.parchmentSoft],
                              begin: pw.Alignment.topLeft,
                              end: pw.Alignment.bottomRight,
                            ),
                          ),
                        ),
                        pw.Column(
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          children: [
                            pw.Text(
                              _initials(cleanName),
                              style: pw.TextStyle(
                                font: _f(fonts, 'playfairBold', 'bold'),
                                fontSize: 24,
                                color: _C.navy,
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: pw.BoxDecoration(
                                color: tc.op(0.15),
                                borderRadius: pw.BorderRadius.circular(3),
                                border: pw.Border.all(
                                  color: tc.op(0.5),
                                  width: 0.5,
                                ),
                              ),
                              child: pw.Text(
                                tierLabel,
                                style: pw.TextStyle(
                                  font: _f(fonts, 'ralewayBold', 'bold'),
                                  fontSize: 4.5,
                                  letterSpacing: 1,
                                  color: tc,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'VERIFIED ACHIEVER',
                  style: pw.TextStyle(
                    font: _f(fonts, 'ralewayBold', 'bold'),
                    fontSize: 5.8,
                    letterSpacing: 1.4,
                    color: _C.goldDark,
                  ),
                ),
                pw.Text(
                  'MEMBER PROFILE',
                  style: pw.TextStyle(
                    font: _f(fonts, 'ralewayMedium', 'regular'),
                    fontSize: 4.5,
                    letterSpacing: 1,
                    color: _C.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────
  // HELPERS
  // ───────────────────────────────────────────────────────────────

  static pw.Widget _ornamentRow(PdfColor tc) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        _hLine(42, tc),
        pw.SizedBox(width: 7),
        pw.Transform.rotate(
          angle: math.pi / 4,
          child: pw.Container(width: 5.5, height: 5.5, color: tc),
        ),
        pw.SizedBox(width: 4),
        pw.Transform.rotate(
          angle: math.pi / 4,
          child: pw.Container(width: 3.5, height: 3.5, color: _C.goldDark),
        ),
        pw.SizedBox(width: 4),
        pw.Transform.rotate(
          angle: math.pi / 4,
          child: pw.Container(width: 5.5, height: 5.5, color: tc),
        ),
        pw.SizedBox(width: 7),
        _hLine(42, tc),
      ],
    );
  }

  static pw.Widget _hLine(double w, PdfColor tc) => pw.Container(
    width: w,
    height: 1.5,
    decoration: pw.BoxDecoration(
      gradient: pw.LinearGradient(
        colors: [_C.parchmentSoft, tc, _C.parchmentSoft],
      ),
    ),
  );

  static pw.Widget _vDiv() => pw.Container(
    width: 0.6,
    height: 36,
    color: _C.gold.op(0.3),
    margin: const pw.EdgeInsets.symmetric(horizontal: 4),
  );

  static pw.Widget _statCell(
    Map<String, pw.Font> fonts,
    String label,
    String value,
    PdfColor color,
  ) {
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          value,
          style: pw.TextStyle(
            font: _f(fonts, 'monoBold', 'bold'),
            fontSize: 15,
            color: color,
          ),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          label,
          style: pw.TextStyle(
            font: _f(fonts, 'ralewayMedium', 'regular'),
            fontSize: 5.5,
            letterSpacing: 0.8,
            color: _C.textMuted,
          ),
          textAlign: pw.TextAlign.center,
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────
  // REAL DATA RESOLUTION HELPERS
  // ───────────────────────────────────────────────────────────────

  static String _resolveTier(UserDashboard d, DashboardSummary s) {
    if (s.bestTierAchieved.isNotEmpty &&
        s.bestTierAchieved.toLowerCase() != 'none') {
      return s.bestTierAchieved;
    }
    if (d.rewards.bestTierAchieved.isNotEmpty &&
        d.rewards.bestTierAchieved.toLowerCase() != 'none') {
      return d.rewards.bestTierAchieved;
    }
    return 'spark';
  }

  static int _resolvePoints(UserDashboard d, DashboardSummary s) {
    if (s.totalPoints > 0) return s.totalPoints;
    if (d.rewards.totalPoints > 0) return d.rewards.totalPoints;
    if (d.overview.dailyTasksStats.totalDayTasksPoints > 0) {
      return d.overview.dailyTasksStats.totalDayTasksPoints;
    }
    return 0;
  }

  static String _resolveRank(UserDashboard d, DashboardSummary s, int points) {
    // Always show the real rank from DB, even if it's 0
    return '#${s.globalRank}';
  }

  static double _resolveCompletionRate(UserDashboard d, DashboardSummary s) {
    if (s.completionRateAll > 0) return s.completionRateAll;
    if (d.overview.dailyTasksStats.dayTasksCompletionRate > 0) {
      return d.overview.dailyTasksStats.dayTasksCompletionRate;
    }
    if (s.completionRateWeek > 0) return s.completionRateWeek;
    if (s.completionRateToday > 0) return s.completionRateToday;
    return 0.0;
  }

  static int _resolveCurrentStreak(UserDashboard d, DashboardSummary s) {
    if (s.currentStreak > 0) return s.currentStreak;
    if (d.streaks.currentStreak > 0) return d.streaks.currentStreak;
    return 0;
  }

  static int _resolveLongestStreak(UserDashboard d, DashboardSummary s) {
    if (s.longestStreak > 0) return s.longestStreak;
    if (d.streaks.longestStreak > 0) return d.streaks.longestStreak;
    final cur = _resolveCurrentStreak(d, s);
    return cur > 0 ? cur : 0;
  }

  /// Returns the real average rating/mood score, or 0.0 if not available.
  /// NEVER returns a fabricated value — UI shows "—" when this is 0.
  static double _resolveRating(UserDashboard d, DashboardSummary s) {
    if (s.averageRating > 0) return s.averageRating;
    if (d.overview.dailyTasksStats.dayTasksCompletionRating > 0) {
      return d.overview.dailyTasksStats.dayTasksCompletionRating;
    }
    // Try mood as a proxy rating (mood is on 1–10 scale, convert to 0–5)
    if (d.mood.averageMoodLast7Days > 0) {
      return (d.mood.averageMoodLast7Days / 2).clamp(0.0, 5.0);
    }
    return 0.0; // Real zero — no fake fallback
  }

  static int _resolveProgress(
    UserDashboard d,
    DashboardSummary s,
    double compRate,
  ) {
    if (s.averageProgress > 0) return s.averageProgress;
    if (d.overview.dailyTasksStats.totalDayTasksProgress > 0) {
      return d.overview.dailyTasksStats.totalDayTasksProgress;
    }
    if (compRate > 0) return compRate.round();
    return 0;
  }

  // ───────────────────────────────────────────────────────────────
  // UTILITIES
  // ───────────────────────────────────────────────────────────────

  static pw.Font _f(
    Map<String, pw.Font> fonts,
    String key, [
    String fallbackKey = 'regular',
  ]) {
    return fonts[key] ??
        fonts[fallbackKey] ??
        fonts['regular'] ??
        pw.Font.helvetica();
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return 'U';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  static String _fmt(num v) {
    final i = v.toInt();
    if (i >= 1000000) return '${(i / 1000000).toStringAsFixed(1)}M';
    if (i >= 1000) return '${(i / 1000).toStringAsFixed(1)}K';
    return '$i';
  }

  static String _dateStr(DateTime d) {
    const m = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  static pw.Widget _safeImage(
    Uint8List? bytes,
    double w,
    double h,
    pw.BoxFit fit,
    double radius,
    pw.Widget fallback,
  ) {
    if (bytes == null || bytes.isEmpty) return fallback;
    try {
      final img = pw.MemoryImage(bytes);
      return pw.ClipRRect(
        horizontalRadius: radius,
        verticalRadius: radius,
        child: pw.Image(img, width: w, height: h, fit: fit),
      );
    } catch (_) {
      return fallback;
    }
  }

  static pw.Widget _vectorLogo() {
    return pw.Container(
      width: 28,
      height: 28,
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: _C.gold, width: 1.2),
        color: _C.cardBg,
      ),
      alignment: pw.Alignment.center,
      child: pw.Transform.rotate(
        angle: math.pi / 4,
        child: pw.Container(
          width: 8,
          height: 8,
          decoration: pw.BoxDecoration(
            color: _C.goldDark,
            borderRadius: pw.BorderRadius.circular(1),
          ),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────
  // FONTS
  // ───────────────────────────────────────────────────────────────
  static Future<Map<String, pw.Font>> _loadFonts() async {
    try {
      return {
        'calligraphy': await PdfGoogleFonts.greatVibesRegular(),
        'playfairBold': await PdfGoogleFonts.playfairDisplayBold(),
        'regular': await PdfGoogleFonts.nunitoSansRegular(),
        'bold': await PdfGoogleFonts.nunitoSansBold(),
        'italic': await PdfGoogleFonts.nunitoSansItalic(),
        'mono': await PdfGoogleFonts.robotoMonoRegular(),
        'monoBold': await PdfGoogleFonts.robotoMonoBold(),
        'ralewayBold': await PdfGoogleFonts.ralewayBold(),
        'ralewayMedium': await PdfGoogleFonts.ralewayMedium(),
        'emoji': await PdfGoogleFonts.notoColorEmoji(),
      };
    } catch (e) {
      logE('Font load failed: $e');
      return {
        'calligraphy': pw.Font.timesItalic(),
        'playfairBold': pw.Font.timesBold(),
        'regular': pw.Font.helvetica(),
        'bold': pw.Font.helveticaBold(),
        'italic': pw.Font.helveticaOblique(),
        'mono': pw.Font.courier(),
        'monoBold': pw.Font.courierBold(),
        'ralewayBold': pw.Font.helveticaBold(),
        'ralewayMedium': pw.Font.helvetica(),
        'emoji': pw.Font.helvetica(),
      };
    }
  }
}
