// ============================================================
// FILE: lib/features/studybook/screens/tabs/study_ai_tab.dart
// PURPOSE: Interactive AI Study Assistant: Concept Explainer, Note Summarizer & Generator
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

import '../../models/study_subject_model.dart';
import '../../providers/study_library_provider.dart';
import '../../services/study_ai_assistant_service.dart';
import '../../services/study_ai_history_service.dart';
import '../../bottom_sheets/study_ai_history_bottom_sheet.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';

class StudyAiTab extends StatefulWidget {
  const StudyAiTab({super.key});

  @override
  State<StudyAiTab> createState() => _StudyAiTabState();
}

class _StudyAiTabState extends State<StudyAiTab>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _explainController = TextEditingController();
  final TextEditingController _summarizeController = TextEditingController();
  final TextEditingController _recallController = TextEditingController();

  // Linked Academic Context
  SyllabusTopic? _linkedTopic;
  String? _linkedSubjectId;
  String? _linkedSubjectName;
  String? _linkedChapterTitle;
  NoteModel? _linkedNote;

  String _explainLevel = 'intermediate';
  String _summaryFocus = 'key_points';

  bool _isLoading = false;
  String? _resultText;
  String _lastGeneratedAction = 'explain';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _explainController.dispose();
    _summarizeController.dispose();
    _recallController.dispose();
    super.dispose();
  }

  // ============================================================
  // AI ACTION HANDLERS
  // ============================================================
  Future<void> _handleExplain() async {
    String query = _explainController.text.trim();
    if (query.isEmpty && _linkedTopic != null) {
      query =
          'Explain the concept, pathophysiology and clinical significance of ${_linkedTopic!.name}';
    }

    if (query.isEmpty) {
      AppSnackbar.error('Please enter a concept or link a syllabus topic');
      return;
    }

    setState(() {
      _isLoading = true;
      _resultText = null;
      _lastGeneratedAction = 'explain';
    });

    final res = await StudyAiAssistantService().explainConcept(
      concept: query,
      level: _explainLevel,
      courseContext: 'Higher Education',
      subjectContext: _linkedSubjectName,
      chapterContext: _linkedChapterTitle,
      attachedNoteContent: _linkedNote != null
          ? 'Title: ${_linkedNote!.title}\n${_linkedNote!.content}'
          : null,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _resultText = res;
      });

      if (!res.startsWith('Error') && !res.startsWith('Could not')) {
        StudyAiHistoryService().recordTutorInteraction(
          action: 'explain',
          prompt: query,
          response: res,
          topicName: _linkedTopic?.name,
          subjectName: _linkedSubjectName,
        );
      }
    }
  }

  Future<void> _handleSummarize() async {
    String content = _summarizeController.text.trim();
    if (content.isEmpty && _linkedNote != null) {
      final cues =
          _linkedNote!.academicMeta['cornell_cues_text']?.toString() ?? '';
      final summary =
          _linkedNote!.academicMeta['cornell_summary']?.toString() ?? '';
      content = 'Title: ${_linkedNote!.title}\n${_linkedNote!.content}';
      if (cues.isNotEmpty) content += '\n\nCues:\n$cues';
      if (summary.isNotEmpty) content += '\n\nSummary:\n$summary';
    }

    if (content.isEmpty) {
      AppSnackbar.error('Please paste notes text or link an existing note');
      return;
    }

    setState(() {
      _isLoading = true;
      _resultText = null;
      _lastGeneratedAction = 'summarize';
    });

    final res = await StudyAiAssistantService().summarizeContent(
      content: content,
      focus: _summaryFocus,
      topicTitle: _linkedTopic?.name ?? _linkedNote?.topicTitle,
      subjectContext: _linkedSubjectName,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _resultText = res;
      });

      if (!res.startsWith('Error') && !res.startsWith('Could not')) {
        StudyAiHistoryService().recordTutorInteraction(
          action: 'summarize',
          prompt: content,
          response: res,
          topicName: _linkedTopic?.name ?? _linkedNote?.title,
          subjectName: _linkedSubjectName,
        );
      }
    }
  }

  Future<void> _handleActiveRecall() async {
    String source = _recallController.text.trim();
    if (source.isEmpty && _linkedTopic != null) {
      source = _linkedTopic!.name;
    }
    if (source.isEmpty && _linkedNote != null) {
      source = 'Title: ${_linkedNote!.title}\n${_linkedNote!.content}';
    }

    if (source.isEmpty) {
      AppSnackbar.error('Please enter a topic, or link a topic/note');
      return;
    }

    setState(() {
      _isLoading = true;
      _resultText = null;
      _lastGeneratedAction = 'recall';
    });

    final res = await StudyAiAssistantService().generateActiveRecall(
      topicOrContent: source,
      subjectContext: _linkedSubjectName,
      chapterContext: _linkedChapterTitle,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _resultText = res;
      });

      if (!res.startsWith('Error') && !res.startsWith('Could not')) {
        StudyAiHistoryService().recordTutorInteraction(
          action: 'recall',
          prompt: source,
          response: res,
          topicName: _linkedTopic?.name ?? _linkedNote?.title,
          subjectName: _linkedSubjectName,
        );
      }
    }
  }

  Future<void> _showAiHistorySheet() async {
    final result = await StudyAiHistoryBottomSheet.show(
      context,
      initialFilter: 'tutor',
    );

    if (result != null && mounted) {
      setState(() {
        _resultText = result.aiResponse;
        if (result.entry.category == StudyAiCategory.explain) {
          _tabController.animateTo(0);
          _explainController.text = result.userPrompt;
          _lastGeneratedAction = 'explain';
        } else if (result.entry.category == StudyAiCategory.summary) {
          _tabController.animateTo(1);
          _summarizeController.text = result.userPrompt;
          _lastGeneratedAction = 'summarize';
        } else if (result.entry.category == StudyAiCategory.recall) {
          _tabController.animateTo(2);
          _recallController.text = result.userPrompt;
          _lastGeneratedAction = 'recall';
        }
      });
      AppSnackbar.success('Restored session from AI History');
    }
  }

  // ============================================================
  // SAVE AI RESPONSE DIRECTLY AS A STUDY NOTE
  // ============================================================
  Future<void> _saveAsStudyNote() async {
    if (_resultText == null || _resultText!.isEmpty) return;

    final title = _linkedTopic != null
        ? 'AI Study Guide: ${_linkedTopic!.name}'
        : (_linkedNote != null
              ? 'AI Summary: ${_linkedNote!.title}'
              : 'AI Study Assistant Notes');

    final noteProvider = context.read<NoteProvider>();
    final newNote = NoteModel(
      id: const Uuid().v4(),
      title: title,
      content: _resultText!,
      subjectId: _linkedSubjectId ?? _linkedNote?.subjectId,
      chapterTitle: _linkedChapterTitle ?? _linkedNote?.chapterTitle ?? '',
      topicTitle: _linkedTopic?.name ?? _linkedNote?.topicTitle ?? '',
      noteType: 'academic',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      tags: ['StudyBook AI', ?_linkedSubjectName],
      academicMeta: {
        'source': 'StudyBook AI',
        'generated_action': _lastGeneratedAction,
      },
    );

    await noteProvider.addNote(newNote);
    if (mounted) {
      AppSnackbar.success('Saved as Study Note!');
    }
  }

  void _openInNoteEditor() {
    if (_resultText == null || _resultText!.isEmpty) return;

    final title = _linkedTopic != null
        ? 'AI Study Guide: ${_linkedTopic!.name}'
        : (_linkedNote != null
              ? 'AI Summary: ${_linkedNote!.title}'
              : 'AI Study Notes');

    final tempNote = NoteModel(
      id: const Uuid().v4(),
      title: title,
      content: _resultText!,
      subjectId: _linkedSubjectId ?? _linkedNote?.subjectId,
      chapterTitle: _linkedChapterTitle ?? _linkedNote?.chapterTitle ?? '',
      topicTitle: _linkedTopic?.name ?? _linkedNote?.topicTitle ?? '',
      noteType: 'academic',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      tags: ['StudyBook AI'],
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(
          note: tempNote,
          initialSubjectId: _linkedSubjectId,
          initialChapterTitle: _linkedChapterTitle,
          initialTopicTitle: _linkedTopic?.name,
          isStudyBook: true,
        ),
      ),
    );
  }

  // ============================================================
  // TOPIC & NOTE PICKER MODALS
  // ============================================================
  void _showTopicPickerSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          expand: false,
          builder: (context, scrollController) {
            final subjects = context.watch<StudyLibraryProvider>().subjects;

            return StatefulBuilder(
              builder: (modalContext, setModalState) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.hub_rounded,
                            color: Color(0xFF3B82F6),
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Link Syllabus Topic',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const Text(
                        'Select a syllabus topic to provide exact curriculum context to the AI assistant.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const Divider(height: 20),
                      if (subjects.isEmpty)
                        const Expanded(
                          child: Center(
                            child: Text(
                              'No subjects or syllabus topics found.',
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.builder(
                            controller: scrollController,
                            itemCount: subjects.length,
                            itemBuilder: (context, sIdx) {
                              final subject = subjects[sIdx];
                              return ExpansionTile(
                                initiallyExpanded: sIdx == 0,
                                leading: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF3B82F6,
                                    ).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.menu_book_rounded,
                                    color: Color(0xFF3B82F6),
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  subject.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                subtitle: Text(
                                  '${subject.totalTopicsCount} Topics • ${subject.courseName}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                                children: subject.syllabusTree.expand((unit) {
                                  return unit.chapters.expand((chapter) {
                                    return chapter.topics.map((t) {
                                      final isSelected =
                                          _linkedTopic?.topicId == t.topicId;
                                      return ListTile(
                                        contentPadding: const EdgeInsets.only(
                                          left: 32,
                                          right: 16,
                                        ),
                                        dense: true,
                                        leading: Icon(
                                          isSelected
                                              ? Icons.check_circle_rounded
                                              : Icons.fiber_manual_record,
                                          size: 14,
                                          color: isSelected
                                              ? const Color(0xFF3B82F6)
                                              : Colors.grey,
                                        ),
                                        title: Text(
                                          t.name,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                            color: isSelected
                                                ? const Color(0xFF3B82F6)
                                                : null,
                                          ),
                                        ),
                                        subtitle: Text(
                                          '${unit.unitTitle} • ${chapter.title}',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        onTap: () {
                                          setState(() {
                                            _linkedTopic = t;
                                            _linkedSubjectId = subject.id;
                                            _linkedSubjectName = subject.name;
                                            _linkedChapterTitle = chapter.title;

                                            if (_explainController
                                                .text
                                                .isEmpty) {
                                              _explainController.text =
                                                  'Explain ${t.name} with key mechanisms, exam questions and clinical importance';
                                            }
                                            if (_recallController
                                                .text
                                                .isEmpty) {
                                              _recallController.text = t.name;
                                            }
                                          });
                                          Navigator.pop(ctx);
                                          AppSnackbar.info(
                                            title: 'Linked Topic: ${t.name}',
                                          );
                                        },
                                      );
                                    });
                                  });
                                }).toList(),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showNotePickerSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          expand: false,
          builder: (context, scrollController) {
            final notes = context.watch<NoteProvider>().notes;

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.description_outlined,
                        color: Color(0xFF10B981),
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Link Existing Note',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Text(
                    'Attach your lecture note, Cornell summary, or canvas notes directly for AI synthesis.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const Divider(height: 20),
                  if (notes.isEmpty)
                    const Expanded(
                      child: Center(
                        child: Text(
                          'No notes created yet in StudyBook or Notebook.',
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        itemCount: notes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final n = notes[index];
                          final isSelected = _linkedNote?.id == n.id;
                          final isCanvas = n.noteType == 'canvas';

                          return Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF10B981)
                                    : Colors.grey.withValues(alpha: 0.2),
                                width: isSelected ? 1.5 : 1,
                              ),
                              color: isSelected
                                  ? const Color(
                                      0xFF10B981,
                                    ).withValues(alpha: 0.08)
                                  : null,
                            ),
                            child: ListTile(
                              leading: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isCanvas
                                      ? Colors.purple.withValues(alpha: 0.15)
                                      : const Color(
                                          0xFF10B981,
                                        ).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  isCanvas
                                      ? Icons.draw_rounded
                                      : Icons.description_rounded,
                                  color: isCanvas
                                      ? Colors.purple
                                      : const Color(0xFF10B981),
                                  size: 18,
                                ),
                              ),
                              title: Text(
                                n.title.isNotEmpty ? n.title : 'Untitled Note',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              subtitle: Text(
                                n.topicTitle.isNotEmpty
                                    ? 'Topic: ${n.topicTitle}'
                                    : (n.content.isNotEmpty
                                          ? n.content.replaceAll('\n', ' ')
                                          : 'No content text'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              trailing: isSelected
                                  ? const Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF10B981),
                                    )
                                  : const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                    ),
                              onTap: () {
                                setState(() {
                                  _linkedNote = n;
                                  if (_linkedSubjectId == null &&
                                      n.subjectId != null) {
                                    _linkedSubjectId = n.subjectId;
                                    _linkedChapterTitle = n.chapterTitle;
                                  }
                                });
                                Navigator.pop(ctx);
                                AppSnackbar.info(
                                  title:
                                      'Attached Note: ${n.title.isNotEmpty ? n.title : "Note"}',
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // BUILD METHOD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          // 1. LINKED ACADEMIC CONTEXT CARD (TOP OF AI ENGINE)
          _buildLinkedContextCard(context, theme, colorScheme, isDark),

          // 2. MODERN 3-MODE TAB SWITCHER
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Container(
              height: 42,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isDark
                    ? colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      )
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.7,
                      ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildSubTab(
                      index: 0,
                      icon: Icons.psychology_outlined,
                      label: 'Explain',
                      theme: theme,
                      colorScheme: colorScheme,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _buildSubTab(
                      index: 1,
                      icon: Icons.summarize_outlined,
                      label: 'Summarize',
                      theme: theme,
                      colorScheme: colorScheme,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _buildSubTab(
                      index: 2,
                      icon: Icons.flash_on_rounded,
                      label: 'Active Recall',
                      theme: theme,
                      colorScheme: colorScheme,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. TAB VIEWS
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildExplainTab(context, isDark),
                _buildSummarizeTab(context, isDark),
                _buildActiveRecallTab(context, isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LINKED ACADEMIC CONTEXT BAR WIDGET
  // ============================================================
  Widget _buildLinkedContextCard(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.28)
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.hub_rounded, size: 14, color: colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                'LINKED STUDY CONTEXT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: colorScheme.primary,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: _showAiHistorySheet,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 13,
                        color: Color(0xFF6366F1),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'AI History',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF6366F1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_linkedTopic != null || _linkedNote != null) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _linkedTopic = null;
                      _linkedSubjectId = null;
                      _linkedSubjectName = null;
                      _linkedChapterTitle = null;
                      _linkedNote = null;
                    });
                  },
                  child: Text(
                    'Clear All',
                    style: TextStyle(fontSize: 10.5, color: colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // 1. Topic Pill
                if (_linkedTopic != null)
                  _buildActiveContextPill(
                    icon: Icons.menu_book_rounded,
                    title: _linkedTopic!.name,
                    subtitle: _linkedSubjectName,
                    color: const Color(0xFF3B82F6),
                    onRemove: () => setState(() {
                      _linkedTopic = null;
                      _linkedSubjectId = null;
                      _linkedSubjectName = null;
                      _linkedChapterTitle = null;
                    }),
                  )
                else
                  _buildAttachButton(
                    icon: Icons.bookmark_add_outlined,
                    label: '+ Link Topic',
                    color: const Color(0xFF3B82F6),
                    onTap: () => _showTopicPickerSheet(context),
                  ),

                const SizedBox(width: 8),

                // 2. Note Pill
                if (_linkedNote != null)
                  _buildActiveContextPill(
                    icon: Icons.description_rounded,
                    title: _linkedNote!.title.isNotEmpty
                        ? _linkedNote!.title
                        : 'Untitled Note',
                    subtitle: _linkedNote!.noteType.toUpperCase(),
                    color: const Color(0xFF10B981),
                    onRemove: () => setState(() => _linkedNote = null),
                  )
                else
                  _buildAttachButton(
                    icon: Icons.note_add_outlined,
                    label: '+ Link Note',
                    color: const Color(0xFF10B981),
                    onTap: () => _showNotePickerSheet(context),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveContextPill({
    required IconData icon,
    required String title,
    String? subtitle,
    required Color color,
    required VoidCallback onRemove,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9,
                      color: color.withValues(alpha: 0.8),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            child: Icon(Icons.close_rounded, size: 14, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: color.withValues(alpha: 0.35),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TAB 1: CONCEPT EXPLAINER
  // ============================================================
  Widget _buildExplainTab(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomTextField(
            controller: _explainController,
            label: _linkedTopic != null
                ? 'Question about "${_linkedTopic!.name}"'
                : 'Concept, Term or Clinical Scenario',
            hint: _linkedTopic != null
                ? 'e.g. Explain Pathophysiology and high-yield exam traps...'
                : 'e.g. Explain Nephrotic vs Nephritic Syndrome with clinical cases',
            maxLines: 3,
            prefixIcon: Icons.help_outline_rounded,
          ),
          const SizedBox(height: 14),
          const Text(
            'Explanation Level',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Beginner / Simple'),
                selected: _explainLevel == 'beginner',
                onSelected: (val) => setState(() => _explainLevel = 'beginner'),
              ),
              ChoiceChip(
                label: const Text('College / Intermediate'),
                selected: _explainLevel == 'intermediate',
                onSelected: (val) =>
                    setState(() => _explainLevel = 'intermediate'),
              ),
              ChoiceChip(
                label: const Text('Advanced / Clinical Prof'),
                selected: _explainLevel == 'advanced',
                onSelected: (val) => setState(() => _explainLevel = 'advanced'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.bolt_rounded),
              label: Text(
                _linkedTopic != null
                    ? 'Explain "${_linkedTopic!.name}" with AI'
                    : 'Explain Concept with AI',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: _isLoading ? null : _handleExplain,
            ),
          ),
          const SizedBox(height: 20),
          _buildResultArea(context, isDark),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 2: SUMMARIZER
  // ============================================================
  Widget _buildSummarizeTab(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_linkedNote != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF10B981),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Using attached note "${_linkedNote!.title}" (${_linkedNote!.content.length} characters) as input source.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          CustomTextField(
            controller: _summarizeController,
            label: _linkedNote != null
                ? 'Optional Additional Instructions / Text'
                : 'Paste Lecture Transcript or Notes',
            hint: _linkedNote != null
                ? 'Add specific focus or extra content to summarize alongside attached note...'
                : 'Paste chapter paragraphs, slide contents, or textbook text...',
            maxLines: 5,
            prefixIcon: Icons.article_outlined,
          ),
          const SizedBox(height: 14),
          const Text(
            'Summary Focus',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Key Points & Definitions'),
                selected: _summaryFocus == 'key_points',
                onSelected: (val) =>
                    setState(() => _summaryFocus = 'key_points'),
              ),
              ChoiceChip(
                label: const Text('Exam High-Yield'),
                selected: _summaryFocus == 'exam_high_yield',
                onSelected: (val) =>
                    setState(() => _summaryFocus = 'exam_high_yield'),
              ),
              ChoiceChip(
                label: const Text('Mechanisms & Steps'),
                selected: _summaryFocus == 'step_by_step',
                onSelected: (val) =>
                    setState(() => _summaryFocus = 'step_by_step'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(
                _linkedNote != null
                    ? 'Summarize "${_linkedNote!.title}"'
                    : 'Generate Summary',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: _isLoading ? null : _handleSummarize,
            ),
          ),
          const SizedBox(height: 20),
          _buildResultArea(context, isDark),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 3: ACTIVE RECALL & EXAM PREP
  // ============================================================
  Widget _buildActiveRecallTab(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomTextField(
            controller: _recallController,
            label: _linkedTopic != null
                ? 'Generate Questions for "${_linkedTopic!.name}"'
                : 'Topic or Content for Exam Prep',
            hint: _linkedTopic != null
                ? 'Tap Generate to produce 5 core questions, clinical cases, mnemonics & exam traps'
                : 'e.g. Krebs Cycle, Contract Law, Cardiac Murmurs...',
            maxLines: 3,
            prefixIcon: Icons.quiz_outlined,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(
                0xFFF59E0B,
              ).withValues(alpha: isDark ? 0.15 : 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.25),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  color: Color(0xFFF59E0B),
                  size: 18,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI generates 5 Core Q&A, 3 Application Scenarios, 2 Mnemonics, and 2 High-Frequency Exam Traps.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.flash_on_rounded),
              label: Text(
                _linkedTopic != null
                    ? 'Generate Recall Q&A for "${_linkedTopic!.name}"'
                    : 'Generate Active Recall Practice',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF59E0B),
                foregroundColor: Colors.white,
              ),
              onPressed: _isLoading ? null : _handleActiveRecall,
            ),
          ),
          const SizedBox(height: 20),
          _buildResultArea(context, isDark),
        ],
      ),
    );
  }

  // ============================================================
  // RESULT DISPLAY AREA WITH 1-CLICK SAVE TO NOTES
  // ============================================================
  Widget _buildResultArea(BuildContext context, bool isDark) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            children: [
              FuturisticLoadingIndicator(radius: 25),
              SizedBox(height: 16),
              Text(
                'Synthesizing academic knowledge with AI...',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      );
    }

    if (_resultText == null || _resultText!.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // HEADER ROW
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'AI Synthesis',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    tooltip: 'Copy to Clipboard',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _resultText!));
                      AppSnackbar.success('Copied response to clipboard');
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _resultText = null),
                  ),
                ],
              ),
            ],
          ),

          // CONTEXT METADATA PILL (IF TOPIC/NOTE WAS LINKED)
          if (_linkedTopic != null || _linkedNote != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.link_rounded, size: 12, color: Colors.grey),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Context: ${_linkedTopic?.name ?? _linkedNote?.title ?? ""}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const Divider(height: 20),

          // RESULT CONTENT
          SelectableText(
            _resultText!,
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.92)
                  : const Color(0xFF1E293B),
              fontSize: 13.5,
              height: 1.6,
            ),
          ),

          const Divider(height: 24),

          // BOTTOM ACTION BAR: SAVE TO NOTES / OPEN IN EDITOR
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.bookmark_add_rounded, size: 18),
                  label: const Text(
                    'Save as Note',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: _saveAsStudyNote,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: const Text(
                  'Edit',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                onPressed: _openInNoteEditor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SUB-TAB HEADER BUTTON
  // ============================================================
  Widget _buildSubTab({
    required int index,
    required IconData icon,
    required String label,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    final isSelected = _tabController.index == index;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _tabController.animateTo(index);
        setState(() {});
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? colorScheme.surface : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? theme.colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? theme.colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
