// ============================================================
// FILE: lib/features/studybook/screens/subject_detail_screen.dart
// PURPOSE: Full syllabus explorer with interactive Units, Chapters, Topics & DayTask scheduling
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/study_subject_model.dart';
import '../providers/study_library_provider.dart';
import '../widgets/syllabus_tree_tile.dart';
import '../bottom_sheets/add_syllabus_unit_sheet.dart';
import '../bottom_sheets/create_study_task_sheet.dart';
import '../bottom_sheets/add_edit_subject_sheet.dart';
import 'academic_note_editor_screen.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';

class SubjectDetailScreen extends StatelessWidget {
  final String subjectId;

  const SubjectDetailScreen({super.key, required this.subjectId});

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return const Color(0xFF3B82F6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final libraryProvider = context.watch<StudyLibraryProvider>();

    final subjects = libraryProvider.subjects;
    final subject = subjects.firstWhere(
      (s) => s.id == subjectId,
      orElse: () => StudySubjectModel(
        id: subjectId,
        name: 'Subject',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );

    final accentColor = _parseColor(subject.colorHex);
    final progress = subject.syllabusProgress;
    final percent = (progress * 100).toInt();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        centerTitle: true,
        title: Text(
          subject.name,
          style: textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded, size: 22),
            tooltip: 'Edit Subject',
            style: IconButton.styleFrom(
              backgroundColor: colorScheme.primary.withValues(alpha: 0.1),
              foregroundColor: colorScheme.primary,
            ),
            onPressed: () =>
                AddEditSubjectSheet.show(context, subject: subject),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'subject_detail_add_unit_fab',
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Syllabus Unit'),
        onPressed: () =>
            AddSyllabusUnitSheet.show(context, subjectId: subject.id),
      ),
      body: CustomScrollView(
        slivers: [
          // Header Stats Card
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.2)
                        : Colors.grey.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (subject.code.isNotEmpty)
                              Text(
                                subject.code,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: accentColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            Text(
                              [
                                if (subject.courseName.isNotEmpty)
                                  subject.courseName,
                                if (subject.semester.isNotEmpty)
                                  subject.semester,
                              ].join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isDark ? Colors.white60 : Colors.black54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$percent% Mastered',
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${subject.completedTopicsCount} of ${subject.totalTopicsCount} Topics Completed',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${(subject.totalStudyMinutes / 60).toStringAsFixed(1)}h studied',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Syllabus Tree Units
          if (subject.syllabusTree.isEmpty)
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.playlist_add_rounded,
                      size: 48,
                      color: accentColor.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No Units Added Yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Add your units, chapters, and topics to start tracking syllabus progress.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add Syllabus Unit'),
                      onPressed: () => AddSyllabusUnitSheet.show(
                        context,
                        subjectId: subject.id,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final unit = subject.syllabusTree[index];
                return SyllabusUnitTile(
                  unit: unit,
                  subjectId: subject.id,
                  subjectName: subject.name,
                  onTopicStatusChange: (topicId, newStatus) {
                    libraryProvider.updateTopicStatus(
                      subject.id,
                      topicId,
                      newStatus,
                    );
                  },
                  onConvertTopicToTask: (topic, chapterTitle) {
                    CreateStudyTaskSheet.show(
                      context,
                      topic: topic,
                      chapterTitle: chapterTitle,
                      subjectId: subject.id,
                      subjectName: subject.name,
                    );
                  },
                  onAddCanvasNoteForTopic: (topic, chapterTitle) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AcademicNoteEditorScreen(
                          initialSubjectId: subject.id,
                          initialChapterTitle: chapterTitle,
                          initialTopicTitle: topic.name,
                        ),
                      ),
                    );
                  },
                  onAddStandardNoteForTopic: (topic, chapterTitle) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NoteEditorScreen(
                          initialSubjectId: subject.id,
                          initialChapterTitle: chapterTitle,
                          initialTopicTitle: topic.name,
                        ),
                      ),
                    );
                  },
                );
              }, childCount: subject.syllabusTree.length),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }
}
