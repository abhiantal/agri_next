// FILE: lib/features/day_task/models/day_task_model.dart
// Complete working model with all JSON fields

import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:collection';
import 'package:intl/intl.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../shared_widgets/helper_widgets/section_view_data.dart';

// ============================================================
// MAIN MODEL
// ============================================================

class DayTaskModel {
  final String id;
  final String userId;
  final String categoryId;
  final String categoryType;
  final String subTypes;
  final AboutTask aboutTask;
  final Indicators indicators;
  final Timeline timeline;
  final Feedback feedback;
  final Metadata metadata;
  final DayTaskSocialInfo socialInfo;
  final DayTaskShareInfo shareInfo;
  final DateTime createdAt;
  final DateTime updatedAt;

  DayTaskModel({
    required this.id,
    required this.userId,
    required this.categoryId,
    required this.categoryType,
    required this.subTypes,
    required this.aboutTask,
    required this.indicators,
    required this.timeline,
    required this.feedback,
    required this.metadata,
    required this.socialInfo,
    required this.shareInfo,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DayTaskModel.fromJson(Map<String, dynamic> json) => DayTaskModel(
    id: json['task_id']?.toString() ?? json['id']?.toString() ?? '',
    userId: json['user_id']?.toString() ?? '',
    categoryId: json['category_id']?.toString() ?? '',
    categoryType: json['category_type']?.toString() ?? '',
    subTypes: json['sub_types']?.toString() ?? '',
    aboutTask: AboutTask.fromJson(_parseJsonb(json['about_task'])),
    indicators: Indicators.fromJson(_parseJsonb(json['indicators'])),
    timeline: Timeline.fromJson(_parseJsonb(json['timeline'])),
    feedback: Feedback.fromJson(_parseJsonb(json['feedback'])),
    metadata: Metadata.fromJson(_parseJsonb(json['metadata'])),
    socialInfo: DayTaskSocialInfo.fromJson(_parseJsonb(json['social_info'])),
    shareInfo: DayTaskShareInfo.fromJson(_parseJsonb(json['share_info'])),
    createdAt: _safeParseDateTime(json['created_at']),
    updatedAt: _safeParseDateTime(json['updated_at']),
  );

  Map<String, dynamic> toJson() => {
    'task_id': id,
    'id': id,
    'user_id': userId,
    'category_id':
        (categoryId.isNotEmpty &&
            categoryId != 'default' &&
            _isDayTaskValidUuid(categoryId))
        ? categoryId
        : null,
    'category_type': categoryType,
    'sub_types': subTypes,
    'about_task': aboutTask.toJson(),
    'indicators': indicators.toJson(),
    'timeline': timeline.toJson(),
    'feedback': feedback.toJson(),
    'metadata': metadata.toJson(),
    'social_info': socialInfo.toJson(),
    'share_info': shareInfo.toJson(),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Map<String, dynamic> toShareSnapshot() => {
    'title': aboutTask.taskName,
    'category': categoryType,
    'category_id':
        (categoryId.isNotEmpty &&
            categoryId != 'default' &&
            _isDayTaskValidUuid(categoryId))
        ? categoryId
        : null,
    'date': timeline.taskDate.isNotEmpty
        ? timeline.taskDate
        : timeline.startingTime.toIso8601String(),
    'priority': indicators.priority,
    'status': indicators.status,
    'day_task_url': aboutTask.mediaUrl ?? '',
  };

  DayTaskModel copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? categoryType,
    String? subTypes,
    AboutTask? aboutTask,
    Indicators? indicators,
    Timeline? timeline,
    Feedback? feedback,
    Metadata? metadata,
    DayTaskSocialInfo? socialInfo,
    DayTaskShareInfo? shareInfo,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => DayTaskModel(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    categoryId: categoryId ?? this.categoryId,
    categoryType: categoryType ?? this.categoryType,
    subTypes: subTypes ?? this.subTypes,
    aboutTask: aboutTask ?? this.aboutTask,
    indicators: indicators ?? this.indicators,
    timeline: timeline ?? this.timeline,
    feedback: feedback ?? this.feedback,
    metadata: metadata ?? this.metadata,
    socialInfo: socialInfo ?? this.socialInfo,
    shareInfo: shareInfo ?? this.shareInfo,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? DateTime.now(),
  );

  // ============================================================
  // HELPER GETTERS
  // ============================================================

  String get title => aboutTask.taskName;
  String? get description => aboutTask.taskDescription;
  TaskLocationModel? get location => aboutTask.location;

  bool get isActive {
    final now = DateTime.now();
    return now.isAfter(timeline.startingTime) &&
        now.isBefore(timeline.endingTime);
  }

  bool get isOverdue => timeline.overdue;
  int get feedbackCount => feedback.feedbackCount;
  bool get hasTextFeedback => feedback.hasText;
  int get totalMediaCount => feedback.mediaCount;

  bool get isOnTime {
    if (timeline.completionTime == null) return false;
    return timeline.completionTime!.isBefore(timeline.endingTime);
  }

  int get timelineHours =>
      timeline.endingTime.difference(timeline.startingTime).inHours;

  String get statusColor => indicators.statusColor.toString();
  String get priorityColor => indicators.priorityColor.toString();

  DateTime get scheduledDate {
    final rawDate = timeline.taskDate.trim();
    if (rawDate.isNotEmpty) {
      try {
        if (rawDate.length == 10 && rawDate[2] == '-' && rawDate[5] == '-') {
          return DateFormat('dd-MM-yyyy').parse(rawDate);
        } else if (rawDate.length == 10 &&
            rawDate[2] == '/' &&
            rawDate[5] == '/') {
          return DateFormat('dd/MM/yyyy').parse(rawDate);
        }
        final parsed = DateTime.tryParse(rawDate);
        if (parsed != null) return parsed;
      } catch (_) {}
    }
    return timeline.startingTime.toLocal();
  }

  bool isScheduledOn(DateTime targetDate) {
    final d = scheduledDate;
    return d.year == targetDate.year &&
        d.month == targetDate.month &&
        d.day == targetDate.day;
  }

  // ============================================================
  // STATUS CALCULATION (Native, Independent)
  // ============================================================

  String calculateStatus({DateTime? now}) {
    const statusOverrides = [
      'cancelled',
      'skipped',
      'postponed',
      'failed',
      'missed',
      'hold',
    ];
    final currentStatus = indicators.status;
    if (currentStatus.isNotEmpty) {
      final normalized = currentStatus.toLowerCase();
      if (statusOverrides.contains(normalized)) return currentStatus;
    }
    if (metadata.isComplete || currentStatus == 'completed') return 'completed';

    final currentTime = now ?? DateTime.now();
    final taskDate = scheduledDate;
    final taskDayEnd = DateTime(
      taskDate.year,
      taskDate.month,
      taskDate.day,
      23,
      59,
      59,
      999,
    );

    // 1. Past Midnight Lock (Day ended after 23:59:59)
    if (currentTime.isAfter(taskDayEnd)) {
      if (feedbackCount > 0) return 'completed';
      final p = indicators.priority.toLowerCase();
      return (p == 'high' || p == 'urgent') ? 'failed' : 'missed';
    }

    // 2. Before Starting Time
    if (currentTime.isBefore(timeline.startingTime)) {
      final hoursUntilStart = timeline.startingTime
          .difference(currentTime)
          .inHours;
      return hoursUntilStart <= 1 ? 'upcoming' : 'pending';
    }

    // 3. Between Starting Time and Ending Time
    if (currentTime.isBefore(timeline.endingTime)) {
      return 'inProgress';
    }

    // 4. Past Ending Time (between endingTime and Midnight):
    if (feedbackCount > 0) return 'completed';
    return 'overdue';
  }

  // ============================================================
  // DURATION POINTS TABLE
  // ============================================================

  static int calculateDurationPoints(double durationHours) {
    if (durationHours < 1) return 5;
    if (durationHours < 2) return 10;
    if (durationHours < 3) return 15;
    if (durationHours < 4) return 20;
    if (durationHours < 5) return 30;
    if (durationHours < 6) return 40;
    if (durationHours < 7) return 50;
    if (durationHours < 8) return 70;
    if (durationHours < 9) return 80;
    return 100;
  }

  // ============================================================
  // RATING & PROGRESS OPTIMIZED CALCULATOR
  // ============================================================

  static Map<String, dynamic> calculateRatingAndProgress(int finalScore) {
    if (finalScore <= 0) {
      return {'rating': 0.0, 'progress': 0};
    } else if (finalScore <= 20) {
      return {'rating': 1.0, 'progress': 10};
    } else if (finalScore <= 50) {
      return {'rating': 2.0, 'progress': 30};
    } else if (finalScore <= 100) {
      return {'rating': 3.0, 'progress': 55};
    } else if (finalScore <= 150) {
      return {'rating': 4.0, 'progress': 75};
    } else if (finalScore <= 200) {
      return {'rating': 4.5, 'progress': 88};
    } else {
      return {'rating': 5.0, 'progress': 100};
    }
  }

  // ============================================================
  // EVALUATE TASK (Native, Independent)
  // ============================================================

  Map<String, dynamic> evaluateTask({DateTime? now}) {
    final currentTime = now ?? DateTime.now();
    final taskDate = scheduledDate;
    final taskDayEnd = DateTime(
      taskDate.year,
      taskDate.month,
      taskDate.day,
      23,
      59,
      59,
      999,
    );
    final count = feedbackCount;

    // Past midnight with zero feedback -> automatic miss/fail (Zero-bonus rule)
    if (count == 0 && currentTime.isAfter(taskDayEnd)) {
      final p = indicators.priority.toLowerCase();
      final failedStatus = (p == 'high' || p == 'urgent') ? 'failed' : 'missed';
      final cleanBreakdown = {
        'feedback_points': 0,
        'media_points': 0,
        'text_points': 0,
        'priority_points': 0,
        'on_time_bonus': 0,
        'duration_points': 0,
        'slot_penalty': 0,
        'overdue_penalty': 0,
        'ai_penalty': 0,
      };
      return {
        'status': failedStatus,
        'points_earned': 0,
        'penalty': 100,
        'net_points': -100,
        'final_score': -100,
        'rating': 0.0,
        'progress': 0,
        'feedbackVerification': <Map<String, dynamic>>[],
        'slotBreakdown': <Map<String, dynamic>>[],
        'breakdown': BreakdownMap(cleanBreakdown),
      };
    }

    final status = calculateStatus(now: currentTime);
    final isCompleted = metadata.isComplete || status == 'completed';

    int feedbackPoints = 0;
    int mediaPoints = 0;
    int textPoints = 0;
    int priorityPoints = 0;
    int onTimeBonus = 0;
    int durationPoints = 0;

    List<Map<String, dynamic>> feedbackVerification = [];

    if (isCompleted || count > 0) {
      for (final item in feedback.comments.items) {
        final isPass = item.isPass != false;
        final timestamp = item.timestamp;
        final reason = item.verificationReason;

        if (!isPass) {
          feedbackVerification.add({
            'result': 'FAIL',
            'reason': reason ?? 'Failed AI verification',
            'timestamp': timestamp,
          });
          continue;
        }

        feedbackVerification.add({
          'result': 'PASS',
          'reason': reason ?? 'Passed AI verification',
          'timestamp': timestamp,
        });

        feedbackPoints += 5;
        if (item.mediaUrls.isNotEmpty) {
          mediaPoints += 10;
        }

        final text = item.text.trim();
        if (text.isNotEmpty) {
          final wordCount = text
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length;
          textPoints += (wordCount > 50 ? 50 : wordCount) * 2;
        }
      }

      switch (indicators.priority.toLowerCase()) {
        case 'high':
          priorityPoints = 15;
          break;
        case 'medium':
          priorityPoints = 10;
          break;
        case 'low':
          priorityPoints = 5;
          break;
      }

      DateTime? firstFeedbackTime;
      if (feedback.comments.items.isNotEmpty) {
        firstFeedbackTime = DateTime.tryParse(
          feedback.comments.items.first.timestamp,
        );
      }
      final effectiveCompletion =
          timeline.completionTime ?? firstFeedbackTime ?? currentTime;

      if (effectiveCompletion.isBefore(timeline.endingTime) ||
          effectiveCompletion.isAtSameMomentAs(timeline.endingTime)) {
        onTimeBonus = 20;
      }

      final durationHours =
          timeline.endingTime.difference(timeline.startingTime).inMinutes /
          60.0;
      durationPoints = calculateDurationPoints(durationHours);
    }

    int rawPointsEarned =
        feedbackPoints +
        mediaPoints +
        textPoints +
        priorityPoints +
        onTimeBonus +
        durationPoints;

    int overduePenalty = 0;
    DateTime? firstFbTime;
    if (feedback.comments.items.isNotEmpty) {
      firstFbTime = DateTime.tryParse(feedback.comments.items.first.timestamp);
    }
    final effectiveCompletion = timeline.completionTime ?? firstFbTime;

    if (isCompleted && effectiveCompletion != null) {
      if (effectiveCompletion.isAfter(timeline.endingTime)) {
        DateTime evalEnd = effectiveCompletion.isAfter(taskDayEnd)
            ? taskDayEnd
            : effectiveCompletion;
        overduePenalty = evalEnd.difference(timeline.endingTime).inHours * 5;
      }
    } else if (!isCompleted && currentTime.isAfter(timeline.endingTime)) {
      DateTime evalEnd = currentTime.isAfter(taskDayEnd)
          ? taskDayEnd
          : currentTime;
      overduePenalty = evalEnd.difference(timeline.endingTime).inHours * 5;
    }

    int totalPenalty = overduePenalty;

    if (status == 'missed' || status == 'failed') {
      totalPenalty = 100;
      rawPointsEarned = 0;
    }

    final aiPenaltyApplied = metadata.penalty?.aiPenaltyApplied ?? false;
    final int aiPenalty = aiPenaltyApplied ? 50 : 0;
    final int finalPointsEarned = aiPenaltyApplied ? 0 : rawPointsEarned;
    final int combinedPenalty = totalPenalty + aiPenalty;
    final int finalScore = (finalPointsEarned - combinedPenalty).clamp(
      -100,
      500,
    );

    final rp = calculateRatingAndProgress(finalScore);

    final cleanBreakdown = {
      'feedback_points': feedbackPoints,
      'media_points': mediaPoints,
      'text_points': textPoints,
      'priority_points': priorityPoints,
      'on_time_bonus': onTimeBonus,
      'duration_points': durationPoints,
      'slot_penalty': 0,
      'overdue_penalty': overduePenalty,
      'ai_penalty': aiPenalty,
    };

    return {
      'status': status,
      'points_earned': finalPointsEarned,
      'penalty': combinedPenalty,
      'net_points': finalScore,
      'final_score': finalScore,
      'rating': (rp['rating'] as num).toDouble(),
      'progress': (rp['progress'] as num).toInt(),
      'feedbackVerification': feedbackVerification,
      'slotBreakdown': <Map<String, dynamic>>[],
      'breakdown': BreakdownMap(cleanBreakdown),
    };
  }

  // ============================================================
  // RECALCULATE
  // ============================================================

  DayTaskModel recalculate({DateTime? now}) {
    final evaluation = evaluateTask(now: now);

    final int evalCombinedPenalty =
        (evaluation['penalty'] as num?)?.toInt() ?? 0;
    final int rawPointsEarned =
        (evaluation['points_earned'] as num?)?.toInt() ?? 0;

    final bool aiPenaltyApplied = metadata.penalty?.aiPenaltyApplied ?? false;
    final int aiPenalty = aiPenaltyApplied ? 50 : 0;
    // evaluateTask() already folds aiPenalty into 'penalty'; isolate timeline/missed penalty cleanly
    final int timelinePenalty = (evalCombinedPenalty - aiPenalty).clamp(0, 500);

    // Per Day Tasks specification: AI Verification Failure resets earned points
    final int pointsEarned = aiPenaltyApplied ? 0 : rawPointsEarned;
    final int combinedPenalty = timelinePenalty + aiPenalty;
    final int finalScore = (pointsEarned - combinedPenalty).clamp(-100, 500);

    // Recalculate rating and progress using the true net points
    final ratingAndProgress = calculateRatingAndProgress(finalScore);
    final double rating = (ratingAndProgress['rating'] as num).toDouble();
    final int progress = (ratingAndProgress['progress'] as num).toInt();

    String penaltyReason =
        'Evaluation calculated based on feedback and timeline';
    if (aiPenaltyApplied) {
      final String originalAiReason =
          metadata.penalty?.reason ?? 'AI Verification Failed';
      String baseAiReason = originalAiReason.split(' | ')[0];

      if (timelinePenalty > 0) {
        penaltyReason =
            '$baseAiReason | Timeline penalty: $timelinePenalty pts';
      } else {
        penaltyReason = baseAiReason;
      }
    } else if (timelinePenalty > 0) {
      penaltyReason = 'Timeline penalty: $timelinePenalty pts';
    }

    final breakdown = BreakdownInfo.fromJson(evaluation['breakdown']);

    final String calculatedStatus = calculateStatus(now: now);
    final bool isCompleted =
        metadata.isComplete ||
        evaluation['status'] == 'completed' ||
        calculatedStatus == 'completed';

    final newMetadata = metadata.copyWith(
      progress: progress,
      pointsEarned: pointsEarned,
      penaltyPoints: combinedPenalty,
      netPoints: finalScore,
      rating: rating,
      penalty: PenaltyInfo(
        penaltyPoints: combinedPenalty,
        reason: penaltyReason,
        aiPenaltyApplied: aiPenaltyApplied,
      ),
      isComplete: isCompleted,
      breakdown: breakdown,
    );

    final newStatus = isCompleted ? 'completed' : calculatedStatus;

    var updated = copyWith(
      indicators: indicators.copyWith(status: newStatus),
      metadata: newMetadata,
      updatedAt: DateTime.now(),
    );
    final reward = updated.calculateRewardPackage();

    updated = updated.copyWith(
      metadata: updated.metadata.copyWith(
        rewardPackage: reward.earned ? reward : null,
        clearRewardPackage: !reward.earned,
      ),
    );

    return updated;
  }

  // ============================================================
  // REWARD MANAGER
  // ============================================================

  RewardPackage calculateRewardPackage() => RewardManager.forDayTask(
    feedbackCount: feedbackCount,
    hasText: hasTextFeedback,
    isComplete: metadata.isComplete,
    isOverdue: timeline.overdue,
    timelineHours: timelineHours,
    netPoints: metadata.netPoints,
    rating: metadata.rating,
    progress: metadata.progress,
    aiPenaltyApplied: metadata.penalty?.aiPenaltyApplied,
  );

  bool get hasEarnedReward => calculateRewardPackage().earned;
  RewardTier get rewardTier => calculateRewardPackage().tier;

  // ============================================================
  // COLOR HELPERS
  // ============================================================

  List<Color> getCardGradient({required bool isDarkMode}) =>
      CardColorHelper.getTaskCardGradient(
        priority: indicators.priority,
        status: calculateStatus(),
        progress: metadata.progress,
        isDarkMode: isDarkMode,
      );

  BoxDecoration getCardDecoration({
    required bool isDarkMode,
    double borderRadius = 16.0,
  }) => CardColorHelper.getCardDecoration(
    priority: indicators.priority,
    status: calculateStatus(),
    progress: metadata.progress,
    isDarkMode: isDarkMode,
    borderRadius: borderRadius,
  );

  Color get progressColor =>
      CardColorHelper.getProgressColor(metadata.progress);

  bool get shouldShowReward {
    if (!metadata.isComplete) return false;
    if (metadata.pointsEarned < 10) return false;
    return metadata.rewardPackage?.earned ?? false;
  }
}

// ============================================================
// ABOUT TASK
// ============================================================

class AboutTask {
  final String taskName;
  final String? taskDescription;
  final String? mediaUrl;
  final TaskLocationModel? location;

  AboutTask({
    required this.taskName,
    this.taskDescription,
    this.mediaUrl,
    this.location,
  });

  factory AboutTask.fromJson(dynamic json) {
    final map = _parseJsonb(json);
    return AboutTask(
      taskName: (map['task_name'] ?? map['taskName'] ?? map['title'] ?? '')
          .toString()
          .trim(),
      taskDescription:
          (map['task_description'] ??
                  map['taskDescription'] ??
                  map['description'])
              ?.toString(),
      mediaUrl: (map['media_url'] ?? map['mediaUrl'])?.toString(),
      location: map['location'] != null
          ? TaskLocationModel.fromJson(map['location'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'task_name': taskName,
    if (taskDescription != null) 'task_description': taskDescription,
    if (mediaUrl != null) 'media_url': mediaUrl,
    if (location != null && location!.isNotEmpty)
      'location': location!.toJson(),
  };

  AboutTask copyWith({
    String? taskName,
    String? taskDescription,
    String? mediaUrl,
    TaskLocationModel? location,
  }) => AboutTask(
    taskName: taskName ?? this.taskName,
    taskDescription: taskDescription ?? this.taskDescription,
    mediaUrl: mediaUrl ?? this.mediaUrl,
    location: location ?? this.location,
  );
}

// ============================================================
// INDICATORS
// ============================================================

class Indicators {
  final String status;
  final String priority;
  final String difficulty;
  final String visibility;

  Indicators({
    required this.status,
    required this.priority,
    this.difficulty = 'medium',
    this.visibility = 'private',
  });

  factory Indicators.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return Indicators(
      status: json['status']?.toString() ?? 'pending',
      priority: json['priority']?.toString() ?? 'normal',
      difficulty: json['difficulty']?.toString() ?? 'medium',
      visibility: json['visibility']?.toString() ?? 'private',
    );
  }

  Map<String, dynamic> toJson() => {
    'status': status,
    'priority': priority,
    'difficulty': difficulty,
    'visibility': visibility,
  };

  Indicators copyWith({
    String? status,
    String? priority,
    String? difficulty,
    String? visibility,
  }) => Indicators(
    status: status ?? this.status,
    priority: priority ?? this.priority,
    difficulty: difficulty ?? this.difficulty,
    visibility: visibility ?? this.visibility,
  );

  Color get statusColor => CardColorHelper.getStatusColor(status);
  Color get priorityColor => CardColorHelper.getPriorityColor(priority);
}

// ============================================================
// TIMELINE
// ============================================================

class Timeline {
  final String taskDate;
  final DateTime startingTime;
  final DateTime endingTime;
  final DateTime? completionTime;
  final bool overdue;
  final String? timezone;

  Timeline({
    required this.taskDate,
    required this.startingTime,
    required this.endingTime,
    this.completionTime,
    required this.overdue,
    this.timezone,
  });

  factory Timeline.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    final startingTime = _safeParseDateTime(
      json['starting_time'] ?? json['startingTime'],
      toLocal: true,
    );
    final endingTime = _safeParseDateTime(
      json['ending_time'] ?? json['endingTime'],
      fallback: startingTime.add(const Duration(hours: 1)),
      toLocal: true,
    );

    String rawDate =
        (json['task_date'] ?? json['date'] ?? json['taskDate'])?.toString() ??
        '';
    if (rawDate.isEmpty) {
      rawDate = DateFormat('yyyy-MM-dd').format(startingTime);
    }

    return Timeline(
      taskDate: rawDate,
      startingTime: startingTime,
      endingTime: endingTime,
      completionTime: _safeParseNullableDateTime(
        json['completion_time'] ?? json['completionTime'],
        toLocal: true,
      ),
      overdue: json['overdue'] == true || json['overdue'] == 1,
      timezone: json['timezone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'task_date': taskDate,
    'starting_time': startingTime.toUtc().toIso8601String(),
    'ending_time': endingTime.toUtc().toIso8601String(),
    if (completionTime != null)
      'completion_time': completionTime!.toUtc().toIso8601String(),
    'overdue': overdue,
    if (timezone != null) 'timezone': timezone,
  };

  Timeline copyWith({
    String? taskDate,
    DateTime? startingTime,
    DateTime? endingTime,
    DateTime? completionTime,
    bool clearCompletionTime = false,
    bool? overdue,
    String? timezone,
  }) => Timeline(
    taskDate: taskDate ?? this.taskDate,
    startingTime: startingTime ?? this.startingTime,
    endingTime: endingTime ?? this.endingTime,
    completionTime: clearCompletionTime
        ? null
        : (completionTime ?? this.completionTime),
    overdue: overdue ?? this.overdue,
    timezone: timezone ?? this.timezone,
  );

  Duration get duration => endingTime.difference(startingTime);
  Duration get remainingTime {
    final now = DateTime.now();
    if (now.isAfter(endingTime)) return Duration.zero;
    return endingTime.difference(now);
  }

  Duration get elapsedTime {
    final now = DateTime.now();
    if (now.isBefore(startingTime)) return Duration.zero;
    if (now.isAfter(endingTime)) return duration;
    return now.difference(startingTime);
  }

  double get timeProgress {
    if (duration.inMinutes == 0) return 0;
    return (elapsedTime.inMinutes / duration.inMinutes * 100).clamp(0, 100);
  }

  bool get isActive {
    final now = DateTime.now();
    return now.isAfter(startingTime) && now.isBefore(endingTime);
  }

  bool get isCompleted => completionTime != null;
  bool get wasCompletedOnTime =>
      completionTime != null && completionTime!.isBefore(endingTime);
}

// ============================================================
// FEEDBACK
// ============================================================

class Feedback {
  final FeedbackComments comments;

  Feedback({FeedbackComments? comments})
    : comments = comments ?? FeedbackComments(items: const []);

  factory Feedback.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    if (json.isEmpty) return Feedback();

    if (json['comments'] != null) {
      return Feedback(comments: FeedbackComments.fromJson(json['comments']));
    }

    final legacyText = json['feedback_text'] as String? ?? '';
    final mediaUrlsRaw = json['media_urls'] as List<dynamic>? ?? [];
    final mediaUrl = mediaUrlsRaw.isNotEmpty && mediaUrlsRaw.first is Map
        ? (mediaUrlsRaw.first['url'] as String? ?? '')
        : (mediaUrlsRaw.isNotEmpty ? mediaUrlsRaw.first.toString() : '');

    if (legacyText.isNotEmpty || mediaUrl.isNotEmpty) {
      return Feedback(
        comments: FeedbackComments(
          items: [
            FeedbackItem(
              feedbackNumber: '1',
              text: legacyText,
              mediaUrls: [if (mediaUrl.isNotEmpty) mediaUrl],
              timestamp: DateTime.now().toIso8601String(),
            ),
          ],
        ),
      );
    }

    return Feedback();
  }

  Map<String, dynamic> toJson() => {'comments': comments.toJson()};

  Feedback copyWith({FeedbackComments? comments}) =>
      Feedback(comments: comments ?? this.comments);

  int get feedbackCount => comments.items.length;
  bool get hasText => comments.items.any((e) => e.text.isNotEmpty);
  int get mediaCount =>
      comments.items.fold(0, (sum, item) => sum + item.mediaUrls.length);

  String get feedbackText => comments.items.map((e) => e.text).join('\n\n');

  /// Returns all FeedbackItems that have a media URL attached.
  List<FeedbackItem> get mediaItems =>
      comments.items.where((e) => e.mediaUrls.isNotEmpty).toList();
}

class FeedbackComments {
  final List<FeedbackItem> items;

  FeedbackComments({required this.items});

  factory FeedbackComments.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return FeedbackComments(
      items: _parseJsonbList(json['items'], (e) => FeedbackItem.fromJson(e)),
    );
  }

  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };

  FeedbackComments copyWith({List<FeedbackItem>? items}) =>
      FeedbackComments(items: items ?? this.items);
}

class FeedbackItem {
  final String feedbackNumber;
  final String text;
  final List<String> mediaUrls;
  final String timestamp;
  final bool? isPass;
  final String? verificationReason;
  final String? submissionQuality;

  FeedbackItem({
    required this.feedbackNumber,
    required this.text,
    this.mediaUrls = const [],
    required this.timestamp,
    this.isPass,
    this.verificationReason,
    this.submissionQuality,
  });

  factory FeedbackItem.fromJson(dynamic v) {
    final json = _parseJsonb(v);

    final rawMediaUrls = json['media_urls'] ?? json['mediaUrls'];
    final rawSingleMedia = json['media_url'] ?? json['mediaUrl'];
    List<String> parsedMediaUrls = [];
    if (rawMediaUrls is List) {
      parsedMediaUrls = rawMediaUrls.map((e) => e.toString()).toList();
    } else if (rawSingleMedia != null && rawSingleMedia.toString().isNotEmpty) {
      parsedMediaUrls = [rawSingleMedia.toString()];
    }

    return FeedbackItem(
      feedbackNumber:
          (json['feedback_number'] ?? json['feedbackNumber'])?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      mediaUrls: parsedMediaUrls,
      timestamp: json['timestamp']?.toString() ?? '',
      isPass: (json['is_pass'] ?? json['isPass']) as bool?,
      verificationReason:
          (json['verification_reason'] ?? json['verificationReason'])
              ?.toString(),
      submissionQuality:
          (json['submission_quality'] ?? json['submissionQuality'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'feedback_number': feedbackNumber,
    'text': text,
    if (mediaUrls.isNotEmpty) 'media_urls': mediaUrls,
    'timestamp': timestamp,
    if (isPass != null) 'is_pass': isPass,
    if (verificationReason != null) 'verification_reason': verificationReason,
    if (submissionQuality != null) 'submission_quality': submissionQuality,
  };

  FeedbackItem copyWith({
    String? feedbackNumber,
    String? text,
    List<String>? mediaUrls,
    String? timestamp,
    bool? isPass,
    String? verificationReason,
    String? submissionQuality,
  }) => FeedbackItem(
    feedbackNumber: feedbackNumber ?? this.feedbackNumber,
    text: text ?? this.text,
    mediaUrls: mediaUrls ?? this.mediaUrls,
    timestamp: timestamp ?? this.timestamp,
    isPass: isPass ?? this.isPass,
    verificationReason: verificationReason ?? this.verificationReason,
    submissionQuality: submissionQuality ?? this.submissionQuality,
  );
}

// ============================================================
// BREAKDOWN INFO
// ============================================================

class BreakdownMap extends MapBase<String, dynamic> {
  final Map<String, dynamic> _data;

  BreakdownMap(this._data);

  @override
  dynamic operator [](Object? key) {
    if (key == null) return null;
    if (_data.containsKey(key)) return _data[key];
    final k = key.toString();
    final snake = _toSnake(k);
    if (_data.containsKey(snake)) return _data[snake];
    final camel = _toCamel(k);
    if (_data.containsKey(camel)) return _data[camel];
    return null;
  }

  @override
  void operator []=(String key, dynamic value) => _data[key] = value;

  @override
  void clear() => _data.clear();

  @override
  Iterable<String> get keys => _data.keys;

  @override
  dynamic remove(Object? key) => _data.remove(key);

  static String _toSnake(String s) {
    return s.replaceAllMapped(
      RegExp(r'[A-Z]'),
      (m) => '_${m[0]!.toLowerCase()}',
    );
  }

  static String _toCamel(String s) {
    return s.replaceAllMapped(RegExp(r'_([a-z])'), (m) => m[1]!.toUpperCase());
  }
}

class BreakdownInfo {
  final int feedbackPoints;
  final int mediaPoints;
  final int textPoints;
  final int priorityPoints;
  final int onTimeBonus;
  final int durationPoints;
  final int slotPenalty;
  final int overduePenalty;

  BreakdownInfo({
    required this.feedbackPoints,
    required this.mediaPoints,
    required this.textPoints,
    required this.priorityPoints,
    required this.onTimeBonus,
    required this.durationPoints,
    required this.slotPenalty,
    required this.overduePenalty,
  });

  factory BreakdownInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return BreakdownInfo(
      feedbackPoints:
          ((json['feedback_points'] ?? json['feedbackPoints']) as num?)
              ?.toInt() ??
          0,
      mediaPoints:
          ((json['media_points'] ?? json['mediaPoints']) as num?)?.toInt() ?? 0,
      textPoints:
          ((json['text_points'] ?? json['textPoints']) as num?)?.toInt() ?? 0,
      priorityPoints:
          ((json['priority_points'] ?? json['priorityPoints']) as num?)
              ?.toInt() ??
          0,
      onTimeBonus:
          ((json['on_time_bonus'] ?? json['onTimeBonus']) as num?)?.toInt() ??
          0,
      durationPoints:
          ((json['duration_points'] ?? json['durationPoints']) as num?)
              ?.toInt() ??
          0,
      slotPenalty:
          ((json['slot_penalty'] ?? json['slotPenalty']) as num?)?.toInt() ?? 0,
      overduePenalty:
          ((json['overdue_penalty'] ?? json['overduePenalty']) as num?)
              ?.toInt() ??
          0,
    );
  }

  Map<String, dynamic> toJson() => {
    'feedback_points': feedbackPoints,
    'media_points': mediaPoints,
    'text_points': textPoints,
    'priority_points': priorityPoints,
    'on_time_bonus': onTimeBonus,
    'duration_points': durationPoints,
    'slot_penalty': slotPenalty,
    'overdue_penalty': overduePenalty,
  };

  dynamic operator [](Object? key) {
    if (key == null) return null;
    final k = key.toString();
    switch (k) {
      case 'feedbackPoints':
      case 'feedback_points':
        return feedbackPoints;
      case 'mediaPoints':
      case 'media_points':
        return mediaPoints;
      case 'textPoints':
      case 'text_points':
        return textPoints;
      case 'priorityPoints':
      case 'priority_points':
        return priorityPoints;
      case 'onTimeBonus':
      case 'on_time_bonus':
        return onTimeBonus;
      case 'durationPoints':
      case 'duration_points':
        return durationPoints;
      case 'slotPenalty':
      case 'slot_penalty':
        return slotPenalty;
      case 'overduePenalty':
      case 'overdue_penalty':
        return overduePenalty;
      case 'aiPenalty':
      case 'ai_penalty':
        return 0;
      default:
        return 0;
    }
  }

  int get total =>
      feedbackPoints +
      mediaPoints +
      textPoints +
      priorityPoints +
      onTimeBonus +
      durationPoints;

  int get penalties => slotPenalty + overduePenalty;

  static BreakdownInfo empty() => BreakdownInfo(
    feedbackPoints: 0,
    mediaPoints: 0,
    textPoints: 0,
    priorityPoints: 0,
    onTimeBonus: 0,
    durationPoints: 0,
    slotPenalty: 0,
    overduePenalty: 0,
  );
}

// ============================================================
// ACHIEVEMENT
// ============================================================

class Achievement {
  final String type;
  final String title;
  final int bonusPoints;
  final String icon;
  final DateTime? earnedAt;
  final String? reason;

  Achievement({
    required this.type,
    required this.title,
    required this.bonusPoints,
    required this.icon,
    this.earnedAt,
    this.reason,
  });

  factory Achievement.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return Achievement(
      type: json['type']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      bonusPoints: json['bonus_points'] ?? 0,
      icon: json['icon']?.toString() ?? '🏆',
      earnedAt: json['earned_at'] != null
          ? DateTime.tryParse(json['earned_at'].toString())
          : null,
      reason: json['reason']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'title': title,
    'bonus_points': bonusPoints,
    'icon': icon,
    if (earnedAt != null)
      'earned_at': earnedAt?.toIso8601String().split('T')[0],
    if (reason != null) 'reason': reason,
  };

  Achievement copyWith({
    String? type,
    String? title,
    int? bonusPoints,
    String? icon,
    DateTime? earnedAt,
    String? reason,
  }) => Achievement(
    type: type ?? this.type,
    title: title ?? this.title,
    bonusPoints: bonusPoints ?? this.bonusPoints,
    icon: icon ?? this.icon,
    earnedAt: earnedAt ?? this.earnedAt,
    reason: reason ?? this.reason,
  );
}

// ============================================================
// INSIGHT PATTERNS
// ============================================================

class InsightPatterns {
  final String? completionTime;
  final String? timeBeforeDeadline;
  final int feedbackEntriesSubmitted;
  final String averageFeedbackQuality;
  final List<String> mediaTypesProvided;
  final String consistencyRating;
  final String engagementLevel;

  InsightPatterns({
    this.completionTime,
    this.timeBeforeDeadline,
    this.feedbackEntriesSubmitted = 0,
    this.averageFeedbackQuality = '',
    this.mediaTypesProvided = const [],
    this.consistencyRating = '',
    this.engagementLevel = '',
  });

  factory InsightPatterns.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return InsightPatterns(
      completionTime: json['completion_time']?.toString(),
      timeBeforeDeadline: json['time_before_deadline']?.toString(),
      feedbackEntriesSubmitted: json['feedback_entries_submitted'] ?? 0,
      averageFeedbackQuality:
          json['average_feedback_quality']?.toString() ?? '',
      mediaTypesProvided:
          (json['media_types_provided'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      consistencyRating: json['consistency_rating']?.toString() ?? '',
      engagementLevel: json['engagement_level']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    if (completionTime != null) 'completion_time': completionTime,
    if (timeBeforeDeadline != null) 'time_before_deadline': timeBeforeDeadline,
    'feedback_entries_submitted': feedbackEntriesSubmitted,
    'average_feedback_quality': averageFeedbackQuality,
    'media_types_provided': mediaTypesProvided,
    'consistency_rating': consistencyRating,
    'engagement_level': engagementLevel,
  };

  InsightPatterns copyWith({
    String? completionTime,
    String? timeBeforeDeadline,
    int? feedbackEntriesSubmitted,
    String? averageFeedbackQuality,
    List<String>? mediaTypesProvided,
    String? consistencyRating,
    String? engagementLevel,
  }) => InsightPatterns(
    completionTime: completionTime ?? this.completionTime,
    timeBeforeDeadline: timeBeforeDeadline ?? this.timeBeforeDeadline,
    feedbackEntriesSubmitted:
        feedbackEntriesSubmitted ?? this.feedbackEntriesSubmitted,
    averageFeedbackQuality:
        averageFeedbackQuality ?? this.averageFeedbackQuality,
    mediaTypesProvided: mediaTypesProvided ?? this.mediaTypesProvided,
    consistencyRating: consistencyRating ?? this.consistencyRating,
    engagementLevel: engagementLevel ?? this.engagementLevel,
  );
}

// ============================================================
// TASK INSIGHTS
// ============================================================

class TaskInsights {
  final List<String> strengths;
  final List<String> areasForImprovement;
  final InsightPatterns patterns;
  final int performanceScore;
  final String comparedToAverage;
  final List<String> recommendations;

  TaskInsights({
    required this.strengths,
    required this.areasForImprovement,
    required this.patterns,
    this.performanceScore = 0,
    this.comparedToAverage = '',
    required this.recommendations,
  });

  factory TaskInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return TaskInsights(
      strengths:
          (json['strengths'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      areasForImprovement:
          (json['areas_for_improvement'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      patterns: InsightPatterns.fromJson(json['patterns']),
      performanceScore: json['performance_score'] ?? 0,
      comparedToAverage: json['compared_to_average']?.toString() ?? '',
      recommendations:
          (json['recommendations'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
    'strengths': strengths,
    'areas_for_improvement': areasForImprovement,
    'patterns': patterns.toJson(),
    'performance_score': performanceScore,
    'compared_to_average': comparedToAverage,
    'recommendations': recommendations,
  };

  TaskInsights copyWith({
    List<String>? strengths,
    List<String>? areasForImprovement,
    InsightPatterns? patterns,
    int? performanceScore,
    String? comparedToAverage,
    List<String>? recommendations,
  }) => TaskInsights(
    strengths: strengths ?? this.strengths,
    areasForImprovement: areasForImprovement ?? this.areasForImprovement,
    patterns: patterns ?? this.patterns,
    performanceScore: performanceScore ?? this.performanceScore,
    comparedToAverage: comparedToAverage ?? this.comparedToAverage,
    recommendations: recommendations ?? this.recommendations,
  );
}

// ============================================================
// PENALTY INFO
// ============================================================

class PenaltyInfo {
  final int penaltyPoints;
  final String reason;
  final bool aiPenaltyApplied;

  const PenaltyInfo({
    required this.penaltyPoints,
    required this.reason,
    this.aiPenaltyApplied = false,
  });

  factory PenaltyInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return PenaltyInfo(
      penaltyPoints: json['penalty_points'] ?? 0,
      reason: json['reason']?.toString() ?? '',
      aiPenaltyApplied: json['ai_penalty_applied'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'penalty_points': penaltyPoints,
    'reason': reason,
    'ai_penalty_applied': aiPenaltyApplied,
  };

  PenaltyInfo copyWith({
    int? penaltyPoints,
    String? reason,
    bool? aiPenaltyApplied,
  }) => PenaltyInfo(
    penaltyPoints: penaltyPoints ?? this.penaltyPoints,
    reason: reason ?? this.reason,
    aiPenaltyApplied: aiPenaltyApplied ?? this.aiPenaltyApplied,
  );
}

// ============================================================
// METADATA
// ============================================================

class Metadata {
  final RewardPackage? rewardPackage;
  final PenaltyInfo? penalty;
  final int progress;
  final int pointsEarned;
  final int penaltyPoints;
  final int netPoints;
  final double rating;
  final String taskColor;
  final bool isComplete;
  final String? submissionQuality;
  final BreakdownInfo? breakdown;
  final TaskInsights? taskInsights;
  final List<Achievement> achievements;
  final DateTime? lastFeedbackAt;
  final DateTime? lastOverdueNotifiedAt;
  final bool isVisibleToPublic;

  Metadata({
    this.rewardPackage,
    this.penalty,
    required this.progress,
    required this.pointsEarned,
    this.penaltyPoints = 0,
    this.netPoints = 0,
    required this.rating,
    required this.taskColor,
    required this.isComplete,
    this.submissionQuality,
    this.breakdown,
    this.taskInsights,
    this.achievements = const [],
    this.lastFeedbackAt,
    this.lastOverdueNotifiedAt,
    this.isVisibleToPublic = true,
  });

  factory Metadata.fromJson(dynamic v) {
    final json = _parseJsonb(v);

    RewardPackage? rewardPackage;
    if (json['reward_package'] != null) {
      rewardPackage = RewardPackage.fromJson(
        _parseJsonb(json['reward_package']),
      );
    }

    final pointsEarned = (json['points_earned'] as num?)?.toInt() ?? 0;
    final penaltyPts =
        (json['penalty_points'] as num?)?.toInt() ??
        (json['penalty'] != null
            ? (_parseJsonb(json['penalty'])['penalty_points'] as num?)
                      ?.toInt() ??
                  0
            : 0);

    return Metadata(
      rewardPackage: rewardPackage,
      penalty: json['penalty'] != null
          ? PenaltyInfo.fromJson(json['penalty'])
          : (penaltyPts > 0
                ? PenaltyInfo(penaltyPoints: penaltyPts, reason: '')
                : null),
      progress: (json['progress'] as num?)?.toInt() ?? 0,
      pointsEarned: pointsEarned,
      penaltyPoints: penaltyPts,
      netPoints:
          (json['net_points'] as num?)?.toInt() ?? (pointsEarned - penaltyPts),
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      taskColor: json['task_color']?.toString() ?? '#667EEA',
      isComplete: json['is_complete'] == true || json['is_complete'] == 1,
      submissionQuality: json['submission_quality']?.toString(),
      breakdown: json['breakdown'] != null
          ? BreakdownInfo.fromJson(json['breakdown'])
          : null,
      taskInsights: json['task_insights'] != null
          ? TaskInsights.fromJson(json['task_insights'])
          : null,
      achievements: _parseJsonbList(
        json['achievements'],
        (e) => Achievement.fromJson(e),
      ),
      lastFeedbackAt: _safeParseNullableDateTime(
        json['last_feedback_at'],
        toLocal: true,
      ),
      lastOverdueNotifiedAt: _safeParseNullableDateTime(
        json['last_overdue_notified_at'],
        toLocal: true,
      ),
      isVisibleToPublic: json['is_visible_to_public'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    if (rewardPackage != null) 'reward_package': rewardPackage!.toJson(),
    if (penalty != null) 'penalty': penalty!.toJson(),
    'progress': progress,
    'points_earned': pointsEarned,
    'penalty_points': penaltyPoints,
    'net_points': netPoints,
    'rating': rating,
    'task_color': taskColor,
    'is_complete': isComplete,
    if (submissionQuality != null) 'submission_quality': submissionQuality,
    if (breakdown != null) 'breakdown': breakdown!.toJson(),
    if (taskInsights != null) 'task_insights': taskInsights!.toJson(),
    'achievements': achievements.map((a) => a.toJson()).toList(),
    if (lastFeedbackAt != null)
      'last_feedback_at': lastFeedbackAt!.toUtc().toIso8601String(),
    if (lastOverdueNotifiedAt != null)
      'last_overdue_notified_at': lastOverdueNotifiedAt!
          .toUtc()
          .toIso8601String(),
    'is_visible_to_public': isVisibleToPublic,
  };

  Metadata copyWith({
    RewardPackage? rewardPackage,
    bool clearRewardPackage = false,
    PenaltyInfo? penalty,
    int? progress,
    int? pointsEarned,
    int? penaltyPoints,
    int? netPoints,
    double? rating,
    String? taskColor,
    bool? isComplete,
    String? submissionQuality,
    BreakdownInfo? breakdown,
    TaskInsights? taskInsights,
    List<Achievement>? achievements,
    DateTime? lastFeedbackAt,
    DateTime? lastOverdueNotifiedAt,
    bool? isVisibleToPublic,
  }) => Metadata(
    rewardPackage: clearRewardPackage
        ? null
        : (rewardPackage ?? this.rewardPackage),
    penalty: penalty ?? this.penalty,
    progress: progress ?? this.progress,
    pointsEarned: pointsEarned ?? this.pointsEarned,
    penaltyPoints: penaltyPoints ?? this.penaltyPoints,
    netPoints: netPoints ?? this.netPoints,
    rating: rating ?? this.rating,
    taskColor: taskColor ?? this.taskColor,
    isComplete: isComplete ?? this.isComplete,
    submissionQuality: submissionQuality ?? this.submissionQuality,
    breakdown: breakdown ?? this.breakdown,
    taskInsights: taskInsights ?? this.taskInsights,
    achievements: achievements ?? this.achievements,
    lastFeedbackAt: lastFeedbackAt ?? this.lastFeedbackAt,
    lastOverdueNotifiedAt: lastOverdueNotifiedAt ?? this.lastOverdueNotifiedAt,
    isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
  );

  bool get hasReward => rewardPackage?.earned ?? false;
  String get tagName => rewardPackage?.tagName ?? '';
  String get rewardDisplayName => rewardPackage?.rewardDisplayName ?? '';
  RewardTier get tier => rewardPackage?.tier ?? RewardTier.spark;
  int get tierLevel => rewardPackage?.tierLevel ?? 0;
  Map<String, dynamic> get tierInfo => RewardManager.getTierInfo(tier);

  String get rewardEmoji {
    if (rewardPackage == null || !rewardPackage!.earned) return '💎';
    return kTierRegistry[rewardPackage!.tier]?.emoji ?? '💎';
  }

  Color get progressColor => CardColorHelper.getProgressColor(progress);

  Color get tierColor {
    if (rewardPackage == null || !rewardPackage!.earned) {
      return CardColorHelper.getProgressColor(progress);
    }
    return rewardPackage!.primaryColor;
  }

  Color get color {
    try {
      final hex = taskColor.replaceFirst('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return const Color(0xFF667EEA);
    }
  }

  List<Color> getGradientColors({required bool isDarkMode}) {
    final status = isComplete ? 'completed' : 'inProgress';
    return CardColorHelper.getTaskCardGradient(
      priority: 'medium',
      status: status,
      progress: progress,
      isDarkMode: isDarkMode,
    );
  }

  int get totalAchievementBonus =>
      achievements.fold(0, (sum, a) => sum + a.bonusPoints);

  static Metadata get empty => Metadata(
    progress: 0,
    pointsEarned: 0,
    rating: 0,
    taskColor: '#667EEA',
    isComplete: false,
  );
}

// ============================================================
// SOCIAL INFO
// ============================================================

class DayTaskSocialInfo {
  final bool isPosted;
  final String visibility;
  final String? postId;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final DateTime? postedAt;
  final PostInsights? postInsights;
  final SectionVisibilitySettings? visibilitySettings;

  DayTaskSocialInfo({
    required this.isPosted,
    this.visibility = 'private',
    this.postId,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.postedAt,
    this.postInsights,
    this.visibilitySettings,
  });

  factory DayTaskSocialInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DayTaskSocialInfo(
      isPosted: json['is_posted'] == true || json['is_posted'] == 1,
      visibility: json['visibility']?.toString() ?? 'private',
      postId: json['post_id']?.toString(),
      likesCount: json['likes_count'] ?? 0,
      commentsCount: json['comments_count'] ?? 0,
      sharesCount: json['shares_count'] ?? 0,
      postedAt: _safeParseNullableDateTime(json['posted_at'], toLocal: true),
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
    if (postId != null) 'post_id': postId,
    'likes_count': likesCount,
    'comments_count': commentsCount,
    'shares_count': sharesCount,
    if (postedAt != null) 'posted_at': postedAt!.toUtc().toIso8601String(),
    if (postInsights != null) 'post_insights': postInsights!.toJson(),
    if (visibilitySettings != null)
      'visibility_settings': visibilitySettings!.toJson(),
  };

  DayTaskSocialInfo copyWith({
    bool? isPosted,
    String? visibility,
    String? postId,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    DateTime? postedAt,
    PostInsights? postInsights,
    SectionVisibilitySettings? visibilitySettings,
  }) => DayTaskSocialInfo(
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
  final String engagementRate;
  final int reach;
  final String audienceSentiment;
  final List<TopComment> topComments;

  PostInsights({
    required this.engagementRate,
    required this.reach,
    required this.audienceSentiment,
    required this.topComments,
  });

  factory PostInsights.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return PostInsights(
      engagementRate: json['engagement_rate']?.toString() ?? '',
      reach: json['reach'] ?? 0,
      audienceSentiment: json['audience_sentiment']?.toString() ?? '',
      topComments: _parseJsonbList(
        json['top_comments'],
        (e) => TopComment.fromJson(e),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'engagement_rate': engagementRate,
    'reach': reach,
    'audience_sentiment': audienceSentiment,
    'top_comments': topComments.map((c) => c.toJson()).toList(),
  };
}

class TopComment {
  final String user;
  final String text;
  final String timestamp;

  TopComment({required this.user, required this.text, required this.timestamp});

  factory TopComment.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return TopComment(
      user: json['user']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      timestamp: json['timestamp']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'user': user,
    'text': text,
    'timestamp': timestamp,
  };
}

// ============================================================
// SHARE INFO
// ============================================================

class DayTaskShareInfo {
  final bool isShared;
  final String shareType;
  final String? shareLink;
  final int shareCount;
  final DateTime? lastSharedAt;
  final ShareAnalytics? shareAnalytics;
  final bool isVisibleToPublic;

  const DayTaskShareInfo({
    required this.isShared,
    this.shareType = 'private',
    this.shareLink,
    this.shareCount = 0,
    this.lastSharedAt,
    this.shareAnalytics,
    this.isVisibleToPublic = true,
  });

  factory DayTaskShareInfo.fromJson(dynamic v) {
    final json = _parseJsonb(v);
    return DayTaskShareInfo(
      isShared:
          json['is_shared'] == true ||
          json['is_share'] == true ||
          json['is_shared'] == 1 ||
          json['is_share'] == 1,
      shareType: json['share_type']?.toString() ?? 'private',
      shareLink: json['share_link']?.toString(),
      shareCount: (json['share_count'] as num?)?.toInt() ?? 0,
      lastSharedAt: _safeParseNullableDateTime(
        json['last_shared_at'],
        toLocal: true,
      ),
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
    if (shareLink != null) 'share_link': shareLink,
    'share_count': shareCount,
    if (lastSharedAt != null)
      'last_shared_at': lastSharedAt!.toUtc().toIso8601String(),
    if (shareAnalytics != null) 'share_analytics': shareAnalytics!.toJson(),
    'is_visible_to_public': isVisibleToPublic,
  };

  DayTaskShareInfo copyWith({
    bool? isShared,
    String? shareType,
    String? shareLink,
    int? shareCount,
    DateTime? lastSharedAt,
    ShareAnalytics? shareAnalytics,
    bool? isVisibleToPublic,
  }) => DayTaskShareInfo(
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
      sharedAt: _safeParseDateTime(json['shared_at'], toLocal: true),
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
      views: json['views'] ?? 0,
      uniqueViewers: json['unique_viewers'] ?? 0,
      clickThroughRate: json['click_through_rate']?.toString() ?? '0%',
      sharedByOthers: json['shared_by_others'] ?? 0,
      sharesPerRecipient:
          (json['shares_per_recipient'] as num?)?.toDouble() ?? 0.0,
      sharedWithUsers: _parseJsonbList(
        json['shared_with_users'],
        (e) => SharedWithUser.fromJson(e),
      ),
    );
  }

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

// ============================================================
// HELPER FUNCTIONS
// ============================================================

final _dayTaskUuidRegex = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

bool _isDayTaskValidUuid(String? value) {
  if (value == null) return false;
  return _dayTaskUuidRegex.hasMatch(value.trim());
}

DateTime _safeParseDateTime(
  dynamic raw, {
  DateTime? fallback,
  bool toLocal = false,
}) {
  if (raw != null) {
    final parsed = DateTime.tryParse(raw.toString().trim());
    if (parsed != null) return toLocal ? parsed.toLocal() : parsed;
  }
  return fallback ?? DateTime.now();
}

DateTime? _safeParseNullableDateTime(dynamic raw, {bool toLocal = false}) {
  if (raw == null) return null;
  final parsed = DateTime.tryParse(raw.toString().trim());
  if (parsed == null) return null;
  return toLocal ? parsed.toLocal() : parsed;
}

List<T> _parseJsonbList<T>(
  dynamic v,
  T Function(Map<String, dynamic>) fromJson,
) {
  final json = _parseJsonbRaw(v);
  if (json is List) {
    return json
        .whereType<Map<String, dynamic>>()
        .map((e) => fromJson(e))
        .toList();
  }
  if (json is Map && json.containsKey('items')) {
    final items = json['items'] as List;
    return items
        .whereType<Map<String, dynamic>>()
        .map((e) => fromJson(e))
        .toList();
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
