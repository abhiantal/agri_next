// FILE: lib/features/personal/bucket_model/models/bucket_model.dart
//
// COMPLETE BUCKET MODEL WITH FULL INSIGHTS SUPPORT
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../shared_widgets/location/task_location_model.dart';
import '../../shared_widgets/helper_widgets/section_view_data.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FEEDBACK INSIGHTS (NEW)
// ─────────────────────────────────────────────────────────────────────────────

class FeedbackTextQuality {
  final int score;
  final int wordCount;
  final bool hasKeyLearnings;
  final bool hasChallenges;
  final String detailLevel;
  final String? emotion;
  final String? emotionalDepth;
  final String? reflectionQuality;
  final String? inspirationFactor;

  const FeedbackTextQuality({
    this.score = 0,
    this.wordCount = 0,
    this.hasKeyLearnings = false,
    this.hasChallenges = false,
    this.detailLevel = 'basic',
    this.emotion,
    this.emotionalDepth,
    this.reflectionQuality,
    this.inspirationFactor,
  });

  factory FeedbackTextQuality.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return FeedbackTextQuality(
      score: (json['score'] ?? 0).toInt(),
      wordCount: (json['word_count'] ?? 0).toInt(),
      hasKeyLearnings: json['has_key_learnings'] == true,
      hasChallenges: json['has_challenges'] == true,
      detailLevel: json['detail_level']?.toString() ?? 'basic',
      emotion: json['emotion']?.toString(),
      emotionalDepth: json['emotional_depth']?.toString(),
      reflectionQuality: json['reflection_quality']?.toString(),
      inspirationFactor: json['inspiration_factor']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'score': score,
    'word_count': wordCount,
    'has_key_learnings': hasKeyLearnings,
    'has_challenges': hasChallenges,
    'detail_level': detailLevel,
    if (emotion != null) 'emotion': emotion,
    if (emotionalDepth != null) 'emotional_depth': emotionalDepth,
    if (reflectionQuality != null) 'reflection_quality': reflectionQuality,
    if (inspirationFactor != null) 'inspiration_factor': inspirationFactor,
  };
}

class FeedbackMediaQuality {
  final int score;
  final int mediaCount;
  final bool hasEvidence;
  final String relevance;
  final bool? hasVideo;
  final String? quality;

  const FeedbackMediaQuality({
    this.score = 0,
    this.mediaCount = 0,
    this.hasEvidence = false,
    this.relevance = 'not_relevant',
    this.hasVideo,
    this.quality,
  });

  factory FeedbackMediaQuality.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return FeedbackMediaQuality(
      score: (json['score'] ?? 0).toInt(),
      mediaCount: (json['media_count'] ?? 0).toInt(),
      hasEvidence: json['has_evidence'] == true,
      relevance: json['relevance']?.toString() ?? 'not_relevant',
      hasVideo: json['has_video'] as bool?,
      quality: json['quality']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'score': score,
    'media_count': mediaCount,
    'has_evidence': hasEvidence,
    'relevance': relevance,
    if (hasVideo != null) 'has_video': hasVideo,
    if (quality != null) 'quality': quality,
  };
}

class FeedbackGoalAlignment {
  final int score;
  final String alignment;
  final bool mentionedTask;
  final bool? milestoneAchieved;
  final bool? personalGrowthEvident;
  final bool? futurePlanning;

  const FeedbackGoalAlignment({
    this.score = 0,
    this.alignment = 'not_aligned',
    this.mentionedTask = false,
    this.milestoneAchieved,
    this.personalGrowthEvident,
    this.futurePlanning,
  });

  factory FeedbackGoalAlignment.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return FeedbackGoalAlignment(
      score: (json['score'] ?? 0).toInt(),
      alignment: json['alignment']?.toString() ?? 'not_aligned',
      mentionedTask: json['mentioned_task'] == true,
      milestoneAchieved: json['milestone_achieved'] as bool?,
      personalGrowthEvident: json['personal_growth_evident'] as bool?,
      futurePlanning: json['future_planning'] as bool?,
    );
  }

  Map<String, dynamic> toJson() => {
    'score': score,
    'alignment': alignment,
    'mentioned_task': mentionedTask,
    if (milestoneAchieved != null) 'milestone_achieved': milestoneAchieved,
    if (personalGrowthEvident != null)
      'personal_growth_evident': personalGrowthEvident,
    if (futurePlanning != null) 'future_planning': futurePlanning,
  };
}

class FeedbackAssessment {
  final FeedbackTextQuality textQuality;
  final FeedbackMediaQuality mediaQuality;
  final FeedbackGoalAlignment goalAlignment;

  const FeedbackAssessment({
    required this.textQuality,
    required this.mediaQuality,
    required this.goalAlignment,
  });

  factory FeedbackAssessment.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return FeedbackAssessment(
      textQuality: FeedbackTextQuality.fromJson(json['text_quality']),
      mediaQuality: FeedbackMediaQuality.fromJson(json['media_quality']),
      goalAlignment: FeedbackGoalAlignment.fromJson(json['goal_alignment']),
    );
  }

  Map<String, dynamic> toJson() => {
    'text_quality': textQuality.toJson(),
    'media_quality': mediaQuality.toJson(),
    'goal_alignment': goalAlignment.toJson(),
  };
}

class AIVerification {
  final bool verified;
  final int confidence;
  final String verificationDetails;
  final List<String> flags;

  const AIVerification({
    this.verified = false,
    this.confidence = 0,
    this.verificationDetails = '',
    this.flags = const [],
  });

  factory AIVerification.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return AIVerification(
      verified: json['verified'] == true,
      confidence: (json['confidence'] ?? 0).toInt(),
      verificationDetails: json['verification_details']?.toString() ?? '',
      flags: _parseJsonbStringList(json['flags']),
    );
  }

  Map<String, dynamic> toJson() => {
    'verified': verified,
    'confidence': confidence,
    'verification_details': verificationDetails,
    'flags': flags,
  };
}

class FeedbackInsights {
  final String submissionQuality;
  final int qualityScore;
  final FeedbackAssessment assessment;
  final AIVerification? aiVerification;
  final String? specialRecognition;

  const FeedbackInsights({
    this.submissionQuality = 'poor',
    this.qualityScore = 0,
    required this.assessment,
    this.aiVerification,
    this.specialRecognition,
  });

