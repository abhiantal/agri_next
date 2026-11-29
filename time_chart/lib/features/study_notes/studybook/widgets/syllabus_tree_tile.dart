// ============================================================
// FILE: lib/features/studybook/widgets/syllabus_tree_tile.dart
// PURPOSE: Interactive Syllabus Tree accordion with Topic Status toggler & DayTask convert button
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import '../models/study_subject_model.dart';
import '../bottom_sheets/topic_notes_sheet.dart';
import '../bottom_sheets/add_syllabus_unit_sheet.dart';
import '../bottom_sheets/create_study_task_sheet.dart';

class SyllabusUnitTile extends StatefulWidget {
  final SyllabusUnit unit;
  final String? subjectId;
  final String? subjectName;
  final Function(String topicId, TopicStatus newStatus) onTopicStatusChange;
  final Function(SyllabusTopic topic, String chapterTitle) onConvertTopicToTask;
  final Function(SyllabusTopic topic, String chapterTitle)? onAddNoteForTopic;
  final Function(SyllabusTopic topic, String chapterTitle)?
  onAddCanvasNoteForTopic;
  final Function(SyllabusTopic topic, String chapterTitle)?
  onAddStandardNoteForTopic;
  final Function(SyllabusTopic topic, String chapterTitle)? onViewNotesForTopic;
  final Function(SyllabusUnit unit)? onEditUnit;
  final Function(SyllabusTopic topic, String chapterTitle)? onEditTopic;

  const SyllabusUnitTile({
    super.key,
    required this.unit,
    this.subjectId,
    this.subjectName,
    required this.onTopicStatusChange,
    required this.onConvertTopicToTask,
    this.onAddNoteForTopic,
    this.onAddCanvasNoteForTopic,
    this.onAddStandardNoteForTopic,
    this.onViewNotesForTopic,
    this.onEditUnit,
    this.onEditTopic,
  });

  @override
  State<SyllabusUnitTile> createState() => _SyllabusUnitTileState();
}

