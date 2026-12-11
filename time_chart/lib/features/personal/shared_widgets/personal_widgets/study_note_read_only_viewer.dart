// ============================================================
// FILE: lib/features/personal/shared_widgets/personal_widgets/study_note_read_only_viewer.dart
// PURPOSE: Shared helpers & pure read-only viewer for Study Note A4 PDFs and linked NoteModels
//          Fully synchronized with TimeChart AppTheme (Light & Dark ColorScheme + Poppins Typography)
// ============================================================

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/logger.dart';

/// Shared URL classification, note-ID extraction, and theme-aware PDF loading helpers
/// used consistently across Day Tasks, Week Tasks, Long Goals, Bucket List,
/// Diary entries, Feedback sections, Media Galleries, and Full-Screen viewers.
class StudyNoteMediaHelper {
  StudyNoteMediaHelper._();

  static const Set<String> _nonOwnerSegments = {
    'media_cache',
    'sign',
    'public',
    'authenticated',
    'object',
    'render',
    'storage',
    'v1',
  };

  /// Strips scheme/query/fragment and normalizes slashes to inspect the clean path.
  static String cleanMediaPath(String url) {
    if (url.isEmpty) return '';
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('file://')) {
      final parsed = Uri.tryParse(trimmed);
      if (parsed != null && parsed.path.isNotEmpty) {
        return parsed.path;
      }
    }
    return trimmed.split('?').first.split('#').first;
  }

  /// Returns true when [url] represents a Study Note A4 PDF or document in notes-media.
  static bool isStudyNotePdf(String url) {
    if (url.isEmpty) return false;
    final clean = cleanMediaPath(url).replaceAll('\\', '/').toLowerCase();
    return clean.endsWith('.pdf') ||
        clean.contains('/notes-media/') ||
        clean.startsWith('notes-media/');
  }

  /// Resolves the appropriate [MediaBucket] for [url], forcing [MediaBucket.notesMedia]
  /// whenever [url] belongs to Study Notes so mixed-bucket callers never sign against the wrong bucket.
  static MediaBucket? resolveEffectiveBucket(
    String url,
    MediaBucket? fallbackBucket,
  ) {
    final clean = cleanMediaPath(url).replaceAll('\\', '/').toLowerCase();
    if (clean.contains('/notes-media/') || clean.startsWith('notes-media/')) {
      return MediaBucket.notesMedia;
    }
    return fallbackBucket;
  }

  /// Separates attached Study Note PDFs from standard visual/audio media items.
  static ({List<String> noteUrls, List<String> otherUrls}) partitionUrls(
    Iterable<String> urls,
  ) {
    final notes = <String>[];
    final others = <String>[];
    for (final raw in urls) {
      if (raw.trim().isEmpty) continue;
      if (isStudyNotePdf(raw)) {
        notes.add(raw);
      } else {
        others.add(raw);
      }
    }
    return (noteUrls: notes, otherUrls: others);
  }

  /// Extracts normalized path segments across POSIX, Windows, and HTTPS URLs.
  static List<String> _segments(String url) {
    return cleanMediaPath(
      url,
    ).replaceAll('\\', '/').split('/').where((s) => s.isNotEmpty).toList();
  }

  /// Extracts the note UUID/ID from canonical `{userId}/{noteId}/notes-media/{noteId}.pdf`,
  /// local cache `.../media_cache/notes-media/{noteId}.pdf`, or signed Supabase URLs.
  static String? extractNoteId(String url) {
    final segments = _segments(url);
    if (segments.isEmpty) return null;

    final nmIdx = segments.lastIndexOf('notes-media');
    if (nmIdx != -1) {
      if (nmIdx > 0) {
        final beforeNm = segments[nmIdx - 1];
        if (!_nonOwnerSegments.contains(beforeNm) &&
            nmIdx + 1 < segments.length &&
            segments[nmIdx + 1].toLowerCase().endsWith('.pdf')) {
          final fileStem = segments[nmIdx + 1].replaceAll(
            RegExp(r'\.pdf$', caseSensitive: false),
            '',
          );
          if (fileStem.isNotEmpty) return fileStem;
        }
        if (!_nonOwnerSegments.contains(beforeNm)) {
          return beforeNm;
        }
      }
      if (nmIdx + 1 < segments.length) {
        final fileName = segments.last;
        if (fileName.toLowerCase().endsWith('.pdf')) {
          final stem = fileName.replaceAll(
            RegExp(r'\.pdf$', caseSensitive: false),
            '',
          );
          if (stem.isNotEmpty) return stem;
        }
      }
    }

    final last = segments.last;
    if (last.toLowerCase().endsWith('.pdf')) {
      final stem = last.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      if (stem.isNotEmpty) return stem;
    }
    return null;
  }

  /// Extracts `{ownerUserId}` from `{userId}/{noteId}/notes-media/{noteId}.pdf` when present.
  static String? extractOwnerUserId(String url) {
    final segments = _segments(url);
    final nmIdx = segments.lastIndexOf('notes-media');
    if (nmIdx >= 2) {
      final noteFolder = segments[nmIdx - 1];
      final candidate = segments[nmIdx - 2];
      if (!_nonOwnerSegments.contains(noteFolder.toLowerCase()) &&
          !_nonOwnerSegments.contains(candidate.toLowerCase()) &&
          !candidate.contains(':') &&
          candidate.isNotEmpty) {
        return candidate;
      }
    }
    return null;
  }

  /// Produces a clean display label from a document URL when the note row isn't cached locally.
  static String friendlyFileName(String url, {NoteModel? note}) {
    if (note != null && note.title.trim().isNotEmpty) {
      return note.title.trim();
    }
    final segments = _segments(url);
    if (segments.isEmpty) return 'Attached Study Note';
    final raw = segments.last;
    if (raw.toLowerCase().endsWith('.pdf')) {
      return 'Study Note ($raw)';
    }
    return raw;
  }

  /// Resolves and loads theme-matched PDF bytes from:
  /// 1. When [note] is available, crisp theme-matched vector PDF (invalidating if note updated)
  /// 2. Direct local cached file
  /// 3. Resolved storage path / signed HTTP(S) URL download
  static Future<Uint8List?> loadPdfBytes({
    required String documentUrl,
    NoteModel? note,
    bool? isDarkTheme,
  }) async {
    // When full NoteModel is available locally/online, render or reuse the
    // theme-synchronized A4 PDF so it always follows active AppTheme & latest note edits.
    if (note != null) {
      try {
        Directory? cacheDir;
        try {
          final appDir = await getApplicationDocumentsDirectory().timeout(
            const Duration(milliseconds: 400),
          );
          cacheDir = Directory(
            p.join(
              appDir.path,
              'media_cache',
              MediaBucket.notesMedia.bucketName,
            ),
          );
        } catch (_) {
          cacheDir = null;
        }

        final suffix = isDarkTheme == null
            ? ''
            : (isDarkTheme ? '_dark' : '_light');
        final versionedName =
            '${note.id}_${StudyNotePdfService.pdfCacheVersion}$suffix.pdf';
        if (cacheDir != null) {
          final candidate = File(p.join(cacheDir.path, versionedName));
          final isFresh =
              candidate.existsSync() &&
              candidate.lengthSync() > 0 &&
              !candidate.lastModifiedSync().isBefore(note.updatedAt);
          if (isFresh) {
            final bytes = candidate.readAsBytesSync();
            if (bytes.isNotEmpty) return bytes;
          }
        }

        final generated = await StudyNotePdfService.generateNotePdf(
          note: note,
          isDarkTheme: isDarkTheme,
        );
        if (generated.isNotEmpty) {
          if (cacheDir != null) {
            try {
              if (!cacheDir.existsSync()) {
                cacheDir.createSync(recursive: true);
              }
              final cachedFile = File(p.join(cacheDir.path, versionedName));
              cachedFile.writeAsBytesSync(generated, flush: true);
            } catch (_) {}
          }
          return generated;
        }
      } catch (e) {
        logW('StudyNoteMediaHelper themed PDF generation fallback: $e');
      }
    }

    final candidateUrls = <String>[
      if (documentUrl.trim().isNotEmpty) documentUrl.trim(),
      if (note?.documentUrl != null &&
          note!.documentUrl!.trim().isNotEmpty &&
          note.documentUrl!.trim() != documentUrl.trim())
        note.documentUrl!.trim(),
    ];

    for (final rawUrl in candidateUrls) {
      if (!rawUrl.startsWith('http://') && !rawUrl.startsWith('https://')) {
        final localPath = rawUrl.startsWith('file://')
            ? (Uri.tryParse(rawUrl)?.toFilePath() ?? rawUrl)
            : rawUrl;
        final file = File(localPath);
        if (file.existsSync()) {
          final bytes = file.readAsBytesSync();
          if (bytes.isNotEmpty) return bytes;
        }
      }

      String? resolvedUrl;
      final canResolveRemoteOrCached =
          rawUrl.startsWith('http://') ||
          rawUrl.startsWith('https://') ||
          PowerSyncService().isInitialized;
      if (canResolveRemoteOrCached) {
        try {
          resolvedUrl = await UniversalMediaService().resolveUrl(
            rawUrl,
            MediaBucket.notesMedia,
          );
        } catch (e) {
          logW('StudyNoteMediaHelper resolveUrl failed ($rawUrl): $e');
        }
      }

      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        if (!resolvedUrl.startsWith('http://') &&
            !resolvedUrl.startsWith('https://')) {
          final localPath = resolvedUrl.startsWith('file://')
              ? (Uri.tryParse(resolvedUrl)?.toFilePath() ?? resolvedUrl)
              : resolvedUrl;
          final file = File(localPath);
          if (file.existsSync()) {
            final bytes = file.readAsBytesSync();
            if (bytes.isNotEmpty) return bytes;
          }
        } else {
          final downloaded = await _downloadAndCachePdf(
            resolvedUrl,
            noteId: note?.id ?? extractNoteId(rawUrl),
            storagePath: rawUrl,
          );
          if (downloaded != null && downloaded.isNotEmpty) {
            return downloaded;
          }
        }
      } else if (rawUrl.startsWith('http://') ||
          rawUrl.startsWith('https://')) {
        final downloaded = await _downloadAndCachePdf(
          rawUrl,
          noteId: note?.id ?? extractNoteId(rawUrl),
        );
        if (downloaded != null && downloaded.isNotEmpty) {
          return downloaded;
        }
      }
    }

    return null;
  }

  static Future<Uint8List?> _downloadAndCachePdf(
    String httpUrl, {
    String? noteId,
    String? storagePath,
  }) async {
    try {
      final uri = Uri.tryParse(httpUrl);
      if (uri == null) return null;
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        logW(
          'StudyNoteMediaHelper HTTP ${response.statusCode} downloading PDF: $httpUrl',
        );
        return null;
      }
      final bytes = response.bodyBytes;
      if (bytes.isEmpty) return null;

      if (noteId != null && noteId.isNotEmpty) {
        try {
          final appDir = await getApplicationDocumentsDirectory();
          final cacheDir = Directory(
            p.join(
              appDir.path,
              'media_cache',
              MediaBucket.notesMedia.bucketName,
            ),
          );
          if (!await cacheDir.exists()) {
            await cacheDir.create(recursive: true);
          }
          final cachedFile = File(p.join(cacheDir.path, '$noteId.pdf'));
          await cachedFile.writeAsBytes(bytes, flush: true);
          if (storagePath != null && !storagePath.startsWith('http')) {
            UniversalMediaService().primeLocalCache(
              storagePath,
              cachedFile.path,
            );
          }
        } catch (_) {}
      }
      return bytes;
    } catch (e) {
      logW('StudyNoteMediaHelper PDF download failed: $e');
      return null;
    }
  }
}

