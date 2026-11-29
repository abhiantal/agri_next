// FILE: lib/features/personal/diary_model/models/diary_entry_model.dart

import 'package:flutter/material.dart';
import 'dart:convert';

import 'package:time_chart/media_utility/media_asset_model.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/widgets/logger.dart';
import '../../shared_widgets/helper_widgets/section_view_data.dart';

class DiaryEntryModel {
  final String id;
  final String userId;
  final DateTime entryDate;
  final String? title;
  final DiaryContent? content;

  final DiaryMood? mood;
  final List<DiaryQnA>? shotQna;
  final List<DiaryAttachment>? attachments;
  final DiaryLinkedItems? linkedItems;
  final DiaryMetadata? metadata;
  final DiaryInsights? insights;
  final DiarySettings? settings;
  final DiarySocialInfo? socialInfo;
  final DiaryShareInfo? shareInfo;
  final DateTime createdAt;
  final DateTime updatedAt;

  DiaryEntryModel({
    required this.id,
    required this.userId,
    required this.entryDate,
    this.title,
    this.content,
    this.mood,
    this.shotQna,
    this.attachments,
    this.linkedItems,
    this.metadata,
    this.insights,
    this.settings,
    this.socialInfo,
    this.shareInfo,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DiaryEntryModel.fromJson(Map<String, dynamic> json) {
    final entryId =
        json['entry_id']?.toString() ?? json['id']?.toString() ?? '';
    final rawEntryDate = json['entry_date'];
    if (rawEntryDate == null) {
      logE('❌ Missing entry_date for diary entry ID: $entryId');
      throw FormatException('Missing entry_date in diary entry JSON', json);
    }
    final parsedEntryDate = DateTime.tryParse(rawEntryDate.toString());
    if (parsedEntryDate == null) {
      logE(
        '❌ Unparseable entry_date "$rawEntryDate" for diary entry ID: $entryId',
      );
      throw FormatException(
        'Unparseable entry_date: "$rawEntryDate"',
        rawEntryDate,
      );
    }

    final rawCreatedAt = json['created_at'];
    DateTime parsedCreatedAt = DateTime.now();
    if (rawCreatedAt != null) {
      final dt = DateTime.tryParse(rawCreatedAt.toString());
      if (dt != null) {
        parsedCreatedAt = dt;
      } else {
        logW('⚠️ Unparseable created_at "$rawCreatedAt" for entry $entryId');
      }
    }

    final rawUpdatedAt = json['updated_at'];
    DateTime parsedUpdatedAt = parsedCreatedAt;
    if (rawUpdatedAt != null) {
      final dt = DateTime.tryParse(rawUpdatedAt.toString());
      if (dt != null) {
        parsedUpdatedAt = dt;
      } else {
        logW('⚠️ Unparseable updated_at "$rawUpdatedAt" for entry $entryId');
      }
    }

    return DiaryEntryModel(
      id: entryId,
      userId: json['user_id']?.toString() ?? '',
      entryDate: parsedEntryDate,
      title: json['title']?.toString(),
      content: json['content'] != null
          ? DiaryContent.fromJson(_parseJsonb(json['content']))
          : null,
      mood: json['mood'] != null
          ? DiaryMood.fromJson(_parseJsonb(json['mood']))
          : null,
      shotQna: _parseJsonbList(json['shot_qna'], (e) => DiaryQnA.fromJson(e)),
      attachments: _parseJsonbList(
        json['attachments'],
        (e) => DiaryAttachment.fromJson(e),
      ),
      linkedItems: json['linked_items'] != null
          ? DiaryLinkedItems.fromJson(_parseJsonb(json['linked_items']))
          : null,
      metadata: json['metadata'] != null
          ? DiaryMetadata.fromJson(_parseJsonb(json['metadata']))
          : null,
      insights: json['insights'] != null
          ? DiaryInsights.fromJson(_parseJsonb(json['insights']))
          : null,
      settings: json['settings'] != null
          ? DiarySettings.fromJson(_parseJsonb(json['settings']))
          : null,
      socialInfo: json['social_info'] != null
          ? DiarySocialInfo.fromJson(_parseJsonb(json['social_info']))
          : null,
      shareInfo: json['share_info'] != null
          ? DiaryShareInfo.fromJson(_parseJsonb(json['share_info']))
          : null,
      createdAt: parsedCreatedAt,
      updatedAt: parsedUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'entry_id': id,
      'user_id': userId,
      'entry_date': entryDate.toIso8601String().split('T')[0],
      'title': title,
      'content': content?.toJson(),
      'mood': mood?.toJson(),
      'shot_qna': shotQna?.map((e) => e.toJson()).toList(),
      'attachments': attachments?.map((e) => e.toJson()).toList(),
      if (linkedItems != null) 'linked_items': linkedItems!.toJson(),
      if (metadata != null) 'metadata': metadata!.toJson(),
      if (insights != null) 'insights': insights!.toJson(),
      if (settings != null) 'settings': settings!.toJson(),
      'social_info': socialInfo?.toJson(),
      'share_info': shareInfo?.toJson(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toShareSnapshot() => {
    'id': id,
    'entry_id': id,
    'title': title ?? 'Diary Reflection',
    'date': entryDate.toIso8601String(),
    'entry_date': entryDate.toIso8601String(),
    'mood': mood?.label,
    'feedback_text': content?.feedbackText,
    'snippet': content?.feedbackText,
    if (content != null) 'content': content!.toJson(),
    if (mood != null) 'mood_obj': mood!.toJson(),
  };

  DiaryEntryModel copyWith({
    String? id,
    String? userId,
    DateTime? entryDate,
    String? title,
    DiaryContent? content,
    DiaryMood? mood,
    List<DiaryQnA>? shotQna,
    List<DiaryAttachment>? attachments,
    DiaryLinkedItems? linkedItems,
    DiaryMetadata? metadata,
    DiaryInsights? insights,
    DiarySettings? settings,
    DiarySocialInfo? socialInfo,
    DiaryShareInfo? shareInfo,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DiaryEntryModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      entryDate: entryDate ?? this.entryDate,
      title: title ?? this.title,
      content: content ?? this.content,
      mood: mood ?? this.mood,
      shotQna: shotQna ?? this.shotQna,
      attachments: attachments ?? this.attachments,
      linkedItems: linkedItems ?? this.linkedItems,
      metadata: metadata ?? this.metadata,
      insights: insights ?? this.insights,
      settings: settings ?? this.settings,
      socialInfo: socialInfo ?? this.socialInfo,
      shareInfo: shareInfo ?? this.shareInfo,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // === SECTION ===
  // CONVENIENCE GETTERS
  // === SECTION ===

  bool get hasContent => content != null && content!.feedbackText.isNotEmpty;
  bool get hasTitle => title != null && title!.trim().isNotEmpty;
  bool get hasMood => mood != null && mood!.label != null;
  bool get hasAttachments => attachments != null && attachments!.isNotEmpty;
  bool get hasQnA => shotQna != null && shotQna!.isNotEmpty;
  bool get hasInsights => insights != null;
  bool get isPrivate => settings?.isPrivate ?? true;
  bool get isFavorite => settings?.isFavorite ?? false;
  bool get isPinned => settings?.isPinned ?? false;

  int get wordCount {
    if (content == null || content!.feedbackText.trim().isEmpty) return 0;
    return content!.feedbackText.trim().split(RegExp(r'\s+')).length;
  }

  int? get entryNumber => metadata?.entryNumber;

  String? get feedbackText => content?.feedbackText;
  List<String>? get keyLearnings => content?.keyLearnings;
  List<String>? get challengesFaced => content?.challengesFaced;

  String? get aiSummary => insights?.summary;
  bool get hasReward => metadata?.rewardPackage?.earned ?? false;
  String get tagName => metadata?.rewardPackage?.tagName ?? '';
  String get rewardDisplayName =>
      metadata?.rewardPackage?.rewardDisplayName ?? '';
  RewardTier get tier => metadata?.rewardPackage?.tier ?? RewardTier.spark;
  RewardPackage? get rewardPackage => metadata?.rewardPackage;
  String? get taskColor => metadata?.taskColor;

  bool get isLocked {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entryDay = DateTime(entryDate.year, entryDate.month, entryDate.day);
    return entryDay.isBefore(today);
  }

  String get formattedDate {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[entryDate.month - 1]} ${entryDate.day}, ${entryDate.year}';
  }

  // === SECTION ===
  // CARD DECORATIONS
  // === SECTION ===

  List<Color> getCardGradient({required bool isDarkMode}) {
    return CardColorHelper.getTaskCardGradient(
      priority: taskColor ?? 'medium',
      status: _getMoodBasedStatus(),
      progress: (metadata?.pointsEarned ?? 0) ~/ 50,
      isDarkMode: isDarkMode,
    );
  }

  BoxDecoration getCardDecoration({
    required bool isDarkMode,
    double borderRadius = 16.0,
  }) {
    return CardColorHelper.getCardDecoration(
      priority: taskColor ?? 'medium',
      status: _getMoodBasedStatus(),
      progress: (metadata?.pointsEarned ?? 0) ~/ 50,
      isDarkMode: isDarkMode,
      borderRadius: borderRadius,
    );
  }

  String _getMoodBasedStatus() {
    if (mood == null) return 'pending';
    final rating = mood!.rating;
    if (rating >= 4) return 'completed';
    if (rating >= 3) return 'inprogress';
    if (rating >= 2) return 'upcoming';
    return 'missed';
  }

  // === SECTION ===
  // RECALCULATE REWARDS ENGINE
  // === SECTION ===

  DiaryEntryModel recalculateRewards({double? customConsistency}) {
    final double sScore =
        insights?.sentiment?.sentimentScore ??
        metadata?.sentimentScore ??
        mood?.score ??
        0.0;
    final double currentConsistency =
        customConsistency ?? metadata?.consistencyScore ?? 100.0;
    final answeredQnA = hasQnA ? shotQna!.where((q) => q.isAnswered).length : 0;

    final eval = evaluateRewards(
      hasContent: hasContent,
      wordCount: wordCount,
      attachmentCount: attachments?.length ?? 0,
      linkedItemsCount: linkedItems?.totalCount ?? 0,
      sentimentScore: sScore,
      consistencyScore: currentConsistency,
      hasQnA: hasQnA,
      answeredQnACount: answeredQnA,
    );

    final int pointsEarned = eval['pointsEarned'] as int;
    final int qScore = eval['qualityScore'] as int;
    final String subQuality = eval['submissionQuality'] as String;
    final double rating = eval['rating'] as double;
    final double progress = (eval['progress'] as int).toDouble();

    // Task color mapping
    String tColor = 'medium';
    if (mood != null) {
      if (mood!.rating >= 5) {
        tColor = 'low';
      } else if (mood!.rating >= 3) {
        tColor = 'medium';
      } else if (mood!.rating >= 1) {
        tColor = 'high';
      }
    }

    // Reward Package
    final package = RewardManager.calculate(
      progress: progress,
      rating: rating,
      pointsEarned: pointsEarned,
      completedDays: hasContent ? 1 : 0,
      totalDays: 1,
      hoursPerDay: 0,
      taskStack: 0,
      source: RewardSource.diary,
      onTimeCompletion: hasContent,
    );

    final updatedMetadata =
        (metadata ?? DiaryMetadata(wordCount: 0, hasAttachments: false))
            .copyWith(
              wordCount: wordCount,
              hasAttachments: hasAttachments,
              pointsEarned: pointsEarned,
              rating: rating,
              consistencyScore: currentConsistency,
              qualityScore: qScore.toDouble(),
              submissionQuality: subQuality,
              taskColor: tColor,
              rewardPackage: package.earned ? package : null,
              clearRewardPackage: !package.earned,
            );

    return copyWith(metadata: updatedMetadata);
  }

  // === SECTION ===
  // STATIC QUALITY SCORING HELPER METHODS
  // === SECTION ===

  static int calculateQualityScore({
    required int wordCount,
    required int attachmentCount,
    bool hasQnA = false,
    int answeredQnACount = 0,
    int linkedItemsCount = 0,
    double sentimentScore = 0.0,
  }) {
    int score = 0;
    if (wordCount >= 80) {
      score += 40;
    } else if (wordCount >= 50) {
      score += 32;
    } else if (wordCount >= 25) {
      score += 24;
    } else if (wordCount >= 10) {
      score += 15;
    } else if (wordCount > 0) {
      score += 8;
    }

    if (attachmentCount >= 3) {
      score += 25;
    } else if (attachmentCount == 2) {
      score += 20;
    } else if (attachmentCount == 1) {
      score += 15;
    }

    if (hasQnA) {
      if (answeredQnACount >= 4) {
        score += 20;
      } else if (answeredQnACount >= 2) {
        score += 15;
      } else if (answeredQnACount >= 1) {
        score += 10;
      }
    }

    final int linkAndSentiment =
        (linkedItemsCount * 5) + (sentimentScore > 0 ? 5 : 0);
    score += linkAndSentiment.clamp(0, 15);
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

  static Map<String, dynamic> evaluateRewards({
    required bool hasContent,
    required int wordCount,
    required int attachmentCount,
    required int linkedItemsCount,
    required double sentimentScore,
    required double consistencyScore,
    bool hasQnA = false,
    int answeredQnACount = 0,
  }) {
    double rawPoints = hasContent ? 50.0 : 0.0;
    rawPoints += attachmentCount * 5.0;
    rawPoints += wordCount * 0.5;
    rawPoints += linkedItemsCount * 10.0;
    rawPoints += sentimentScore * 100.0;

    final double pointsEarnedFloat = rawPoints * (consistencyScore / 100.0);
    final int pointsEarned = pointsEarnedFloat.round().clamp(0, 1000000);

    final int qScore = calculateQualityScore(
      wordCount: wordCount,
      attachmentCount: attachmentCount,
      hasQnA: hasQnA,
      answeredQnACount: answeredQnACount,
      linkedItemsCount: linkedItemsCount,
      sentimentScore: sentimentScore,
    );
    final String subQuality = mapQualityScoreToTier(qScore);

    final double completionRatio = (pointsEarned / 500.0).clamp(0.0, 1.0);
    final double qualityRatio = (qScore / 100.0).clamp(0.0, 1.0);
    final double evidenceRatio =
        ((attachmentCount > 0 ? 0.6 : 0.0) + (wordCount >= 30 ? 0.4 : 0.0))
            .clamp(0.0, 1.0);

    final double composite =
        (0.40 * completionRatio + 0.40 * qualityRatio + 0.20 * evidenceRatio)
            .clamp(0.0, 1.0);

    final double rating = (1.0 + 4.0 * composite).clamp(0.0, 5.0);
    final int progress = (pointsEarned / 5.0).round().clamp(0, 100);

    return {
      'pointsEarned': pointsEarned,
      'qualityScore': qScore,
      'submissionQuality': subQuality,
      'rating': rating,
      'progress': progress,
    };
  }

  static int calculateFeedbackQualityScore({
    required int wordCount,
    required int attachmentCount,
    bool hasQnA = false,
    int answeredQnACount = 0,
    int linkedItemsCount = 0,
    double sentimentScore = 0.0,
  }) {
    return calculateQualityScore(
      wordCount: wordCount,
      attachmentCount: attachmentCount,
      hasQnA: hasQnA,
      answeredQnACount: answeredQnACount,
      linkedItemsCount: linkedItemsCount,
      sentimentScore: sentimentScore,
    );
  }

  // === SECTION ===
  // STATIC PROGRESS COMPUTATION FOR COMPATIBILITY & TESTING
  // === SECTION ===

  static int calculateProgress({
    required bool hasContent,
    required int wordCount,
    required bool hasAttachments,
    required int attachmentCount,
    required int linkedItemsCount,
    required double? sentimentScore,
    required double consistencyScore,
    required bool isOverdue,
  }) {
    if (!hasContent) return 0;

    double rawPoints = 50.0;
    rawPoints += attachmentCount * 5.0;
    rawPoints += wordCount * 0.5;
    rawPoints += linkedItemsCount * 10.0;
    rawPoints += (sentimentScore ?? 0.0) * 100.0;

    final double mult = consistencyScore > 1.0
        ? consistencyScore / 100.0
        : consistencyScore;
    final double pointsEarned = rawPoints * mult;
    return pointsEarned.round().clamp(0, 1000000);
  }
}

// === SECTION ===
// DIARY CONTENT (STRUCTURED FORMAT)
// === SECTION ===

class DiaryContent {
  final String feedbackText;
  final List<String> keyLearnings;
  final List<String> challengesFaced;

  DiaryContent({
    required this.feedbackText,
    this.keyLearnings = const [],
    this.challengesFaced = const [],
  });

  bool get isEmpty => feedbackText.isEmpty;
  bool get isNotEmpty => feedbackText.isNotEmpty;
  int get length => feedbackText.length;
  String toLowerCase() => feedbackText.toLowerCase();
  List<String> split(Pattern pattern) => feedbackText.split(pattern);

  @override
  String toString() => feedbackText;

  factory DiaryContent.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiaryContent(
      feedbackText: (json['feedback_text'] ?? json['text'])?.toString() ?? '',
      keyLearnings:
          (json['key_learnings'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      challengesFaced:
          (json['challenges_faced'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'feedback_text': feedbackText,
      if (keyLearnings.isNotEmpty) 'key_learnings': keyLearnings,
      if (challengesFaced.isNotEmpty) 'challenges_faced': challengesFaced,
    };
  }

  DiaryContent copyWith({
    String? feedbackText,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
  }) {
    return DiaryContent(
      feedbackText: feedbackText ?? this.feedbackText,
      keyLearnings: keyLearnings ?? this.keyLearnings,
      challengesFaced: challengesFaced ?? this.challengesFaced,
    );
  }
}

// === SECTION ===
// DIARY SUB-CLASSES
// === SECTION ===

class DiaryMood {
  final int rating;
  final String? label;
  final double score;
  final String? emoji;

  DiaryMood({
    required this.rating,
    this.label,
    required this.score,
    this.emoji,
  });

  factory DiaryMood.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiaryMood(
      rating: _parseInt(json['rating']),
      label: json['label']?.toString(),
      score: _parseDouble(json['score']),
      emoji: json['emoji']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {'rating': rating, 'label': label, 'score': score, 'emoji': emoji};
  }

  Color get moodColor {
    if (rating >= 5) return const Color(0xFF43E97B);
    if (rating >= 4) return const Color(0xFF4FACFE);
    if (rating >= 3) return const Color(0xFFFFE082);
    if (rating >= 2) return const Color(0xFFFF9966);
    return const Color(0xFFFF6B6B);
  }
}

class DiaryQnA {
  final String qnaNumber;
  final String type;
  final String question;
  final String? options;
  final String answer;

  DiaryQnA({
    required this.qnaNumber,
    required this.type,
    required this.question,
    this.options,
    required this.answer,
  });

  factory DiaryQnA.fromJson(dynamic v) {
    final json = _parseJsonb(v);

    // Handle AI sometimes returning literal string "null"
    String parsedAnswer = json['answer']?.toString() ?? '';
    if (parsedAnswer.toLowerCase() == 'null') {
      parsedAnswer = '';
    }

    return DiaryQnA(
      qnaNumber: (json['qna_number'] ?? json['qnaNumber'])?.toString() ?? '',
      type: json['type']?.toString() ?? '',
      question: json['question']?.toString() ?? '',
      options: json['options']?.toString(),
      answer: parsedAnswer,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'qna_number': qnaNumber,
      'type': type,
      'question': question,
      if (options != null) 'options': options,
      'answer': answer,
    };
  }

  bool get isMCQ => type == 'mcq';
  bool get isShortAnswer => type == 'short_answer';
  bool get isAnswered => answer.isNotEmpty;

  List<String> get optionsList =>
      options?.split('|').map((e) => e.trim()).toList() ?? [];
}

class DiaryAttachment {
  final String type;
  final String url;

  DiaryAttachment({required this.type, required this.url});

  factory DiaryAttachment.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiaryAttachment(
      type: json['type']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'type': type, 'url': url};
  }

  DiaryAttachment copyWith({String? type, String? url}) {
    return DiaryAttachment(type: type ?? this.type, url: url ?? this.url);
  }

  factory DiaryAttachment.fromMediaFile(EnhancedMediaFile mediaFile) {
    String typeStr;
    switch (mediaFile.type) {
      case MediaFileType.image:
        typeStr = 'image';
        break;
      case MediaFileType.video:
        typeStr = 'video';
        break;
      case MediaFileType.audio:
        typeStr = 'audio';
        break;
      case MediaFileType.document:
        typeStr = 'document';
        break;
    }
    return DiaryAttachment(type: typeStr, url: mediaFile.url);
  }

  EnhancedMediaFile toMediaFile([int? index, String? idPrefix]) {
    MediaFileType mediaType;
    switch (type.toLowerCase()) {
      case 'image':
        mediaType = MediaFileType.image;
        break;
      case 'video':
        mediaType = MediaFileType.video;
        break;
      case 'audio':
        mediaType = MediaFileType.audio;
        break;
      case 'document':
      case 'pdf':
      case 'note':
        mediaType = MediaFileType.document;
        break;
      default:
        mediaType = EnhancedMediaFile.detectMediaType(url);
    }
    if (EnhancedMediaFile.detectMediaType(url) == MediaFileType.document) {
      mediaType = MediaFileType.document;
    }
    final cleanName = url.split('/').last;
    return EnhancedMediaFile(
      id: idPrefix != null
          ? '${idPrefix}_${cleanName}_${index ?? 0}'
          : '${cleanName}_${index ?? url.hashCode}',
      url: url,
      type: mediaType,
      fileName: cleanName,
      size: null,
    );
  }
}

class DiaryLinkedItems {
  final List<LinkedItem> longGoals;
  final List<LinkedItem> dayTasks;
  final List<LinkedItem> weeklyTasks;
  final List<LinkedItem> bucketItems;

  DiaryLinkedItems({
    this.longGoals = const [],
    this.dayTasks = const [],
    this.weeklyTasks = const [],
    this.bucketItems = const [],
  });

  factory DiaryLinkedItems.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiaryLinkedItems(
      longGoals: _parseJsonbList(
        json['long_goals'],
        (e) => LinkedItem.fromJson(e),
      ),
      dayTasks: _parseJsonbList(
        json['day_tasks'],
        (e) => LinkedItem.fromJson(e),
      ),
      weeklyTasks: _parseJsonbList(
        json['weekly_tasks'],
        (e) => LinkedItem.fromJson(e),
      ),
      bucketItems: _parseJsonbList(
        json['bucket_items'],
        (e) => LinkedItem.fromJson(e),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'long_goals': longGoals.map((e) => e.toJson()).toList(),
      'day_tasks': dayTasks.map((e) => e.toJson()).toList(),
      'weekly_tasks': weeklyTasks.map((e) => e.toJson()).toList(),
      'bucket_items': bucketItems.map((e) => e.toJson()).toList(),
    };
  }

  bool get hasLinks =>
      longGoals.isNotEmpty ||
      dayTasks.isNotEmpty ||
      weeklyTasks.isNotEmpty ||
      bucketItems.isNotEmpty;

  int get totalCount =>
      longGoals.length +
      dayTasks.length +
      weeklyTasks.length +
      bucketItems.length;
}

class LinkedItem {
  final String id;
  final String? title;

  LinkedItem({required this.id, this.title});

  factory LinkedItem.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    final idValue =
        json['goal_id']?.toString() ??
        json['task_id']?.toString() ??
        json['bucket_id']?.toString() ??
        json['id']?.toString();
    return LinkedItem(id: idValue ?? '', title: json['title']?.toString());
  }

  Map<String, dynamic> toJson() {
    return {'id': id, if (title != null) 'title': title};
  }
}

class DiaryMetadata {
  final String? taskColor;
  final RewardPackage? rewardPackage;
  final int wordCount;
  final bool hasAttachments;
  final double? sentimentScore;
  final double consistencyScore;
  final double? qualityScore;
  final String? submissionQuality;
  final int pointsEarned;
  final double rating;
  final int? entryNumber;
  final bool isVisibleToPublic;

  DiaryMetadata({
    this.taskColor,
    this.rewardPackage,
    required this.wordCount,
    required this.hasAttachments,
    this.sentimentScore,
    this.consistencyScore = 0.0,
    this.qualityScore,
    this.submissionQuality,
    this.pointsEarned = 0,
    this.rating = 1.0,
    this.entryNumber,
    this.isVisibleToPublic = true,
  });

  factory DiaryMetadata.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    final rawVisible = json['is_visible_to_public'];
    final isVisible = rawVisible == null
        ? true
        : (rawVisible == true ||
              rawVisible == 1 ||
              rawVisible.toString().toLowerCase() == 'true');
    return DiaryMetadata(
      taskColor: json['task_color']?.toString(),
      rewardPackage: (json['reward_package']) != null
          ? RewardPackage.fromJson(_parseJsonb(json['reward_package']))
          : null,
      wordCount: _parseInt(json['word_count']),
      hasAttachments:
          json['has_attachments'] == true ||
          json['has_attachments'] == 1 ||
          json['has_attachments']?.toString().toLowerCase() == 'true',
      sentimentScore: _parseNullableDouble(json['sentiment_score']),
      consistencyScore: _parseDouble(json['consistency_score']),
      qualityScore: _parseNullableDouble(json['quality_score']),
      submissionQuality: json['submission_quality']?.toString(),
      pointsEarned: _parseInt(json['points_earned']),
      rating: _parseDouble(json['rating'], 1.0),
      entryNumber: _parseNullableInt(json['entry_number']),
      isVisibleToPublic: isVisible,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (taskColor != null) 'task_color': taskColor,
      if (rewardPackage != null) 'reward_package': rewardPackage!.toJson(),
      'word_count': wordCount,
      'has_attachments': hasAttachments,
      'consistency_score': consistencyScore,
      'points_earned': pointsEarned,
      'rating': rating,
      if (sentimentScore != null) 'sentiment_score': sentimentScore,
      if (qualityScore != null) 'quality_score': qualityScore,
      if (submissionQuality != null) 'submission_quality': submissionQuality,
      if (entryNumber != null) 'entry_number': entryNumber,
      'is_visible_to_public': isVisibleToPublic,
    };
  }

  DiaryMetadata copyWith({
    String? taskColor,
    RewardPackage? rewardPackage,
    bool clearRewardPackage = false,
    int? wordCount,
    bool? hasAttachments,
    double? sentimentScore,
    double? consistencyScore,
    double? qualityScore,
    String? submissionQuality,
    int? pointsEarned,
    double? rating,
    int? entryNumber,
    bool? isVisibleToPublic,
  }) {
    return DiaryMetadata(
      taskColor: taskColor ?? this.taskColor,
      rewardPackage: clearRewardPackage
          ? null
          : (rewardPackage ?? this.rewardPackage),
      wordCount: wordCount ?? this.wordCount,
      hasAttachments: hasAttachments ?? this.hasAttachments,
      sentimentScore: sentimentScore ?? this.sentimentScore,
      consistencyScore: consistencyScore ?? this.consistencyScore,
      qualityScore: qualityScore ?? this.qualityScore,
      submissionQuality: submissionQuality ?? this.submissionQuality,
      pointsEarned: pointsEarned ?? this.pointsEarned,
      rating: rating ?? this.rating,
      entryNumber: entryNumber ?? this.entryNumber,
      isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
    );
  }

  bool get hasReward => rewardPackage?.earned ?? false;
  String get tagName => rewardPackage?.tagName ?? '';
  String get rewardDisplayName => rewardPackage?.rewardDisplayName ?? '';
  RewardTier get tier => rewardPackage?.tier ?? RewardTier.spark;
}

class DiarySettings {
  final bool isPrivate;
  final bool isFavorite;
  final bool isPinned;

  DiarySettings({
    required this.isPrivate,
    required this.isFavorite,
    required this.isPinned,
  });

  factory DiarySettings.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiarySettings(
      isPrivate: json['is_private'] == true || json['is_private'] == 1,
      isFavorite: json['is_favorite'] == true || json['is_favorite'] == 1,
      isPinned: json['is_pinned'] == true || json['is_pinned'] == 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'is_private': isPrivate,
      'is_favorite': isFavorite,
      'is_pinned': isPinned,
    };
  }

  DiarySettings copyWith({bool? isPrivate, bool? isFavorite, bool? isPinned}) {
    return DiarySettings(
      isPrivate: isPrivate ?? this.isPrivate,
      isFavorite: isFavorite ?? this.isFavorite,
      isPinned: isPinned ?? this.isPinned,
    );
  }
}

// === SECTION ===
// SOCIAL & SHARE INFO
// === SECTION ===

class DiarySocialInfo {
  final bool isPosted;
  final String visibility;
  final String? postId;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final DateTime? postedAt;
  final PostInsights? postInsights;
  final SectionVisibilitySettings? visibilitySettings;

  const DiarySocialInfo({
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

  factory DiarySocialInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiarySocialInfo(
      isPosted:
          json['is_posted'] == true ||
          json['is_posted'] == 1 ||
          json['is_posted']?.toString().toLowerCase() == 'true',
      visibility: json['visibility']?.toString() ?? 'private',
      postId: json['post_id']?.toString(),
      likesCount: _parseInt(json['likes_count']),
      commentsCount: _parseInt(json['comments_count']),
      sharesCount: _parseInt(json['shares_count']),
      postedAt: json['posted_at'] != null
          ? DateTime.tryParse(json['posted_at'].toString())
          : null,
      postInsights: json['post_insights'] != null
          ? PostInsights.fromJson(_parseJsonb(json['post_insights']))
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
    if (postId != null) 'post_id': postId,
    'likes_count': likesCount,
    'comments_count': commentsCount,
    'shares_count': sharesCount,
    if (postedAt != null) 'posted_at': postedAt?.toIso8601String(),
    if (postInsights != null) 'post_insights': postInsights!.toJson(),
    if (visibilitySettings != null)
      'visibility_settings': visibilitySettings!.toJson(),
  };

  DiarySocialInfo copyWith({
    bool? isPosted,
    String? visibility,
    String? postId,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    DateTime? postedAt,
    PostInsights? postInsights,
    SectionVisibilitySettings? visibilitySettings,
  }) => DiarySocialInfo(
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

  factory PostInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return PostInsights(
      engagementRate: json['engagement_rate']?.toString(),
      reach: (json['reach'] as num?)?.toInt(),
      audienceSentiment: json['audience_sentiment']?.toString(),
      topComments: (json['top_comments'] as List?)
          ?.map((e) => TopComment.fromJson(_parseJsonb(e)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (engagementRate != null) 'engagement_rate': engagementRate,
    if (reach != null) 'reach': reach,
    if (audienceSentiment != null) 'audience_sentiment': audienceSentiment,
    if (topComments != null)
      'top_comments': topComments!.map((c) => c.toJson()).toList(),
  };
}

class TopComment {
  final String? user;
  final String? text;
  final String? timestamp;

  const TopComment({this.user, this.text, this.timestamp});

  factory TopComment.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return TopComment(
      user: json['user']?.toString(),
      text: json['text']?.toString(),
      timestamp: json['timestamp']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (user != null) 'user': user,
    if (text != null) 'text': text,
    if (timestamp != null) 'timestamp': timestamp,
  };
}

class DiaryShareInfo {
  final bool isShared;
  final String shareType;
  final String? shareLink;
  final int shareCount;
  final DateTime? lastSharedAt;
  final ShareAnalytics? shareAnalytics;
  final bool isVisibleToPublic;

  const DiaryShareInfo({
    this.isShared = false,
    this.shareType = 'private',
    this.shareLink,
    this.shareCount = 0,
    this.lastSharedAt,
    this.shareAnalytics,
    this.isVisibleToPublic = true,
  });

  factory DiaryShareInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiaryShareInfo(
      isShared:
          json['is_shared'] == true ||
          json['is_shared'] == 1 ||
          json['is_shared']?.toString().toLowerCase() == 'true',
      shareType: json['share_type']?.toString() ?? 'private',
      shareLink: json['share_link']?.toString(),
      shareCount: _parseInt(json['share_count']),
      lastSharedAt: json['last_shared_at'] != null
          ? DateTime.tryParse(json['last_shared_at'].toString())
          : null,
      shareAnalytics: json['share_analytics'] != null
          ? ShareAnalytics.fromJson(_parseJsonb(json['share_analytics']))
          : null,
      isVisibleToPublic:
          json['is_visible_to_public'] == true ||
          json['is_visible_to_public'] == 1 ||
          json['is_visible_to_public']?.toString().toLowerCase() == 'true' ||
          json['is_visible_to_public'] == null,
    );
  }

  Map<String, dynamic> toJson() => {
    'is_shared': isShared,
    'share_type': shareType,
    if (shareLink != null) 'share_link': shareLink,
    'share_count': shareCount,
    if (lastSharedAt != null) 'last_shared_at': lastSharedAt?.toIso8601String(),
    if (shareAnalytics != null) 'share_analytics': shareAnalytics!.toJson(),
    'is_visible_to_public': isVisibleToPublic,
  };

  DiaryShareInfo copyWith({
    bool? isShared,
    String? shareType,
    String? shareLink,
    int? shareCount,
    DateTime? lastSharedAt,
    ShareAnalytics? shareAnalytics,
    bool? isVisibleToPublic,
  }) => DiaryShareInfo(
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
          ? DateTime.tryParse(json['shared_at'].toString())?.toLocal() ??
                DateTime.now()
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

  factory ShareAnalytics.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return ShareAnalytics(
      views: _parseNullableInt(json['views']),
      uniqueViewers: _parseNullableInt(json['unique_viewers']),
      clickThroughRate: json['click_through_rate']?.toString() ?? '0%',
      sharedByOthers: _parseNullableInt(json['shared_by_others']),
      sharesPerRecipient: _parseDouble(json['shares_per_recipient'], 0.0),
      sharedWithUsers: json['shared_with_users'] != null
          ? _parseJsonbList(
              json['shared_with_users'],
              (e) => SharedWithUser.fromJson(e),
            )
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    if (views != null) 'views': views,
    if (uniqueViewers != null) 'unique_viewers': uniqueViewers,
    if (clickThroughRate != null) 'click_through_rate': clickThroughRate,
    if (sharedByOthers != null) 'shared_by_others': sharedByOthers,
    if (sharesPerRecipient != null) 'shares_per_recipient': sharesPerRecipient,
    if (sharedWithUsers != null)
      'shared_with_users': sharedWithUsers!.map((e) => e.toJson()).toList(),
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

// === SECTION ===
// DIARY INSIGHTS (NOW IN METADATA)
// === SECTION ===

class DiaryInsights {
  final String? summary;
  final SentimentAnalysis? sentiment;
  final List<String>? strengths;
  final List<String>? areasForImprovement;
  final InsightPatterns? patterns;
  final List<GoalAlignment>? goalAlignment;
  final List<String>? achievementsMentioned;
  final List<String>? recommendations;
  final StreakContext? streakContext;

  const DiaryInsights({
    this.summary,
    this.sentiment,
    this.strengths,
    this.areasForImprovement,
    this.patterns,
    this.goalAlignment,
    this.achievementsMentioned,
    this.recommendations,
    this.streakContext,
  });

  factory DiaryInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DiaryInsights(
      summary: json['summary']?.toString(),
      sentiment: json['sentiment'] != null
          ? SentimentAnalysis.fromJson(_parseJsonb(json['sentiment']))
          : null,
      strengths: (json['strengths'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      areasForImprovement: (json['areas_for_improvement'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      patterns: json['patterns'] != null
          ? InsightPatterns.fromJson(_parseJsonb(json['patterns']))
          : null,
      goalAlignment: (json['goal_alignment'] as List<dynamic>?)
          ?.map((e) => GoalAlignment.fromJson(_parseJsonb(e)))
          .toList(),
      achievementsMentioned: (json['achievements_mentioned'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      recommendations: (json['recommendations'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      streakContext: json['streak_context'] != null
          ? StreakContext.fromJson(_parseJsonb(json['streak_context']))
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    if (summary != null) 'summary': summary,
    if (sentiment != null) 'sentiment': sentiment!.toJson(),
    if (strengths != null) 'strengths': strengths,
    if (areasForImprovement != null)
      'areas_for_improvement': areasForImprovement,
    if (patterns != null) 'patterns': patterns!.toJson(),
    if (goalAlignment != null)
      'goal_alignment': goalAlignment!.map((e) => e.toJson()).toList(),
    if (achievementsMentioned != null)
      'achievements_mentioned': achievementsMentioned,
    if (recommendations != null) 'recommendations': recommendations,
    if (streakContext != null) 'streak_context': streakContext!.toJson(),
  };

  DiaryInsights copyWith({
    String? summary,
    SentimentAnalysis? sentiment,
    List<String>? strengths,
    List<String>? areasForImprovement,
    InsightPatterns? patterns,
    List<GoalAlignment>? goalAlignment,
    List<String>? achievementsMentioned,
    List<String>? recommendations,
    StreakContext? streakContext,
  }) {
    return DiaryInsights(
      summary: summary ?? this.summary,
      sentiment: sentiment ?? this.sentiment,
      strengths: strengths ?? this.strengths,
      areasForImprovement: areasForImprovement ?? this.areasForImprovement,
      patterns: patterns ?? this.patterns,
      goalAlignment: goalAlignment ?? this.goalAlignment,
      achievementsMentioned:
          achievementsMentioned ?? this.achievementsMentioned,
      recommendations: recommendations ?? this.recommendations,
      streakContext: streakContext ?? this.streakContext,
    );
  }
}

class SentimentAnalysis {
  final String? overallTone;
  final double? sentimentScore;
  final List<String>? emotionalKeywords;

  const SentimentAnalysis({
    this.overallTone,
    this.sentimentScore,
    this.emotionalKeywords,
  });

  factory SentimentAnalysis.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return SentimentAnalysis(
      overallTone: json['overall_tone']?.toString(),
      sentimentScore: _parseNullableDouble(json['sentiment_score']),
      emotionalKeywords: (json['emotional_keywords'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (overallTone != null) 'overall_tone': overallTone,
    if (sentimentScore != null) 'sentiment_score': sentimentScore,
    if (emotionalKeywords != null) 'emotional_keywords': emotionalKeywords,
  };
}

class InsightPatterns {
  final String? recurringTheme;
  final String? writingStyle;
  final String? comparedToRecentEntries;
  final String? commonMoodThisWeek;

  const InsightPatterns({
    this.recurringTheme,
    this.writingStyle,
    this.comparedToRecentEntries,
    this.commonMoodThisWeek,
  });

  factory InsightPatterns.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return InsightPatterns(
      recurringTheme: json['recurring_theme']?.toString(),
      writingStyle: json['writing_style']?.toString(),
      comparedToRecentEntries: json['compared_to_recent_entries']?.toString(),
      commonMoodThisWeek: json['common_mood_this_week']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (recurringTheme != null) 'recurring_theme': recurringTheme,
    if (writingStyle != null) 'writing_style': writingStyle,
    if (comparedToRecentEntries != null)
      'compared_to_recent_entries': comparedToRecentEntries,
    if (commonMoodThisWeek != null) 'common_mood_this_week': commonMoodThisWeek,
  };
}

class GoalAlignment {
  final String? goalId;
  final String? goalTitle;
  final String? relevance;
  final String? note;

  const GoalAlignment({this.goalId, this.goalTitle, this.relevance, this.note});

  factory GoalAlignment.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return GoalAlignment(
      goalId: json['goal_id']?.toString(),
      goalTitle: json['goal_title']?.toString(),
      relevance: json['relevance']?.toString(),
      note: json['note']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (goalId != null) 'goal_id': goalId,
    if (goalTitle != null) 'goal_title': goalTitle,
    if (relevance != null) 'relevance': relevance,
    if (note != null) 'note': note,
  };
}

class StreakContext {
  final int? currentStreakDays;
  final String? note;

  const StreakContext({this.currentStreakDays, this.note});

  factory StreakContext.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return StreakContext(
      currentStreakDays: _parseNullableInt(json['current_streak_days']),
      note: json['note']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (currentStreakDays != null) 'current_streak_days': currentStreakDays,
    if (note != null) 'note': note,
  };
}

int _parseInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toInt();
  final s = v.toString().trim();
  return int.tryParse(s) ?? double.tryParse(s)?.toInt() ?? fallback;
}

int? _parseNullableInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  final s = v.toString().trim();
  return int.tryParse(s) ?? double.tryParse(s)?.toInt();
}

double _parseDouble(dynamic v, [double fallback = 0.0]) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fallback;
}

double? _parseNullableDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim());
}

// === SECTION ===
// PRIVATE PARSING HELPERS
// === SECTION ===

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

List<T> _parseJsonbList<T>(dynamic v, T Function(dynamic) fromJson) {
  final json = _parseJsonbRaw(v);
  if (json is List) {
    return json.map((e) => fromJson(e)).toList();
  }
  if (json is Map && json.containsKey('items')) {
    final items = json['items'] as List;
    return items.map((e) => fromJson(e)).toList();
  }
  return [];
}
