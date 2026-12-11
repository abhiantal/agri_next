// lib/features/diary/screens_widgets/diary_entry_screen.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import '../../../../media_utility/media_display.dart';
import '../../../../media_utility/media_picker.dart';
import '../../../../media_utility/universal_media_service.dart';
import '../../../../../widgets/custom_text_field.dart';
import 'package:time_chart/ai_services/features/personal/diary_ai_service.dart';
import '../providers/diary_provider.dart';
import '../models/diary_entry_model.dart';
import '../bottom_sheets/diary_summary_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart';
import 'package:time_chart/core/theme/app_layout.dart';

// Import other feature repositories
import '../../task_model/long_goal/repositories/long_goals_repository.dart';
import '../../task_model/day_tasks/repositories/day_task_repository.dart';
import '../../task_model/week_task/repositories/week_task_repository.dart';
import '../../bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';
import '../../../../../subscription/services/entitlement_guard.dart';

class DiaryEntryScreen extends StatefulWidget {
  final DateTime? selectedDate;
  final DiaryEntryModel? entry;

  const DiaryEntryScreen({super.key, this.selectedDate, this.entry});

  @override
  State<DiaryEntryScreen> createState() => _DiaryEntryScreenState();
}

class _DiaryEntryScreenState extends State<DiaryEntryScreen>
    with SingleTickerProviderStateMixin {
  // Controllers
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _keyLearningsController = TextEditingController();
  final _challengesController = TextEditingController();
  final _mediaService = UniversalMediaService();
  final _scrollController = ScrollController();

  // State variables
  late DateTime _entryDate;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  List<DiaryQnA> _questions = [];
  DiaryMood? _mood;
  String? _generatedSummary;
  bool _isLoading = false;
  bool _isGeneratingQuestions = false;
  bool _questionsFromAi = false;
  int _questionRefreshSeed = 0;
  final Set<int> _refreshingQuestionIndices = {};

  // Media management
  final List<EnhancedMediaFile> _selectedMedia = [];
  final List<EnhancedMediaFile> _existingMedia = [];
  final bool _isUploadingMedia = false;
  final double _uploadProgress = 0.0;

  // UI state
  bool _showScrollToTop = false;

  // Question answer controllers map
  final Map<int, TextEditingController> _answerControllers = {};

  // Linked Items State
  List<Map<String, dynamic>> _allGoals = [];
  List<Map<String, dynamic>> _allDayTasks = [];
  List<Map<String, dynamic>> _allWeeklyTasks = [];
  List<Map<String, dynamic>> _allBucketItems = [];

  final Set<String> _selectedGoalIds = {};
  final Set<String> _selectedDayTaskIds = {};
  final Set<String> _selectedWeeklyTaskIds = {};
  final Set<String> _selectedBucketItemIds = {};

  bool _isLoadingLinkedItems = true;

  @override
  void initState() {
    super.initState();
    logI('📖 Initializing DiaryEntryScreen');

    if (widget.entry != null) {
      _entryDate = widget.entry!.entryDate;
      _titleController.text = widget.entry!.title ?? '';
      if (widget.entry!.content != null) {
        _contentController.text = widget.entry!.content!.feedbackText;
        _keyLearningsController.text = widget.entry!.content!.keyLearnings.join(
          '\n',
        );
        _challengesController.text = widget.entry!.content!.challengesFaced
            .join('\n');
      }
      _mood = widget.entry!.mood;
      _questions = List.from(widget.entry!.shotQna ?? []);
      for (int i = 0; i < _questions.length; i++) {
        _answerControllers[i] = TextEditingController(
          text: _questions[i].answer,
        );
      }
      if (widget.entry!.attachments != null) {
        _existingMedia.addAll(
          widget.entry!.attachments!.map((e) => e.toMediaFile()),
        );
      }
      _generatedSummary = widget.entry!.aiSummary;

      if (widget.entry!.linkedItems != null) {
        _selectedGoalIds.addAll(
          widget.entry!.linkedItems!.longGoals.map((g) => g.id),
        );
        _selectedDayTaskIds.addAll(
          widget.entry!.linkedItems!.dayTasks.map((t) => t.id),
        );
        _selectedWeeklyTaskIds.addAll(
          widget.entry!.linkedItems!.weeklyTasks.map((t) => t.id),
        );
        _selectedBucketItemIds.addAll(
          widget.entry!.linkedItems!.bucketItems.map((b) => b.id),
        );
      }
    } else {
      _entryDate = widget.selectedDate ?? DateTime.now();
    }

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );
    _animationController.forward();

    _scrollController.addListener(_onScroll);

    logD(
      'Loading fresh reflection questions for date: ${_entryDate.toIso8601String()}',
    );
    if (widget.entry == null) {
      final initialSeed = DiaryAIService.nextVariationSeed();
      final instantQna = DiaryAIService.getRefreshedInstantQuestions(
        date: _entryDate,
        variation: initialSeed,
        count: 5,
        excludeRecent: true,
      );
      DiaryAIService.recordShownQuestions(instantQna.map((q) => q.question));
      _questions = List.from(instantQna);
      for (int i = 0; i < instantQna.length; i++) {
        _answerControllers[i] = TextEditingController(
          text: instantQna[i].answer,
        );
      }
    }
    _loadLinkedItems();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _animationController.value = 1.0;
    }
  }

  User? get _tryCurrentUser {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadLinkedItems() async {
    try {
      final user = _tryCurrentUser;
      if (user == null) {
        if (mounted) setState(() => _isLoadingLinkedItems = false);
        return;
      }
      final userId = user.id;

      // Parallelize queries to load linked items 4x faster
      final results = await Future.wait([
        _fetchUserGoals(userId),
        _fetchUserTasks(userId),
        _fetchWeeklyTasks(userId),
        _fetchBucketItems(userId),
      ]);
      final goals = results[0];
      final dayTasks = results[1];
      final weeklyTasks = results[2];
      final buckets = results[3];

      // Ensure any already-linked items from existing entry are available in selectable lists
      if (widget.entry?.linkedItems != null) {
        for (final b in widget.entry!.linkedItems!.bucketItems) {
          if (!buckets.any((e) => e['id'] == b.id)) {
            buckets.add({'id': b.id, 'title': b.title ?? 'Bucket Item'});
          }
        }
        for (final g in widget.entry!.linkedItems!.longGoals) {
          if (!goals.any((e) => e['id'] == g.id)) {
            goals.add({'id': g.id, 'title': g.title ?? 'Goal'});
          }
        }
        for (final t in widget.entry!.linkedItems!.dayTasks) {
          if (!dayTasks.any((e) => e['id'] == t.id)) {
            dayTasks.add({'id': t.id, 'title': t.title ?? 'Day Task'});
          }
        }
        for (final w in widget.entry!.linkedItems!.weeklyTasks) {
          if (!weeklyTasks.any((e) => e['id'] == w.id)) {
            weeklyTasks.add({'id': w.id, 'title': w.title ?? 'Weekly Task'});
          }
        }
      }

      if (mounted) {
        setState(() {
          _allGoals = goals;
          _allDayTasks = dayTasks;
          _allWeeklyTasks = weeklyTasks;
          _allBucketItems = buckets;
          _isLoadingLinkedItems = false;
        });

        // Automatically upgrade initial instant questions with personalized AI prompts
        if (widget.entry == null && !_isGeneratingQuestions) {
          unawaited(_generateQuestions(isAutoInitialLoad: true));
        }
      }
    } catch (e) {
      logE('Error loading linked items', error: e);
      if (mounted) setState(() => _isLoadingLinkedItems = false);
    }
  }

  void _onScroll() {
    final showButton = _scrollController.offset > 200;
    if (showButton != _showScrollToTop) {
      setState(() => _showScrollToTop = showButton);
    }
  }

  // ============================================================
  // 📸 MEDIA PICKER METHODS
  // ============================================================
  Future<void> _pickMedia() async {
    try {
      final ent = EntitlementGuard.getEntitlements(context);
      final currentMediaCount = _selectedMedia.length + _existingMedia.length;

      if (!EntitlementGuard.canAccessDiaryMedia(
        context: context,
        currentMediaCount: currentMediaCount,
      )) {
        return;
      }

      final canVideoAudio = ent.canDiaryAttachVideoAndAudio;

      final config = MediaPickerConfig(
        allowCamera: true,
        allowGallery: true,
        allowImage: true,
        allowVideo: canVideoAudio,
        allowAudio: canVideoAudio,
        allowDocument: false,
        autoCompress: true,
        imageQuality: 70,
        maxFileSizeMB: 30,
      );

      final pickedFile = await EnhancedMediaPicker.pickMedia(
        context,
        config: config,
      );

      if (pickedFile != null && mounted) {
        final mediaFile = EnhancedMediaFile.fromFile(
          file: File(pickedFile.path),
          id: 'temp_${DateTime.now().millisecondsSinceEpoch}',
        );

        if (!EntitlementGuard.canAccessDiaryMedia(
          context: context,
          currentMediaCount: currentMediaCount,
          type: mediaFile.type,
        )) {
          return;
        }

        setState(() {
          _selectedMedia.add(mediaFile);
        });

        HapticFeedback.lightImpact();
        AppSnackbar.success(
          'Media Added',
          description: 'File added successfully',
        );
      }
    } catch (e) {
      logE('Error picking media', error: e);
      AppSnackbar.error('Failed to pick media');
    }
  }

  void _removeMedia(String mediaId) {
    setState(() {
      _selectedMedia.removeWhere((m) => m.id == mediaId);
      _existingMedia.removeWhere((m) => m.id == mediaId);
    });
    HapticFeedback.mediumImpact();
    AppSnackbar.info(title: 'Media removed');
  }

  Future<void> _attachStudyNote() async {
    try {
      final note = await StudyNotePickerBottomSheet.show(context);
      if (mounted &&
          note != null &&
          note.documentUrl != null &&
          note.documentUrl!.isNotEmpty) {
        final mediaFile = EnhancedMediaFile.fromUrl(
          id: 'note_${note.id}',
          url: note.documentUrl!,
        );
        setState(() {
          _selectedMedia.add(mediaFile);
        });
        AppSnackbar.success('Study Note Attached');
      }
    } catch (e) {
      logE('Error attaching study note to diary', error: e);
    }
  }

  // ============================================================
  // 📌 GENERATE & REFRESH QUESTIONS
  // ============================================================
  void _applyRefreshedQuestions(
    List<DiaryQnA> nextQuestions, {
    required bool preserveAnswered,
    required bool fromAi,
  }) {
    if (!mounted || nextQuestions.isEmpty) return;

    final updated = List<DiaryQnA>.from(nextQuestions);
    if (preserveAnswered && _questions.isNotEmpty) {
      final usedTexts = <String>{};
      for (int i = 0; i < _questions.length && i < updated.length; i++) {
        final typed = _answerControllers[i]?.text.trim() ?? '';
        final currentAns = _questions[i].answer.trim();
        final hasAnswer = typed.isNotEmpty || currentAns.isNotEmpty;
        if (hasAnswer) {
          final preserved = DiaryQnA(
            qnaNumber: '${i + 1}',
            type: _questions[i].type,
            question: _questions[i].question,
            options: _questions[i].options,
            answer: currentAns.isNotEmpty ? _questions[i].answer : typed,
          );
          updated[i] = preserved;
          usedTexts.add(preserved.question.toLowerCase());
        }
      }
      for (int i = 0; i < updated.length; i++) {
        if (updated[i].isAnswered) continue;
        if (usedTexts.contains(updated[i].question.toLowerCase())) {
          final alt = nextQuestions.firstWhere(
            (cand) => !usedTexts.contains(cand.question.toLowerCase()),
            orElse: () => updated[i],
          );
          updated[i] = DiaryQnA(
            qnaNumber: '${i + 1}',
            type: alt.type,
            question: alt.question,
            options: alt.options,
            answer: '',
          );
        }
        usedTexts.add(updated[i].question.toLowerCase());
      }
    }

    setState(() {
      _questions = updated;
      _questionsFromAi = fromAi;
      for (int i = 0; i < updated.length; i++) {
        final existing = _answerControllers[i];
        if (existing != null) {
          if (existing.text != updated[i].answer) {
            existing.text = updated[i].answer;
          }
        } else {
          _answerControllers[i] = TextEditingController(
            text: updated[i].answer,
          );
        }
      }
      final staleKeys = _answerControllers.keys
          .where((k) => k >= updated.length)
          .toList();
      for (final k in staleKeys) {
        _answerControllers.remove(k)?.dispose();
      }
    });
  }

  Future<void> _generateQuestions({
    bool isAutoInitialLoad = false,
    bool replaceAll = false,
  }) async {
    if (_isGeneratingQuestions) return;
    if (!EntitlementGuard.canUseAiDiaryQuestions(context: context)) {
      return;
    }

    final existingTexts = (isAutoInitialLoad && !replaceAll)
        ? DiaryAIService.recentSessionQuestions
        : _questions
              .map((q) => q.question.trim())
              .where((q) => q.isNotEmpty)
              .toList();
    final seed = DiaryAIService.nextVariationSeed() + (++_questionRefreshSeed);

    final user = _tryCurrentUser;
    if (user == null) {
      if (!isAutoInitialLoad && mounted) {
        final refreshed = DiaryAIService.getRefreshedInstantQuestions(
          date: _entryDate,
          variation: seed,
          count: _questions.isNotEmpty ? _questions.length : 5,
          linkedGoals: _allGoals,
          linkedTasks: _allDayTasks,
          excludeQuestions: existingTexts,
          excludeRecent: true,
        );
        DiaryAIService.recordShownQuestions(refreshed.map((q) => q.question));
        _applyRefreshedQuestions(
          refreshed,
          preserveAnswered: false,
          fromAi: false,
        );
        HapticFeedback.selectionClick();
        AppSnackbar.success('Refreshed all reflection questions ✨');
      }
      return;
    }

    final userId = user.id;
    final aiService = DiaryAIService();
    List<Map<String, dynamic>>? previousEntriesContext;
    try {
      final diaryProvider = context.read<DiaryProvider>();
      if (diaryProvider.entries.isNotEmpty) {
        previousEntriesContext = diaryProvider.entries
            .take(3)
            .map((e) => {'mood': e.mood?.toJson(), 'title': e.title})
            .toList();
      }
    } catch (_) {}

    if (!isAutoInitialLoad) {
      HapticFeedback.selectionClick();
    }
    setState(() => _isGeneratingQuestions = true);

    try {
      final linkedGoals = _allGoals.isNotEmpty
          ? _allGoals
          : await _fetchUserGoals(userId);
      final linkedTasks = _allDayTasks.isNotEmpty
          ? _allDayTasks
          : await _fetchUserTasks(userId);

      logI(
        '🤖 Starting AI question generation (auto=$isAutoInitialLoad, replaceAll=$replaceAll, seed=$seed)...',
      );
      final questionsMap = await aiService.generateDailyQuestions(
        userId: userId,
        linkedGoals: linkedGoals,
        linkedTasks: linkedTasks,
        previousEntries: previousEntriesContext,
        entryDate: _entryDate,
        showLoadingIndicator: false,
        forceRefresh: !isAutoInitialLoad || replaceAll,
        refreshSeed: seed,
        excludeQuestions: existingTexts,
      );

      final questions = questionsMap.map((q) {
        return DiaryQnA(
          qnaNumber: q['qna_number'] ?? '0',
          type: q['type'] ?? 'short_answer',
          question: q['question'] ?? '',
          options: q['options'],
          answer: q['answer'] ?? '',
        );
      }).toList();

      if (mounted && questions.isNotEmpty) {
        final hasLinkedContext =
            linkedGoals.isNotEmpty || linkedTasks.isNotEmpty;
        final shouldApply =
            !isAutoInitialLoad ||
            replaceAll ||
            _questions.isEmpty ||
            aiService.lastQuestionsUsedAi ||
            hasLinkedContext;
        if (shouldApply) {
          _applyRefreshedQuestions(
            questions,
            preserveAnswered: isAutoInitialLoad && !replaceAll,
            fromAi: aiService.lastQuestionsUsedAi,
          );
        }
        if (mounted) {
          setState(() => _isGeneratingQuestions = false);
        }
        if (!isAutoInitialLoad) {
          AppSnackbar.success('Refreshed all reflection questions ✨');
        }
        logI(
          '✅ Loaded ${questions.length} diary questions '
          '(ai=${aiService.lastQuestionsUsedAi}, applied=$shouldApply)',
        );
      } else if (mounted) {
        setState(() => _isGeneratingQuestions = false);
      }
    } catch (e) {
      logW(
        '⚠️ Non-fatal issue generating questions, rotating smart prompts: $e',
      );
      if (mounted) {
        final fallback = DiaryAIService.getRefreshedInstantQuestions(
          date: _entryDate,
          variation: seed,
          count: _questions.isNotEmpty ? _questions.length : 5,
          linkedGoals: _allGoals,
          linkedTasks: _allDayTasks,
          excludeQuestions: existingTexts,
          excludeRecent: true,
        );
        DiaryAIService.recordShownQuestions(fallback.map((q) => q.question));
        _applyRefreshedQuestions(
          fallback,
          preserveAnswered: isAutoInitialLoad && !replaceAll,
          fromAi: false,
        );
        setState(() => _isGeneratingQuestions = false);
        if (!isAutoInitialLoad) {
          AppSnackbar.success('Refreshed all reflection questions ✨');
        }
      }
    }
  }

  Future<void> _refreshSingleQuestion(int index) async {
    if (index < 0 || index >= _questions.length) return;
    if (_refreshingQuestionIndices.contains(index)) return;

    HapticFeedback.selectionClick();
    setState(() => _refreshingQuestionIndices.add(index));

    try {
      final current = _questions[index];
      final existingTexts = _questions
          .map((q) => q.question.trim())
          .where((q) => q.isNotEmpty)
          .toList();
      final user = _tryCurrentUser;

      DiaryQnA replacement;
      if (user != null) {
        final aiService = DiaryAIService();
        replacement = await aiService.generateSingleReplacementQuestion(
          userId: user.id,
          currentQuestion: current,
          slotNumber: index + 1,
          entryDate: _entryDate,
          linkedGoals: _allGoals,
          linkedTasks: _allDayTasks,
          excludeQuestions: existingTexts,
        );
      } else {
        final seed = ++_questionRefreshSeed;
        final pool = DiaryAIService.getRefreshedInstantQuestions(
          date: _entryDate,
          variation: seed,
          count: 6,
          linkedGoals: _allGoals,
          linkedTasks: _allDayTasks,
          excludeQuestions: existingTexts,
        );
        final pick = pool.firstWhere(
          (q) => q.isMCQ == current.isMCQ,
          orElse: () => pool.first,
        );
        replacement = DiaryQnA(
          qnaNumber: '${index + 1}',
          type: pick.type,
          question: pick.question,
          options: pick.options,
          answer: '',
        );
      }

      if (!mounted || index >= _questions.length) return;
      setState(() {
        _questions[index] = replacement;
        _answerControllers[index]?.text = '';
        _refreshingQuestionIndices.remove(index);
      });
    } catch (e) {
      logW('Error swapping single question at $index: $e');
      if (mounted) {
        setState(() => _refreshingQuestionIndices.remove(index));
      }
    }
  }

  // ============================================================
  // 💾 SAVE ENTRY
  // ============================================================
  Future<void> _saveEntry() async {
    if (_isLoading) return;
    final user = _tryCurrentUser;
    if (user == null) {
      AppSnackbar.error('Please sign in to save entry');
      return;
    }

    // Update questions with current answers from controllers
    for (int i = 0; i < _questions.length; i++) {
      if (_answerControllers.containsKey(i)) {
        _questions[i] = DiaryQnA(
          qnaNumber: _questions[i].qnaNumber,
          type: _questions[i].type,
          question: _questions[i].question,
          options: _questions[i].options,
          answer: _answerControllers[i]!.text,
        );
      }
    }

    if (_contentController.text.trim().isEmpty &&
        _keyLearningsController.text.trim().isEmpty &&
        _challengesController.text.trim().isEmpty &&
        _questions.every((q) => q.answer.trim().isEmpty) &&
        _selectedMedia.isEmpty &&
        _existingMedia.isEmpty) {
      logW('⚠️ No content provided for entry');
      AppSnackbar.warning(
        'Please add some content, answer questions, or attach media',
      );
      return;
    }

    final diaryProvider = context.read<DiaryProvider>();
    final isUpdate = widget.entry != null;

    if (!isUpdate) {
      final now = DateTime.now();
      final currentMonthCount = diaryProvider.entries
          .where(
            (e) =>
                e.entryDate.year == now.year && e.entryDate.month == now.month,
          )
          .length;
      if (!EntitlementGuard.canAccessDiary(
        context: context,
        currentMonthEntryCount: currentMonthCount,
      )) {
        return;
      }
    }

    setState(() => _isLoading = true);

    // Capture everything needed for the background task before popping and disposing
    final aiService = DiaryAIService();
    final hasAiVoiceAccess = EntitlementGuard.getEntitlements(
      context,
    ).hasDiaryAiInsights;
    final title = _titleController.text.trim();
    final feedbackText = _contentController.text.trim();
    final keyLearnings = _keyLearningsController.text
        .trim()
        .split('\n')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    final challengesFaced = _challengesController.text
        .trim()
        .split('\n')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    final mood = _mood;
    final entryQuestions = List<DiaryQnA>.from(_questions);
    final entryId = widget.entry?.id ?? const Uuid().v4();
    final entryDate = _entryDate;
    final existingEntry = widget.entry;

    final allGoals = List<Map<String, dynamic>>.from(_allGoals);
    final allDayTasks = List<Map<String, dynamic>>.from(_allDayTasks);
    final allWeeklyTasks = List<Map<String, dynamic>>.from(_allWeeklyTasks);
    final allBucketItems = List<Map<String, dynamic>>.from(_allBucketItems);
    final selGoalIds = Set<String>.from(_selectedGoalIds);
    final selDayTaskIds = Set<String>.from(_selectedDayTaskIds);
    final selWeeklyTaskIds = Set<String>.from(_selectedWeeklyTaskIds);
    final selBucketIds = Set<String>.from(_selectedBucketItemIds);

    final selMedia = List<EnhancedMediaFile>.from(_selectedMedia);
    final exMedia = List<EnhancedMediaFile>.from(_existingMedia);

    if (mounted) {
      logI('✅ Optimistic UI: Diary entry pop');
      if (GoRouter.maybeOf(context) != null) {
        context.pop(true);
      } else {
        Navigator.of(context).maybePop(true);
      }
    }

    unawaited(
      (() async {
        try {
          logI('💾 Saving diary entry...');

          List<DiaryAttachment> allAttachments = [];
          allAttachments.addAll(
            exMedia.map((m) => DiaryAttachment.fromMediaFile(m)),
          );

          // Predict storage paths for new local media files immediately
          final localMediaFiles = selMedia.where((m) => m.isLocal).toList();
          final List<MapEntry<File, String>> uploadPairs = [];

          if (localMediaFiles.isNotEmpty) {
            final predictions = await Future.wait(
              localMediaFiles.map((m) async {
                final file = File(m.url);
                final path = await _mediaService.predictStoragePath(
                  file: file,
                  bucket: MediaBucket.diaryMedia,
                  customPath: entryId,
                );
                return MapEntry(file, MapEntry(m, path));
              }),
            );
            for (final p in predictions) {
              final file = p.key;
              final media = p.value.key;
              final path = p.value.value;
              _mediaService.primeLocalCache(path, file.path);
              uploadPairs.add(MapEntry(file, path));
              allAttachments.add(
                DiaryAttachment(
                  type: _mediaTypeToString(media.type),
                  url: path,
                ),
              );
            }
          }

          // Also include any pre-uploaded/remote media files (e.g. attached study note canonical PDFs)
          final remoteMediaFiles = selMedia.where((m) => !m.isLocal).toList();
          for (final m in remoteMediaFiles) {
            allAttachments.add(
              DiaryAttachment(type: _mediaTypeToString(m.type), url: m.url),
            );
          }

          DiaryEntryModel? savedEntry;
          bool success = false;

          final linkedItems = DiaryLinkedItems(
            longGoals: selGoalIds.map((id) {
              final found = allGoals.cast<Map<String, dynamic>?>().firstWhere(
                (e) => e?['id']?.toString() == id,
                orElse: () => null,
              );
              final existingTitle = existingEntry?.linkedItems?.longGoals
                  .cast<LinkedItem?>()
                  .firstWhere((g) => g?.id == id, orElse: () => null)
                  ?.title;
              return LinkedItem(
                id: id,
                title: found?['title']?.toString() ?? existingTitle,
              );
            }).toList(),
            dayTasks: selDayTaskIds.map((id) {
              final found = allDayTasks
                  .cast<Map<String, dynamic>?>()
                  .firstWhere(
                    (e) => e?['id']?.toString() == id,
                    orElse: () => null,
                  );
              final existingTitle = existingEntry?.linkedItems?.dayTasks
                  .cast<LinkedItem?>()
                  .firstWhere((t) => t?.id == id, orElse: () => null)
                  ?.title;
              return LinkedItem(
                id: id,
                title: found?['title']?.toString() ?? existingTitle,
              );
            }).toList(),
            weeklyTasks: selWeeklyTaskIds.map((id) {
              final found = allWeeklyTasks
                  .cast<Map<String, dynamic>?>()
                  .firstWhere(
                    (e) => e?['id']?.toString() == id,
                    orElse: () => null,
                  );
              final existingTitle = existingEntry?.linkedItems?.weeklyTasks
                  .cast<LinkedItem?>()
                  .firstWhere((t) => t?.id == id, orElse: () => null)
                  ?.title;
              return LinkedItem(
                id: id,
                title: found?['title']?.toString() ?? existingTitle,
              );
            }).toList(),
            bucketItems: selBucketIds.map((id) {
              final found = allBucketItems
                  .cast<Map<String, dynamic>?>()
                  .firstWhere(
                    (e) => e?['id']?.toString() == id,
                    orElse: () => null,
                  );
              final existingTitle = existingEntry?.linkedItems?.bucketItems
                  .cast<LinkedItem?>()
                  .firstWhere((b) => b?.id == id, orElse: () => null)
                  ?.title;
              return LinkedItem(
                id: id,
                title: found?['title']?.toString() ?? existingTitle,
              );
            }).toList(),
          );

          final content = DiaryContent(
            feedbackText: feedbackText,
            keyLearnings: keyLearnings,
            challengesFaced: challengesFaced,
          );

          if (isUpdate && existingEntry != null) {
            success = await diaryProvider.updateEntry(
              entryId: entryId,
              title: title,
              content: content,
              mood: mood,
              shotQna: entryQuestions,
              attachments: allAttachments,
              linkedItems: linkedItems,
            );
            if (success) {
              try {
                savedEntry = diaryProvider.entries.firstWhere(
                  (e) => e.id == entryId,
                );
              } catch (_) {
                savedEntry = existingEntry;
              }
            }
          } else {
            savedEntry = await diaryProvider.createEntry(
              id: entryId,
              entryDate: entryDate,
              title: title,
              content: content,
              mood: mood,
              shotQna: entryQuestions,
              attachments: allAttachments,
              linkedItems: linkedItems,
            );
            success = savedEntry != null;
          }

          if (success && savedEntry != null) {
            logI('✅ Diary entry background save complete!');

            // Upload any pending media in background
            if (uploadPairs.isNotEmpty) {
              for (final pair in uploadPairs) {
                unawaited(
                  _mediaService.uploadSingle(
                    file: pair.key,
                    bucket: MediaBucket.diaryMedia,
                    exactStoragePath: pair.value,
                  ),
                );
              }
            }
            // Background AI Advanced Insights generation with retry (Ultimate Elite / Creator VIP only)
            if (hasAiVoiceAccess) {
              unawaited(
                (() async {
                  try {
                    logI(
                      '🤖 Starting background advanced AI insights generation...',
                    );
                    final user = _tryCurrentUser;
                    if (user == null) return;

                    final contentText =
                        savedEntry?.content?.feedbackText ?? feedbackText;
                    if (contentText.trim().isEmpty) return;

                    final goalsContext = allGoals
                        .where((e) => selGoalIds.contains(e['id'].toString()))
                        .toList();
                    final tasksContext = allDayTasks
                        .where(
                          (e) => selDayTaskIds.contains(e['id'].toString()),
                        )
                        .toList();
                    final recentEntries = diaryProvider.entries
                        .take(10)
                        .toList();

                    Map<String, dynamic>? moodMap = savedEntry?.mood?.toJson();
                    List<Map<String, dynamic>>? qnaList = savedEntry?.shotQna
                        ?.map((q) => q.toJson())
                        .toList();

                    DiaryInsights? insights;
                    try {
                      insights = await aiService.generateAdvancedInsights(
                        userId: user.id,
                        entryId: savedEntry!.id,
                        content: contentText,
                        title: savedEntry.title,
                        mood: moodMap,
                        qnaAnswers: qnaList,
                        linkedGoals: goalsContext,
                        linkedTasks: tasksContext,
                        recentEntries: recentEntries,
                        showLoadingIndicator: false,
                      );
                    } catch (e) {
                      logW(
                        '⚠️ AI insights generation attempt 1 failed: $e. Retrying once...',
                      );
                      try {
                        insights = await aiService.generateAdvancedInsights(
                          userId: user.id,
                          entryId: savedEntry!.id,
                          content: contentText,
                          title: savedEntry.title,
                          mood: moodMap,
                          qnaAnswers: qnaList,
                          linkedGoals: goalsContext,
                          linkedTasks: tasksContext,
                          recentEntries: recentEntries,
                          showLoadingIndicator: false,
                        );
                      } catch (retryErr) {
                        logW(
                          '❌ AI insights generation retry also failed: $retryErr',
                        );
                      }
                    }

                    if (insights != null && savedEntry != null) {
                      logI(
                        '✅ AI insights generated in background successfully',
                      );
                      final refreshed = savedEntry.copyWith(insights: insights);
                      diaryProvider.updateEntryLocally(refreshed);
                    }
                  } catch (e, st) {
                    logE(
                      'Error generating AI insights in background',
                      error: e,
                      stackTrace: st,
                    );
                  }
                })(),
              );
            } else {
              logI(
                'ℹ️ Background AI insights skipped for empty entry content.',
              );
            }
          } else if (diaryProvider.error == null) {
            AppSnackbar.error('Failed to save entry');
          }
        } catch (e, stackTrace) {
          logE(
            '❌ Error saving entry in background',
            error: e,
            stackTrace: stackTrace,
          );
        }
      })(),
    );
  }

  String _mediaTypeToString(MediaFileType type) {
    switch (type) {
      case MediaFileType.image:
        return 'image';
      case MediaFileType.video:
        return 'video';
      case MediaFileType.audio:
        return 'audio';
      case MediaFileType.document:
        return 'document';
    }
  }

  // ============================================================
  // 🎨 MAIN BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: AppBar(
          title: Text(
            widget.entry != null ? '📝 Edit Entry' : '📝 New Entry',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
          backgroundColor: colorScheme.surface,
          elevation: 0,
          scrolledUnderElevation: 2,
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 6),
              child: IconButton(
                key: const Key('diary_appbar_refresh_questions_btn'),
                onPressed: _isGeneratingQuestions
                    ? null
                    : () => _generateQuestions(
                        isAutoInitialLoad: false,
                        replaceAll: true,
                      ),
                tooltip: 'Change all reflection questions',
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.teal.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _isGeneratingQuestions
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: FuturisticLoadingIndicator(
                            strokeWidth: 2,
                            color: Colors.teal,
                          ),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          color: Colors.teal,
                          size: 20,
                        ),
                ),
              ),
            ),
            if (_generatedSummary != null)
              Container(
                margin: const EdgeInsets.only(right: 8),
                child: IconButton(
                  onPressed: _showSummary,
                  icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.amber,
                      size: 20,
                    ),
                  ),
                  tooltip: 'View AI Summary',
                ),
              ),
          ],
        ),
        body: Stack(
          children: [
            _buildBackgroundGradient(colorScheme),
            SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              child: _isLoading && !_isUploadingMedia
                  ? _buildLoadingState(colorScheme)
                  : FadeTransition(
                      opacity: _fadeAnimation,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildDateCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildProgressCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildTitleCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildMoodCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildContentCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildMediaCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildQuestionsCard(colorScheme),
                            const SizedBox(height: 20),
                            _buildLinkedItemsCard(colorScheme),
                            const SizedBox(height: 40),
                            _buildSaveButton(colorScheme),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
            ),
            if (_showScrollToTop)
              Positioned(
                bottom: 100,
                right: 20,
                child: _buildScrollToTopButton(colorScheme),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 🎨 BACKGROUND GRADIENT
  // ============================================================
  Widget _buildBackgroundGradient(ColorScheme colorScheme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colorScheme.primaryContainer.withValues(alpha: 0.1),
            colorScheme.surface,
          ],
          stops: const [0.0, 0.3],
        ),
      ),
    );
  }

  // ============================================================
  // 🔄 LOADING STATE
  // ============================================================
  Widget _buildLoadingState(ColorScheme colorScheme) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: FuturisticLoadingIndicator(
                color: colorScheme.primary,
                strokeWidth: 3,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              '✨ Saving your memories...',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This will only take a moment',
              style: TextStyle(
                fontSize: 14,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 📅 DATE CARD
  // ============================================================
  Widget _buildDateCard(ColorScheme colorScheme) {
    final isToday = _isToday(_entryDate);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primaryContainer,
            colorScheme.secondaryContainer,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.2),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: EdgeInsets.all(context.isCompact ? 14 : 20),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(context.isCompact ? 10 : 16),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  '${_entryDate.day}',
                  style: TextStyle(
                    fontSize: context.isCompact ? 24 : 32,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                    height: 1,
                  ),
                ),
                Text(
                  _getMonthName(_entryDate.month).substring(0, 3).toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: context.isCompact ? 12 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _getDayOfWeek(_entryDate.weekday),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.isCompact ? 19 : 22,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    if (isToday && context.isCompact)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.wb_sunny_rounded,
                              size: 14,
                              color: Colors.orange,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Today',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      _getTimeOfDayIcon(_entryDate),
                      size: 16,
                      color: colorScheme.onPrimaryContainer.withValues(
                        alpha: 0.7,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${_getMonthName(_entryDate.month)} ${_entryDate.year} • ${_getTimeOfDay(_entryDate)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onPrimaryContainer.withValues(
                            alpha: 0.7,
                          ),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isToday && !context.isCompact) ...[
            const SizedBox(width: 6),
            Flexible(
              flex: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wb_sunny_rounded,
                      size: 16,
                      color: Colors.orange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Today',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // 📊 PROGRESS CARD
  // ============================================================
  Widget _buildProgressCard(ColorScheme colorScheme) {
    final progress = _calculateEntryProgress();
    final progressColor = _getProgressColor(progress);

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: progressColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.insights_rounded,
                  color: progressColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Entry Progress',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      _getProgressMessage(progress),
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      progressColor,
                      progressColor.withValues(alpha: 0.7),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: progressColor.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  '${progress.toInt()}%',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          CustomProgressIndicator(
            progress: (progress / 100).clamp(0.0, 1.0),
            progressBarName: '',
            progressColor: progressColor,
            gradientColors: [
              progressColor,
              progressColor.withValues(alpha: 0.7),
            ],
            backgroundColor: colorScheme.surfaceContainerHighest,
            baseHeight: 12,
            progressLabelDisplay: ProgressLabelDisplay.none,
            borderRadius: 10,
            padding: EdgeInsets.zero,
            margin: EdgeInsets.zero,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _buildProgressItem(
                Icons.title_rounded,
                'Title',
                _titleController.text.isNotEmpty,
                colorScheme,
              ),
              _buildProgressItem(
                Icons.mood_rounded,
                'Mood',
                _mood != null,
                colorScheme,
              ),
              _buildProgressItem(
                Icons.article_rounded,
                'Content',
                _contentController.text.length >= 50,
                colorScheme,
              ),
              _buildProgressItem(
                Icons.photo_library_rounded,
                'Media',
                _selectedMedia.isNotEmpty || _existingMedia.isNotEmpty,
                colorScheme,
              ),
              _buildProgressItem(
                Icons.quiz_rounded,
                'Q&A',
                _questions.any((q) => q.answer.isNotEmpty),
                colorScheme,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgressItem(
    IconData icon,
    String label,
    bool isCompleted,
    ColorScheme colorScheme,
  ) {
    return Expanded(
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isCompleted
                  ? Colors.green.withValues(alpha: 0.1)
                  : colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
              border: Border.all(
                color: isCompleted ? Colors.green : Colors.transparent,
                width: 2,
              ),
            ),
            child: Icon(
              isCompleted ? Icons.check_rounded : icon,
              size: 18,
              color: isCompleted ? Colors.green : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isCompleted ? FontWeight.bold : FontWeight.w500,
                color: isCompleted
                    ? Colors.green
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 📝 TITLE CARD
  // ============================================================
  Widget _buildTitleCard(ColorScheme colorScheme) {
    return _buildSectionCard(
      colorScheme: colorScheme,
      icon: Icons.title_rounded,
      iconColor: Colors.indigo,
      title: 'Title',
      subtitle: 'Give your day a memorable title',
      child: CustomTextField(
        controller: _titleController,
        hint: 'e.g., A productive Monday ✨',
        prefixIcon: Icons.edit_note_rounded,
        maxLines: 1,
        borderRadius: BorderRadius.circular(16),
        onChanged: (value) => setState(() {}),
      ),
    );
  }

  // ============================================================
  // 😊 MOOD CARD
  // ============================================================
  Widget _buildMoodCard(ColorScheme colorScheme) {
    return _buildSectionCard(
      colorScheme: colorScheme,
      icon: Icons.mood_rounded,
      iconColor: Colors.amber,
      title: 'How are you feeling?',
      subtitle: 'Track your emotional wellbeing',
      trailing: _mood != null
          ? IconButton(
              onPressed: () {
                setState(() => _mood = null);
                HapticFeedback.lightImpact();
              },
              icon: Icon(
                Icons.close_rounded,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : null,
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildMoodOption(
                  '😄',
                  'Amazing',
                  10,
                  const Color(0xFF4CAF50),
                  colorScheme,
                ),
                const SizedBox(width: 10),
                _buildMoodOption(
                  '😊',
                  'Good',
                  8,
                  const Color(0xFF8BC34A),
                  colorScheme,
                ),
                const SizedBox(width: 10),
                _buildMoodOption(
                  '😐',
                  'Okay',
                  6,
                  const Color(0xFFFFC107),
                  colorScheme,
                ),
                const SizedBox(width: 10),
                _buildMoodOption(
                  '😔',
                  'Sad',
                  4,
                  const Color(0xFFFF9800),
                  colorScheme,
                ),
                const SizedBox(width: 10),
                _buildMoodOption(
                  '😢',
                  'Rough',
                  2,
                  const Color(0xFFF44336),
                  colorScheme,
                ),
              ],
            ),
          ),
          if (_mood != null) ...[
            const SizedBox(height: 20),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _getMoodColor(_mood!.rating).withValues(alpha: 0.15),
                    _getMoodColor(_mood!.rating).withValues(alpha: 0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _getMoodColor(_mood!.rating).withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Text(
                    _mood!.emoji ?? '😊',
                    style: const TextStyle(fontSize: 48),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Feeling ${_mood!.label ?? "Good"}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.favorite_rounded,
                              size: 16,
                              color: _getMoodColor(_mood!.rating),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Mood Score: ${_mood!.rating}/10',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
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

  Widget _buildMoodOption(
    String emoji,
    String label,
    int rating,
    Color color,
    ColorScheme colorScheme,
  ) {
    final isSelected = _mood?.label == label;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() {
          _mood = DiaryMood(
            rating: rating,
            label: label,
            score: rating.toDouble(),
            emoji: emoji,
          );
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.15)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : Colors.transparent,
            width: 2.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            AnimatedScale(
              scale: isSelected ? 1.2 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: Text(
                emoji,
                style: TextStyle(fontSize: isSelected ? 36 : 28),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: isSelected ? 13 : 11,
                color: isSelected ? color : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 📝 CONTENT CARD
  // ============================================================
  Widget _buildContentCard(ColorScheme colorScheme) {
    return AnimatedBuilder(
      animation: _contentController,
      builder: (context, child) {
        final wordCount = _contentController.text
            .trim()
            .split(RegExp(r'\s+'))
            .where((word) => word.isNotEmpty)
            .length;
        final charCount = _contentController.text.length;

        return _buildSectionCard(
          colorScheme: colorScheme,
          icon: Icons.article_rounded,
          iconColor: Colors.blue,
          title: "What's on your mind?",
          subtitle: 'Write about your day, thoughts, or feelings',
          trailing: charCount >= 500
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: Colors.green,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Great!',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                )
              : null,
          child: Column(
            children: [
              TextField(
                controller: _contentController,
                maxLines: 10,
                maxLength: 5000,
                style: const TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 17,
                  height: 1.6,
                ),
                decoration: InputDecoration(
                  hintText:
                      'Today I...\n\nI felt grateful for...\n\nSomething I learned...',
                  hintStyle: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 17,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  border: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 14),
              CustomTextField.multiline(
                controller: _keyLearningsController,
                hint:
                    'Key Learnings (one per line)...\n• E.g. Stayed focused during...',
                maxLines: 3,
                maxLength: 500,
              ),
              const SizedBox(height: 14),
              CustomTextField.multiline(
                controller: _challengesController,
                hint:
                    'Challenges Faced (one per line)...\n• E.g. Struggled with...',
                maxLines: 3,
                maxLength: 500,
              ),
              const SizedBox(height: 14),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildStatChip(
                    Icons.text_fields_rounded,
                    '$charCount chars',
                    Colors.blue,
                  ),
                  _buildStatChip(
                    Icons.short_text_rounded,
                    '$wordCount words',
                    Colors.purple,
                  ),
                  if (charCount > 0 && charCount < 50)
                    Text(
                      '${50 - charCount} chars left',
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 📷 MEDIA CARD
  // ============================================================
  Widget _buildMediaCard(ColorScheme colorScheme) {
    final allMedia = [..._existingMedia, ..._selectedMedia];

    return _buildSectionCard(
      colorScheme: colorScheme,
      icon: Icons.photo_library_rounded,
      iconColor: Colors.purple,
      title: 'Media Attachments',
      subtitle: 'Add photos, videos, or audio',
      trailing: allMedia.isNotEmpty
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${allMedia.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.purple,
                ),
              ),
            )
          : null,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildMediaButton(
                  icon: Icons.photo_library_rounded,
                  label: 'Pick Media',
                  color: Colors.blue,
                  onTap: _pickMedia,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMediaButton(
                  icon: Icons.menu_book_rounded,
                  label: 'Attach Study Note',
                  color: const Color(0xFF6366F1),
                  onTap: _attachStudyNote,
                ),
              ),
            ],
          ),
          if (_isUploadingMedia) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2.5,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        'Uploading... ${(_uploadProgress * 100).toInt()}%',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CustomProgressIndicator(
                    progress: _uploadProgress,
                    progressBarName: '',
                    progressColor: colorScheme.primary,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    baseHeight: 6,
                    progressLabelDisplay: ProgressLabelDisplay.none,
                    borderRadius: 8,
                    padding: EdgeInsets.zero,
                    margin: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ],
          if (allMedia.isNotEmpty) ...[
            const SizedBox(height: 16),
            ...allMedia
                .where((m) => FeedbackNoteDocumentCard.isStudyNotePdf(m.url))
                .map(
                  (noteMedia) => FeedbackNoteDocumentCard(
                    documentUrl: noteMedia.url,
                    isReadOnly: false,
                    onRemove: () => _removeMedia(noteMedia.id),
                  ),
                ),
            if (allMedia.any(
              (m) => !FeedbackNoteDocumentCard.isStudyNotePdf(m.url),
            )) ...[
              const SizedBox(height: 12),
              EnhancedMediaDisplay(
                mediaFiles: allMedia
                    .where(
                      (m) => !FeedbackNoteDocumentCard.isStudyNotePdf(m.url),
                    )
                    .toList(),
                config: const MediaDisplayConfig(
                  layoutMode: MediaLayoutMode.grid,
                  gridColumns: 3,
                  mediaBucket: MediaBucket.diaryMedia,
                  borderRadius: 16,
                  spacing: 10,
                  allowDelete: true,
                  allowFullScreen: true,
                  showFileName: false,
                  showFileSize: false,
                  showDate: false,
                ),
                onDelete: _removeMedia,
                emptyMessage: 'No media attached',
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildMediaButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: 16,
            horizontal: context.isCompact ? 8 : 12,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: context.isCompact ? 18 : 22),
              SizedBox(width: context.isCompact ? 6 : 10),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: context.isCompact ? 12.5 : 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 🤖 QUESTIONS CARD
  // ============================================================
  Widget _buildQuestionsCard(ColorScheme colorScheme) {
    final answeredCount = _questions.where((q) => q.answer.isNotEmpty).length;

    return _buildSectionCard(
      colorScheme: colorScheme,
      icon: Icons.psychology_rounded,
      iconColor: Colors.teal,
      title: 'AI Reflections',
      subtitle: _questionsFromAi
          ? 'Personalized with AI'
          : 'Answer daily prompts',
      trailing: _isGeneratingQuestions
          ? const SizedBox(
              width: 24,
              height: 24,
              child: FuturisticLoadingIndicator(
                strokeWidth: 2,
                color: Colors.teal,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_questions.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$answeredCount/${_questions.length}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                  ),
                IconButton(
                  key: const Key('diary_header_refresh_questions_btn'),
                  onPressed: _generateQuestions,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: Colors.teal,
                    ),
                  ),
                  tooltip: 'Refresh questions',
                ),
              ],
            ),
      child: _questions.isEmpty
          ? Container(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 42,
                      color: Colors.teal,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isGeneratingQuestions
                        ? 'Generating personalized questions...'
                        : 'Ready for reflection prompts',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('diary_empty_refresh_questions_btn'),
                    onPressed: _isGeneratingQuestions
                        ? null
                        : _generateQuestions,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Load Questions'),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (_questionsFromAi ? Colors.teal : Colors.blueGrey)
                                .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _questionsFromAi
                                ? Icons.auto_awesome_rounded
                                : Icons.lightbulb_outline_rounded,
                            size: 14,
                            color: _questionsFromAi
                                ? Colors.teal
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _questionsFromAi ? 'AI Personalized' : 'Smart Mix',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _questionsFromAi
                                  ? Colors.teal
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('diary_refresh_questions_btn'),
                      onPressed: _isGeneratingQuestions
                          ? null
                          : _generateQuestions,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.teal.withValues(alpha: 0.12),
                        foregroundColor: Colors.teal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: _isGeneratingQuestions
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: FuturisticLoadingIndicator(
                                strokeWidth: 2,
                                color: Colors.teal,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(
                        _isGeneratingQuestions
                            ? 'Refreshing...'
                            : 'Change Questions',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ..._questions.asMap().entries.map((entry) {
                  return _buildQuestionItem(
                    entry.key,
                    entry.value,
                    colorScheme,
                  );
                }),
              ],
            ),
    );
  }

  Widget _buildQuestionItem(
    int index,
    DiaryQnA question,
    ColorScheme colorScheme,
  ) {
    final isMCQ = question.isMCQ;
    final isAnswered = question.isAnswered;
    final isSwapping = _refreshingQuestionIndices.contains(index);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isAnswered
            ? colorScheme.primaryContainer.withValues(alpha: 0.2)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isAnswered
              ? colorScheme.primary.withValues(alpha: 0.3)
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isAnswered
                          ? [Colors.green, Colors.green.shade700]
                          : [
                              colorScheme.primary,
                              colorScheme.primary.withValues(alpha: 0.7),
                            ],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (isAnswered ? Colors.green : colorScheme.primary)
                            .withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: isAnswered
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 22,
                          )
                        : Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        question.question,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          height: 1.4,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (isAnswered) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 14,
                                  color: Colors.green,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Answered',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: Key('diary_swap_question_$index'),
                  onPressed: isSwapping
                      ? null
                      : () => _refreshSingleQuestion(index),
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: 'Swap this question',
                  icon: isSwapping
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: FuturisticLoadingIndicator(
                            strokeWidth: 2,
                            color: Colors.teal,
                          ),
                        )
                      : Icon(
                          Icons.swap_horiz_rounded,
                          size: 18,
                          color: Colors.teal.withValues(alpha: 0.85),
                        ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (isMCQ)
              ..._buildMCQOptions(index, question, colorScheme)
            else
              _buildShortAnswerInput(index, question, colorScheme),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildMCQOptions(
    int index,
    DiaryQnA question,
    ColorScheme colorScheme,
  ) {
    final options = question.optionsList;
    final currentAnswer = question.answer;

    return options.map((option) {
      final isSelected = currentAnswer == option;
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              setState(() {
                _questions[index] = DiaryQnA(
                  qnaNumber: question.qnaNumber,
                  type: question.type,
                  question: question.question,
                  options: question.options,
                  answer: option,
                );
                _answerControllers[index]?.text = option;
              });
              HapticFeedback.selectionClick();
            },
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isSelected ? colorScheme.primary : colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.outlineVariant,
                  width: 1.5,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? Colors.white : Colors.transparent,
                      border: Border.all(
                        color: isSelected ? Colors.white : colorScheme.outline,
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: colorScheme.primary,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      option,
                      style: TextStyle(
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: isSelected
                            ? Colors.white
                            : colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _buildShortAnswerInput(
    int index,
    DiaryQnA question,
    ColorScheme colorScheme,
  ) {
    // Ensure controller exists
    _answerControllers[index] ??= TextEditingController(text: question.answer);

    return CustomTextField.multiline(
      controller: _answerControllers[index],
      hint: 'Share your thoughts...',
      maxLines: 4,
    );
  }

  // ============================================================
  // 💾 SAVE BUTTON
  // ============================================================
  Widget _buildSaveButton(ColorScheme colorScheme) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _isLoading || _isUploadingMedia ? null : _saveEntry,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _isLoading || _isUploadingMedia
                    ? [Colors.grey, Colors.grey.shade600]
                    : [
                        colorScheme.primary,
                        colorScheme.primary.withValues(alpha: 0.8),
                      ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isLoading || _isUploadingMedia)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: FuturisticLoadingIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(Icons.save_rounded, color: Colors.white, size: 22),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    _isUploadingMedia
                        ? 'Uploading...'
                        : _isLoading
                        ? 'Saving...'
                        : 'Save Entry',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ⬆️ SCROLL TO TOP BUTTON
  // ============================================================
  Widget _buildScrollToTopButton(ColorScheme colorScheme) {
    return FloatingActionButton.small(
      heroTag: 'diary_entry_scroll_to_top_fab',
      onPressed: () {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
        );
      },
      backgroundColor: colorScheme.primaryContainer,
      foregroundColor: colorScheme.primary,
      child: const Icon(Icons.arrow_upward_rounded),
    );
  }

  // ============================================================
  // 🏗️ SECTION CARD BUILDER
  // ============================================================
  Widget _buildSectionCard({
    required ColorScheme colorScheme,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 24, color: iconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }

  // ============================================================
  // 📖 SUMMARY DIALOG
  // ============================================================
  void _showSummary() {
    DiarySummaryBottomSheet.show(context, summary: _generatedSummary);
  }

  // ============================================================
  // 🔗 LINKED ITEMS CARD
  // ============================================================
  Widget _buildLinkedItemsCard(ColorScheme colorScheme) {
    return _buildSectionCard(
      colorScheme: colorScheme,
      icon: Icons.link_rounded,
      iconColor: Colors.orange,
      title: 'Linked Items',
      subtitle: 'Connect goals, tasks, and bucket list',
      child: _isLoadingLinkedItems
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(20.0),
                child: FuturisticLoadingIndicator(),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_allGoals.isNotEmpty)
                  _buildSelectableList(
                    'Long Goals',
                    _allGoals,
                    _selectedGoalIds,
                    colorScheme,
                  ),
                if (_allDayTasks.isNotEmpty)
                  _buildSelectableList(
                    'Day Tasks',
                    _allDayTasks,
                    _selectedDayTaskIds,
                    colorScheme,
                  ),
                if (_allWeeklyTasks.isNotEmpty)
                  _buildSelectableList(
                    'Weekly Tasks',
                    _allWeeklyTasks,
                    _selectedWeeklyTaskIds,
                    colorScheme,
                  ),
                if (_allBucketItems.isNotEmpty)
                  _buildSelectableList(
                    'Bucket Items',
                    _allBucketItems,
                    _selectedBucketItemIds,
                    colorScheme,
                  ),
                if (_allGoals.isEmpty &&
                    _allDayTasks.isEmpty &&
                    _allWeeklyTasks.isEmpty &&
                    _allBucketItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      'No items to link. Add goals or tasks first!',
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildSelectableList(
    String title,
    List<Map<String, dynamic>> items,
    Set<String> selectedIds,
    ColorScheme colorScheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: colorScheme.primary,
              fontSize: 14,
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items.map((item) {
            final id = item['id'].toString();
            final titleStr = item['title']?.toString() ?? 'Unnamed';
            final isSelected = selectedIds.contains(id);
            return FilterChip(
              label: Text(titleStr, style: const TextStyle(fontSize: 12)),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) {
                  final totalSelected =
                      _selectedGoalIds.length +
                      _selectedDayTaskIds.length +
                      _selectedWeeklyTaskIds.length +
                      _selectedBucketItemIds.length;
                  if (!EntitlementGuard.canAddDiaryLinkedItem(
                    context: context,
                    currentCount: totalSelected,
                  )) {
                    return;
                  }
                }
                setState(() {
                  if (selected) {
                    selectedIds.add(id);
                  } else {
                    selectedIds.remove(id);
                  }
                });
                HapticFeedback.selectionClick();
              },
              backgroundColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              selectedColor: colorScheme.primaryContainer,
              checkmarkColor: colorScheme.primary,
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // ============================================================
  // 🔧 HELPER METHODS
  // ============================================================
  Future<List<Map<String, dynamic>>> _fetchUserGoals(String userId) async {
    try {
      logD('Fetching real user goals for userId: $userId');
      final repo = LongGoalsRepository();
      final goals = await repo.getUserGoals(userId: userId);
      return goals.map((g) => {'id': g.id, 'title': g.title}).toList();
    } catch (e) {
      logE('Error fetching goals', error: e);
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _fetchUserTasks(String userId) async {
    try {
      logD('Fetching real user day tasks for userId: $userId');
      final repo = DayTaskRepository();
      final tasks = await repo.getUserTasks(userId, date: _entryDate);
      return tasks
          .map((t) => {'id': t.id, 'title': t.aboutTask.taskName})
          .toList();
    } catch (e) {
      logE('Error fetching tasks', error: e);
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _fetchWeeklyTasks(String userId) async {
    try {
      logD('Fetching real weekly tasks for userId: $userId');
      final repo = WeekTaskRepository();
      final tasks = await repo.getTasksForDate(userId, _entryDate);
      return tasks
          .map((t) => {'id': t.id, 'title': t.aboutTask?.taskName ?? ''})
          .toList();
    } catch (e) {
      logE('Error fetching weekly tasks', error: e);
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _fetchBucketItems(String userId) async {
    try {
      logD('Fetching real bucket items for userId: $userId');
      final repo = BucketRepository();
      final buckets = await repo.getUserBuckets(userId);
      return buckets.map((b) {
        final title = b.title.trim().isNotEmpty
            ? b.title.trim()
            : (b.details.description.trim().isNotEmpty
                  ? b.details.description.trim()
                  : 'Bucket Item');
        return {'id': b.id, 'title': title};
      }).toList();
    } catch (e) {
      logE('Error fetching buckets', error: e);
      return [];
    }
  }

  double _calculateEntryProgress() {
    double progress = 0;

    if (_titleController.text.trim().isNotEmpty) progress += 15;
    if (_mood != null) progress += 15;

    final contentLength = _contentController.text.length;
    if (contentLength > 0) {
      progress += (contentLength / 500 * 30).clamp(0, 30);
    }

    if (_selectedMedia.isNotEmpty || _existingMedia.isNotEmpty) {
      progress += 20;
    }

    if (_questions.isNotEmpty) {
      final answeredQuestions = _questions
          .where((q) => q.answer.trim().isNotEmpty)
          .length;
      progress += (answeredQuestions / _questions.length * 20).clamp(0, 20);
    }

    return progress.clamp(0, 100).toDouble();
  }

  Color _getProgressColor(double progress) {
    if (progress >= 80) return Colors.green;
    if (progress >= 50) return Colors.orange;
    return Colors.blue;
  }

  String _getProgressMessage(double progress) {
    if (progress >= 80) return 'Almost there! Great job! 🎉';
    if (progress >= 50) return 'Good progress! Keep going! 💪';
    if (progress >= 25) return 'Nice start! Add more details ✨';
    return 'Start writing your entry 📝';
  }

  Color _getMoodColor(int rating) {
    if (rating >= 9) return const Color(0xFF4CAF50);
    if (rating >= 7) return const Color(0xFF8BC34A);
    if (rating >= 5) return const Color(0xFFFFC107);
    if (rating >= 3) return const Color(0xFFFF9800);
    return const Color(0xFFF44336);
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  IconData _getTimeOfDayIcon(DateTime date) {
    final hour = date.hour;
    if (hour < 6) return Icons.nightlight_rounded;
    if (hour < 12) return Icons.wb_sunny_rounded;
    if (hour < 17) return Icons.wb_cloudy_rounded;
    if (hour < 21) return Icons.nights_stay_rounded;
    return Icons.nightlight_rounded;
  }

  String _getMonthName(int month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return months[month - 1];
  }

  String _getDayOfWeek(int weekday) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return days[weekday - 1];
  }

  String _getTimeOfDay(DateTime date) {
    final hour = date.hour;
    if (hour < 12) return 'Morning';
    if (hour < 17) return 'Afternoon';
    if (hour < 21) return 'Evening';
    return 'Night';
  }

  @override
  void dispose() {
    logD('🗑️ Disposing DiaryEntryScreen');
    _titleController.dispose();
    _contentController.dispose();
    _keyLearningsController.dispose();
    _challengesController.dispose();
    _animationController.dispose();
    _scrollController.dispose();
    // Dispose all answer controllers
    for (var controller in _answerControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }
}
