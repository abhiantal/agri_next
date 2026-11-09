// ============================================================
// FILE: lib/features/study_notes/studybook/services/study_note_pdf_service.dart
// PURPOSE: Executive Academic PDF Engine: Full-Bleed Canvas, Cornell Layout & Typography
// MODULE: StudyBook Academic Learning System & Notebook Engine
// ============================================================

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';

class StudyNotePdfService {
  StudyNotePdfService._();

  /// Sanitizes text to remove emojis or characters unsupported by PDF standard fonts
  static String _cleanText(String input) {
    if (input.isEmpty) return '';
    // Strip emojis and high surrogates that standard PDF fonts cannot render
    return input.replaceAll(
      RegExp(
        r'[\u{1F600}-\u{1F64F}|\u{1F300}-\u{1F5FF}|\u{1F680}-\u{1F6FF}|\u{1F700}-\u{1F77F}|\u{1F780}-\u{1F7FF}|\u{1F800}-\u{1F8FF}|\u{1F900}-\u{1F9FF}|\u{1FA00}-\u{1FA6F}|\u{1FA70}-\u{1FAFF}|\u{2600}-\u{26FF}|\u{2700}-\u{27BF}|\u{FE00}-\u{FE0F}]',
        unicode: true,
      ),
      '',
    );
  }

