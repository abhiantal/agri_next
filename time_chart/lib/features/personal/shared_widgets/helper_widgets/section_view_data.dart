// FILE: lib/shared/models/section_view_data.dart
//
// Model-agnostic view-data consumed by the reusable Weekly / Feedback /
// Social widgets. Each screen (Bucket, LongGoal, WeekTask, or anything
// you add later) maps its own model into these classes ONCE — via the
// adapters in lib/shared/adapters/ — and every screen then renders the
// exact same polished UI.

enum WeekDayPlanStatus {
  completed,
  missed,
  overdue,
  pending,
  inProgress,
  partial,
  upcoming,
  skipped,
  restDay,
}

class WeekDayPlanItem {
  final String dayName;
  final DateTime? date;
  final WeekDayPlanStatus status;
  final String? planText;
  final String? note;
  final int pointsEarned;
  final int penaltyPoints;
  final int progress;
  final bool isToday;
  final bool isScheduled;

  const WeekDayPlanItem({
    required this.dayName,
    this.date,
    required this.status,
    this.planText,
    this.note,
    this.pointsEarned = 0,
    this.penaltyPoints = 0,
    this.progress = 0,
    this.isToday = false,
    this.isScheduled = true,
  });
}

class WeekViewData {
  final String weekLabel; // "Week 1"
  final int weekNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isCompleted;
  final bool isLocked;
  final bool isCurrentWeek;
  final String? mood;
  final String? goalText; // weekly_goal
  final String? milestone;
  final List<String> focusAreas;
  final Map<String, String> dailyBreakdown;
  final List<WeekDayPlanItem> dayPlans;
  final Map<String, dynamic> targetMetrics;
  final String? motivationalNote;
  final String? bestDay;
  final String? challengingDay;

  final int progress; // 0-100
  final int pointsEarned;
  final int penaltyPoints;
  final int netPoints;
  final double rating; // 0-5
  final int completedDays;
  final int missedDays;
  final int overdueDays;
  final int pendingDays;
  final int totalScheduledDays;
  final int streakDays;
  final int consistencyPercentage;
  final List<String> pendingDates;

  final List<String> strengths;
  final List<String> recommendations;
  final List<String> areasForImprovement;
  final List<String> achievements;
  final bool isVisibleToPublic;

  const WeekViewData({
    required this.weekLabel,
    this.weekNumber = 0,
    this.startDate,
    this.endDate,
    this.isCompleted = false,
    this.isLocked = false,
    this.isCurrentWeek = false,
    this.mood,
    this.goalText,
    this.milestone,
    this.focusAreas = const [],
    this.dailyBreakdown = const {},
    this.dayPlans = const [],
    this.targetMetrics = const {},
    this.motivationalNote,
    this.bestDay,
    this.challengingDay,
    this.progress = 0,
    this.pointsEarned = 0,
    this.penaltyPoints = 0,
    this.netPoints = 0,
    this.rating = 0,
    this.completedDays = 0,
    this.missedDays = 0,
    this.overdueDays = 0,
    this.pendingDays = 0,
    this.totalScheduledDays = 0,
    this.streakDays = 0,
    this.consistencyPercentage = 0,
    this.pendingDates = const [],
    this.strengths = const [],
    this.recommendations = const [],
    this.areasForImprovement = const [],
    this.achievements = const [],
    this.isVisibleToPublic = true,
  });
}

class FeedbackMediaViewData {
  final String type;
  final String url;
  const FeedbackMediaViewData({required this.type, required this.url});
}

class FeedbackEntryViewData {
  final DateTime? date;
  final DateTime? submittedAt;
  final String? feedbackNumber;
  final String? dayOfWeek;
  final String? dailyTask;
  final String feedbackText;
  final List<String> keyLearnings;
  final List<String> challengesFaced;
  final List<FeedbackMediaViewData> media;
  final List<String> checkInTimestamps;

  final int progress;
  final int pointsEarned;
  final int netPoints;
  final int penaltyPoints;
  final String? penaltyReason;
  final double rating;
  final double timeSpentHours;
  final String
  status; // completed | overdue | missed | pending | in_progress | failed
  final bool? isOnTime;
  final int? submissionDelayMinutes;
  final String? submissionQuality;
  final int? qualityScore;
  final String? detailLevel;
  final bool? aiVerified; // null = pending verification
  final String? aiFeedback;
  final String? specialRecognition;
  final double? performanceScore;
  final String? comparedToPlan;
  final int feedbackCount;

