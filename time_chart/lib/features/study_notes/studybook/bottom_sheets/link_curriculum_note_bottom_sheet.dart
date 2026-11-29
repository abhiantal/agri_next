// ============================================================
// FILE: lib/features/study_notes/studybook/bottom_sheets/link_curriculum_note_bottom_sheet.dart
// PURPOSE: App-Standard modal bottom sheet to link notes to curriculum (Subject, Chapter, Topic)
//          Follows standard bottom sheet layout with DraggableScrollableSheet,
//          StandardBottomSheetHeader, CustomTextField, and curriculum management.
// MODULE: StudyBook Academic Learning System & Notebook Bridge
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

import '../models/study_subject_model.dart';
import '../providers/study_library_provider.dart';
import 'add_edit_subject_sheet.dart';

class CurriculumLinkResult {
  final String? subjectId;
  final String? subjectName;
  final String? chapterTitle;
  final String? topicTitle;
  final bool isCleared;

  const CurriculumLinkResult({
    this.subjectId,
    this.subjectName,
    this.chapterTitle,
    this.topicTitle,
    this.isCleared = false,
  });
}

class LinkCurriculumNoteBottomSheet extends StatefulWidget {
  final String? initialSubjectId;
  final String? initialChapterTitle;
  final String? initialTopicTitle;

  const LinkCurriculumNoteBottomSheet({
    super.key,
    this.initialSubjectId,
    this.initialChapterTitle,
    this.initialTopicTitle,
  });

  static Future<CurriculumLinkResult?> show(
    BuildContext context, {
    String? initialSubjectId,
    String? initialChapterTitle,
    String? initialTopicTitle,
  }) {
    return showModalBottomSheet<CurriculumLinkResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => LinkCurriculumNoteBottomSheet(
        initialSubjectId: initialSubjectId,
        initialChapterTitle: initialChapterTitle,
        initialTopicTitle: initialTopicTitle,
      ),
    );
  }

  @override
  State<LinkCurriculumNoteBottomSheet> createState() =>
      _LinkCurriculumNoteBottomSheetState();
}

