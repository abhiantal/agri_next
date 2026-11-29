// ============================================================
// FILE: lib/features/study_notes/studybook/bottom_sheets/topic_notes_sheet.dart
// PURPOSE: Modal bottom sheet to View, Edit, Export as PDF, and Attach Notes for Syllabus Topics
//          Follows TimeChart StandardBottomSheetHeader & DraggableScrollableSheet layout
// MODULE: StudyBook Academic Learning System & Notebook Shared Engine
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';
import 'package:time_chart/features/study_notes/studybook/screens/academic_note_editor_screen.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

class TopicNotesSheet extends StatelessWidget {
  final SyllabusTopic topic;
  final String chapterTitle;
  final String? subjectId;
  final String? subjectName;

  const TopicNotesSheet({
    super.key,
    required this.topic,
    required this.chapterTitle,
    this.subjectId,
    this.subjectName,
  });

  static Future<void> show(
    BuildContext context, {
    required SyllabusTopic topic,
    required String chapterTitle,
    String? subjectId,
    String? subjectName,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => TopicNotesSheet(
        topic: topic,
        chapterTitle: chapterTitle,
        subjectId: subjectId,
        subjectName: subjectName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // Filter real notes from NoteProvider matching this topic
    final allNotes = context.watch<NoteProvider>().notes;
    final topicNotes = allNotes.where((n) {
      final matchesTopic =
          n.topicTitle.trim().toLowerCase() == topic.name.trim().toLowerCase();
      final matchesChapter =
          chapterTitle.isEmpty ||
          n.chapterTitle.trim().toLowerCase() ==
              chapterTitle.trim().toLowerCase();
      final matchesSubject =
          subjectId == null || n.subjectId == null || n.subjectId == subjectId;

      return matchesTopic && (matchesChapter || matchesSubject);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // 1. Standard Header matching all app bottom sheets
                  StandardBottomSheetHeader(
                    title: topic.name,
                    subtitle:
                        '${subjectName != null ? '$subjectName • ' : ''}$chapterTitle',
                    icon: Icons.menu_book_rounded,
                    iconColor: const Color(0xFF3B82F6),
                    showDragHandle: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),

                  // 2. Action Toolbar: Create Note / Attach PDF
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildHeaderButton(
                            context,
                            icon: Icons.draw_rounded,
                            label: 'Canvas Note',
                            color: const Color(0xFF8B5CF6),
                            onTap: () {
                              final navigator = Navigator.of(context);
                              navigator.pop();
                              navigator.push(
                                MaterialPageRoute(
                                  builder: (_) => AcademicNoteEditorScreen(
                                    initialSubjectId: subjectId,
                                    initialChapterTitle: chapterTitle,
                                    initialTopicTitle: topic.name,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildHeaderButton(
                            context,
                            icon: Icons.note_alt_rounded,
                            label: 'Standard Note',
                            color: const Color(0xFF3B82F6),
                            onTap: () {
                              final navigator = Navigator.of(context);
                              navigator.pop();
                              navigator.push(
                                MaterialPageRoute(
                                  builder: (_) => NoteEditorScreen(
                                    initialSubjectId: subjectId,
                                    initialChapterTitle: chapterTitle,
                                    initialTopicTitle: topic.name,
                                    isStudyBook: true,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildHeaderButton(
                            context,
                            icon: Icons.picture_as_pdf_rounded,
                            label: 'Attach PDF',
                            color: const Color(0xFFF59E0B),
                            onTap: () => _importPdfDocument(context),
                          ),
                        ],
                      ),
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outline.withValues(alpha: 0.15),
                  ),

                  // 3. Real Notes List or Empty State
                  Expanded(
                    child: topicNotes.isEmpty
                        ? _buildEmptyState(context, colorScheme)
                        : ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            itemCount: topicNotes.length,
                            itemBuilder: (ctx, i) {
                              final n = topicNotes[i];
                              return _buildNoteCard(
                                context,
                                n,
                                colorScheme,
                                isDark,
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme colorScheme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.note_add_rounded,
              size: 48,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 12),
            Text(
              'No Notes for this Topic',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Create a Canvas Note, Standard Note, or Attach a PDF above to add notes for this topic.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoteCard(
    BuildContext context,
    NoteModel note,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final isCanvasNote =
        note.noteType == 'canvas' ||
        note.academicMeta['canvas_strokes'] != null;
    final hasPdfAttached =
        note.documentUrl != null && note.documentUrl!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.12)),
      ),
      child: InkWell(
        onTap: () => _viewNote(context, note),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Note Type Badge & Date
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isCanvasNote
                            ? colorScheme.primary.withValues(alpha: 0.14)
                            : (hasPdfAttached
                                  ? const Color(
                                      0xFFF59E0B,
                                    ).withValues(alpha: 0.14)
                                  : colorScheme.secondary.withValues(
                                      alpha: 0.14,
                                    )),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isCanvasNote
                                ? Icons.draw_rounded
                                : (hasPdfAttached
                                      ? Icons.picture_as_pdf_rounded
                                      : Icons.note_alt_rounded),
                            size: 13,
                            color: isCanvasNote
                                ? colorScheme.primary
                                : (hasPdfAttached
                                      ? const Color(0xFFD97706)
                                      : colorScheme.secondary),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              isCanvasNote
                                  ? 'Canvas Note'
                                  : (hasPdfAttached
                                        ? 'PDF Document'
                                        : 'Standard Note'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isCanvasNote
                                    ? colorScheme.primary
                                    : (hasPdfAttached
                                          ? const Color(0xFFD97706)
                                          : colorScheme.secondary),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    DateFormat.MMMd().format(note.updatedAt),
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Title
              Text(
                note.title.isNotEmpty ? note.title : 'Untitled Note',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),

              // Content Preview (Only if real content exists)
              if (note.content.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  note.content.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],

              // Attached PDF File Name (If attached)
              if (hasPdfAttached) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_rounded,
                        size: 16,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          note.documentUrl!.split(Platform.pathSeparator).last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 12),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.12),
              ),
              const SizedBox(height: 8),

              // Action Buttons: VIEW, EDIT, DOWNLOAD PDF, PRINT/SHARE PDF, DELETE
              Row(
                children: [
                  // 1. VIEW NOTE ICON (Primary user action)
                  IconButton(
                    icon: const Icon(Icons.visibility_rounded, size: 20),
                    tooltip: 'View Note',
                    color: colorScheme.primary,
                    onPressed: () => _viewNote(context, note),
                  ),

                  // 2. EDIT NOTE ICON
                  IconButton(
                    icon: const Icon(Icons.edit_rounded, size: 20),
                    tooltip: 'Edit Note',
                    color: colorScheme.secondary,
                    onPressed: () => _editNote(context, note),
                  ),

                  const Spacer(),

                  // 3. DOWNLOAD PDF ICON
                  IconButton(
                    icon: const Icon(Icons.download_rounded, size: 20),
                    tooltip: 'Download PDF',
                    color: const Color(0xFF10B981),
                    onPressed: () => StudyNotePdfService.downloadPdfToDevice(
                      context,
                      note,
                      subjectName: subjectName,
                    ),
                  ),

                  // 4. PREVIEW & PRINT PDF ICON
                  IconButton(
                    icon: const Icon(Icons.print_rounded, size: 20),
                    tooltip: 'Preview / Print PDF',
                    color: const Color(0xFFF59E0B),
                    onPressed: () => StudyNotePdfService.previewOrPrintPdf(
                      context,
                      note,
                      subjectName: subjectName,
                    ),
                  ),

                  // 5. DELETE NOTE ICON
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: colorScheme.error,
                    ),
                    tooltip: 'Delete Note',
                    onPressed: () => _confirmDelete(context, note),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _viewNote(BuildContext context, NoteModel note) {
    HapticFeedback.selectionClick();
    final isCanvasNote =
        note.noteType == 'canvas' ||
        note.academicMeta['canvas_strokes'] != null;
    final hasPdfAttached =
        note.documentUrl != null && note.documentUrl!.isNotEmpty;

    if (hasPdfAttached) {
      StudyNotePdfService.previewOrPrintPdf(
        context,
        note,
        subjectName: subjectName,
      );
    } else if (isCanvasNote) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AcademicNoteEditorScreen(
            note: note,
            initialSubjectId: subjectId,
            initialChapterTitle: chapterTitle,
            initialTopicTitle: topic.name,
            isReadOnly: true,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NoteEditorScreen(
            note: note,
            initialViewMode: true,
            isReadOnly: true,
            initialSubjectId: subjectId,
            initialChapterTitle: chapterTitle,
            initialTopicTitle: topic.name,
            isStudyBook: true,
          ),
        ),
      );
    }
  }

  void _editNote(BuildContext context, NoteModel note) {
    HapticFeedback.selectionClick();
    final isCanvasNote =
        note.noteType == 'canvas' ||
        note.academicMeta['canvas_strokes'] != null;

    if (isCanvasNote) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AcademicNoteEditorScreen(
            note: note,
            initialSubjectId: subjectId,
            initialChapterTitle: chapterTitle,
            initialTopicTitle: topic.name,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NoteEditorScreen(
            note: note,
            initialViewMode: false,
            initialSubjectId: subjectId,
            initialChapterTitle: chapterTitle,
            initialTopicTitle: topic.name,
            isStudyBook: true,
          ),
        ),
      );
    }
  }

  Future<void> _importPdfDocument(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (file != null && file.path != null) {
        final originalPath = file.path!;
        final originalFile = File(originalPath);
        final fileName = file.name;

        // Persist to App Documents directory
        final appDir = await getApplicationDocumentsDirectory();
        final studyDocsDir = Directory('${appDir.path}/study_documents');
        if (!studyDocsDir.existsSync()) {
          studyDocsDir.createSync(recursive: true);
        }

        final targetPath =
            '${studyDocsDir.path}/${const Uuid().v4()}_$fileName';
        await originalFile.copy(targetPath);

        // Create NoteModel with attached PDF and clean user data
        final note = NoteModel(
          id: const Uuid().v4(),
          title: fileName.replaceAll(
            RegExp(r'\.pdf$', caseSensitive: false),
            '',
          ),
          content: '',
          subjectId: subjectId,
          chapterTitle: chapterTitle,
          topicTitle: topic.name,
          noteType: 'academic',
          documentUrl: targetPath,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        final repo = NoteRepository();
        await repo.createNote(note);

        if (context.mounted) {
          AppSnackbar.success('PDF attached successfully');
        }
      }
    } catch (e) {
      if (context.mounted) {
        AppSnackbar.error('Failed to import PDF. Please try again.');
      }
    }
  }

  void _confirmDelete(BuildContext context, NoteModel note) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note?'),
        content: Text('Are you sure you want to delete "${note.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await NoteRepository().deleteNote(note.id);
              if (context.mounted) {
                AppSnackbar.success('Note deleted');
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
