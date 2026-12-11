// ============================================================
// FILE: lib/features/day_task/services/day_task_ai_service.dart
// v3 — Single feedback batch verification
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/services/offline_ai_upgrade_manager.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';

class DayTaskAIService {
  static final DayTaskAIService _instance = DayTaskAIService._internal();
  factory DayTaskAIService() => _instance;
  DayTaskAIService._internal();

  final _aiService = UniversalAIService();
  final _tokenManager = TokenManagerService();

  // -------------------------------------------------------------------------
  // GENERATE CAPTION
  // -------------------------------------------------------------------------

  Future<String?> generateCaption(DayTaskModel task, String userId) async {
    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        logI('AI caption generation disabled by settings');
        return null;
      }

      double temperature;
      switch (aiSettings.responseStyle) {
        case ResponseStyle.concise:
          temperature = 0.3;
          break;
        case ResponseStyle.detailed:
          temperature = 0.9;
          break;
        case ResponseStyle.balanced:
          temperature = 0.7;
          break;
      }

      final context =
          '''
Task: ${task.aboutTask.taskName}
Status: ${task.indicators.status}
Progress: ${task.metadata.progress}%
Points: ${task.metadata.pointsEarned}
Rating: ${task.metadata.rating}/5
''';

      final prompt =
          '''
Generate a short, engaging social media caption (under 120 chars) for sharing this task achievement.
Make it motivational and shareable.

Context:
$context
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt: 'Write catchy, motivational captions for task updates.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 300,
          temperature: temperature,
          sourceTable: 'day_tasks',
          sourceRecordId: task.id,
          contextType: AiConstants.contextGeneration,
          aiUsageSource: 'caption_generation',
          allowOfflineFallback: true,
        );
        if (response.isSuccess && response.response.trim().isNotEmpty) {
          final cleanCaption = AiMarkdownCleaner.clean(response.response)
              .replaceAll(RegExp(r'^Caption:\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'^["\s:]+|["\s]+$'), '')
              .trim();
          if (cleanCaption.isNotEmpty && cleanCaption != ':') {
            return cleanCaption.substring(0, cleanCaption.length.clamp(0, 120));
          }
        }
      }
      return _aiService.offlineEngine.generateDayTaskCaption(
        taskName: task.aboutTask.taskName,
        progress: task.metadata.progress,
      );
    } catch (e) {
      logE('❌ Error generating caption: $e');
      return _aiService.offlineEngine.generateDayTaskCaption(
        taskName: task.aboutTask.taskName,
        progress: task.metadata.progress,
      );
    }
  }

  // -------------------------------------------------------------------------
  // GENERATE TASK SUMMARY
  // -------------------------------------------------------------------------

  Future<String?> generateTaskSummary(DayTaskModel task, String userId) async {
    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        logI('AI summary generation disabled by settings');
        return _generateFallbackSummary(task);
      }

      final context =
          '''
Task: ${task.aboutTask.taskName}
Description: ${task.aboutTask.taskDescription ?? 'None'}
Status: ${task.indicators.status} | On-Time: ${task.isOnTime ? 'Yes' : 'No'}
Difficulty: ${task.indicators.difficulty} | Priority: ${task.indicators.priority}
Feedback: ${task.feedback.feedbackText.isNotEmpty ? task.feedback.feedbackText : 'None'}
Evidence: ${task.feedback.mediaCount} files | Quality: ${task.metadata.submissionQuality ?? 'N/A'}
Score: ${task.metadata.netPoints} pts (Rating: ${task.metadata.rating}/5)
''';

      final prompt =
          '''
Provide a high-impact, professional 2-sentence executive summary of this task execution.
Sentence 1: Evaluate completion fidelity, cognitive depth, and key deliverable achieved for "${task.aboutTask.taskName}".
Sentence 2: Highlight tactical learning breakthroughs or strategic optimization for future sessions.
Zero generic filler. Focus strictly on the task domain.

$context
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are an executive performance analyst. Return exactly 2 high-density, professional sentences.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 350,
          temperature: 0.5,
          sourceTable: 'day_tasks',
          sourceRecordId: task.id,
          contextType: AiConstants.contextGeneration,
          aiUsageSource: 'summary_generation',
        );
        if (response.isSuccess && response.response.trim().isNotEmpty) {
          final cleanSummary = AiMarkdownCleaner.clean(
            response.response,
          ).replaceAll(RegExp(r'^["\s]+|["\s]+$'), '').trim();
          if (cleanSummary.isNotEmpty) {
            return cleanSummary;
          }
        }
      }
      return _generateFallbackSummary(task);
    } catch (e, stackTrace) {
      ErrorHandler.handleError(
        e,
        stackTrace,
        'DayTaskAIService.generateTaskSummary',
      );
      return _generateFallbackSummary(task);
    }
  }

  String _generateFallbackSummary(DayTaskModel task) {
    final name = task.aboutTask.taskName;
    final onTimeStr = task.isOnTime
        ? 'on-time execution'
        : 'post-deadline submission';
    if (task.feedbackCount > 0) {
      return 'Completed "$name" with verified $onTimeStr, securing ${task.metadata.netPoints} net performance points. '
          'Feedback documentation confirms qualitative engagement with ${task.feedback.mediaCount} verified proof attachment(s).';
    } else {
      return 'Completed "$name" under ${task.indicators.difficulty} difficulty with $onTimeStr. '
          'Target next session for immediate qualitative feedback logging to maximize mastery yield.';
    }
  }

  // -------------------------------------------------------------------------
  // GENERATE SUGGESTIONS
  // -------------------------------------------------------------------------

  Future<String> generateSuggestions(
    DayTaskModel task,
    String userId, {
    int maxItems = 3,
  }) async {
    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled || !aiSettings.autoSuggestions) {
        logI('AI suggestions disabled by settings; using fallback suggestions');
        return _fallbackSuggestions(task, maxItems);
      }

      final context =
          '''
Task: ${task.aboutTask.taskName} (${task.aboutTask.taskDescription ?? 'General'})
Priority: ${task.indicators.priority} | Difficulty: ${task.indicators.difficulty}
Status: ${task.indicators.status} | Overdue: ${task.timeline.overdue}
Net Score: ${task.metadata.netPoints} | Rating: ${task.metadata.rating.toStringAsFixed(1)}/5
Quality: ${task.metadata.submissionQuality ?? 'N/A'} | Penalty: ${task.metadata.penaltyPoints}
Feedback Notes: ${task.feedback.feedbackText.isNotEmpty ? task.feedback.feedbackText : 'None'}
''';

      final prompt =
          '''
As an elite performance strategist, provide exactly $maxItems sharp, high-leverage tactical suggestions to elevate execution on similar future tasks for "${task.aboutTask.taskName}".

Rules:
- Bullet points starting with "• "
- Each bullet must be 12-22 words, dense, professional, and actionable
- Address root-cause friction, technical mastery, or pacing protocol
- Zero generic advice (NO "stay consistent" or "work harder")

$context
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are an elite productivity strategist. Output strictly bullet points starting with •.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 350,
          temperature: 0.5,
          sourceTable: 'day_tasks',
          sourceRecordId: task.id,
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'suggestions_generation',
        );

        if (response.isSuccess && response.response.trim().isNotEmpty) {
          final cleanSuggestions = AiMarkdownCleaner.clean(
            response.response,
          ).trim();
          if (cleanSuggestions.isNotEmpty) {
            return cleanSuggestions;
          }
        }
      }

      return _fallbackSuggestions(task, maxItems);
    } catch (e, stackTrace) {
      ErrorHandler.handleError(
        e,
        stackTrace,
        'DayTaskAIService.generateSuggestions',
      );
      return _fallbackSuggestions(task, maxItems);
    }
  }

  String _fallbackSuggestions(DayTaskModel task, int maxItems) {
    final List<String> suggestions = [];

    if (task.timeline.overdue || task.metadata.penaltyPoints > 0) {
      suggestions.add(
        'Implement a 15-minute intermediate buffer checkpoint to eliminate late-submission penalties entirely.',
      );
    } else {
      suggestions.add(
        'Capitalize on on-time velocity by scheduling the next iteration during your peak cognitive focus window.',
      );
    }

    if (task.feedbackCount == 0 || task.feedback.feedbackText.length < 20) {
      suggestions.add(
        'Log qualitative feedback and technical breakthroughs immediately at task completion for maximum verification score.',
      );
    } else {
      suggestions.add(
        'Continue anchoring high-quality multimedia evidence to substantiate complex milestone breakthroughs.',
      );
    }

    suggestions.add(
      'Deconstruct high-difficulty blocks into 25-minute Pomodoro sprints to sustain focus density.',
    );
    suggestions.add(
      'Conduct a rapid 2-minute post-session retrospective to document friction points before cognitive decay.',
    );

    return suggestions.take(maxItems).map((s) => '• $s').join('\n');
  }

  // -------------------------------------------------------------------------
  // PROCESS TASK COMPLETION (Batch Verification)
  // -------------------------------------------------------------------------

  Future<DayTaskModel?> processTaskCompletion(
    DayTaskModel task,
    String userId,
  ) async {
    try {
      final aiSettings = SettingsProvider().ai;
      final bool enableStrictVerification =
          aiSettings.enabled && aiSettings.dataUsage.learnFromHistory;

      // If no feedback, return task as-is (will be auto-failed)
      if (task.feedbackCount == 0) {
        return task;
      }

      // Prepare feedback for batch verification
      final feedbacksData = task.feedback.comments.items.map((item) {
        return {
          'feedbackNumber': item.feedbackNumber,
          'text': item.text,
          'mediaUrls': item.mediaUrls,
          'timestamp': item.timestamp,
        };
      }).toList();

      List<FeedbackItem> verifiedItems = List.from(
        task.feedback.comments.items,
      );

      // Perform AI verification if enabled
      if (enableStrictVerification && feedbacksData.isNotEmpty) {
        logI('🕵️ Starting batch feedback verification for task: ${task.id}');

        final results = await _aiService.batchVerifyFeedbacks(
          taskDescription: task.aboutTask.taskName,
          feedbacks: feedbacksData,
          timeline: task.timeline.toJson(),
          expectedOutcome: task.aboutTask.taskDescription ?? '',
        );

        if (results.length == verifiedItems.length) {
          for (int i = 0; i < results.length; i++) {
            final result = results[i];
            verifiedItems[i] = verifiedItems[i].copyWith(
              isPass: result['isPass'] == true,
              verificationReason:
                  result['reason'] ??
                  (result['isPass'] == true
                      ? 'Content verified'
                      : 'Content verification failed'),
            );
          }
        }
      } else {
        // If strict verification is disabled, just mark all as PASS
        verifiedItems = verifiedItems
            .map(
              (item) => item.copyWith(
                isPass: true,
                verificationReason: 'Verification disabled',
              ),
            )
            .toList();
      }

      // Update the task with the verification results
      task = task.copyWith(
        feedback: task.feedback.copyWith(
          comments: task.feedback.comments.copyWith(items: verifiedItems),
        ),
      );

      // Generate insights (runs once on task completion)
      TaskInsights? insights;
      if (aiSettings.enabled) {
        insights = await generateTaskInsights(task, userId);
      } else {
        insights = _generateFallbackInsights(task);
      }

      // Determine submission quality
      String submissionQuality;

      final failedItems = task.feedback.comments.items
          .where((e) => e.isPass == false)
          .toList();

      final wordCount = task.feedback.feedbackText
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .length;
      final mediaCount = task.feedback.mediaCount;

      final qualityScore = calculateFeedbackQualityScore(
        wordCount: wordCount,
        mediaCount: mediaCount,
        isOnTime: task.isOnTime,
      );

      final bool isVerified = failedItems.isEmpty && (qualityScore >= 35);
      final String verificationReason = failedItems.isNotEmpty
          ? failedItems
                .map((e) => e.verificationReason ?? 'Verification failed')
                .join('; ')
          : (qualityScore < 35
                ? 'Submission quality is below minimum verification threshold ($qualityScore/100)'
                : 'Verified');

      submissionQuality = isVerified
          ? mapQualityScoreToTier(qualityScore)
          : 'insufficient';

      // Update task with verification results and submission quality on items
      final updatedComments = task.feedback.comments.items.map((item) {
        return item.copyWith(submissionQuality: submissionQuality);
      }).toList();

      final updatedTask = task.copyWith(
        feedback: task.feedback.copyWith(
          comments: task.feedback.comments.copyWith(items: updatedComments),
        ),
        metadata: task.metadata.copyWith(
          submissionQuality: submissionQuality,
          taskInsights: insights,
        ),
      );

      // If not verified, apply penalty while preserving taskInsights
      if (!isVerified) {
        final penalizedTask = updatedTask.copyWith(
          metadata: updatedTask.metadata.copyWith(
            penalty: PenaltyInfo(
              penaltyPoints: 50,
              reason: 'AI Verification Failed: $verificationReason',
              aiPenaltyApplied: true,
            ),
            penaltyPoints: 50,
            taskInsights: insights,
          ),
        );
        return penalizedTask;
      }

      return updatedTask;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(
        e,
        stackTrace,
        'DayTaskAIService.processTaskCompletion',
      );
      return task;
    }
  }

  // -------------------------------------------------------------------------
  // QUALITY SCORING HELPER METHODS
  // -------------------------------------------------------------------------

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

  // -------------------------------------------------------------------------
  // GENERATE TASK INSIGHTS
  // -------------------------------------------------------------------------

  Future<TaskInsights?> generateTaskInsights(
    DayTaskModel task,
    String userId,
  ) async {
    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        return _generateFallbackInsights(task);
      }

      final evaluation = task.evaluateTask();
      final breakdown = evaluation['breakdown'] as Map<String, dynamic>;
      final feedbackText = task.feedback.feedbackText;
      final mediaCount = task.feedback.mediaCount;
      final description = task.aboutTask.taskDescription;

      final context =
          '''
