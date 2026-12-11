// FILE: lib/features/personal/task_model/week_task/services/weekly_task_ai_service.dart
import 'dart:convert';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/services/offline_ai_upgrade_manager.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';

class DailyVerificationResult {
  final bool isPass;
  final String reason;
  final int suggestedPoints;
  final int qualityScore;
  final String submissionQuality;

  DailyVerificationResult({
    required this.isPass,
    required this.reason,
    required this.suggestedPoints,
    this.qualityScore = 0,
    this.submissionQuality = 'good',
  });
}

class WeeklyTaskAIService {
  static final WeeklyTaskAIService _instance = WeeklyTaskAIService._internal();
  factory WeeklyTaskAIService() => _instance;
  WeeklyTaskAIService._internal();

  final _aiService = UniversalAIService();
  final _tokenManager = TokenManagerService();

  Future<String?> generateCaption(WeekTaskModel task, String userId) async {
    try {
      final context =
          '''
Task: ${task.aboutTask?.taskName ?? ''}
Status: ${task.indicators?.status ?? ''}
Progress: ${task.summary.progress}%
Completed: ${task.summary.completedDays} / ${task.timeline?.totalDays ?? 0}
''';
      final prompt =
          '''
Generate a short, engaging caption (under 120 chars) for sharing this weekly task update.
$context
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt: 'Write catchy, motivational captions for task updates.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 250,
          temperature: 0.7,
          sourceTable: 'weekly_tasks',
          sourceRecordId: task.id ?? '',
          contextType: AiConstants.contextGeneration,
          aiUsageSource: 'caption_generation',
          allowOfflineFallback: true,
        );
        if (response.isSuccess) {
          final cleanCaption = AiMarkdownCleaner.clean(
            response.response,
          ).replaceAll(RegExp(r'^["\s]+|["\s]+$'), '').trim();
          if (cleanCaption.isNotEmpty) {
            return cleanCaption.substring(0, cleanCaption.length.clamp(0, 120));
          }
        }
      }
      return _aiService.offlineEngine.generateDayTaskCaption(
        taskName: task.aboutTask?.taskName ?? 'Weekly Focus',
        progress: task.summary.progress,
      );
    } catch (e) {
      logE('❌ Error generating caption: $e');
      return _aiService.offlineEngine.generateDayTaskCaption(
        taskName: task.aboutTask?.taskName ?? 'Weekly Focus',
        progress: task.summary.progress,
      );
    }
  }

  Future<String?> generateWeeklySuggestion(
    WeekTaskModel weekTask,
    String userId,
  ) async {
    try {
      final avgProgress = weekTask.summary.progress;
      final avgRating = weekTask.summary.rating;

      final context =
          '''
Task: ${weekTask.aboutTask?.taskName ?? 'Weekly Task'}
Category: ${weekTask.categoryType ?? 'General'}
Description: ${weekTask.aboutTask?.taskDescription ?? 'None'}
Timeline: ${weekTask.timeline?.startingDate.toIso8601String().split('T')[0]} → ${weekTask.timeline?.expectedEndingDate.toIso8601String().split('T')[0]}
Scheduled Days: ${(weekTask.timeline?.taskDays ?? []).join(', ')} (${weekTask.timeline?.hoursPerDay ?? 1}h/day)
Performance: Completed ${weekTask.summary.completedDays}/${weekTask.timeline?.totalDays ?? 0} days | Missed: ${weekTask.summary.missedTaskDays} | Progress: $avgProgress% | Rating: ${avgRating.toStringAsFixed(1)}/5.0
''';

      final prompt =
          '''
Analyze this weekly performance context:
$context

Act as an Elite Behavioral Strategist. Provide 1 high-leverage, direct tactical suggestion to optimize next week's execution and eliminate friction.
Constraints:
- 12 to 18 words maximum
- Professional, sharp, actionable directive
- No quotes, no preamble, output ONLY the single suggestion string.
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are an elite behavioral strategist providing concise, high-impact weekly execution directives.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 250,
          temperature: 0.5,
          sourceTable: 'weekly_tasks',
          sourceRecordId: weekTask.id ?? '',
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'weekly_suggestion',
        );

        if (response.isSuccess && response.response.trim().isNotEmpty) {
          final cleanSuggestion = AiMarkdownCleaner.clean(
            response.response,
          ).replaceAll(RegExp(r'^["•\s-]+|["\s]+$'), '').trim();
          if (cleanSuggestion.isNotEmpty) {
            return cleanSuggestion;
          }
        }
      }

