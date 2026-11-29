// ============================================================
// FILE: lib/features/study_notes/studybook/bottom_sheets/study_ai_context_bottom_sheet.dart
// PURPOSE: Unified, Theme-Reactive Modal Bottom Sheet to Attach Syllabus Topic or Study Note to AI
// MODULE: StudyBook Academic AI Assistant & Exam Practice Engine
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Selection result returned by [StudyAiContextBottomSheet]
class StudyAiContextResult {
  final SyllabusTopic? topic;
  final StudySubjectModel? subject;
  final SyllabusChapter? chapter;
  final SyllabusUnit? unit;
  final NoteModel? note;
  final bool isCleared;

  const StudyAiContextResult({
    this.topic,
    this.subject,
    this.chapter,
    this.unit,
    this.note,
    this.isCleared = false,
  });

  bool get hasSelection => topic != null || note != null;
}

class StudyAiContextBottomSheet extends StatefulWidget {
  final int? initialTab; // 0 = Syllabus Topics, 1 = Study Notes
  final SyllabusTopic? activeTopic;
  final NoteModel? activeNote;

  const StudyAiContextBottomSheet({
    super.key,
    this.initialTab,
    this.activeTopic,
    this.activeNote,
  });

  /// Opens the unified context bottom sheet
  static Future<StudyAiContextResult?> show(
    BuildContext context, {
    int? initialTab,
    SyllabusTopic? activeTopic,
    NoteModel? activeNote,
  }) {
    return showModalBottomSheet<StudyAiContextResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => StudyAiContextBottomSheet(
        initialTab: initialTab,
        activeTopic: activeTopic,
        activeNote: activeNote,
      ),
    );
  }

  @override
  State<StudyAiContextBottomSheet> createState() =>
      _StudyAiContextBottomSheetState();
}

class _StudyAiContextBottomSheetState extends State<StudyAiContextBottomSheet> {
  late int _selectedTab;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    final libraryProvider = context.read<StudyLibraryProvider>();
    final noteProvider = context.read<NoteProvider>();

    final hasTopics = libraryProvider.subjects.any(
      (s) => s.totalTopicsCount > 0,
    );
    final hasNotes = noteProvider.notes.isNotEmpty;

    // Smart default tab selection:
    if (widget.initialTab != null) {
      _selectedTab = widget.initialTab!;
    } else if (widget.activeNote != null) {
      _selectedTab = 1;
    } else if (widget.activeTopic != null) {
      _selectedTab = 0;
    } else if (!hasTopics && hasNotes) {
      // If no syllabus topics are configured yet, seamlessly land on existing Study Notes
      _selectedTab = 1;
    } else {
      _selectedTab = 0;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final libraryProvider = context.watch<StudyLibraryProvider>();
    final noteProvider = context.watch<NoteProvider>();

    final subjects = libraryProvider.subjects;
    final notes = noteProvider.notes;

    // 1. Flatten and filter syllabus topics
    final List<Map<String, dynamic>> allTopics = [];
    for (final s in subjects) {
      for (final u in s.syllabusTree) {
        for (final c in u.chapters) {
          for (final t in c.topics) {
            if (_searchQuery.isEmpty ||
                t.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                s.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                c.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                u.unitTitle.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                )) {
              allTopics.add({
                'topic': t,
                'subject': s,
                'unit': u,
                'chapter': c,
              });
            }
          }
        }
      }
    }

