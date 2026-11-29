// FILE: lib/features/personal/diary_model/services/diary_ai_service.dart

import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';

import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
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
  String? _error;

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
          .maybeSingle();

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
    int targetQuestionCount = 8;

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
        logI('Device is offline: using instant intelligent questions bank');
        _isGeneratingQuestions = false;
        notifyListeners();
        return _getFallbackIntelligentQuestions(date, targetQuestionCount);
      }

      final ent = await _resolveEntitlements(userId);
      targetQuestionCount = ent.maxDiaryAiQuestions;
      final mcqCount = targetQuestionCount <= 5 ? 2 : 3;
      final shortCount = targetQuestionCount - mcqCount;

      final canUse = await _tokenManager.canUseTokens(
        userId,
        950,
        showSnackbar: showLoadingIndicator,
      );
      if (!canUse) {
        logW(
          '⚠️ AI Token quota exhausted for diary questions ($userId). Using intelligent fallback questions.',
        );
        if (showLoadingIndicator) ErrorHandler.hideLoading();
        _isGeneratingQuestions = false;
        notifyListeners();
        return _getFallbackIntelligentQuestions(date, targetQuestionCount);
      }

      logI(
        '📝 Starting intelligent diary questions generation ($targetQuestionCount questions) for user: $userId',
      );

      final dayOfWeek = _getDayOfWeek(date.weekday);
      final monthName = _getMonthName(date.month);
      final timeOfDay = _getTimeOfDay(date);

      // === Build Context ===
      String goalsContext = '';
      if (linkedGoals != null && linkedGoals.isNotEmpty) {
        goalsContext = '\n\nUser\'s Active Goals:\n';
        for (var goal in linkedGoals.take(5)) {
          goalsContext += '- ${goal['title'] ?? goal['goal_text']}\n';
        }
        logD('Goals context built with ${linkedGoals.length} goals');
      }

      String tasksContext = '';
      if (linkedTasks != null && linkedTasks.isNotEmpty) {
        tasksContext = '\n\nUser\'s Tasks for Today:\n';
        for (var task in linkedTasks.take(5)) {
          final isCompleted = task['is_completed'] == true ? '✓' : '○';
          tasksContext +=
              '$isCompleted ${task['title'] ?? task['task_text']}\n';
        }
        logD('Tasks context built with ${linkedTasks.length} tasks');
      }

      String previousContext = '';
      if (previousEntries != null && previousEntries.isNotEmpty) {
        previousContext = '\n\nRecent Entry Summary (for pattern detection):\n';
        final recentEntry = previousEntries.first;
        if (recentEntry['mood'] != null) {
          previousContext += 'Last mood: ${recentEntry['mood']['label']}\n';
        }
        previousContext +=
            'Note: Create questions that build on recent themes or explore new areas.\n';
      }

      // === Generate Questions ===
      final prompt =
          '''
Generate $targetQuestionCount intelligent and personalized journal reflection questions for $dayOfWeek, ${date.day} $monthName.

Context:
- Date: $dayOfWeek, ${date.day} $monthName ${date.year}
- Time of day: $timeOfDay
- User ID: $userId
$goalsContext$tasksContext$previousContext

Requirements:
1. Create EXACTLY $targetQuestionCount questions (critical for diversity)
2. Mix question types strategically:
   - $mcqCount Multiple Choice Questions (MCQ) with 4-5 diverse options each
   - $shortCount Short Answer Questions (open-ended, thought-provoking)
3. Vary question themes (no repetition):
   - Emotional intelligence (feelings, emotions, responses)
   - Personal growth (learning, challenges, breakthroughs)
   - Goal progress (achievements, milestones, next steps)
   - Relationships (connections, conversations, gratitude)
   - Self-care (wellness, rest, boundaries)
   - Creativity & interests (hobbies, passions, inspiration)
   - Decision-making (choices made, lessons learned)
   - Mindfulness & reflection (presence, awareness, meaning)
4. Make questions:
   - Personal and deeply reflective
   - Related to user's specific goals/tasks when applicable
   - Progressively deeper (start casual, end introspective)
   - Varied in tone (some light, some serious)
5. MCQ options should be:
   - Realistic and mutually exclusive
   - Cover a spectrum of responses
   - Avoid obvious "correct" answers
6. Short answer prompts should:
   - Encourage meaningful self-reflection
   - Be open enough for personal interpretation
   - Support personal growth and insight

Return ONLY a JSON array with this EXACT structure (no markdown, no explanation):
[
  {
    "qna_number": 1,
    "type": "mcq",
    "question": "Question text here?",
    "options": ["Option A", "Option B", "Option C", "Option D"],
    "answer": ""
  },
  {
    "qna_number": 2,
    "type": "short_answer",
    "question": "Question text here?",
    "answer": ""
  }
]
''';

      final systemPrompt =
          '''
You are an expert journal coach and psychologist who creates personalized reflection questions.
Your goal is to help users gain deep self-awareness and personal growth through thoughtful questions.

Guidelines:
1. DIVERSITY: Each question must explore a different aspect of life
2. PERSONALIZATION: Reference their goals, tasks, and patterns when possible
3. PROGRESSION: Questions should flow from lighter to deeper reflection
4. EMPATHY: Show understanding of their unique situation
5. GROWTH-FOCUSED: Questions should foster positive personal development
6. AUTHENTICITY: Questions should feel genuine, not generic

Always return valid JSON only, no additional text or markdown.
Ensure exactly $targetQuestionCount questions with proper formatting.
''';

      final result = await _aiService
          .generateResponse(
            prompt: prompt,
            systemPrompt: systemPrompt,
            taskCategory: NovaTaskCategory.reflectionCoach,
            useCache: true,
            contextType: 'generation',
            aiUsageSource: 'diary_questions_advanced',
            sourceTable: 'diary_entries',
            maxTokens: 850,
            temperature: 0.85,
          )
          .timeout(
            const Duration(seconds: 4),
            onTimeout: () => throw TimeoutException('AI response timed out'),
          );

      if (!result.isSuccess) {
        throw Exception(result.error ?? 'Failed to generate questions');
      }

      final List<dynamic> questionsJson = _safeDecodeList(result.response);

      // Validate and format
      if (questionsJson.length != targetQuestionCount) {
        logW(
          'Generated ${questionsJson.length} questions, expected $targetQuestionCount. Using anyway.',
        );
      }

      final questions = questionsJson.map((q) {
        return {
          'qna_number': q['qna_number'].toString(),
          'type': q['type'] as String,
          'question': q['question'] as String,
          if (q['type'] == 'mcq')
            'options': (q['options'] as List).cast<String>().join('|'),
          'answer': q['answer'] as String? ?? '',
        };
      }).toList();

      if (questions.isEmpty) {
        logW(
          '⚠️ AI returned 0 questions, falling back to intelligent offline questions',
        );
        _isGeneratingQuestions = false;
        notifyListeners();
        return _getFallbackIntelligentQuestions(date, targetQuestionCount);
      }

      logI(
        '✅ Generated ${questions.length} intelligent diary questions successfully',
      );

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
        AppSnackbar.success(
          'Questions Generated',
          description: '${questions.length} personalized questions ready',
        );
      }

      _isGeneratingQuestions = false;
      notifyListeners();

      return questions.take(targetQuestionCount).toList();
    } catch (e) {
      logW(
        '⚠️ AI question generation fallback -> using instant smart questions: $e',
      );

      _isGeneratingQuestions = false;
      notifyListeners();

      if (showLoadingIndicator) {
        ErrorHandler.hideLoading();
      }

      return _getFallbackIntelligentQuestions(date, targetQuestionCount);
    }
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

      final ent = await _resolveEntitlements(userId);
      if (!ent.hasDiaryVoiceOrAi) {
        logW(
          '⚠️ [DiaryAIService] generateAdvancedInsights blocked: User $userId is on tier ${ent.tier.displayName}. Requires Ultimate Elite or Creator VIP.',
        );
        if (showLoadingIndicator) {
          ErrorHandler.hideLoading();
          AppSnackbar.warning(
            'Ultimate Tier Required',
            description:
                'AI Psychological Insights & Reflection require Ultimate Elite (₹99/mo) or Creator VIP.',
          );
        }
        _isGeneratingInsights = false;
        notifyListeners();
        return null;
      }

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

      final ent = await _resolveEntitlements(userId);
      if (!ent.hasDiaryVoiceOrAi) {
        logW(
          '⚠️ [DiaryAIService] analyzeSentimentDetailed blocked: User $userId is on tier ${ent.tier.displayName}. Requires Ultimate Elite or Creator VIP.',
        );
        _isAnalyzingSentiment = false;
        notifyListeners();
        return null;
      }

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
        final ent = await _resolveEntitlements(uid);
        if (!ent.hasDiaryVoiceOrAi) {
          logW(
            '⚠️ [DiaryAIService] generateGrowthRecommendations blocked: User $uid is on tier ${ent.tier.displayName}. Requires Ultimate Elite or Creator VIP.',
          );
          if (showLoadingIndicator) ErrorHandler.hideLoading();
          _isGeneratingRecommendations = false;
          notifyListeners();
          return null;
        }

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

  List<Map<String, String>> _getFallbackIntelligentQuestions([
    DateTime? date,
    int count = 5,
  ]) {
    final list = getInstantQuestions(date: date);
    return list
        .take(count)
        .map(
          (q) => {
            'qna_number': q.qnaNumber,
            'type': q.type,
            'question': q.question,
            if (q.options != null) 'options': q.options!,
            'answer': q.answer,
          },
        )
        .toList();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}

// Aliases for compatibility
typedef DiaryAIProvider = DiaryAIService;
typedef DiaryAiService = DiaryAIService;
