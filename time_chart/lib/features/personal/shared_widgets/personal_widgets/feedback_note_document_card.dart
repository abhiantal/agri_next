// ============================================================
// FILE: lib/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart
// PURPOSE: Executive A4 Document Card for Study Notes attached as Feedback
// MODULE: Cross-Module Feedback & StudyBook Learning Ecosystem
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/studybook/screens/academic_note_editor_screen.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';

class FeedbackNoteDocumentCard extends StatefulWidget {
  final String documentUrl;
  final VoidCallback? onRemove;
  final bool isReadOnly;

  const FeedbackNoteDocumentCard({
    super.key,
    required this.documentUrl,
    this.onRemove,
    this.isReadOnly = true,
  });

  /// Check if a given media URL is a study note A4 PDF
  static bool isStudyNotePdf(String url) {
    final lower = url.toLowerCase();
    return lower.contains('notes-media') ||
        (lower.endsWith('.pdf') &&
            (lower.contains('note') || lower.contains('canvas')));
  }

  /// Extract Note ID from a canonical storage path
  /// Format: {userId}/{noteId}/notes-media/{noteId}.pdf
  static String? extractNoteId(String url) {
    try {
      final uriParts = url.split('/');
      final notesMediaIdx = uriParts.indexOf('notes-media');
      if (notesMediaIdx > 0) {
        return uriParts[notesMediaIdx - 1];
      }
      final fileName = uriParts.last;
      if (fileName.endsWith('.pdf')) {
        return fileName.replaceAll('.pdf', '');
      }
    } catch (_) {}
    return null;
  }

  @override
  State<FeedbackNoteDocumentCard> createState() =>
      _FeedbackNoteDocumentCardState();
}

class _FeedbackNoteDocumentCardState extends State<FeedbackNoteDocumentCard> {
  NoteModel? _note;
  bool _isLoading = true;
  bool _isOpeningPdf = false;

  @override
  void initState() {
    super.initState();
    _fetchNoteDetails();
  }

  Future<void> _fetchNoteDetails() async {
    final noteId = FeedbackNoteDocumentCard.extractNoteId(widget.documentUrl);
    if (noteId == null || noteId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final repo = NoteRepository();
      final notes = await repo.getNotes(repo.currentUserId);
      final match = notes.where((n) => n.id == noteId).firstOrNull;

      if (mounted) {
        setState(() {
          _note = match;
          _isLoading = false;
        });
      }
    } catch (e) {
      logW('Failed to fetch note details for feedback card: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openPdf() async {
    HapticFeedback.lightImpact();
    setState(() => _isOpeningPdf = true);

    try {
      // 1. Check local cache first
      final resolved = await UniversalMediaService().resolveUrl(
        widget.documentUrl,
        MediaBucket.notesMedia,
      );

      Uint8List? pdfBytes;
      if (resolved != null && File(resolved).existsSync()) {
        pdfBytes = await File(resolved).readAsBytes();
      } else if (_note != null) {
        pdfBytes = await StudyNotePdfService.generateNotePdf(note: _note!);
      }

      if (pdfBytes != null && pdfBytes.isNotEmpty) {
        final title = _note?.title ?? 'Study_Note';
        final safeName = '${title.replaceAll(RegExp(r'[^\w\s-]'), '_')}.pdf';
        await Printing.sharePdf(bytes: pdfBytes, filename: safeName);
      } else {
        snackbarService.showWarning(
          'PDF unavailable',
          description: 'Could not load the note PDF file.',
        );
      }
    } catch (e) {
      logE('Error viewing note PDF: $e');
      snackbarService.showError(
        'Failed to open PDF',
        description: 'Could not open the document viewer. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isOpeningPdf = false);
    }
  }

  void _navigateToStudyBook() {
    if (_note == null) {
      snackbarService.showInfo('Opening note details...');
      return;
    }

    HapticFeedback.selectionClick();
    if (_note!.noteType == 'canvas') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AcademicNoteEditorScreen(note: _note),
        ),
      );
    } else {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => NoteEditorScreen(note: _note)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const primaryIndigo = Color(0xFF6366F1);
    const skyCyan = Color(0xFF0284C7);

    if (_isLoading) {
      return Container(
        height: 72,
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1E293B).withValues(alpha: 0.6)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: primaryIndigo.withValues(alpha: 0.15)),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: primaryIndigo,
            ),
          ),
        ),
      );
    }

    final title = _note?.title.isNotEmpty == true
        ? _note!.title
        : 'Academic Study Note (A4)';

    final subtitle = [
      if (_note?.chapterTitle.isNotEmpty == true) _note!.chapterTitle,
      if (_note?.topicTitle.isNotEmpty == true) _note!.topicTitle,
      if (_note?.noteType.isNotEmpty == true) _note!.noteType.toUpperCase(),
    ].join(' • ');

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF1E1B4B).withValues(alpha: 0.65),
                  const Color(0xFF0F172A),
                ]
              : [const Color(0xFFEEF2FF), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: primaryIndigo.withValues(alpha: isDark ? 0.35 : 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryIndigo.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Bar: Badge & Remove (if editable)
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [primaryIndigo, skyCyan],
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'A4 STUDY NOTE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Text(
                      'ZERO-DUPLICATE',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!widget.isReadOnly && widget.onRemove != null)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: widget.onRemove,
                      tooltip: 'Remove Note Attachment',
                    ),
                ],
              ),
              const SizedBox(height: 10),
              // Main Content Info
              Row(
                children: [
                  // A4 Document Sheet Visual
                  Container(
                    width: 42,
                    height: 52,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: primaryIndigo.withValues(alpha: 0.3),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 4,
                          offset: const Offset(1, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.article_rounded,
                          size: 22,
                          color: primaryIndigo.withValues(alpha: 0.85),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          width: 24,
                          height: 2,
                          color: primaryIndigo.withValues(alpha: 0.25),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: primaryIndigo.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        const SizedBox(height: 3),
                        Text(
                          'Canonical Path: ${widget.documentUrl.split('/').last}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Action Buttons Row
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isOpeningPdf ? null : _openPdf,
                      icon: _isOpeningPdf
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.visibility_rounded, size: 15),
                      label: Text(_isOpeningPdf ? 'Opening...' : 'View A4 PDF'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryIndigo,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _navigateToStudyBook,
                      icon: const Icon(Icons.edit_note_rounded, size: 16),
                      label: const Text('Open in StudyBook'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryIndigo,
                        side: BorderSide(
                          color: primaryIndigo.withValues(alpha: 0.4),
                        ),
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
