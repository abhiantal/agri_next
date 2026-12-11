// FILE: lib/features/personal/diary_model/services/diary_ai_service.dart

import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';

import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/models/ai_response_model.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';
import 'package:time_chart/features/personal/diary_model/repositories/diary_repository.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

class DiaryAIService extends ChangeNotifier {
  bool _isDisposed = false;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  static final DiaryAIService _instance = DiaryAIService._internal();
  factory DiaryAIService() => _instance;
  DiaryAIService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  DiaryRepository? _diaryRepoInstance;
  DiaryRepository get _diaryRepo => _diaryRepoInstance ??= DiaryRepository();
  final TokenManagerService _tokenManager = TokenManagerService();

  bool _isGeneratingQuestions = false;
  bool _isGeneratingSummary = false;
  bool _isAnalyzingSentiment = false;
  bool _isGeneratingInsights = false;
  bool _isGeneratingRecommendations = false;
  bool _lastQuestionsUsedAi = false;
  int _questionVariationCounter = 0;
  static int _globalSessionSeed =
      DateTime.now().microsecondsSinceEpoch & 0x7FFFF;
  static final List<String> _recentSessionQuestions = [];
  String? _error;

  bool get lastQuestionsUsedAi => _lastQuestionsUsedAi;

  /// Generates a fresh, monotonically increasing variation seed across screens.
  static int nextVariationSeed() => ++_globalSessionSeed;

  /// Returns recently displayed reflection questions in this app session.
  static List<String> get recentSessionQuestions =>
      List.unmodifiable(_recentSessionQuestions);

  /// Records shown question texts so consecutive openings/refreshes do not repeat.
  static void recordShownQuestions(Iterable<String> questions) {
    for (final raw in questions) {
      final cleaned = raw.trim();
      if (cleaned.isEmpty) continue;
      _recentSessionQuestions.removeWhere(
        (q) => q.toLowerCase() == cleaned.toLowerCase(),
      );
      _recentSessionQuestions.add(cleaned);
    }
    if (_recentSessionQuestions.length > 60) {
      _recentSessionQuestions.removeRange(
        0,
        _recentSessionQuestions.length - 60,
      );
    }
  }

  SupabaseClient? get _trySupabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Resolves the user's active subscription entitlements from user_profiles
  Future<UserEntitlements> _resolveEntitlements(String userId) async {
    try {
      final supabase = _trySupabase;
      if (supabase == null) {
        return const UserEntitlements(tier: SubscriptionTier.free);
      }
      final res = await supabase
          .from('user_profiles')
          .select('subscription_tier, subscription_expires_at')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 3));

