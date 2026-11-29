// FILE: lib/features/personal/task_model/long_goal/services/long_goal_ai_service.dart
// v3.0 – FULLY ALIGNED WITH BUSINESS RULES R1-R11
//
// CHANGELOG from v2.0:
// - R3: All insight methods now return single JSON objects (not wrapped in arrays)
// - R4: Added generateDetailedWeeklyPlan() for structured weekly planning
// - R4: Enhanced generateWeeklyPlan() to be more specific and detailed
// - R6: Modified evaluateSubmissionQuality() to consider both text AND media
// - R10: Added generateInitialWeeklyInsights() for creation-time insights
// - All methods now return proper structured JSON matching schema exactly

import 'dart:convert';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/services/offline_ai_upgrade_manager.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';

class AIOfflineException implements Exception {
  final String message;
  const AIOfflineException([
    this.message =
        'You are currently offline. An active internet connection is required to generate AI goal plans.',
  ]);
  @override
  String toString() => message;
}

class AIQuotaExceededException implements Exception {
  final String message;
  const AIQuotaExceededException([
    this.message =
        'AI token limit reached. Please upgrade your plan or wait for your daily quota to reset.',
  ]);
  @override
  String toString() => message;
}

class AIGenerationException implements Exception {
  final String message;
  const AIGenerationException(this.message);
  @override
  String toString() => message;
}

class LongGoalAIService {
  static final LongGoalAIService _instance = LongGoalAIService._internal();
  factory LongGoalAIService({
    UniversalAIService? aiService,
    TokenManagerService? tokenManager,
  }) {
    if (aiService != null || tokenManager != null) {
      return LongGoalAIService._custom(
        aiService: aiService,
        tokenManager: tokenManager,
      );
    }
    return _instance;
  }

  LongGoalAIService._internal()
    : _aiService = UniversalAIService(),
      _tokenManager = TokenManagerService();

  LongGoalAIService._custom({
    UniversalAIService? aiService,
    TokenManagerService? tokenManager,
  }) : _aiService = aiService ?? UniversalAIService(),
       _tokenManager = tokenManager ?? TokenManagerService();

  final UniversalAIService _aiService;
  final TokenManagerService _tokenManager;

  Map<String, dynamic>? _decodeJsonMap(String raw) {
    try {
      final cleaned = _cleanJson(raw);
      if (cleaned.isEmpty || !cleaned.startsWith('{')) {
        return null;
      }
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (e) {
      logW('JSON decode to Map failed: $e');
    }
    return null;
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // GOAL GENERATION (from user prompt - AI only, no fallback)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<Map<String, String>?> generateGoalFromPrompt({
    required String userId,
    required String prompt,
  }) async {
    if (!await _aiService.hasInternet()) {
      throw const AIOfflineException(
        'An active internet connection is required to create a goal plan. Please connect to the internet and try again.',
      );
    }

    final systemPrompt = '''
You are an expert goal-setting coach. Given a user's idea, generate a structured goal with:
- need: Why this goal is important (1 sentence)
- motivation: What drives the user (1 sentence)
- outcome: The measurable result (1 sentence)

Return ONLY valid JSON: {"need": "...", "motivation": "...", "outcome": "..."}
''';
    final fullPrompt =
        "User idea: $prompt\n\nGenerate need, motivation, outcome.";

    final estimatedTokens = _tokenManager.estimateTokensFromText(fullPrompt);
    if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
      throw const AIQuotaExceededException();
    }

    final response = await _aiService.generateResponse(
      prompt: fullPrompt,
      systemPrompt: systemPrompt,
      taskCategory: NovaTaskCategory.generalChat,
      maxTokens: 200,
      temperature: 0.7,
      sourceTable: 'long_goals',
      sourceRecordId: 'goal_generation',
      contextType: AiConstants.contextGeneration,
      aiUsageSource: 'goal_generation',
    );

    if (!response.isSuccess) {
      final err = response.error?.toLowerCase() ?? '';
      final resp = response.response.toLowerCase();
      if (err.contains('token') ||
          resp.contains('token') ||
          err.contains('quota') ||
          resp.contains('quota')) {
        throw const AIQuotaExceededException();
      }
      if (err.contains('socket') ||
          err.contains('failed host lookup') ||
          err.contains('network') ||
          err.contains('offline') ||
          err.contains('connection refused') ||
          err.contains('connection reset') ||
          err.contains('connection closed')) {
        throw const AIOfflineException();
      }
      throw AIGenerationException(
        response.response.isNotEmpty
            ? response.response
            : (response.error ?? 'Failed to generate goal from prompt.'),
      );
    }

    if (response.response.trim().isNotEmpty) {
      final parsed = _decodeJsonMap(response.response);
      if (parsed != null) {
        return {
          'need': parsed['need']?.toString() ?? '',
          'motivation': parsed['motivation']?.toString() ?? '',
          'outcome': parsed['outcome']?.toString() ?? '',
        };
      }
    }
    throw const AIGenerationException(
      'AI response was empty. Please try again.',
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R4: DETAILED WEEKLY PLAN GENERATION (AI only, no fallback)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// R4: Generate a detailed, goal-specific structured weekly plan with day-to-day breakdown
  Future<WeeklyPlan?> generateDetailedWeeklyPlan({
    required String userId,
    required LongGoalModel goal,
    required int weekNumber,
    int totalWeeks = 4,
    List<String>? workingDays,
  }) async {
    if (!await _aiService.hasInternet()) {
      throw const AIOfflineException(
        'An active internet connection is required to generate AI weekly plans. Please connect to the internet and try again.',
      );
    }

    final context = _buildGoalContext(goal);
    final previousWeeks = _getPreviousWeekSummaries(goal, weekNumber);
    final days =
        workingDays ??
        goal.timeline?.workingDays ??
        const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];

    final prompt =
        '''
You are creating a DETAILED, actionable weekly roadmap for a long-term goal.

Goal Context:
$context

Previous Weeks Progress:
$previousWeeks

Target Week: Week $weekNumber of $totalWeeks
Working Days: ${days.join(', ')}
Hours Planned: ${(goal.timeline?.hoursPerDay ?? 2) * days.length} hours total

Generate a comprehensive, concrete weekly plan with day-to-day actionable tasks for "${goal.title}".
Return JSON with this EXACT structure:
{
  "milestone": "Specific milestone for Week $weekNumber (concise, clear, high-impact)",
  "focus_areas": ["Key Topic 1", "Key Topic 2", "Key Topic 3"],
  "daily_breakdown": {
    ${days.map((d) => '"$d": "Actionable task/lesson for $d"').join(',\n    ')}
  },
  "target_metrics": {
    "target_hours": "${goal.timeline?.hoursPerDay ?? 2}h/day",
    "key_deliverable": "Specific artifact or skill target"
  },
  "motivational_note": "Personalized encouragement for Week $weekNumber."
}

CRITICAL RULES:
1. "daily_breakdown" MUST contain an entry for EVERY working day listed above: ${days.join(', ')}.
2. Each daily task must describe a practical, step-by-step activity (e.g. for Data Science: "Monday: Study NumPy array indexing and broadcasting with code exercises").
3. Do NOT give vague placeholders like "Practice" or "Work on goal". Name specific concepts, tools, or workouts.
4. Return ONLY valid JSON.
''';

    final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
    if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
      throw const AIQuotaExceededException();
    }