  final Map<String, int> pointsBreakdown;
  final Map<String, String> insightsMetadata;

  final List<String> strengths;
  final List<String> recommendations;
  final List<String> areasForImprovement;
  final String? tomorrowFocus;
  final bool isVisibleToPublic;

  const FeedbackEntryViewData({
    this.date,
    this.submittedAt,
    this.feedbackNumber,
    this.dayOfWeek,
    this.dailyTask,
    this.feedbackText = '',
    this.keyLearnings = const [],
    this.challengesFaced = const [],
    this.media = const [],
    this.checkInTimestamps = const [],
    this.progress = 0,
    this.pointsEarned = 0,
    this.netPoints = 0,
    this.penaltyPoints = 0,
    this.penaltyReason,
    this.rating = 0,
    this.timeSpentHours = 0,
    this.status = 'pending',
    this.isOnTime,
    this.submissionDelayMinutes,
    this.submissionQuality,
    this.qualityScore,
    this.detailLevel,
    this.aiVerified,
    this.aiFeedback,
    this.specialRecognition,
    this.performanceScore,
    this.comparedToPlan,
    this.feedbackCount = 1,
    this.pointsBreakdown = const {},
    this.insightsMetadata = const {},
    this.strengths = const [],
    this.recommendations = const [],
    this.areasForImprovement = const [],
    this.tomorrowFocus,
    this.isVisibleToPublic = true,
  });

  bool get hasMedia => media.isNotEmpty;
  bool get hasText => feedbackText.isNotEmpty;
}

class SocialViewData {
  final bool isPosted;
  final String visibility;
  final String? postId;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final DateTime? postedAt;
  final String? engagementRate;
  final int? reach;
  final String? audienceSentiment;

  const SocialViewData({
    this.isPosted = false,
    this.visibility = 'private',
    this.postId,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.postedAt,
    this.engagementRate,
    this.reach,
    this.audienceSentiment,
  });
}

class ShareViewData {
  final bool isShared;
  final String shareType;
  final List<String> sharedWith;
  final int shareCount;
  final DateTime? lastSharedAt;
  final int? views;
  final int? uniqueViewers;
  final String? clickThroughRate;

  const ShareViewData({
    this.isShared = false,
    this.shareType = 'private',
    this.sharedWith = const [],
    this.shareCount = 0,
    this.lastSharedAt,
    this.views,
    this.uniqueViewers,
    this.clickThroughRate,
  });
}

/// Owner-controlled visibility & permissions for shareable sections & social interactions.
class SectionVisibilitySettings {
  // Content Visibility Matrix (What Viewers Can SEE)
  final bool showOverview;
  final bool showWeeklyInfo;
  final bool showFeedback;
  final bool showMetadata;
  final bool showRewards;
  final bool showAiInsights;
  final bool showMediaProof;
  final bool showSocialInfo;

  // Viewer Permissions Matrix (What Viewers Can DO - Do's & Don'ts)
  final bool allowReactions;
  final bool allowComments;
  final bool allowSharing;
  final bool allowForking;

  const SectionVisibilitySettings({
    this.showOverview = true,
    this.showWeeklyInfo = true,
    this.showFeedback = true,
    this.showMetadata = true,
    this.showRewards = true,
    this.showAiInsights = true,
    this.showMediaProof = true,
    this.showSocialInfo = true,
    this.allowReactions = true,
    this.allowComments = true,
    this.allowSharing = true,
    this.allowForking = true,
  });