/// Pure Read-Only Viewer for Study Note A4 PDFs and linked StudyBook Notes.
/// Always opens in non-editable mode (`READ ONLY`) and strictly follows TimeChart [AppTheme].
class StudyNoteReadOnlyViewerScreen extends StatefulWidget {
  final String documentUrl;
  final NoteModel? initialNote;
  final String? title;
  final DateTime? attachedDate;

  const StudyNoteReadOnlyViewerScreen({
    super.key,
    required this.documentUrl,
    this.initialNote,
    this.title,
    this.attachedDate,
  });

  static Future<void> show(
    BuildContext context, {
    required String documentUrl,
    NoteModel? initialNote,
    String? title,
    DateTime? attachedDate,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => StudyNoteReadOnlyViewerScreen(
          documentUrl: documentUrl,
          initialNote: initialNote,
          title: title,
          attachedDate: attachedDate,
        ),
      ),
    );
  }

  @override
  State<StudyNoteReadOnlyViewerScreen> createState() =>
      _StudyNoteReadOnlyViewerScreenState();
}

class _StudyNoteReadOnlyViewerScreenState
    extends State<StudyNoteReadOnlyViewerScreen> {
  bool _isLoading = true;
  bool _showReaderView = false;
  bool _pdfRenderFailed = false;
  bool? _loadedForDark;
  NoteModel? _note;
  Uint8List? _pdfBytes;

  @override
  void initState() {
    super.initState();
    _note = widget.initialNote;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_loadedForDark != isDark) {
      final isInitial = _loadedForDark == null;
      _loadedForDark = isDark;
      if (isInitial) {
        _loadContent(isDarkTheme: isDark, notifyBeforeLoad: false);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadContent(isDarkTheme: isDark);
        });
      }
    }
  }

  Future<void> _loadContent({
    bool? isDarkTheme,
    bool notifyBeforeLoad = true,
  }) async {
    final targetDark =
        isDarkTheme ??
        (_loadedForDark ??
            (mounted
                ? Theme.of(context).brightness == Brightness.dark
                : false));
    _loadedForDark = targetDark;

    if (notifyBeforeLoad && mounted) {
      setState(() {
        _isLoading = true;
        _pdfRenderFailed = false;
      });
    }

    try {
      NoteModel? note = widget.initialNote ?? _note;
      if (note == null) {
        final noteId = StudyNoteMediaHelper.extractNoteId(widget.documentUrl);
        if (noteId != null) {
          final ownerId = StudyNoteMediaHelper.extractOwnerUserId(
            widget.documentUrl,
          );
          note = await NoteRepository().getNoteById(noteId, userId: ownerId);
        }
      }

      final bytes = await StudyNoteMediaHelper.loadPdfBytes(
        documentUrl: widget.documentUrl,
        note: note,
        isDarkTheme: targetDark,
      );

      if (!mounted) return;
      setState(() {
        _note = note;
        _pdfBytes = bytes;
        _showReaderView = bytes == null && note != null;
        _isLoading = false;
      });
    } catch (e) {
      logW('StudyNoteReadOnlyViewerScreen load failed: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _showReaderView = _note != null;
      });
    }
  }

  String get _resolvedTitle {
    if (_note != null && _note!.title.trim().isNotEmpty) {
      return _note!.title.trim();
    }
    if (widget.title != null && widget.title!.trim().isNotEmpty) {
      return widget.title!.trim();
    }
    return StudyNoteMediaHelper.friendlyFileName(widget.documentUrl);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasPdf =
        _pdfBytes != null && _pdfBytes!.isNotEmpty && !_pdfRenderFailed;
    final hasNote = _note != null;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        backgroundColor:
            theme.appBarTheme.backgroundColor ?? colorScheme.surface,
        foregroundColor:
            theme.appBarTheme.foregroundColor ?? colorScheme.onSurface,
        surfaceTintColor: colorScheme.surfaceTint,
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _resolvedTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: colorScheme.secondary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.visibility_rounded,
                        size: 10,
                        color: colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'READ ONLY',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSecondaryContainer,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.attachedDate != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      DateFormat('MMM d, yyyy').format(widget.attachedDate!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        actions: [
          if (!_isLoading && hasPdf && hasNote)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  setState(() => _showReaderView = !_showReaderView);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _showReaderView
                            ? Icons.picture_as_pdf_rounded
                            : Icons.article_rounded,
                        size: 15,
                        color: colorScheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _showReaderView ? 'PDF View' : 'Reader',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: colorScheme.outlineVariant),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? _buildLoadingState(theme)
            : _buildBody(context, theme, hasPdf: hasPdf, hasNote: hasNote),
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FuturisticLoadingIndicator(),
          const SizedBox(height: 14),
          Text(
            'Loading read-only Study Note...',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme, {
    required bool hasPdf,
    required bool hasNote,
  }) {
    if (hasPdf && !_showReaderView) {
      return PdfPreview(
        build: (_) async => _pdfBytes!,
        useActions: false,
        allowPrinting: false,
        allowSharing: false,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName:
            '${_resolvedTitle.replaceAll(RegExp(r'[^\w\-]+'), '_')}.pdf',
        scrollViewDecoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
        ),
        loadingWidget: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FuturisticLoadingIndicator(),
              const SizedBox(height: 14),
              Text(
                'Rendering A4 sheets...',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        onError: (_, error) {
          logW('PdfPreview fallback triggered for study note: $error');
          if (!_pdfRenderFailed && mounted) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _pdfRenderFailed = true;
                  _showReaderView = true;
                });
              }
            });
          }
          return hasNote
              ? _buildNoteReaderView(context, theme)
              : _buildUnavailableView(context, theme);
        },
      );
    }

    if (hasNote) {
      return _buildNoteReaderView(context, theme);
    }

    return _buildUnavailableView(context, theme);
  }

  Widget _buildNoteReaderView(BuildContext context, ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final note = _note!;
    final cues =
        note.academicMeta['cornell_cues_text']?.toString().trim() ?? '';
    final summary =
        note.academicMeta['cornell_summary']?.toString().trim() ?? '';
    final partition = StudyNoteMediaHelper.partitionUrls(note.mediaUrls);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 3.5,
                  decoration: const BoxDecoration(
                    gradient: AppTheme.heroGradient,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _metaBadge(
                            theme,
                            note.noteType.toUpperCase(),
                            bgColor: colorScheme.primaryContainer,
                            fgColor: colorScheme.onPrimaryContainer,
                            borderColor: colorScheme.primary,
                          ),
                          if (note.chapterTitle.isNotEmpty)
                            _metaBadge(
                              theme,
                              note.chapterTitle,
                              bgColor: colorScheme.secondaryContainer,
                              fgColor: colorScheme.onSecondaryContainer,
                              borderColor: colorScheme.secondary,
                            ),
                          if (note.topicTitle.isNotEmpty)
                            _metaBadge(
                              theme,
                              note.topicTitle,
                              bgColor: colorScheme.tertiaryContainer,
                              fgColor: colorScheme.onTertiaryContainer,
                              borderColor: colorScheme.tertiary,
                            ),
                          ...note.tags.map(
                            (t) => _metaBadge(
                              theme,
                              '#$t',
                              bgColor: colorScheme.surfaceContainerHighest,
                              fgColor: colorScheme.onSurface,
                              borderColor: colorScheme.outlineVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SelectableText(
                        note.title.isNotEmpty
                            ? note.title
                            : 'Untitled Study Note',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Updated ${DateFormat('MMM d, yyyy | h:mm a').format(note.updatedAt)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (cues.isNotEmpty) ...[
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Cornell Cues & Key Questions',
              icon: Icons.help_outline_rounded,
              color: colorScheme.tertiary,
              child: SelectableText(
                cues,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
              ),
            ),
          ],
          if (note.content.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Notes Content',
              icon: Icons.notes_rounded,
              color: colorScheme.primary,
              child: SelectableText(
                note.content,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
              ),
            ),
          ],
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Summary & Takeaways',
              icon: Icons.summarize_rounded,
              color: colorScheme.secondary,
              child: SelectableText(
                summary,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
              ),
            ),
          ],
          if (note.checklist.isNotEmpty) ...[
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title:
                  'Checklist (${note.checklist.where((c) => c.isCompleted).length}/${note.checklist.length})',
              icon: Icons.checklist_rounded,
              color: colorScheme.secondary,
              child: Column(
                children: note.checklist
                    .map(
                      (item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              item.isCompleted
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded,
                              size: 18,
                              color: item.isCompleted
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.text,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  decoration: item.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: item.isCompleted
                                      ? colorScheme.onSurfaceVariant
                                      : colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
          if (partition.otherUrls.isNotEmpty) ...[
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Embedded Note Media',
              icon: Icons.perm_media_rounded,
              color: colorScheme.primary,
              child: EnhancedMediaDisplay(
                mediaFiles: partition.otherUrls
                    .asMap()
                    .entries
                    .map(
                      (e) => EnhancedMediaFile.fromUrl(
                        id: 'note_media_${e.key}',
                        url: e.value,
                      ),
                    )
                    .toList(),
                config: const MediaDisplayConfig(
                  layoutMode: MediaLayoutMode.grid,
                  mediaBucket: MediaBucket.notesMedia,
                  gridColumns: 2,
                  spacing: 8,
                  borderRadius: 12,
                  allowDelete: false,
                  allowFullScreen: true,
                  showDate: false,
                  showFileName: false,
                  showFileSize: false,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUnavailableView(BuildContext context, ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 38,
                  color: colorScheme.onErrorContainer,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _resolvedTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Unable to download this Study Note PDF right now. Please check your internet connection and tap Retry.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loadContent,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaBadge(
    ThemeData theme,
    String label, {
    required Color bgColor,
    required Color fgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fgColor,
        ),
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