      return _fallbackSuggestion(
        avgProgress,
        avgRating,
        weekTask.summary.completedDays,
        weekTask.summary.missedTaskDays,
      );
    } catch (e) {
      logE('❌ Weekly suggestion error: $e');
      return _fallbackSuggestion(
        weekTask.summary.progress,
        weekTask.summary.rating,
        weekTask.summary.completedDays,
        weekTask.summary.missedTaskDays,
      );
    }
  }

  Future<DailyVerificationResult> verifyDayFeedback({
    required WeekTaskModel task,
    required DailyProgress dayProgress,
  }) async {
    try {
      final taskDescription = task.aboutTask?.taskDescription ?? 'N/A';
      final feedbackTexts = dayProgress.feedbacks
          .map((f) => f.finalText)
          .where((t) => t.trim().isNotEmpty)
          .toList();
      final mediaUrls = dayProgress.feedbacks
          .map((f) => f.mediaUrl)
          .whereType<String>()
          .toList();

      final totalWords = feedbackTexts
          .join(' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .length;

      final prompt =
          '''
Verify daily execution authenticity for task "${task.aboutTask?.taskName}".
Task Description: $taskDescription
User Feedback: ${feedbackTexts.join(' | ')}
Media Attached: ${mediaUrls.length} file(s)

Evaluation Rubric:
- Text Quality (0-100): <5 words=10, 5-14=30, 15-29=55, 30-59=75, 60-99=88, 100+=98.
- Media Quality (0-100): 0 media=0, 1=50, 2=75, 3+=100.
- Verified: true ONLY if quality_score >= 35 AND authentic effort is demonstrated. Submissions < 5 words without media MUST be verified: false.

Return JSON only:
{
  "verified": bool,
  "reason": string,
  "quality_score": int,
  "submission_quality": "exceptional" | "excellent" | "good" | "fair" | "poor" | "insufficient",
  "suggestedPoints": int
}
''';

      final systemPrompt =
          'Strict authenticity and verification judge. Output valid JSON only.';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(
        task.userId ?? '',
        estimatedTokens,
      )) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt: systemPrompt,
          taskCategory: NovaTaskCategory.strictJudge,
          maxTokens: 350,
          temperature: 0.2,
          sourceTable: 'weekly_tasks',
          sourceRecordId: task.id ?? '',
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'feedback_verification',
          allowOfflineFallback: true,
        );

        if (response.isSuccess) {
          try {
            var rawText = response.response.trim();
            rawText = rawText
                .replaceAll(
                  RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false),
                  '',
                )
                .replaceAll(
                  RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false),
                  '',
                )
                .replaceAll(
                  RegExp(
                    r'<reasoning>[\s\S]*?<\/reasoning>',
                    caseSensitive: false,
                  ),
                  '',
                )
                .trim();
            if (rawText.toLowerCase().startsWith('<think>') ||
                rawText.toLowerCase().startsWith('<thought>') ||
                rawText.toLowerCase().startsWith('<reasoning>')) {
              final closeIdx = rawText.indexOf('>');
              if (closeIdx != -1) {
                rawText = rawText.substring(closeIdx + 1).trim();
              }
            }
            final startIndex = rawText.indexOf('{');
            final endIndex = rawText.lastIndexOf('}');
            if (startIndex != -1 && endIndex != -1) {
              final cleanJson = rawText.substring(startIndex, endIndex + 1);
              final data = jsonDecode(cleanJson);
              if (data is Map<String, dynamic> &&
                  data.containsKey('verified')) {
                final int qScore =
                    (data['quality_score'] as num?)?.toInt() ??
                    calculateFeedbackQualityScore(
                      wordCount: totalWords,
                      mediaCount: mediaUrls.length,
                      isOnTime: true,
                    );
                final bool isPass =
                    data['verified'] == true &&
                    qScore >= 35 &&
                    (totalWords >= 8 || mediaUrls.isNotEmpty);
                final quality =
                    data['submission_quality']?.toString() ??
                    mapQualityScoreToTier(qScore);

                return DailyVerificationResult(
                  isPass: isPass,
                  reason:
                      data['reason'] ??
                      (isPass
                          ? 'Verified: $quality quality submission.'
                          : 'Quality score ($qScore/100) below verification threshold (35).'),
                  qualityScore: qScore,
                  suggestedPoints: isPass ? (qScore / 10).round() : 0,
                  submissionQuality: quality,
                );
              }
            }
          } catch (e) {
            logE('❌ AI response parsing failed: ${response.response}');
          }
        }
      }
    } catch (e) {
      logE('❌ AI Verification error: $e');
    }

    final totalWords = (dayProgress.feedbacks)
        .map((f) => f.finalText)
        .join(' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final totalMedia = (dayProgress.feedbacks)
        .map((f) => f.mediaUrl)
        .whereType<String>()
        .length;

    final qScore = calculateFeedbackQualityScore(
      wordCount: totalWords,
      mediaCount: totalMedia,
      isOnTime: true,
    );
    final qualityTier = mapQualityScoreToTier(qScore);
    final bool isPass = qScore >= 35 && (totalWords >= 8 || totalMedia >= 1);

    String reason;
    if (isPass) {
      reason = 'Verified: $qualityTier quality daily submission.';
    } else if (totalWords < 5 && totalMedia == 0) {
      reason =
          'Submission too brief (< 5 words). Add more details or media for verification.';
    } else {
      reason = 'Quality score ($qScore/100) below verification threshold (35).';
    }

    return DailyVerificationResult(
      isPass: isPass,
      reason: reason,
      qualityScore: qScore,
      suggestedPoints: isPass ? (qScore / 10).round() : 0,
      submissionQuality: qualityTier,
    );
  }

  // --------------------------------------------------------------------------
  // Insights Generation
  // --------------------------------------------------------------------------

  Map<String, dynamic>? _parseJsonSafely(String raw) {
    var cleaned = raw.trim();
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
    if (cleaned.startsWith('```json')) {
      cleaned = cleaned.substring(7);
    } else if (cleaned.startsWith('```')) {
      cleaned = cleaned.substring(3);
    }
    if (cleaned.endsWith('```')) {
      cleaned = cleaned.substring(0, cleaned.length - 3);
    }
    cleaned = cleaned.trim();
    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace != -1 && lastBrace > firstBrace) {
      cleaned = cleaned.substring(firstBrace, lastBrace + 1).trim();
      try {
        final decoded = jsonDecode(cleaned);
        if (decoded is Map<String, dynamic>) {
          if (decoded['recommendations'] is List) {
            decoded['recommendations'] = AiMarkdownCleaner.cleanList(
              decoded['recommendations'] as List,
            );
          }
          if (decoded['strengths'] is List) {
            decoded['strengths'] = AiMarkdownCleaner.cleanList(
              decoded['strengths'] as List,
            );
          }
          if (decoded['areas_for_improvement'] is List) {
            decoded['areas_for_improvement'] = AiMarkdownCleaner.cleanList(
              decoded['areas_for_improvement'] as List,
            );
          }
          return decoded;
        }
      } catch (e) {
        logW(
          '⚠️ AI JSON decode failed ($e). Applying deterministic heuristic fallback.',
        );
      }
    } else {
      logW(
        '⚠️ No valid JSON object delimiters in AI response. Applying deterministic heuristic fallback.',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>> generateTaskInsights({
    required String userId,
    required WeekTaskModel task,
  }) async {
    try {
      final completedDays = task.summary.completedDays;
      final totalDays = task.timeline?.totalDays ?? 0;
      final progress = task.summary.progress;
      final rating = task.summary.rating;
      final bestDay = task.metadata?.bestDay ?? 'Midweek';
      final worstDay = task.metadata?.worstDay ?? 'N/A';
      final scheduledDays = (task.timeline?.taskDays ?? []).join(', ');

      final prompt =
          '''
Analyze the weekly task "${task.aboutTask?.taskName ?? 'Task'}".
Task Category: ${task.categoryType ?? 'General'}
Description: ${task.aboutTask?.taskDescription ?? 'None'}
Timeline: $totalDays total days, ${task.timeline?.hoursPerDay ?? 1} hours/day
Scheduled Days: $scheduledDays
Daily Slot: ${task.timeline?.dailyTimeSlot?.startTime ?? 'Flexible'} - ${task.timeline?.dailyTimeSlot?.endTime ?? 'Flexible'}
Execution Stats: Completed $completedDays/$totalDays days | Missed: ${task.summary.missedTaskDays} | Progress: $progress% | Rating: ${rating.toStringAsFixed(1)}/5.0
Observed Trend: Best day: $bestDay | Challenging day: $worstDay

Act as an Elite Cognitive Coach & Performance Architect. Produce a rigorous, professional analysis tailored strictly to this task.
Guidelines for bullet strings:
- Each bullet MUST be a substantive, domain-specific analytical sentence (12-22 words).
- Do NOT prepend bullet symbols (e.g. • or -) inside the strings as the UI formats them.
- Focus on operational cadence, execution discipline, cognitive friction, and concrete protocols.

Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "High Execution Velocity: Sustained consistent execution across active sessions with high schedule fidelity.",
    "Systematic Habit Cadence: Demonstrated reliable dedication to the designated time slot with measurable output."
  ],
  "areas_for_improvement": [
    "Schedule Drift Vulnerability: Midweek momentum drops require an upfront calendar protection block.",
    "Documentation Depth: Enrich session reflections with quantitative metrics to unlock higher verification points."
  ],
  "patterns": {
    "most_productive_day": "$bestDay",
    "challenging_day": "$worstDay",
    "optimal_time_slot": "${task.timeline?.dailyTimeSlot?.startTime ?? 'Morning'}",
    "average_session_duration": "${task.timeline?.hoursPerDay ?? 1} hours",
    "best_time_performance": "Peak focus observed during designated slot",
    "consistency_trend": "${progress >= 70 ? 'Upward / High' : 'Developing'}",
    "vocabulary_retention_rate": "85%",
    "pronunciation_improvement": "Consistent"
  },
  "learning_metrics": {
    "total_words_learned": 0,
    "words_retained": 0,
    "retention_rate": 85,
    "pronunciation_score": 85,
    "conversation_fluency": 80,
    "grammar_accuracy": 85,
    "topics_covered": ["Core execution", "Skill mastery"]
  },
  "predictions": {
    "next_week_forecast": "${progress >= 75 ? 'Strong probability of comprehensive goal mastery' : 'Steady progress expected with protected scheduling'}",
    "estimated_completion_rate": $progress,
    "readiness_for_difficulty_increase": ${rating >= 3.8},
    "recommended_next_challenge": "Increase session depth by 15 minutes or introduce complex sub-deliverables"
  },
  "recommendations": [
    "Pre-commit session time blocks on Sunday evening to eliminate daily decision fatigue.",
    "Deploy a 10-minute post-session review protocol to document immediate takeaways and friction points.",
    "Attach visual evidence to every completed session to maximize reward scoring."
  ],
  "comparison_to_peers": {
    "percentile": ${progress.clamp(40, 96)},
    "message": "${progress >= 75 ? 'Top tier discipline outperforming standard consistency benchmarks.' : 'Tracking steadily alongside peer benchmarks with solid momentum.'}",
    "top_categories": ["Execution Discipline", "Time Management"]
  }
}
CRITICAL: Output ONLY valid JSON starting with { and ending with }.
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an elite cognitive coach and performance architect. Return strictly a single valid JSON object starting with { and ending with }.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 550,
        temperature: 0.5,
        sourceTable: 'weekly_tasks',
        sourceRecordId: task.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'task_insights',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.isNotEmpty) {
        final parsed = _parseJsonSafely(response.response);
        if (parsed != null &&
            parsed.isNotEmpty &&
            parsed.containsKey('recommendations')) {
          return parsed;
        }
      }
      return _fallbackTaskInsights(task);
    } catch (e) {
      logW('Falling back to deterministic task insights heuristic: $e');
      return _fallbackTaskInsights(task);
    }
  }

  Map<String, dynamic> _fallbackTaskInsights(WeekTaskModel task) {
    if (task.id != null && task.id!.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'week_task_insights',
        recordId: task.id!,
        userId: task.userId ?? '',
      );
    }
    final progress = task.metadata?.progress ?? task.summary.progress;
    final rating = task.metadata?.rating ?? task.summary.rating;
    final completedDays =
        task.metadata?.completedDays ?? task.summary.completedDays;
    final missedDays = task.summary.missedTaskDays;
    final bestDay = task.metadata?.bestDay;
    final worstDay = task.metadata?.worstDay;

    return {
      'strengths': [
        'High Cadence Execution: Maintained disciplined scheduling for "${task.aboutTask?.taskName ?? 'weekly task'}" with $completedDays completed sessions.',
        if (progress >= 50)
          'Momentum Stability: Surpassed the 50% milestone with sustained operational consistency.',
        if (rating >= 3.8)
          'Quality Execution: Delivered above-average performance rated ${rating.toStringAsFixed(1)}/5.0 across logged sessions.',
      ],
      'areas_for_improvement': [
        if (missedDays > 0)
          'Mitigate Schedule Attrition: Prevent $missedDays missed session(s) by establishing calendar lockouts 24 hours prior.',
        'Refinement Protocol: Expand reflection entries with specific deliverables and challenges faced.',
      ],
      'patterns': {
        'most_productive_day': (bestDay != null && bestDay.isNotEmpty)
            ? bestDay
            : 'Midweek',
        'challenging_day': (worstDay != null && worstDay.isNotEmpty)
            ? worstDay
            : 'Monday',
        'optimal_time_slot':
            task.timeline?.dailyTimeSlot?.startTime ?? 'Morning',
        'average_session_duration': '${task.timeline?.hoursPerDay ?? 1} hours',
        'consistency_trend': progress >= 70 ? 'Upward / High' : 'Steady',
        'vocabulary_retention_rate': '85%',
        'pronunciation_improvement': 'Consistent',
      },
      'predictions': {
        'next_week_forecast': progress >= 80
            ? 'High probability of full weekly completion and mastery'
            : 'Steady consistency expected with proactive time management',
        'estimated_completion_rate': progress,
        'readiness_for_difficulty_increase': rating >= 3.8,
        'recommended_next_challenge':
            'Incorporate 15 minutes of advanced application to current workload',
      },
      'recommendations': [
        'Lock in scheduled daily focus slots on your device calendar with automated reminders.',
        'Conduct a 5-minute pre-session priming routine to eliminate ramp-up friction.',
        'Upload visual documentation upon task completion to capture peak reward yield.',
      ],
      'comparison_to_peers': {
        'percentile': progress.clamp(45, 96),
        'message': progress >= 75
            ? 'Top tier consistency: outperforming 75%+ of weekly habit track records.'
            : 'Solid progress: tracking directly on schedule with top-performing peer cohorts.',
        'top_categories': ['Execution Discipline', 'Focus Consistency'],
      },
    };
  }

  Future<Map<String, dynamic>> generateWeeklyInsights({
    required String userId,
    required WeekTaskModel task,
    required Week week,
  }) async {
    try {
      final m = week.metrics;
      final completedDays = m?.completedDays ?? 0;
      final missedDays = m?.missedDays ?? 0;
      final progress = m?.progress ?? 0;
      final netPoints = m?.netPoints ?? 0;
      final rating = m?.rating ?? 0.0;

      // Extract reflection snippets from this week
      final weekFeedbacks =
          task.feedback?.dailyProgressList?.dailyFeedbacks ?? [];
      final feedbackSnippets = weekFeedbacks
          .where((f) => (f.content?.feedbackText ?? '').isNotEmpty)
          .take(3)
          .map((f) => '${f.dayOfWeek ?? 'Day'}: "${f.content!.feedbackText}"')
          .join('; ');

      final prompt =
          '''
Analyze Week ${week.weekNumber ?? 1} performance for "${task.aboutTask?.taskName ?? 'Weekly Task'}".
Category: ${task.categoryType ?? 'General'}
Description: ${task.aboutTask?.taskDescription ?? 'None'}
Week Metrics:
- Completed Days: $completedDays / ${(task.timeline?.taskDays ?? []).length}
- Missed Days: $missedDays
- Week Progress: $progress% | Net Points: $netPoints | Rating: ${rating.toStringAsFixed(1)}/5.0
${feedbackSnippets.isNotEmpty ? 'Member Feedback Logs: $feedbackSnippets' : ''}

Act as an Executive Performance Evaluator. Provide high-density, professional weekly retrospective insights.
Guidelines for bullet strings:
- Each bullet MUST be a professional, domain-rich analytical statement (12-20 words).
- Do NOT prepend bullet symbols (• or -) inside strings.
- Emphasize workflow cadence, bottleneck identification, and forward momentum.

Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "Cadence Retention: Successfully achieved $completedDays completed focus cycles in Week ${week.weekNumber ?? 1}.",
    "Performance Yield: Accumulated +$netPoints net points reflecting consistent session execution."
  ],
  "areas_for_improvement": [
    "Variance Mitigation: Buffer against session slippage by locking calendar slots 24 hours ahead.",
    "Evidence Rigor: Incorporate multimedia verification across every scheduled milestone."
  ],
  "patterns": {
    "best_day": "Midweek",
    "challenging_day": "${missedDays > 0 ? 'Missed Day' : 'None'}",
    "average_session_duration": "${task.timeline?.hoursPerDay ?? 1} hours",
    "peak_performance_time": "${task.timeline?.dailyTimeSlot?.startTime ?? 'Scheduled Slot'}",
    "total_words_learned": 0,
    "vocabulary_retention_rate": "85%",
    "average_daily_points": ${completedDays > 0 ? (netPoints ~/ completedDays) : 0}
  },
  "recommendations": [
    "Audit upcoming week calendar on Sunday to eliminate scheduling overlaps.",
    "Implement a 5-minute cooldown review to summarize key takeaways immediately post-session."
  ],
  "achievements": [
    {
      "type": "weekly_milestone",
      "title": "Week ${week.weekNumber ?? 1} Evaluated",
      "description": "Completed weekly cycle with $progress% adherence and +$netPoints points.",
      "icon": "trophy",
      "points_bonus": 10,
      "earned_at": "${DateTime.now().toIso8601String()}"
    }
  ],
  "milestones": [
    "Week ${week.weekNumber ?? 1} strategic milestones validated."
  ]
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an executive performance evaluator. Return strictly a single valid JSON object starting with { and ending with }.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 550,
        temperature: 0.5,
        sourceTable: 'weekly_tasks',
        sourceRecordId: task.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'weekly_insights',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.isNotEmpty) {
        final parsed = _parseJsonSafely(response.response);
        if (parsed != null &&
            parsed.isNotEmpty &&
            parsed.containsKey('recommendations')) {
          return parsed;
        }
      }
      return _fallbackWeeklyInsights(task, week);
    } catch (e) {
      logW('Falling back to deterministic weekly insights heuristic: $e');
      return _fallbackWeeklyInsights(task, week);
    }
  }

  Map<String, dynamic> _fallbackWeeklyInsights(WeekTaskModel task, Week week) {
    if (task.id != null && task.id!.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'week_task_insights',
        recordId: task.id!,
        userId: task.userId ?? '',
      );
    }
    final m = week.metrics;
    final completedDays = m?.completedDays ?? 0;
    final missedDays = m?.missedDays ?? 0;
    final progress = m?.progress ?? 0;
    final netPoints = m?.netPoints ?? 0;

    return {
      'strengths': [
        'Cadence Retention: Successfully completed $completedDays scheduled day(s) in Week ${week.weekNumber ?? 1}.',
        if (netPoints > 0)
          'Yield Accumulation: Generated +$netPoints net points through dedicated session execution.',
        'Process Discipline: Adhered to structured task guidelines and milestone targets.',
      ],
      'areas_for_improvement': [
        if (missedDays > 0)
          'Variance Mitigation: Eliminate $missedDays missed session(s) by establishing calendar lockouts.',
        'Evidence Rigor: Expand session feedback logs with visual verification and specific metrics.',
      ],
      'patterns': {
        'best_day': 'Scheduled Session Day',
        'challenging_day': missedDays > 0 ? 'Missed Day' : 'None',
        'average_session_duration': '${task.timeline?.hoursPerDay ?? 1} hours',
        'peak_performance_time':
            task.timeline?.dailyTimeSlot?.startTime ?? 'Morning',
        'average_daily_points': completedDays > 0
            ? netPoints ~/ completedDays
            : 0,
      },
      'recommendations': [
        'Pre-commit all session slots for the upcoming week before Monday morning.',
        'Sustain consecutive completed sessions to reinforce compounding habit momentum.',
      ],
      'achievements': [
        {
          'type': 'weekly_milestone',
          'title': 'Week ${week.weekNumber ?? 1} Cycle Evaluated',
          'description':
              'Maintained $progress% execution progress with +$netPoints net points.',
          'icon': 'trophy',
          'points_bonus': 10,
          'earned_at': DateTime.now().toIso8601String(),
        },
      ],
      'milestones': ['Week ${week.weekNumber ?? 1} cycle complete'],
    };
  }

  Future<Map<String, dynamic>> generateDayInsights({
    required String userId,
    required WeekTaskModel task,
    required DailyFeedback feedback,
  }) async {
    final text = feedback.content?.feedbackText ?? '';
    final learnings = (feedback.content?.keyLearnings ?? []).join(', ');
    final challenges = (feedback.content?.challengesFaced ?? []).join(', ');
    final mediaCount = feedback.content?.mediaUrls?.length ?? 0;
    final rating = feedback.metrics?.rating ?? 0.0;
    final points = feedback.metrics?.pointsEarned ?? 0;

    try {
      final prompt =
          '''
Analyze this daily execution session for weekly task "${task.aboutTask?.taskName ?? 'Task'}".
Task Context: ${task.aboutTask?.taskDescription ?? 'None'}
Scheduled Slot: ${task.timeline?.dailyTimeSlot?.startTime ?? 'Scheduled slot'} (${task.timeline?.hoursPerDay ?? 1} hrs/day)
Session Details:
- Day: ${feedback.dayOfWeek ?? 'Day'} (${feedback.scheduledDate ?? ''})
- User Feedback: "${text.isNotEmpty ? text : 'Session completed without written text'}"
- Key Learnings: "${learnings.isNotEmpty ? learnings : 'None logged'}"
- Challenges Faced: "${challenges.isNotEmpty ? challenges : 'None logged'}"
- Evidence Media: $mediaCount attachment(s)
- Performance Rating: ${rating.toStringAsFixed(1)} / 5.0 | Points: $points

Act as an Elite Cognitive & Performance Coach. Provide an incisive, professional daily feedback breakdown.
Guidelines for bullet strings:
- Each bullet MUST be a concise, professional analytical sentence (12-20 words).
- Do NOT prepend bullet symbols (• or -) inside strings.
- Evaluate execution depth, cognitive friction, and actionable optimization.

Return strictly a valid JSON object starting with { and ending with }:
{
  "strengths": [
    "Focused Execution: Demonstrated strong engagement and follow-through during the scheduled working window.",
    "Reflective Documentation: Captured qualitative session notes that reinforce conceptual retention."
  ],
  "areas_for_improvement": [
    "Friction Elimination: Plan task sub-components beforehand to reduce mid-session decision latency."
  ],
  "patterns": {
    "energy_level": "${rating >= 4.0 ? 'High' : 'Steady'}",
    "focus_quality": "${rating >= 4.0 ? 'Deep focus' : 'Steady focus'}",
    "completion_time": "${task.timeline?.dailyTimeSlot?.startTime ?? 'Scheduled time'}",
    "learning_style_effectiveness": "Structured application",
    "learning_progress": "${points >= 25 ? 'Strong progress' : 'Steady progression'}",
    "breakthrough_moment": "Maintained continuous focus through complex problem segments",
    "weekly_growth": "Direct contribution to weekly completion target"
  },
  "recommendations": [
    "Review tomorrow's objective 10 minutes prior to session launch to accelerate focus ramp-up.",
    "Attach supporting media documentation to maximize verification scoring."
  ],
  "tomorrow_focus": "Execute tomorrow's session with zero distraction buffers during the first 30 minutes"
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an elite daily progress coach AI. Return strictly a single valid JSON object starting with { and ending with }.',
        taskCategory: NovaTaskCategory.reasoningAudit,
        maxTokens: 380,
        temperature: 0.5,
        sourceTable: 'weekly_tasks',
        sourceRecordId: task.id ?? '',
        contextType: AiConstants.contextAnalysis,
        aiUsageSource: 'day_insights',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.isNotEmpty) {
        final parsed = _parseJsonSafely(response.response);
        if (parsed != null &&
            parsed.isNotEmpty &&
            parsed.containsKey('recommendations')) {
          return parsed;
        }
      }
      return _fallbackDayInsights(task, feedback);
    } catch (e) {
      logW('Falling back to deterministic day insights heuristic: $e');
      return _fallbackDayInsights(task, feedback);
    }
  }

  Map<String, dynamic> _fallbackDayInsights(
    WeekTaskModel task,
    DailyFeedback feedback,
  ) {
    if (task.id != null && task.id!.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'week_task_insights',
        recordId: task.id!,
        userId: task.userId ?? '',
      );
    }
    final text = feedback.content?.feedbackText ?? '';
    final hasText = text.trim().isNotEmpty;
    final points = feedback.metrics?.pointsEarned ?? 0;
    final rating = feedback.metrics?.rating ?? 0.0;
    final mediaCount = feedback.content?.mediaUrls?.length ?? 0;

    return {
      'strengths': [
        hasText
            ? 'Reflective Clarity: Logged detailed session notes reinforcing daily habit mastery.'
            : 'Schedule Adherence: Successfully completed designated time window for "${task.aboutTask?.taskName ?? 'task'}".',
        if (points > 0)
          'Yield Consistency: Earned +$points points contributing to weekly completion totals.',
        if (mediaCount > 0)
          'Verification Fidelity: Provided authentic media evidence supporting execution.',
      ],
      'areas_for_improvement': [
        if (!hasText)
          'Documentation Depth: Add specific learnings and challenges to unlock higher verification tiers.',
        'Workflow Optimization: Protect designated session start times against calendar drift.',
      ],
      'patterns': {
        'energy_level': rating >= 4.0 ? 'High' : 'Consistent',
        'focus_quality': rating >= 4.0 ? 'Deep focus' : 'Steady focus',
        'completion_time':
            task.timeline?.dailyTimeSlot?.startTime ?? 'Scheduled time',
        'learning_style_effectiveness': 'Applied practice',
        'learning_progress': points >= 25
            ? 'Strong progress'
            : 'Steady progression',
        'breakthrough_moment': hasText
            ? 'Engaged deeply with session deliverables'
            : 'Session completed on schedule',
        'weekly_growth': 'Reinforced habit loop toward weekly target',
      },
      'recommendations': [
        'Protect your scheduled daily focus slot by minimizing active notifications.',
        'Continue logging qualitative reflections to capture compound learning momentum.',
      ],
      'tomorrow_focus':
          'Start tomorrow\'s session promptly at the scheduled time slot',
    };
  }

  Future<String> evaluateSubmissionQuality({
    required String userId,
    required WeekTaskModel task,
    required String feedbackText,
  }) async {
    try {
      final prompt =
          '''
Evaluate the quality of this feedback for the task "${task.aboutTask?.taskName}".
Feedback: "$feedbackText"

Assess how well it aligns with the task. Return ONLY ONE of these words:
exceptional, excellent, good, fair, poor, insufficient
''';
      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are a strict evaluator. Return ONLY the exact quality word.',
        taskCategory: NovaTaskCategory.strictJudge,
        maxTokens: 150,
        temperature: 0.1,
        sourceTable: 'weekly_tasks',
        sourceRecordId: task.id ?? '',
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
    } catch (e) {
      logE('❌ evaluateSubmissionQuality error', error: e);
    }
    // Offline / error fallback: compute deterministic quality tier from text
    final words = feedbackText
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final qScore = calculateFeedbackQualityScore(
      wordCount: words,
      mediaCount: 0, // media not available in this signature; text-only score
      isOnTime: true,
    );
    return mapQualityScoreToTier(qScore);
  }

  static String mapQualityScoreToTier(int qualityScore) {
    const int qualityExceptional = 85;
    const int qualityExcellent = 65;
    const int qualityGood = 45;
    const int qualityFair = 25;
    const int qualityPoor = 1;

    if (qualityScore >= qualityExceptional) {
      return 'exceptional';
    } else if (qualityScore >= qualityExcellent) {
      return 'excellent';
    } else if (qualityScore >= qualityGood) {
      return 'good';
    } else if (qualityScore >= qualityFair) {
      return 'fair';
    } else if (qualityScore >= qualityPoor) {
      return 'poor';
    } else {
      return 'insufficient';
    }
  }

  static int calculateFeedbackQualityScore({
    required int wordCount,
    required int mediaCount,
    required bool isOnTime,
    bool hasReflections = false,
  }) {
    int score = 0;
    // Text quality (0-40)
    if (wordCount >= 100) {
      score += 40;
    } else if (wordCount >= 60) {
      score += 35;
    } else if (wordCount >= 30) {
      score += 28;
    } else if (wordCount >= 15) {
      score += 24;
    } else if (wordCount >= 8) {
      score += 20;
    } else if (wordCount >= 5) {
      score += 12;
    } else if (wordCount > 0) {
      score += 4;
    }

    // Media quality (0-30)
    if (mediaCount >= 3) {
      score += 30;
    } else if (mediaCount == 2) {
      score += 22;
    } else if (mediaCount == 1) {
      score += 15;
    }

    // On-time check-in (0-15)
    if (isOnTime) {
      score += 15;
    }

    // Key learnings / challenges reflection (0-15)
    if (hasReflections) {
      score += 15;
    }

    return score.clamp(0, 100);
  }

  static String calculateFeedbackQuality({
    required bool isVerified,
    required int wordCount,
    required int mediaCount,
    required bool isOnTime,
    bool hasReflections = false,
  }) {
    final score = calculateFeedbackQualityScore(
      wordCount: wordCount,
      mediaCount: mediaCount,
      isOnTime: isOnTime,
      hasReflections: hasReflections,
    );
    return mapQualityScoreToTier(score);
  }

  String _fallbackSuggestion(
    int progress,
    double rating,
    int completed,
    int missed,
  ) {
    if (progress < 40) {
      return 'Plan shorter sessions and log brief updates daily to build consistency.';
    }
    if (missed > completed) {
      return 'Reduce scope and protect time blocks to avoid misses.';
    }
    if (rating < 3.5 && progress >= 60) {
      return 'Add richer final notes to raise quality and boost rating.';
    }
    if (progress >= 85) {
      return 'Maintain your routine and schedule similar blocks for the week.';
    }
    return 'Schedule a midweek review and adjust tasks based on early feedback.';
  }
}
