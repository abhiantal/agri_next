// ============================================================
// FILE: lib/features/studybook/bottom_sheets/add_syllabus_unit_sheet.dart
// PURPOSE: Modal sheet to add a syllabus unit, chapter, and topics
// MODULE: StudyBook Academic Learning System (Follows notebook bottom sheet layout)
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../models/study_subject_model.dart';
import '../providers/study_library_provider.dart';

class AddSyllabusUnitSheet extends StatefulWidget {
  final String subjectId;
  final SyllabusUnit? existingUnit;

  const AddSyllabusUnitSheet({
    super.key,
    required this.subjectId,
    this.existingUnit,
  });

  static Future<void> show(
    BuildContext context, {
    required String subjectId,
    SyllabusUnit? existingUnit,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => AddSyllabusUnitSheet(
        subjectId: subjectId,
        existingUnit: existingUnit,
      ),
    );
  }

  @override
  State<AddSyllabusUnitSheet> createState() => _AddSyllabusUnitSheetState();
}

class _AddSyllabusUnitSheetState extends State<AddSyllabusUnitSheet> {
  final TextEditingController _unitController = TextEditingController();
  final TextEditingController _chapterController = TextEditingController();
  final TextEditingController _weightageController = TextEditingController(
    text: '10',
  );
  final TextEditingController _topicInputController = TextEditingController();
  final FocusNode _topicFocusNode = FocusNode();
  final List<String> _topics = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingUnit != null) {
      _unitController.text = widget.existingUnit!.unitTitle;
      if (widget.existingUnit!.chapters.isNotEmpty) {
        final ch = widget.existingUnit!.chapters.first;
        _chapterController.text = ch.title;
        _weightageController.text = ch.weightageMarks.toString();
        _topics.addAll(ch.topics.map((t) => t.name));
      }
    }
  }

  @override
  void dispose() {
    _unitController.dispose();
    _chapterController.dispose();
    _weightageController.dispose();
    _topicInputController.dispose();
    _topicFocusNode.dispose();
    super.dispose();
  }

  void _addTopicPoint(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) return;

    // Support comma or newline splitting even in single input
    final parts = text
        .split(RegExp(r'[\n,]'))
        .map((s) => s.replaceAll(RegExp(r'^[•\-\*\d\.\)\s]+'), '').trim())
        .where((s) => s.isNotEmpty)
        .toList();

    setState(() {
      for (final p in parts) {
        if (!_topics.contains(p)) {
          _topics.add(p);
        }
      }
      _topicInputController.clear();
    });
    _topicFocusNode.requestFocus();
  }

  Future<void> _showPasteTopicsDialog() async {
    final pasteController = TextEditingController();
    try {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.content_paste_rounded,
                color: Color(0xFF3B82F6),
                size: 22,
              ),
              SizedBox(width: 10),
              Text(
                'Paste Multiple Topics',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste your syllabus topics separated by new lines or commas. Bullets and numbers will be automatically formatted into points.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pasteController,
                maxLines: 6,
                autofocus: true,
                decoration: InputDecoration(
                  hintText:
                      '• Point 1: Cellular Injury\n• Point 2: Free Radicals\n• Point 3: Apoptosis',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final raw = pasteController.text.trim();
                if (raw.isNotEmpty) {
                  _addTopicPoint(raw);
                }
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Convert to Points'),
            ),
          ],
        ),
      );
    } finally {
      pasteController.dispose();
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    final unitTitle = _unitController.text.trim();
    final chapterTitle = _chapterController.text.trim();

    // Include any typed text that hasn't been added yet
    final pendingTopic = _topicInputController.text.trim();
    if (pendingTopic.isNotEmpty) {
      _addTopicPoint(pendingTopic);
    }

    if (unitTitle.isEmpty) {
      AppSnackbar.error('Please enter a unit title');
      return;
    }
    if (chapterTitle.isEmpty) {
      AppSnackbar.error('Please enter a chapter title');
      return;
    }
    if (_topics.isEmpty) {
      AppSnackbar.error('Please add at least one topic point');
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<StudyLibraryProvider>();

    try {
      final topics = _topics.map((name) {
        SyllabusTopic? oldTopic;
        if (widget.existingUnit != null &&
            widget.existingUnit!.chapters.isNotEmpty) {
          try {
            oldTopic = widget.existingUnit!.chapters.first.topics.firstWhere(
              (t) => t.name.toLowerCase() == name.toLowerCase(),
            );
          } catch (_) {}
        }
        return oldTopic?.copyWith(name: name) ??
            SyllabusTopic(
              topicId: const Uuid().v4(),
              name: name,
              status: TopicStatus.notStarted,
              confidenceLevel: 1,
            );
      }).toList();

      final existingChapter =
          (widget.existingUnit != null &&
              widget.existingUnit!.chapters.isNotEmpty)
          ? widget.existingUnit!.chapters.first
          : null;

      final chapter = SyllabusChapter(
        chapterId: existingChapter?.chapterId ?? const Uuid().v4(),
        title: chapterTitle,
        weightageMarks: int.tryParse(_weightageController.text.trim()) ?? 10,
        topics: topics,
      );

      final unit = SyllabusUnit(
        unitId: widget.existingUnit?.unitId ?? const Uuid().v4(),
        unitTitle: unitTitle,
        chapters: [chapter],
      );

      final bool success;
      if (widget.existingUnit != null) {
        success = await provider.updateUnit(
          subjectId: widget.subjectId,
          unit: unit,
        );
      } else {
        success = await provider.addUnitToSubject(widget.subjectId, unit);
      }
      if (success) {
        if (mounted) {
          AppSnackbar.success(
            'Added ${topics.length} pointed topics to syllabus',
          );
          Navigator.pop(context);
        }
      } else {
        if (mounted) {
          AppSnackbar.error('Failed to update syllabus');
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Failed to update syllabus. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.50,
      maxChildSize: 0.96,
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
                  StandardBottomSheetHeader(
                    title: widget.existingUnit != null
                        ? 'Edit Syllabus Unit'
                        : 'Add Syllabus Unit',
                    subtitle: widget.existingUnit != null
                        ? 'Modify unit title, chapters, and pointed topics'
                        : 'Add unit, chapter & topics in pointed format',
                    icon: Icons.format_list_bulleted_rounded,
                    iconColor: const Color(0xFF3B82F6),
                    showDragHandle: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      children: [
                        CustomTextField(
                          controller: _unitController,
                          label: 'Unit / Module Title',
                          hint: 'e.g. Unit 1: General Pathology & Immunology',
                          prefixIcon: Icons.folder_open_rounded,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: CustomTextField(
                                controller: _chapterController,
                                label: 'Chapter Title',
                                hint: 'e.g. Cellular Injury & Adaptations',
                                prefixIcon: Icons.menu_book_rounded,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: CustomTextField(
                                controller: _weightageController,
                                label: 'Marks',
                                hint: '15',
                                prefixIcon: Icons.star_border_rounded,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // POINTED TOPICS SECTION HEADER
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFF3B82F6,
                                      ).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.format_list_bulleted_rounded,
                                      color: Color(0xFF3B82F6),
                                      size: 16,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'Topics (${_topics.length} Points)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _showPasteTopicsDialog,
                              icon: const Icon(Icons.paste_rounded, size: 15),
                              label: const Text(
                                'Paste Multiple',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF3B82F6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // ADD POINT INPUT ROW
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _topicInputController,
                                focusNode: _topicFocusNode,
                                textInputAction: TextInputAction.done,
                                onSubmitted: _addTopicPoint,
                                decoration: InputDecoration(
                                  hintText:
                                      'Enter topic name (e.g. Apoptosis)...',
                                  hintStyle: TextStyle(
                                    fontSize: 13,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.7),
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.fiber_manual_record,
                                    size: 14,
                                    color: Color(0xFF3B82F6),
                                  ),
                                  filled: true,
                                  fillColor: theme
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.4),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  _addTopicPoint(_topicInputController.text),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF3B82F6),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // POINTED LIST CONTAINER
                        if (_topics.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: theme.colorScheme.outline.withValues(
                                  alpha: 0.1,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.lightbulb_outline_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Type topics above and tap Add, or use "Paste Multiple" to auto-convert syllabus lists into bullet points.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: theme.colorScheme.outline.withValues(
                                  alpha: 0.12,
                                ),
                              ),
                            ),
                            child: ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _topics.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 4),
                              itemBuilder: (context, index) {
                                final point = _topics[index];
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.2 : 0.03,
                                        ),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFF3B82F6,
                                          ).withValues(alpha: 0.15),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            '${index + 1}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF3B82F6),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          point,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        onPressed: () => setState(
                                          () => _topics.removeAt(index),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),

                        const SizedBox(height: 24),

                        // SAVE BUTTON
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _handleSave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF3B82F6),
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : Text(
                                    widget.existingUnit != null
                                        ? 'Save Unit Changes'
                                        : (_topics.isEmpty
                                              ? 'Add Unit to Syllabus'
                                              : 'Add Unit with ${_topics.length} Points'),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                        SizedBox(
                          height: MediaQuery.of(context).viewInsets.bottom + 16,
                        ),
                      ],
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
}