    final response = await _aiService.generateResponse(
      prompt: prompt,
      systemPrompt:
          'You are an elite curriculum and goal coach. Return only valid JSON.',
      taskCategory: NovaTaskCategory.reasoningAudit,
      maxTokens: 600,
      temperature: 0.6,
      sourceTable: 'long_goals',
      sourceRecordId: goal.id ?? '',
      contextType: AiConstants.contextGeneration,
      aiUsageSource: 'detailed_weekly_plan',
    );

    if (!response.isSuccess) {
      final err = response.error?.toLowerCase() ?? '';
      final resp = response.response.toLowerCase();
      if (err.contains('token') ||
          resp.contains('token') ||
          err.contains('quota') ||
          resp.contains('quota')) {
        throw const AIQuotaExceededException();
      }
      if (err.contains('socket') ||
          err.contains('failed host lookup') ||
          err.contains('network') ||
          err.contains('offline') ||
          err.contains('connection refused') ||
          err.contains('connection reset') ||
          err.contains('connection closed')) {
        throw const AIOfflineException();
      }
      throw AIGenerationException(
        response.response.isNotEmpty
            ? response.response
            : (response.error ?? 'Failed to generate weekly plan.'),
      );
    }

    if (response.response.trim().isNotEmpty) {
      final parsed = _decodeJsonMap(response.response);
      if (parsed != null) {
        return WeeklyPlan.fromJson(parsed);
      }
    }
    throw const AIGenerationException(
      'AI response was invalid or empty. Please try again.',
    );
  }

  /// Generates progressive, detailed weekly plans with day-to-day schedules for all weeks in one call (AI only).
  Future<List<WeeklyPlan>?> generateComprehensiveMultiWeekPlan({
    required String userId,
    required LongGoalModel goal,
    required int totalWeeks,
    List<String>? workingDays,
  }) async {
    if (!await _aiService.hasInternet()) {
      throw const AIOfflineException(
        'An active internet connection is required to generate AI goal plans. Please connect to the internet and try again.',
      );
    }

    final context = _buildGoalContext(goal);
    final days =
        workingDays ??
        goal.timeline?.workingDays ??
        const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];

    final prompt =
        '''
You are an expert curriculum architect and personal goal coach.
Create a comprehensive, progressive $totalWeeks-week mastery plan for:
$context

Working days per week: ${days.join(', ')}
Hours per day: ${goal.timeline?.hoursPerDay ?? 2} hours

For EVERY week from Week 1 to Week $totalWeeks, provide:
1. "milestone": Clear milestone achieved by the end of that week.
2. "focus_areas": 2 to 4 core subject or skill areas for that week.
3. "daily_breakdown": Specific, actionable day-to-day tasks for EACH of these working days: ${days.join(', ')}.
   (Example for Data Science: Monday: Python & Jupyter setup + variable basics; Tuesday: NumPy arrays and vector math; Wednesday: Pandas DataFrames & loading CSVs; Thursday: Data cleaning & handling nulls; Friday: Build Exploratory Data Analysis mini-project).
4. "target_metrics": Measurable outcomes for that week.
5. "motivational_note": Inspiring guidance for that stage of learning.

Keep each daily task description concise (1 practical sentence per day).
Return ONLY a JSON array with exactly $totalWeeks objects, starting with [ and ending with ]:
[
  {
    "milestone": "Week 1 milestone...",
    "focus_areas": ["...", "..."],
    "daily_breakdown": {
      ${days.map((d) => '"$d": "Task for $d"').join(',\n      ')}
    },
    "target_metrics": { "hours_planned": "${(goal.timeline?.hoursPerDay ?? 2) * days.length}h" },
    "motivational_note": "..."
  }
]
''';

    final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
    if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
      throw const AIQuotaExceededException();
    }

    final response = await _aiService.generateResponse(
      prompt: prompt,
      systemPrompt:
          'You are a master curriculum designer. Return only a valid JSON array of weekly plans with day-to-day schedules.',
      taskCategory: NovaTaskCategory.reasoningAudit,
      maxTokens: 5000,
      temperature: 0.65,
      sourceTable: 'long_goals',
      sourceRecordId: goal.id ?? '',
      contextType: AiConstants.contextGeneration,
      aiUsageSource: 'comprehensive_multi_week_plan',
    );

    if (!response.isSuccess) {
      final err = response.error?.toLowerCase() ?? '';
      final resp = response.response.toLowerCase();
      if (err.contains('token') ||
          resp.contains('token') ||
          err.contains('quota') ||
          resp.contains('quota')) {
        throw const AIQuotaExceededException();
      }
      if (err.contains('socket') ||
          err.contains('failed host lookup') ||
          err.contains('network') ||
          err.contains('offline') ||
          err.contains('connection refused') ||
          err.contains('connection reset') ||
          err.contains('connection closed')) {
        throw const AIOfflineException();
      }
      throw AIGenerationException(
        response.response.isNotEmpty
            ? response.response
            : (response.error ??
                  'Failed to generate comprehensive multi-week plan.'),
      );
    }

    if (response.response.trim().isNotEmpty) {
      final cleaned = _cleanJson(response.response);
      dynamic parsed;
      try {
        parsed = jsonDecode(cleaned);
      } catch (e) {
        logW(
          'Initial multi-week JSON parse failed ($e), attempting truncation repair...',
        );
        final repaired = _repairTruncatedJsonArray(cleaned);
        if (repaired != null) {
          try {
            parsed = jsonDecode(repaired);
          } catch (_) {}
        }
      }

      if (parsed is List) {
        final list = <WeeklyPlan>[];
        for (final item in parsed) {
          if (item is Map<String, dynamic>) {
            try {
              list.add(WeeklyPlan.fromJson(item));
            } catch (_) {}
          }
        }
        if (list.isNotEmpty) return list;
      }
    }
    return null;
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // WEEKLY PLAN GENERATION (simplified - kept for backward compat, AI only)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<Map<String, String>?> generateWeeklyPlan({
    required String userId,
    required LongGoalModel goal,
    required int weekNumber,
    int totalWeeks = 4,
  }) async {
    final detailed = await generateDetailedWeeklyPlan(
      userId: userId,
      goal: goal,
      weekNumber: weekNumber,
      totalWeeks: totalWeeks,
    );
    if (detailed != null) {
      return {
        'weeklyGoal': detailed.milestone ?? 'Week $weekNumber milestone',
        'mood': 'focused',
      };
    }
    throw const AIGenerationException('Weekly plan generation failed.');
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // SUGGESTIONS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<List<String>> generateSuggestions({
    required String userId,
    required LongGoalModel goal,
    int count = 3,
  }) async {
    try {
      final stats = goal.metadata?.overallStats;
      final prompt =
          '''
Goal Context:
- Title: "${goal.title}"
- Category: "${goal.categoryType ?? 'General'}" / "${goal.subTypes ?? 'General'}"
- Strategic Need: ${goal.description?.need ?? 'N/A'}
- Primary Motivation: ${goal.description?.motivation ?? 'N/A'}
- Target Outcome: ${goal.description?.outcome ?? 'N/A'}
- Performance Stats: Progress ${stats?.totalProgress ?? 0}% | Completed ${stats?.totalCompletedDays ?? 0} days | Missed ${stats?.totalMissedDays ?? 0} days | Rating: ${stats?.averageRating ?? 0.0}/5.0

Act as an Elite Strategic Goal Coach. Generate exactly $count high-impact, professional, practical suggestions to optimize the user's execution trajectory.
Constraints:
- 12 to 18 words per suggestion
- Tactical, direct, and actionable
- Return strictly a JSON array of strings: ["suggestion1", "suggestion2", ...]
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackSuggestions(goal, count);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an elite strategic goal coach. Return strictly a JSON array of actionable strings.',
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 220,
        temperature: 0.5,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'suggestions',
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final cleaned = _cleanJson(response.response);
        if (cleaned.startsWith('[')) {
          final parsed = jsonDecode(cleaned);
          if (parsed is List) {
            return AiMarkdownCleaner.cleanList(parsed).take(count).toList();
          }
        }
      }
      return _fallbackSuggestions(goal, count);
    } catch (e) {
      logE('❌ generateSuggestions error', error: e);
      return _fallbackSuggestions(goal, count);
    }
  }

  List<String> _fallbackSuggestions(LongGoalModel goal, int count) {
    final progress = goal.metadata?.overallStats?.totalProgress ?? 0;
    final missedDays = goal.metadata?.overallStats?.totalMissedDays ?? 0;
    final suggestions = <String>[];
    if (progress < 40) {
      suggestions.add(
        'Deconstruct upcoming weekly targets into 30-minute daily micro-deliverables to reduce startup friction.',
      );
      suggestions.add(
        'Pre-commit scheduled focus windows 24 hours prior to eliminate daily decision fatigue.',
      );
    } else if (progress < 80) {
      suggestions.add(
        'Lock in weekly Sunday retrospectives to recalibrate task difficulty against milestone timelines.',
      );
      suggestions.add(
        'Incorporate visual evidence and quantitative metrics into daily logs to maximize verification score.',
      );
    } else {
      suggestions.add(
        'Conduct final milestone review and compile documentation artifacts for comprehensive goal completion.',
      );
      suggestions.add(
        'Formulate post-goal sustainment habits to retain newly acquired domain competencies.',
      );
    }
    if (missedDays > 0) {
      suggestions.add(
        'Establish calendar lockouts across working days to prevent session slippage and maintain momentum.',
      );
    }
    suggestions.add(
      'Document detailed daily reflections immediately post-session to capture peak conceptual insights.',
    );
    return suggestions.take(count).toList();
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R2: DAILY PROGRESS VERIFICATION (authenticity + scoring)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// R2: Verify authenticity and compute metrics (progress, rating, points)
  Future<DailyProgressResult> verifyDailyProgress({
    required String userId,
    required LongGoalModel goal,
    required List<DailyFeedbackEntry> dayFeedbacks,
    required String weekId,
    required DateTime scheduledDate,
  }) async {
    try {
      final combinedText = dayFeedbacks
          .map((f) => f.content?.feedbackText ?? '')
          .where((t) => t.isNotEmpty)
          .join('\n')
          .trim();
      final hasMedia = dayFeedbacks.any((f) => f.hasMedia);
      final mediaUrls = dayFeedbacks
          .expand((f) => f.content?.mediaUrls?.map((u) => u.url) ?? [])
          .toList();
      final learnings = dayFeedbacks
          .expand((f) => f.content?.keyLearnings ?? <String>[])
          .where((l) => l.trim().isNotEmpty)
          .toList();
      final challenges = dayFeedbacks
          .expand((f) => f.content?.challengesFaced ?? <String>[])
          .where((c) => c.trim().isNotEmpty)
          .toList();

      final wordCount = combinedText.isEmpty
          ? 0
          : combinedText
                .split(RegExp(r'\s+'))
                .where((w) => w.isNotEmpty)
                .length;

      final prompt =
          '''
You are an expert AI evaluator verifying daily goal execution authenticity and quality for a long-term goal.

Goal Context:
- Title: "${goal.title}"
- Category: "${goal.categoryType ?? 'General'}" / "${goal.subTypes ?? 'General'}"
- Need: ${goal.description?.need ?? 'N/A'}
- Motivation: ${goal.description?.motivation ?? 'N/A'}
- Outcome: ${goal.description?.outcome ?? 'N/A'}
- Scheduled Date: ${scheduledDate.toIso8601String().split('T').first}
- Target Week: $weekId

User Submission:
- Feedback Text: "$combinedText" (Word count: $wordCount)
- Media Attached: ${mediaUrls.length} file(s)
- Key Learnings: ${learnings.length}
- Challenges Faced: ${challenges.length}

EVALUATION RUBRIC:
1. text_quality (0-40 pts): Depth, effort, clarity, reflection detail.
2. goal_alignment (0-25 pts): Relevance to "${goal.title}" and outcome "${goal.description?.outcome}".
3. evidence_authenticity (0-20 pts): Real progress indicators, photos/videos, concrete specifics.
4. key_takeaways (0-15 pts): Meaningful reflections, learnings, actionable next steps.

Return ONLY valid JSON with this EXACT structure:
{
  "assessment": {
    "text_quality": {"score": 30, "explanation": "..."},
    "goal_alignment": {"score": 20, "explanation": "..."},
    "evidence_authenticity": {"score": 15, "explanation": "..."},
    "key_takeaways": {"score": 10, "explanation": "..."}
  },
  "quality_score": 75,
  "verified": true,
  "suggested_points": 35,
  "rating": 4.2,
  "reason": "Clear progress toward milestone with actionable reflections."
}

RULES:
- Set "verified" = true ONLY if quality_score >= 35 and submission is authentic and aligned.
- "suggested_points": Base points (15) + (quality_score / 10).round() + media bonus (up to 10), capped at 50 max.
- "rating": 1.0 to 5.0 composite rating based on quality and completeness.
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return calculateFallbackDailyProgress(dayFeedbacks, goal);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an authenticity and quality verifier for long term goals. Return ONLY valid JSON.',
        taskCategory: NovaTaskCategory.strictJudge,
        maxTokens: 400,
        temperature: 0.2,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'daily_verification',
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final parsed = _decodeJsonMap(response.response);
        if (parsed == null) {
          return calculateFallbackDailyProgress(dayFeedbacks, goal);
        }

        final rawQScore = (parsed['quality_score'] as num?)?.toInt();
        final assessment = parsed['assessment'] as Map<String, dynamic>?;
        int computedScore = 0;
        if (assessment != null) {
          computedScore +=
              ((assessment['text_quality']?['score'] as num?)?.toInt() ?? 0);
          computedScore +=
              ((assessment['goal_alignment']?['score'] as num?)?.toInt() ?? 0);
          computedScore +=
              ((assessment['evidence_authenticity']?['score'] as num?)
                  ?.toInt() ??
              0);
          computedScore +=
              ((assessment['key_takeaways']?['score'] as num?)?.toInt() ?? 0);
        }

        final qScore =
            (rawQScore ??
                    (computedScore > 0 ? computedScore : null) ??
                    calculateFeedbackQualityScore(
                      wordCount: wordCount,
                      mediaCount: mediaUrls.length,
                      isOnTime: true,
                      learningsCount: learnings.length,
                      challengesCount: challenges.length,
                    ))
                .clamp(0, 100);

        final verified = (parsed['verified'] == true) && (qScore >= 35);
        final reason =
            parsed['reason']?.toString() ??
            (verified
                ? 'AI verified: authentic goal progress.'
                : 'AI verification: insufficient depth or evidence.');

        int suggestedPoints =
            (parsed['suggested_points'] as num?)?.toInt() ??
            (parsed['suggestedPoints'] as num?)?.toInt() ??
            0;

        if (suggestedPoints <= 0 && verified) {
          suggestedPoints = (15 + (qScore / 10).round() + (hasMedia ? 6 : 0))
              .clamp(15, 50);
        } else {
          suggestedPoints = suggestedPoints.clamp(0, 50);
        }

        final qualityRating =
            (parsed['rating'] as num?)?.toDouble() ??
            (parsed['qualityRating'] as num?)?.toDouble() ??
            (verified ? (1.0 + (qScore / 25.0)).clamp(1.0, 5.0) : 1.0);

        final tier = mapQualityScoreToTier(qScore);

        return DailyProgressResult(
          verified: verified,
          reason: reason,
          suggestedPoints: verified ? suggestedPoints : 0,
          qualityRating: (qualityRating * 10).roundToDouble() / 10.0,
          submissionQuality: verified ? tier : 'insufficient',
          qualityScore: qScore,
        );
      }
      return calculateFallbackDailyProgress(dayFeedbacks, goal);
    } catch (e, stack) {
      logE('❌ verifyDailyProgress error', error: e, stackTrace: stack);
      return calculateFallbackDailyProgress(dayFeedbacks, goal);
    }
  }

  DailyProgressResult calculateFallbackDailyProgress(
    List<DailyFeedbackEntry> dayFeedbacks,
    LongGoalModel goal,
  ) {
    final combinedText = dayFeedbacks
        .map((f) => f.content?.feedbackText ?? '')
        .where((t) => t.isNotEmpty)
        .join('\n')
        .trim();
    final wordCount = combinedText.isEmpty
        ? 0
        : combinedText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final mediaCount = dayFeedbacks
        .expand((f) => f.content?.mediaUrls ?? [])
        .length;
    final learningsCount = dayFeedbacks
        .expand((f) => f.content?.keyLearnings ?? <String>[])
        .length;
    final challengesCount = dayFeedbacks
        .expand((f) => f.content?.challengesFaced ?? <String>[])
        .length;

    final qScore = calculateFeedbackQualityScore(
      wordCount: wordCount,
      mediaCount: mediaCount,
      isOnTime: true,
      learningsCount: learningsCount,
      challengesCount: challengesCount,
    );

    final isVerified = qScore >= 35 && (wordCount >= 5 || mediaCount > 0);
    final tier = mapQualityScoreToTier(qScore);

    // Standard points calculation (capped at 50)
    int points = 15;
    if (wordCount >= 5 || mediaCount > 0) {
      points += (qScore / 10).round().clamp(1, 10);
    }
    if (mediaCount > 0) {
      points += (mediaCount * 3).clamp(3, 10);
    }
    points = points.clamp(0, 50);

    // Composite Rating (1.0 to 5.0)
    final completionRatio = (points / 50.0).clamp(0.0, 1.0);
    final qualityRatio = (qScore / 100.0).clamp(0.0, 1.0);
    final evidenceRatio =
        (mediaCount > 0 ? 0.7 : 0.0) + (wordCount >= 30 ? 0.3 : 0.0);
    final composite =
        (0.40 * completionRatio + 0.40 * qualityRatio + 0.20 * evidenceRatio)
            .clamp(0.0, 1.0);
    final rating = ((1.0 + 4.0 * composite) * 10).roundToDouble() / 10.0;

    return DailyProgressResult(
      verified: isVerified,
      reason: isVerified
          ? 'Local calculation: authentic goal submission.'
          : 'Local calculation: insufficient quality or evidence.',
      suggestedPoints: isVerified ? points : 0,
      qualityRating: isVerified ? rating : 1.0,
      submissionQuality: isVerified ? tier : 'insufficient',
      qualityScore: qScore,
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R6: SUBMISSION QUALITY EVALUATION (6-tier, text + media)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// R6: Evaluate quality considering BOTH text AND media presence
  Future<String> evaluateSubmissionQuality({
    required String userId,
    required LongGoalModel goal,
    required String feedbackText,
    required bool hasMedia,
  }) async {
    try {
      final prompt =
          '''
Evaluate the quality of this daily feedback submission for the goal "${goal.title}".

Feedback text: "$feedbackText"
Media attached: ${hasMedia ? 'Yes' : 'No'}

Goal outcome: ${goal.description?.outcome ?? 'N/A'}

Assess how well the feedback aligns with the goal. Consider:
1. Relevance to goal outcome
2. Depth and detail of reflection
3. Presence of media (photos/videos add authenticity)
4. Actionable insights or learnings

Return ONLY ONE of these exact words (lowercase):
exceptional, excellent, good, fair, poor, insufficient

Guidelines:
- exceptional: Deeply aligned, detailed, includes media, actionable insights
- excellent: Strong alignment, detailed, may include media
- good: Relevant, decent detail
- fair: Somewhat relevant, basic detail
- poor: Weak relevance or minimal detail
- insufficient: No meaningful content or completely off-topic
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackQuality(feedbackText, hasMedia);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are a strict quality evaluator. Return ONLY the exact quality word.',
        taskCategory: NovaTaskCategory.strictJudge,
        maxTokens: 150,
        temperature: 0.1,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'quality_evaluation',
      );

      if (response.isSuccess) {
        final val = response.response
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
            .replaceAll(
              RegExp(r'Thinking Process:[\s\S]*?\n\n', caseSensitive: false),
              '',
            )
            .trim()
            .toLowerCase();
        const valid = [
          'exceptional',
          'excellent',
          'good',
          'fair',
          'poor',
          'insufficient',
        ];
        for (var v in valid) {
          if (val.contains(v)) return v;
        }
      }
      return _fallbackQuality(feedbackText, hasMedia);
    } catch (e) {
      logE('❌ evaluateSubmissionQuality error', error: e);
      return _fallbackQuality(feedbackText, hasMedia);
    }
  }

  String _fallbackQuality(String text, bool hasMedia) {
    if (text.isEmpty) return 'insufficient';
    final wordCount = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final mediaCount = hasMedia ? 1 : 0;
    final qScore = calculateFeedbackQualityScore(
      wordCount: wordCount,
      mediaCount: mediaCount,
      isOnTime: true,
    );
    return mapQualityScoreToTier(qScore);
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // CAPTION GENERATION
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<String?> generateCaption({
    required String userId,
    required LongGoalModel goal,
  }) async {
    try {
      final stats = goal.metadata?.overallStats;
      final progress = stats?.totalProgress ?? 0;
      final weeks = goal.weeklyInfo?.weeks ?? [];
      final completedWeeks = weeks.where((w) => w.isCompleted == true).length;

      final context =
          '''
Goal: ${goal.title}
Progress: $progress%
Completed Weeks: $completedWeeks / ${weeks.length}
''';

      final prompt =
          '''
Generate a short, motivational caption (max 120 chars) for sharing this goal update.
$context
Caption:
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackCaption(progress);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'Write catchy, positive captions for goal progress posts.',
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 250,
        temperature: 0.7,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextGeneration,
        aiUsageSource: 'caption_generation',
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final cleanCaption = AiMarkdownCleaner.clean(response.response)
            .replaceAll(RegExp(r'^Caption:\s*', caseSensitive: false), '')
            .replaceAll(RegExp(r'^["\s:]+|["\s]+$'), '')
            .trim();
        if (cleanCaption.isNotEmpty) {
          return cleanCaption.substring(0, cleanCaption.length.clamp(0, 120));
        }
      }
      return _fallbackCaption(progress);
    } catch (e) {
      logE('❌ generateCaption error', error: e);
      return _fallbackCaption(0);
    }
  }

  String _fallbackCaption(int progress) {
    return progress >= 80
        ? 'Almost there! 🎯 Staying committed pays off.'
        : 'Making steady progress, one day at a time. 💪';
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R3: GOAL INSIGHTS GENERATION (single structured object)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<Map<String, dynamic>?> generateGoalInsights({
    required String userId,
    required LongGoalModel goal,
  }) async {
    try {
      final stats = goal.metadata?.overallStats;
      final weeks = goal.weeklyInfo?.weeks ?? [];
      final completedWeeks = weeks.where((w) => w.isCompleted == true).length;
      final workingDays = (goal.timeline?.workingDays ?? []).join(', ');

      final prompt =
          '''
Analyze this strategic long-term goal:
Goal: "${goal.title}"
Category: "${goal.categoryType ?? 'General'}" / "${goal.subTypes ?? 'General'}"
Core Need: ${goal.description?.need ?? 'N/A'}
Primary Motivation: ${goal.description?.motivation ?? 'N/A'}
Target Outcome: ${goal.description?.outcome ?? 'N/A'}
Timeline: ${goal.timeline?.startDate ?? 'N/A'} → ${goal.timeline?.endDate ?? 'N/A'} | Working Days: $workingDays (${goal.timeline?.hoursPerDay ?? 1}h/day)

Performance Metrics:
- Overall Progress: ${stats?.totalProgress ?? 0}%
- Average Rating: ${stats?.averageRating ?? 0.0}/5.0
- Completed Days: ${stats?.totalCompletedDays ?? 0} | Missed Days: ${stats?.totalMissedDays ?? 0}
- Habit Completion Rate: ${stats?.completionRate ?? 0}%
- Milestone Weeks: $completedWeeks / ${weeks.length} completed

Act as an Elite Strategic Goal Architect & Cognitive Performance Specialist. Provide a rigorous, professional goal retrospective.
Guidelines for bullet strings:
- Each bullet MUST be a substantive, domain-specific analytical sentence (12-22 words).
- Do NOT prepend bullet characters (• or -) inside the strings.
- Focus on structural velocity, friction mitigation, milestone trajectory, and tangible deliverables.

Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "Strategic Trajectory: Maintained focused alignment toward \\"${goal.title}\\" with verified milestone completion.",
    "Execution Consistency: Sustained scheduled working sessions with reliable adherence to target deliverables."
  ],
  "areas_for_improvement": [
    "Schedule Vulnerability: Protect against sporadic missed sessions by locking weekly calendar slots in advance.",
    "Evidence Richness: Supplement milestone logs with quantitative metrics and visual documentation."
  ],
  "patterns": {
    "most_productive_day": "Saturday",
    "challenging_day": "Monday",
    "average_session_duration": "${goal.timeline?.hoursPerDay ?? 1} hours",
    "best_time_performance": "${goal.timeline?.dailyTimeSlot?.startTime ?? 'Morning'}",
    "peak_performance_weeks": ["week_1", "week_2"],
    "weather_preference": "Indoor focus",
    "consistency_trend": "${(stats?.completionRate ?? 0) >= 65 ? 'Upward / High' : 'Developing'}"
  },
  "predictions": {
    "estimated_goal_completion": "${goal.timeline?.endDate ?? 'On schedule'}",
    "projected_marathon_time": "N/A",
    "success_probability": ${((stats?.totalProgress ?? 0) * 0.5 + (stats?.completionRate ?? 0) * 0.3 + 20).round().clamp(20, 98)},
    "readiness_score": ${(((stats?.totalProgress ?? 0) / 10.0 * 0.6) + ((stats?.averageRating ?? 3.5) * 0.8)).clamp(1.0, 10.0).toStringAsFixed(1)}
  },
  "recommendations": [
    "Execute a weekly Sunday retrospective to recalibrate the upcoming milestone requirements.",
    "Attach verifiable media and concrete work artifacts to each daily log to maximize authentication score.",
    "Structure sessions around 45-minute deep work intervals with minimal cognitive distraction."
  ],
  "achievements": [
    "Validated initial milestones toward \\"${goal.title}\\"."
  ],
  "comparison_to_peers": {
    "percentile": ${((stats?.completionRate ?? 50) * 0.85 + 15).round().clamp(25, 98)},
    "message": "${(stats?.completionRate ?? 0) >= 70 ? 'Top tier execution outperforming standard milestone benchmarks.' : 'Solid progress tracking alongside committed goal cohorts.'}",
    "top_categories": ["${goal.categoryType ?? 'General'}", "Strategic Planning"]
  }
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackGoalInsights(goal);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an elite strategic goal architect. Return strictly valid JSON starting with { and ending with }.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 550,
        temperature: 0.5,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'goal_insights',
      );

      if (response.isSuccess) {
        final parsed = _decodeJsonMap(response.response);
        if (parsed != null) return _sanitizeInsightsMap(parsed);
      }
      return _fallbackGoalInsights(goal);
    } catch (e) {
      logE('❌ generateGoalInsights error', error: e);
      return _fallbackGoalInsights(goal);
    }
  }

  Map<String, dynamic> _fallbackGoalInsights(LongGoalModel goal) {
    if (goal.id != null && goal.id!.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'long_goal_insights',
        recordId: goal.id!,
        userId: goal.userId ?? '',
      );
    }
    final stats = goal.metadata?.overallStats;
    final progress = stats?.totalProgress ?? 0;
    final rating = stats?.averageRating ?? 0.0;
    final completionRate = stats?.completionRate ?? 0;
    final completedDays = stats?.totalCompletedDays ?? 0;
    final missedDays = stats?.totalMissedDays ?? 0;

    // Analyze day frequency patterns
    final dayCounts = <String, int>{};
    final dayRatings = <String, List<double>>{};
    final peakWeeks = <String>[];

    for (final log in goal.feedback?.weeklyLogs ?? <WeeklyLog>[]) {
      int weekCompleted = 0;
      for (final fb in log.dailyFeedbacks ?? <DailyFeedbackEntry>[]) {
        if (fb.metrics?.isComplete == true) {
          weekCompleted++;
          final day = fb.dayOfWeek ?? 'Unknown';
          dayCounts[day] = (dayCounts[day] ?? 0) + 1;
          if (fb.metrics?.rating != null) {
            dayRatings.putIfAbsent(day, () => []).add(fb.metrics!.rating!);
          }
        }
      }
      if (weekCompleted >= 3) {
        peakWeeks.add(log.weekId ?? 'week_${log.weekNumber}');
      }
    }

    String bestDay = 'Saturday';
    int maxCount = -1;
    dayCounts.forEach((day, count) {
      if (count > maxCount) {
        maxCount = count;
        bestDay = day;
      }
    });

    final dynamicStrengths = <String>[
      if (completedDays > 0)
        'Execution Discipline: Maintained reliable habit consistency with $completedDays total completed session(s).',
      if (rating >= 3.5)
        'Quality Output: Delivered comprehensive reflections sustaining an average rating of ${rating.toStringAsFixed(1)}/5.0.',
      if (completionRate >= 60)
        'Schedule Adherence: Demonstrated high commitment with a $completionRate% completion rate across working days.',
      if (progress >= 50)
        'Major Trajectory Win: Surpassed the 50% milestone mark ($progress% total goal progress).',
      'Strategic Orientation: Retained structured operational alignment toward "${goal.title}".',
    ];

    final dynamicAreas = <String>[
      if (missedDays > 0)
        'Mitigate Schedule Attrition: Eliminate $missedDays missed session(s) by locking calendar slots 24 hours prior.',
      if (rating < 3.5 && completedDays > 0)
        'Verification Rigor: Incorporate multimedia evidence and quantitative reflections to boost ratings.',
      if (completionRate < 60)
        'Cadence Stability: Improve weekly session adherence across all designated working days.',
      'Milestone Momentum: Protect focus blocks against competing calendar commitments.',
    ];

    final percentile = ((completionRate * 0.9 + (rating / 5.0) * 10))
        .round()
        .clamp(25, 98);
    final successProbability =
        ((progress * 0.5) + (completionRate * 0.3) + (rating * 4))
            .round()
            .clamp(20, 98);
    final readinessScore = ((progress / 10.0 * 0.6) + (rating * 0.8)).clamp(
      1.0,
      10.0,
    );

    return {
      'strengths': dynamicStrengths.take(4).toList(),
      'areas_for_improvement': dynamicAreas.take(3).toList(),
      'patterns': {
        'most_productive_day': bestDay,
        'challenging_day': missedDays > 0 ? 'Monday' : 'Midweek',
        'average_session_duration': '${goal.timeline?.hoursPerDay ?? 1} hours',
        'best_time_performance':
            goal.timeline?.dailyTimeSlot?.startTime ?? 'Morning',
        'peak_performance_weeks': peakWeeks.isNotEmpty ? peakWeeks : ['week_1'],
        'consistency_trend': completionRate >= 70
            ? 'Upward / High'
            : 'Developing',
      },
      'predictions': {
        'estimated_goal_completion': goal.timeline?.endDate ?? 'On schedule',
        'success_probability': successProbability,
        'readiness_score': (readinessScore * 10).roundToDouble() / 10.0,
      },
      'recommendations': [
        'Document detailed qualitative feedback immediately following each scheduled working session.',
        'Attach photo or video evidence to ensure high authenticity and top-tier reward points.',
        'Review weekly insights every Sunday to fine-tune the subsequent week\'s action plan.',
      ],
      'achievements': [
        if (completedDays >= 1)
          'First milestones activated toward goal outcome',
        if (progress >= 25)
          'Quarter-century milestone achieved (25% completed)',
        if (progress >= 50) 'Halfway milestone validated (50% completed)',
        if (rating >= 4.0) 'Excellence in execution recognition',
      ],
      'comparison_to_peers': {
        'percentile': percentile,
        'message': percentile >= 75
            ? 'Top performer: outperforming $percentile% of goal achievers in this category.'
            : 'Steady progress: tracking within the $percentile-th percentile for similar goals.',
        'top_categories': [
          goal.categoryType ?? 'General',
          goal.subTypes ?? 'General',
        ],
      },
    };
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R3: WEEKLY INSIGHTS GENERATION (single structured object)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<Map<String, dynamic>?> generateWeeklyInsights({
    required String userId,
    required LongGoalModel goal,
    required WeeklyLog weeklyLog,
  }) async {
    try {
      final days = weeklyLog.dailyFeedbacks ?? <DailyFeedbackEntry>[];
      final feedbackCount = weeklyLog.totalDailyFeedbacks ?? days.length;
      final completedDays = days
          .where((d) => d.metrics?.isComplete == true)
          .length;
      final daysSummary = days
          .take(5)
          .map((d) {
            final text = d.content?.feedbackText ?? '';
            final learnings = (d.content?.keyLearnings ?? []).join(', ');
            final challenges = (d.content?.challengesFaced ?? []).join(', ');
            return '${d.dayOfWeek ?? 'Day'}: "${text.length > 80 ? text.substring(0, 80) : text}"${learnings.isNotEmpty ? ' [Learned: $learnings]' : ''}${challenges.isNotEmpty ? ' [Challenge: $challenges]' : ''}';
          })
          .join('\n');

      final prompt =
          '''
Analyze Week ${weeklyLog.weekNumber ?? 1} performance for long-term goal "${goal.title}".
Category: "${goal.categoryType ?? 'General'}" / "${goal.subTypes ?? 'General'}"
Outcome Target: ${goal.description?.outcome ?? 'N/A'}
Week Metrics:
- Completed Sessions: $completedDays / ${(goal.timeline?.workingDays ?? []).length} planned
- Total Daily Logs: $feedbackCount
- Working Hours Target: ${(goal.timeline?.hoursPerDay ?? 1) * (goal.timeline?.workingDays?.length ?? 5)}h/week

Daily Logs Summary:
${daysSummary.isNotEmpty ? daysSummary : 'No session logs recorded'}

Act as an Executive Performance Evaluator. Produce an articulate, high-density weekly retrospective.
Guidelines for bullet strings:
- Each bullet MUST be a substantive, domain-rich analytical sentence (12-20 words).
- Do NOT prepend bullet characters (• or -) inside strings.
- Evaluate execution cadence, conceptual retention, and strategic milestone pacing.

Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "Milestone Velocity: Successfully completed $completedDays scheduled working sessions in Week ${weeklyLog.weekNumber ?? 1}.",
    "Focus Adherence: Maintained targeted session duration aligned with the broader \\"${goal.title}\\" outcome."
  ],
  "areas_for_improvement": [
    "Cadence Preservation: Eliminate gap days by pre-scheduling focus blocks before the week begins.",
    "Documentation Precision: Document explicit key learnings and challenges in every daily feedback entry."
  ],
  "patterns": {
    "best_day": "${days.isNotEmpty ? (days.first.dayOfWeek ?? 'Saturday') : 'Midweek'}",
    "challenging_day": "${completedDays < (goal.timeline?.workingDays?.length ?? 5) ? 'Monday' : 'None'}",
    "average_pace": "${goal.timeline?.hoursPerDay ?? 1} hours / session",
    "total_distance": "N/A"
  },
  "recommendations": [
    "Pre-commit session time blocks on the calendar 24 hours prior to eliminate decision fatigue.",
    "Conduct a 10-minute Sunday review to align upcoming daily tasks with Week ${(weeklyLog.weekNumber ?? 1) + 1} milestones."
  ],
  "achievements": [
    "Week ${weeklyLog.weekNumber ?? 1} milestones logged and evaluated."
  ]
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackWeeklyInsights(weeklyLog, goal);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an executive performance evaluator. Return strictly valid JSON starting with { and ending with }.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 420,
        temperature: 0.5,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'weekly_insights',
      );

      if (response.isSuccess) {
        final parsed = _decodeJsonMap(response.response);
        if (parsed != null) return _sanitizeInsightsMap(parsed);
      }
      return _fallbackWeeklyInsights(weeklyLog, goal);
    } catch (e) {
      logE('❌ generateWeeklyInsights error', error: e);
      return _fallbackWeeklyInsights(weeklyLog, goal);
    }
  }

  Map<String, dynamic> _fallbackWeeklyInsights(
    WeeklyLog weeklyLog,
    LongGoalModel goal,
  ) {
    if (goal.id != null && goal.id!.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'long_goal_insights',
        recordId: goal.id!,
        userId: goal.userId ?? '',
      );
    }
    final days = weeklyLog.dailyFeedbacks ?? <DailyFeedbackEntry>[];
    final completedCount = days
        .where((d) => d.metrics?.isComplete == true)
        .length;
    final totalWords = days.fold<int>(
      0,
      (sum, d) =>
          sum + (d.content?.feedbackText?.split(RegExp(r'\s+')).length ?? 0),
    );
    final hasMedia = days.any((d) => d.hasMedia);

    return {
      'strengths': [
        'Cadence Retention: Successfully completed $completedCount active session(s) in Week ${weeklyLog.weekNumber ?? 1}.',
        if (totalWords > 50)
          'Reflective Quality: Provided detailed documentation with thorough session takeaways.',
        if (hasMedia)
          'Evidence Rigor: Uploaded authentic media proof verifying task completion.',
      ],
      'areas_for_improvement': [
        if (completedCount < 3)
          'Session Consistency: Aim for at least 3-4 structured focus sessions per week.',
        'Learning Integration: Continue documenting explicit takeaways and friction points.',
      ],
      'patterns': {
        'best_day': days.isNotEmpty
            ? (days.first.dayOfWeek ?? 'Saturday')
            : 'Saturday',
        'challenging_day': 'Monday',
        'average_pace': '${goal.timeline?.hoursPerDay ?? 1} hours / session',
      },
      'recommendations': [
        'Set automated calendar alerts before each scheduled working window.',
        'Review weekly milestones every Sunday evening to maintain broader outcome clarity.',
      ],
      'achievements': [
        if (completedCount > 0)
          'Week ${weeklyLog.weekNumber ?? 1} milestone progression logged',
      ],
    };
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R10: INITIAL WEEKLY INSIGHTS (for week 1 at creation)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<Map<String, dynamic>?> generateInitialWeeklyInsights({
    required String userId,
    required LongGoalModel goal,
    required int weekNumber,
    WeeklyPlan? weeklyPlan,
  }) async {
    try {
      final planSummary = weeklyPlan != null
          ? 'Milestone: ${weeklyPlan.milestone}\nFocus Areas: ${weeklyPlan.focusAreas?.join(', ')}'
          : 'No detailed plan generated yet';

      final prompt =
          '''
Generate foundational initial insights for Week $weekNumber of strategic goal "${goal.title}".
Category: "${goal.categoryType ?? 'General'}" / "${goal.subTypes ?? 'General'}"
Outcome Target: ${goal.description?.outcome ?? 'N/A'}
Weekly Plan Context:
$planSummary

Act as an Elite Behavioral Onboarding Coach. Establish strategic expectations for the inaugural week.
Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "High Foundational Motivation: Initiated strategic goal tracking with clear outcome alignment.",
    "Structured Blueprint: Defined weekly milestones providing a clear operational roadmap."
  ],
  "areas_for_improvement": [
    "Ramp-up Discipline: Protect the first three scheduled sessions against calendar friction."
  ],
  "patterns": {
    "best_day": "Scheduled Session Day",
    "challenging_day": "First Session"
  },
  "recommendations": [
    "Complete your first daily log on Day 1 to establish immediate momentum.",
    "Time-block designated focus hours directly into your device calendar."
  ],
  "achievements": [
    "Inaugural week of \\"${goal.title}\\" launched."
  ]
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackInitialWeeklyInsights();
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an elite behavioral coach. Return strictly valid JSON.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 250,
        temperature: 0.5,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextGeneration,
        aiUsageSource: 'initial_weekly_insights',
      );

      if (response.isSuccess) {
        final parsed = _decodeJsonMap(response.response);
        if (parsed != null) return _sanitizeInsightsMap(parsed);
      }
      return _fallbackInitialWeeklyInsights();
    } catch (e) {
      logE('❌ generateInitialWeeklyInsights error', error: e);
      return _fallbackInitialWeeklyInsights();
    }
  }

  Map<String, dynamic> _fallbackInitialWeeklyInsights() {
    return {
      'strengths': [
        'Foundational Momentum: Initiated strategic goal tracking with clear milestone targets.',
        'High Commitment: Established defined working schedule and outcome boundaries.',
      ],
      'areas_for_improvement': [
        'Habit Cementing: Establish unwavering daily focus routines during initial sessions.',
      ],
      'patterns': {'best_day': 'Saturday', 'challenging_day': 'Monday'},
      'recommendations': [
        'Complete your initial session log on Day 1 to secure early momentum.',
        'Pre-block dedicated working hours to eliminate competing distractions.',
      ],
      'achievements': ['First week launched successfully!'],
    };
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R3: DAY INSIGHTS GENERATION (single structured object)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<Map<String, dynamic>?> generateDayInsights({
    required String userId,
    required LongGoalModel goal,
    required DailyFeedbackEntry feedback,
  }) async {
    try {
      final text = feedback.content?.feedbackText ?? '';
      final learnings = (feedback.content?.keyLearnings ?? []).join(', ');
      final challenges = (feedback.content?.challengesFaced ?? []).join(', ');
      final mediaCount =
          feedback.content?.mediaUrls?.length ?? (feedback.hasMedia ? 1 : 0);
      final metrics = feedback.metrics;
      final rating = metrics?.rating ?? 3.5;
      final points = metrics?.pointsEarned ?? 0;

      final prompt =
          '''
Analyze this daily execution session for strategic goal "${goal.title}".
Category: "${goal.categoryType ?? 'General'}" / "${goal.subTypes ?? 'General'}"
Outcome Target: ${goal.description?.outcome ?? 'N/A'}
Session Details:
- Day: ${feedback.dayOfWeek ?? 'Day'} (${feedback.scheduledDate ?? feedback.feedbackDate ?? ''})
- User Feedback: "${text.isNotEmpty ? text : 'Session completed without written text'}"
- Key Learnings: "${learnings.isNotEmpty ? learnings : 'None logged'}"
- Challenges Faced: "${challenges.isNotEmpty ? challenges : 'None logged'}"
- Media Evidence: $mediaCount attachment(s)
- Rating: ${rating.toStringAsFixed(1)}/5.0 | Points: $points | Status: ${metrics?.status ?? 'completed'}

Act as an Elite Cognitive & Habit Coach. Provide an incisive, professional daily feedback breakdown.
Guidelines for bullet strings:
- Each bullet MUST be a concise, professional analytical sentence (12-20 words).
- Do NOT prepend bullet characters (• or -) inside strings.
- Evaluate execution depth, cognitive friction, and actionable optimization.

Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "Execution Velocity: Maintained disciplined engagement with session deliverables aligned to the goal outcome.",
    "Reflective Documentation: Captured qualitative session notes that reinforce conceptual retention."
  ],
  "areas_for_improvement": [
    "Friction Elimination: Define session sub-tasks prior to start to eliminate mid-session decision lag."
  ],
  "patterns": {
    "energy_level": "${rating >= 4.0 ? 'High' : 'Medium'}",
    "completion_time": "On schedule",
    "weather_conditions": "Indoor focus",
    "perceived_difficulty": "${rating >= 4.0 ? 'Manageable' : 'Challenging'}"
  },
  "recommendations": [
    "Review tomorrow's objective 10 minutes prior to session launch to accelerate focus ramp-up.",
    "Attach supporting media documentation to maximize verification scoring."
  ],
  "performance_score": ${(rating * 2.0).clamp(2.0, 10.0).toStringAsFixed(1)},
  "compared_to_plan": "${rating >= 3.8 ? 'Ahead of plan / High focus execution' : 'On track with scheduled pace'}",
  "tomorrow_focus": "Execute tomorrow's session with zero distraction buffers during the first 30 minutes",
  "milestone_alert": "Active progress maintained"
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (!await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        return _fallbackDayInsights(feedback, goal);
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an elite daily cognitive coach. Return strictly valid JSON starting with { and ending with }.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 380,
        temperature: 0.5,
        sourceTable: 'long_goals',
        sourceRecordId: goal.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'day_insights',
      );

      if (response.isSuccess) {
        final parsed = _decodeJsonMap(response.response);
        if (parsed != null) return _sanitizeInsightsMap(parsed);
      }
      return _fallbackDayInsights(feedback, goal);
    } catch (e) {
      logE('❌ generateDayInsights error', error: e);
      return _fallbackDayInsights(feedback, goal);
    }
  }

  Map<String, dynamic> _fallbackDayInsights(
    DailyFeedbackEntry feedback, [
    LongGoalModel? goal,
  ]) {
    if (goal?.id != null && goal!.id!.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'long_goal_insights',
        recordId: goal.id!,
        userId: goal.userId ?? '',
      );
    }
    final rating = feedback.metrics?.rating ?? 3.5;
    final wordCount =
        feedback.content?.feedbackText?.split(RegExp(r'\s+')).length ?? 0;
    final hasMedia = feedback.hasMedia;

    return {
      'strengths': [
        'Schedule Adherence: Successfully completed daily scheduled task session with reliable focus.',
        if (wordCount >= 20)
          'Reflective Quality: Provided comprehensive documentation capturing session takeaways.',
        if (hasMedia)
          'Evidence Rigor: Uploaded authentic media proof verifying execution.',
      ],
      'areas_for_improvement': [
        if (wordCount < 15)
          'Documentation Depth: Document specific challenges and key learnings to boost verification quality.',
        'Workflow Optimization: Protect scheduled session start times against calendar drift.',
      ],
      'patterns': {
        'energy_level': rating >= 4.0 ? 'High' : 'Medium',
        'completion_time': 'On schedule',
        'weather_conditions': 'Indoor focus',
        'perceived_difficulty': rating >= 4.0 ? 'Manageable' : 'Challenging',
      },
      'recommendations': [
        'Review planned subtasks 10 minutes in advance of the next scheduled session.',
        'Continue logging qualitative reflections to capture compound learning momentum.',
      ],
      'performance_score': (rating * 2.0).clamp(2.0, 10.0),
      'compared_to_plan': rating >= 3.5
          ? 'Ahead of plan / Strong execution'
          : 'On track with scheduled pace',
      'tomorrow_focus':
          'Start next session promptly at designated working hour',
    };
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // HELPERS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  String _buildGoalContext(LongGoalModel goal) {
    return '''
Title: ${goal.title}
Need: ${goal.description?.need ?? 'N/A'}
Motivation: ${goal.description?.motivation ?? 'N/A'}
Outcome: ${goal.description?.outcome ?? 'N/A'}
Start: ${goal.timeline?.startDate ?? 'N/A'}
End: ${goal.timeline?.endDate ?? 'N/A'}
Working days: ${goal.timeline?.workingDays?.join(', ') ?? 'N/A'}
Hours/day: ${goal.timeline?.hoursPerDay ?? 0}
''';
  }

  String _getPreviousWeekSummaries(LongGoalModel goal, int currentWeek) {
    final weeks = goal.weeklyInfo?.weeks ?? [];
    final previous = weeks
        .where((w) => (w.weekNumber ?? 0) < currentWeek)
        .toList();
    if (previous.isEmpty) return 'None (first week)';
    return previous
        .map((w) {
          final goalText = w.weeklyGoal ?? 'No goal set';
          final mood = w.mood ?? 'neutral';
          final completed = w.isCompleted == true ? 'Completed' : 'In progress';
          return "Week ${w.weekNumber}: $goalText (Mood: $mood, $completed)";
        })
        .join('\n');
  }

  static int calculateFeedbackQualityScore({
    required int wordCount,
    required int mediaCount,
    bool isOnTime = true,
    int learningsCount = 0,
    int challengesCount = 0,
  }) {
    int score = 0;

    // 1. Text length & richness (0 - 40 pts)
    if (wordCount >= 60) {
      score += 40;
    } else if (wordCount >= 40) {
      score += 35;
    } else if (wordCount >= 25) {
      score += 28;
    } else if (wordCount >= 15) {
      score += 20;
    } else if (wordCount >= 8) {
      score += 12;
    } else if (wordCount >= 3) {
      score += 5;
    }

    // 2. Media evidence (0 - 25 pts)
    if (mediaCount >= 3) {
      score += 25;
    } else if (mediaCount == 2) {
      score += 20;
    } else if (mediaCount == 1) {
      score += 15;
    }

    // 3. Timeliness (0 - 15 pts)
    if (isOnTime) {
      score += 15;
    }

    // 4. Learnings & Reflections (0 - 20 pts)
    final reflectionPoints = (learningsCount * 6 + challengesCount * 6).clamp(
      0,
      20,
    );
    score += reflectionPoints;

    return score.clamp(0, 100);
  }

  static String mapQualityScoreToTier(int qualityScore) {
    if (qualityScore >= 85) return 'exceptional';
    if (qualityScore >= 70) return 'strong';
    if (qualityScore >= 50) return 'good';
    if (qualityScore >= 35) return 'fair';
    if (qualityScore >= 20) return 'poor';
    return 'insufficient';
  }

  static String calculateFeedbackQuality({
    required bool isVerified,
    required int wordCount,
    required int mediaCount,
    double qualityRating = 3.0,
  }) {
    if (!isVerified) return 'insufficient';
    final score = calculateFeedbackQualityScore(
      wordCount: wordCount,
      mediaCount: mediaCount,
      isOnTime: true,
    );
    return mapQualityScoreToTier(score);
  }

  String _cleanJson(String raw) {
    var text = raw.trim();
    text = text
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
    if (text.toLowerCase().startsWith('<think>') ||
        text.toLowerCase().startsWith('<thought>') ||
        text.toLowerCase().startsWith('<reasoning>')) {
      final closeIdx = text.indexOf('>');
      if (closeIdx != -1) text = text.substring(closeIdx + 1).trim();
    }
    if (text.contains('```json')) {
      final start = text.indexOf('```json') + 7;
      final end = text.indexOf('```', start);
      if (end != -1) {
        text = text.substring(start, end);
      } else {
        text = text.substring(start);
      }
    } else if (text.contains('```')) {
      final start = text.indexOf('```') + 3;
      final end = text.indexOf('```', start);
      if (end != -1) {
        text = text.substring(start, end);
      } else {
        text = text.substring(start);
      }
    }
    text = text.trim();
    final firstBracket = text.indexOf('[');
    final firstBrace = text.indexOf('{');
    if (firstBracket != -1 && (firstBrace == -1 || firstBracket < firstBrace)) {
      text = text.substring(firstBracket);
    } else if (firstBrace != -1) {
      text = text.substring(firstBrace);
    }
    return text.trim();
  }

  String? _repairTruncatedJsonArray(String raw) {
    final startIdx = raw.indexOf('[');
    if (startIdx == -1) return null;
    final lastObjEnd = raw.lastIndexOf('}');
    if (lastObjEnd == -1 || lastObjEnd <= startIdx) return null;
    return '${raw.substring(startIdx, lastObjEnd + 1)}\n]';
  }

  Map<String, dynamic> _sanitizeInsightsMap(Map<String, dynamic> map) {
    if (map['strengths'] is List) {
      map['strengths'] = AiMarkdownCleaner.cleanList(map['strengths'] as List);
    }
    if (map['areas_for_improvement'] is List) {
      map['areas_for_improvement'] = AiMarkdownCleaner.cleanList(
        map['areas_for_improvement'] as List,
      );
    }
    if (map['recommendations'] is List) {
      map['recommendations'] = AiMarkdownCleaner.cleanList(
        map['recommendations'] as List,
      );
    }
    if (map['achievements'] is List) {
      map['achievements'] = AiMarkdownCleaner.cleanList(
        map['achievements'] as List,
      );
    }
    return map;
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// R2: Result class for daily verification
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class DailyProgressResult {
  final bool verified;
  final String reason;
  final int suggestedPoints;
  final double qualityRating;
  final String submissionQuality;
  final int qualityScore;

  DailyProgressResult({
    required this.verified,
    required this.reason,
    required this.suggestedPoints,
    required this.qualityRating,
    this.submissionQuality = 'good',
    this.qualityScore = 50,
  });
}