  /// Generate high-quality A4 PDF Document bytes from a NoteModel
  static Future<Uint8List> generateNotePdf({
    required NoteModel note,
    String? subjectName,
  }) async {
    final cleanTitle = _cleanText(note.title.isNotEmpty ? note.title : 'Study Note');
    final pdf = pw.Document(
      title: cleanTitle,
      author: 'TimeChart StudyBook',
    );

    // Load fonts (with fallback to built-in Helvetica for offline reliability)
    pw.Font fontRegular;
    pw.Font fontBold;
    pw.Font fontItalic;

    try {
      fontRegular = await PdfGoogleFonts.interRegular();
      fontBold = await PdfGoogleFonts.interBold();
      fontItalic = await PdfGoogleFonts.interItalic();
    } catch (e) {
      logW('⚠️ Failed to load Google Fonts, falling back to Helvetica: $e');
      fontRegular = pw.Font.helvetica();
      fontBold = pw.Font.helveticaBold();
      fontItalic = pw.Font.helveticaOblique();
    }

    final primaryColor = PdfColor.fromHex('#4338CA'); // Deep Academic Indigo
    final secondaryColor = PdfColor.fromHex('#0284C7'); // Academic Sky
    final darkTextColor = PdfColor.fromHex('#0F172A'); // Slate 900
    final bodyTextColor = PdfColor.fromHex('#334155'); // Slate 700
    final mutedTextColor = PdfColor.fromHex('#64748B'); // Slate 500
    final cardBgColor = PdfColor.fromHex('#F8FAFC'); // Slate 50
    final borderColor = PdfColor.fromHex('#E2E8F0'); // Slate 200

    final paperToneStr = note.academicMeta['paper_tone']?.toString() ?? 'ivory';
    final isDarkTone = paperToneStr == 'dark';

    // Process, auto-crop, and intelligently paginate canvas / attached images
    final List<Uint8List> processedImages = [];
    for (final url in note.mediaUrls) {
      try {
        final lower = url.toLowerCase();
        if (lower.endsWith('.png') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg')) {
          final file = File(url);
          if (file.existsSync()) {
            final rawBytes = await file.readAsBytes();
            if (rawBytes.isNotEmpty) {
              if (url.contains('canvas_') || note.noteType == 'canvas') {
                try {
                  final decoded = img.decodeImage(rawBytes);
                  if (decoded != null) {
                    final w = decoded.width;
                    final h = decoded.height;

                    // 1. Calculate maximum vertical extent of content
                    double maxUsedY = 0.0;
                    final strokes = note.academicMeta['canvas_strokes'];
                    if (strokes is List) {
                      for (final s in strokes) {
                        if (s is Map && s['points'] is List) {
                          for (final pt in s['points'] as List) {
                            if (pt is List && pt.length >= 2) {
                              final dy = (pt[1] as num?)?.toDouble() ?? 0.0;
                              if (dy > maxUsedY) maxUsedY = dy;
                            }
                          }
                        }
                      }
                    }
                    final placed = note.academicMeta['placed_images'];
                    if (placed is List) {
                      for (final p in placed) {
                        if (p is Map) {
                          final pos = p['position'] as List? ?? [0, 0];
                          final ph = (p['height'] as num?)?.toDouble() ?? 0.0;
                          final bottom =
                              (pos.length >= 2
                                  ? (pos[1] as num).toDouble()
                                  : 0.0) +
                              ph;
                          if (bottom > maxUsedY) maxUsedY = bottom;
                        }
                      }
                    }
                    if (note.content.trim().isNotEmpty) {
                      maxUsedY = math.max(maxUsedY, 350.0);
                    }

                    final totalCanvasH =
                        (note.academicMeta['canvas_height'] as num?)
                            ?.toDouble() ??
                        1400.0;
                    final scaleRatio = h / totalCanvasH;

                    int usedHeight = h;
                    if (maxUsedY > 0) {
                      usedHeight = math.min(
                        h,
                        math.max(
                          (w * 0.50).toInt(),
                          ((maxUsedY + 80.0) * scaleRatio).toInt(),
                        ),
                      );
                    } else {
                      // Pixel-based fallback scan: find lowest non-background pixel
                      int detectedBottom = 0;
                      final bgPixel = decoded.getPixel(10, 10);
                      for (int y = h - 1; y >= (h * 0.15).toInt(); y -= 6) {
                        bool hasContent = false;
                        for (
                          int x = (w * 0.05).toInt();
                          x < (w * 0.95).toInt();
                          x += 12
                        ) {
                          final p = decoded.getPixel(x, y);
                          if ((p.r - bgPixel.r).abs() > 18 ||
                              (p.g - bgPixel.g).abs() > 18 ||
                              (p.b - bgPixel.b).abs() > 18) {
                            hasContent = true;
                            break;
                          }
                        }
                        if (hasContent) {
                          detectedBottom = y;
                          break;
                        }
                      }

                      if (detectedBottom > 0) {
                        usedHeight = math.min(h, detectedBottom + 60);
                      } else {
                        // Clean single-page default proportion
                        usedHeight = math.min(h, (w * 0.95).toInt());
                      }
                    }

                    // A4 printable proportions:
                    // Page 1 comfortable height (leaving space for title & metadata): ~420 pt -> (w * 0.79)
                    // Subsequent full pages: ~640 pt -> (w * 1.20)
                    final page1MaxH = (w * 0.82).toInt();
                    final subsequentMaxH = (w * 1.18).toInt();

                    if (usedHeight <= page1MaxH) {
                      // Fits cleanly on Page 1
                      final cropped = img.copyCrop(
                        decoded,
                        x: 0,
                        y: 0,
                        width: w,
                        height: usedHeight,
                      );
                      processedImages.add(
                        Uint8List.fromList(img.encodePng(cropped)),
                      );
                      continue;
                    } else {
                      // Paginate across pages: slice 1 fits Page 1, next slices fit full pages
                      int currentY = 0;
                      bool isFirstSlice = true;
                      while (currentY < usedHeight) {
                        final sliceLimit = isFirstSlice
                            ? page1MaxH
                            : subsequentMaxH;
                        final sliceH = math.min(
                          sliceLimit,
                          usedHeight - currentY,
                        );
                        if (sliceH < 100) break;
                        final slice = img.copyCrop(
                          decoded,
                          x: 0,
                          y: currentY,
                          width: w,
                          height: sliceH,
                        );
                        processedImages.add(
                          Uint8List.fromList(img.encodePng(slice)),
                        );
                        currentY += sliceH;
                        isFirstSlice = false;
                      }
                      continue;
                    }
                  }
                } catch (e) {
                  logW('Canvas smart slice fallback: $e');
                }
              }
              processedImages.add(rawBytes);
            }
          }
        }
      } catch (_) {}
    }

    // Cornell Notes metadata
    final cornellCues =
        _cleanText(note.academicMeta['cornell_cues_text']?.toString() ?? '');
    final cornellSummary =
        _cleanText(note.academicMeta['cornell_summary']?.toString() ?? '');
    final hasCornell = cornellCues.isNotEmpty || cornellSummary.isNotEmpty;
    final cleanContent = _cleanText(note.content.trim());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        theme: pw.ThemeData.withFont(
          base: fontRegular,
          bold: fontBold,
          italic: fontItalic,
        ),
        header: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 10),
            margin: const pw.EdgeInsets.only(bottom: 14),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.8),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Row(
                  children: [
                    pw.Container(
                      width: 9,
                      height: 9,
                      decoration: pw.BoxDecoration(
                        color: primaryColor,
                        shape: pw.BoxShape.circle,
                      ),
                    ),
                    pw.SizedBox(width: 6),
                    pw.Text(
                      'TIMECHART STUDYBOOK',
                      style: pw.TextStyle(
                        color: primaryColor,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  DateFormat('MMMM dd, yyyy • hh:mm a').format(note.updatedAt),
                  style: pw.TextStyle(color: mutedTextColor, fontSize: 8.5),
                ),
              ],
            ),
          );
        },
        footer: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(top: 8),
            margin: const pw.EdgeInsets.only(top: 14),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: PdfColors.grey300, width: 0.8),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TimeChart StudyBook • Academic Knowledge Engine',
                  style: pw.TextStyle(color: mutedTextColor, fontSize: 8),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(
                    color: mutedTextColor,
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        },
        build: (pw.Context context) {
          return [
            // CURRICULUM TAGS / METADATA PILLS
            if ((subjectName != null && subjectName.isNotEmpty) ||
                note.chapterTitle.isNotEmpty ||
                note.topicTitle.isNotEmpty)
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (subjectName != null && subjectName.isNotEmpty)
                      _buildPill(
                        text: subjectName.toUpperCase(),
                        bgColor: PdfColor.fromHex('#EEF2FF'),
                        textColor: PdfColor.fromHex('#3730A3'),
                        borderColor: PdfColor.fromHex('#C7D2FE'),
                      ),
                    if (note.chapterTitle.isNotEmpty)
                      _buildPill(
                        text: 'CH: ${note.chapterTitle.toUpperCase()}',
                        bgColor: PdfColor.fromHex('#F0F9FF'),
                        textColor: PdfColor.fromHex('#0369A1'),
                        borderColor: PdfColor.fromHex('#BAE6FD'),
                      ),
                    if (note.topicTitle.isNotEmpty)
                      _buildPill(
                        text: 'TOPIC: ${note.topicTitle.toUpperCase()}',
                        bgColor: PdfColor.fromHex('#F0FDFA'),
                        textColor: PdfColor.fromHex('#0F766E'),
                        borderColor: PdfColor.fromHex('#99F6E4'),
                      ),
                    if (note.noteType == 'canvas')
                      _buildPill(
                        text: 'ACADEMIC CANVAS',
                        bgColor: PdfColor.fromHex('#FAF5FF'),
                        textColor: PdfColor.fromHex('#7E22CE'),
                        borderColor: PdfColor.fromHex('#E9D5FF'),
                      ),
                  ],
                ),
              ),

            // NOTE TITLE
            pw.Text(
              cleanTitle,
              style: pw.TextStyle(
                color: darkTextColor,
                fontSize: 22,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 12),

            // CORNELL NOTES BLOCK (Cues & Summary)
            if (hasCornell) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 14),
                decoration: pw.BoxDecoration(
                  color: cardBgColor,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                  border: pw.Border.all(color: borderColor, width: 1),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (cornellCues.isNotEmpty)
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(12),
                        decoration: pw.BoxDecoration(
                          border: cornellSummary.isNotEmpty
                              ? pw.Border(
                                  bottom: pw.BorderSide(
                                    color: borderColor,
                                    width: 1,
                                  ),
                                )
                              : null,
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Row(
                              children: [
                                pw.Container(
                                  width: 6,
                                  height: 6,
                                  decoration: pw.BoxDecoration(
                                    color: primaryColor,
                                    shape: pw.BoxShape.circle,
                                  ),
                                ),
                                pw.SizedBox(width: 6),
                                pw.Text(
                                  'CUES & ACTIVE RECALL QUESTIONS',
                                  style: pw.TextStyle(
                                    color: primaryColor,
                                    fontSize: 8.5,
                                    fontWeight: pw.FontWeight.bold,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            pw.SizedBox(height: 6),
                            pw.Text(
                              cornellCues,
                              style: pw.TextStyle(
                                color: darkTextColor,
                                fontSize: 9.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (cornellSummary.isNotEmpty)
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(12),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Row(
                              children: [
                                pw.Container(
                                  width: 6,
                                  height: 6,
                                  decoration: pw.BoxDecoration(
                                    color: secondaryColor,
                                    shape: pw.BoxShape.circle,
                                  ),
                                ),
                                pw.SizedBox(width: 6),
                                pw.Text(
                                  'HIGH-YIELD LECTURE SUMMARY',
                                  style: pw.TextStyle(
                                    color: secondaryColor,
                                    fontSize: 8.5,
                                    fontWeight: pw.FontWeight.bold,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            pw.SizedBox(height: 6),
                            pw.Text(
                              cornellSummary,
                              style: pw.TextStyle(
                                color: darkTextColor,
                                fontSize: 9.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // NOTE BODY CONTENT (TYPED NOTES)
            if (cleanContent.isNotEmpty) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 14),
                child: pw.Text(
                  cleanContent,
                  style: pw.TextStyle(
                    color: bodyTextColor,
                    fontSize: 10.5,
                    height: 1.5,
                  ),
                ),
              ),
            ],

            // CHECKLIST ITEMS
            if (note.checklist.isNotEmpty) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 14),
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: cardBgColor,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                  border: pw.Border.all(color: borderColor, width: 0.8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'CHECKLIST (${note.checklist.where((c) => c.isCompleted).length}/${note.checklist.length} Completed)',
                      style: pw.TextStyle(
                        color: darkTextColor,
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    ...note.checklist.map((item) {
                      return pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                        child: pw.Row(
                          children: [
                            pw.Container(
                              width: 11,
                              height: 11,
                              decoration: pw.BoxDecoration(
                                color: item.isCompleted
                                    ? primaryColor
                                    : PdfColors.white,
                                borderRadius: const pw.BorderRadius.all(
                                  pw.Radius.circular(3),
                                ),
                                border: pw.Border.all(
                                  color: item.isCompleted
                                      ? primaryColor
                                      : PdfColors.grey500,
                                  width: 1,
                                ),
                              ),
                              child: item.isCompleted
                                  ? pw.Center(
                                      child: pw.Text(
                                        '✓',
                                        style: const pw.TextStyle(
                                          color: PdfColors.white,
                                          fontSize: 7.5,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                            pw.SizedBox(width: 8),
                            pw.Expanded(
                              child: pw.Text(
                                item.text,
                                style: pw.TextStyle(
                                  color: item.isCompleted
                                      ? mutedTextColor
                                      : darkTextColor,
                                  fontSize: 9.5,
                                  decoration: item.isCompleted
                                      ? pw.TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],

            // FULL-WIDTH CANVAS & DIGITAL NOTEBOOK PRESENTATION
            if (processedImages.isNotEmpty) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 8, bottom: 10),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Row(
                      children: [
                        pw.Container(
                          width: 8,
                          height: 8,
                          decoration: pw.BoxDecoration(
                            color: isDarkTone
                                ? PdfColor.fromHex('#38BDF8')
                                : primaryColor,
                            shape: pw.BoxShape.circle,
                          ),
                        ),
                        pw.SizedBox(width: 6),
                        pw.Text(
                          isDarkTone
                              ? 'DIGITAL CANVAS NOTES • DARK LAB'
                              : 'DIGITAL CANVAS & SKETCH NOTES',
                          style: pw.TextStyle(
                            color: isDarkTone
                                ? PdfColor.fromHex('#38BDF8')
                                : primaryColor,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      '${processedImages.length} ${processedImages.length == 1 ? "Sheet" : "Sheets"} • Vector Scale',
                      style: pw.TextStyle(color: mutedTextColor, fontSize: 8),
                    ),
                  ],
                ),
              ),
              ...processedImages.asMap().entries.map((entry) {
                final pageIdx = entry.key + 1;
                final bytes = entry.value;
                final isMultiSheet = processedImages.length > 1;

                return pw.Container(
                  width: double.infinity,
                  margin: const pw.EdgeInsets.only(bottom: 16),
                  decoration: pw.BoxDecoration(
                    color: isDarkTone
                        ? PdfColor.fromHex('#0F172A')
                        : PdfColors.white,
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(8),
                    ),
                    border: pw.Border.all(
                      color: isDarkTone
                          ? PdfColor.fromHex('#334155')
                          : borderColor,
                      width: 1.0,
                    ),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      if (isMultiSheet)
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: pw.BoxDecoration(
                            color: isDarkTone
                                ? PdfColor.fromHex('#1E293B')
                                : cardBgColor,
                            borderRadius: const pw.BorderRadius.only(
                              topLeft: pw.Radius.circular(8),
                              topRight: pw.Radius.circular(8),
                            ),
                            border: pw.Border(
                              bottom: pw.BorderSide(
                                color: isDarkTone
                                    ? PdfColor.fromHex('#334155')
                                    : borderColor,
                                width: 0.8,
                              ),
                            ),
                          ),
                          child: pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text(
                                'NOTE SHEET $pageIdx OF ${processedImages.length}',
                                style: pw.TextStyle(
                                  color: isDarkTone
                                      ? PdfColor.fromHex('#94A3B8')
                                      : mutedTextColor,
                                  fontSize: 7.5,
                                  fontWeight: pw.FontWeight.bold,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              pw.Text(
                                'Full-Bleed Academic Surface',
                                style: pw.TextStyle(
                                  color: isDarkTone
                                      ? PdfColor.fromHex('#64748B')
                                      : mutedTextColor,
                                  fontSize: 7,
                                ),
                              ),
                            ],
                          ),
                        ),
                      pw.ClipRRect(
                        horizontalRadius: isMultiSheet ? 0 : 8,
                        verticalRadius: 8,
                        child: pw.Image(
                          pw.MemoryImage(bytes),
                          width: 531.44,
                          fit: pw.BoxFit.fitWidth,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],

            // ATTACHED LECTURE AUDIO MEMO NOTICE
            if (note.audioUrl != null && note.audioUrl!.isNotEmpty) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 6, bottom: 8),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F5F3FF'),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(6),
                  ),
                  border: pw.Border.all(
                    color: PdfColor.fromHex('#DDD6FE'),
                    width: 0.8,
                  ),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.deepPurple100,
                        borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                      ),
                      child: pw.Text(
                        'AUDIO',
                        style: pw.TextStyle(
                          color: PdfColor.fromHex('#6D28D9'),
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: pw.Text(
                        'Attached Lecture Voice Memo: ${note.audioUrl!.split(Platform.pathSeparator).last}',
                        style: pw.TextStyle(
                          color: PdfColor.fromHex('#6D28D9'),
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ATTACHED PDF / TEXTBOOK NOTICE
            if (note.documentUrl != null && note.documentUrl!.isNotEmpty) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 6, bottom: 8),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.amber50,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(6),
                  ),
                  border: pw.Border.all(color: PdfColors.amber200, width: 0.8),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: const pw.BoxDecoration(
                        color: PdfColors.amber100,
                        borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                      ),
                      child: pw.Text(
                        'DOC',
                        style: const pw.TextStyle(
                          color: PdfColors.amber900,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: pw.Text(
                        'Attached Textbook / Slides Document: ${note.documentUrl!.split(Platform.pathSeparator).last}',
                        style: const pw.TextStyle(
                          color: PdfColors.amber900,
                          fontSize: 9,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ];
        },
      ),
    );

    return await pdf.save();
  }

  static pw.Widget _buildPill({
    required String text,
    required PdfColor bgColor,
    required PdfColor textColor,
    required PdfColor borderColor,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: pw.BoxDecoration(
        color: bgColor,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        border: pw.Border.all(color: borderColor, width: 0.6),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          color: textColor,
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  /// Interactive Fullscreen PDF Preview, Print & Share
  static Future<void> previewOrPrintPdf(
    BuildContext context,
    NoteModel note, {
    String? subjectName,
  }) async {
    try {
      final safeTitle = note.title.isNotEmpty ? note.title : 'Study_Note';
      final fileName = '${safeTitle.replaceAll(RegExp(r'[^\w\s-]'), '_')}.pdf';

      await Printing.layoutPdf(
        name: fileName,
        onLayout: (PdfPageFormat format) async =>
            generateNotePdf(note: note, subjectName: subjectName),
      );
    } catch (e) {
      logE('❌ Failed to preview/print PDF', error: e);
      AppSnackbar.error('Failed to generate PDF preview. Please try again.');
    }
  }

  /// Download and save PDF to device storage
  static Future<String?> downloadPdfToDevice(
    BuildContext context,
    NoteModel note, {
    String? subjectName,
  }) async {
    try {
      final bytes = await generateNotePdf(note: note, subjectName: subjectName);

      final safeTitle = note.title.isNotEmpty ? note.title : 'Study_Note';
      final fileName = '${safeTitle.replaceAll(RegExp(r'[^\w\s-]'), '_')}.pdf';

      String? savedPath;
      try {
        Directory dir;
        if (Platform.isAndroid) {
          dir = (await getExternalStorageDirectory()) ?? (await getApplicationDocumentsDirectory());
        } else {
          dir = (await getDownloadsDirectory()) ?? (await getApplicationDocumentsDirectory());
        }
        await dir.create(recursive: true);
        final saveFile = File('${dir.path}/$fileName');
        await saveFile.writeAsBytes(bytes, flush: true);
        savedPath = saveFile.path;
        logI('📥 Generated note PDF at: $savedPath');
      } catch (fileErr) {
        logW('⚠️ Note PDF local direct write fallback: $fileErr');
      }

      // Always present the system share/save dialog so the user can save to Downloads, Drive, etc.
      try {
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      } catch (shareErr) {
        logW('Share PDF dialog notice: $shareErr');
      }

      AppSnackbar.success('PDF ready: $fileName');
      return savedPath;
    } catch (e, stack) {
      logE('❌ Failed to download PDF to device', error: e, stackTrace: stack);
      AppSnackbar.error(
        'Failed to generate PDF: ${e.toString().split('\n').first}',
      );
      return null;
    }
  }

  /// Compiles a note into an A4 PDF document, stores it in the local media cache,
  /// primes UniversalMediaService, uploads to the 'notes-media' bucket under the canonical path:
  /// `{userId}/{noteId}/notes-media/{noteId}.pdf`, and updates `study_notes.document_url`.
  /// Uses UniversalMediaService 3-tier hash deduplication to eliminate duplicate uploads.
  static Future<String?> compileAndUploadPdf({
    required NoteModel note,
    String? subjectName,
  }) async {
    try {
      final userId =
          Supabase.instance.client.auth.currentUser?.id ?? note.userId;
      if (userId.isEmpty) {
        logW(
          '⚠️ [StudyNotePdfService] Cannot compile & upload PDF: No userId available',
        );
        return null;
      }

      logI(
        '📄 [StudyNotePdfService] Compiling A4 PDF for Note: "${note.title}" (${note.id})...',
      );
      final bytes = await generateNotePdf(note: note, subjectName: subjectName);

      final appDir = await getApplicationDocumentsDirectory();
      final cacheDir = Directory(
        p.join(appDir.path, 'media_cache', MediaBucket.notesMedia.bucketName),
      );
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }

      final fileName = '${note.id}.pdf';
      final localPdfFile = File(p.join(cacheDir.path, fileName));
      await localPdfFile.writeAsBytes(bytes, flush: true);

      // Canonical storage path
      final exactStoragePath = '$userId/${note.id}/notes-media/$fileName';

      // Prime local in-memory cache for instant UI availability
      UniversalMediaService().primeLocalCache(
        exactStoragePath,
        localPdfFile.path,
      );

      // Upload through UniversalMediaService (automatically uses 3-tier hash deduplication)
      final uploadedPath = await UniversalMediaService().uploadSingle(
        file: localPdfFile,
        bucket: MediaBucket.notesMedia,
        exactStoragePath: exactStoragePath,
      );

      final finalStoragePath = uploadedPath ?? exactStoragePath;

      // Update document_url in local PowerSync SQLite table `study_notes`
      try {
        await PowerSyncService().execute(
          'UPDATE study_notes SET document_url = ?, updated_at = ? WHERE id = ?',
          [finalStoragePath, DateTime.now().toIso8601String(), note.id],
        );
        logI(
          '✅ [StudyNotePdfService] Saved canonical document_url to study_notes: $finalStoragePath',
        );
      } catch (dbErr) {
        logW('⚠️ Failed to update document_url in study_notes table: $dbErr');
      }

      return finalStoragePath;
    } catch (e, st) {
      logE(
        '❌ [StudyNotePdfService] Failed to compile and upload PDF',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  /// Ensure local PDF file exists on device for instant viewing or sharing.
  /// If already cached locally, returns the file immediately without re-rendering.
  static Future<File?> ensureLocalPdf({
    required NoteModel note,
    String? subjectName,
  }) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final cacheDir = Directory(
        p.join(appDir.path, 'media_cache', MediaBucket.notesMedia.bucketName),
      );
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }

      final localPdfFile = File(p.join(cacheDir.path, '${note.id}.pdf'));
      if (await localPdfFile.exists() && (await localPdfFile.length()) > 0) {
        return localPdfFile;
      }

      final bytes = await generateNotePdf(note: note, subjectName: subjectName);
      await localPdfFile.writeAsBytes(bytes, flush: true);
      return localPdfFile;
    } catch (e) {
      logE('❌ Failed to ensure local note PDF', error: e);
      return null;
    }
  }
}
