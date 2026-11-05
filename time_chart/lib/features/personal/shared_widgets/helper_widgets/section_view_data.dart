// FILE: lib/shared/models/section_view_data.dart
//
// Model-agnostic view-data consumed by the reusable Weekly / Feedback /
// Social widgets. Each screen (Bucket, LongGoal, WeekTask, or anything
// you add later) maps its own model into these classes ONCE — via the
// adapters in lib/shared/adapters/ — and every screen then renders the
// exact same polished UI.

class WeekViewData {
  final String weekLabel; // "Week 1"
  final int weekNumber;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isCompleted;
  final bool isLocked;
  final String? mood;
  final String? goalText; // weekly_goal
  final String? milestone;
  final List<String> focusAreas;
  final Map<String, String> dailyBreakdown;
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
    this.mood,
    this.goalText,
    this.milestone,
    this.focusAreas = const [],
    this.dailyBreakdown = const {},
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
  final String? dayOfWeek;
  final String feedbackText;
  final List<String> keyLearnings;
  final List<String> challengesFaced;
  final List<FeedbackMediaViewData> media;

  final int progress;
  final int pointsEarned;
  final int netPoints;
  final int penaltyPoints;
  final String? penaltyReason;
  final double rating;
  final double timeSpentHours;
  final String status; // completed | overdue | missed | pending
  final bool? isOnTime;
  final int? submissionDelayMinutes;
  final String? submissionQuality;
  final bool? aiVerified; // null = pending verification
  final String? aiFeedback;
  final String? specialRecognition;
  final int feedbackCount;

  final List<String> strengths;
  final List<String> recommendations;
  final List<String> areasForImprovement;
  final String? tomorrowFocus;
  final bool isVisibleToPublic;

  const FeedbackEntryViewData({
    this.date,
    this.dayOfWeek,
    this.feedbackText = '',
    this.keyLearnings = const [],
    this.challengesFaced = const [],
    this.media = const [],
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
    this.aiVerified,
    this.aiFeedback,
    this.specialRecognition,
    this.feedbackCount = 1,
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

  factory SectionVisibilitySettings.fromJson(Map<String, dynamic> json) =>
      SectionVisibilitySettings(
        showOverview: json['show_overview'] as bool? ?? true,
        showWeeklyInfo: json['show_weekly_info'] as bool? ?? true,
        showFeedback: json['show_feedback'] as bool? ?? true,
        showMetadata: json['show_metadata'] as bool? ?? true,
        showRewards: json['show_rewards'] as bool? ?? true,
        showAiInsights: json['show_ai_insights'] as bool? ?? true,
        showMediaProof: json['show_media_proof'] as bool? ?? true,
        showSocialInfo: json['show_social_info'] as bool? ?? true,
        allowReactions: json['allow_reactions'] as bool? ?? true,
        allowComments: json['allow_comments'] as bool? ?? true,
        allowSharing: json['allow_sharing'] as bool? ?? true,
        allowForking: json['allow_forking'] as bool? ?? true,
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