class _SyllabusUnitTileState extends State<SyllabusUnitTile> {
  bool _isExpanded = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final unit = widget.unit;
    final percent = (unit.progress * 100).toInt();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Material(
        color: isDark
            ? theme.colorScheme.surfaceContainer
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: _isExpanded,
            onExpansionChanged: (val) => setState(() => _isExpanded = val),
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.folder_open_rounded,
                color: theme.colorScheme.primary,
                size: 20,
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    unit.unitTitle,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  tooltip: 'Edit Unit',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  color: theme.colorScheme.primary,
                  onPressed: () {
                    if (widget.onEditUnit != null) {
                      widget.onEditUnit!(unit);
                    } else if (widget.subjectId != null) {
                      AddSyllabusUnitSheet.show(
                        context,
                        subjectId: widget.subjectId!,
                        existingUnit: unit,
                      );
                    }
                  },
                ),
              ],
            ),
            subtitle: Text(
              '${unit.completedTopicsCount}/${unit.totalTopicsCount} Topics • $percent% Complete',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
            children: unit.chapters
                .map((chapter) => _buildChapterTile(context, chapter))
                .toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildChapterTile(BuildContext context, SyllabusChapter chapter) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  chapter.title,
                  style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${chapter.weightageMarks} Marks',
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...chapter.topics.map(
            (t) => _buildTopicRow(context, t, chapter.title),
          ),
        ],
      ),
    );
  }

  Widget _buildTopicRow(
    BuildContext context,
    SyllabusTopic topic,
    String chapterTitle,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHigh
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ROW 1: TOPIC TITLE & STATUS PILL
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  topic.name,
                  style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _showStatusPicker(context, topic),
                borderRadius: BorderRadius.circular(8),
                child: _buildStatusPill(topic.status),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // ROW 2: CONFIDENCE STARS / REVISION DATE + ACTION ICONS
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Confidence Stars (1..5)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(
                        5,
                        (idx) => Icon(
                          idx < topic.confidenceLevel
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: idx < topic.confidenceLevel
                              ? Colors.amber
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.2,
                                ),
                          size: 15,
                        ),
                      ),
                    ),
                    if (topic.lastRevisedAt != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.06,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          DateFormat.MMMd().format(topic.lastRevisedAt!),
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                // Action Buttons in Row 2
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // 0. "Edit Topic" Action
                    _buildActionChipButton(
                      icon: Icons.edit_outlined,
                      color: theme.colorScheme.primary,
                      tooltip: 'Edit Topic',
                      onTap: () {
                        if (widget.onEditTopic != null) {
                          widget.onEditTopic!(topic, chapterTitle);
                        } else if (widget.subjectId != null) {
                          CreateStudyTaskSheet.show(
                            context,
                            topic: topic,
                            chapterTitle: chapterTitle,
                            subjectId: widget.subjectId!,
                            subjectName: widget.subjectName ?? 'Subject',
                          );
                        }
                      },
                    ),

                    // 1. "View Topic Notes" Action (shows note count badge & opens sheet)
                    _buildViewNotesButton(context, topic, chapterTitle),

                    // 1. "Academic Canvas Note" Action (Notability Style)
                    if (widget.onAddCanvasNoteForTopic != null)
                      _buildActionChipButton(
                        icon: Icons.draw_rounded,
                        color: theme.colorScheme.primary,
                        tooltip: 'Canvas Note (Notability)',
                        onTap: () => widget.onAddCanvasNoteForTopic!(
                          topic,
                          chapterTitle,
                        ),
                      ),

                    // 2. "Standard Note" Action
                    if (widget.onAddStandardNoteForTopic != null)
                      _buildActionChipButton(
                        icon: Icons.note_alt_rounded,
                        color: theme.colorScheme.secondary,
                        tooltip: 'Standard Note',
                        onTap: () => widget.onAddStandardNoteForTopic!(
                          topic,
                          chapterTitle,
                        ),
                      )
                    else if (widget.onAddNoteForTopic != null)
                      _buildActionChipButton(
                        icon: Icons.edit_note_rounded,
                        color: theme.colorScheme.primary,
                        tooltip: 'Topic Notes',
                        onTap: () =>
                            widget.onAddNoteForTopic!(topic, chapterTitle),
                      ),

                    // 3. "Convert to Day Task" Action
                    _buildActionChipButton(
                      icon: Icons.add_task_rounded,
                      color: theme.colorScheme.primary,
                      tooltip: 'Add to Day Tasks',
                      onTap: () =>
                          widget.onConvertTopicToTask(topic, chapterTitle),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewNotesButton(
    BuildContext context,
    SyllabusTopic topic,
    String chapterTitle,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final allNotes = context.watch<NoteProvider>().notes;
    final count = allNotes.where((n) {
      final matchesTopic =
          n.topicTitle.trim().toLowerCase() == topic.name.trim().toLowerCase();
      final matchesChapter =
          chapterTitle.isEmpty ||
          n.chapterTitle.trim().toLowerCase() ==
              chapterTitle.trim().toLowerCase();
      final matchesSubject =
          widget.subjectId == null ||
          n.subjectId == null ||
          n.subjectId == widget.subjectId;
      return matchesTopic && (matchesChapter || matchesSubject);
    }).length;

    final hasNotes = count > 0;
    final activeColor = hasNotes
        ? colorScheme.tertiary
        : colorScheme.onSurfaceVariant;

    return Tooltip(
      message: hasNotes ? 'View Notes ($count)' : 'View / Manage Notes',
      child: InkWell(
        onTap: () {
          if (widget.onViewNotesForTopic != null) {
            widget.onViewNotesForTopic!(topic, chapterTitle);
          } else {
            TopicNotesSheet.show(
              context,
              topic: topic,
              chapterTitle: chapterTitle,
              subjectId: widget.subjectId,
              subjectName: widget.subjectName,
            );
          }
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: activeColor.withValues(alpha: hasNotes ? 0.16 : 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: activeColor.withValues(alpha: hasNotes ? 0.35 : 0.15),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasNotes ? Icons.menu_book_rounded : Icons.description_outlined,
                size: 15,
                color: activeColor,
              ),
              if (hasNotes) ...[
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: activeColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionChipButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPill(TopicStatus status) {
    Color bg;
    Color fg;
    String label;
    IconData icon;

    switch (status) {
      case TopicStatus.mastered:
        bg = const Color(0xFF10B981).withValues(alpha: 0.18);
        fg = const Color(0xFF10B981);
        label = 'Mastered';
        icon = Icons.verified_rounded;
        break;
      case TopicStatus.revised:
        bg = const Color(0xFF3B82F6).withValues(alpha: 0.18);
        fg = const Color(0xFF3B82F6);
        label = 'Revised';
        icon = Icons.refresh_rounded;
        break;
      case TopicStatus.inProgress:
        bg = const Color(0xFFF59E0B).withValues(alpha: 0.18);
        fg = const Color(0xFFF59E0B);
        label = 'Learning';
        icon = Icons.timelapse_rounded;
        break;
      case TopicStatus.notStarted:
        bg = Colors.grey.withValues(alpha: 0.15);
        fg = Colors.grey;
        label = 'New';
        icon = Icons.circle_outlined;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: fg, size: 12),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  void _showStatusPicker(BuildContext context, SyllabusTopic topic) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Update Status: ${topic.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.circle_outlined, color: Colors.grey),
                title: const Text('Not Started'),
                onTap: () {
                  widget.onTopicStatusChange(
                    topic.topicId,
                    TopicStatus.notStarted,
                  );
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.timelapse_rounded,
                  color: Color(0xFFF59E0B),
                ),
                title: const Text('In Progress / Learning'),
                onTap: () {
                  widget.onTopicStatusChange(
                    topic.topicId,
                    TopicStatus.inProgress,
                  );
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.refresh_rounded,
                  color: Color(0xFF3B82F6),
                ),
                title: const Text('Revised'),
                onTap: () {
                  widget.onTopicStatusChange(
                    topic.topicId,
                    TopicStatus.revised,
                  );
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.verified_rounded,
                  color: Color(0xFF10B981),
                ),
                title: const Text('Mastered (5 Stars)'),
                onTap: () {
                  widget.onTopicStatusChange(
                    topic.topicId,
                    TopicStatus.mastered,
                  );
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