Task: "${task.aboutTask.taskName}"
Description: ${description != null && description.isNotEmpty ? description : 'N/A'}
Priority: ${task.indicators.priority} | Difficulty: ${task.indicators.difficulty} | Status: ${task.indicators.status}
On-Time: ${task.isOnTime} | Rating: ${task.metadata.rating}/5 | Net Score: ${task.metadata.netPoints} pts
Feedback Submitted: ${feedbackText.isNotEmpty ? feedbackText : 'None'}
Evidence Attachments: $mediaCount | Quality: ${task.metadata.submissionQuality ?? 'N/A'}
Breakdown: Feedback: ${breakdown['feedbackPoints']} pts, Priority Bonus: ${breakdown['priorityPoints']} pts, Penalty: ${task.metadata.penaltyPoints} pts
''';

      final prompt =
          '''
As an elite cognitive performance coach, conduct a rigorous, professional post-task performance audit for "${task.aboutTask.taskName}".
Provide in-depth, executive-tier analysis in high-density professional bullet points. Every bullet point must be deeply tailored to the specific domain of this task (technical, academic, fitness, or operational).
Zero fluff. Zero generic platitudes (no "good job", "work harder", or "stay consistent").

Return strictly valid JSON with this structure:
{
  "strengths": [
    "2-3 professional, specific bullet points analyzing execution discipline, technical/subject mastery, and quality proof"
  ],
  "areas_for_improvement": [
    "1-2 sharp, analytical bullet points identifying friction, timing gaps, or depth bottlenecks"
  ],
  "recommendations": [
    "2-3 actionable, tactical protocols tailored to this exact task domain for future iterations"
  ]
}

