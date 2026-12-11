// ============================================================
// FILE: lib/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart
// PURPOSE: Executive A4 Document Card for Study Notes attached as Feedback
// MODULE: Cross-Module Feedback & StudyBook Learning Ecosystem
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/study_note_read_only_viewer.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';
import 'package:time_chart/features/study_notes/studybook/screens/academic_note_editor_screen.dart';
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
  static bool isStudyNotePdf(String url) =>
      StudyNoteMediaHelper.isStudyNotePdf(url);

  static String? extractNoteId(String url) =>
      StudyNoteMediaHelper.extractNoteId(url);

  static String? extractOwnerUserId(String url) =>
      StudyNoteMediaHelper.extractOwnerUserId(url);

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

  @override
  void didUpdateWidget(covariant FeedbackNoteDocumentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentUrl != widget.documentUrl) {
      setState(() {
        _note = null;
        _isLoading = true;
      });
      _fetchNoteDetails();
    }
  }

  Future<void> _fetchNoteDetails() async {
    final noteId = FeedbackNoteDocumentCard.extractNoteId(widget.documentUrl);
    if (noteId == null || noteId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final ownerUserId = FeedbackNoteDocumentCard.extractOwnerUserId(
        widget.documentUrl,
      );
      final match = await NoteRepository().getNoteById(
        noteId,
        userId: ownerUserId,
      );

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
    if (_isOpeningPdf) return;
    setState(() => _isOpeningPdf = true);

    try {
      await StudyNoteReadOnlyViewerScreen.show(
        context,
        documentUrl: widget.documentUrl,
        initialNote: _note,
        title: _note?.title,
      );
    } catch (e) {
      logE('Error opening study note viewer: $e');
    } finally {
      if (mounted) setState(() => _isOpeningPdf = false);
    }
  }

  void _navigateToStudyBook() {
    if (widget.isReadOnly) {
      _openPdf();
      return;
    }
    if (_note == null) {
      _openPdf();
      return;
    }

    HapticFeedback.selectionClick();
    if (_note!.noteType == 'canvas') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              AcademicNoteEditorScreen(note: _note, isReadOnly: true),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => NoteEditorScreen(
            note: _note,
            initialViewMode: true,
            isReadOnly: true,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final primaryIndigo = colorScheme.primary;
    final skyCyan = colorScheme.secondary;

    if (_isLoading) {
      return Container(
        height: 72,
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Center(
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
          colors: [colorScheme.surface, colorScheme.surfaceContainerHighest],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openPdf,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Bar: Badge & Remove (if editable)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [primaryIndigo, skyCyan],
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.picture_as_pdf_rounded,
                                  size: 12,
                                  color: colorScheme.onPrimary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'A4 STUDY NOTE',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                    color: colorScheme.onPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: colorScheme.secondary.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                            ),
                            child: Text(
                              widget.isReadOnly ? 'READ ONLY' : 'PREVIEW',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!widget.isReadOnly && widget.onRemove != null) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: widget.onRemove,
                        tooltip: 'Remove Note Attachment',
                      ),
                    ],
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
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: primaryIndigo.withValues(alpha: 0.35),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.shadow.withValues(alpha: 0.1),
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
                            color: primaryIndigo,
                          ),
                          const SizedBox(height: 2),
                          Container(
                            width: 24,
                            height: 2,
                            color: primaryIndigo.withValues(alpha: 0.3),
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
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: primaryIndigo,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          const SizedBox(height: 3),
                          Text(
                            'File: ${StudyNoteMediaHelper.cleanMediaPath(widget.documentUrl).split(RegExp(r'[/\\]')).last}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Action Buttons Row (Strict Read-Only in view screens)
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isOpeningPdf ? null : _openPdf,
                        icon: _isOpeningPdf
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.visibility_rounded, size: 15),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _isOpeningPdf
                                ? 'Opening...'
                                : 'View Note (Read-Only)',
                            maxLines: 1,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryIndigo,
                          foregroundColor: colorScheme.onPrimary,
                          elevation: 0,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          minimumSize: const Size(0, 38),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (!widget.isReadOnly && _note != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _navigateToStudyBook,
                          icon: const Icon(Icons.article_outlined, size: 16),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Read Sheet', maxLines: 1),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryIndigo,
                            side: BorderSide(
                              color: primaryIndigo.withValues(alpha: 0.45),
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            textStyle: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