  factory FeedbackInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return FeedbackInsights(
      submissionQuality: json['submission_quality']?.toString() ?? 'poor',
      qualityScore: (json['quality_score'] ?? 0).toInt(),
      assessment: FeedbackAssessment.fromJson(json['assessment']),
      aiVerification: json['ai_verification'] != null
          ? AIVerification.fromJson(json['ai_verification'])
          : null,
      specialRecognition: json['special_recognition']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'submission_quality': submissionQuality,
    'quality_score': qualityScore,
    'assessment': assessment.toJson(),
    if (aiVerification != null) 'ai_verification': aiVerification!.toJson(),
    if (specialRecognition != null) 'special_recognition': specialRecognition,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// ITEM INSIGHTS (NEW)
// ─────────────────────────────────────────────────────────────────────────────

class ItemInsights {
  final String completionQuality;
  final int totalFeedbackCount;
  final int verifiedFeedbackCount;
  final List<String> strengths;
  final String timeToCompletion;
  final int engagementScore;
  final String? status;
  final List<String>? recommendations;
  final String? milestoneSignificance;

  const ItemInsights({
    this.completionQuality = 'poor',
    this.totalFeedbackCount = 0,
    this.verifiedFeedbackCount = 0,
    this.strengths = const [],
    this.timeToCompletion = '',
    this.engagementScore = 0,
    this.status,
    this.recommendations,
    this.milestoneSignificance,
  });

  factory ItemInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return ItemInsights(
      completionQuality: json['completion_quality']?.toString() ?? 'poor',
      totalFeedbackCount: (json['total_feedback_count'] ?? 0).toInt(),
      verifiedFeedbackCount: (json['verified_feedback_count'] ?? 0).toInt(),
      strengths: _parseJsonbStringList(json['strengths']),
      timeToCompletion: json['time_to_completion']?.toString() ?? '',
      engagementScore: (json['engagement_score'] ?? 0).toInt(),
      status: json['status']?.toString(),
      recommendations: json['recommendations'] != null
          ? _parseJsonbStringList(json['recommendations'])
          : null,
      milestoneSignificance: json['milestone_significance']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'completion_quality': completionQuality,
    'total_feedback_count': totalFeedbackCount,
    'verified_feedback_count': verifiedFeedbackCount,
    'strengths': strengths,
    'time_to_completion': timeToCompletion,
    'engagement_score': engagementScore,
    if (status != null) 'status': status,
    if (recommendations != null) 'recommendations': recommendations,
    if (milestoneSignificance != null)
      'milestone_significance': milestoneSignificance,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// CHECKLIST FEEDBACK
// ─────────────────────────────────────────────────────────────────────────────

class ChecklistFeedbackMedia {
  final String type;
  final String url;

  const ChecklistFeedbackMedia({required this.type, required this.url});

  factory ChecklistFeedbackMedia.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return ChecklistFeedbackMedia(
      type: json['type']?.toString() ?? 'image',
      url: json['url']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {'type': type, 'url': url};
}

class ChecklistFeedbackContent {
  final String feedbackText;
  final List<ChecklistFeedbackMedia> mediaUrls;
  final List<String> keyLearnings;
  final List<String> challengesFaced;

  const ChecklistFeedbackContent({
    this.feedbackText = '',
    this.mediaUrls = const [],
    this.keyLearnings = const [],
    this.challengesFaced = const [],
  });

  factory ChecklistFeedbackContent.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return ChecklistFeedbackContent(
      feedbackText: json['feedback_text']?.toString() ?? '',
      mediaUrls: _parseJsonbList(
        json['media_urls'],
        (m) => ChecklistFeedbackMedia.fromJson(m),
      ),
      keyLearnings: _parseJsonbStringList(json['key_learnings']),
      challengesFaced: _parseJsonbStringList(json['challenges_faced']),
    );
  }

  ChecklistFeedbackContent copyWith({
    String? feedbackText,
    List<ChecklistFeedbackMedia>? mediaUrls,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
  }) {
    return ChecklistFeedbackContent(
      feedbackText: feedbackText ?? this.feedbackText,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      keyLearnings: keyLearnings ?? this.keyLearnings,
      challengesFaced: challengesFaced ?? this.challengesFaced,
    );
  }

  Map<String, dynamic> toJson() => {
    'feedback_text': feedbackText,
    'media_urls': mediaUrls.map((m) => m.toJson()).toList(),
    'key_learnings': keyLearnings,
    'challenges_faced': challengesFaced,
  };

  int get wordCount {
    if (feedbackText.trim().isEmpty) return 0;
    return feedbackText
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .length;
  }
}

class ChecklistFeedback {
  final String id;
  final DateTime timestamp;
  final ChecklistFeedbackContent content;
  final bool? isAiVerified;
  final String? aiFeedback;
  final FeedbackInsights? feedbackInsights;

  const ChecklistFeedback({
    required this.id,
    required this.timestamp,
    required this.content,
    this.isAiVerified,
    this.aiFeedback,
    this.feedbackInsights,
  });

  factory ChecklistFeedback.fromJson(Map<String, dynamic> json) {
    return ChecklistFeedback(
      id: json['id']?.toString() ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      content: ChecklistFeedbackContent.fromJson(json['content']),
      isAiVerified: json['is_ai_verified'] as bool?,
      aiFeedback: json['ai_feedback']?.toString(),
      feedbackInsights: json['feedback_insights'] != null
          ? FeedbackInsights.fromJson(json['feedback_insights'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'content': content.toJson(),
    'is_ai_verified': isAiVerified,
    'ai_feedback': aiFeedback,
    if (feedbackInsights != null)
      'feedback_insights': feedbackInsights!.toJson(),
  };

  ChecklistFeedback copyWith({
    String? id,
    DateTime? timestamp,
    ChecklistFeedbackContent? content,
    bool? isAiVerified,
    String? aiFeedback,
    FeedbackInsights? feedbackInsights,
  }) => ChecklistFeedback(
    id: id ?? this.id,
    timestamp: timestamp ?? this.timestamp,
    content: content ?? this.content,
    isAiVerified: isAiVerified ?? this.isAiVerified,
    aiFeedback: aiFeedback ?? this.aiFeedback,
    feedbackInsights: feedbackInsights ?? this.feedbackInsights,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// CHECKLIST ITEM
// ─────────────────────────────────────────────────────────────────────────────

class ChecklistItem {
  final String id;
  final String task;
  final bool done;
  final DateTime? date;
  final int points;
  final List<ChecklistFeedback> feedbacks;
  final ItemInsights? itemInsights;
  final bool isVisibleToPublic;

  const ChecklistItem({
    required this.id,
    required this.task,
    this.done = false,
    this.date,
    this.points = 0,
    this.feedbacks = const [],
    this.itemInsights,
    this.isVisibleToPublic = true,
  });

  int get feedbackCount => feedbacks.length;

  List<ChecklistFeedbackMedia> get allMedia =>
      feedbacks.expand((f) => f.content.mediaUrls).toList();

  /// Standardized checklist item points calculation based on completion & feedback quality
  static int calculateItemPoints({
    required bool done,
    required List<ChecklistFeedback> feedbacks,
  }) {
    if (!done && feedbacks.isEmpty) return 0;
    int pts = 0;
    if (done) {
      pts += 15; // Base points for completing the task checkpoint
    }
    for (final fb in feedbacks) {
      final isVerified = fb.isAiVerified == true;
      final qScore = fb.feedbackInsights?.qualityScore ?? 0;
      final words = fb.content.wordCount;
      final mediaCount = fb.content.mediaUrls.length;
      final hasLearnings = fb.content.keyLearnings.isNotEmpty;
      final hasChallenges = fb.content.challengesFaced.isNotEmpty;

      if (isVerified) {
        // Verified quality contribution (3 to 10 points based on quality score)
        pts += (qScore / 10).round().clamp(3, 10);
        // Media bonus (up to 10 points)
        if (mediaCount > 0) {
          pts += (mediaCount * 3).clamp(3, 10);
        }
        // Deep reflection bonuses
        if (hasLearnings) pts += 4;
        if (hasChallenges) pts += 4;
      } else {
        // Unverified / basic note acknowledgment
        if (words >= 15 || mediaCount > 0 || hasLearnings || hasChallenges) {
          pts += 5;
        } else if (words >= 3) {
          pts += 2;
        }
      }
    }
    return pts.clamp(0, 50); // Cap per task item at 50 points
  }

  factory ChecklistItem.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    final feedbacks = _parseJsonbList(
      json['feedbacks'],
      (m) => ChecklistFeedback.fromJson(m),
    );
    final done = json['done'] == true || json['done'] == 1;
    final calculatedPoints = calculateItemPoints(
      done: done,
      feedbacks: feedbacks,
    );

    return ChecklistItem(
      id: json['id']?.toString() ?? '',
      task: json['task']?.toString() ?? '',
      done: done,
      date: json['date'] != null
          ? DateTime.tryParse(json['date'].toString())
          : null,
      points: calculatedPoints,
      feedbacks: feedbacks,
      itemInsights: json['item_insights'] != null
          ? ItemInsights.fromJson(json['item_insights'])
          : null,
      isVisibleToPublic: json['is_visible_to_public'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'task': task,
    'done': done,
    'date': date?.toIso8601String(),
    'points': points,
    'feedbackCount': feedbackCount,
    'feedbacks': feedbacks.map((f) => f.toJson()).toList(),
    if (itemInsights != null) 'item_insights': itemInsights!.toJson(),
    'is_visible_to_public': isVisibleToPublic,
  };

  ChecklistItem copyWith({
    String? id,
    String? task,
    bool? done,
    DateTime? date,
    int? points,
    List<ChecklistFeedback>? feedbacks,
    ItemInsights? itemInsights,
    bool? isVisibleToPublic,
  }) => ChecklistItem(
    id: id ?? this.id,
    task: task ?? this.task,
    done: done ?? this.done,
    date: date ?? this.date,
    points: points ?? this.points,
    feedbacks: feedbacks ?? this.feedbacks,
    itemInsights: itemInsights ?? this.itemInsights,
    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BUCKET INSIGHTS (ENHANCED)
// ─────────────────────────────────────────────────────────────────────────────

class BucketPatterns {
  final String completionPace;
  final String documentationQuality;
  final String emotionalJourney;
  final String engagementTrend;
  final String bestFeedback;
  final int averageFeedbackQuality;
  final int totalMediaFiles;
  final int totalWordCount;

  const BucketPatterns({
    this.completionPace = '',
    this.documentationQuality = '',
    this.emotionalJourney = '',
    this.engagementTrend = '',
    this.bestFeedback = '',
    this.averageFeedbackQuality = 0,
    this.totalMediaFiles = 0,
    this.totalWordCount = 0,
  });

  factory BucketPatterns.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BucketPatterns(
      completionPace: json['completion_pace']?.toString() ?? '',
      documentationQuality: json['documentation_quality']?.toString() ?? '',
      emotionalJourney: json['emotional_journey']?.toString() ?? '',
      engagementTrend: json['engagement_trend']?.toString() ?? '',
      bestFeedback: json['best_feedback']?.toString() ?? '',
      averageFeedbackQuality: (json['average_feedback_quality'] ?? 0).toInt(),
      totalMediaFiles: (json['total_media_files'] ?? 0).toInt(),
      totalWordCount: (json['total_word_count'] ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'completion_pace': completionPace,
    'documentation_quality': documentationQuality,
    'emotional_journey': emotionalJourney,
    'engagement_trend': engagementTrend,
    'best_feedback': bestFeedback,
    'average_feedback_quality': averageFeedbackQuality,
    'total_media_files': totalMediaFiles,
    'total_word_count': totalWordCount,
  };
}

class PersonalGrowth {
  final String confidenceIncrease;
  final String fearManagement;
  final String planningSkills;
  final String documentationAbility;
  final String inspirationToOthers;
  final String selfAwareness;

  const PersonalGrowth({
    this.confidenceIncrease = '',
    this.fearManagement = '',
    this.planningSkills = '',
    this.documentationAbility = '',
    this.inspirationToOthers = '',
    this.selfAwareness = '',
  });

  factory PersonalGrowth.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return PersonalGrowth(
      confidenceIncrease: json['confidence_increase']?.toString() ?? '',
      fearManagement: json['fear_management']?.toString() ?? '',
      planningSkills: json['planning_skills']?.toString() ?? '',
      documentationAbility: json['documentation_ability']?.toString() ?? '',
      inspirationToOthers: json['inspiration_to_others']?.toString() ?? '',
      selfAwareness: json['self_awareness']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'confidence_increase': confidenceIncrease,
    'fear_management': fearManagement,
    'planning_skills': planningSkills,
    'documentation_ability': documentationAbility,
    'inspiration_to_others': inspirationToOthers,
    'self_awareness': selfAwareness,
  };
}

class ComparisonToPeers {
  final int percentile;
  final String message;
  final List<String> topCategories;

  const ComparisonToPeers({
    this.percentile = 0,
    this.message = '',
    this.topCategories = const [],
  });

  factory ComparisonToPeers.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return ComparisonToPeers(
      percentile: (json['percentile'] ?? 0).toInt(),
      message: json['message']?.toString() ?? '',
      topCategories: _parseJsonbStringList(json['top_categories']),
    );
  }

  Map<String, dynamic> toJson() => {
    'percentile': percentile,
    'message': message,
    'top_categories': topCategories,
  };
}

class DetailedBucketInsights {
  final List<String> strengths;
  final List<String> areasForImprovement;
  final BucketPatterns patterns;
  final List<String> achievementHighlights;
  final PersonalGrowth personalGrowth;
  final List<String> recommendations;
  final ComparisonToPeers comparisonToPeers;
  final String milestoneSignificance;

  const DetailedBucketInsights({
    this.strengths = const [],
    this.areasForImprovement = const [],
    required this.patterns,
    this.achievementHighlights = const [],
    required this.personalGrowth,
    this.recommendations = const [],
    required this.comparisonToPeers,
    this.milestoneSignificance = '',
  });

  factory DetailedBucketInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DetailedBucketInsights(
      strengths: _parseJsonbStringList(json['strengths']),
      areasForImprovement: _parseJsonbStringList(json['areas_for_improvement']),
      patterns: BucketPatterns.fromJson(json['patterns']),
      achievementHighlights: _parseJsonbStringList(
        json['achievement_highlights'],
      ),
      personalGrowth: PersonalGrowth.fromJson(json['personal_growth']),
      recommendations: _parseJsonbStringList(json['recommendations']),
      comparisonToPeers: ComparisonToPeers.fromJson(
        json['comparison_to_peers'],
      ),
      milestoneSignificance: json['milestone_significance']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    'patterns': patterns.toJson(),
    'achievement_highlights': achievementHighlights,
    'personal_growth': personalGrowth.toJson(),
    'recommendations': recommendations,
    'comparison_to_peers': comparisonToPeers.toJson(),
    'milestone_significance': milestoneSignificance,
  };
}

class BucketInsights {
  final List<String> plan;
  final String summary;
  final String suggestion;

  const BucketInsights({
    this.plan = const [],
    this.summary = '',
    this.suggestion = '',
  });

  factory BucketInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BucketInsights(
      plan: _parseJsonbStringList(json['plan']),
      summary: json['summary']?.toString() ?? '',
      suggestion: json['suggestion']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'plan': plan,
    'summary': summary,
    'suggestion': suggestion,
  };

  BucketInsights copyWith({
    List<String>? plan,
    String? summary,
    String? suggestion,
  }) => BucketInsights(
    plan: plan ?? this.plan,
    summary: summary ?? this.summary,
    suggestion: suggestion ?? this.suggestion,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// REWARDS SUMMARY (NEW)
// ─────────────────────────────────────────────────────────────────────────────

class RewardsSummary {
  final int totalRewardsEarned;
  final String highestTierAchieved;
  final int highestTierLevel;
  final int totalRewardPoints;
  final int totalAchievementBonus;
  final List<String> rewardTiersUnlocked;
  final String lastRewardEarned;

  const RewardsSummary({
    this.totalRewardsEarned = 0,
    this.highestTierAchieved = '',
    this.highestTierLevel = 0,
    this.totalRewardPoints = 0,
    this.totalAchievementBonus = 0,
    this.rewardTiersUnlocked = const [],
    this.lastRewardEarned = '',
  });

  factory RewardsSummary.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return RewardsSummary(
      totalRewardsEarned: (json['total_rewards_earned'] ?? 0).toInt(),
      highestTierAchieved: json['highest_tier_achieved']?.toString() ?? '',
      highestTierLevel: (json['highest_tier_level'] ?? 0).toInt(),
      totalRewardPoints: (json['total_reward_points'] ?? 0).toInt(),
      totalAchievementBonus: (json['total_achievement_bonus'] ?? 0).toInt(),
      rewardTiersUnlocked: _parseJsonbStringList(json['reward_tiers_unlocked']),
      lastRewardEarned: json['last_reward_earned']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'total_rewards_earned': totalRewardsEarned,
    'highest_tier_achieved': highestTierAchieved,
    'highest_tier_level': highestTierLevel,
    'total_reward_points': totalRewardPoints,
    'total_achievement_bonus': totalAchievementBonus,
    'reward_tiers_unlocked': rewardTiersUnlocked,
    'last_reward_earned': lastRewardEarned,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// BUCKET METADATA
// ─────────────────────────────────────────────────────────────────────────────

class BucketMetadata {
  final int pointsEarned;
  final int penaltyPoints;
  final int netTotalPoints;
  final double rating;
  final double progress;
  final double consistencyScore;
  final int totalChecklist;
  final int completedChecklist;
  final String priority;
  final String status;
  final RewardPackage? rewardPackage;
  final RewardsSummary? rewardsSummary;
  final BucketInsights insights;
  final DetailedBucketInsights? bucketInsights;
  final bool isVisibleToPublic;

  const BucketMetadata({
    this.pointsEarned = 0,
    this.penaltyPoints = 0,
    this.netTotalPoints = 0,
    this.rating = 0.0,
    this.progress = 0.0,
    this.consistencyScore = 0.0,
    this.totalChecklist = 0,
    this.completedChecklist = 0,
    this.priority = 'medium',
    this.status = 'pending',
    this.rewardPackage,
    this.rewardsSummary,
    this.insights = const BucketInsights(),
    this.bucketInsights,

    this.isVisibleToPublic = true,
  });

  factory BucketMetadata.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BucketMetadata(
      pointsEarned: _asInt(json['points_earned']),
      penaltyPoints: _asInt(json['penalty_points']),
      netTotalPoints: _asInt(json['net_total_points']),
      rating: _asDouble(json['rating']),
      progress: _asDouble(json['progress']),
      consistencyScore: _asDouble(json['consistency_score']),
      totalChecklist: _asInt(json['total_chatlist'] ?? json['total_checklist']),
      completedChecklist: _asInt(
        json['completed_chacklist'] ?? json['completed_checklist'],
      ),
      priority: json['priority']?.toString() ?? 'medium',
      status: json['status']?.toString() ?? 'pending',
      rewardPackage: json['weekly_reward'] != null
          ? RewardPackage.fromJson(_parseJsonb(json['weekly_reward']))
          : (json['reward_package'] != null
                ? RewardPackage.fromJson(_parseJsonb(json['reward_package']))
                : null),
      rewardsSummary: json['rewards_summary'] != null
          ? RewardsSummary.fromJson(json['rewards_summary'])
          : null,
      insights: BucketInsights.fromJson(json['insights']),
      bucketInsights: json['bucket_insights'] != null
          ? DetailedBucketInsights.fromJson(json['bucket_insights'])
          : null,
      isVisibleToPublic: _asBool(json['is_visible_to_public'], true),
    );
  }

  Map<String, dynamic> toJson() => {
    'points_earned': pointsEarned,
    'penalty_points': penaltyPoints,
    'net_total_points': netTotalPoints,
    'rating': rating,
    'progress': progress,
    'consistency_score': consistencyScore,
    'total_chatlist': totalChecklist,
    'completed_chacklist': completedChecklist,
    'priority': priority,
    'status': status,
    if (rewardPackage != null) 'weekly_reward': rewardPackage!.toJson(),
    if (rewardsSummary != null) 'rewards_summary': rewardsSummary!.toJson(),
    'insights': insights.toJson(),
    if (bucketInsights != null) 'bucket_insights': bucketInsights!.toJson(),

    'is_visible_to_public': isVisibleToPublic,
  };

  BucketMetadata copyWith({
    int? pointsEarned,
    int? penaltyPoints,
    int? netTotalPoints,
    double? rating,
    double? progress,
    double? consistencyScore,
    int? totalChecklist,
    int? completedChecklist,
    String? priority,
    String? status,
    RewardPackage? rewardPackage,
    bool clearRewardPackage = false,
    RewardsSummary? rewardsSummary,
    BucketInsights? insights,
    DetailedBucketInsights? bucketInsights,

    bool? isVisibleToPublic,
  }) => BucketMetadata(
    pointsEarned: pointsEarned ?? this.pointsEarned,
    penaltyPoints: penaltyPoints ?? this.penaltyPoints,
    netTotalPoints: netTotalPoints ?? this.netTotalPoints,
    rating: rating ?? this.rating,
    progress: progress ?? this.progress,
    consistencyScore: consistencyScore ?? this.consistencyScore,
    totalChecklist: totalChecklist ?? this.totalChecklist,
    completedChecklist: completedChecklist ?? this.completedChecklist,
    priority: priority ?? this.priority,
    status: status ?? this.status,
    rewardPackage: clearRewardPackage
        ? null
        : (rewardPackage ?? this.rewardPackage),
    rewardsSummary: rewardsSummary ?? this.rewardsSummary,
    insights: insights ?? this.insights,
    bucketInsights: bucketInsights ?? this.bucketInsights,

    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BUCKET DETAILS, TIMELINE, SOCIAL, SHARE (unchanged)
// ─────────────────────────────────────────────────────────────────────────────

class BucketDetails {
  final String description;
  final String motivation;
  final String outCome;
  final List<String> mediaUrl;
  final TaskLocationModel? location;

  const BucketDetails({
    required this.description,
    required this.motivation,
    required this.outCome,
    this.mediaUrl = const [],
    this.location,
  });

  factory BucketDetails.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BucketDetails(
      description: json['description']?.toString() ?? '',
      motivation: json['motivation']?.toString() ?? '',
      outCome: (json['out_come'] ?? json['outcome'] ?? '').toString(),
      mediaUrl: _parseJsonbStringList(json['media_url']),
      location: json['location'] != null
          ? TaskLocationModel.fromJson(json['location'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'description': description,
    'motivation': motivation,
    'out_come': outCome,
    'media_url': mediaUrl,
    if (location != null && location!.isNotEmpty)
      'location': location!.toJson(),
  };

  BucketDetails copyWith({
    String? description,
    String? motivation,
    String? outCome,
    List<String>? mediaUrl,
    TaskLocationModel? location,
  }) => BucketDetails(
    description: description ?? this.description,
    motivation: motivation ?? this.motivation,
    outCome: outCome ?? this.outCome,
    mediaUrl: mediaUrl ?? this.mediaUrl,
    location: location ?? this.location,
  );
}

class BucketTimeline {
  final DateTime addedDate;
  final DateTime? startDate;
  final DateTime? dueDate;
  final DateTime? completeDate;
  final String? timezone;

  const BucketTimeline({
    required this.addedDate,
    this.startDate,
    this.dueDate,
    this.completeDate,
    this.timezone,
  });

  factory BucketTimeline.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    final addedDate = json['added_date'] != null
        ? DateTime.tryParse(json['added_date'].toString()) ?? DateTime.now()
        : DateTime.now();
    final rawDue = json['due_date'] ?? json['dueDate'];
    return BucketTimeline(
      addedDate: addedDate,
      startDate: json['start_date'] != null
          ? DateTime.tryParse(json['start_date'].toString()) ?? addedDate
          : addedDate,
      dueDate: rawDue != null ? DateTime.tryParse(rawDue.toString()) : null,
      completeDate: json['complete_date'] != null
          ? DateTime.tryParse(json['complete_date'].toString())
          : null,
      timezone: json['timezone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'added_date': addedDate.toIso8601String(),
    'start_date': startDate?.toIso8601String(),
    'due_date': dueDate?.toIso8601String(),
    'complete_date': completeDate?.toIso8601String(),
    'timezone': timezone,
  };

  BucketTimeline copyWith({
    DateTime? addedDate,
    DateTime? startDate,
    DateTime? dueDate,
    DateTime? completeDate,
    bool clearCompleteDate = false,
    String? timezone,
  }) => BucketTimeline(
    addedDate: addedDate ?? this.addedDate,
    startDate: startDate ?? this.startDate,
    dueDate: dueDate ?? this.dueDate,
    completeDate: clearCompleteDate
        ? null
        : (completeDate ?? this.completeDate),
    timezone: timezone ?? this.timezone,
  );
}

class BucketSocialInfo {
  final bool isPosted;
  final String visibility;
  final String? postId;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final DateTime? postedAt;
  final PostInsights? postInsights;
  final SectionVisibilitySettings? visibilitySettings;

  const BucketSocialInfo({
    this.isPosted = false,
    this.visibility = 'private',
    this.postId,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.postedAt,
    this.postInsights,
    this.visibilitySettings,
  });

  factory BucketSocialInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BucketSocialInfo(
      isPosted: json['is_posted'] == true || json['is_posted'] == 1,
      visibility: json['visibility']?.toString() ?? 'private',
      postId: json['post_id']?.toString(),
      likesCount: (json['likes_count'] ?? 0).toInt(),
      commentsCount: (json['comments_count'] ?? 0).toInt(),
      sharesCount: (json['shares_count'] ?? 0).toInt(),
      postedAt: json['posted_at'] != null
          ? DateTime.tryParse(json['posted_at'].toString())
          : null,
      postInsights: json['post_insights'] != null
          ? PostInsights.fromJson(json['post_insights'])
          : null,
      visibilitySettings: json['visibility_settings'] != null
          ? SectionVisibilitySettings.fromJson(
              Map<String, dynamic>.from(
                _parseJsonb(json['visibility_settings']),
              ),
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'is_posted': isPosted,
    'visibility': visibility,
    'post_id': postId,
    'likes_count': likesCount,
    'comments_count': commentsCount,
    'shares_count': sharesCount,
    'posted_at': postedAt?.toIso8601String(),
    'post_insights': postInsights?.toJson(),
    if (visibilitySettings != null)
      'visibility_settings': visibilitySettings!.toJson(),
  };

  BucketSocialInfo copyWith({
    bool? isPosted,
    String? visibility,
    String? postId,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    DateTime? postedAt,
    PostInsights? postInsights,
    SectionVisibilitySettings? visibilitySettings,
  }) => BucketSocialInfo(
    isPosted: isPosted ?? this.isPosted,
    visibility: visibility ?? this.visibility,
    postId: postId ?? this.postId,
    likesCount: likesCount ?? this.likesCount,
    commentsCount: commentsCount ?? this.commentsCount,
    sharesCount: sharesCount ?? this.sharesCount,
    postedAt: postedAt ?? this.postedAt,
    postInsights: postInsights ?? this.postInsights,
    visibilitySettings: visibilitySettings ?? this.visibilitySettings,
  );
}

class PostInsights {
  final String? engagementRate;
  final int? reach;
  final String? audienceSentiment;
  final List<TopComment>? topComments;

  const PostInsights({
    this.engagementRate,
    this.reach,
    this.audienceSentiment,
    this.topComments,
  });

  factory PostInsights.fromJson(Map<String, dynamic> json) => PostInsights(
    engagementRate: json['engagement_rate']?.toString(),
    reach: (json['reach'] as num?)?.toInt(),
    audienceSentiment: json['audience_sentiment']?.toString(),
    topComments: (json['top_comments'] as List?)
        ?.map((e) => TopComment.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'engagement_rate': engagementRate,
    'reach': reach,
    'audience_sentiment': audienceSentiment,
    'top_comments': topComments?.map((c) => c.toJson()).toList(),
  };
}

class TopComment {
  final String? user;
  final String? text;
  final String? timestamp;

  const TopComment({this.user, this.text, this.timestamp});

  factory TopComment.fromJson(Map<String, dynamic> json) => TopComment(
    user: json['user']?.toString(),
    text: json['text']?.toString(),
    timestamp: json['timestamp']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'user': user,
    'text': text,
    'timestamp': timestamp,
  };
}

class BucketShareInfo {
  final bool isShared;
  final String shareType;
  final String? shareLink;
  final int shareCount;
  final DateTime? lastSharedAt;
  final ShareAnalytics? shareAnalytics;
  final bool isVisibleToPublic;

  const BucketShareInfo({
    this.isShared = false,
    this.shareType = 'private',
    this.shareLink,
    this.shareCount = 0,
    this.lastSharedAt,
    this.shareAnalytics,
    this.isVisibleToPublic = true,
  });

  factory BucketShareInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BucketShareInfo(
      isShared: json['is_shared'] == true || json['is_shared'] == 1,
      shareType: json['share_type']?.toString() ?? 'private',
      shareLink: json['share_link']?.toString(),
      shareCount: (json['share_count'] ?? 0).toInt(),
      lastSharedAt: json['last_shared_at'] != null
          ? DateTime.tryParse(json['last_shared_at'].toString())
          : null,
      shareAnalytics: json['share_analytics'] != null
          ? ShareAnalytics.fromJson(json['share_analytics'])
          : null,
      isVisibleToPublic:
          json['is_visible_to_public'] == true ||
          json['is_visible_to_public'] == 1 ||
          json['is_visible_to_public'] == null,
    );
  }

  Map<String, dynamic> toJson() => {
    'is_shared': isShared,
    'share_type': shareType,
    'share_link': shareLink,
    'share_count': shareCount,
    'last_shared_at': lastSharedAt?.toIso8601String(),
    'share_analytics': shareAnalytics?.toJson(),
    'is_visible_to_public': isVisibleToPublic,
  };

  BucketShareInfo copyWith({
    bool? isShared,
    String? shareType,
    String? shareLink,
    int? shareCount,
    DateTime? lastSharedAt,
    ShareAnalytics? shareAnalytics,
    bool? isVisibleToPublic,
  }) => BucketShareInfo(
    isShared: isShared ?? this.isShared,
    shareType: shareType ?? this.shareType,
    shareLink: shareLink ?? this.shareLink,
    shareCount: shareCount ?? this.shareCount,
    lastSharedAt: lastSharedAt ?? this.lastSharedAt,
    shareAnalytics: shareAnalytics ?? this.shareAnalytics,
    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );
}

class SharedWithUser {
  final String userId;
  final String displayName;
  final String? profileImage;
  final DateTime sharedAt;
  final String shareDuration;
  final bool isRevoked;

  SharedWithUser({
    required this.userId,
    required this.displayName,
    this.profileImage,
    required this.sharedAt,
    this.shareDuration = 'always',
    this.isRevoked = false,
  });

  factory SharedWithUser.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return SharedWithUser(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
      profileImage: json['profile_image']?.toString(),
      sharedAt: json['shared_at'] != null
          ? DateTime.parse(json['shared_at'].toString()).toLocal()
          : DateTime.now(),
      shareDuration: json['share_duration']?.toString() ?? 'always',
      isRevoked: json['is_revoked'] == true || json['is_revoked'] == 1,
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'display_name': displayName,
    if (profileImage != null) 'profile_image': profileImage,
    'shared_at': sharedAt.toUtc().toIso8601String(),
    'share_duration': shareDuration,
    'is_revoked': isRevoked,
  };

  SharedWithUser copyWith({
    String? userId,
    String? displayName,
    String? profileImage,
    DateTime? sharedAt,
    String? shareDuration,
    bool? isRevoked,
  }) => SharedWithUser(
    userId: userId ?? this.userId,
    displayName: displayName ?? this.displayName,
    profileImage: profileImage ?? this.profileImage,
    sharedAt: sharedAt ?? this.sharedAt,
    shareDuration: shareDuration ?? this.shareDuration,
    isRevoked: isRevoked ?? this.isRevoked,
  );
}

class ShareAnalytics {
  final int? views;
  final int? uniqueViewers;
  final String? clickThroughRate;
  final int? sharedByOthers;
  final double? sharesPerRecipient;
  final List<SharedWithUser>? sharedWithUsers;

  const ShareAnalytics({
    this.views,
    this.uniqueViewers,
    this.clickThroughRate,
    this.sharedByOthers,
    this.sharesPerRecipient,
    this.sharedWithUsers = const [],
  });

  factory ShareAnalytics.fromJson(Map<String, dynamic> json) => ShareAnalytics(
    views: (json['views'] as num?)?.toInt(),
    uniqueViewers: (json['unique_viewers'] as num?)?.toInt(),
    clickThroughRate: json['click_through_rate']?.toString() ?? '0%',
    sharedByOthers: (json['shared_by_others'] as num?)?.toInt(),
    sharesPerRecipient:
        (json['shares_per_recipient'] as num?)?.toDouble() ?? 0.0,
    sharedWithUsers: json['shared_with_users'] != null
        ? _parseJsonbList(
            json['shared_with_users'],
            (e) => SharedWithUser.fromJson(e),
          )
        : const [],
  );

  Map<String, dynamic> toJson() => {
    'views': views,
    'unique_viewers': uniqueViewers,
    'click_through_rate': clickThroughRate,
    'shared_by_others': sharedByOthers,
    'shares_per_recipient': sharesPerRecipient,
    'shared_with_users': sharedWithUsers?.map((e) => e.toJson()).toList(),
  };

  ShareAnalytics copyWith({
    int? views,
    int? uniqueViewers,
    String? clickThroughRate,
    int? sharedByOthers,
    double? sharesPerRecipient,
    List<SharedWithUser>? sharedWithUsers,
  }) => ShareAnalytics(
    views: views ?? this.views,
    uniqueViewers: uniqueViewers ?? this.uniqueViewers,
    clickThroughRate: clickThroughRate ?? this.clickThroughRate,
    sharedByOthers: sharedByOthers ?? this.sharedByOthers,
    sharesPerRecipient: sharesPerRecipient ?? this.sharesPerRecipient,
    sharedWithUsers: sharedWithUsers ?? this.sharedWithUsers,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BUCKET MODEL
// ─────────────────────────────────────────────────────────────────────────────

class BucketModel {
  final String id;
  final String userId;
  final String? categoryId;
  final String? categoryType;
  final String? subTypes;
  final String title;
  final BucketDetails details;
  final List<ChecklistItem> checklist;
  final BucketTimeline timeline;
  final BucketMetadata metadata;
  final BucketSocialInfo socialInfo;
  final BucketShareInfo shareInfo;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BucketModel({
    required this.id,
    required this.userId,
    this.categoryId,
    this.categoryType,
    this.subTypes,
    required this.title,
    required this.details,
    this.checklist = const [],
    required this.timeline,
    required this.metadata,
    this.socialInfo = const BucketSocialInfo(),
    this.shareInfo = const BucketShareInfo(),
    required this.createdAt,
    required this.updatedAt,
  });

  String get bucketId => id;
  bool get isCompleted => metadata.status == 'completed';
  bool get isMissed => metadata.status == 'missed';
  bool get isOverdue => metadata.status == 'overdue';
  bool get isLocked => isCompleted || isMissed;
  TaskLocationModel? get location => details.location;

  /// Completion deadline is full year calculated from goal created date (addedDate).
  DateTime get completionDeadline {
    return calculateCompletionDeadline(
      timeline.addedDate,
      dueDate: timeline.dueDate,
      startDate: timeline.startDate,
    );
  }

  static DateTime calculateCompletionDeadline(
    DateTime createdDate, {
    DateTime? dueDate,
    DateTime? startDate,
  }) {
    final start = startDate ?? createdDate;
    final targetYear = dueDate != null
        ? (dueDate.year >= start.year ? dueDate.year : start.year)
        : start.year;
    return DateTime(targetYear, 12, 31, 23, 59, 59, 999);
  }

  static String calculateStatus({
    required DateTime createdDate,
    required DateTime? dueDate,
    required DateTime? startDate,
    required double completedRatio,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final yearEnd = calculateCompletionDeadline(
      createdDate,
      dueDate: dueDate,
      startDate: startDate,
    );
    final dueEndOfDay = dueDate != null
        ? DateTime(dueDate.year, dueDate.month, dueDate.day, 23, 59, 59, 999)
        : null;

    final allDone = completedRatio >= 1.0;
    if (allDone) {
      return 'completed';
    } else if (currentTime.isAfter(yearEnd)) {
      return completedRatio >= 0.60 ? 'completed' : 'missed';
    } else if (dueEndOfDay != null && currentTime.isAfter(dueEndOfDay)) {
      return 'overdue';
    } else {
      final start = startDate ?? createdDate;
      return currentTime.isBefore(start) ? 'pending' : 'in_progress';
    }
  }

  static Map<String, dynamic> evaluateRewards({
    required DateTime createdDate,
    required DateTime? dueDate,
    required DateTime? startDate,
    required DateTime? completeDate,
    required String priority,
    required int completedItems,
    required int totalItems,
    required int positiveItemPoints,
    required double avgQualityScore,
    required int totalMedia,
    required int totalWords,
    required bool hasReflections,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final total = totalItems == 0 ? 1 : totalItems;
    final double completedRatio = (completedItems / total).clamp(0.0, 1.0);
    final yearEnd = calculateCompletionDeadline(
      createdDate,
      dueDate: dueDate,
      startDate: startDate,
    );
    final dueEndOfDay = dueDate != null
        ? DateTime(dueDate.year, dueDate.month, dueDate.day, 23, 59, 59, 999)
        : null;

    final status = calculateStatus(
      createdDate: createdDate,
      dueDate: dueDate,
      startDate: startDate,
      completedRatio: completedRatio,
      now: currentTime,
    );

    int positivePoints = positiveItemPoints;
    int penaltyPoints = 0;

    if (status == 'completed') {
      positivePoints += 25;
      switch (priority.toLowerCase()) {
        case 'low':
          positivePoints += 5;
          break;
        case 'medium':
          positivePoints += 10;
          break;
        case 'high':
          positivePoints += 15;
          break;
      }
      final effectiveComplete = completeDate ?? currentTime;
      if (dueEndOfDay != null && !effectiveComplete.isAfter(dueEndOfDay)) {
        positivePoints += 15;
      }
    }

    if (status == 'missed') {
      penaltyPoints += 100;
    } else if (dueDate != null) {
      final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
      if (status == 'overdue') {
        final nowDay = DateTime(
          currentTime.year,
          currentTime.month,
          currentTime.day,
        );
        final daysOverdue = nowDay.difference(dueDay).inDays;
        if (daysOverdue > 0) {
          penaltyPoints += (daysOverdue * 2).clamp(0, 100);
        }
      } else if (status == 'completed') {
        final compDate = completeDate ?? currentTime;
        final completeDay = DateTime(
          compDate.year,
          compDate.month,
          compDate.day,
        );
        final daysOverdue = completeDay.difference(dueDay).inDays;
        if (daysOverdue > 0) {
          penaltyPoints += (daysOverdue * 2).clamp(0, 100);
        }
      }
    }

    final int finalScore = (positivePoints - penaltyPoints).clamp(0, 1000000);
    final int progress = (completedRatio * 100).round().clamp(0, 100);

    final double documentationScore =
        ((totalMedia * 0.2) +
                ((totalWords / 120.0).clamp(0.0, 1.0) * 0.5) +
                (hasReflections ? 0.3 : 0.0))
            .clamp(0.0, 1.0);

    final double timelinessScore = status == 'completed'
        ? (dueEndOfDay == null ||
                  !(completeDate ?? currentTime).isAfter(dueEndOfDay)
              ? 1.0
              : 0.7)
        : (status == 'overdue' ? 0.4 : (status == 'missed' ? 0.0 : 0.8));

    final double compositeScore =
        (0.35 * completedRatio +
                0.35 * avgQualityScore +
                0.20 * documentationScore +
                0.10 * timelinessScore)
            .clamp(0.0, 1.0);

    final double rawRating = 1.0 + (4.0 * compositeScore);
    final double rating = (rawRating * 10).round() / 10.0;

    return {
      'status': status,
      'positivePoints': positivePoints,
      'penaltyPoints': penaltyPoints,
      'finalScore': finalScore,
      'rating': rating.clamp(0.0, 5.0),
      'progress': progress,
      'yearEnd': yearEnd,
    };
  }

  /// Whether the bucket is currently within its completion window and operable.
  bool get isWithinActivePeriod {
    if (isLocked) return false;
    final now = DateTime.now();
    return !now.isAfter(completionDeadline);
  }

  String get status {
    if (isCompleted) return 'completed';
    if (isMissed) return 'missed';
    if (isOverdue) return 'overdue';
    final startDate = timeline.startDate ?? timeline.addedDate;
    if (DateTime.now().isBefore(startDate)) return 'pending';
    if (metadata.status.isNotEmpty) return metadata.status;
    return 'in_progress';
  }

  BucketModel recalculateRewards() {
    int positivePoints = 0;

    final completedItems = checklist.where((c) => c.done).length;
    final totalItems = checklist.isEmpty ? 1 : checklist.length;
    final double completedRatio = completedItems / totalItems;
    final bool nowCompleted = completedRatio >= 1.0;

    // 1. Calculate each checklist item's points and add to positivePoints
    final updatedChecklist = checklist.map((item) {
      final itemPts = ChecklistItem.calculateItemPoints(
        done: item.done,
        feedbacks: item.feedbacks,
      );
      positivePoints += itemPts;
      return item.copyWith(points: itemPts);
    }).toList();

    // 2. Timeline, metrics and status calculation via native evaluateRewards
    final due = timeline.dueDate;
    final now = DateTime.now();
    final allFeedbacks = updatedChecklist.expand((i) => i.feedbacks).toList();
    final int totalFeedbacks = allFeedbacks.length;

    double avgQualityScore = 0.0;
    if (totalFeedbacks > 0) {
      final sumQ = allFeedbacks.fold<int>(
        0,
        (sum, f) =>
            sum +
            (f.feedbackInsights?.qualityScore ??
                (f.isAiVerified == true ? 50 : 15)),
      );
      avgQualityScore = (sumQ / totalFeedbacks) / 100.0;
    }

    final int totalMedia = allFeedbacks.fold<int>(
      0,
      (sum, f) => sum + f.content.mediaUrls.length,
    );
    final int totalWords = allFeedbacks.fold<int>(
      0,
      (sum, f) => sum + f.content.wordCount,
    );
    final bool hasReflections = allFeedbacks.any(
      (f) =>
          f.content.keyLearnings.isNotEmpty ||
          f.content.challengesFaced.isNotEmpty,
    );

    final created = timeline.addedDate;
    final eval = evaluateRewards(
      createdDate: created,
      dueDate: due,
      startDate: timeline.startDate ?? timeline.addedDate,
      completeDate: timeline.completeDate,
      priority: metadata.priority,
      completedItems: completedItems,
      totalItems: totalItems,
      positiveItemPoints: positivePoints,
      avgQualityScore: avgQualityScore,
      totalMedia: totalMedia,
      totalWords: totalWords,
      hasReflections: hasReflections,
      now: now,
    );

    final String newStatus = eval['status']?.toString() ?? 'pending';
    final int positivePts = _asInt(eval['positivePoints']);
    final int penaltyPoints = _asInt(eval['penaltyPoints']);
    final int finalScore = _asInt(eval['finalScore']);
    final double newRating = _asDouble(eval['rating']);
    final double newProgress = _asDouble(eval['progress']);
    final double consistencyScore = (completedRatio * 100).clamp(0.0, 100.0);

    final dueEndOfDay = due != null
        ? DateTime(due.year, due.month, due.day, 23, 59, 59)
        : null;

    DateTime? newCompleteDate = timeline.completeDate;
    if ((newStatus == 'completed' || newStatus == 'missed') &&
        newCompleteDate == null) {
      newCompleteDate = DateTime.now();
    } else if (newStatus != 'completed' && newStatus != 'missed') {
      newCompleteDate = null;
    }

    final package = RewardManager.calculate(
      progress: newProgress,
      rating: newRating,
      pointsEarned: finalScore,
      completedDays: completedItems,
      totalDays: totalItems,
      hoursPerDay: 0,
      taskStack: 0,
      source: RewardSource.bucket,
      onTimeCompletion:
          nowCompleted &&
          (dueEndOfDay != null &&
              !(newCompleteDate?.isAfter(dueEndOfDay) ?? false)),
    );

    final newTimeline = timeline.copyWith(
      completeDate: newCompleteDate,
      clearCompleteDate: newCompleteDate == null,
    );

    return copyWith(
      checklist: updatedChecklist,
      timeline: newTimeline,
      metadata: metadata.copyWith(
        pointsEarned: positivePts,
        penaltyPoints: penaltyPoints,
        netTotalPoints: finalScore,
        rating: newRating,
        progress: newProgress,
        consistencyScore: consistencyScore,
        totalChecklist: totalItems,
        completedChecklist: completedItems,
        status: newStatus,
        rewardPackage: (package.earned) ? package : null,
        clearRewardPackage: !package.earned,
      ),
    );
  }

  bool get hasReward => metadata.rewardPackage?.earned ?? false;
  String get tagName => metadata.rewardPackage?.tagName ?? '';
  String get rewardDisplayName =>
      metadata.rewardPackage?.rewardDisplayName ?? '';
  RewardTier get tier => metadata.rewardPackage?.tier ?? RewardTier.spark;
  RewardPackage? get rewardPackage => metadata.rewardPackage;

  List<Color> getCardGradient({required bool isDarkMode}) =>
      CardColorHelper.getTaskCardGradient(
        priority: metadata.priority,
        status: status,
        progress: metadata.progress.toInt(),
        isDarkMode: isDarkMode,
      );

  BoxDecoration getCardDecoration({
    required bool isDarkMode,
    double borderRadius = 16.0,
  }) => CardColorHelper.getCardDecoration(
    priority: metadata.priority,
    status: status,
    progress: metadata.progress.toInt(),
    isDarkMode: isDarkMode,
    borderRadius: borderRadius,
  );

  Color get priorityColor =>
      CardColorHelper.getPriorityColor(metadata.priority);
  Color get progressColor =>
      CardColorHelper.getProgressColor(metadata.progress.toInt());
  Color get statusColor => CardColorHelper.getStatusColor(status);

  factory BucketModel.fromJson(Map<String, dynamic> json) {
    return BucketModel(
      id: json['id']?.toString() ?? json['bucket_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      categoryId: json['category_id']?.toString(),
      categoryType: json['category_type']?.toString(),
      subTypes: json['sub_types']?.toString(),
      title: json['title']?.toString() ?? '',
      details: BucketDetails.fromJson(_parseJsonb(json['details'])),
      checklist: _parseJsonbList(
        json['checklist'],
        (m) => ChecklistItem.fromJson(m),
      ),
      timeline: BucketTimeline.fromJson(_parseJsonb(json['timeline'])),
      metadata: BucketMetadata.fromJson(_parseJsonb(json['metadata'])),
      socialInfo: BucketSocialInfo.fromJson(_parseJsonb(json['social_info'])),
      shareInfo: BucketShareInfo.fromJson(_parseJsonb(json['share_info'])),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'category_id': categoryId,
    'category_type': categoryType,
    'sub_types': subTypes,
    'title': title,
    'details': jsonEncode(details.toJson()),
    'checklist': jsonEncode(checklist.map((c) => c.toJson()).toList()),
    'timeline': jsonEncode(timeline.toJson()),
    'metadata': jsonEncode(metadata.toJson()),
    'social_info': jsonEncode(socialInfo.toJson()),
    'share_info': jsonEncode(shareInfo.toJson()),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Map<String, dynamic> toShareSnapshot() {
    final mediaUrl = details.mediaUrl.isNotEmpty ? details.mediaUrl.first : '';
    return {
      'title': title,
      'category': categoryType,
      'category_id': categoryId ?? '',
      'date': timeline.dueDate != null
          ? timeline.dueDate!.toIso8601String()
          : '',
      'status': status,
      'checklist_total': checklist.length,
      'checklist_done': checklist.where((c) => c.done).length,
      'bucket_url': mediaUrl,
    };
  }

  BucketModel copyWith({
    String? id,
    String? title,
    BucketDetails? details,
    List<ChecklistItem>? checklist,
    BucketTimeline? timeline,
    BucketMetadata? metadata,
    BucketSocialInfo? socialInfo,
    BucketShareInfo? shareInfo,
  }) => BucketModel(
    id: id ?? this.id,
    userId: userId,
    categoryId: categoryId,
    categoryType: categoryType,
    subTypes: subTypes,
    title: title ?? this.title,
    details: details ?? this.details,
    checklist: checklist ?? this.checklist,
    timeline: timeline ?? this.timeline,
    metadata: metadata ?? this.metadata,
    socialInfo: socialInfo ?? this.socialInfo,
    shareInfo: shareInfo ?? this.shareInfo,
    createdAt: createdAt,
    updatedAt: DateTime.now(),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DESERIALIZATION HELPERS
// ─────────────────────────────────────────────────────────────────────────────

int _asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) {
    return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? fallback;
  }
  return fallback;
}

double _asDouble(dynamic v, [double fallback = 0.0]) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

bool _asBool(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final lower = v.toLowerCase().trim();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

List<T> _parseJsonbList<T>(
  dynamic v,
  T Function(Map<String, dynamic>) fromJson,
) {
  final raw = _parseJsonbRaw(v);
  if (raw is List) {
    return raw.whereType<Map<String, dynamic>>().map(fromJson).toList();
  }
  if (raw is Map && raw['items'] is List) {
    return (raw['items'] as List)
        .whereType<Map<String, dynamic>>()
        .map(fromJson)
        .toList();
  }
  return [];
}

List<String> _parseJsonbStringList(dynamic v) {
  final raw = _parseJsonbRaw(v);
  if (raw is List) return raw.map((e) => e.toString()).toList();
  if (raw is Map && raw['items'] is List) {
    return (raw['items'] as List).map((e) => e.toString()).toList();
  }
  if (raw is String && raw.trim().isNotEmpty) {
    return [raw.trim()];
  }
  return [];
}

Map<String, dynamic> _parseJsonb(dynamic v) {
  if (v == null) return {};
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return Map<String, dynamic>.from(v);
  if (v is String && v.isNotEmpty) {
    try {
      final d = jsonDecode(v);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
  }
  return {};
}

dynamic _parseJsonbRaw(dynamic v) {
  if (v == null) return null;
  if (v is Map || v is List) return v;
  if (v is String && v.isNotEmpty) {
    try {
      return jsonDecode(v);
    } catch (_) {}
  }
  return v;
}
