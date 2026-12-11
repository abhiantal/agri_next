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

class _PdfImageAsset {
  final Uint8List bytes;
  final pw.MemoryImage image;
  final double pixelWidth;
  final double pixelHeight;

  const _PdfImageAsset({
    required this.bytes,
    required this.image,
    required this.pixelWidth,
    required this.pixelHeight,
  });

  double get aspectRatio => pixelHeight > 0 ? (pixelWidth / pixelHeight) : 1.0;
}

class _CanvasPlacementBox {
  final int index;
  final double x;
  final double y;
  final double width;
  final double height;
  final _PdfImageAsset asset;

  const _CanvasPlacementBox({
    required this.index,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.asset,
  });

  double get right => x + width;
  double get bottom => y + height;
}

class _ParsedCanvasStroke {
  final List<Offset> points;
  final PdfColor color;
  final double alpha;
  final double strokeWidth;
  final bool isHighlighter;

  const _ParsedCanvasStroke({
    required this.points,
    required this.color,
    required this.alpha,
    required this.strokeWidth,
    required this.isHighlighter,
  });
}

class _CanvasBand {
  final double startY;
  final double endY;

  const _CanvasBand({required this.startY, required this.endY});
}

class _PaperPalette {
  final PdfColor background;
  final PdfColor lineColor;
  final PdfColor marginColor;
  final PdfColor dotColor;
  final bool isDark;

  const _PaperPalette({
    required this.background,
    required this.lineColor,
    required this.marginColor,
    required this.dotColor,
    required this.isDark,
  });
}

class StudyNotePdfService {
  StudyNotePdfService._();

  /// Cache version tag incremented whenever A4 layout/rendering changes materially.
  static const String pdfCacheVersion = 'a4v2';

  /// When true (e.g. headless/offline test environments), bypasses Google Fonts HTTP downloads.
  static bool useSystemFontsOnly = false;
  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;
  static pw.Font? _cachedItalicFont;

  static const double _a4HorizontalMargin = 28.0;
  static const double _a4VerticalMargin = 24.0;
  static const double _maxStandaloneImageHeight = 640.0;
  static const double _maxMultiSheetImageHeight = 680.0;
  static const double _maxPlateImageHeight = 500.0;

  /// Sanitizes text to remove emojis or glyphs unsupported by standard fallback fonts
  static String _cleanText(String input) {
    if (input.isEmpty) return '';
    // Replace Unicode bullet with ASCII bar and strip emojis/surrogates for clean font rendering
    return input
        .replaceAll('•', ' | ')
        .replaceAll(
          RegExp(
            r'[\u{1F600}-\u{1F64F}|\u{1F300}-\u{1F5FF}|\u{1F680}-\u{1F6FF}|\u{1F700}-\u{1F77F}|\u{1F780}-\u{1F7FF}|\u{1F800}-\u{1F8FF}|\u{1F900}-\u{1F9FF}|\u{1FA00}-\u{1FA6F}|\u{1FA70}-\u{1FAFF}|\u{2600}-\u{26FF}|\u{2700}-\u{27BF}|\u{FE00}-\u{FE0F}]',
            unicode: true,
          ),
          '',
        );
  }

  /// Splits long text into page-safe chunks so MultiPage never hits single-widget overflow.
  static List<String> _splitTextForPagination(
    String text, {
    int maxChunkChars = 750,
  }) {
    final normalized = text.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) return const [];

    final chunks = <String>[];
    final buffer = StringBuffer();

    void flushBuffer() {
      final current = buffer.toString().trimRight();
      if (current.isNotEmpty) {
        chunks.add(current);
      }
      buffer.clear();
    }

    for (final line in normalized.split('\n')) {
      if (line.length > maxChunkChars) {
        flushBuffer();
        var start = 0;
        while (start < line.length) {
          var end = math.min(start + maxChunkChars, line.length);
          if (end < line.length) {
            final minBreak = start + (maxChunkChars ~/ 2);
            final spaceIdx = line.lastIndexOf(RegExp(r'\s'), end);
            if (spaceIdx >= minBreak) {
              end = spaceIdx + 1;
            }
          }
          final segment = line.substring(start, end).trimRight();
          if (segment.isNotEmpty) {
            chunks.add(segment);
          }
          start = end;
        }
        continue;
      }

      if (buffer.isNotEmpty &&
          buffer.length + 1 + line.length > maxChunkChars) {
        flushBuffer();
      }
      if (buffer.isNotEmpty) {
        buffer.write('\n');
      }
      buffer.write(line);
    }

