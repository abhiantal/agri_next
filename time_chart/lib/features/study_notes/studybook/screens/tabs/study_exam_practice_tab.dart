// ============================================================
// FILE: lib/features/study_notes/studybook/screens/tabs/study_exam_practice_tab.dart
// PURPOSE: AI Exam Practice Test Engine (MCQ, Short Answers, One-Word) & Claude/ChatGPT-Style Topic Notes Generator
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_ai_assistant_service.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_ai_history_service.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_ai_history_bottom_sheet.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class StudyExamPracticeTab extends StatefulWidget {
  const StudyExamPracticeTab({super.key});

  @override
  State<StudyExamPracticeTab> createState() => _StudyExamPracticeTabState();
}

class _StudyExamPracticeTabState extends State<StudyExamPracticeTab>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Controllers
  final TextEditingController _examTopicController = TextEditingController();
  final TextEditingController _notesTopicController = TextEditingController();

  // Attached Curriculum Context
  SyllabusTopic? _linkedTopic;
  String? _linkedSubjectId;
  String? _linkedSubjectName;
  String? _linkedChapterTitle;
  NoteModel? _linkedNote;

  // Mode 1: Exam Practice State
  String _questionType = 'mcq'; // 'mcq', 'short', 'one_word', 'mixed'
  int _questionCount = 5;
  String _difficulty =
      'exam_level'; // 'foundational', 'exam_level', 'advanced_clinical'
  bool _isGeneratingExam = false;
  List<ExamQuestionModel> _generatedQuestions = [];
  final Map<String, int> _userSelectedOptions =
      {}; // questionId -> selectedIndex
  final Set<String> _revealedAnswers = {}; // questionId
  int _userScore = 0;
  final Set<String> _scoredQuestionIds = {};

  // Mode 2: Claude-Style Master Notes State
  String _notesDepth =
      'comprehensive'; // 'comprehensive', 'high_yield_revision', 'clinical_case_study'
  bool _isGeneratingNotes = false;
  String? _generatedNotesContent;
  String? _generatedNotesTopic;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _examTopicController.dispose();
    _notesTopicController.dispose();
    super.dispose();
  }

  // ============================================================
  // EXAM GENERATION LOGIC
  // ============================================================
  Future<void> _generateExam() async {
    String topic = _examTopicController.text.trim();
    if (topic.isEmpty && _linkedTopic != null) {
      topic = _linkedTopic!.name;
    }
    if (topic.isEmpty && _linkedNote != null) {
      topic = _linkedNote!.title;
    }

    if (topic.isEmpty) {
      AppSnackbar.error(
        'Please enter an exam topic or link a syllabus topic/note',
      );
      return;
    }

    setState(() {
      _isGeneratingExam = true;
      _generatedQuestions = [];
      _userSelectedOptions.clear();
      _revealedAnswers.clear();
      _userScore = 0;
      _scoredQuestionIds.clear();
    });

    HapticFeedback.mediumImpact();

    // Gather material context
    String contextMaterial = topic;
    if (_linkedNote != null && _linkedNote!.content.isNotEmpty) {
      contextMaterial += '\n\nSource Note Content:\n${_linkedNote!.content}';
    }

    final questions = await StudyAiAssistantService().generateExamPracticeSet(
      topicOrNotes: contextMaterial,
      type: _questionType,
      count: _questionCount,
      difficulty: _difficulty,
      subjectContext: _linkedSubjectName,
    );

    if (mounted) {
      setState(() {
        _isGeneratingExam = false;
        _generatedQuestions = questions;
      });

      if (questions.isEmpty) {
        AppSnackbar.error(
          'Failed to generate practice questions. Please check your connection and retry.',
        );
      } else {
        AppSnackbar.success(
          'Generated ${questions.length} exam practice questions!',
        );
        final summary = questions
            .map((q) {
              final optStr = q.options.isNotEmpty
                  ? '\n${q.options.asMap().entries.map((e) => '  ${String.fromCharCode(65 + e.key)}. ${e.value}').join('\n')}'
                  : '';
              return 'Q: ${q.question}$optStr\nAnswer: ${q.answer}\nExplanation: ${q.explanation}';
            })
            .join('\n\n---\n\n');

        StudyAiHistoryService().recordExamInteraction(
          type: 'exam_practice',
          topic: topic,
          prompt:
              'Generate $_questionCount $_questionType questions on: $topic (Level: $_difficulty)',
          responseText: summary,
          subjectName: _linkedSubjectName,
          questionCount: questions.length,
        );
      }
    }
  }

  void _selectMcqOption(ExamQuestionModel q, int optionIndex) {
    if (_userSelectedOptions.containsKey(q.id)) return; // Already answered

    HapticFeedback.selectionClick();
    setState(() {
      _userSelectedOptions[q.id] = optionIndex;
      _revealedAnswers.add(q.id);

      if (optionIndex == q.correctOptionIndex) {
        if (!_scoredQuestionIds.contains(q.id)) {
          _userScore++;
          _scoredQuestionIds.add(q.id);
        }
      }
    });
  }

  void _toggleReveal(String questionId) {
    HapticFeedback.lightImpact();
    setState(() {
      if (_revealedAnswers.contains(questionId)) {
        _revealedAnswers.remove(questionId);
      } else {
        _revealedAnswers.add(questionId);
      }
    });
  }

  void _markSelfScored(String questionId, bool correct) {
    if (_scoredQuestionIds.contains(questionId)) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _scoredQuestionIds.add(questionId);
      if (correct) _userScore++;
      _revealedAnswers.add(questionId);
    });
  }

  // ============================================================
  // MASTER NOTES GENERATION LOGIC (CLAUDE / CHATGPT STYLE)
  // ============================================================
  Future<void> _generateMasterNotes() async {
    String topic = _notesTopicController.text.trim();
    if (topic.isEmpty && _linkedTopic != null) {
      topic = _linkedTopic!.name;
    }
    if (topic.isEmpty && _linkedNote != null) {
      topic = _linkedNote!.title;
    }

    if (topic.isEmpty) {
      AppSnackbar.error(
        'Please enter a topic for comprehensive note generation',
      );
      return;
    }

    setState(() {
      _isGeneratingNotes = true;
      _generatedNotesContent = null;
      _generatedNotesTopic = topic;
    });

    HapticFeedback.mediumImpact();

    final notes = await StudyAiAssistantService().generateClaudeStyleNotes(
      topic: topic,
      subjectContext: _linkedSubjectName,
      chapterContext: _linkedChapterTitle,
      existingNotes: _linkedNote?.content,
      depth: _notesDepth,
    );

    if (mounted) {
      setState(() {
        _isGeneratingNotes = false;
        _generatedNotesContent = notes;
      });

      if (notes.startsWith('Error') || notes.startsWith('Could not')) {
        AppSnackbar.error('Failed to generate notes. Please retry.');
      } else {
        AppSnackbar.success('Master Study Notes generated successfully!');
        StudyAiHistoryService().recordExamInteraction(
          type: 'master_notes',
          topic: topic,
          prompt:
              'Generate comprehensive notes on: $topic (Style: $_notesDepth)',
          responseText: notes,
          subjectName: _linkedSubjectName,
        );
      }
    }
  }

  Future<void> _showAiHistorySheet() async {
    final result = await StudyAiHistoryBottomSheet.show(
      context,
      initialFilter: 'exam',
    );

    if (result != null && mounted) {
      if (result.entry.category == StudyAiCategory.masterNotes) {
        setState(() {
          _tabController.animateTo(1);
          final cleanTitle = result.entry.title.replaceFirst(
            '[Master Notes] ',
            '',
          );
          _notesTopicController.text = cleanTitle;
          _generatedNotesTopic = cleanTitle;
          _generatedNotesContent = result.aiResponse;
        });
        AppSnackbar.success('Restored Master Notes from AI History');
      } else {
        setState(() {
          _tabController.animateTo(0);
          final cleanTitle = result.entry.title.replaceFirst(
            RegExp(r'\[Practice Test.*?\]\s*'),
            '',
          );
          _examTopicController.text = cleanTitle;
          _generatedQuestions = [
            ExamQuestionModel(
              id: const Uuid().v4(),
              question: 'Saved Practice Set: $cleanTitle',
              type: 'short',
              answer: result.aiResponse,
              explanation: 'Restored from local SQLite device history.',
            ),
          ];
        });
        AppSnackbar.success('Restored Exam Test from AI History');
      }
    }
  }

  Future<void> _saveNotesToStudyBook() async {
    if (_generatedNotesContent == null || _generatedNotesContent!.isEmpty) {
      return;
    }

    final noteProvider = Provider.of<NoteProvider>(context, listen: false);
    final topic = _generatedNotesTopic ?? 'AI Study Notes';

    final newNote = NoteModel(
      id: const Uuid().v4(),
      title: topic,
      content: _generatedNotesContent!,
      subjectId: _linkedSubjectId,
      chapterTitle: _linkedChapterTitle ?? '',
      topicTitle: _linkedTopic?.name ?? '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      academicMeta: {
        'generator': 'Claude/ChatGPT Master AI Notes',
        'depth': _notesDepth,
      },
    );

    await noteProvider.addNote(newNote);
    if (mounted) {
      AppSnackbar.success('Saved "$topic" directly to StudyBook Notes!');
    }
  }

  void _openInNoteEditor() {
    if (_generatedNotesContent == null || _generatedNotesContent!.isEmpty) {
      return;
    }

    final topic = _generatedNotesTopic ?? 'AI Study Notes';
    final note = NoteModel(
      id: const Uuid().v4(),
      title: topic,
      content: _generatedNotesContent!,
      subjectId: _linkedSubjectId,
      chapterTitle: _linkedChapterTitle ?? '',
      topicTitle: _linkedTopic?.name ?? '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => NoteEditorScreen(note: note)));
  }

  Future<void> _exportNotesPdf() async {
    if (_generatedNotesContent == null || _generatedNotesContent!.isEmpty) {
      return;
    }

    final topic = _generatedNotesTopic ?? 'AI Study Notes';
    final note = NoteModel(
      id: const Uuid().v4(),
      title: topic,
      content: _generatedNotesContent!,
      subjectId: _linkedSubjectId,
      chapterTitle: _linkedChapterTitle ?? '',
      topicTitle: _linkedTopic?.name ?? '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await StudyNotePdfService.previewOrPrintPdf(
      context,
      note,
      subjectName: _linkedSubjectName,
    );
  }

  // ============================================================
  // CONTEXT PICKER BOTTOM SHEET
  // ============================================================
  void _showAttachContextSheet() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final libraryProvider = Provider.of<StudyLibraryProvider>(
      context,
      listen: false,
    );
    final noteProvider = Provider.of<NoteProvider>(context, listen: false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.sizeOf(context).height * 0.75,
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outline.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.link_rounded,
                        color: Color(0xFFF59E0B),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Link Syllabus Topic or Study Note',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // CLEAR ATTACHMENT OPTION
                    if (_linkedTopic != null || _linkedNote != null)
                      ListTile(
                        leading: const Icon(
                          Icons.close_rounded,
                          color: Colors.redAccent,
                        ),
                        title: const Text(
                          'Clear Linked Context',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onTap: () {
                          setState(() {
                            _linkedTopic = null;
                            _linkedSubjectId = null;
                            _linkedSubjectName = null;
                            _linkedChapterTitle = null;
                            _linkedNote = null;
                          });
                          Navigator.pop(ctx);
                        },
                      ),

                    // SECTION 1: SYLLABUS TOPICS
                    Text(
                      'SYLLABUS TOPICS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (libraryProvider.subjects.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No subjects added in Library yet.'),
                      )
                    else
                      ...libraryProvider.subjects.expand((subject) {
                        return subject.syllabusTree.expand((unit) {
                          return unit.chapters.expand((chapter) {
                            return chapter.topics.map((topic) {
                              final isSelected =
                                  _linkedTopic?.topicId == topic.topicId;
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                leading: Icon(
                                  Icons.topic_rounded,
                                  size: 18,
                                  color: isSelected
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                                title: Text(
                                  topic.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                                subtitle: Text(
                                  '${subject.name} • ${chapter.title}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.7),
                                  ),
                                ),
                                trailing: isSelected
                                    ? const Icon(
                                        Icons.check_circle_rounded,
                                        color: Colors.green,
                                        size: 20,
                                      )
                                    : null,
                                onTap: () {
                                  setState(() {
                                    _linkedTopic = topic;
                                    _linkedSubjectId = subject.id;
                                    _linkedSubjectName = subject.name;
                                    _linkedChapterTitle = chapter.title;
                                    _linkedNote = null;
                                    _examTopicController.text = topic.name;
                                    _notesTopicController.text = topic.name;
                                  });
                                  Navigator.pop(ctx);
                                },
                              );
                            });
                          });
                        });
                      }),

                    const SizedBox(height: 18),

                    // SECTION 2: SAVED STUDY NOTES
                    Text(
                      'YOUR STUDYBOOK NOTES',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (noteProvider.notes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No notes created yet.'),
                      )
                    else
                      ...noteProvider.notes.map((note) {
                        final isSelected = _linkedNote?.id == note.id;
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          leading: Icon(
                            note.noteType == 'canvas'
                                ? Icons.brush_rounded
                                : Icons.notes_rounded,
                            size: 18,
                            color: isSelected
                                ? const Color(0xFFF59E0B)
                                : colorScheme.onSurfaceVariant,
                          ),
                          title: Text(
                            note.title.isNotEmpty
                                ? note.title
                                : 'Untitled Note',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            note.content.isNotEmpty
                                ? note.content.replaceAll('\n', ' ')
                                : 'Academic digital sketch',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: Colors.green,
                                  size: 20,
                                )
                              : null,
                          onTap: () {
                            setState(() {
                              _linkedNote = note;
                              _linkedTopic = null;
                              _linkedSubjectId = note.subjectId;
                              _linkedChapterTitle = note.chapterTitle;
                              _examTopicController.text = note.title;
                              _notesTopicController.text = note.title;
                            });
                            Navigator.pop(ctx);
                          },
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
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
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // CURRICULUM CONTEXT ATTACHMENT DOCK
            _buildContextAttachmentBar(theme, colorScheme, isDark),

            // DUAL-MODE TAB SWITCHER (Practice Tests vs Master Notes)
            _buildModeTabBar(theme, colorScheme, isDark),

            // MAIN CONTENT TABS
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildExamPracticeTab(theme, colorScheme, isDark),
                  _buildMasterNotesTab(theme, colorScheme, isDark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // CONTEXT ATTACHMENT HEADER
  // ============================================================
  Widget _buildContextAttachmentBar(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final hasContext = _linkedTopic != null || _linkedNote != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surface.withValues(alpha: 0.6)
            : colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.hub_rounded,
            size: 18,
            color: hasContext
                ? const Color(0xFFF59E0B)
                : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: _showAttachContextSheet,
              child: hasContext
                  ? Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF59E0B,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(
                                0xFFF59E0B,
                              ).withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            _linkedTopic != null
                                ? 'TOPIC: ${_linkedTopic!.name}'
                                : 'NOTE: ${_linkedNote!.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ),
                        if (_linkedSubjectName != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '• ${_linkedSubjectName!}',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  : Text(
                      'Link Syllabus Topic or Study Note for High Precision AI',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.8,
                        ),
                      ),
                    ),
            ),
          ),
          InkWell(
            onTap: _showAiHistorySheet,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 14,
                    color: Color(0xFFF59E0B),
                  ),
                  SizedBox(width: 4),
                  Text(
                    'AI History',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: _showAttachContextSheet,
            icon: Icon(
              hasContext ? Icons.swap_horiz_rounded : Icons.add_link_rounded,
              size: 16,
              color: const Color(0xFFF59E0B),
            ),
            label: Text(
              hasContext ? 'Change' : 'Attach',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFFF59E0B),
              ),
            ),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB BAR
  // ============================================================
  Widget _buildModeTabBar(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      height: 42,
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: const Color(0xFFF59E0B),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: Colors.white,
        unselectedLabelColor: colorScheme.onSurfaceVariant,
        labelStyle: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 12.5,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        dividerColor: Colors.transparent,
        tabs: const [
          Tab(
            icon: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.quiz_rounded, size: 16),
                SizedBox(width: 7),
                Text('Exam & Test Practice'),
              ],
            ),
          ),
          Tab(
            icon: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.auto_stories_rounded, size: 16),
                SizedBox(width: 7),
                Text('AI Master Notes'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 1: EXAM & TEST PRACTICE (QUIZ ENGINE)
  // ============================================================
  Widget _buildExamPracticeTab(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // CONFIGURATION CARD
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surface : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.1),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.flash_on_rounded,
                      color: Color(0xFFF59E0B),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Practice Test Generator',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // TOPIC INPUT
              CustomTextField(
                controller: _examTopicController,
                label: 'Exam Topic or Concept',
                hint: 'e.g. Action Potentials, Thermodynamics, Contract Law...',
                prefixIcon: Icons.menu_book_rounded,
              ),
              const SizedBox(height: 14),

              // QUESTION TYPE SELECTOR
              Text(
                'QUESTION FORMAT',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChoiceChip(
                    'mcq',
                    '🔘 Multiple Choice (MCQ)',
                    _questionType,
                    (v) => setState(() => _questionType = v),
                  ),
                  _buildChoiceChip(
                    'short',
                    '📝 Short Answer Q&A',
                    _questionType,
                    (v) => setState(() => _questionType = v),
                  ),
                  _buildChoiceChip(
                    'one_word',
                    '⚡ One-Word / Fill Blank',
                    _questionType,
                    (v) => setState(() => _questionType = v),
                  ),
                  _buildChoiceChip(
                    'mixed',
                    '🎯 Mixed Mock Test',
                    _questionType,
                    (v) => setState(() => _questionType = v),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // DIFFICULTY & COUNT ROW
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DIFFICULTY LEVEL',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: isDark
                                ? colorScheme.surfaceContainerHighest
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colorScheme.outline.withValues(
                                alpha: 0.15,
                              ),
                            ),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _difficulty,
                              isExpanded: true,
                              icon: const Icon(Icons.arrow_drop_down_rounded),
                              items: const [
                                DropdownMenuItem(
                                  value: 'foundational',
                                  child: Text(
                                    'Foundational',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'exam_level',
                                  child: Text(
                                    'University Exam',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'advanced_clinical',
                                  child: Text(
                                    'Advanced / Clinical',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                              onChanged: (v) => setState(
                                () => _difficulty = v ?? 'exam_level',
                              ),
                            ),
                          ),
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
                          'QUESTIONS COUNT',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: isDark
                                ? colorScheme.surfaceContainerHighest
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colorScheme.outline.withValues(
                                alpha: 0.15,
                              ),
                            ),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: _questionCount,
                              isExpanded: true,
                              icon: const Icon(Icons.arrow_drop_down_rounded),
                              items: const [
                                DropdownMenuItem(
                                  value: 3,
                                  child: Text(
                                    '3 Questions',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 5,
                                  child: Text(
                                    '5 Questions',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 10,
                                  child: Text(
                                    '10 Questions',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _questionCount = v ?? 5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // GENERATE BUTTON
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isGeneratingExam ? null : _generateExam,
                  icon: _isGeneratingExam
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 20),
                  label: Text(
                    _isGeneratingExam
                        ? 'Analyzing Notes & Creating Questions...'
                        : 'Start Exam Practice Test',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // LOADING STATE
        if (_isGeneratingExam) ...[
          const SizedBox(height: 30),
          const Center(child: FuturisticLoadingIndicator()),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'StudyBook AI is extracting core exam concepts & crafting high-yield test items...',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 30),
        ],

        // LIVE QUIZ CARDS
        if (!_isGeneratingExam && _generatedQuestions.isNotEmpty) ...[
          // SCORE SUMMARY CARD
          _buildQuizScoreBanner(theme, colorScheme, isDark),
          const SizedBox(height: 14),

          // QUESTIONS LIST
          ..._generatedQuestions.asMap().entries.map((entry) {
            final index = entry.key;
            final question = entry.value;
            return _buildQuestionCard(
              index + 1,
              question,
              theme,
              colorScheme,
              isDark,
            );
          }),
        ],
      ],
    );
  }

  // ============================================================
  // QUIZ SCORE BANNER
  // ============================================================
  Widget _buildQuizScoreBanner(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final total = _generatedQuestions.length;
    final answered = _userSelectedOptions.length + _scoredQuestionIds.length;
    final pct = total > 0 ? ((_userScore / total) * 100).toInt() : 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Color(0xFFF59E0B),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '$_userScore',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Practice Test Score: $_userScore / $total',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    'Accuracy: $pct% • $answered of $total attempted',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          IconButton(
            tooltip: 'Retake Test',
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFFF59E0B)),
            onPressed: () {
              HapticFeedback.mediumImpact();
              setState(() {
                _userSelectedOptions.clear();
                _revealedAnswers.clear();
                _userScore = 0;
                _scoredQuestionIds.clear();
              });
              AppSnackbar.info(title: 'Test reset. Try again!');
            },
          ),
        ],
      ),
    );
  }

  // ============================================================
  // QUESTION CARD RENDERER
  // ============================================================
  Widget _buildQuestionCard(
    int number,
    ExamQuestionModel question,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final isRevealed = _revealedAnswers.contains(question.id);
    final userChoice = _userSelectedOptions[question.id];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TYPE & NUMBER BADGE
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _getTypeColor(question.type).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_getTypeLabel(question.type)} • Q$number',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: _getTypeColor(question.type),
                  ),
                ),
              ),
              if (question.type != 'mcq')
                GestureDetector(
                  onTap: () => _toggleReveal(question.id),
                  child: Text(
                    isRevealed ? 'Hide Answer' : 'Reveal Answer',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // QUESTION TEXT
          SelectableText(
            question.question,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),

          // CASE 1: MULTIPLE CHOICE OPTIONS
          if (question.type == 'mcq') ...[
            ...question.options.asMap().entries.map((optEntry) {
              final optIdx = optEntry.key;
              final optText = optEntry.value;
              final isChosen = userChoice == optIdx;
              final isCorrect = optIdx == question.correctOptionIndex;
              final hasAnswered = userChoice != null;

              Color borderCol = colorScheme.outline.withValues(alpha: 0.15);
              Color bgCol = isDark
                  ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
                  : const Color(0xFFF8FAFC);
              Color textCol = colorScheme.onSurface;

              if (hasAnswered) {
                if (isCorrect) {
                  borderCol = Colors.green;
                  bgCol = Colors.green.withValues(alpha: isDark ? 0.2 : 0.1);
                  textCol = Colors.green;
                } else if (isChosen) {
                  borderCol = Colors.redAccent;
                  bgCol = Colors.redAccent.withValues(
                    alpha: isDark ? 0.2 : 0.1,
                  );
                  textCol = Colors.redAccent;
                }
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: hasAnswered
                      ? null
                      : () => _selectMcqOption(question, optIdx),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: bgCol,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: borderCol,
                        width: isChosen || (hasAnswered && isCorrect) ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isChosen
                                ? (isCorrect ? Colors.green : Colors.redAccent)
                                : (hasAnswered && isCorrect
                                      ? Colors.green
                                      : Colors.transparent),
                            border: Border.all(
                              color: hasAnswered && isCorrect
                                  ? Colors.green
                                  : (isChosen
                                        ? Colors.transparent
                                        : colorScheme.outline.withValues(
                                            alpha: 0.4,
                                          )),
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              String.fromCharCode(65 + optIdx),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: (isChosen || (hasAnswered && isCorrect))
                                    ? Colors.white
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            optText,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isChosen || (hasAnswered && isCorrect)
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: textCol,
                            ),
                          ),
                        ),
                        if (hasAnswered && isCorrect)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Colors.green,
                            size: 18,
                          ),
                        if (hasAnswered && isChosen && !isCorrect)
                          const Icon(
                            Icons.cancel_rounded,
                            color: Colors.redAccent,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],

          // CASE 2: SHORT ANSWER OR ONE-WORD DISPLAY
          if (question.type != 'mcq' && isRevealed) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(
                  0xFFF59E0B,
                ).withValues(alpha: isDark ? 0.15 : 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: Color(0xFFF59E0B),
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        question.type == 'one_word'
                            ? 'Target Term:'
                            : 'Model Answer & Key Points:',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11.5,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    question.answer,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // SELF-SCORING BUTTONS
            if (!_scoredQuestionIds.contains(question.id)) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Self-Check: ',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _markSelfScored(question.id, false),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: Colors.redAccent,
                    ),
                    label: const Text(
                      'Missed',
                      style: TextStyle(color: Colors.redAccent, fontSize: 11),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _markSelfScored(question.id, true),
                    icon: const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'Got it Right (+1)',
                      style: TextStyle(fontSize: 11, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ],
              ),
            ],
          ],

          // EXPLANATION / RATIONALE (WHEN REVEALED)
          if (isRevealed && question.explanation.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_rounded,
                    size: 15,
                    color: Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SelectableText(
                      question.explanation,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.9,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // TAB 2: CLAUDE/CHATGPT STYLE MASTER NOTES GENERATOR
  // ============================================================
  Widget _buildMasterNotesTab(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // CONFIGURATION CARD
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surface : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.1),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: Color(0xFF8B5CF6),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Claude & ChatGPT-Grade Topic Notes',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // TOPIC INPUT
              CustomTextField(
                controller: _notesTopicController,
                label: 'Topic to Generate Notes On',
                hint:
                    'e.g. Renin-Angiotensin System, Quantum Mechanics, Machine Learning...',
                prefixIcon: Icons.edit_note_rounded,
              ),
              const SizedBox(height: 14),

              // DEPTH STYLE CHIPS
              Text(
                'NOTE DEPTH & FORMATTING STYLE',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChoiceChip(
                    'comprehensive',
                    '📚 Comprehensive Lecture Notes',
                    _notesDepth,
                    (v) => setState(() => _notesDepth = v),
                  ),
                  _buildChoiceChip(
                    'high_yield_revision',
                    '⚡ High-Yield Revision Sheet',
                    _notesDepth,
                    (v) => setState(() => _notesDepth = v),
                  ),
                  _buildChoiceChip(
                    'clinical_case_study',
                    '🏥 Clinical / Real-World Scenarios',
                    _notesDepth,
                    (v) => setState(() => _notesDepth = v),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // GENERATE BUTTON
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isGeneratingNotes ? null : _generateMasterNotes,
                  icon: _isGeneratingNotes
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_stories_rounded, size: 20),
                  label: Text(
                    _isGeneratingNotes
                        ? 'Synthesizing Publication-Grade Notes...'
                        : 'Generate Academic Notes',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // LOADING STATE
        if (_isGeneratingNotes) ...[
          const SizedBox(height: 30),
          const Center(child: FuturisticLoadingIndicator()),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Structuring core mechanisms, comparison tables, mnemonics & exam checklists...',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 30),
        ],

        // GENERATED NOTES DISPLAY
        if (!_isGeneratingNotes &&
            _generatedNotesContent != null &&
            _generatedNotesContent!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? colorScheme.surface : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.1),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ACTION HEADER
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Colors.green,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _generatedNotesTopic ?? 'Study Notes',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Copy to Clipboard',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _generatedNotesContent!),
                        );
                        AppSnackbar.success('Notes copied to clipboard!');
                      },
                    ),
                  ],
                ),
                const Divider(height: 18),

                // QUICK ACTION BUTTONS (Save as Note, Open in Editor, PDF)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _saveNotesToStudyBook,
                      icon: const Icon(Icons.bookmark_add_rounded, size: 16),
                      label: const Text(
                        'Save to StudyBook',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openInNoteEditor,
                      icon: const Icon(Icons.edit_note_rounded, size: 16),
                      label: const Text(
                        'Open in Editor',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _exportNotesPdf,
                      icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                      label: const Text(
                        'Export PDF',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // TEXT CONTENT
                SelectableText(
                  _generatedNotesContent!,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.92)
                        : const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================
  Widget _buildChoiceChip(
    String key,
    String label,
    String selectedKey,
    ValueChanged<String> onSelected,
  ) {
    final isSelected = selectedKey == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? Colors.white : null,
        ),
      ),
      selected: isSelected,
      onSelected: (_) => onSelected(key),
      selectedColor: const Color(0xFFF59E0B),
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  Color _getTypeColor(String type) {
    switch (type) {
      case 'mcq':
        return const Color(0xFF3B82F6);
      case 'short':
        return const Color(0xFF8B5CF6);
      case 'one_word':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF10B981);
    }
  }

  String _getTypeLabel(String type) {
    switch (type) {
      case 'mcq':
        return 'Multiple Choice';
      case 'short':
        return 'Short Answer Q&A';
      case 'one_word':
        return 'Rapid Recall';
      default:
        return 'Exam Item';
    }
  }
}