    // 2. Filter study notes
    final filteredNotes = notes.where((n) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return n.title.toLowerCase().contains(q) ||
          n.content.toLowerCase().contains(q) ||
          n.chapterTitle.toLowerCase().contains(q) ||
          n.topicTitle.toLowerCase().contains(q) ||
          n.tags.any((tag) => tag.toLowerCase().contains(q));
    }).toList();

    final hasActiveContext =
        widget.activeTopic != null || widget.activeNote != null;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.50,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // App Standard Bottom Sheet Header
                  StandardBottomSheetHeader(
                    title: 'Link Syllabus Topic or Study Note',
                    subtitle:
                        'Attach curriculum context or reference note to AI',
                    icon: Icons.link_rounded,
                    iconColor: colorScheme.primary,
                    showDragHandle: true,
                    showCloseButton: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),

                  // Active Linked Context Banner (if already linked)
                  if (hasActiveContext)
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.link_rounded,
                            color: Colors.redAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Linked: ${widget.activeTopic?.name ?? widget.activeNote?.title ?? 'Active Context'}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(
                              Icons.link_off_rounded,
                              size: 14,
                              color: Colors.redAccent,
                            ),
                            label: const Text(
                              'Clear',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.redAccent,
                              ),
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              Navigator.pop(
                                context,
                                const StudyAiContextResult(isCleared: true),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                  // Tab Switcher (Syllabus Topics vs Study Notes)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildCategoryPill(
                            label: 'Syllabus Topics',
                            count: allTopics.length,
                            icon: Icons.hub_rounded,
                            isSelected: _selectedTab == 0,
                            colorScheme: colorScheme,
                            isDark: isDark,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedTab = 0);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildCategoryPill(
                            label: 'Study Notes',
                            count: filteredNotes.length,
                            icon: Icons.auto_stories_rounded,
                            isSelected: _selectedTab == 1,
                            colorScheme: colorScheme,
                            isDark: isDark,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedTab = 1);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Search Filter Input
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: CustomTextField(
                      controller: _searchController,
                      hint: _selectedTab == 0
                          ? 'Search syllabus topics or subjects...'
                          : 'Search notes by title, topic or tags...',
                      prefixIcon: Icons.search_rounded,
                      onChanged: (val) {
                        setState(() => _searchQuery = val.trim());
                      },
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),

                  // Scrollable Content
                  Expanded(
                    child: _selectedTab == 0
                        ? _buildSyllabusTopicsList(
                            scrollController: scrollController,
                            topics: allTopics,
                            colorScheme: colorScheme,
                            isDark: isDark,
                          )
                        : _buildStudyNotesList(
                            scrollController: scrollController,
                            notes: filteredNotes,
                            colorScheme: colorScheme,
                            isDark: isDark,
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

  Widget _buildCategoryPill({
    required String label,
    required int count,
    required IconData icon,
    required bool isSelected,
    required ColorScheme colorScheme,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest.withValues(
                  alpha: isDark ? 0.45 : 0.7,
                ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: colorScheme.primary.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? Colors.white : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '$label ($count)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isSelected
                      ? Colors.white
                      : colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyllabusTopicsList({
    required ScrollController scrollController,
    required List<Map<String, dynamic>> topics,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    if (topics.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.menu_book_rounded,
                size: 44,
                color: colorScheme.primary.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 12),
              Text(
                'No Syllabus Topics Found',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Add subjects and syllabus units in the StudyBook Library tab to link them here.',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: topics.length,
      itemBuilder: (context, index) {
        final item = topics[index];
        final SyllabusTopic topic = item['topic'] as SyllabusTopic;
        final StudySubjectModel subject = item['subject'] as StudySubjectModel;
        final SyllabusChapter chapter = item['chapter'] as SyllabusChapter;
        final SyllabusUnit unit = item['unit'] as SyllabusUnit;

        final isSelected = widget.activeTopic?.topicId == topic.topicId;

        Color subjectColor = colorScheme.primary;
        try {
          final clean = subject.colorHex.replaceAll('#', '');
          subjectColor = Color(int.parse('FF$clean', radix: 16));
        } catch (_) {}

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: isDark
                ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.35)
                : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.3),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: subjectColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.hub_rounded, size: 18, color: subjectColor),
            ),
            title: Text(
              topic.name,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                fontSize: 13.5,
                color: isSelected ? colorScheme.primary : colorScheme.onSurface,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${subject.name} • ${unit.unitTitle} • ${chapter.title}',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            trailing: isSelected
                ? Icon(
                    Icons.check_circle_rounded,
                    color: colorScheme.primary,
                    size: 22,
                  )
                : Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.pop(
                context,
                StudyAiContextResult(
                  topic: topic,
                  subject: subject,
                  chapter: chapter,
                  unit: unit,
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildStudyNotesList({
    required ScrollController scrollController,
    required List<NoteModel> notes,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    if (notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_stories_rounded,
                size: 44,
                color: colorScheme.primary.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 12),
              Text(
                'No Study Notes Found',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Create text notes or canvas drawings in StudyBook / Notebook to link them here.',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        final isSelected = widget.activeNote?.id == note.id;
        final isCanvas = note.noteType == 'canvas';

        final iconColor = isCanvas
            ? const Color(0xFF8B5CF6)
            : colorScheme.primary;

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: isDark
                ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.35)
                : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.3),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isCanvas ? Icons.brush_rounded : Icons.notes_rounded,
                size: 18,
                color: iconColor,
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    note.title.isNotEmpty ? note.title : 'Untitled Note',
                    style: TextStyle(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w600,
                      fontSize: 13.5,
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isCanvas)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Canvas',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF8B5CF6),
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                note.chapterTitle.isNotEmpty
                    ? 'Topic: ${note.chapterTitle}'
                    : (note.content.isNotEmpty
                          ? note.content.replaceAll('\n', ' ')
                          : (isCanvas
                                ? 'Digital Canvas Drawing'
                                : 'No content text')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ),
            trailing: isSelected
                ? Icon(
                    Icons.check_circle_rounded,
                    color: colorScheme.primary,
                    size: 22,
                  )
                : Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.pop(context, StudyAiContextResult(note: note));
            },
          ),
        );
      },
    );
  }
}