class _LinkCurriculumNoteBottomSheetState
    extends State<LinkCurriculumNoteBottomSheet> {
  String? _selectedSubjectId;
  String? _selectedChapterTitle;
  String? _selectedTopicTitle;

  bool _isCustomChapter = false;
  bool _isCustomTopic = false;
  bool _saveNewTopicToSyllabus = true;
  bool _isSaving = false;

  late TextEditingController _customChapterController;
  late TextEditingController _customTopicController;

  @override
  void initState() {
    super.initState();
    final initSubj = widget.initialSubjectId?.trim() ?? '';
    final initChap = widget.initialChapterTitle?.trim() ?? '';
    final initTop = widget.initialTopicTitle?.trim() ?? '';
    _selectedSubjectId = initSubj.isNotEmpty ? initSubj : null;
    _selectedChapterTitle = initChap.isNotEmpty ? initChap : null;
    _selectedTopicTitle = initTop.isNotEmpty ? initTop : null;

    _customChapterController = TextEditingController();
    _customTopicController = TextEditingController();
  }

  @override
  void dispose() {
    _customChapterController.dispose();
    _customTopicController.dispose();
    super.dispose();
  }

  Color _parseSubjectColor(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return fallback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final libraryProvider = context.watch<StudyLibraryProvider>();
    final subjects = libraryProvider.subjects;

    StudySubjectModel? selectedSubject;
    if (_selectedSubjectId != null) {
      try {
        selectedSubject = subjects.firstWhere(
          (s) => s.id == _selectedSubjectId,
        );
      } catch (_) {}
    }
    final String? validSubjectValue = selectedSubject?.id;

    final primaryColor = selectedSubject != null
        ? _parseSubjectColor(selectedSubject.colorHex, colorScheme.primary)
        : colorScheme.primary;

    final units = selectedSubject?.syllabusTree ?? [];

    // Extract unique chapters for selected subject
    final List<Map<String, String>> allChapters = [];
    final Set<String> seenChapters = {};
    for (final unit in units) {
      for (final chapter in unit.chapters) {
        if (seenChapters.add(chapter.title)) {
          allChapters.add({'unit': unit.unitTitle, 'chapter': chapter.title});
        }
      }
    }

    final String? validChapterValue =
        (_selectedChapterTitle != null &&
            seenChapters.contains(_selectedChapterTitle))
        ? _selectedChapterTitle
        : null;

    // Extract unique topics for current selected chapter
    final List<SyllabusTopic> chapterTopics = [];
    final Set<String> seenTopics = {};
    if (_selectedChapterTitle != null && selectedSubject != null) {
      for (final unit in units) {
        for (final chapter in unit.chapters) {
          if (chapter.title == _selectedChapterTitle) {
            for (final t in chapter.topics) {
              if (seenTopics.add(t.name)) {
                chapterTopics.add(t);
              }
            }
          }
        }
      }
    }

    final String? validTopicValue =
        (_selectedTopicTitle != null &&
            seenTopics.contains(_selectedTopicTitle))
        ? _selectedTopicTitle
        : null;

    final hasExistingSelection =
        _selectedSubjectId != null ||
        (_selectedChapterTitle != null && _selectedChapterTitle!.isNotEmpty) ||
        (_selectedTopicTitle != null && _selectedTopicTitle!.isNotEmpty);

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
                    title: 'Link to Curriculum',
                    subtitle:
                        'Organize notes by subject, unit/chapter, & topic',
                    icon: Icons.school_rounded,
                    iconColor: primaryColor,
                    showDragHandle: true,
                    showCloseButton: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),

                  // Form Content in Scrollable List
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      children: [
                        // Unlink pill if already linked
                        if (hasExistingSelection) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.redAccent.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.link_rounded,
                                  color: Colors.redAccent,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'This note is currently linked to curriculum',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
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
                                    'Unlink',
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
                                      const CurriculumLinkResult(
                                        isCleared: true,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // 1. TARGET SUBJECT SECTION
                        _buildSectionTitle('Target Subject', colorScheme),
                        const SizedBox(height: 8),
                        if (subjects.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  color: Colors.amber,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'No subjects created yet. Tap "+ New Subject" below to add your first curriculum subject.',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: validSubjectValue,
                                isExpanded: true,
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
                                hint: const Text('Choose a subject...'),
                                items: subjects.map((s) {
                                  final col = _parseSubjectColor(
                                    s.colorHex,
                                    primaryColor,
                                  );
                                  return DropdownMenuItem<String>(
                                    value: s.id,
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: col,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            s.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                        if (s.courseName.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  (isDark
                                                          ? Colors.white
                                                          : Colors.black)
                                                      .withValues(alpha: 0.06),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              s.courseName,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: isDark
                                                    ? Colors.white60
                                                    : Colors.black54,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  setState(() {
                                    _selectedSubjectId = val;
                                    _selectedChapterTitle = null;
                                    _selectedTopicTitle = null;
                                    _isCustomChapter = false;
                                    _isCustomTopic = false;
                                  });
                                },
                              ),
                            ),
                          ),

                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text(
                              'New Subject',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            onPressed: () => AddEditSubjectSheet.show(context),
                          ),
                        ),

                        // 2. UNIT & CHAPTER SECTION
                        if (selectedSubject != null) ...[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: _buildSectionTitle(
                                  'Unit & Chapter',
                                  colorScheme,
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isCustomChapter = !_isCustomChapter;
                                    if (_isCustomChapter) {
                                      _selectedChapterTitle = null;
                                    }
                                  });
                                },
                                child: Text(
                                  _isCustomChapter
                                      ? 'Select Existing'
                                      : '+ Type New Chapter',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (_isCustomChapter || allChapters.isEmpty)
                            CustomTextField(
                              controller: _customChapterController,
                              label: 'Chapter or Unit Title',
                              hint: 'e.g. Unit 2: Calculus & Derivatives',
                              prefixIcon: Icons.bookmark_outline_rounded,
                              onChanged: (val) {
                                setState(() {
                                  _selectedChapterTitle = val.trim();
                                });
                              },
                            )
                          else
                            Container(
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: colorScheme.outlineVariant,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: validChapterValue,
                                  isExpanded: true,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                  ),
                                  hint: const Text('Choose a chapter...'),
                                  items: allChapters.map((c) {
                                    final label =
                                        '${c['unit']} ➔ ${c['chapter']}';
                                    return DropdownMenuItem<String>(
                                      value: c['chapter'],
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    setState(() {
                                      _selectedChapterTitle = val;
                                      _selectedTopicTitle = null;
                                      _isCustomTopic = false;
                                    });
                                  },
                                ),
                              ),
                            ),

                          // 3. TOPIC SECTION
                          if (_selectedChapterTitle != null &&
                              _selectedChapterTitle!.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: _buildSectionTitle(
                                    'Syllabus Topic (Optional)',
                                    colorScheme,
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _isCustomTopic = !_isCustomTopic;
                                      if (_isCustomTopic) {
                                        _selectedTopicTitle = null;
                                      }
                                    });
                                  },
                                  child: Text(
                                    _isCustomTopic
                                        ? 'Select Existing'
                                        : '+ Type New Topic',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (_isCustomTopic || chapterTopics.isEmpty) ...[
                              CustomTextField(
                                controller: _customTopicController,
                                label: 'Topic Name',
                                hint: 'e.g. Chain Rule, Heap Sort, Mitosis',
                                prefixIcon: Icons.tag_rounded,
                                onChanged: (val) {
                                  setState(() {
                                    _selectedTopicTitle = val.trim();
                                  });
                                },
                              ),
                              const SizedBox(height: 8),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                activeColor: primaryColor,
                                value: _saveNewTopicToSyllabus,
                                onChanged: (val) => setState(
                                  () => _saveNewTopicToSyllabus = val ?? true,
                                ),
                                title: const Text(
                                  'Add this topic permanently to subject syllabus tree',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                              ),
                            ] else
                              Container(
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: validTopicValue,
                                    isExpanded: true,
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                    ),
                                    hint: const Text(
                                      'Select existing topic (Optional)',
                                    ),
                                    items: chapterTopics.map((t) {
                                      return DropdownMenuItem<String>(
                                        value: t.name,
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons
                                                  .check_circle_outline_rounded,
                                              size: 14,
                                              color: primaryColor,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                t.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w500,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (val) {
                                      setState(() {
                                        _selectedTopicTitle = val;
                                      });
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ],

                        const SizedBox(height: 28),

                        // SUBMIT BUTTON
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _isSaving
                                ? null
                                : () async {
                                    final chosenSubject = selectedSubject;
                                    final finalChapter =
                                        _selectedChapterTitle?.trim() ?? '';
                                    final finalTopic =
                                        _selectedTopicTitle?.trim() ?? '';

                                    if (_selectedSubjectId != null &&
                                        _isCustomTopic &&
                                        finalTopic.isNotEmpty &&
                                        finalChapter.isNotEmpty &&
                                        _saveNewTopicToSyllabus) {
                                      setState(() => _isSaving = true);
                                      try {
                                        await libraryProvider.addTopicToChapter(
                                          subjectId: _selectedSubjectId!,
                                          chapterTitle: finalChapter,
                                          topicName: finalTopic,
                                        );
                                        if (!mounted) return;
                                        AppSnackbar.info(
                                          title:
                                              'New topic "$finalTopic" added to syllabus',
                                        );
                                      } catch (_) {}
                                      if (mounted) {
                                        setState(() => _isSaving = false);
                                      }
                                    }

                                    if (!context.mounted) return;
                                    Navigator.pop(
                                      context,
                                      CurriculumLinkResult(
                                        subjectId: _selectedSubjectId,
                                        subjectName: chosenSubject?.name,
                                        chapterTitle: finalChapter,
                                        topicTitle: finalTopic,
                                      ),
                                    );
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: const Icon(Icons.link_rounded, size: 18),
                            label: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : const Text(
                                    'Confirm Curriculum Link',
                                    style: TextStyle(
                                      fontSize: 15,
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

  Widget _buildSectionTitle(String title, ColorScheme colorScheme) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: colorScheme.primary,
        letterSpacing: 0.4,
      ),
    );
  }
}