$context
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are an elite productivity and cognitive performance coach. Output strictly valid JSON with high-density, professional bullet points.',
          taskCategory: NovaTaskCategory.reasoningAudit,
          maxTokens: 380,
          temperature: 0.5,
          sourceTable: 'day_tasks',
          sourceRecordId: task.id,
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'insights_generation',
        );

        if (response.isSuccess && response.response.trim().isNotEmpty) {
          return _parseInsightsFromAI(response.response, task);
        }
      }

      return _generateFallbackInsights(task);
    } catch (e, stackTrace) {
      ErrorHandler.handleError(
        e,
        stackTrace,
        'DayTaskAIService.generateTaskInsights',
      );
      return _generateFallbackInsights(task);
    }
  }

  TaskInsights _parseInsightsFromAI(String aiResponse, DayTaskModel task) {
    // 1. Try parsing JSON format first
    try {
      var cleaned = aiResponse.trim();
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
      cleaned = cleaned.replaceAll(
        RegExp(r'^```(?:json)?\s*', multiLine: true),
        '',
      );
      cleaned = cleaned
          .replaceAll(RegExp(r'\s*```$', multiLine: true), '')
          .trim();
      final firstBrace = cleaned.indexOf('{');
      final lastBrace = cleaned.lastIndexOf('}');
      if (firstBrace != -1 && lastBrace != -1 && lastBrace > firstBrace) {
        final jsonStr = cleaned.substring(firstBrace, lastBrace + 1);
        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        final rawStrengths = map['strengths'] as List?;
        final rawImprovements =
            (map['areas_for_improvement'] ?? map['improvements']) as List?;
        final rawRecs = map['recommendations'] as List?;
        if (rawStrengths != null ||
            rawImprovements != null ||
            rawRecs != null) {
          final fallback = _generateFallbackInsights(task);
          return TaskInsights(
            strengths: rawStrengths != null
                ? AiMarkdownCleaner.cleanList(rawStrengths)
                : fallback.strengths,
            areasForImprovement: rawImprovements != null
                ? AiMarkdownCleaner.cleanList(rawImprovements)
                : fallback.areasForImprovement,
            patterns: _generatePatterns(task),
            recommendations: rawRecs != null
                ? AiMarkdownCleaner.cleanList(rawRecs)
                : fallback.recommendations,
          );
        }
      }
    } catch (e) {
      logW(
        'JSON parse failed in DayTaskAIService._parseInsightsFromAI ($e), falling back to line parser',
      );
    }

    // 2. Line-by-line fallback parser
    final lines = aiResponse
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    final strengths = <String>[];
    final improvements = <String>[];
    final recommendations = <String>[];

    String currentSection = '';
    for (final line in lines) {
      final lower = line.toLowerCase();
      if (lower.contains('strength')) {
        currentSection = 'strengths';
      } else if (lower.contains('improvement') || lower.contains('area')) {
        currentSection = 'improvements';
      } else if (lower.contains('recommendation')) {
        currentSection = 'recommendations';
      } else if (line.trim().startsWith('-') ||
          line.trim().startsWith('•') ||
          line.trim().startsWith('*')) {
        final item = line.replaceFirst(RegExp(r'^[-•*]\s*'), '').trim();
        if (item.isNotEmpty) {
          if (currentSection == 'strengths') {
            strengths.add(item);
          } else if (currentSection == 'improvements') {
            improvements.add(item);
          } else if (currentSection == 'recommendations') {
            recommendations.add(item);
          }
        }
      }
    }

    final fallback = _generateFallbackInsights(task);
    return TaskInsights(
      strengths: strengths.isNotEmpty ? strengths : fallback.strengths,
      areasForImprovement: improvements.isNotEmpty
          ? improvements
          : fallback.areasForImprovement,
      patterns: _generatePatterns(task),
      recommendations: recommendations.isNotEmpty
          ? recommendations
          : fallback.recommendations,
    );
  }

  TaskInsights _generateFallbackInsights(DayTaskModel task) {
    if (task.id.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'day_task_insights',
        recordId: task.id,
        userId: task.userId,
      );
    }
    final strengths = <String>[];
    final improvements = <String>[];
    final recommendations = <String>[];
    final name = task.aboutTask.taskName;
    final feedbackWords = task.feedback.feedbackText
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;

    if (task.isOnTime) {
      strengths.add(
        'High Execution Velocity: Finalized "$name" strictly within the scheduled checkpoint window.',
      );
    }
    if (task.feedbackCount > 0) {
      strengths.add(
        'Documented Verification: Logged $feedbackWords qualitative feedback words substantiated with ${task.feedback.mediaCount} verified proof item(s).',
      );
    }
    if (task.metadata.netPoints >= 40) {
      strengths.add(
        'Performance Yield: Secured ${task.metadata.netPoints} net points under ${task.indicators.difficulty} difficulty tier.',
      );
    }
    if (strengths.isEmpty) {
      strengths.add(
        'Structured Focus: Initiated and completed active focus block for "$name".',
      );
    }

    if (task.metadata.penaltyPoints > 0) {
      improvements.add(
        'Friction Mitigation: Eliminate ${task.metadata.penaltyPoints} penalty deduction by establishing a 15-minute intermediate buffer.',
      );
    }
    if (feedbackWords < 20) {
      improvements.add(
        'Qualitative Depth: Expand feedback documentation with domain-specific metrics, technical breakthroughs, and obstacles overcome.',
      );
    }
    if (improvements.isEmpty) {
      improvements.add(
        'Pacing Optimization: Track energy levels throughout the block to calibrate optimal session length.',
      );
    }

    recommendations.add(
      'Active Retrieval Protocol: Record immediate qualitative reflections within 5 minutes of task closure to capture cognitive breakthroughs.',
    );
    recommendations.add(
      'Evidence Fidelity: Attach multimedia artifacts (screenshots, audio memos, or logs) to unlock maximum authenticity bonuses.',
    );
    recommendations.add(
      'Sprint Pacing: Break high-complexity tasks into 25-minute Pomodoro intervals to prevent late-session cognitive fatigue.',
    );

    return TaskInsights(
      strengths: strengths,
      areasForImprovement: improvements,
      patterns: _generatePatterns(task),
      recommendations: recommendations,
    );
  }

  InsightPatterns _generatePatterns(DayTaskModel task) {
    final completionTime = task.timeline.completionTime;
    String? timeBeforeDeadline;

    if (completionTime != null) {
      final diff = task.timeline.endingTime.difference(completionTime);
      if (diff.isNegative) {
        timeBeforeDeadline = '${diff.inMinutes.abs()} minutes late';
      } else {
        timeBeforeDeadline = '${diff.inMinutes} minutes early';
      }
    }

    return InsightPatterns(
      completionTime: completionTime
          ?.toIso8601String()
          .split('T')[1]
          .substring(0, 8),
      timeBeforeDeadline: timeBeforeDeadline,
      feedbackEntriesSubmitted: task.feedbackCount,
      averageFeedbackQuality: task.metadata.submissionQuality ?? 'N/A',
      mediaTypesProvided: task.feedback.comments.items
          .where((c) => c.mediaUrls.isNotEmpty)
          .expand((c) => c.mediaUrls.map((_) => 'image'))
          .toList(),
      consistencyRating: task.metadata.rating >= 4.0
          ? 'high'
          : task.metadata.rating >= 2.5
          ? 'medium'
          : 'low',
      engagementLevel: task.feedbackCount > 0 && task.feedback.mediaCount > 0
          ? 'high'
          : 'medium',
    );
  }

  /// Generates dedicated coaching insights when a task is missed or failed past midnight
  TaskInsights generateFailureInsights(DayTaskModel task, {String? reason}) {
    final name = task.aboutTask.taskName;
    return TaskInsights(
      strengths: [
        'Focus Intent Established: Structured focus block was scheduled for "$name".',
      ],
      areasForImprovement: [
        'Execution Consistency: Task missed without verified feedback before midnight lock; -100 missed penalty incurred.',
        'Deadline Protection: Establish calendar buffers and set alarms earlier to prevent session forfeiture.',
      ],
      patterns: _generatePatterns(task),
      recommendations: [
        'Early Alarm Verification: Enable Full-Screen Alarms with Nova Voice announcements to guarantee active alerts.',
        'Immediate Incremental Logging: Log partial task progress earlier in the day rather than postponing to evening.',
        'Reduced Scope Calibration: Reduce initial session scope to build momentum and maintain daily streak.',
      ],
    );
  }
}