      if (res != null) {
        return UserEntitlements.fromProfile(
          tierString: res['subscription_tier']?.toString(),
          expiresAtIso: res['subscription_expires_at']?.toString(),
        );
      }
    } catch (e) {
      logW('⚠️ Failed to resolve entitlements in DiaryAIService: $e');
    }
    return const UserEntitlements(tier: SubscriptionTier.free);
  }

  bool get isGeneratingQuestions => _isGeneratingQuestions;
  bool get isGeneratingSummary => _isGeneratingSummary;
  bool get isAnalyzingSentiment => _isAnalyzingSentiment;
  bool get isGeneratingInsights => _isGeneratingInsights;
  bool get isGeneratingRecommendations => _isGeneratingRecommendations;
  String? get error => _error;
  bool get isLoading =>
      _isGeneratingQuestions ||
      _isGeneratingSummary ||
      _isAnalyzingSentiment ||
      _isGeneratingInsights ||
      _isGeneratingRecommendations;

  // === SECTION ===
  // 📝 GENERATE INTELLIGENT QUESTIONS (6-10 QUESTIONS)
  // === SECTION ===

  Future<List<Map<String, String>>> generateDailyQuestions({
    required String userId,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<Map<String, dynamic>>? previousEntries,
    DateTime? entryDate,
    bool showLoadingIndicator = true,
    bool forceRefresh = false,
    int refreshSeed = 0,
    List<String>? excludeQuestions,
  }) async {
    _isGeneratingQuestions = true;
    _error = null;
    notifyListeners();

    if (showLoadingIndicator) {
      ErrorHandler.showLoading(
        'Generating personalized reflection questions...',
      );
    }

    final date = entryDate ?? DateTime.now();
    final effectiveSeed =
        ++_globalSessionSeed + ++_questionVariationCounter + refreshSeed;
    final excluded = {
      ...(excludeQuestions ?? const <String>[]),
      if (!forceRefresh || excludeQuestions == null) ..._recentSessionQuestions,
    }.map((q) => q.trim()).where((q) => q.isNotEmpty).toList();
    int targetQuestionCount = 8;

    try {
      // Check connectivity and entitlements in parallel to minimize startup latency
      final preChecks = await Future.wait<dynamic>([
        (() async {
          try {
            final connectivity = await Connectivity()
                .checkConnectivity()
                .timeout(const Duration(seconds: 2));
            return connectivity.any((r) => r != ConnectivityResult.none);
          } catch (_) {
            return true;
          }
        })(),
        _resolveEntitlements(userId),
      ]);

      final bool hasInternet = preChecks[0] as bool;
      final ent = preChecks[1] as UserEntitlements;
      targetQuestionCount = ent.maxDiaryAiQuestions;
      final mcqCount = targetQuestionCount <= 5 ? 2 : 3;
      final shortCount = targetQuestionCount - mcqCount;

      if (!hasInternet) {
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        _lastQuestionsUsedAi = false;
        _isGeneratingQuestions = false;
        notifyListeners();
        logI(
          'Device offline: rotating curated reflection bank (seed $effectiveSeed)',
        );
        final offlineSet = _buildFallbackQuestions(
          date: date,
          count: targetQuestionCount,
          variation: effectiveSeed,
          linkedGoals: linkedGoals,
          linkedTasks: linkedTasks,
          excludeQuestions: excluded,
        );
        recordShownQuestions(offlineSet.map((q) => q['question'] ?? ''));
        return offlineSet;
      }

      final canUse = await _tokenManager.canUseTokens(
        userId,
        950,
        showSnackbar: showLoadingIndicator,
      );
      if (!canUse) {
        logW(
          '⚠️ AI Token quota exhausted for diary questions ($userId). Rotating smart reflection bank.',
        );
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        _lastQuestionsUsedAi = false;
        _isGeneratingQuestions = false;
        notifyListeners();
        final offlineSet = _buildFallbackQuestions(
          date: date,
          count: targetQuestionCount,
          variation: effectiveSeed,
          linkedGoals: linkedGoals,
          linkedTasks: linkedTasks,
          excludeQuestions: excluded,
        );
        recordShownQuestions(offlineSet.map((q) => q['question'] ?? ''));
        return offlineSet;
      }

      logI(
        '📝 Starting intelligent diary questions generation ($targetQuestionCount questions, seed=$effectiveSeed, forceRefresh=$forceRefresh)',
      );

      final dayOfWeek = _getDayOfWeek(date.weekday);
      final monthName = _getMonthName(date.month);
      final timeOfDay = _getTimeOfDay(date);

      final goalTitles = (linkedGoals ?? const [])
          .map((g) => (g['title'] ?? g['goal_text'])?.toString().trim() ?? '')
          .where((t) => t.isNotEmpty)
          .take(4)
          .toList();
      final taskTitles = (linkedTasks ?? const [])
          .map((t) {
            final title =
                (t['title'] ?? t['task_text'])?.toString().trim() ?? '';
            if (title.isEmpty) return '';
            final done = t['is_completed'] == true ? 'done' : 'open';
            return '$title ($done)';
          })
          .where((t) => t.isNotEmpty)
          .take(4)
          .toList();

      String moodContext = '';
      if (previousEntries != null && previousEntries.isNotEmpty) {
        final lastMood = previousEntries.first['mood']?['label']?.toString();
        if (lastMood != null && lastMood.isNotEmpty) {
          moodContext = 'Recent mood: $lastMood. ';
        }
      }

      const focusThemes = [
        'emotional clarity, small wins, and next priorities',
        'resilience, mindset shifts, and boundaries',
        'deep focus habits, energy management, and relationships',
        'self-compassion, decisions made, and quiet breakthroughs',
        'gratitude, creative flow, and alignment with core goals',
      ];
      final angle = focusThemes[effectiveSeed.abs() % focusThemes.length];

      final avoidBlock = excluded.isNotEmpty
          ? '\nDo NOT repeat: ${excluded.take(5).join(' | ')}'
          : '';
      final goalsLine = goalTitles.isNotEmpty
          ? '\nGoals: ${goalTitles.join(', ')}'
          : '';
      final tasksLine = taskTitles.isNotEmpty
          ? '\nTasks: ${taskTitles.join(', ')}'
          : '';

      // Concise prompt fits under cloud GET limits (~900 chars) and reduces latency
      final prompt =
          '''Generate $targetQuestionCount fresh journal reflection questions for $dayOfWeek, ${date.day} $monthName ($timeOfDay).
${moodContext}Theme focus: $angle.$goalsLine$tasksLine$avoidBlock

Mix: $mcqCount "mcq" (4 distinct choices each) + $shortCount "short_answer" (thoughtful open prompts). Set seed: $effectiveSeed.
Return ONLY a raw JSON array:
[{"qna_number":1,"type":"mcq","question":"...?","options":["A","B","C","D"],"answer":""},{"qna_number":2,"type":"short_answer","question":"...?","answer":""}]''';

      const systemPrompt =
          'You are a thoughtful personal reflection coach. Output strictly valid JSON array only with insightful, non-generic questions tailored to the user context.';

      final result = await _aiService
          .generateResponse(
            prompt: prompt,
            systemPrompt: systemPrompt,
            taskCategory: NovaTaskCategory.reflectionCoach,
            useCache: false,
            contextType: 'generation',
            aiUsageSource: 'diary_questions_advanced',
            sourceTable: 'diary_entries',
            maxTokens: 900,
            temperature: 0.92,
          )
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () => throw TimeoutException('AI response timed out'),
          );

      if (!result.isSuccess) {
        throw Exception(result.error ?? 'Failed to generate questions');
      }

      final bool usedRealCloudOrMemoryAi = isRealAiResponse(result);

      final List<dynamic> questionsJson = usedRealCloudOrMemoryAi
          ? _safeDecodeList(result.response)
          : const [];
      final normalized = usedRealCloudOrMemoryAi
          ? _normalizeAiQuestions(questionsJson, excludeQuestions: excluded)
          : <Map<String, String>>[];

      final bool hasAiQuestions =
          usedRealCloudOrMemoryAi && normalized.isNotEmpty;

      // Top up cleanly from rotated goal/task-aware curated bank if AI returned fewer
      // or if MemPalace/cloud fell back offline so we never repeat 3 static pools.
      final combined = List<Map<String, String>>.from(normalized);
      if (combined.length < targetQuestionCount) {
        final combinedTexts = [
          ...excluded,
          ...combined.map((q) => q['question'] ?? ''),
        ];
        final supplement = _buildFallbackQuestions(
          date: date,
          count: targetQuestionCount - combined.length,
          variation: effectiveSeed + 1,
          linkedGoals: linkedGoals,
          linkedTasks: linkedTasks,
          excludeQuestions: combinedTexts,
          startNumber: combined.length + 1,
        );
        combined.addAll(supplement);
      }

      final finalQuestions = combined.take(targetQuestionCount).toList();
      for (int i = 0; i < finalQuestions.length; i++) {
        finalQuestions[i]['qna_number'] = '${i + 1}';
      }

      if (finalQuestions.isEmpty) {
        _lastQuestionsUsedAi = false;
        _isGeneratingQuestions = false;
        notifyListeners();
        final fallbackSet = _buildFallbackQuestions(
          date: date,
          count: targetQuestionCount,
          variation: effectiveSeed,
          linkedGoals: linkedGoals,
          linkedTasks: linkedTasks,
          excludeQuestions: excluded,
        );
        recordShownQuestions(fallbackSet.map((q) => q['question'] ?? ''));
        return fallbackSet;
      }

      recordShownQuestions(finalQuestions.map((q) => q['question'] ?? ''));
      _lastQuestionsUsedAi = hasAiQuestions;
      logI(
        '✅ Ready ${finalQuestions.length} diary questions (ai=$hasAiQuestions, provider=${result.provider.name})',
      );

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
        AppSnackbar.success(
          'Questions Generated',
          description: '${finalQuestions.length} personalized questions ready',
        );
      }

      _isGeneratingQuestions = false;
      notifyListeners();

      return finalQuestions;
    } catch (e) {
      logW(
        '⚠️ AI question generation fallback -> rotating smart questions (seed=$effectiveSeed): $e',
      );

      _lastQuestionsUsedAi = false;
      _isGeneratingQuestions = false;
      notifyListeners();

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
      }

      final fallbackSet = _buildFallbackQuestions(
        date: date,
        count: targetQuestionCount,
        variation: effectiveSeed,
        linkedGoals: linkedGoals,
        linkedTasks: linkedTasks,
        excludeQuestions: excluded,
      );
      recordShownQuestions(fallbackSet.map((q) => q['question'] ?? ''));
      return fallbackSet;
    }
  }

  /// Generates a single replacement reflection question without altering other slots.
  Future<DiaryQnA> generateSingleReplacementQuestion({
    required String userId,
    required DiaryQnA currentQuestion,
    required int slotNumber,
    DateTime? entryDate,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<String> excludeQuestions = const [],
  }) async {
    final seed = ++_questionVariationCounter;
    final date = entryDate ?? DateTime.now();
    final excludedSet = {
      ...excludeQuestions.map((e) => e.trim()),
      currentQuestion.question.trim(),
    }.where((e) => e.isNotEmpty).toList();

    final wantMcq = currentQuestion.isMCQ;

    try {
      final hasNet = await _aiService.hasInternet();
      if (hasNet && userId.isNotEmpty) {
        final typeLabel = wantMcq ? 'mcq' : 'short_answer';
        final goalHint = (linkedGoals != null && linkedGoals.isNotEmpty)
            ? ' Related goal: ${linkedGoals.first['title'] ?? ''}.'
            : '';
        final avoid = excludedSet.take(6).join(' | ');
        final prompt =
            '''Generate 1 fresh "$typeLabel" journal reflection question (seed $seed).$goalHint
Avoid: $avoid
Return ONLY 1 JSON object:
${wantMcq ? '{"qna_number":1,"type":"mcq","question":"...?","options":["Opt 1","Opt 2","Opt 3","Opt 4"],"answer":""}' : '{"qna_number":1,"type":"short_answer","question":"...?","answer":""}'}''';

        final res = await _aiService
            .generateResponse(
              prompt: prompt,
              systemPrompt:
                  'Return 1 unique reflection question in strict JSON object format.',
              taskCategory: NovaTaskCategory.reflectionCoach,
              useCache: false,
              contextType: 'generation',
              aiUsageSource: 'diary_single_question_swap',
              sourceTable: 'diary_entries',
              maxTokens: 260,
              temperature: 0.95,
            )
            .timeout(const Duration(seconds: 10));

        if (isRealAiResponse(res)) {
          final parsed = _normalizeAiQuestions(
            _safeDecodeList(res.response),
            excludeQuestions: excludedSet,
          );
          if (parsed.isNotEmpty) {
            final q = parsed.first;
            final rep = DiaryQnA(
              qnaNumber: '$slotNumber',
              type: q['type'] ?? 'short_answer',
              question: q['question'] ?? '',
              options: q['options'],
              answer: '',
            );
            recordShownQuestions([rep.question]);
            return rep;
          }
        }
      }
    } catch (e) {
      logW('Single-question AI swap fallback: $e');
    }

    final pool = getRefreshedInstantQuestions(
      date: date,
      variation: seed,
      count: 6,
      linkedGoals: linkedGoals,
      linkedTasks: linkedTasks,
      excludeQuestions: excludedSet,
      excludeRecent: true,
    );
    final match = pool.firstWhere(
      (q) => q.isMCQ == wantMcq,
      orElse: () => pool.first,
    );
    final rep = DiaryQnA(
      qnaNumber: '$slotNumber',
      type: match.type,
      question: match.question,
      options: match.options,
      answer: '',
    );
    recordShownQuestions([rep.question]);
    return rep;
  }

  List<Map<String, String>> _normalizeAiQuestions(
    List<dynamic> rawList, {
    List<String> excludeQuestions = const [],
  }) {
    final excludedLower = excludeQuestions
        .map((e) => e.trim().toLowerCase())
        .toSet();
    final seenQuestions = <String>{...excludedLower};
    final out = <Map<String, String>>[];

    for (final raw in rawList) {
      if (raw is! Map) continue;
      final qText = raw['question']?.toString().trim() ?? '';
      if (qText.isEmpty || qText.toLowerCase() == 'null') continue;
      final key = qText.toLowerCase();
      if (!seenQuestions.add(key)) continue;

      final rawType = raw['type']?.toString().trim().toLowerCase() ?? '';
      final parsedOptions = _extractOptionsList(raw['options']);
      final looksMcq =
          rawType == 'mcq' ||
          rawType == 'multiple_choice' ||
          rawType == 'multiple-choice' ||
          rawType == 'choice' ||
          (rawType.isEmpty && parsedOptions.length >= 2);

      final isValidMcq = looksMcq && parsedOptions.length >= 2;
      out.add({
        'qna_number': '${out.length + 1}',
        'type': isValidMcq ? 'mcq' : 'short_answer',
        'question': qText,
        if (isValidMcq) 'options': parsedOptions.join('|'),
        'answer': raw['answer']?.toString().trim().toLowerCase() == 'null'
            ? ''
            : (raw['answer']?.toString() ?? ''),
      });
    }
    return out;
  }

  List<String> _extractOptionsList(dynamic rawOptions) {
    if (rawOptions == null) return const [];
    if (rawOptions is List) {
      return rawOptions
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty && e.toLowerCase() != 'null')
          .toList();
    }
    if (rawOptions is String) {
      final sep = rawOptions.contains('|')
          ? '|'
          : (rawOptions.contains('\n') ? '\n' : ';');
      return rawOptions
          .split(sep)
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e.toLowerCase() != 'null')
          .toList();
    }
    return const [];
  }

  // === SECTION ===
  // 📊 GENERATE ADVANCED DIARY INSIGHTS
  // === SECTION ===

  Future<DiaryInsights?> generateAdvancedInsights({
    required String userId,
    required String entryId,
    required String content,
    String? title,
    Map<String, dynamic>? mood,
    List<Map<String, dynamic>>? qnaAnswers,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<DiaryEntryModel>? recentEntries,
    bool showLoadingIndicator = true,
  }) async {
    _isGeneratingInsights = true;
    _error = null;
    notifyListeners();

    if (showLoadingIndicator) {
      ErrorHandler.showLoading('Analyzing entry with AI...');
    }

    try {
      logI('📊 Starting advanced insights generation for entry: $entryId');

      if (content.trim().isEmpty) {
        logW('No content provided for insights');
        _isGeneratingInsights = false;
        notifyListeners();
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        return null;
      }

      // Diary AI Insights & Reflection are unlocked across all subscription plans.
      final canUse = await _tokenManager.canUseTokens(
        userId,
        850,
        showSnackbar: showLoadingIndicator,
      );
      if (!canUse) {
        logW(
          '⚠️ AI Token quota exhausted for diary insights ($userId). Skipping.',
        );
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        _isGeneratingInsights = false;
        notifyListeners();
        return null;
      }

      // === Build comprehensive context ===
      String qnaContext = '';
      if (qnaAnswers != null && qnaAnswers.isNotEmpty) {
        qnaContext = '\n\nReflection Answers:\n';
        for (var qa in qnaAnswers) {
          if (qa['answer']?.toString().trim().isNotEmpty ?? false) {
            qnaContext += 'Q: ${qa['question']}\n';
            qnaContext += 'A: ${qa['answer']}\n\n';
          }
        }
      }

      String moodContext = '';
      if (mood != null && mood['label'] != null) {
        moodContext = '\nMood: ${mood['label']} (${mood['rating']}/5)';
      }

      String goalsContext = '';
      if (linkedGoals != null && linkedGoals.isNotEmpty) {
        goalsContext = '\n\nActive Goals:\n';
        for (var goal in linkedGoals) {
          goalsContext += '- ${goal['title'] ?? goal['goal_text']}\n';
        }
      }

      String tasksContext = '';
      if (linkedTasks != null && linkedTasks.isNotEmpty) {
        tasksContext = '\n\nTasks for Today:\n';
        for (var task in linkedTasks) {
          final status = task['is_completed'] == true ? '✓' : '○';
          tasksContext += '$status ${task['title'] ?? task['task_text']}\n';
        }
      }

      String patternContext = '';
      if (recentEntries != null && recentEntries.isNotEmpty) {
        patternContext = '\n\nRecent Pattern Context:\n';
        final last3Moods = recentEntries
            .take(3)
            .where((e) => e.mood != null)
            .map((e) => e.mood!.label)
            .toList();
        if (last3Moods.isNotEmpty) {
          patternContext += 'Recent moods: ${last3Moods.join(", ")}\n';
        }
        final avgWordCount =
            recentEntries.take(7).fold<int>(0, (sum, e) => sum + e.wordCount) ~/
            (recentEntries.length > 7 ? 7 : recentEntries.length);
        patternContext += 'Avg entry length: $avgWordCount words\n';
      }

      final prompt =
          '''
Perform an elite behavioral and cognitive analysis of this personal diary entry.

Entry Context:
- Title: ${title ?? 'Untitled Entry'}
$moodContext

Diary Content:
$content
$qnaContext$goalsContext$tasksContext$patternContext

Analyze deeply and return ONLY ONE SINGLE valid JSON object (no markdown formatting, no multiple root objects) with this EXACT structure:
{
  "summary": "High-density 2-3 sentence executive synthesis of emotional state, cognitive breakthroughs, and behavioral momentum.",
  "sentiment": {
    "overall_tone": "positive/negative/mixed/neutral",
    "sentiment_score": 0.75,
    "emotional_keywords": ["keyword1", "keyword2", "keyword3", "keyword4"]
  },
  "strengths": [
    "High-impact demonstrated strength with specific psychological and behavioral evidence (12-20 words)",
    "Secondary demonstrated strength showing discipline or cognitive adaptability (12-20 words)"
  ],
  "areas_for_improvement": [
    "Precise cognitive bias, emotional friction, or operational bottleneck identified with corrective strategy (12-20 words)",
    "Secondary refinement opportunity with structured behavioral remedy (12-20 words)"
  ],
  "patterns": {
    "recurring_theme": "Underlying recurring cognitive or emotional theme",
    "writing_style": "Analytical evaluation of expressive voice and cognitive clarity",
    "compared_to_recent_entries": "Trajectory comparison versus recent reflections",
    "common_mood_this_week": "Dominant emotional vector and volatility"
  },
  "goal_alignment": [
    {
      "goal_id": "goal_001",
      "goal_title": "Goal Title",
      "relevance": "high/medium/low",
      "note": "Causal link showing how today's actions or reflections advance or hinder this objective"
    }
  ],
  "achievements_mentioned": [
    "Substantive milestone, disciplined execution, or emotional victory extracted from context (12-20 words)"
  ],
  "recommendations": [
    "High-leverage tactical habit or cognitive protocol to implement immediately (12-20 words)",
    "Second strategic adjustment to optimize psychological resilience or momentum (12-20 words)",
    "Third reflective inquiry or protocol to maintain clarity (12-20 words)"
  ],
  "streak_context": {
    "current_streak_days": 5,
    "note": "Sharp behavioral reinforcement on compound consistency"
  }
}

CRITICAL BULLET RULES:
1. Provide 2-3 bullet items in strengths, areas_for_improvement, and recommendations.
2. Every bullet string MUST be a complete, authoritative analytical statement (12-20 words).
3. Do NOT include bullet symbols ('•', '-', '*') or numbers at the start of strings (the UI formats bullets automatically).
4. Extract domain-specific cognitive insights; zero generic filler.
''';

      final systemPrompt = '''
You are an Elite Behavioral Psychologist and Executive Cognitive Coach.
Analyze personal reflections with scientific depth, high emotional intelligence, and tactical precision.
Identify subtle cognitive distortions, resilience vectors, operational friction, and compound growth patterns.
Tone: Authoritative, empathetic, highly professional, analytical.
Return ONLY valid JSON.
''';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.reflectionCoach,
        contextType: 'analysis',
        aiUsageSource: 'diary_insights_advanced',
        sourceTable: 'diary_entries',
        sourceRecordId: entryId,
        maxTokens: 850,
        temperature: 0.7,
      );

      if (!result.isSuccess) {
        throw Exception(result.error ?? 'Failed to generate insights');
      }

      final insightsJson = _safeDecodeMap(result.response);
      final insights = DiaryInsights.fromJson(insightsJson);

      logI('✅ Advanced insights generated successfully');

      // Save insights to database
      await _diaryRepo.updateInsights(entryId: entryId, insights: insights);

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
        AppSnackbar.success(
          'Analysis Complete',
          description: 'Detailed insights generated',
        );
      }

      _isGeneratingInsights = false;
      notifyListeners();

      return insights;
    } catch (e, stackTrace) {
      logE('❌ Error generating insights', error: e, stackTrace: stackTrace);

      _error = e.toString();
      _isGeneratingInsights = false;
      notifyListeners();

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
      }

      ErrorHandler.handleError(e, stackTrace, 'Generate insights');
      return null;
    }
  }

  // === SECTION ===
  // 📊 GENERATE DIARY SUMMARY
  // === SECTION ===

  Future<String?> generateDiarySummary({
    required String userId,
    required String entryId,
    required DiaryContent content,
    String? title,
    Map<String, dynamic>? mood,
    List<Map<String, dynamic>>? qnaAnswers,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    bool showLoadingIndicator = true,
  }) async {
    _isGeneratingSummary = true;
    _error = null;
    notifyListeners();

    if (showLoadingIndicator) {
      ErrorHandler.showLoading('Creating AI summary...');
    }

    try {
      bool hasInternet = true;
      try {
        final connectivity = await Connectivity().checkConnectivity();
        hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      } catch (_) {
        hasInternet = true;
      }
      if (!hasInternet) {
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        AppSnackbar.warning(
          'No Internet Connection',
          description:
              'Please connect to Wi-Fi or mobile data to use AI services.',
        );
        throw Exception('No internet connection available.');
      }

      logI('📊 Starting diary summary generation for entry: $entryId');

      if (content.feedbackText.trim().isEmpty) {
        logW('No content provided for summary');
        _isGeneratingSummary = false;
        notifyListeners();
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        return 'No content provided for summary.';
      }

      final canUse = await _tokenManager.canUseTokens(
        userId,
        200,
        showSnackbar: showLoadingIndicator,
      );
      if (!canUse) {
        logW(
          '⚠️ AI Token quota exhausted for diary summary ($userId). Skipping.',
        );
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        _isGeneratingSummary = false;
        notifyListeners();
        return null;
      }

      String qnaContext = '';
      if (qnaAnswers != null && qnaAnswers.isNotEmpty) {
        qnaContext = '\n\nReflection Answers:\n';
        for (var qa in qnaAnswers) {
          if (qa['answer']?.toString().trim().isNotEmpty ?? false) {
            qnaContext += 'Q: ${qa['question']}\n';
            qnaContext += 'A: ${qa['answer']}\n\n';
          }
        }
      }

      String moodContext = '';
      if (mood != null && mood['label'] != null) {
        moodContext = '\nMood: ${mood['label']} (${mood['rating']}/5)';
      }

      String goalsContext = '';
      if (linkedGoals != null && linkedGoals.isNotEmpty) {
        goalsContext = '\n\nActive Goals:\n';
        for (var goal in linkedGoals) {
          goalsContext += '- ${goal['title'] ?? goal['goal_text']}\n';
        }
      }

      String tasksContext = '';
      if (linkedTasks != null && linkedTasks.isNotEmpty) {
        tasksContext = '\n\nTasks for Today:\n';
        for (var task in linkedTasks) {
          final status = task['is_completed'] == true ? '✓' : '○';
          tasksContext += '$status ${task['title'] ?? task['task_text']}\n';
        }
      }

      String keyLearningsContext = '';
      if (content.keyLearnings.isNotEmpty) {
        keyLearningsContext = '\n\nKey Learnings:\n';
        for (var learning in content.keyLearnings) {
          keyLearningsContext += '- $learning\n';
        }
      }

      String challengesContext = '';
      if (content.challengesFaced.isNotEmpty) {
        challengesContext = '\n\nChallenges Faced:\n';
        for (var challenge in content.challengesFaced) {
          challengesContext += '- $challenge\n';
        }
      }

      final prompt =
          '''
Create an executive, high-impact cognitive summary of this diary entry.

Title: ${title ?? 'Untitled Entry'}
$moodContext

Diary Content:
${content.feedbackText}
$keyLearningsContext$challengesContext$qnaContext$goalsContext$tasksContext

Formulate a concise 2-3 sentence executive synthesis that:
1. Captures the primary emotional vector and behavioral reality of the day.
2. Synthesizes key milestones, psychological breakthroughs, or challenges overcome.
3. Written strictly in third person (e.g., "Maintained disciplined execution...", "Confronted cognitive friction...").
4. Sharp, professional, and inspiring with zero filler phrases.

Return ONLY the summary text, no quotation marks or markdown labels.
''';

      final systemPrompt = '''
You are an executive cognitive coach and journal analyst.
Write concise, high-density 2-3 sentence summaries (maximum 75 words) capturing emotional inflection points, goal alignment, and personal growth.
''';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        contextType: 'summary',
        aiUsageSource: 'diary_summary_enhanced',
        sourceTable: 'diary_entries',
        sourceRecordId: entryId,
        maxTokens: 200,
        temperature: 0.7,
      );

      if (!result.isSuccess) {
        throw Exception(result.error ?? 'Failed to generate summary');
      }

      final summary = result.response
          .replaceAll(
            RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false),
            '',
          )
          .replaceAll(
            RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false),
            '',
          )
          .replaceAll(
            RegExp(r'<reasoning>[\s\S]*?<\/reasoning>', caseSensitive: false),
            '',
          )
          .replaceAll('```json', '')
          .replaceAll('```markdown', '')
          .replaceAll('```', '')
          .replaceAll(RegExp(r'^["\s]+|["\s]+$'), '')
          .trim();
      logI('✅ Generated diary summary successfully');

      final saved = await _diaryRepo.updateAISummary(
        entryId: entryId,
        summary: summary,
      );

      if (saved) {
        logD('Summary saved to database');
      } else {
        logW('Failed to save summary to database');
      }

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
        AppSnackbar.success(
          'Summary Created',
          description: 'AI summary has been generated',
        );
      }

      _isGeneratingSummary = false;
      notifyListeners();

      return summary;
    } catch (e, stackTrace) {
      logE(
        '❌ Error generating diary summary',
        error: e,
        stackTrace: stackTrace,
      );

      _error = e.toString();
      _isGeneratingSummary = false;
      notifyListeners();

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
      }

      ErrorHandler.handleError(e, stackTrace, 'Generate diary summary');
      AppSnackbar.error(
        'Summary Failed',
        description: 'Could not create AI summary',
      );

      return null;
    }
  }

  // === SECTION ===
  // 🤖 ANALYZE SENTIMENT WITH DETAILED BREAKDOWN
  // === SECTION ===

  Future<Map<String, dynamic>?> analyzeSentimentDetailed({
    required String entryId,
    required String content,
    required String userId,
  }) async {
    _isAnalyzingSentiment = true;
    _error = null;
    notifyListeners();

    try {
      logI('🤖 Starting detailed sentiment analysis for entry: $entryId');

      if (content.trim().isEmpty) {
        logW('No content provided for sentiment analysis');
        _isAnalyzingSentiment = false;
        notifyListeners();
        return null;
      }

      // Diary AI Sentiment Analysis is unlocked across all subscription plans.
      final canUse = await _tokenManager.canUseTokens(
        userId,
        200,
        showSnackbar: false,
      );
      if (!canUse) {
        logW(
          '⚠️ AI Token quota exhausted for sentiment analysis ($userId). Skipping.',
        );
        _isAnalyzingSentiment = false;
        notifyListeners();
        return null;
      }

      final prompt =
          '''
Analyze the emotional tone and sentiment of this text in detail.
Return ONLY valid JSON (no markdown):

{
  "score": 0.75,
  "label": "positive",
  "emotional_state": "optimistic and determined",
  "primary_emotions": ["joy", "determination"],
  "secondary_emotions": ["gratitude"],
  "intensity": "moderate",
  "tone_shift": "started neutral, ended positive"
}

Where:
- score: float 0.0 (very negative) to 1.0 (very positive)
- label: "very_negative" | "negative" | "neutral" | "positive" | "very_positive"
- emotional_state: Description of overall emotional state
- primary_emotions: Top 1-3 emotions detected
- secondary_emotions: Supporting emotions
- intensity: "low" | "moderate" | "high" | "very_high"
- tone_shift: How mood changes throughout the text

Text to analyze:
$content
''';

      final systemPrompt =
          'You are an expert emotional analyst. Reply with ONLY valid JSON. Be precise and insightful.';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.strictJudge,
        contextType: 'analysis',
        aiUsageSource: 'diary_sentiment_detailed',
        sourceTable: 'diary_entries',
        sourceRecordId: entryId,
        maxTokens: 200,
        temperature: 0.3,
      );

      if (!result.isSuccess) {
        throw Exception(result.error ?? 'Failed to analyze sentiment');
      }

      final json = _safeDecodeMap(result.response);
      final score = (json['score'] as num?)?.toDouble() ?? 0.5;

      final success = await _diaryRepo.updateSentimentScore(
        entryId: entryId,
        score: score,
      );

      if (success) {
        logI('✅ Detailed sentiment analysis completed: $score');
      } else {
        logW('Failed to save sentiment score');
      }

      _isAnalyzingSentiment = false;
      notifyListeners();

      return json;
    } catch (e, stackTrace) {
      logE('❌ Error analyzing sentiment', error: e, stackTrace: stackTrace);
      _error = e.toString();
      _isAnalyzingSentiment = false;
      notifyListeners();
      return null;
    }
  }

  // === SECTION ===
  // 💡 GENERATE GROWTH RECOMMENDATIONS
  // === SECTION ===

  Future<List<String>?> generateGrowthRecommendations({
    required String entryId,
    required String content,
    Map<String, dynamic>? mood,
    List<Map<String, dynamic>>? linkedGoals,
    List<DiaryEntryModel>? recentEntries,
    bool showLoadingIndicator = true,
  }) async {
    _isGeneratingRecommendations = true;
    _error = null;
    notifyListeners();

    if (showLoadingIndicator) {
      ErrorHandler.showLoading('Generating personalized recommendations...');
    }

    try {
      logI('💡 Starting growth recommendations generation for entry: $entryId');

      final uid = _trySupabase?.auth.currentUser?.id;
      if (uid != null) {
        // Diary AI Growth Recommendations are unlocked across all subscription plans.
        final canUse = await _tokenManager.canUseTokens(
          uid,
          450,
          showSnackbar: showLoadingIndicator,
        );
        if (!canUse) {
          logW(
            '⚠️ AI Token quota exhausted for growth recommendations ($uid). Skipping.',
          );
          if (showLoadingIndicator) ErrorHandler.hideLoading();
          _isGeneratingRecommendations = false;
          notifyListeners();
          return null;
        }
      }

      // Build context
      String patternContext = '';
      if (recentEntries != null && recentEntries.isNotEmpty) {
        final moods = recentEntries
            .take(5)
            .where((e) => e.mood != null)
            .map((e) => e.mood!.label)
            .toList();
        if (moods.isNotEmpty) {
          patternContext = '\nRecent mood pattern: ${moods.join(" -> ")}\n';
        }
      }

      String goalsContext = '';
      if (linkedGoals != null && linkedGoals.isNotEmpty) {
        goalsContext = '\nUser\'s goals:\n';
        for (var goal in linkedGoals.take(3)) {
          goalsContext += '- ${goal['title']}\n';
        }
      }

      final prompt =
          '''
Based on this diary entry, generate 4-5 high-leverage, personalized growth protocols.

Entry content:
$content

Mood: ${mood?['label'] ?? 'Not specified'}$patternContext$goalsContext

Requirements:
1. Generate exactly 4-5 growth protocols.
2. Each protocol must be a rigorous, highly specific tactical recommendation (12-20 words).
3. Cover: immediate friction mitigation, mental model refinement, and compounding habit architecture.
4. CRITICAL: Do NOT start strings with bullet characters ('•', '-', '*') or numbers—the UI prepends bullets.
5. Highly customized to the actual challenges and goals mentioned.

Return ONLY a valid JSON array of strings:
[
  "Precise tactical action addressing immediate friction or leveraging current momentum (12-20 words)",
  "Cognitive reframing or reflection habit to maintain psychological clarity (12-20 words)",
  "Compounding daily behavioral protocol anchored to active goals (12-20 words)",
  "Strategic boundary or energy-management adjustment for sustained performance (12-20 words)"
]
''';

      final systemPrompt = '''
You are an Elite Behavioral Growth Strategist.
Generate high-impact, actionable protocols rooted in behavioral science and habit engineering.
Avoid generic advice. Be relentlessly specific, tactical, and empowering.
Return ONLY a valid JSON array of strings.
''';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.reasoningAudit,
        contextType: 'recommendation',
        aiUsageSource: 'diary_recommendations',
        sourceTable: 'diary_entries',
        sourceRecordId: entryId,
        maxTokens: 450,
        temperature: 0.8,
      );

      if (!result.isSuccess) {
        throw Exception(result.error ?? 'Failed to generate recommendations');
      }

      final List<dynamic> recsJson = _safeDecodeList(result.response);
      final recommendations = recsJson.map((r) => r.toString()).toList();

      logI('✅ Generated ${recommendations.length} growth recommendations');

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
        AppSnackbar.success(
          'Growth Plan Ready',
          description: '${recommendations.length} personalized tips generated',
        );
      }

      _isGeneratingRecommendations = false;
      notifyListeners();

      return recommendations;
    } catch (e, stackTrace) {
      logE(
        '❌ Error generating recommendations',
        error: e,
        stackTrace: stackTrace,
      );

      _error = e.toString();
      _isGeneratingRecommendations = false;
      notifyListeners();

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
      }

      ErrorHandler.handleError(e, stackTrace, 'Generate recommendations');
      return null;
    }
  }

  // === SECTION ===
  // 🔄 REGENERATE PIPELINES
  // === SECTION ===

  Future<List<Map<String, String>>> regenerateQuestions({
    required String userId,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<Map<String, dynamic>>? previousEntries,
    DateTime? entryDate,
  }) async {
    logI('🔄 Regenerating questions...');
    AppSnackbar.info(title: 'Creating new questions...');

    return generateDailyQuestions(
      userId: userId,
      linkedGoals: linkedGoals,
      linkedTasks: linkedTasks,
      previousEntries: previousEntries,
      entryDate: entryDate,
      showLoadingIndicator: false,
    );
  }

  Future<DiaryInsights?> regenerateInsights({
    required String userId,
    required String entryId,
    required String content,
    String? title,
    Map<String, dynamic>? mood,
    List<Map<String, dynamic>>? qnaAnswers,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<DiaryEntryModel>? recentEntries,
  }) async {
    logI('🔄 Regenerating insights...');
    AppSnackbar.info(title: 'Creating new analysis...');

    return generateAdvancedInsights(
      userId: userId,
      entryId: entryId,
      content: content,
      title: title,
      mood: mood,
      qnaAnswers: qnaAnswers,
      linkedGoals: linkedGoals,
      linkedTasks: linkedTasks,
      recentEntries: recentEntries,
      showLoadingIndicator: false,
    );
  }

  // === SECTION ===
  // 🛠️ HELPERS
  // === SECTION ===

  String _cleanJsonResponse(String response) {
    var cleaned = response.trim();

    // 1. Strip think / reasoning blocks before parsing braces
    cleaned = cleaned
        .replaceAll(
          RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'<reasoning>[\s\S]*?<\/reasoning>', caseSensitive: false),
          '',
        )
        .trim();
    if (cleaned.toLowerCase().startsWith('<think>') ||
        cleaned.toLowerCase().startsWith('<thought>') ||
        cleaned.toLowerCase().startsWith('<reasoning>')) {
      final closeIdx = cleaned.indexOf('>');
      if (closeIdx != -1) cleaned = cleaned.substring(closeIdx + 1).trim();
    }

    cleaned = cleaned.replaceAll('```json', '').replaceAll('```', '').trim();

    final mapStart = cleaned.indexOf('{');
    final mapEnd = cleaned.lastIndexOf('}');
    final listStart = cleaned.indexOf('[');
    final listEnd = cleaned.lastIndexOf(']');

    if (mapStart != -1 && (listStart == -1 || mapStart < listStart)) {
      if (mapEnd != -1 && mapEnd >= mapStart) {
        return cleaned.substring(mapStart, mapEnd + 1);
      }
    } else if (listStart != -1) {
      if (listEnd != -1 && listEnd >= listStart) {
        return cleaned.substring(listStart, listEnd + 1);
      }
    }

    return cleaned;
  }

  Map<String, dynamic> _safeDecodeMap(String response) {
    String cleaned = _cleanJsonResponse(response);

    // 1. Direct attempt
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      if (decoded is List && decoded.isNotEmpty) {
        final merged = <String, dynamic>{};
        for (var item in decoded) {
          if (item is Map) merged.addAll(Map<String, dynamic>.from(item));
        }
        if (merged.isNotEmpty) return merged;
      }
    } catch (_) {}

    // 2. Heal multiple concatenated top-level objects like {...}{...} or {...},{...}
    try {
      final listAttempt = jsonDecode('[$cleaned]');
      if (listAttempt is List) {
        final merged = <String, dynamic>{};
        for (var item in listAttempt) {
          if (item is Map) merged.addAll(Map<String, dynamic>.from(item));
        }
        if (merged.isNotEmpty) return merged;
      }
    } catch (_) {}

    // 3. Fix split top-level objects by replacing `}\s*,?\s*\{\s*"` with `, "`
    try {
      final healed = cleaned
          .replaceAll(RegExp(r'\}\s*,?\s*\{\s*"'), ', "')
          .replaceAll(RegExp(r',\s*\}'), '}')
          .replaceAll(RegExp(r',\s*\]'), ']');
      final decoded = jsonDecode(healed);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}

    // 4. Try matching all JSON blocks `{...}` using regex
    try {
      final blockRegex = RegExp(r'\{[^{}]*\}');
      final matches = blockRegex.allMatches(cleaned);
      if (matches.isNotEmpty) {
        final merged = <String, dynamic>{};
        for (final m in matches) {
          try {
            final block = jsonDecode(m.group(0)!);
            if (block is Map) merged.addAll(Map<String, dynamic>.from(block));
          } catch (_) {}
        }
        if (merged.isNotEmpty) return merged;
      }
    } catch (_) {}

    logW('⚠️ Failed full JSON parse, generating fallback insight structure');
    return {
      'summary': cleaned.length > 300 ? cleaned.substring(0, 300) : cleaned,
    };
  }

  List<dynamic> _safeDecodeList(String response) {
    String cleaned = _cleanJsonResponse(response);

    // 1. Direct attempt
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is List) return decoded;
      if (decoded is Map) {
        if (decoded.containsKey('questions') && decoded['questions'] is List) {
          return decoded['questions'] as List;
        }
        if (decoded.containsKey('recommendations') &&
            decoded['recommendations'] is List) {
          return decoded['recommendations'] as List;
        }
        if (decoded.containsKey('items') && decoded['items'] is List) {
          return decoded['items'] as List;
        }
        return [decoded];
      }
    } catch (_) {}

    // 2. Trailing comma cleanup
    try {
      final healed = cleaned
          .replaceAll(RegExp(r',\s*\}'), '}')
          .replaceAll(RegExp(r',\s*\]'), ']');
      final decoded = jsonDecode(healed);
      if (decoded is List) return decoded;
      if (decoded is Map &&
          decoded.containsKey('questions') &&
          decoded['questions'] is List) {
        return decoded['questions'] as List;
      }
    } catch (_) {}

    // 3. Wrap attempt
    try {
      final decoded = jsonDecode('[$cleaned]');
      if (decoded is List) return decoded;
    } catch (_) {}

    // 4. Regex extraction of individual question objects
    try {
      final objRegex = RegExp(r'\{[^{}]*"question"[^{}]*\}');
      final matches = objRegex.allMatches(cleaned);
      if (matches.isNotEmpty) {
        final list = <dynamic>[];
        for (final m in matches) {
          try {
            final obj = jsonDecode(m.group(0)!);
            if (obj is Map && obj.containsKey('question')) {
              list.add(obj);
            }
          } catch (_) {}
        }
        if (list.isNotEmpty) return list;
      }
    } catch (_) {}

    return [];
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

  String _getTimeOfDay(DateTime date) {
    final hour = date.hour;
    if (hour < 5) return 'Night (very early)';
    if (hour < 12) return 'Morning';
    if (hour < 17) return 'Afternoon';
    if (hour < 21) return 'Evening';
    return 'Night';
  }

  /// Generates instant, high-quality questions for 0ms startup without blocking network calls
  static List<DiaryQnA> getInstantQuestions({DateTime? date}) {
    final d = date ?? DateTime.now();
    final weekday = d.weekday;
    final isWeekend =
        weekday == DateTime.saturday || weekday == DateTime.sunday;

    if (isWeekend) {
      return [
        DiaryQnA(
          qnaNumber: '1',
          type: 'mcq',
          question:
              'How fulfilled do you feel with how you spent your weekend?',
          options:
              'Extremely refreshed|Relaxed and peaceful|Partially productive|Tired and drained',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '2',
          type: 'mcq',
          question: 'What is your primary mindset heading into the new week?',
          options:
              'Determined and excited|Calm and prepared|Slightly anxious|Need more rest',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '3',
          type: 'short_answer',
          question:
              'What was your favorite memory, conversation, or moment of peace today?',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '4',
          type: 'short_answer',
          question:
              'What is one lesson from the past week you want to carry forward?',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '5',
          type: 'short_answer',
          question: 'What is your single most important priority for tomorrow?',
          answer: '',
        ),
      ];
    }

    final bool isStartOfWeek =
        weekday == DateTime.monday || weekday == DateTime.tuesday;
    if (isStartOfWeek) {
      return [
        DiaryQnA(
          qnaNumber: '1',
          type: 'mcq',
          question:
              'How effectively did you manage your focus and energy today?',
          options:
              'Laser focused|Steady & consistent|Felt scattered|Struggled with distractions',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '2',
          type: 'mcq',
          question: 'How did you handle today\'s most demanding task?',
          options:
              'Tackled it early|Made solid progress|Postponed it|Delegated / resolved it',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '3',
          type: 'short_answer',
          question:
              'What was your biggest win or breakthrough today, even if small?',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '4',
          type: 'short_answer',
          question:
              'What friction or obstacle challenged you today, and how did you respond?',
          answer: '',
        ),
        DiaryQnA(
          qnaNumber: '5',
          type: 'short_answer',
          question:
              'What are you genuinely grateful for at the end of this day?',
          answer: '',
        ),
      ];
    }

    return [
      DiaryQnA(
        qnaNumber: '1',
        type: 'mcq',
        question:
            'How would you rate your emotional balance and presence today?',
        options:
            'Grounded and positive|Calm and neutral|Rushed and stressed|Emotionally heavy',
        answer: '',
      ),
      DiaryQnA(
        qnaNumber: '2',
        type: 'mcq',
        question:
            'How close did today\'s actions align with your long-term goals?',
        options:
            'Strong alignment|Decent alignment|Minor deviation|Got completely sidetracked',
        answer: '',
      ),
      DiaryQnA(
        qnaNumber: '3',
        type: 'short_answer',
        question:
            'What did you create, accomplish, or learn that gave you satisfaction today?',
        answer: '',
      ),
      DiaryQnA(
        qnaNumber: '4',
        type: 'short_answer',
        question:
            'If you could redo one decision or reaction from today, what would it be?',
        answer: '',
      ),
      DiaryQnA(
        qnaNumber: '5',
        type: 'short_answer',
        question: 'Who supported or inspired you today, or who can you thank?',
        answer: '',
      ),
    ];
  }

  static const List<Map<String, String>> _curatedMcqBank = [
    {
      'question': 'How steady was your focus during your core work today?',
      'options':
          'Deeply absorbed|Mostly consistent|Fragmented|Struggled to start',
    },
    {
      'question': 'What shaped your emotional state the most today?',
      'options':
          'Meaningful progress|Conversations & people|Rest & solitude|Unexpected stress',
    },
    {
      'question': 'How intentional were your breaks and recovery today?',
      'options':
          'Well balanced|Took brief pauses|Rushed nonstop|Burned out early',
    },
    {
      'question':
          'Which mindset best describes how you handled setbacks today?',
      'options':
          'Curious & adaptable|Calm & patient|Temporarily frustrated|Avoided the issue',
    },
    {
      'question': 'How well did today reflect your top priorities?',
      'options':
          '100% locked in|Mostly aligned|Mixed priorities|Off-track today',
    },
    {
      'question': 'What energized you the most over the past 24 hours?',
      'options':
          'Solving hard problems|Moving my body|Meaningful connection|Creative quiet time',
    },
    {
      'question': 'How clear do you feel heading into tomorrow?',
      'options':
          'Crystal clear|Fairly settled|A bit uncertain|Need to reset tonight',
    },
    {
      'question': 'How kindly did you speak to yourself when plans shifted?',
      'options':
          'Compassionate & calm|Balanced & practical|Slightly critical|Too hard on myself',
    },
    {
      'question':
          'Where did you invest the largest share of your attention today?',
      'options':
          'Long-term growth|Urgent obligations|Others & relationships|Rest & distractions',
    },
    {
      'question': 'What pace did your day feel like overall?',
      'options':
          'Purposeful & steady|Fast & energized|Heavy & slow|Scattered & rushed',
    },
    {
      'question': 'Which time of day did your mind feel sharpest?',
      'options': 'Early morning|Late morning|Afternoon|Evening / late night',
    },
    {
      'question':
          'How well did you protect your mood from outside noise today?',
      'options':
          'Stayed grounded|Mostly resilient|Felt pulled in|Overloaded by external noise',
    },
    {
      'question': 'What type of momentum drove most of your progress today?',
      'options':
          'Deep single-task focus|Checking off small wins|Help or collaboration|Creative sparks',
    },
    {
      'question':
          'How satisfied are you with your digital/screen habits today?',
      'options':
          'Very intentional|Mostly controlled|A few distractions|Lost hours scrolling',
    },
    {
      'question': 'How connected did you feel to your deeper purpose today?',
      'options':
          'Deeply connected|Clearly reminded|Mostly on autopilot|Feeling distant',
    },
    {
      'question':
          'Which physical habit had the biggest impact on your mood today?',
      'options':
          'Quality sleep|Movement or exercise|Clean meals & hydration|Fresh air & sunlight',
    },
    {
      'question': 'When a plan changed today, how fast did you adapt?',
      'options':
          'Adjusted immediately|Took a breather then pivoted|Stayed frustrated briefly|Felt stuck',
    },
    {
      'question':
          'How balanced was effort vs. relaxation in your schedule today?',
      'options':
          'Ideal rhythm|Slightly work-heavy|Slightly slow|Out of balance',
    },
    {
      'question':
          'What best summarizes your biggest takeaway heading into tomorrow?',
      'options':
          'Keep doing what worked|Simplify my list|Start earlier|Prioritize rest & reset',
    },
    {
      'question':
          'How present were you in conversations with people around you today?',
      'options':
          'Warm & attentive|Good short check-ins|A bit distracted|Mostly kept to myself',
    },
    {
      'question': 'What gave you the strongest sense of relief before tonight?',
      'options':
          'Finishing a nagging task|Saying no cleanly|A kind moment|Letting go of perfection',
    },
    {
      'question':
          'If today had one background theme song mood, what would it be?',
      'options':
          'Upbeat & confident|Calm lo-fi focus|Dramatic crescendo|Quiet rain reset',
    },
    {
      'question': 'How closely did your energy match your ambitions today?',
      'options':
          'Fully charged all day|Peaked early then dipped|Built momentum late|Need deep sleep tonight',
    },
  ];

  static const List<String> _curatedShortBank = [
    'What moment today made you pause and appreciate being right where you are?',
    'What choice today moved you noticeably closer to a goal that matters to you?',
    'What drained your energy unexpectedly today, and how can you protect against it tomorrow?',
    'What quiet win from today deserves a little more recognition?',
    'If you could distill today into one honest lesson, what would it be?',
    'What unfinished thought or worry can you put on paper right now so your mind can rest?',
    'How did you respond differently today compared to an older version of yourself?',
    'Which habit felt natural today, and which one felt like friction?',
    'Who made your day lighter today—or who could benefit from a quick thank-you from you?',
    'What is one boundary you honored (or wish you had honored) today?',
    'What gave you a genuine spark of curiosity or inspiration today?',
    'Looking at tomorrow morning, what single step will create the cleanest momentum?',
    'What assumption or story in your head today deserves a gentler second look?',
    'Where did you show courage—even in a tiny, ordinary way—today?',
    'What part of your physical or mental health is asking for attention tonight?',
    'What made you smile or feel quietly proud before the day ended?',
    'What conversation or message lingered in your mind today, and why did it matter?',
    'What task looked intimidating before starting, yet felt lighter once you began?',
    'Where did perfectionism slow you down today, and what would "good enough" have unlocked?',
    'What distraction tempted you most today, and what feeling was underneath it?',
    'What small act of discipline today will your future self thank you for next week?',
    'When did you feel most like your authentic self over the past 24 hours?',
    'What expectation can you release tonight so tomorrow feels lighter and clearer?',
    'What detail of today (a place, phrase, sound, or feeling) do you never want to forget?',
    'How did your morning routine shape the emotional tone of the rest of your day?',
    'What problem did you handle more calmly today than you expected?',
    'If a close friend lived your exact day today, what kind advice would you offer them?',
    'What resource, skill, or strength did you rely on today without even noticing at first?',
    'What can you remove from tomorrow\'s calendar so the essential work can breathe?',
    'What truth did today reveal about what genuinely makes you happy vs. merely busy?',
    'What was the hardest 15 minutes of your day, and what pulled you through it?',
    'What creative idea or sudden clarity popped up when your mind wandered today?',
    'How well did you listen to your body\'s signals for rest, water, or movement today?',
    'What promise to yourself did you keep today—no matter how small?',
    'If today were a single chapter title in your growth story, what would you name it?',
    'What are three small sensory things around you right now that bring calm?',
  ];

  /// Returns a fresh, non-repeating mix of MCQ and open reflection prompts
  /// incorporating optional [linkedGoals] and [linkedTasks] and excluding [excludeQuestions].
  static List<DiaryQnA> getRefreshedInstantQuestions({
    DateTime? date,
    int variation = 1,
    int count = 5,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<String> excludeQuestions = const [],
    bool excludeRecent = false,
  }) {
    final targetCount = count.clamp(4, 10);
    final excludedLower = {
      ...excludeQuestions.map((e) => e.trim().toLowerCase()),
      if (excludeRecent)
        ..._recentSessionQuestions.map((e) => e.trim().toLowerCase()),
    };

    final personalizedShorts = <String>[];
    if (linkedGoals != null && linkedGoals.isNotEmpty) {
      for (final g in linkedGoals.take(2)) {
        final title = (g['title'] ?? g['goal_text'])?.toString().trim() ?? '';
        if (title.isNotEmpty) {
          personalizedShorts.add(
            'What meaningful step or realization shaped your progress toward "$title" today?',
          );
        }
      }
    }
    if (linkedTasks != null && linkedTasks.isNotEmpty) {
      for (final t in linkedTasks.take(2)) {
        final title = (t['title'] ?? t['task_text'])?.toString().trim() ?? '';
        if (title.isNotEmpty) {
          personalizedShorts.add(
            'Reflecting on "$title", what helped it move forward—or created friction—today?',
          );
        }
      }
    }

    final mcqTarget = targetCount <= 5 ? 2 : 3;
    final shortTarget = targetCount - mcqTarget;

    final chosenMcqs = <DiaryQnA>[];
    final mcqLen = _curatedMcqBank.length;
    final mcqStart = ((variation * 5) + (date?.day ?? 1)) % mcqLen;
    for (
      int offset = 0;
      offset < mcqLen && chosenMcqs.length < mcqTarget;
      offset++
    ) {
      final entry = _curatedMcqBank[(mcqStart + offset) % mcqLen];
      final qText = entry['question']!;
      if (!excludedLower.contains(qText.toLowerCase())) {
        excludedLower.add(qText.toLowerCase());
        chosenMcqs.add(
          DiaryQnA(
            qnaNumber: '${chosenMcqs.length + 1}',
            type: 'mcq',
            question: qText,
            options: entry['options'],
            answer: '',
          ),
        );
      }
    }
    // If all MCQs were excluded across many refreshes, wrap cleanly without crashing
    for (int offset = 0; chosenMcqs.length < mcqTarget; offset++) {
      final entry = _curatedMcqBank[(mcqStart + offset) % mcqLen];
      chosenMcqs.add(
        DiaryQnA(
          qnaNumber: '${chosenMcqs.length + 1}',
          type: 'mcq',
          question: entry['question']!,
          options: entry['options'],
          answer: '',
        ),
      );
    }

    final chosenShorts = <DiaryQnA>[];
    // Prioritize personalized goal/task prompts first unless already excluded
    for (final qText in personalizedShorts) {
      if (chosenShorts.length >= shortTarget) break;
      if (excludedLower.add(qText.toLowerCase())) {
        chosenShorts.add(
          DiaryQnA(
            qnaNumber: '${chosenMcqs.length + chosenShorts.length + 1}',
            type: 'short_answer',
            question: qText,
            answer: '',
          ),
        );
      }
    }

    final shortLen = _curatedShortBank.length;
    final shortStart = ((variation * 7) + (date?.weekday ?? 1)) % shortLen;
    for (
      int offset = 0;
      offset < shortLen && chosenShorts.length < shortTarget;
      offset++
    ) {
      final qText = _curatedShortBank[(shortStart + offset) % shortLen];
      if (excludedLower.add(qText.toLowerCase())) {
        chosenShorts.add(
          DiaryQnA(
            qnaNumber: '${chosenMcqs.length + chosenShorts.length + 1}',
            type: 'short_answer',
            question: qText,
            answer: '',
          ),
        );
      }
    }
    for (int offset = 0; chosenShorts.length < shortTarget; offset++) {
      final qText = _curatedShortBank[(shortStart + offset) % shortLen];
      chosenShorts.add(
        DiaryQnA(
          qnaNumber: '${chosenMcqs.length + chosenShorts.length + 1}',
          type: 'short_answer',
          question: qText,
          answer: '',
        ),
      );
    }

    final result = [...chosenMcqs, ...chosenShorts];
    for (int i = 0; i < result.length; i++) {
      result[i] = DiaryQnA(
        qnaNumber: '${i + 1}',
        type: result[i].type,
        question: result[i].question,
        options: result[i].options,
        answer: '',
      );
    }
    return result;
  }

  List<Map<String, String>> _buildFallbackQuestions({
    DateTime? date,
    int count = 5,
    int variation = 0,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<String> excludeQuestions = const [],
    int startNumber = 1,
  }) {
    final bool useRichRotation =
        variation > 0 ||
        excludeQuestions.isNotEmpty ||
        (linkedGoals != null && linkedGoals.isNotEmpty) ||
        (linkedTasks != null && linkedTasks.isNotEmpty) ||
        count > 5;

    final list = useRichRotation
        ? getRefreshedInstantQuestions(
            date: date,
            variation: variation,
            count: count,
            linkedGoals: linkedGoals,
            linkedTasks: linkedTasks,
            excludeQuestions: excludeQuestions,
            excludeRecent: true,
          )
        : getInstantQuestions(date: date);

    int seq = startNumber;
    return list
        .take(count)
        .map(
          (q) => {
            'qna_number': '${seq++}',
            'type': q.type,
            'question': q.question,
            if (q.options != null) 'options': q.options!,
            'answer': q.answer,
          },
        )
        .toList();
  }

  /// Returns true only when [result] came from live Cloud AI or real memory,
  /// never when offline heuristic fallback answered (even under another provider).
  @visibleForTesting
  static bool isRealAiResponse(AiResponseModel result) =>
      result.isSuccess &&
      !result.isOfflineFallback &&
      result.provider != AIProvider.localOffline;

  @visibleForTesting
  List<Map<String, String>> buildFallbackQuestionsForTest({
    DateTime? date,
    int count = 5,
    int variation = 0,
    List<Map<String, dynamic>>? linkedGoals,
    List<Map<String, dynamic>>? linkedTasks,
    List<String> excludeQuestions = const [],
  }) => _buildFallbackQuestions(
    date: date,
    count: count,
    variation: variation,
    linkedGoals: linkedGoals,
    linkedTasks: linkedTasks,
    excludeQuestions: excludeQuestions,
  );

  @visibleForTesting
  List<Map<String, String>> parseAndNormalizeQuestionsForTest(
    String rawResponse, {
    List<String> excludeQuestions = const [],
  }) {
    return _normalizeAiQuestions(
      _safeDecodeList(rawResponse),
      excludeQuestions: excludeQuestions,
    );
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}

// Aliases for compatibility
typedef DiaryAIProvider = DiaryAIService;
typedef DiaryAiService = DiaryAIService;