  static bool _parseVisibilityBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
        return true;
      }
      if (normalized == 'false' || normalized == '0' || normalized == 'no') {
        return false;
      }
    }
    return true;
  }

  factory SectionVisibilitySettings.fromJson(Map<String, dynamic> json) =>
      SectionVisibilitySettings(
        showOverview: _parseVisibilityBool(json['show_overview']),
        showWeeklyInfo: _parseVisibilityBool(json['show_weekly_info']),
        showFeedback: _parseVisibilityBool(json['show_feedback']),
        showMetadata: _parseVisibilityBool(json['show_metadata']),
        showRewards: _parseVisibilityBool(json['show_rewards']),
        showAiInsights: _parseVisibilityBool(json['show_ai_insights']),
        showMediaProof: _parseVisibilityBool(json['show_media_proof']),
        showSocialInfo: _parseVisibilityBool(json['show_social_info']),
        allowReactions: _parseVisibilityBool(json['allow_reactions']),
        allowComments: _parseVisibilityBool(json['allow_comments']),
        allowSharing: _parseVisibilityBool(json['allow_sharing']),
        allowForking: _parseVisibilityBool(json['allow_forking']),
      );

  Map<String, dynamic> toJson() => {
    'show_overview': showOverview,
    'show_weekly_info': showWeeklyInfo,
    'show_feedback': showFeedback,
    'show_metadata': showMetadata,
    'show_rewards': showRewards,
    'show_ai_insights': showAiInsights,
    'show_media_proof': showMediaProof,
    'show_social_info': showSocialInfo,
    'allow_reactions': allowReactions,
    'allow_comments': allowComments,
    'allow_sharing': allowSharing,
    'allow_forking': allowForking,
  };

  SectionVisibilitySettings copyWith({
    bool? showOverview,
    bool? showWeeklyInfo,
    bool? showFeedback,
    bool? showMetadata,
    bool? showRewards,
    bool? showAiInsights,
    bool? showMediaProof,
    bool? showSocialInfo,
    bool? allowReactions,
    bool? allowComments,
    bool? allowSharing,
    bool? allowForking,
  }) => SectionVisibilitySettings(
    showOverview: showOverview ?? this.showOverview,
    showWeeklyInfo: showWeeklyInfo ?? this.showWeeklyInfo,
    showFeedback: showFeedback ?? this.showFeedback,
    showMetadata: showMetadata ?? this.showMetadata,
    showRewards: showRewards ?? this.showRewards,
    showAiInsights: showAiInsights ?? this.showAiInsights,
    showMediaProof: showMediaProof ?? this.showMediaProof,
    showSocialInfo: showSocialInfo ?? this.showSocialInfo,
    allowReactions: allowReactions ?? this.allowReactions,
    allowComments: allowComments ?? this.allowComments,
    allowSharing: allowSharing ?? this.allowSharing,
    allowForking: allowForking ?? this.allowForking,
  );
}

class SharedCommentItem {
  final String id;
  final String authorName;
  final String? authorAvatar;
  final String? authorHandle;
  final String text;
  final DateTime createdAt;
  final int likesCount;
  final bool isLiked;
  final bool isPinned;
  final List<SharedCommentItem> replies;

  const SharedCommentItem({
    required this.id,
    required this.authorName,
    this.authorAvatar,
    this.authorHandle,
    required this.text,
    required this.createdAt,
    this.likesCount = 0,
    this.isLiked = false,
    this.isPinned = false,
    this.replies = const [],
  });

  SharedCommentItem copyWith({
    String? id,
    String? authorName,
    String? authorAvatar,
    String? authorHandle,
    String? text,
    DateTime? createdAt,
    int? likesCount,
    bool? isLiked,
    bool? isPinned,
    List<SharedCommentItem>? replies,
  }) {
    return SharedCommentItem(
      id: id ?? this.id,
      authorName: authorName ?? this.authorName,
      authorAvatar: authorAvatar ?? this.authorAvatar,
      authorHandle: authorHandle ?? this.authorHandle,
      text: text ?? this.text,
      createdAt: createdAt ?? this.createdAt,
      likesCount: likesCount ?? this.likesCount,
      isLiked: isLiked ?? this.isLiked,
      isPinned: isPinned ?? this.isPinned,
      replies: replies ?? this.replies,
    );
  }
}

class SharedReactionItem {
  final String emoji;
  final String label;
  final int count;
  final bool isSelected;

  const SharedReactionItem({
    required this.emoji,
    required this.label,
    this.count = 0,
    this.isSelected = false,
  });

  SharedReactionItem copyWith({
    String? emoji,
    String? label,
    int? count,
    bool? isSelected,
  }) {
    return SharedReactionItem(
      emoji: emoji ?? this.emoji,
      label: label ?? this.label,
      count: count ?? this.count,
      isSelected: isSelected ?? this.isSelected,
    );
  }
}