    flushBuffer();
    return chunks;
  }

  static List<Uint8List> _sliceTallImage(
    img.Image decoded, {
    required int firstSliceMaxH,
    required int subsequentMaxH,
    int? startY,
    int? maxHeight,
    int minTailPx = 40,
    List<List<int>> protectedBands = const [],
  }) {
    final slices = <Uint8List>[];
    final w = decoded.width;
    final int originY = math.max(0, startY ?? 0);
    final int totalH = math.min(decoded.height, maxHeight ?? decoded.height);
    if (originY >= totalH) return slices;

    final bgPixel = decoded.getPixel(
      math.min(10, w - 1),
      math.min(10, decoded.height - 1),
    );
    var currentY = originY;
    var isFirstSlice = true;

    int findBestCutY(int minY, int maxY, int preferredY) {
      final int lo = math.min<int>(minY, maxY);
      final int hi = math.max<int>(minY, maxY);
      int candidate = preferredY.clamp(lo, hi).toInt();

      // 1. Keep protected bands (placed images) intact wherever possible
      for (final band in protectedBands) {
        if (band.length < 2) continue;
        final bTop = band[0];
        final bBottom = band[1];
        if (bTop < candidate && bBottom > candidate) {
          final safeAbove = bTop - 12;
          // Only pull cut above the image if enough meaningful content precedes it
          if (safeAbove >= currentY + (w * 0.25).toInt()) {
            candidate = safeAbove;
            break;
          }
          // Otherwise extend slightly if the entire band finishes cleanly within A4 tolerance
          final safeBelow = math.min(totalH, bBottom + 12);
          final maxTolerated =
              currentY +
              (math.max(subsequentMaxH, candidate - currentY) * 1.18).toInt();
          if (safeBelow <= maxTolerated) {
            return safeBelow;
          }
        }
      }

      // 2. Refine cut line within +/- 48px to land on the cleanest blank paper row
      final int searchStart = math.max<int>(lo, candidate - 48);
      final int searchEnd = math.min<int>(hi, candidate + 24);
      int bestY = candidate;
      int lowestInk = 1 << 30;
      for (int y = searchEnd; y >= searchStart; y -= 2) {
        int rowInk = 0;
        for (int x = (w * 0.04).toInt(); x < (w * 0.96).toInt(); x += 10) {
          final px = decoded.getPixel(x, y);
          final num diff =
              (px.r - bgPixel.r).abs() +
              (px.g - bgPixel.g).abs() +
              (px.b - bgPixel.b).abs();
          if (diff > 36) rowInk++;
        }
        if (rowInk == 0) return y;
        if (rowInk < lowestInk) {
          lowestInk = rowInk;
          bestY = y;
        }
      }
      return bestY;
    }

    while (currentY < totalH) {
      final int sliceLimit = isFirstSlice ? firstSliceMaxH : subsequentMaxH;
      final int remaining = totalH - currentY;
      if (slices.isNotEmpty && remaining < minTailPx) break;

      int sliceH;
      if (remaining <= sliceLimit) {
        sliceH = remaining;
      } else {
        final int targetY = currentY + sliceLimit;
        final int minCutY = math.min<int>(
          targetY,
          currentY + math.min<int>(sliceLimit ~/ 2, 160),
        );
        final int safeCutY = findBestCutY(minCutY, targetY, targetY);
        sliceH = math.max<int>(1, safeCutY - currentY);
      }

      final slice = img.copyCrop(
        decoded,
        x: 0,
        y: currentY,
        width: w,
        height: sliceH,
      );
      slices.add(Uint8List.fromList(img.encodePng(slice)));
      currentY += sliceH;
      isFirstSlice = false;
    }

    return slices;
  }

  static _PdfImageAsset? _decodePdfImageAsset(Uint8List rawBytes) {
    if (rawBytes.isEmpty) return null;
    try {
      final memImage = pw.MemoryImage(rawBytes);
      final pwW = (memImage.width ?? 0).toDouble();
      final pwH = (memImage.height ?? 0).toDouble();
      if (pwW > 0 && pwH > 0) {
        return _PdfImageAsset(
          bytes: rawBytes,
          image: memImage,
          pixelWidth: pwW,
          pixelHeight: pwH,
        );
      }
    } catch (_) {}

    try {
      final decoded = img.decodeImage(rawBytes);
      if (decoded != null && decoded.width > 0 && decoded.height > 0) {
        final pngBytes = Uint8List.fromList(img.encodePng(decoded));
        return _PdfImageAsset(
          bytes: pngBytes,
          image: pw.MemoryImage(pngBytes),
          pixelWidth: decoded.width.toDouble(),
          pixelHeight: decoded.height.toDouble(),
        );
      }
    } catch (e) {
      logW('⚠️ Skipping unreadable note image for PDF: $e');
    }
    return null;
  }

  static void _appendValidatedImage(
    List<_PdfImageAsset> target,
    Uint8List rawBytes,
  ) {
    final asset = _decodePdfImageAsset(rawBytes);
    if (asset != null) {
      target.add(asset);
    }
  }

  /// Resolves image bytes from local disk path, cached storage path, or remote signed URL.
  static Future<Uint8List?> _resolveImageBytes(
    List<String> candidateRefs,
  ) async {
    for (final rawRef in candidateRefs) {
      final ref = rawRef.trim();
      if (ref.isEmpty) continue;
      try {
        if (!ref.startsWith('http://') && !ref.startsWith('https://')) {
          final localPath = ref.startsWith('file://')
              ? (Uri.tryParse(ref)?.toFilePath() ?? ref)
              : ref;
          final directFile = File(localPath);
          if (directFile.existsSync()) {
            final bytes = await directFile.readAsBytes();
            if (bytes.isNotEmpty) return bytes;
          }
        }

        final resolved = await UniversalMediaService().resolveUrl(
          ref,
          MediaBucket.notesMedia,
        );
        if (resolved != null && resolved.isNotEmpty) {
          final cachedFile = File(resolved);
          if (cachedFile.existsSync()) {
            final bytes = await cachedFile.readAsBytes();
            if (bytes.isNotEmpty) return bytes;
          } else if (resolved.startsWith('http://') ||
              resolved.startsWith('https://')) {
            final downloaded = await UniversalMediaService().downloadFile(
              mediaUrl: resolved,
              bucket: MediaBucket.notesMedia,
            );
            if (downloaded != null && downloaded.existsSync()) {
              final bytes = await downloaded.readAsBytes();
              if (bytes.isNotEmpty) return bytes;
            }
          }
        }
      } catch (e) {
        logW('⚠️ Could not resolve note image ref for PDF: $ref ($e)');
      }
    }
    return null;
  }

  /// Returns true when [docUrl] references this note's own compiled PDF path.
  static bool _isSelfNotePdfUrl(NoteModel note, String docUrl) {
    final noteId = note.id.trim().toLowerCase();
    if (noteId.isEmpty) return false;
    final cleaned = docUrl
        .split('?')
        .first
        .replaceAll('\\', '/')
        .trim()
        .toLowerCase();
    if (cleaned.isEmpty) return false;
    final basename = cleaned.split('/').last;
    return basename == '$noteId.pdf' ||
        cleaned.contains('/$noteId/notes-media/$noteId.pdf');
  }

  static _PaperPalette _resolvePaperPalette(String tone) {
    switch (tone.toLowerCase()) {
      case 'dark':
        return _PaperPalette(
          background: PdfColor.fromHex('#0F172A'),
          lineColor: PdfColor.fromHex('#283348'),
          marginColor: PdfColor.fromHex('#66242C'),
          dotColor: PdfColor.fromHex('#475569'),
          isDark: true,
        );
      case 'white':
        return _PaperPalette(
          background: PdfColors.white,
          lineColor: PdfColor.fromHex('#D8E0EA'),
          marginColor: PdfColor.fromHex('#F9A8A8'),
          dotColor: PdfColor.fromHex('#94A3B8'),
          isDark: false,
        );
      case 'yellow':
        return _PaperPalette(
          background: PdfColor.fromHex('#FEF9C3'),
          lineColor: PdfColor.fromHex('#CBD5E1'),
          marginColor: PdfColor.fromHex('#F87171'),
          dotColor: PdfColor.fromHex('#94A3B8'),
          isDark: false,
        );
      case 'ivory':
      default:
        return _PaperPalette(
          background: PdfColor.fromHex('#FBF8F1'),
          lineColor: PdfColor.fromHex('#D5DDE7'),
          marginColor: PdfColor.fromHex('#F9A8A8'),
          dotColor: PdfColor.fromHex('#94A3B8'),
          isDark: false,
        );
    }
  }

  static List<_ParsedCanvasStroke> _parseCanvasStrokes(dynamic rawStrokes) {
    if (rawStrokes is! List) return const [];
    final strokes = <_ParsedCanvasStroke>[];
    for (final item in rawStrokes) {
      if (item is! Map) continue;
      final rawPoints = item['points'];
      if (rawPoints is! List || rawPoints.isEmpty) continue;
      final points = <Offset>[];
      for (final pt in rawPoints) {
        if (pt is List && pt.length >= 2) {
          final dx = (pt[0] as num?)?.toDouble();
          final dy = (pt[1] as num?)?.toDouble();
          if (dx != null && dy != null && dx.isFinite && dy.isFinite) {
            points.add(Offset(dx, dy));
          }
        }
      }
      if (points.isEmpty) continue;

      final rawArgb = (item['color'] as num?)?.toInt() ?? 0xFF000000;
      final alpha = ((rawArgb >> 24) & 0xFF) / 255.0;
      final r = ((rawArgb >> 16) & 0xFF) / 255.0;
      final g = ((rawArgb >> 8) & 0xFF) / 255.0;
      final b = (rawArgb & 0xFF) / 255.0;
      final isHighlighter = item['highlighter'] == true;
      final effectiveAlpha = isHighlighter ? math.min(alpha, 0.45) : alpha;
      final width = ((item['width'] as num?)?.toDouble() ?? 3.5).clamp(
        0.5,
        48.0,
      );

      strokes.add(
        _ParsedCanvasStroke(
          points: points,
          color: PdfColor(r, g, b),
          alpha: effectiveAlpha,
          strokeWidth: width,
          isHighlighter: isHighlighter,
        ),
      );
    }
    return strokes;
  }

  static bool _strokesInteractWithImages(
    List<_ParsedCanvasStroke> strokes,
    List<_CanvasPlacementBox> placements,
  ) {
    if (strokes.isEmpty || placements.isEmpty) return false;
    const double proximity = 28.0;
    for (final s in strokes) {
      for (final pt in s.points) {
        for (final p in placements) {
          if (pt.dx >= p.x - proximity &&
              pt.dx <= p.right + proximity &&
              pt.dy >= p.y - proximity &&
              pt.dy <= p.bottom + proximity) {
            return true;
          }
        }
      }
    }
    return false;
  }

  /// Detects real content top and bottom Y rows while ignoring thin 1-2px ruling/margin lines.
  static ({int topY, int bottomY}) _detectRasterInkBounds(
    img.Image decoded, {
    double minMetaY = 0.0,
    double maxMetaY = 0.0,
    double scaleRatio = 1.0,
  }) {
    final w = decoded.width;
    final h = decoded.height;

    if (maxMetaY > 0) {
      final topY = minMetaY > 0
          ? math.max(
              0,
              math.min(h - 1, ((minMetaY - 28.0) * scaleRatio).toInt()),
            )
          : 0;
      final bottomY = math.min(
        h,
        math.max(
          topY + (w * 0.45).toInt(),
          ((maxMetaY + 56.0) * scaleRatio).toInt(),
        ),
      );
      return (topY: topY, bottomY: bottomY);
    }

    final bgPixel = decoded.getPixel(math.min(10, w - 1), math.min(10, h - 1));

    int countRowInk(int y) {
      int hits = 0;
      for (int x = (w * 0.04).toInt(); x < (w * 0.96).toInt(); x += 10) {
        final px = decoded.getPixel(x, y);
        if ((px.r - bgPixel.r).abs() > 20 ||
            (px.g - bgPixel.g).abs() > 20 ||
            (px.b - bgPixel.b).abs() > 20) {
          hits++;
        }
      }
      return hits;
    }

    // Require ink on adjacent offsets (y and y+6) with >= 3 samples so 1-2px horizontal rulings
    // and the 1px vertical red margin line do not trigger false positives.
    int? firstInkY;
    for (int y = 0; y < h - 8; y += 6) {
      if (countRowInk(y) >= 3 && countRowInk(y + 6) >= 3) {
        firstInkY = y;
        break;
      }
    }

    int? lastInkY;
    for (int y = h - 7; y >= 6; y -= 6) {
      if (countRowInk(y) >= 3 && countRowInk(y - 6) >= 3) {
        lastInkY = y + 6;
        break;
      }
    }

    if (firstInkY == null || lastInkY == null || lastInkY <= firstInkY) {
      return (topY: 0, bottomY: math.min(h, (w * 0.95).toInt()));
    }

    final topY = math.max(0, firstInkY - 36);
    final bottomY = math.min(h, lastInkY + 48);
    return (topY: topY, bottomY: bottomY);
  }

  /// Generate high-quality A4 PDF Document bytes from a NoteModel aligned with AppTheme.
  static Future<Uint8List> generateNotePdf({
    required NoteModel note,
    String? subjectName,
    bool? isDarkTheme,
  }) async {
    final cleanTitle = _cleanText(
      note.title.isNotEmpty ? note.title : 'Study Note',
    );
    final pdf = pw.Document(title: cleanTitle, author: 'TimeChart StudyBook');

    // Load fonts matching AppTheme Poppins (cached + bounded timeout for offline safety)
    pw.Font fontRegular;
    pw.Font fontBold;
    pw.Font fontItalic;

    if (useSystemFontsOnly) {
      fontRegular = pw.Font.helvetica();
      fontBold = pw.Font.helveticaBold();
      fontItalic = pw.Font.helveticaOblique();
    } else if (_cachedRegularFont != null &&
        _cachedBoldFont != null &&
        _cachedItalicFont != null) {
      fontRegular = _cachedRegularFont!;
      fontBold = _cachedBoldFont!;
      fontItalic = _cachedItalicFont!;
    } else {
      try {
        final fonts = await Future.wait([
          PdfGoogleFonts.poppinsRegular(),
          PdfGoogleFonts.poppinsBold(),
          PdfGoogleFonts.poppinsItalic(),
        ]).timeout(const Duration(seconds: 3));
        fontRegular = fonts[0];
        fontBold = fonts[1];
        fontItalic = fonts[2];
        _cachedRegularFont = fontRegular;
        _cachedBoldFont = fontBold;
        _cachedItalicFont = fontItalic;
      } catch (_) {
        try {
          final fonts = await Future.wait([
            PdfGoogleFonts.interRegular(),
            PdfGoogleFonts.interBold(),
            PdfGoogleFonts.interItalic(),
          ]).timeout(const Duration(seconds: 2));
          fontRegular = fonts[0];
          fontBold = fonts[1];
          fontItalic = fonts[2];
          _cachedRegularFont = fontRegular;
          _cachedBoldFont = fontBold;
          _cachedItalicFont = fontItalic;
        } catch (e) {
          logW('⚠️ Failed to load Google Fonts, falling back to Helvetica: $e');
          fontRegular = pw.Font.helvetica();
          fontBold = pw.Font.helveticaBold();
          fontItalic = pw.Font.helveticaOblique();
        }
      }
    }

    final paperToneStr = note.academicMeta['paper_tone']?.toString() ?? 'ivory';
    final isDarkTone = paperToneStr == 'dark';
    final paperTemplateStr =
        note.academicMeta['paper_template']?.toString() ?? 'ruled';
    final appThemeMeta = note.academicMeta['app_theme']?.toString();
    final bool useDarkPdf =
        isDarkTheme ??
        (appThemeMeta == 'dark' || (appThemeMeta == null && isDarkTone));

    // AppTheme Dark vs Light Color Tokens (1:1 alignment with lib/core/theme/app_theme.dart)
    final pageBgColor = useDarkPdf
        ? PdfColor.fromHex('#121212')
        : PdfColor.fromHex('#FAFAFA');
    final surfaceBgColor = useDarkPdf
        ? PdfColor.fromHex('#1E1E1E')
        : PdfColors.white;
    final cardBgColor = useDarkPdf
        ? PdfColor.fromHex('#2A2A2A')
        : PdfColor.fromHex('#F5F7FA');
    final primaryColor = useDarkPdf
        ? PdfColor.fromHex('#64B5F6')
        : PdfColor.fromHex('#2196F3');
    final primaryContainerColor = useDarkPdf
        ? PdfColor.fromHex('#003D5C')
        : PdfColor.fromHex('#E3F2FD');
    final onPrimaryContainerColor = useDarkPdf
        ? PdfColor.fromHex('#D4E4FF')
        : PdfColor.fromHex('#0D47A1');
    final secondaryColor = useDarkPdf
        ? PdfColor.fromHex('#26C6DA')
        : PdfColor.fromHex('#00BCD4');
    final secondaryContainerColor = useDarkPdf
        ? PdfColor.fromHex('#004D59')
        : PdfColor.fromHex('#B2EBF2');
    final onSecondaryContainerColor = useDarkPdf
        ? PdfColor.fromHex('#B2EBF2')
        : PdfColor.fromHex('#006064');
    final tertiaryColor = useDarkPdf
        ? PdfColor.fromHex('#CE93D8')
        : PdfColor.fromHex('#9C27B0');
    final tertiaryContainerColor = useDarkPdf
        ? PdfColor.fromHex('#5D1E68')
        : PdfColor.fromHex('#F3E5F5');
    final onTertiaryContainerColor = useDarkPdf
        ? PdfColor.fromHex('#F3E5F5')
        : PdfColor.fromHex('#4A148C');
    final darkTextColor = useDarkPdf
        ? PdfColor.fromHex('#E6E6E6')
        : PdfColor.fromHex('#1A1A1A');
    final bodyTextColor = useDarkPdf
        ? PdfColor.fromHex('#D4D4D8')
        : PdfColor.fromHex('#334155');
    final mutedTextColor = useDarkPdf
        ? PdfColor.fromHex('#B3B3B3')
        : PdfColor.fromHex('#5F6368');
    final borderColor = useDarkPdf
        ? PdfColor.fromHex('#3D3D3D')
        : PdfColor.fromHex('#E8EAED');

    // 1. Resolve structured vector canvas components (placed images & handwritten strokes)
    final bool isCanvasNote = note.noteType == 'canvas';
    final List<_ParsedCanvasStroke> parsedStrokes = isCanvasNote
        ? _parseCanvasStrokes(note.academicMeta['canvas_strokes'])
        : const [];

    final List<_CanvasPlacementBox> resolvedPlacements = [];
    int rawPlacedCount = 0;
    if (isCanvasNote && note.academicMeta['placed_images'] is List) {
      final rawPlacedList = note.academicMeta['placed_images'] as List;
      for (int i = 0; i < rawPlacedList.length; i++) {
        final item = rawPlacedList[i];
        if (item is! Map) continue;
        rawPlacedCount++;
        final pathRef = item['path']?.toString() ?? '';
        final storageRef = item['storage_path']?.toString() ?? '';
        final bytes = await _resolveImageBytes([pathRef, storageRef]);
        if (bytes == null) continue;
        final asset = _decodePdfImageAsset(bytes);
        if (asset == null) continue;

        double px = 0.0;
        double py = 0.0;
        if (item['x'] is num) {
          px = (item['x'] as num).toDouble();
        } else if (item['position'] is List &&
            (item['position'] as List).length >= 2 &&
            (item['position'] as List)[0] is num) {
          px = ((item['position'] as List)[0] as num).toDouble();
        }
        if (item['y'] is num) {
          py = (item['y'] as num).toDouble();
        } else if (item['position'] is List &&
            (item['position'] as List).length >= 2 &&
            (item['position'] as List)[1] is num) {
          py = ((item['position'] as List)[1] as num).toDouble();
        }
        final pwVal = ((item['width'] as num?)?.toDouble() ?? 240.0).clamp(
          16.0,
          2000.0,
        );
        final phVal = ((item['height'] as num?)?.toDouble() ?? 180.0).clamp(
          16.0,
          2000.0,
        );

        resolvedPlacements.add(
          _CanvasPlacementBox(
            index: resolvedPlacements.length + 1,
            x: px,
            y: py,
            width: pwVal,
            height: phVal,
            asset: asset,
          ),
        );
      }
    }

    // Decide whether canvas renders natively (vector + clean un-selected plates) or via raster fallback
    final bool allPlacedResolved =
        rawPlacedCount == 0 || resolvedPlacements.length == rawPlacedCount;
    final bool hasNativeCanvasData =
        isCanvasNote &&
        allPlacedResolved &&
        (resolvedPlacements.isNotEmpty || parsedStrokes.isNotEmpty);

    // 2. Fallback raster & standard attached media resolution
    final List<_PdfImageAsset> processedRasterImages = [];
    final List<_PdfImageAsset> attachedNonCanvasImages = [];

    for (final url in note.mediaUrls) {
      final parsedPath = (Uri.tryParse(url)?.path ?? url).toLowerCase();
      final isImageFile =
          parsedPath.endsWith('.png') ||
          parsedPath.endsWith('.jpg') ||
          parsedPath.endsWith('.jpeg') ||
          parsedPath.endsWith('.webp');
      if (!isImageFile) continue;

      final isCanvasSnapshot = url.contains('canvas_') || isCanvasNote;
      // When native placed images + strokes resolve cleanly, skip stale/redundant canvas_*.png captures
      if (isCanvasSnapshot && hasNativeCanvasData) {
        continue;
      }

      final rawBytes = await _resolveImageBytes([url]);
      if (rawBytes == null || rawBytes.isEmpty) continue;

      if (isCanvasSnapshot) {
        try {
          final decoded = img.decodeImage(rawBytes);
          if (decoded != null) {
            final w = decoded.width;
            final h = decoded.height;

            double minMetaY = double.infinity;
            double maxMetaY = 0.0;
            for (final s in parsedStrokes) {
              for (final pt in s.points) {
                if (pt.dy < minMetaY) minMetaY = pt.dy;
                if (pt.dy > maxMetaY) maxMetaY = pt.dy;
              }
            }
            final placed = note.academicMeta['placed_images'];
            if (placed is List) {
              for (final item in placed) {
                if (item is Map) {
                  double py = 0.0;
                  if (item['y'] is num) {
                    py = (item['y'] as num).toDouble();
                  } else if (item['position'] is List &&
                      (item['position'] as List).length >= 2 &&
                      (item['position'] as List)[1] is num) {
                    py = ((item['position'] as List)[1] as num).toDouble();
                  }
                  final ph = (item['height'] as num?)?.toDouble() ?? 0.0;
                  if (py < minMetaY) minMetaY = py;
                  if (py + ph > maxMetaY) maxMetaY = py + ph;
                }
              }
            }
            if (note.content.trim().isNotEmpty) {
              minMetaY = 0.0;
              maxMetaY = math.max(maxMetaY, 350.0);
            }

            final totalCanvasH =
                (note.academicMeta['canvas_height'] as num?)?.toDouble() ??
                1400.0;
            final scaleRatio = h / math.max(1.0, totalCanvasH);
            final bounds = _detectRasterInkBounds(
              decoded,
              minMetaY: minMetaY.isFinite ? minMetaY : 0.0,
              maxMetaY: maxMetaY,
              scaleRatio: scaleRatio,
            );

            final List<List<int>> protectedBands = [];
            if (placed is List) {
              for (final item in placed) {
                if (item is Map) {
                  double py = 0.0;
                  if (item['y'] is num) {
                    py = (item['y'] as num).toDouble();
                  } else if (item['position'] is List &&
                      (item['position'] as List).length >= 2 &&
                      (item['position'] as List)[1] is num) {
                    py = ((item['position'] as List)[1] as num).toDouble();
                  }
                  final ph = (item['height'] as num?)?.toDouble() ?? 0.0;
                  if (ph > 0) {
                    protectedBands.add([
                      math.max(0, (py * scaleRatio).toInt()),
                      math.min(h, ((py + ph) * scaleRatio).toInt()),
                    ]);
                  }
                }
              }
            }

            final croppedH = bounds.bottomY - bounds.topY;
            final page1MaxH = (w * 1.00).toInt();
            final subsequentMaxH = (w * 1.24).toInt();

            if (croppedH <= page1MaxH) {
              final cropped = img.copyCrop(
                decoded,
                x: 0,
                y: bounds.topY,
                width: w,
                height: math.max(1, croppedH),
              );
              _appendValidatedImage(
                processedRasterImages,
                Uint8List.fromList(img.encodePng(cropped)),
              );
            } else {
              final slices = _sliceTallImage(
                decoded,
                startY: bounds.topY,
                firstSliceMaxH: page1MaxH,
                subsequentMaxH: subsequentMaxH,
                maxHeight: bounds.bottomY,
                minTailPx: 60,
                protectedBands: protectedBands,
              );
              for (final sliceBytes in slices) {
                _appendValidatedImage(processedRasterImages, sliceBytes);
              }
            }
            continue;
          }
        } catch (e) {
          logW('Canvas smart slice fallback: $e');
        }
        _appendValidatedImage(processedRasterImages, rawBytes);
      } else {
        // Non-canvas attached images: keep all phone aspect ratios whole (<= 2.6x),
        // only slice ultra-long scrolling captures (> 2.6x).
        final asset = _decodePdfImageAsset(rawBytes);
        if (asset != null) {
          if (asset.pixelHeight > asset.pixelWidth * 2.6) {
            try {
              final decoded = img.decodeImage(rawBytes);
              if (decoded != null) {
                final sliceH = (decoded.width * 1.22).toInt();
                final slices = _sliceTallImage(
                  decoded,
                  firstSliceMaxH: sliceH,
                  subsequentMaxH: sliceH,
                );
                for (final sliceBytes in slices) {
                  _appendValidatedImage(attachedNonCanvasImages, sliceBytes);
                }
                continue;
              }
            } catch (_) {}
          }
          attachedNonCanvasImages.add(asset);
        }
      }
    }

    final contentWidth = PdfPageFormat.a4.width - (_a4HorizontalMargin * 2);

    // Cornell Notes metadata
    final cornellCues = _cleanText(
      note.academicMeta['cornell_cues_text']?.toString() ?? '',
    );
    final cornellSummary = _cleanText(
      note.academicMeta['cornell_summary']?.toString() ?? '',
    );
    final hasCornell = cornellCues.isNotEmpty || cornellSummary.isNotEmpty;
    final cleanContent = _cleanText(note.content.trim());
    final contentChunks = _splitTextForPagination(
      cleanContent,
      maxChunkChars: 800,
    );
    final cueChunks = _splitTextForPagination(cornellCues, maxChunkChars: 700);
    final summaryChunks = _splitTextForPagination(
      cornellSummary,
      maxChunkChars: 700,
    );

    final cleanTags = note.tags
        .map((t) => _cleanText(t.trim()))
        .where((t) => t.isNotEmpty)
        .take(4)
        .toList();

    final bool hasPrecedingBody =
        hasCornell || cleanContent.isNotEmpty || note.checklist.isNotEmpty;
    final bool hasInteractiveStrokes = _strokesInteractWithImages(
      parsedStrokes,
      resolvedPlacements,
    );
    final declaredCanvasWidth =
        (note.academicMeta['canvas_width'] as num?)?.toDouble() ?? 0.0;

    // Pre-build visual section widgets according to note content type
    final List<pw.Widget> visualSectionWidgets = [];
    if (isCanvasNote && hasNativeCanvasData) {
      if (resolvedPlacements.isNotEmpty &&
          (parsedStrokes.isEmpty || !hasInteractiveStrokes)) {
        // 1A. Optional handwritten vector strokes block above unannotated plates
        if (parsedStrokes.isNotEmpty) {
          visualSectionWidgets.addAll(
            _buildVectorCanvasWidgets(
              strokes: parsedStrokes,
              placements: const [],
              paperTemplate: paperTemplateStr,
              paperTone: paperToneStr,
              declaredCanvasWidth: declaredCanvasWidth,
              contentWidth: contentWidth,
              firstBandMaxPtHeight: hasPrecedingBody ? 620.0 : 500.0,
              subsequentMaxPtHeight: 660.0,
              sectionLabel: isDarkTone
                  ? 'DIGITAL CANVAS SKETCH | DARK LAB'
                  : 'DIGITAL CANVAS SKETCH',
              primaryColor: primaryColor,
              secondaryColor: secondaryColor,
              borderColor: borderColor,
              cardBgColor: cardBgColor,
              mutedTextColor: mutedTextColor,
            ),
          );
        }

        // 1B. Clean overlay-free executive visual plates (2-up for portrait pairs!)
        final sortedPlacements =
            List<_CanvasPlacementBox>.from(resolvedPlacements)..sort((a, b) {
              final dy = a.y.compareTo(b.y);
              return dy != 0 ? dy : a.x.compareTo(b.x);
            });
        visualSectionWidgets.addAll(
          _buildVisualPlateWidgets(
            images: sortedPlacements.map((e) => e.asset).toList(),
            contentWidth: contentWidth,
            singlePageMaxHeight: hasPrecedingBody
                ? 600.0
                : _maxPlateImageHeight,
            sectionLabel: sortedPlacements.length == 1
                ? 'DIGITAL CANVAS VISUAL PLATE'
                : 'DIGITAL CANVAS VISUAL PLATES',
            primaryColor: primaryColor,
            secondaryColor: secondaryColor,
            surfaceBgColor: surfaceBgColor,
            cardBgColor: cardBgColor,
            borderColor: borderColor,
            mutedTextColor: mutedTextColor,
          ),
        );
      } else {
        // 2. Full layered vector canvas (infinite-DPI paper + clean placed images + vector strokes)
        visualSectionWidgets.addAll(
          _buildVectorCanvasWidgets(
            strokes: parsedStrokes,
            placements: resolvedPlacements,
            paperTemplate: paperTemplateStr,
            paperTone: paperToneStr,
            declaredCanvasWidth: declaredCanvasWidth,
            contentWidth: contentWidth,
            firstBandMaxPtHeight: hasPrecedingBody ? 630.0 : 535.0,
            subsequentMaxPtHeight: 670.0,
            sectionLabel: isDarkTone
                ? 'DIGITAL CANVAS NOTES | DARK LAB'
                : 'DIGITAL CANVAS & SKETCH NOTES',
            primaryColor: primaryColor,
            secondaryColor: secondaryColor,
            borderColor: borderColor,
            cardBgColor: cardBgColor,
            mutedTextColor: mutedTextColor,
          ),
        );
      }
    } else if (processedRasterImages.isNotEmpty) {
      visualSectionWidgets.addAll(
        _buildRasterSheetsWidgets(
          images: processedRasterImages,
          contentWidth: contentWidth,
          sectionLabel: isDarkTone
              ? 'DIGITAL CANVAS NOTES | DARK LAB'
              : 'DIGITAL CANVAS & SKETCH NOTES',
          isDarkTone: isDarkTone,
          primaryColor: primaryColor,
          secondaryColor: secondaryColor,
          surfaceBgColor: surfaceBgColor,
          cardBgColor: cardBgColor,
          borderColor: borderColor,
          mutedTextColor: mutedTextColor,
        ),
      );
    }

    if (attachedNonCanvasImages.isNotEmpty) {
      visualSectionWidgets.addAll(
        _buildVisualPlateWidgets(
          images: attachedNonCanvasImages,
          contentWidth: contentWidth,
          singlePageMaxHeight: hasPrecedingBody ? 600.0 : _maxPlateImageHeight,
          sectionLabel: attachedNonCanvasImages.length == 1
              ? 'ATTACHED VISUAL REFERENCE'
              : 'ATTACHED VISUAL REFERENCES',
          primaryColor: primaryColor,
          secondaryColor: secondaryColor,
          surfaceBgColor: surfaceBgColor,
          cardBgColor: cardBgColor,
          borderColor: borderColor,
          mutedTextColor: mutedTextColor,
        ),
      );
    }

    pdf.addPage(
      pw.MultiPage(
        maxPages: 100,
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(
            horizontal: _a4HorizontalMargin,
            vertical: _a4VerticalMargin,
          ),
          theme: pw.ThemeData.withFont(
            base: fontRegular,
            bold: fontBold,
            italic: fontItalic,
          ),
          buildBackground: (pw.Context _) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Container(
              color: pageBgColor,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Container(height: 3.5, color: primaryColor),
                  pw.Container(height: 1.0, color: secondaryColor),
                ],
              ),
            ),
          ),
        ),
        header: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 7),
            margin: const pw.EdgeInsets.only(bottom: 10),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: borderColor, width: 0.7),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Row(
                  children: [
                    pw.Container(
                      width: 8,
                      height: 8,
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
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  DateFormat('MMMM dd, yyyy | hh:mm a').format(note.updatedAt),
                  style: pw.TextStyle(color: mutedTextColor, fontSize: 8),
                ),
              ],
            ),
          );
        },
        footer: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(top: 6),
            margin: const pw.EdgeInsets.only(top: 10),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: borderColor, width: 0.7),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TimeChart StudyBook | Academic Knowledge Engine',
                  style: pw.TextStyle(color: mutedTextColor, fontSize: 7.5),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(
                    color: mutedTextColor,
                    fontSize: 8,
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
                note.topicTitle.isNotEmpty ||
                note.noteType == 'canvas' ||
                cleanTags.isNotEmpty) ...[
              pw.Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  if (subjectName != null && subjectName.isNotEmpty)
                    _buildPill(
                      text: _cleanText(subjectName.toUpperCase()),
                      bgColor: primaryContainerColor,
                      textColor: onPrimaryContainerColor,
                      borderColor: primaryColor,
                    ),
                  if (note.chapterTitle.isNotEmpty)
                    _buildPill(
                      text: _cleanText(
                        'CH: ${note.chapterTitle.toUpperCase()}',
                      ),
                      bgColor: primaryContainerColor,
                      textColor: onPrimaryContainerColor,
                      borderColor: primaryColor,
                    ),
                  if (note.topicTitle.isNotEmpty)
                    _buildPill(
                      text: _cleanText(
                        'TOPIC: ${note.topicTitle.toUpperCase()}',
                      ),
                      bgColor: secondaryContainerColor,
                      textColor: onSecondaryContainerColor,
                      borderColor: secondaryColor,
                    ),
                  if (note.noteType == 'canvas')
                    _buildPill(
                      text: 'ACADEMIC CANVAS',
                      bgColor: tertiaryContainerColor,
                      textColor: onTertiaryContainerColor,
                      borderColor: tertiaryColor,
                    ),
                  for (final tag in cleanTags)
                    _buildPill(
                      text: '#${tag.toUpperCase()}',
                      bgColor: cardBgColor,
                      textColor: mutedTextColor,
                      borderColor: borderColor,
                    ),
                ],
              ),
              pw.SizedBox(height: 8),
            ],

            // NOTE TITLE
            if (cleanTitle.length <= 400)
              pw.Text(
                cleanTitle,
                overflow: pw.TextOverflow.span,
                style: pw.TextStyle(
                  color: darkTextColor,
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              )
            else
              ..._splitTextForPagination(cleanTitle, maxChunkChars: 400).map(
                (chunk) => pw.Text(
                  chunk,
                  overflow: pw.TextOverflow.span,
                  style: pw.TextStyle(
                    color: darkTextColor,
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            pw.SizedBox(height: 6),
            pw.Row(
              children: [
                pw.Container(width: 36, height: 2, color: primaryColor),
                pw.Expanded(
                  child: pw.Container(height: 0.6, color: borderColor),
                ),
              ],
            ),
            pw.SizedBox(height: 10),

            // CORNELL NOTES BLOCK (Cues & Summary)
            if (hasCornell) ...[
              pw.NewPage(freeSpace: 48),
              pw.Container(
                width: double.infinity,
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
                    if (cueChunks.isNotEmpty) ...[
                      pw.Padding(
                        padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6),
                        child: pw.Row(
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
                      ),
                      ...cueChunks.map(
                        (chunk) => pw.Padding(
                          padding: const pw.EdgeInsets.fromLTRB(12, 0, 12, 6),
                          child: pw.Text(
                            chunk,
                            overflow: pw.TextOverflow.span,
                            style: pw.TextStyle(
                              color: darkTextColor,
                              fontSize: 9.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      if (summaryChunks.isNotEmpty)
                        pw.Container(height: 0.8, color: borderColor),
                    ],
                    if (summaryChunks.isNotEmpty) ...[
                      pw.Padding(
                        padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6),
                        child: pw.Row(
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
                      ),
                      ...summaryChunks.map(
                        (chunk) => pw.Padding(
                          padding: const pw.EdgeInsets.fromLTRB(12, 0, 12, 6),
                          child: pw.Text(
                            chunk,
                            overflow: pw.TextOverflow.span,
                            style: pw.TextStyle(
                              color: darkTextColor,
                              fontSize: 9.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
            ],

            // NOTE BODY CONTENT (TYPED NOTES)
            if (contentChunks.isNotEmpty) ...[
              if (isCanvasNote) ...[
                pw.Container(
                  width: double.infinity,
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
                        'TYPED STUDY NOTES',
                        style: pw.TextStyle(
                          color: primaryColor,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      for (int i = 0; i < contentChunks.length; i++) ...[
                        pw.Text(
                          contentChunks[i],
                          overflow: pw.TextOverflow.span,
                          style: pw.TextStyle(
                            color: bodyTextColor,
                            fontSize: 10,
                            height: 1.48,
                          ),
                        ),
                        if (i < contentChunks.length - 1)
                          pw.SizedBox(height: 4),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),
              ] else ...[
                for (int i = 0; i < contentChunks.length; i++) ...[
                  pw.Text(
                    contentChunks[i],
                    overflow: pw.TextOverflow.span,
                    style: pw.TextStyle(
                      color: bodyTextColor,
                      fontSize: 10.5,
                      height: 1.48,
                    ),
                  ),
                  if (i < contentChunks.length - 1) pw.SizedBox(height: 4),
                ],
                pw.SizedBox(height: 12),
              ],
            ],

            // CHECKLIST ITEMS
            if (note.checklist.isNotEmpty) ...[
              pw.NewPage(freeSpace: 48),
              pw.Container(
                width: double.infinity,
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
                    pw.Padding(
                      padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 6),
                      child: pw.Text(
                        'CHECKLIST (${note.checklist.where((c) => c.isCompleted).length}/${note.checklist.length} Completed)',
                        style: pw.TextStyle(
                          color: darkTextColor,
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    ...note.checklist.expand((item) {
                      final cleanedItemText = _cleanText(item.text);
                      final itemChunks = _splitTextForPagination(
                        cleanedItemText,
                        maxChunkChars: 650,
                      );
                      final chunks = itemChunks.isEmpty
                          ? const ['']
                          : itemChunks;
                      return chunks.asMap().entries.map((entry) {
                        final isFirst = entry.key == 0;
                        return pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2.5,
                          ),
                          child: pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              if (isFirst)
                                pw.Container(
                                  width: 11,
                                  height: 11,
                                  margin: const pw.EdgeInsets.only(top: 1),
                                  decoration: pw.BoxDecoration(
                                    color: item.isCompleted
                                        ? primaryColor
                                        : surfaceBgColor,
                                    borderRadius: const pw.BorderRadius.all(
                                      pw.Radius.circular(3),
                                    ),
                                    border: pw.Border.all(
                                      color: item.isCompleted
                                          ? primaryColor
                                          : mutedTextColor,
                                      width: 1,
                                    ),
                                  ),
                                  child: item.isCompleted
                                      ? pw.CustomPaint(
                                          size: const PdfPoint(11, 11),
                                          painter: (canvas, size) {
                                            canvas
                                              ..setStrokeColor(PdfColors.white)
                                              ..setLineWidth(1.5)
                                              ..moveTo(2.4, 5.5)
                                              ..lineTo(4.7, 3.1)
                                              ..lineTo(8.6, 7.8)
                                              ..strokePath();
                                          },
                                        )
                                      : null,
                                )
                              else
                                pw.SizedBox(width: 11, height: 11),
                              pw.SizedBox(width: 8),
                              pw.Expanded(
                                child: pw.Text(
                                  entry.value,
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
                      });
                    }),
                    pw.SizedBox(height: 8),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
            ],

            // FULL-WIDTH VISUAL PLATES & DIGITAL CANVAS PRESENTATION
            ...visualSectionWidgets,

            // ATTACHED LECTURE AUDIO MEMO NOTICE
            if (note.audioUrl != null && note.audioUrl!.isNotEmpty) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 4, bottom: 8),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: tertiaryContainerColor,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(6),
                  ),
                  border: pw.Border.all(color: tertiaryColor, width: 0.8),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: pw.BoxDecoration(
                        color: surfaceBgColor,
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(4),
                        ),
                      ),
                      child: pw.Text(
                        'AUDIO',
                        style: pw.TextStyle(
                          color: tertiaryColor,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: pw.Text(
                        'Attached Lecture Voice Memo: ${_cleanText(note.audioUrl!.split(RegExp(r'[/\\]')).last)}',
                        style: pw.TextStyle(
                          color: onTertiaryContainerColor,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ATTACHED EXTERNAL PDF / TEXTBOOK NOTICE (omit self-referential compiled note PDF)
            if (note.documentUrl != null &&
                note.documentUrl!.isNotEmpty &&
                !_isSelfNotePdfUrl(note, note.documentUrl!)) ...[
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 4, bottom: 8),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: secondaryContainerColor,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(6),
                  ),
                  border: pw.Border.all(color: secondaryColor, width: 0.8),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: pw.BoxDecoration(
                        color: surfaceBgColor,
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(4),
                        ),
                      ),
                      child: pw.Text(
                        'DOC',
                        style: pw.TextStyle(
                          color: secondaryColor,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: pw.Text(
                        'Attached Textbook / Slides Document: ${_cleanText(note.documentUrl!.split(RegExp(r'[/\\]')).last)}',
                        style: pw.TextStyle(
                          color: onSecondaryContainerColor,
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

  static pw.Widget _buildSectionBanner({
    required String title,
    required String subtitle,
    required PdfColor primaryColor,
    required PdfColor secondaryColor,
    required PdfColor mutedTextColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 4, bottom: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Row(
            children: [
              pw.Container(
                width: 7,
                height: 7,
                decoration: pw.BoxDecoration(
                  color: secondaryColor,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.SizedBox(width: 6),
              pw.Text(
                title,
                style: pw.TextStyle(
                  color: primaryColor,
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          pw.Text(
            subtitle,
            style: pw.TextStyle(color: mutedTextColor, fontSize: 7.5),
          ),
        ],
      ),
    );
  }

  static List<pw.Widget> _withSectionBanner(
    pw.Widget banner,
    List<pw.Widget> items,
  ) {
    if (items.isEmpty) return const [];
    return [
      pw.Inseparable(
        canSpan: false,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [banner, items.first],
        ),
      ),
      ...items.skip(1),
    ];
  }

  /// Renders attached or un-annotated images cleanly in A4 plates (2-up for portrait pairs).
  static List<pw.Widget> _buildVisualPlateWidgets({
    required List<_PdfImageAsset> images,
    required double contentWidth,
    required double singlePageMaxHeight,
    required String sectionLabel,
    required PdfColor primaryColor,
    required PdfColor secondaryColor,
    required PdfColor surfaceBgColor,
    required PdfColor cardBgColor,
    required PdfColor borderColor,
    required PdfColor mutedTextColor,
  }) {
    if (images.isEmpty) return const [];
    final banner = _buildSectionBanner(
      title: sectionLabel,
      subtitle:
          '${images.length} ${images.length == 1 ? "Figure" : "Figures"} | A4 Executive Fit',
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      mutedTextColor: mutedTextColor,
    );
    final items = <pw.Widget>[];

    pw.Widget buildPlateCard({
      required _PdfImageAsset asset,
      required double cardWidth,
      required double maxImageHeight,
      required int figureNumber,
      double? fixedFrameHeight,
    }) {
      final innerMaxW = math.max(40.0, cardWidth - 16.0);
      final scale = math.min(
        innerMaxW / math.max(1.0, asset.pixelWidth),
        maxImageHeight / math.max(1.0, asset.pixelHeight),
      );
      final renderW = asset.pixelWidth * scale;
      final renderH = asset.pixelHeight * scale;
      final frameH = fixedFrameHeight ?? renderH;

      return pw.Container(
        width: cardWidth,
        decoration: pw.BoxDecoration(
          color: surfaceBgColor,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          border: pw.Border.all(color: borderColor, width: 0.9),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              height: frameH + 12.0,
              padding: const pw.EdgeInsets.all(6),
              child: pw.Center(
                child: pw.ClipRRect(
                  horizontalRadius: 6,
                  verticalRadius: 6,
                  child: pw.Image(
                    asset.image,
                    width: renderW,
                    height: renderH,
                    fit: pw.BoxFit.contain,
                  ),
                ),
              ),
            ),
            if (images.length > 1) ...[
              pw.Container(height: 0.6, color: borderColor),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: pw.BoxDecoration(
                  color: cardBgColor,
                  borderRadius: const pw.BorderRadius.only(
                    bottomLeft: pw.Radius.circular(8),
                    bottomRight: pw.Radius.circular(8),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'FIGURE $figureNumber',
                      style: pw.TextStyle(
                        color: primaryColor,
                        fontSize: 7,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.7,
                      ),
                    ),
                    pw.Text(
                      '${asset.pixelWidth.toInt()}x${asset.pixelHeight.toInt()}',
                      style: pw.TextStyle(color: mutedTextColor, fontSize: 6.5),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    int i = 0;
    while (i < images.length) {
      final first = images[i];
      final bool pairPortraits =
          first.aspectRatio < 0.88 &&
          i + 1 < images.length &&
          images[i + 1].aspectRatio < 0.88;

      if (pairPortraits) {
        final second = images[i + 1];
        const double colGap = 12.0;
        final colW = (contentWidth - colGap) / 2.0;
        final innerMaxW = colW - 16.0;
        final maxImgH = i == 0
            ? math.min(_maxPlateImageHeight, singlePageMaxHeight)
            : 580.0;

        final scale1 = math.min(
          innerMaxW / math.max(1.0, first.pixelWidth),
          maxImgH / math.max(1.0, first.pixelHeight),
        );
        final scale2 = math.min(
          innerMaxW / math.max(1.0, second.pixelWidth),
          maxImgH / math.max(1.0, second.pixelHeight),
        );
        final sharedFrameH = math.max(
          first.pixelHeight * scale1,
          second.pixelHeight * scale2,
        );

        items.add(
          pw.Inseparable(
            canSpan: false,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                buildPlateCard(
                  asset: first,
                  cardWidth: colW,
                  maxImageHeight: maxImgH,
                  figureNumber: i + 1,
                  fixedFrameHeight: sharedFrameH,
                ),
                pw.SizedBox(width: colGap),
                buildPlateCard(
                  asset: second,
                  cardWidth: colW,
                  maxImageHeight: maxImgH,
                  figureNumber: i + 2,
                  fixedFrameHeight: sharedFrameH,
                ),
              ],
            ),
          ),
        );
        items.add(pw.SizedBox(height: 12));
        i += 2;
      } else {
        final maxImgH = i == 0
            ? singlePageMaxHeight
            : _maxMultiSheetImageHeight;
        items.add(
          pw.Inseparable(
            canSpan: false,
            child: buildPlateCard(
              asset: first,
              cardWidth: contentWidth,
              maxImageHeight: maxImgH,
              figureNumber: i + 1,
            ),
          ),
        );
        items.add(pw.SizedBox(height: 12));
        i += 1;
      }
    }

    return _withSectionBanner(banner, items);
  }

  /// Renders infinite-DPI vector paper ruling/grid/dots + placed images + handwritten strokes.
  static List<pw.Widget> _buildVectorCanvasWidgets({
    required List<_ParsedCanvasStroke> strokes,
    required List<_CanvasPlacementBox> placements,
    required String paperTemplate,
    required String paperTone,
    required double declaredCanvasWidth,
    required double contentWidth,
    required double firstBandMaxPtHeight,
    required double subsequentMaxPtHeight,
    required String sectionLabel,
    required PdfColor primaryColor,
    required PdfColor secondaryColor,
    required PdfColor borderColor,
    required PdfColor cardBgColor,
    required PdfColor mutedTextColor,
  }) {
    double minY = double.infinity;
    double maxY = 0.0;
    double maxX = 0.0;

    for (final p in placements) {
      if (p.y < minY) minY = p.y;
      if (p.bottom > maxY) maxY = p.bottom;
      if (p.right > maxX) maxX = p.right;
    }
    for (final s in strokes) {
      final pad = s.strokeWidth;
      for (final pt in s.points) {
        if (pt.dy - pad < minY) minY = pt.dy - pad;
        if (pt.dy + pad > maxY) maxY = pt.dy + pad;
        if (pt.dx + pad > maxX) maxX = pt.dx + pad;
      }
    }

    if (!minY.isFinite || maxY <= minY) return const [];

    final effectiveCanvasW = math.max(
      380.0,
      math.min(1200.0, math.max(declaredCanvasWidth, maxX + 24.0)),
    );
    final cropTop = math.max(0.0, minY - 20.0);
    final cropBottom = maxY + 24.0;
    final canvasToPt = contentWidth / effectiveCanvasW;

    // Partition vertical canvas bounds into A4 bands without slicing placed images
    final bands = <_CanvasBand>[];
    var currentY = cropTop;
    while (currentY < cropBottom - 4.0) {
      final isFirstBand = bands.isEmpty;
      final limitPtH = isFirstBand
          ? firstBandMaxPtHeight
          : subsequentMaxPtHeight;
      final limitCanvasH = limitPtH / canvasToPt;
      final maxBandCanvasH = subsequentMaxPtHeight / canvasToPt;
      final remaining = cropBottom - currentY;

      if (remaining <= limitCanvasH) {
        bands.add(_CanvasBand(startY: currentY, endY: cropBottom));
        break;
      }

      var targetEndY = currentY + limitCanvasH;
      for (final p in placements) {
        if (p.y < targetEndY && p.bottom > targetEndY) {
          final cutAbove = p.y - 10.0;
          if (cutAbove - currentY >= (80.0 / canvasToPt)) {
            targetEndY = cutAbove;
            break;
          }
          final fitBandH = (p.bottom + 12.0) - currentY;
          if (fitBandH <= maxBandCanvasH * 1.18) {
            targetEndY = math.min(cropBottom, p.bottom + 12.0);
            break;
          }
        }
      }

      targetEndY = math.max(currentY + 40.0, math.min(cropBottom, targetEndY));
      bands.add(_CanvasBand(startY: currentY, endY: targetEndY));
      currentY = targetEndY;
    }

    final palette = _resolvePaperPalette(paperTone);
    final banner = _buildSectionBanner(
      title: sectionLabel,
      subtitle:
          '${bands.length} ${bands.length == 1 ? "Sheet" : "Sheets"} | Vector Scale',
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      mutedTextColor: mutedTextColor,
    );
    final items = <pw.Widget>[];

    final isMultiBand = bands.length > 1;
    for (int idx = 0; idx < bands.length; idx++) {
      final band = bands[idx];
      final bandCanvasH = math.max(40.0, band.endY - band.startY);
      final naturalH = bandCanvasH * canvasToPt;
      final maxPtH = idx == 0 ? firstBandMaxPtHeight : subsequentMaxPtHeight;
      final fitScale = naturalH > maxPtH ? (maxPtH / naturalH) : 1.0;
      final boxW = contentWidth * fitScale;
      final boxH = naturalH * fitScale;
      final ptPerPx = canvasToPt * fitScale;

      final bandPlacements = placements
          .where((p) => p.bottom > band.startY && p.y < band.endY)
          .toList();
      final bandStrokes = strokes.where((s) {
        final pad = s.strokeWidth;
        for (final pt in s.points) {
          if (pt.dy + pad >= band.startY && pt.dy - pad <= band.endY) {
            return true;
          }
        }
        return false;
      }).toList();

      items.add(
        pw.Inseparable(
          canSpan: false,
          child: pw.Center(
            child: pw.Container(
              width: boxW,
              decoration: pw.BoxDecoration(
                color: palette.background,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(color: borderColor, width: 0.9),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  if (isMultiBand) ...[
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: pw.BoxDecoration(
                        color: cardBgColor,
                        borderRadius: const pw.BorderRadius.only(
                          topLeft: pw.Radius.circular(8),
                          topRight: pw.Radius.circular(8),
                        ),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'NOTE SHEET ${idx + 1} OF ${bands.length}',
                            style: pw.TextStyle(
                              color: primaryColor,
                              fontSize: 7.5,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                          pw.Text(
                            'TimeChart StudyBook Vector Canvas',
                            style: pw.TextStyle(
                              color: mutedTextColor,
                              fontSize: 7,
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.Container(height: 0.7, color: borderColor),
                  ],
                  pw.ClipRRect(
                    horizontalRadius: isMultiBand ? 0 : 8,
                    verticalRadius: 8,
                    child: pw.Container(
                      width: boxW,
                      height: boxH,
                      child: pw.Stack(
                        children: [
                          // 1. Vector Paper Template Background
                          pw.CustomPaint(
                            size: PdfPoint(boxW, boxH),
                            painter: (canvas, size) {
                              _paintVectorPaper(
                                canvas: canvas,
                                size: size,
                                template: paperTemplate,
                                palette: palette,
                                bandStartY: band.startY,
                                ptPerPx: ptPerPx,
                              );
                            },
                          ),
                          // 2. Clean Un-selected Placed Images
                          for (final p in bandPlacements)
                            pw.Positioned(
                              left: p.x * ptPerPx,
                              top: (p.y - band.startY) * ptPerPx,
                              child: pw.ClipRRect(
                                horizontalRadius: 4,
                                verticalRadius: 4,
                                child: pw.Image(
                                  p.asset.image,
                                  width: p.width * ptPerPx,
                                  height: p.height * ptPerPx,
                                  fit: pw.BoxFit.contain,
                                ),
                              ),
                            ),
                          // 3. Vector Handwritten & Highlighter Strokes
                          if (bandStrokes.isNotEmpty)
                            pw.CustomPaint(
                              size: PdfPoint(boxW, boxH),
                              painter: (canvas, size) {
                                _paintVectorStrokes(
                                  canvas: canvas,
                                  size: size,
                                  strokes: bandStrokes,
                                  bandStartY: band.startY,
                                  ptPerPx: ptPerPx,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      items.add(pw.SizedBox(height: 12));
    }

    return _withSectionBanner(banner, items);
  }

  static void _paintVectorPaper({
    required PdfGraphics canvas,
    required PdfPoint size,
    required String template,
    required _PaperPalette palette,
    required double bandStartY,
    required double ptPerPx,
  }) {
    canvas
      ..saveContext()
      ..setFillColor(palette.background)
      ..drawRect(0, 0, size.x, size.y)
      ..fillPath();

    if (template == 'blank') {
      canvas.restoreContext();
      return;
    }

    const double lineHeight = 32.0;
    const double gridSpacing = 24.0;

    if (template == 'ruled') {
      canvas
        ..setStrokeColor(palette.lineColor)
        ..setLineWidth(0.75 * ptPerPx);
      final double firstLineIndex = ((bandStartY / lineHeight).floor() + 1)
          .toDouble();
      for (
        double cy = firstLineIndex * lineHeight;
        (cy - bandStartY) * ptPerPx < size.y;
        cy += lineHeight
      ) {
        final py = size.y - (cy - bandStartY) * ptPerPx;
        if (py >= 0 && py <= size.y) {
          canvas.drawLine(0, py, size.x, py);
        }
      }
      canvas.strokePath();

      final marginX = 48.0 * ptPerPx;
      if (marginX < size.x) {
        canvas
          ..setStrokeColor(palette.marginColor)
          ..setLineWidth(1.1 * ptPerPx)
          ..drawLine(marginX, 0, marginX, size.y)
          ..strokePath();
      }
    } else if (template == 'grid') {
      canvas
        ..setStrokeColor(palette.lineColor)
        ..setLineWidth(0.7 * ptPerPx);
      for (double cx = gridSpacing; cx * ptPerPx < size.x; cx += gridSpacing) {
        final px = cx * ptPerPx;
        canvas.drawLine(px, 0, px, size.y);
      }
      final double firstRow = ((bandStartY / gridSpacing).floor() + 1)
          .toDouble();
      for (
        double cy = firstRow * gridSpacing;
        (cy - bandStartY) * ptPerPx < size.y;
        cy += gridSpacing
      ) {
        final py = size.y - (cy - bandStartY) * ptPerPx;
        if (py >= 0 && py <= size.y) {
          canvas.drawLine(0, py, size.x, py);
        }
      }
      canvas.strokePath();
    } else if (template == 'dots') {
      canvas.setFillColor(palette.dotColor);
      final double firstRow = ((bandStartY / gridSpacing).floor() + 1)
          .toDouble();
      final radius = math.max(0.55, 0.9 * ptPerPx);
      for (double cx = gridSpacing; cx * ptPerPx < size.x; cx += gridSpacing) {
        final px = cx * ptPerPx;
        for (
          double cy = firstRow * gridSpacing;
          (cy - bandStartY) * ptPerPx < size.y;
          cy += gridSpacing
        ) {
          final py = size.y - (cy - bandStartY) * ptPerPx;
          if (py >= 0 && py <= size.y) {
            canvas.drawEllipse(px, py, radius, radius);
          }
        }
      }
      canvas.fillPath();
    } else if (template == 'cornell') {
      final cueX = math.min(size.x * 0.35, 210.0 * ptPerPx);
      canvas
        ..setStrokeColor(palette.lineColor)
        ..setLineWidth(0.75 * ptPerPx);
      final double firstLineIndex = ((bandStartY / lineHeight).floor() + 1)
          .toDouble();
      for (
        double cy = firstLineIndex * lineHeight;
        (cy - bandStartY) * ptPerPx < size.y;
        cy += lineHeight
      ) {
        final py = size.y - (cy - bandStartY) * ptPerPx;
        if (py >= 0 && py <= size.y) {
          canvas.drawLine(cueX, py, size.x, py);
        }
      }
      canvas.strokePath();

      canvas
        ..setStrokeColor(palette.marginColor)
        ..setLineWidth(1.1 * ptPerPx)
        ..drawLine(cueX, 0, cueX, size.y)
        ..strokePath();
    }

    canvas.restoreContext();
  }

  static void _paintVectorStrokes({
    required PdfGraphics canvas,
    required PdfPoint size,
    required List<_ParsedCanvasStroke> strokes,
    required double bandStartY,
    required double ptPerPx,
  }) {
    canvas
      ..saveContext()
      ..drawRect(0, 0, size.x, size.y)
      ..clipPath()
      ..setLineJoin(PdfLineJoin.round);

    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      canvas.saveContext();
      if (s.alpha < 0.99) {
        canvas.setGraphicState(
          PdfGraphicState(strokeOpacity: s.alpha, fillOpacity: s.alpha),
        );
      }
      canvas
        ..setLineCap(s.isHighlighter ? PdfLineCap.square : PdfLineCap.round)
        ..setLineWidth(math.max(0.6, s.strokeWidth * ptPerPx));

      if (s.points.length == 1) {
        final pt = s.points.first;
        final px = pt.dx * ptPerPx;
        final py = size.y - (pt.dy - bandStartY) * ptPerPx;
        final r = math.max(0.5, (s.strokeWidth * ptPerPx) / 2.0);
        canvas
          ..setFillColor(s.color)
          ..drawEllipse(px, py, r, r)
          ..fillPath()
          ..restoreContext();
        continue;
      }

      double toPdfX(Offset o) => o.dx * ptPerPx;
      double toPdfY(Offset o) => size.y - (o.dy - bandStartY) * ptPerPx;

      var curX = toPdfX(s.points.first);
      var curY = toPdfY(s.points.first);
      canvas
        ..setStrokeColor(s.color)
        ..moveTo(curX, curY);

      for (int i = 0; i < s.points.length - 1; i++) {
        final p1 = s.points[i];
        final p2 = s.points[i + 1];
        final qx = toPdfX(p1);
        final qy = toPdfY(p1);
        final mx = (toPdfX(p1) + toPdfX(p2)) / 2.0;
        final my = (toPdfY(p1) + toPdfY(p2)) / 2.0;

        // Exact quadratic -> cubic Bezier degree elevation
        final c1x = curX + (2.0 / 3.0) * (qx - curX);
        final c1y = curY + (2.0 / 3.0) * (qy - curY);
        final c2x = mx + (2.0 / 3.0) * (qx - mx);
        final c2y = my + (2.0 / 3.0) * (qy - my);
        canvas.curveTo(c1x, c1y, c2x, c2y, mx, my);
        curX = mx;
        curY = my;
      }

      final last = s.points.last;
      canvas
        ..lineTo(toPdfX(last), toPdfY(last))
        ..strokePath()
        ..restoreContext();
    }

    canvas.restoreContext();
  }

  /// Raster fallback presentation when clean raw placed images / strokes are unavailable.
  static List<pw.Widget> _buildRasterSheetsWidgets({
    required List<_PdfImageAsset> images,
    required double contentWidth,
    required String sectionLabel,
    required bool isDarkTone,
    required PdfColor primaryColor,
    required PdfColor secondaryColor,
    required PdfColor surfaceBgColor,
    required PdfColor cardBgColor,
    required PdfColor borderColor,
    required PdfColor mutedTextColor,
  }) {
    if (images.isEmpty) return const [];
    final isMultiSheet = images.length > 1;
    final canvasSurfaceColor = isDarkTone
        ? PdfColor.fromHex('#131823')
        : surfaceBgColor;

    final banner = _buildSectionBanner(
      title: sectionLabel,
      subtitle:
          '${images.length} ${images.length == 1 ? "Sheet" : "Sheets"} | Vector Scale',
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      mutedTextColor: mutedTextColor,
    );
    final items = <pw.Widget>[];

    for (int idx = 0; idx < images.length; idx++) {
      final asset = images[idx];
      final pageIdx = idx + 1;
      final maxImgW = contentWidth - 2.0;
      final maxImgH = (idx == 0 && isMultiSheet)
          ? 520.0
          : (isMultiSheet
                ? _maxMultiSheetImageHeight
                : _maxStandaloneImageHeight);
      final scale = math.min(
        maxImgW / math.max(1.0, asset.pixelWidth),
        maxImgH / math.max(1.0, asset.pixelHeight),
      );
      final renderW = asset.pixelWidth * scale;
      final renderH = asset.pixelHeight * scale;

      items.add(
        pw.Inseparable(
          canSpan: false,
          child: pw.Container(
            width: double.infinity,
            decoration: pw.BoxDecoration(
              color: canvasSurfaceColor,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              border: pw.Border.all(color: borderColor, width: 0.9),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                if (isMultiSheet) ...[
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: cardBgColor,
                      borderRadius: const pw.BorderRadius.only(
                        topLeft: pw.Radius.circular(8),
                        topRight: pw.Radius.circular(8),
                      ),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'NOTE SHEET $pageIdx OF ${images.length}',
                          style: pw.TextStyle(
                            color: primaryColor,
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                        pw.Text(
                          'TimeChart StudyBook Canvas',
                          style: pw.TextStyle(
                            color: mutedTextColor,
                            fontSize: 7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Container(height: 0.7, color: borderColor),
                ],
                pw.Center(
                  child: pw.ClipRRect(
                    horizontalRadius: isMultiSheet ? 0 : 8,
                    verticalRadius: 8,
                    child: pw.Image(
                      asset.image,
                      width: renderW,
                      height: renderH,
                      fit: pw.BoxFit.contain,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      items.add(pw.SizedBox(height: 12));
    }

    return _withSectionBanner(banner, items);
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

  static String _buildSafePdfFileName(String title) {
    final sanitized = title
        .replaceAll(RegExp(r'[^\w\s-]'), '_')
        .trim()
        .replaceAll(RegExp(r'_+'), '_');
    final stem = RegExp(r'[A-Za-z0-9]').hasMatch(sanitized)
        ? sanitized
        : 'Study_Note';
    return '$stem.pdf';
  }

  /// Interactive Fullscreen PDF Preview, Print & Share
  static Future<void> previewOrPrintPdf(
    BuildContext context,
    NoteModel note, {
    String? subjectName,
    bool? isDarkTheme,
  }) async {
    try {
      final resolvedDark =
          isDarkTheme ?? (Theme.of(context).brightness == Brightness.dark);
      final safeTitle = note.title.isNotEmpty ? note.title : 'Study_Note';
      final fileName = _buildSafePdfFileName(safeTitle);

      await Printing.layoutPdf(
        name: fileName,
        onLayout: (PdfPageFormat format) async => generateNotePdf(
          note: note,
          subjectName: subjectName,
          isDarkTheme: resolvedDark,
        ),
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
    bool? isDarkTheme,
  }) async {
    try {
      final resolvedDark =
          isDarkTheme ?? (Theme.of(context).brightness == Brightness.dark);
      final bytes = await generateNotePdf(
        note: note,
        subjectName: subjectName,
        isDarkTheme: resolvedDark,
      );

      final safeTitle = note.title.isNotEmpty ? note.title : 'Study_Note';
      final fileName = _buildSafePdfFileName(safeTitle);

      String? savedPath;
      try {
        Directory dir;
        if (Platform.isAndroid) {
          dir =
              (await getExternalStorageDirectory()) ??
              (await getApplicationDocumentsDirectory());
        } else {
          dir =
              (await getDownloadsDirectory()) ??
              (await getApplicationDocumentsDirectory());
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
      AppSnackbar.error('Failed to generate PDF. Please try again.');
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
    bool? isDarkTheme,
  }) async {
    try {
      String? currentAuthUserId;
      try {
        currentAuthUserId = Supabase.instance.client.auth.currentUser?.id;
      } catch (_) {
        currentAuthUserId = null;
      }
      final userId = (currentAuthUserId != null && currentAuthUserId.isNotEmpty)
          ? currentAuthUserId
          : note.userId;
      if (userId.isEmpty) {
        logW(
          '⚠️ [StudyNotePdfService] Cannot compile & upload PDF: No userId available',
        );
        return null;
      }

      logI(
        '📄 [StudyNotePdfService] Compiling A4 PDF for Note: "${note.title}" (${note.id})...',
      );
      final bytes = await generateNotePdf(
        note: note,
        subjectName: subjectName,
        isDarkTheme: isDarkTheme,
      );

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

      // Invalidate any stale theme-tagged cached PDFs when content is updated
      for (final suffix in [
        '_dark.pdf',
        '_light.pdf',
        '_${pdfCacheVersion}_dark.pdf',
        '_${pdfCacheVersion}_light.pdf',
      ]) {
        final f = File(p.join(cacheDir.path, '${note.id}$suffix'));
        if (f.existsSync()) {
          try {
            f.deleteSync();
          } catch (_) {}
        }
      }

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
          'UPDATE study_notes SET document_url = ?, updated_at = ? WHERE id = ? AND user_id = ?',
          [finalStoragePath, DateTime.now().toIso8601String(), note.id, userId],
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
  /// If already cached locally and [forceRegenerate] is false, returns it immediately.
  static Future<File?> ensureLocalPdf({
    required NoteModel note,
    String? subjectName,
    bool? isDarkTheme,
    bool forceRegenerate = false,
  }) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final cacheDir = Directory(
        p.join(appDir.path, 'media_cache', MediaBucket.notesMedia.bucketName),
      );
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }

      final suffix = isDarkTheme == null
          ? ''
          : (isDarkTheme ? '_dark' : '_light');
      final localPdfFile = File(
        p.join(cacheDir.path, '${note.id}_$pdfCacheVersion$suffix.pdf'),
      );
      if (!forceRegenerate &&
          await localPdfFile.exists() &&
          (await localPdfFile.length()) > 0) {
        return localPdfFile;
      }

      final bytes = await generateNotePdf(
        note: note,
        subjectName: subjectName,
        isDarkTheme: isDarkTheme,
      );
      await localPdfFile.writeAsBytes(bytes, flush: true);
      final canonicalLocal = File(p.join(cacheDir.path, '${note.id}.pdf'));
      await canonicalLocal.writeAsBytes(bytes, flush: true);
      return localPdfFile;
    } catch (e) {
      logE('❌ Failed to ensure local note PDF', error: e);
      return null;
    }
  }
}
