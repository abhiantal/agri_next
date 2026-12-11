// FILE: lib/features/personal/bucket_model/services/bucket_ai_service.dart

import 'dart:convert';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/services/offline_ai_upgrade_manager.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RESULT CLASSES
// ─────────────────────────────────────────────────────────────────────────────

class BucketAISummaryResult {
  final String summary;
  final String suggestion;
  final List<String> aiPlan;

  BucketAISummaryResult({
    required this.summary,
    required this.suggestion,
    required this.aiPlan,
  });
}

class FeedbackVerificationResult {
  final bool verified;
  final String reason;
  final int qualityScore;
  final String submissionQuality;
  final FeedbackInsights? insights;

  FeedbackVerificationResult({
    required this.verified,
    required this.reason,
    this.qualityScore = 0,
    this.submissionQuality = 'poor',
    this.insights,
  });
}

class ItemInsightsResult {
  final String completionQuality;
  final List<String> strengths;
  final String timeToCompletion;
  final int engagementScore;
  final List<String>? recommendations;

  ItemInsightsResult({
    required this.completionQuality,
    required this.strengths,
    required this.timeToCompletion,
    required this.engagementScore,
    this.recommendations,
  });
}

class BucketInsightsResult {
  final List<String> strengths;
  final List<String> areasForImprovement;
  final BucketPatterns patterns;
  final List<String> achievementHighlights;
  final PersonalGrowth personalGrowth;
  final List<String> recommendations;
  final ComparisonToPeers comparisonToPeers;
  final String milestoneSignificance;

  BucketInsightsResult({
    required this.strengths,
    required this.areasForImprovement,
    required this.patterns,
    required this.achievementHighlights,
    required this.personalGrowth,
    required this.recommendations,
    required this.comparisonToPeers,
    required this.milestoneSignificance,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// BUCKET AI SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class BucketAiService {
  static final BucketAiService _instance = BucketAiService._internal();
  factory BucketAiService() => _instance;
  BucketAiService._internal();

  final _aiService = UniversalAIService();
  final _tokenManager = TokenManagerService();

  // ============================================================
  // FEEDBACK VERIFICATION & INSIGHTS
  // ============================================================

  /// Comprehensive feedback verification with quality assessment
  Future<FeedbackVerificationResult> verifyFeedbackWithInsights({
    required BucketModel bucket,
    required ChecklistItem item,
    required String feedbackText,
    required List<ChecklistFeedbackMedia> mediaUrls,
    required List<String> keyLearnings,
    required List<String> challengesFaced,
  }) async {
    try {
      // Calculate basic metrics
      final wordCount = feedbackText.trim().split(RegExp(r'\s+')).length;
      final mediaCount = mediaUrls.length;
      final hasKeyLearnings = keyLearnings.isNotEmpty;
      final hasChallenges = challengesFaced.isNotEmpty;

      // Build context for AI
      final context =
          '''
Bucket Goal: ${bucket.title}
Bucket Description: ${bucket.details.description}
Checklist Task: ${item.task}
Feedback Text: $feedbackText
Word Count: $wordCount
Media Count: $mediaCount
Key Learnings: ${keyLearnings.join(', ')}
Challenges Faced: ${challengesFaced.join(', ')}
Has Key Learnings: $hasKeyLearnings
Has Challenges: $hasChallenges
''';

      final prompt =
          '''
Analyze this feedback submission and provide a strict, objective quality assessment.
Grading criteria:
- Text Quality (0-100):
  * < 5 words: score 10 ("minimal")
  * 5-14 words: score 30 ("basic")
  * 15-29 words: score 55 ("fair")
  * 30-59 words: score 75 ("good")
  * 60-99 words: score 88 ("comprehensive")
  * 100+ words: score 98 ("exceptional")
- Media Quality (0-100): 0 media = 0 ("not_relevant"), 1 = 50 ("relevant"), 2 = 75 ("highly_relevant"), 3+ = 100 ("perfectly_relevant").
- Goal Alignment (0-100): Score whether the text specifically mentions the task or goal progress.
- Submission Quality: "exceptional" (85-100) | "excellent" (70-84) | "good" (50-69) | "fair" (30-49) | "poor" (15-29) | "insufficient" (0-14).
- Verified: true ONLY if quality_score >= 35 AND the submission contains genuine effort (not a 2-word placeholder). If < 5 words without media or learnings, verified MUST be false.

Return JSON with this exact structure:
{
  "verified": bool,
  "reason": string,
  "quality_score": int (0-100),
  "submission_quality": "exceptional" | "excellent" | "good" | "fair" | "poor" | "insufficient",
  "text_quality": {
    "score": int,
    "detail_level": "exceptional" | "comprehensive" | "good" | "basic" | "minimal",
    "emotion": "high" | "medium" | "low" | null,
    "reflection_quality": string or null
  },
  "media_quality": {
    "score": int,
    "relevance": "perfectly_relevant" | "highly_relevant" | "relevant" | "somewhat_relevant" | "not_relevant",
    "has_evidence": bool
  },
  "goal_alignment": {
    "score": int,
    "alignment": "perfectly_aligned" | "well_aligned" | "moderately_aligned" | "poorly_aligned" | "not_aligned",
    "mentioned_task": bool,
    "milestone_achieved": bool or null
  },
  "strengths": [string, ...],
  "improvements": [string, ...],
  "special_recognition": string or null
}

Context:
$context
''';

      final estimated = _tokenManager.estimateTokensFromText(prompt);

      if (await _tokenManager.canUseTokens(bucket.userId, estimated)) {
        final res = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are a strict, objective AI evaluation judge assessing task feedback quality. Output ONLY valid JSON matching the requested schema. Do NOT include markdown code blocks, rules, reasoning, or conversational preamble.',
          taskCategory: NovaTaskCategory.strictJudge,
          maxTokens: 450,
          temperature: 0.2,
          sourceTable: 'bucket_models',
          sourceRecordId: bucket.id,
          contextType: AiConstants.contextVerification,
          aiUsageSource: 'feedback_verification_insights',
          allowOfflineFallback: true,
        );

        if (res.isSuccess && res.response.trim().isNotEmpty) {
          try {
            final cleaned = _cleanJsonResponse(res.response);
            final parsed = jsonDecode(cleaned);
            if (parsed is Map<String, dynamic> &&
                parsed.containsKey('verified')) {
              return _buildFeedbackVerificationResult(
                parsed,
                wordCount,
                mediaCount,
                hasKeyLearnings,
                hasChallenges,
              );
            }
          } catch (jsonErr) {
            logW(
              '⚠️ Could not parse AI verification JSON ($jsonErr), falling back to local evaluation. Raw response: ${res.response}',
            );
          }
        }
      }

      // Fallback to local calculation
      return _calculateLocalFeedbackInsights(
        feedbackText: feedbackText,
        mediaUrls: mediaUrls,
        keyLearnings: keyLearnings,
        challengesFaced: challengesFaced,
        wordCount: wordCount,
        mediaCount: mediaCount,
        taskName: item.task,
        bucketTitle: bucket.title,
      );
    } catch (e) {
      logE('❌ Feedback verification error: $e');
      return _calculateLocalFeedbackInsights(
        feedbackText: feedbackText,
        mediaUrls: mediaUrls,
        keyLearnings: keyLearnings,
        challengesFaced: challengesFaced,
        wordCount: feedbackText.trim().split(RegExp(r'\s+')).length,
        mediaCount: mediaUrls.length,
        taskName: item.task,
        bucketTitle: bucket.title,
      );
    }
  }

  /// Simplified verification for backward compatibility
  Future<({bool success, String feedback})> verifyFeedbackSimple({
    required BucketModel bucket,
    required String taskName,
    required String feedbackText,
    required List<String> mediaUrls,
  }) async {
    final result = await verifyFeedbackWithInsights(
      bucket: bucket,
      item: bucket.checklist.firstWhere((i) => i.task == taskName),
      feedbackText: feedbackText,
      mediaUrls: mediaUrls
          .map((url) => ChecklistFeedbackMedia(type: 'image', url: url))
          .toList(),
      keyLearnings: [],
      challengesFaced: [],
    );

    return (success: result.verified, feedback: result.reason);
  }

  // ============================================================
  // ITEM INSIGHTS GENERATION
  // ============================================================

  /// Generate comprehensive insights for a checklist item
  Future<ItemInsightsResult> generateItemInsights({
    required BucketModel bucket,
    required ChecklistItem item,
  }) async {
    try {
      final totalFeedbacks = item.feedbacks.length;
      final verifiedFeedbacks = item.feedbacks
          .where((f) => f.isAiVerified == true)
          .length;
      final avgQuality = item.feedbacks.isEmpty
          ? 0
          : item.feedbacks
                    .map((f) => f.feedbackInsights?.qualityScore ?? 0)
                    .reduce((a, b) => a + b) ~/
                totalFeedbacks;

      final context =
          '''
Bucket Goal: "${bucket.title}"
Category: ${bucket.categoryType ?? 'Life Goal'} / ${bucket.subTypes ?? 'General'}
Checklist Task: "${item.task}"
Status: ${item.done ? 'Completed' : 'Pending'}
Feedbacks: $totalFeedbacks logged ($verifiedFeedbacks AI-verified) | Quality Score: $avgQuality/100 | Points: ${item.points}
''';

      final prompt =
          '''
Analyze this checklist item's completion for bucket list goal "${bucket.title}".
Context:
$context

Act as an Elite Personal Goal & Achievement Coach. Provide concise, professional task insights.
Guidelines:
- Strengths and recommendations MUST be substantive analytical sentences (10-18 words).
- Do NOT prepend bullet characters (• or -) inside strings.

Return strictly valid JSON:
{
  "completion_quality": "${avgQuality >= 75
              ? 'exceptional'
              : avgQuality >= 50
              ? 'good'
              : 'fair'}",
  "strengths": [
    "Milestone Execution: Successfully achieved task deliverables with verified completion evidence.",
    "Reflective Commitment: Documented practical feedback reinforcing personal accountability."
  ],
  "time_to_completion": "${item.done ? 'Completed on schedule' : 'In Progress'}",
  "engagement_score": ${(avgQuality > 0 ? avgQuality : 60)},
  "recommendations": [
    "Leverage momentum from this milestone to schedule the subsequent checklist task.",
    "Attach high-resolution media proof to maximize authentication scoring."
  ],
  "milestone_significance": "Key structural milestone contributing to overall goal completion."
}
''';

      final estimated = _tokenManager.estimateTokensFromText(prompt);

      if (await _tokenManager.canUseTokens(bucket.userId, estimated)) {
        final res = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are an elite goal coach. Output strictly valid JSON without preamble.',
          taskCategory: NovaTaskCategory.reasoningAudit,
          maxTokens: 450,
          temperature: 0.5,
          sourceTable: 'bucket_models',
          sourceRecordId: bucket.id,
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'item_insights',
          allowOfflineFallback: true,
        );

        if (res.isSuccess && res.response.trim().isNotEmpty) {
          try {
            final cleaned = _cleanJsonResponse(res.response);
            final parsed = jsonDecode(cleaned);

            if (parsed is Map<String, dynamic> &&
                parsed.containsKey('strengths') &&
                (parsed['strengths'] as List).isNotEmpty) {
              return ItemInsightsResult(
                completionQuality:
                    parsed['completion_quality']?.toString() ?? 'good',
                strengths: List<String>.from(parsed['strengths'] ?? []),
                timeToCompletion:
                    parsed['time_to_completion']?.toString() ?? 'Completed',
                engagementScore: (parsed['engagement_score'] ?? avgQuality)
                    .toInt(),
                recommendations: parsed['recommendations'] != null
                    ? List<String>.from(parsed['recommendations'])
                    : null,
              );
            }
          } catch (jsonErr) {
            logW(
              '⚠️ Failed to parse ItemInsights JSON: $jsonErr. Response was: ${res.response}',
            );
          }
        }
      }

      return _calculateLocalItemInsights(
        item,
        totalFeedbacks,
        verifiedFeedbacks,
        avgQuality,
      );
    } catch (e) {
      logE('❌ Item insights error: $e');
      return _calculateLocalItemInsights(
        item,
        item.feedbacks.length,
        item.feedbacks.where((f) => f.isAiVerified == true).length,
        0,
      );
    }
  }

  // ============================================================
  // BUCKET INSIGHTS GENERATION
  // ============================================================

  /// Generate comprehensive bucket-level insights
  Future<BucketInsightsResult?> generateBucketInsights({
    required BucketModel bucket,
  }) async {
    try {
      final completed = bucket.checklist.where((i) => i.done).length;
      final total = bucket.checklist.length;
      final progress = bucket.metadata.progress.toInt();
      final rating = bucket.metadata.rating;
      final totalFeedbacks = bucket.checklist.fold(
        0,
        (sum, i) => sum + i.feedbacks.length,
      );
      final totalMediaFiles = bucket.checklist.fold(
        0,
        (sum, i) =>
            sum + i.feedbacks.fold(0, (s, f) => s + f.content.mediaUrls.length),
      );
      final totalWordCount = bucket.checklist.fold(
        0,
        (sum, i) =>
            sum + i.feedbacks.fold(0, (s, f) => s + f.content.wordCount),
      );

      final context =
          '''
Bucket: "${bucket.title}"
Category: ${bucket.categoryType ?? 'General'} / ${bucket.subTypes ?? 'General'}
Description: ${bucket.details.description}
Motivation: ${bucket.details.motivation}
Outcome Goal: ${bucket.details.outCome}
Completed Tasks: $completed / $total
Progress: $progress% | Rating: ${rating.toStringAsFixed(1)}/5.0
Feedbacks: $totalFeedbacks logged | Media Attachments: $totalMediaFiles | Total Words: $totalWordCount
Points Earned: ${bucket.metadata.pointsEarned} | Net Points: ${bucket.metadata.netTotalPoints}
Status: ${bucket.status}
''';

      final prompt =
          '''
Analyze this bucket list achievement comprehensively.
Context:
$context

Act as an Elite Life Achievement Architect & Performance Psychologist. Provide an incisive, professional analysis.
Guidelines for bullet strings:
- Each bullet MUST be a substantive, domain-specific analytical sentence (12-20 words).
- Do NOT prepend bullet characters (• or -) inside strings.
- Emphasize experiential growth, execution discipline, and personal transformation.

Return strictly valid JSON:
{
  "strengths": [
    "Experiential Execution: Maintained steadfast dedication toward \\"${bucket.title}\\" with $completed validated milestone tasks.",
    "Documentation Fidelity: Captured authentic reflections and multimedia artifacts reinforcing long-term memory formation."
  ],
  "areas_for_improvement": [
    "Milestone Pacing: Pre-schedule remaining task checkpoints to maintain active progression.",
    "Reflective Depth: Elaborate on emotional challenges and lessons learned to maximize personal transformation."
  ],
  "patterns": {
    "completion_pace": "${progress >= 100
              ? 'Completed'
              : progress >= 50
              ? 'Steady Cadence'
              : 'Developing'}",
    "documentation_quality": "${totalMediaFiles >= 2 ? 'Exceptional' : 'Standard'}",
    "emotional_journey": "${rating >= 4.0 ? 'Deeply reflective & inspiring' : 'Goal-focused execution'}",
    "engagement_trend": "${progress >= 70 ? 'High Momentum' : 'Consistent'}",
    "best_feedback": "Documented execution milestone",
    "average_feedback_quality": ${(rating * 18).clamp(20, 95).toInt()}
  },
  "achievement_highlights": [
    "Successfully validated $completed of $total checklist tasks toward \\"${bucket.title}\\".",
    "Accumulated ${bucket.metadata.netTotalPoints} net achievement points reflecting verified execution."
  ],
  "personal_growth": {
    "confidence_increase": "${progress >= 75 ? 'Substantial' : 'High'}",
    "fear_management": "${progress >= 50 ? 'Transformational' : 'Improving'}",
    "planning_skills": "Disciplined & structured",
    "documentation_ability": "${totalMediaFiles > 0 ? 'Exemplary' : 'Solid'}",
    "inspiration_to_others": "${progress >= 100 ? 'Deeply Inspiring' : 'Positive influence'}",
    "self_awareness": "High & introspective"
  },
  "recommendations": [
    "Time-block designated execution windows for uncompleted checklist tasks.",
    "Compile photographic and reflective highlights into a milestone journal entry.",
    "Share key takeaways with accountability partners to cement personal growth."
  ],
  "comparison_to_peers": {
    "percentile": ${(progress * 0.5 + rating * 8).round().clamp(30, 98)},
    "message": "${progress >= 75 ? 'Top tier achiever: outperforming 75%+ of life goal track records.' : 'Solid progress tracking directly alongside focused life goal cohorts.'}",
    "top_categories": ["Experiential Growth", "Milestone Execution"]
  },
  "milestone_significance": "${progress >= 100 ? 'Major life achievement unlocked: 100% mastery completed.' : 'Strategic progression towards definitive life goal completion.'}"
}
CRITICAL: Return strictly valid JSON starting with { and ending with }.
''';

      final estimated = _tokenManager.estimateTokensFromText(prompt);

      if (await _tokenManager.canUseTokens(bucket.userId, estimated)) {
        final res = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'You are an elite life achievement architect and performance psychologist. Return strictly valid JSON.',
          taskCategory: NovaTaskCategory.reasoningAudit,
          maxTokens: 550,
          temperature: 0.5,
          sourceTable: 'bucket_models',
          sourceRecordId: bucket.id,
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'bucket_insights',
          allowOfflineFallback: true,
        );

        if (res.isSuccess && res.response.trim().isNotEmpty) {
          try {
            final cleaned = _cleanJsonResponse(res.response);
            final parsed = jsonDecode(cleaned);

            if (parsed is Map<String, dynamic> &&
                parsed.containsKey('strengths') &&
                parsed.containsKey('recommendations')) {
              return _buildBucketInsightsResult(
                parsed,
                bucket,
                totalMediaFiles,
                totalWordCount,
              );
            }
          } catch (jsonErr) {
            logW(
              '⚠️ Failed to parse BucketInsights JSON: $jsonErr. Response was: ${res.response}',
            );
          }
        }
      }

      return _calculateLocalBucketInsights(
        bucket,
        totalFeedbacks,
        totalMediaFiles,
        totalWordCount,
      );
    } catch (e) {
      logE('❌ Bucket insights error: $e');
      final totalFeedbacks = bucket.checklist.fold(
        0,
        (sum, i) => sum + i.feedbacks.length,
      );
      final totalMediaFiles = bucket.checklist.fold(
        0,
        (sum, i) =>
            sum + i.feedbacks.fold(0, (s, f) => s + f.content.mediaUrls.length),
      );
      final totalWordCount = bucket.checklist.fold(
        0,
        (sum, i) =>
            sum + i.feedbacks.fold(0, (s, f) => s + f.content.wordCount),
      );
      return _calculateLocalBucketInsights(
        bucket,
        totalFeedbacks,
        totalMediaFiles,
        totalWordCount,
      );
    }
  }

  // ============================================================
  // EXISTING METHODS (UPDATED)
  // ============================================================

  Future<String?> generateCaption(BucketModel bucket, String userId) async {
    try {
      final completed = bucket.checklist.where((i) => i.done).length;
      final total = bucket.checklist.length;
      final progress = bucket.metadata.progress.toInt();
      final rating = bucket.metadata.rating.toStringAsFixed(1);

      final context =
          '''
Bucket: ${bucket.title}
Status: ${bucket.isCompleted ? 'completed' : 'inProgress'}
Checklist: $completed/$total
Progress: $progress%
Rating: $rating
''';

      final prompt =
          '''
Generate a short, engaging caption (under 120 chars) for sharing this bucket.
$context
''';

      final estimated = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimated)) {
        final res = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'Write catchy, motivational captions for bucket updates.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 250,
          temperature: 0.7,
          sourceTable: 'bucket_models',
          sourceRecordId: bucket.id,
          contextType: AiConstants.contextGeneration,
          aiUsageSource: 'caption_generation',
        );
        if (res.isSuccess) {
          final cleanCaption = AiMarkdownCleaner.clean(res.response)
              .replaceAll(RegExp(r'^Caption:\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'^["\s:]+|["\s]+$'), '')
              .trim();
          if (cleanCaption.isNotEmpty) {
            return cleanCaption.substring(0, cleanCaption.length.clamp(0, 120));
          }
        }
      }
      return null;
    } catch (e) {
      logE('❌ Caption generation error: $e');
      return null;
    }
  }

  Future<String?> generateMotivation({
    required BucketModel bucket,
    required String userId,
  }) async {
    try {
      final allDone =
          bucket.checklist.isNotEmpty && bucket.checklist.every((i) => i.done);
      if (!(bucket.isCompleted || allDone)) return null;

      final completed = bucket.checklist.where((i) => i.done).length;
      final total = bucket.checklist.length;
      final progress = bucket.metadata.progress.toInt();
      final rating = bucket.metadata.rating.toStringAsFixed(1);

      final context =
          '''
Bucket: ${bucket.title}
Category: ${bucket.categoryType ?? ''} / ${bucket.subTypes ?? ''}
Checklist: $completed/$total completed
Progress: $progress%
Rating: $rating
Description: ${bucket.details.description}
Motivation: ${bucket.details.motivation}
Outcome: ${bucket.details.outCome}
''';

      final prompt =
          '''
Provide one concise motivational quote for a completed bucket.
Return plain text only, under 24 words.
Context:
$context
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final res = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'Return a short, uplifting motivational quote for achievement.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 200,
          temperature: 0.7,
          sourceTable: 'bucket_models',
          sourceRecordId: bucket.id,
          contextType: AiConstants.contextGeneration,
          aiUsageSource: 'bucket_motivation',
        );
        if (res.isSuccess && res.response.trim().isNotEmpty) {
          final cleanMot = AiMarkdownCleaner.clean(
            res.response,
          ).replaceAll(RegExp(r'^["\s]+|["\s]+$'), '').trim();
          if (cleanMot.isNotEmpty) return cleanMot;
        }
      }

      return _fallbackMotivation(bucket);
    } catch (e) {
      logE('❌ Motivation generation error: $e');
      return _fallbackMotivation(bucket);
    }
  }

  Future<BucketAISummaryResult?> generateBucketSummary({
    required BucketModel bucket,
    required String userId,
  }) async {
    try {
      final completed = bucket.checklist.where((i) => i.done).length;
      final total = bucket.checklist.length;
      final progress = bucket.metadata.progress.toInt();
      final rating = bucket.metadata.rating.toStringAsFixed(1);

      final allFeedbacks = bucket.checklist.expand((i) => i.feedbacks).toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

      final recentNotes = allFeedbacks
          .map((f) => f.content.feedbackText)
          .take(5)
          .toList();

      final context =
          '''
Bucket: ${bucket.title}
Category: ${bucket.categoryType ?? ''} / ${bucket.subTypes ?? ''}
Completed: $completed/$total
Progress: $progress%
Rating: $rating
Description: ${bucket.details.description}
Motivation: ${bucket.details.motivation}
Outcome: ${bucket.details.outCome}
Recent Notes: ${recentNotes.join(' | ')}
Points: ${bucket.metadata.netTotalPoints}
''';

      final prompt =
          '''
Analyze this bucket list achievement:
$context

Act as an Elite Life Achievement Coach. Produce a high-density, professional summary JSON:
- "summary": 2 substantive sentences evaluating progress velocity, motivation alignment, and execution discipline.
- "suggestion": 1 high-leverage tactical directive (12-18 words) for subsequent steps.
- "ai_plan": 3 concrete, sequential action items (10-15 words each).

Return strictly valid JSON:
{
  "summary": "...",
  "suggestion": "...",
  "ai_plan": ["...", "...", "..."]
}
''';

      final estimatedTokens = _tokenManager.estimateTokensFromText(prompt);
      if (await _tokenManager.canUseTokens(userId, estimatedTokens)) {
        final res = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt:
              'Return concise JSON summary with suggestion and ai_plan.',
          taskCategory: NovaTaskCategory.highVolumeFast,
          maxTokens: 450,
          temperature: 0.5,
          sourceTable: 'bucket_models',
          sourceRecordId: bucket.id,
          contextType: AiConstants.contextAnalysis,
          aiUsageSource: 'bucket_summary',
        );

        if (res.isSuccess && res.response.trim().isNotEmpty) {
          try {
            final cleaned = _cleanJsonResponse(res.response);
            final parsed = jsonDecode(cleaned) as Map<String, dynamic>;

            return BucketAISummaryResult(
              summary: (parsed['summary'] ?? '').toString(),
              suggestion: (parsed['suggestion'] ?? '').toString(),
              aiPlan: List<String>.from(parsed['ai_plan'] ?? []),
            );
          } catch (jsonErr) {
            logW(
              '⚠️ Failed to parse BucketSummary JSON: $jsonErr. Response was: ${res.response}',
            );
          }
        }
      }

      return _fallbackSummary(bucket);
    } catch (e) {
      logE('❌ Bucket summary error: $e');
      return _fallbackSummary(bucket);
    }
  }

  // ============================================================
  // HELPER METHODS
  // ============================================================

  String _cleanJsonResponse(String response) {
    String cleaned = response.trim();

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

    // Strip markdown code fence blocks if present
    cleaned = cleaned.replaceAll(
      RegExp(r'^```(?:json)?\s*', multiLine: true),
      '',
    );
    cleaned = cleaned
        .replaceAll(RegExp(r'\s*```$', multiLine: true), '')
        .trim();

    // Look for outermost JSON object
    final firstBrace = cleaned.indexOf('{');
    final lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace != -1 && lastBrace > firstBrace) {
      return cleaned.substring(firstBrace, lastBrace + 1).trim();
    }

    if (firstBrace != -1 && (lastBrace == -1 || lastBrace <= firstBrace)) {
      String sub = cleaned.substring(firstBrace).trim();
      final quoteCount = RegExp(r'(?<!\\)"').allMatches(sub).length;
      if (quoteCount % 2 != 0) {
        sub += '"';
      }
      int openBrackets = 0;
      int openBraces = 0;
      bool inQuote = false;
      for (int i = 0; i < sub.length; i++) {
        final c = sub[i];
        if (c == '"' && (i == 0 || sub[i - 1] != '\\')) {
          inQuote = !inQuote;
        } else if (!inQuote) {
          if (c == '[') openBrackets++;
          if (c == ']') openBrackets = (openBrackets - 1).clamp(0, 999);
          if (c == '{') openBraces++;
          if (c == '}') openBraces = (openBraces - 1).clamp(0, 999);
        }
      }
      while (openBrackets > 0) {
        sub += ']';
        openBrackets--;
      }
      while (openBraces > 0) {
        sub += '}';
        openBraces--;
      }
      return sub;
    }

    return cleaned;
  }

  FeedbackVerificationResult _buildFeedbackVerificationResult(
    Map<String, dynamic> parsed,
    int wordCount,
    int mediaCount,
    bool hasKeyLearnings,
    bool hasChallenges,
  ) {
    final textQuality = FeedbackTextQuality.fromJson(parsed['text_quality']);
    final mediaQuality = FeedbackMediaQuality.fromJson(parsed['media_quality']);
    final goalAlignment = FeedbackGoalAlignment.fromJson(
      parsed['goal_alignment'],
    );

    final insights = FeedbackInsights(
      submissionQuality: parsed['submission_quality']?.toString() ?? 'good',
      qualityScore: (parsed['quality_score'] ?? 0).toInt(),
      assessment: FeedbackAssessment(
        textQuality: textQuality,
        mediaQuality: mediaQuality,
        goalAlignment: goalAlignment,
      ),
      aiVerification: AIVerification(
        verified: parsed['verified'] as bool? ?? true,
        confidence: 95,
        verificationDetails: parsed['reason']?.toString() ?? '',
        flags: [],
      ),
      specialRecognition: parsed['special_recognition']?.toString(),
    );

    return FeedbackVerificationResult(
      verified: parsed['verified'] as bool? ?? true,
      reason: parsed['reason']?.toString() ?? 'Verification completed',
      qualityScore: (parsed['quality_score'] ?? 0).toInt(),
      submissionQuality: parsed['submission_quality']?.toString() ?? 'good',
      insights: insights,
    );
  }

  FeedbackVerificationResult _calculateLocalFeedbackInsights({
    required String feedbackText,
    required List<ChecklistFeedbackMedia> mediaUrls,
    required List<String> keyLearnings,
    required List<String> challengesFaced,
    required int wordCount,
    required int mediaCount,
    String taskName = '',
    String bucketTitle = '',
  }) {
    int textScore = 0;
    int textScore100 = 0;
    String detailLevel = 'minimal';

    // Text quality evaluation (0 - 40 base points, 0-100 scale)
    if (wordCount >= 100) {
      textScore = 40;
      textScore100 = 98;
      detailLevel = 'exceptional';
    } else if (wordCount >= 60) {
      textScore = 36;
      textScore100 = 88;
      detailLevel = 'comprehensive';
    } else if (wordCount >= 30) {
      textScore = 30;
      textScore100 = 75;
      detailLevel = 'good';
    } else if (wordCount >= 15) {
      textScore = 24;
      textScore100 = 55;
      detailLevel = 'fair';
    } else if (wordCount >= 8) {
      textScore = 20;
      textScore100 = 45;
      detailLevel = 'fair';
    } else if (wordCount >= 5) {
      textScore = 12;
      textScore100 = 30;
      detailLevel = 'basic';
    } else if (wordCount > 0) {
      textScore = 4;
      textScore100 = 10;
      detailLevel = 'minimal';
    } else {
      textScore = 0;
      textScore100 = 0;
      detailLevel = 'minimal';
    }

    // Media quality evaluation (0 - 30 base points, 0-100 scale)
    int mediaScore = 0;
    int mediaScore100 = 0;
    String mediaRelevance = 'not_relevant';
    if (mediaCount >= 3) {
      mediaScore = 30;
      mediaScore100 = 100;
      mediaRelevance = 'perfectly_relevant';
    } else if (mediaCount == 2) {
      mediaScore = 22;
      mediaScore100 = 75;
      mediaRelevance = 'highly_relevant';
    } else if (mediaCount == 1) {
      mediaScore = 15;
      mediaScore100 = 50;
      mediaRelevance = 'relevant';
    }

    // Key learnings (0 - 15 points)
    int learningsScore = 0;
    if (keyLearnings.length >= 2) {
      learningsScore = 15;
    } else if (keyLearnings.isNotEmpty) {
      learningsScore = 10;
    }

    // Challenges faced (0 - 15 points)
    int challengesScore = 0;
    if (challengesFaced.length >= 2) {
      challengesScore = 15;
    } else if (challengesFaced.isNotEmpty) {
      challengesScore = 10;
    }

    // Total Quality Score (0 - 100)
    final int score =
        (textScore + mediaScore + learningsScore + challengesScore).clamp(
          0,
          100,
        );

    // Goal alignment evaluation based on task/bucket context
    int alignmentScore = 20;
    String alignment = 'poorly_aligned';
    bool mentionedTask = false;

    final lowerFeedback = feedbackText.toLowerCase();
    final lowerTask = taskName.toLowerCase();
    final lowerTitle = bucketTitle.toLowerCase();

    // Check keyword overlap (excluding generic stopwords)
    final ignoreWords = {
      'it',
      'the',
      'is',
      'a',
      'to',
      'and',
      'completed',
      'done',
      'also',
      'in',
      'of',
      'for',
      'my',
      'this',
      'that',
      'with',
    };
    final taskKeywords = lowerTask
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 2 && !ignoreWords.contains(w))
        .toSet();
    final titleKeywords = lowerTitle
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 2 && !ignoreWords.contains(w))
        .toSet();

    int matchedKeywords = 0;
    for (final kw in [...taskKeywords, ...titleKeywords]) {
      if (lowerFeedback.contains(kw)) matchedKeywords++;
    }

    if (matchedKeywords >= 2) {
      alignmentScore = 90;
      alignment = 'perfectly_aligned';
      mentionedTask = true;
    } else if (matchedKeywords == 1) {
      alignmentScore = 75;
      alignment = 'well_aligned';
      mentionedTask = true;
    } else if (wordCount >= 15) {
      alignmentScore = 55;
      alignment = 'moderately_aligned';
    } else {
      alignmentScore = wordCount >= 5 ? 35 : 15;
      alignment = 'poorly_aligned';
    }

    // Quality tier categorization
    String quality;
    if (score >= 85) {
      quality = 'exceptional';
    } else if (score >= 70) {
      quality = 'excellent';
    } else if (score >= 50) {
      quality = 'good';
    } else if (score >= 30) {
      quality = 'fair';
    } else if (score >= 15) {
      quality = 'poor';
    } else {
      quality = 'insufficient';
    }

    // Strict AI verification decision
    // Must reach fair quality (>= 35) AND have meaningful effort
    final bool verified =
        score >= 35 &&
        (wordCount >= 8 ||
            mediaCount >= 1 ||
            keyLearnings.isNotEmpty ||
            challengesFaced.isNotEmpty);

    String reason;
    if (verified) {
      reason =
          'Verified: $quality quality submission with clear documentation.';
    } else if (wordCount < 5 && mediaCount == 0 && keyLearnings.isEmpty) {
      reason =
          'Submission too brief (< 5 words). Add more details or media evidence for verification.';
    } else {
      reason =
          'Quality score ($score/100) below verification threshold (35). Add reflections or media to verify.';
    }

    final insights = FeedbackInsights(
      submissionQuality: quality,
      qualityScore: score,
      assessment: FeedbackAssessment(
        textQuality: FeedbackTextQuality(
          score: textScore100,
          wordCount: wordCount,
          hasKeyLearnings: keyLearnings.isNotEmpty,
          hasChallenges: challengesFaced.isNotEmpty,
          detailLevel: detailLevel,
        ),
        mediaQuality: FeedbackMediaQuality(
          score: mediaScore100,
          mediaCount: mediaCount,
          hasEvidence: mediaCount > 0,
          relevance: mediaRelevance,
        ),
        goalAlignment: FeedbackGoalAlignment(
          score: alignmentScore,
          alignment: alignment,
          mentionedTask: mentionedTask,
        ),
      ),
      aiVerification: AIVerification(
        verified: verified,
        confidence: verified ? 90 : 60,
        verificationDetails: reason,
        flags: verified ? [] : ['needs_more_detail'],
      ),
    );

    return FeedbackVerificationResult(
      verified: verified,
      reason: reason,
      qualityScore: score,
      submissionQuality: quality,
      insights: insights,
    );
  }

  ItemInsightsResult _calculateLocalItemInsights(
    ChecklistItem item,
    int totalFeedbacks,
    int verifiedFeedbacks,
    int avgQuality,
  ) {
    final double verifiedRatio = totalFeedbacks > 0
        ? verifiedFeedbacks / totalFeedbacks
        : (item.done ? 0.5 : 0.0);

    final int engagementScore =
        ((verifiedRatio * 40) + (avgQuality * 0.4) + (item.done ? 20 : 0))
            .round()
            .clamp(0, 100);

    String quality;
    if (engagementScore >= 85) {
      quality = 'exceptional';
    } else if (engagementScore >= 70) {
      quality = 'excellent';
    } else if (engagementScore >= 50) {
      quality = 'good';
    } else if (engagementScore >= 30) {
      quality = 'fair';
    } else {
      quality = 'poor';
    }

    final hasMedia = item.feedbacks.any((f) => f.content.mediaUrls.isNotEmpty);
    final strengths = <String>[
      if (item.done)
        'Milestone Achieved: Successfully completed task deliverables for "${item.task}".',
      if (verifiedFeedbacks > 0 && verifiedFeedbacks == totalFeedbacks)
        'Fidelity Validated: All session logs fulfilled strict AI verification criteria.'
      else if (verifiedFeedbacks > 0)
        'Verification Consistency: Secured AI validation across $verifiedFeedbacks of $totalFeedbacks feedback logs.'
      else if (totalFeedbacks > 0)
        'Accountability Logged: Recorded $totalFeedbacks structured feedback entry for this milestone.',
      if (hasMedia)
        'Evidence Rigor: Provided authentic multimedia proof validating task execution.',
    ];

    final recommendations = <String>[
      if (verifiedFeedbacks < totalFeedbacks && totalFeedbacks > 0)
        'Provide more detailed reflections (15+ words) and media evidence to unlock full verification score.',
      if (!hasMedia && item.done)
        'Attach photo or video evidence to ensure maximum achievement verification.',
      'Maintain momentum by scheduling the subsequent checklist task within 48 hours.',
    ];

    return ItemInsightsResult(
      completionQuality: quality,
      strengths: strengths,
      timeToCompletion: item.done ? 'Completed' : 'In Progress',
      engagementScore: engagementScore,
      recommendations: recommendations.isNotEmpty ? recommendations : null,
    );
  }

  BucketInsightsResult _calculateLocalBucketInsights(
    BucketModel bucket,
    int totalFeedbacks,
    int totalMediaFiles,
    int totalWordCount,
  ) {
    if (bucket.id.isNotEmpty) {
      OfflineAiUpgradeManager().queueUpgrade(
        type: 'bucket_insights',
        recordId: bucket.id,
        userId: bucket.userId,
      );
    }
    final completed = bucket.checklist.where((i) => i.done).length;
    final total = bucket.checklist.length;
    final progress = bucket.metadata.progress.toInt();

    final allFeedbacks = bucket.checklist.expand((i) => i.feedbacks).toList();
    final verifiedFeedbacks = allFeedbacks
        .where((f) => f.isAiVerified == true)
        .length;

    int avgQuality = 0;
    if (allFeedbacks.isNotEmpty) {
      final sumScores = allFeedbacks.fold<int>(
        0,
        (sum, f) =>
            sum +
            (f.feedbackInsights?.qualityScore ??
                (f.isAiVerified == true ? 50 : 15)),
      );
      avgQuality = sumScores ~/ allFeedbacks.length;
    }

    final strengths = <String>[
      progress >= 100
          ? 'Comprehensive Mastery: Fully completed all $total tasks (100% completion) toward "${bucket.title}".'
          : 'Cadence Retention: Successfully executed $completed of $total tasks ($progress% progress) toward "${bucket.title}".',
      if (verifiedFeedbacks > 0)
        'Verification Rigor: Secured AI validation across $verifiedFeedbacks of $totalFeedbacks feedback logs.'
      else if (totalFeedbacks > 0)
        'Milestone Tracking: Logged $totalFeedbacks structured feedback entries toward goal completion.',
      if (totalMediaFiles > 0)
        'Archival Quality: Compiled $totalMediaFiles multimedia documentation file(s) preserving milestone memory.'
      else
        'Reward Yield: Accumulated ${bucket.metadata.netTotalPoints} net achievement points.',
    ];

    final areas = <String>[
      if (completed < total)
        'Milestone Pacing: Schedule focused execution windows for the remaining ${total - completed} task(s).',
      if (totalFeedbacks < completed)
        'Reflection Fidelity: Add qualitative feedback notes to all completed checklist milestones.',
      if (verifiedFeedbacks < totalFeedbacks)
        'Documentation Depth: Provide richer session notes (15+ words) to secure AI verification.',
      if (totalMediaFiles == 0)
        'Evidence Rigor: Upload photo or video proof to validate authentic task completion.',
    ];

    String docQuality = 'Minimal';
    if (totalMediaFiles >= 3 && totalWordCount >= 60) {
      docQuality = 'Exceptional';
    } else if (totalMediaFiles >= 1 || totalWordCount >= 30) {
      docQuality = 'Good';
    } else if (totalWordCount >= 10) {
      docQuality = 'Basic';
    }

    String engagementTrend = 'Consistent';
    if (verifiedFeedbacks > 0 && verifiedFeedbacks == totalFeedbacks) {
      engagementTrend = 'High Quality';
    } else if (totalFeedbacks == 0) {
      engagementTrend = 'Needs Action';
    }

    // Dynamic percentile based on progress, quality, and evidence
    final int percentile =
        ((progress * 0.45) +
                (avgQuality * 0.35) +
                ((totalMediaFiles > 0 ? 100 : 0) * 0.20))
            .round()
            .clamp(15, 99);

    String peerMessage = 'Average performance';
    if (percentile >= 85) {
      peerMessage = 'Top tier performance';
    } else if (percentile >= 65) {
      peerMessage = 'Above average performance';
    } else if (percentile < 40) {
      peerMessage = 'Getting started';
    }

    return BucketInsightsResult(
      strengths: strengths,
      areasForImprovement: areas,
      patterns: BucketPatterns(
        completionPace: progress >= 100
            ? 'Completed'
            : progress > 50
            ? 'Moderate'
            : 'Slow',
        documentationQuality: docQuality,
        emotionalJourney: avgQuality >= 60
            ? 'Deeply reflective & inspiring'
            : 'Goal-focused execution',
        engagementTrend: engagementTrend,
        bestFeedback: allFeedbacks.isNotEmpty
            ? allFeedbacks
                  .map((f) => f.content.feedbackText)
                  .firstWhere(
                    (t) => t.isNotEmpty,
                    orElse: () => 'Recent submission',
                  )
            : 'No feedback yet',
        averageFeedbackQuality: avgQuality,
        totalMediaFiles: totalMediaFiles,
        totalWordCount: totalWordCount,
      ),
      achievementHighlights: [
        'Completed $completed of $total tasks',
        'Earned ${bucket.metadata.netTotalPoints} net points (${bucket.metadata.rating.toStringAsFixed(1)}★)',
      ],
      personalGrowth: PersonalGrowth(
        confidenceIncrease: progress >= 80 ? 'High' : 'Growing',
        fearManagement: progress >= 50 ? 'Improving' : 'Developing',
        planningSkills: completed > 0 ? 'Strong' : 'Developing',
        documentationAbility: totalMediaFiles > 0 || totalWordCount > 30
            ? 'Strong'
            : 'Basic',
        inspirationToOthers: progress >= 100 ? 'Inspiring' : 'Positive impact',
        selfAwareness: avgQuality >= 50 ? 'High' : 'Developing',
      ),
      recommendations: getWeeklySuggestions(bucket: bucket),
      comparisonToPeers: ComparisonToPeers(
        percentile: percentile,
        message: peerMessage,
        topCategories: ['Consistency', 'Milestones'],
      ),
      milestoneSignificance: progress >= 100
          ? 'Major achievement completed — 100% of tasks finished'
          : 'In progress ($completed of $total tasks completed)',
    );
  }

  BucketInsightsResult _buildBucketInsightsResult(
    Map<String, dynamic> parsed,
    BucketModel bucket,
    int totalMediaFiles,
    int totalWordCount,
  ) {
    return BucketInsightsResult(
      strengths: List<String>.from(parsed['strengths'] ?? []),
      areasForImprovement: List<String>.from(
        parsed['areas_for_improvement'] ?? [],
      ),
      patterns: BucketPatterns(
        completionPace:
            parsed['patterns']?['completion_pace']?.toString() ?? '',
        documentationQuality:
            parsed['patterns']?['documentation_quality']?.toString() ?? '',
        emotionalJourney:
            parsed['patterns']?['emotional_journey']?.toString() ?? '',
        engagementTrend:
            parsed['patterns']?['engagement_trend']?.toString() ?? '',
        bestFeedback: parsed['patterns']?['best_feedback']?.toString() ?? '',
        averageFeedbackQuality:
            (parsed['patterns']?['average_feedback_quality'] ?? 0).toInt(),
        totalMediaFiles: totalMediaFiles,
        totalWordCount: totalWordCount,
      ),
      achievementHighlights: List<String>.from(
        parsed['achievement_highlights'] ?? [],
      ),
      personalGrowth: PersonalGrowth.fromJson(parsed['personal_growth']),
      recommendations: List<String>.from(parsed['recommendations'] ?? []),
      comparisonToPeers: ComparisonToPeers.fromJson(
        parsed['comparison_to_peers'],
      ),
      milestoneSignificance: parsed['milestone_significance']?.toString() ?? '',
    );
  }

  List<String> getWeeklySuggestions({required BucketModel bucket}) {
    final remaining = bucket.checklist.where((i) => !i.done).length;
    final progress = bucket.metadata.progress.toInt();
    final rating = bucket.metadata.rating;

    final suggestions = <String>[];

    if (remaining > 0) {
      suggestions.add('Prioritize top 3 remaining tasks and timebox each.');
    }
    if (progress < 50) {
      suggestions.add('Schedule two focused 45-min sessions this week.');
    } else if (progress < 80) {
      suggestions.add('Convert medium tasks into smaller, 20-min actions.');
    } else if (progress < 100) {
      suggestions.add('Refine outcomes and prepare closing reflections.');
    } else {
      suggestions.add(
        'Goal complete! Celebrate your win and share milestone takeaways.',
      );
    }

    if (rating < 3.0) {
      suggestions.add(
        'Improve quality: add substantive reflections and media to each task.',
      );
    } else {
      suggestions.add('Document learnings and share a snapshot of progress.');
    }

    suggestions.add('Attach relevant photo/media evidence to completed tasks.');
    return suggestions;
  }

  String? getMotivationalQuote({required BucketModel bucket}) {
    final allDone =
        bucket.checklist.isNotEmpty && bucket.checklist.every((i) => i.done);
    if (!(bucket.isCompleted || allDone)) return null;

    final quotes = [
      'Every challenge conquered makes the next one easier.',
      'Your dedication turned goals into achievements. Celebrate this win!',
      'Consistency creates momentum. You finished strong—keep building.',
      'Excellence is a habit. This completion proves your discipline.',
      'You did not just complete a task—you raised your standards.',
    ];
    return quotes[DateTime.now().millisecond % quotes.length];
  }

  String progressString(BucketModel bucket) =>
      '${bucket.metadata.progress.toInt()}%';

  BucketAISummaryResult _fallbackSummary(BucketModel bucket) {
    final offlineResult = _aiService.offlineEngine.generateBucketPlan(
      bucketTitle: bucket.title,
    );
    final completed = bucket.checklist.where((i) => i.done).length;
    final total = bucket.checklist.length;
    final progress = bucket.metadata.progress.toInt();

    String summary;
    if (progress >= 100 && total > 0) {
      summary =
          'Progress 100%. All $total tasks completed for "${bucket.title}". Strategic goals achieved with ${bucket.metadata.netTotalPoints} net points.';
    } else {
      summary =
          'Progress ${progressString(bucket)}. Completed $completed of $total tasks. ${offlineResult['summary']}';
    }

    final suggestion = progress >= 100
        ? 'Goal successfully finished! Reflect on your achievements and share your story.'
        : (offlineResult['suggestion']?.toString() ??
              'Next: focus on remaining tasks and capture feedback.');
    final plan = List<String>.from(
      (offlineResult['aiPlan'] as List?) ??
          getWeeklySuggestions(bucket: bucket),
    );
    return BucketAISummaryResult(
      summary: summary,
      suggestion: suggestion,
      aiPlan: plan,
    );
  }

  String _fallbackMotivation(BucketModel bucket) {
    final p = bucket.metadata.progress.toInt();
    final r = bucket.metadata.rating;
    if (p >= 85 && r >= 4.0) {
      return 'Strong finish on ${bucket.title}. Capture learnings and share a snapshot.';
    }
    if (p >= 60) {
      return 'Momentum is building. Convert remaining tasks into small actions.';
    }
    return 'Time-block two focused sessions and push ${bucket.title} forward.';
  }
}
