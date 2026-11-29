// ============================================================
// 📁 models/social/post_view_model.dart
// Complete Post View/Analytics Model - View tracking + ad clicks
// No external packages — pure Dart
// ============================================================

/// ════════════════════════════════════════════════════════════
/// VIEW SOURCE ENUM
/// ════════════════════════════════════════════════════════════
library;

enum ViewSource {
  feed,
  profile,
  explore,
  search,
  hashtag,
  share,
  direct,
  ad,
  story,
  reel;

  static ViewSource fromString(String? value) {
    return ViewSource.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ViewSource.feed,
    );
  }

  static ViewSource? tryFromString(String? value) {
    if (value == null) return null;
    try {
      return ViewSource.values.firstWhere((e) => e.name == value);
    } catch (_) {
      return null;
    }
  }

  String get label {
    switch (this) {
      case ViewSource.feed:
        return 'Home Feed';
      case ViewSource.profile:
        return 'Profile';
      case ViewSource.explore:
        return 'Explore';
      case ViewSource.search:
        return 'Search';
      case ViewSource.hashtag:
        return 'Hashtag';
      case ViewSource.share:
        return 'Shared Link';
      case ViewSource.direct:
        return 'Direct URL';
      case ViewSource.ad:
        return 'Ad Placement';
      case ViewSource.story:
        return 'Story';
      case ViewSource.reel:
        return 'Reels Feed';
    }
  }

  String get emoji {
    switch (this) {
      case ViewSource.feed:
        return '🏠';
      case ViewSource.profile:
        return '👤';
      case ViewSource.explore:
        return '🔍';
      case ViewSource.search:
        return '🔎';
      case ViewSource.hashtag:
        return '#️⃣';
      case ViewSource.share:
        return '🔗';
      case ViewSource.direct:
        return '🔗';
      case ViewSource.ad:
        return '📢';
      case ViewSource.story:
        return '📸';
      case ViewSource.reel:
        return '🎬';
    }
  }

  /// Color hex for charts
  String get colorHex {
    switch (this) {
      case ViewSource.feed:
        return '#2196F3';
      case ViewSource.profile:
        return '#4CAF50';
      case ViewSource.explore:
        return '#FF9800';
      case ViewSource.search:
        return '#9C27B0';
      case ViewSource.hashtag:
        return '#00BCD4';
      case ViewSource.share:
        return '#E91E63';
      case ViewSource.direct:
        return '#607D8B';
      case ViewSource.ad:
        return '#F44336';
      case ViewSource.story:
        return '#FF5722';
      case ViewSource.reel:
        return '#673AB7';
    }
  }
}

/// ════════════════════════════════════════════════════════════
/// DEVICE TYPE ENUM
/// ════════════════════════════════════════════════════════════

enum DeviceType {
  mobile,
  tablet,
  desktop;

  static DeviceType? fromString(String? value) {
    if (value == null) return null;
    try {
      return DeviceType.values.firstWhere((e) => e.name == value);
    } catch (_) {
      return DeviceType.mobile;
    }
  }

  String get label {
    switch (this) {
      case DeviceType.mobile:
        return 'Mobile';
      case DeviceType.tablet:
        return 'Tablet';
      case DeviceType.desktop:
        return 'Desktop';
    }
  }

  String get emoji {
    switch (this) {
      case DeviceType.mobile:
        return '📱';
      case DeviceType.tablet:
        return '📲';
      case DeviceType.desktop:
        return '💻';
    }
  }

  String get colorHex {
    switch (this) {
      case DeviceType.mobile:
        return '#2196F3';
      case DeviceType.tablet:
        return '#4CAF50';
      case DeviceType.desktop:
        return '#FF9800';
    }
  }
}

/// ════════════════════════════════════════════════════════════
/// PLATFORM ENUM
/// ════════════════════════════════════════════════════════════

enum ViewPlatform {
  ios,
  android,
  web;

  static ViewPlatform? fromString(String? value) {
    if (value == null) return null;
    try {
      return ViewPlatform.values.firstWhere((e) => e.name == value);
    } catch (_) {
      return ViewPlatform.android;
    }
  }

  String get label {
    switch (this) {
      case ViewPlatform.ios:
        return 'iOS';
      case ViewPlatform.android:
        return 'Android';
      case ViewPlatform.web:
        return 'Web';
    }
  }

  String get emoji {
    switch (this) {
      case ViewPlatform.ios:
        return '🍎';
      case ViewPlatform.android:
        return '🤖';
      case ViewPlatform.web:
        return '🌐';
    }
  }

  String get colorHex {
    switch (this) {
      case ViewPlatform.ios:
        return '#007AFF';
      case ViewPlatform.android:
        return '#3DDC84';
      case ViewPlatform.web:
        return '#FF9800';
    }
  }
}

/// ════════════════════════════════════════════════════════════
/// VIEW RECORD ACTION ENUM
/// ════════════════════════════════════════════════════════════

enum ViewRecordAction {
  recorded,
  updated,
  skippedOwnPost;

  static ViewRecordAction fromString(String? value) {
    switch (value) {
      case 'recorded':
        return ViewRecordAction.recorded;
      case 'updated':
        return ViewRecordAction.updated;
      case 'skipped_own_post':
        return ViewRecordAction.skippedOwnPost;
      default:
        return ViewRecordAction.recorded;
    }
  }

  bool get isNew => this == ViewRecordAction.recorded;
  bool get isUpdate => this == ViewRecordAction.updated;
  bool get isSkipped => this == ViewRecordAction.skippedOwnPost;
}

/// ════════════════════════════════════════════════════════════
/// 🎯 MAIN POST VIEW MODEL
/// ════════════════════════════════════════════════════════════

class PostViewModel {
  final String id;
  final String postId;
  final String? userId;
  final DateTime viewDate;
  final ViewSource? viewSource;
  final int? viewDurationSeconds;
  final int? viewPercent;
  final bool? completed;
  final bool clickedCta;
  final DeviceType? deviceType;
  final ViewPlatform? platform;
  final DateTime createdAt;

  const PostViewModel({
    required this.id,
    required this.postId,
    this.userId,
    required this.viewDate,
    this.viewSource,
    this.viewDurationSeconds,
    this.viewPercent,
    this.completed,
    this.clickedCta = false,
    this.deviceType,
    this.platform,
    required this.createdAt,
  });

  // ============================================================
  // FROM JSON
  // ============================================================

  factory PostViewModel.fromJson(Map<String, dynamic> json) {
    return PostViewModel(
      id: json['id'] as String? ?? '',
      postId: json['post_id'] as String? ?? '',
      userId: json['user_id'] as String?,
      viewDate:
          DateTime.tryParse(json['view_date'] as String? ?? '') ??
          DateTime.now(),
      viewSource: ViewSource.tryFromString(json['view_source'] as String?),
      viewDurationSeconds: json['view_duration_seconds'] as int?,
      viewPercent: json['view_percent'] as int?,
      completed: json['completed'] as bool?,
      clickedCta: json['clicked_cta'] as bool? ?? false,
      deviceType: DeviceType.fromString(json['device_type'] as String?),
      platform: ViewPlatform.fromString(json['platform'] as String?),
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  // ============================================================
  // TO JSON
  // ============================================================

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'post_id': postId,
      if (userId != null) 'user_id': userId,
      'view_date': _formatDate(viewDate),
      if (viewSource != null) 'view_source': viewSource!.name,
      if (viewDurationSeconds != null)
        'view_duration_seconds': viewDurationSeconds,
      if (viewPercent != null) 'view_percent': viewPercent,
      if (completed != null) 'completed': completed,
      'clicked_cta': clickedCta,
      if (deviceType != null) 'device_type': deviceType!.name,
      if (platform != null) 'platform': platform!.name,
      'created_at': createdAt.toIso8601String(),
    };
  }

  // ============================================================
  // COMPUTED
  // ============================================================

  /// Is this an anonymous view?
  bool get isAnonymous => userId == null;

  /// Is this an authenticated view?
  bool get isAuthenticated => userId != null;

  /// Was the video completed?
  bool get isCompleted => completed == true;

  /// Did user click the ad CTA?
  bool get hasClickedCta => clickedCta;

  /// Has view duration data?
  bool get hasDuration => viewDurationSeconds != null;

  /// Has view percent data?
  bool get hasPercent => viewPercent != null;

  /// Formatted duration "1m 30s"
  String get formattedDuration {
    if (viewDurationSeconds == null) return '—';
    final mins = viewDurationSeconds! ~/ 60;
    final secs = viewDurationSeconds! % 60;
    if (mins == 0) return '${secs}s';
    if (secs == 0) return '${mins}m';
    return '${mins}m ${secs}s';
  }

  /// Formatted view percent "75%"
  String get formattedPercent {
    if (viewPercent == null) return '—';
    return '$viewPercent%';
  }

  /// Formatted view date
  String get formattedViewDate {
    return _formatDate(viewDate);
  }

  static String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // COPY WITH
  // ============================================================

  PostViewModel copyWith({
    String? id,
    String? postId,
    String? userId,
    DateTime? viewDate,
    ViewSource? viewSource,
    int? viewDurationSeconds,
    int? viewPercent,
    bool? completed,
    bool? clickedCta,
    DeviceType? deviceType,
    ViewPlatform? platform,
    DateTime? createdAt,
  }) {
    return PostViewModel(
      id: id ?? this.id,
      postId: postId ?? this.postId,
      userId: userId ?? this.userId,
      viewDate: viewDate ?? this.viewDate,
      viewSource: viewSource ?? this.viewSource,
      viewDurationSeconds: viewDurationSeconds ?? this.viewDurationSeconds,
      viewPercent: viewPercent ?? this.viewPercent,
      completed: completed ?? this.completed,
      clickedCta: clickedCta ?? this.clickedCta,
      deviceType: deviceType ?? this.deviceType,
      platform: platform ?? this.platform,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  static PostViewModel empty() {
    return PostViewModel(
      id: '',
      postId: '',
      viewDate: DateTime.now(),
      createdAt: DateTime.now(),
    );
  }

  bool get isEmpty => id.isEmpty;
  bool get isNotEmpty => id.isNotEmpty;

  // ============================================================
  // EQUALITY
  // ============================================================

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is PostViewModel && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'PostViewModel(id: $id, post: $postId, source: ${viewSource?.name}, duration: $formattedDuration)';
}

/// ════════════════════════════════════════════════════════════
/// RECORD VIEW RESULT
/// (Response from record_view() Supabase function)
/// ════════════════════════════════════════════════════════════

class RecordViewResult {
  final bool success;
  final String? viewId;
  final bool isNewView;
  final ViewRecordAction action;

  const RecordViewResult({
    required this.success,
    this.viewId,
    this.isNewView = true,
    this.action = ViewRecordAction.recorded,
  });

  factory RecordViewResult.fromJson(Map<String, dynamic> json) {
    return RecordViewResult(
      success: json['success'] as bool? ?? false,
      viewId: json['view_id'] as String?,
      isNewView: json['is_new_view'] as bool? ?? true,
      action: ViewRecordAction.fromString(json['action'] as String?),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'success': success,
      if (viewId != null) 'view_id': viewId,
      'is_new_view': isNewView,
      'action': action.name,
    };
  }

  @override
  String toString() =>
      'RecordViewResult(success: $success, new: $isNewView, action: ${action.name})';
}

/// ════════════════════════════════════════════════════════════
/// RECORD AD CLICK RESULT
/// (Response from record_ad_click())
/// ════════════════════════════════════════════════════════════

class RecordAdClickResult {
  final bool success;
  final String postId;
  final int totalClicks;

  const RecordAdClickResult({
    required this.success,
    required this.postId,
    this.totalClicks = 0,
  });

  factory RecordAdClickResult.fromJson(Map<String, dynamic> json) {
    return RecordAdClickResult(
      success: json['success'] as bool? ?? false,
      postId: json['post_id'] as String? ?? '',
      totalClicks: json['total_clicks'] as int? ?? 0,
    );
  }

  @override
  String toString() =>
      'RecordAdClickResult(post: $postId, clicks: $totalClicks)';
}

/// ════════════════════════════════════════════════════════════
/// VIEW PROGRESS RESULT
/// (Response from update_view_progress())
/// ════════════════════════════════════════════════════════════

class ViewProgressResult {
  final bool success;
  final String postId;
  final int duration;
  final int percent;
  final bool completed;

  const ViewProgressResult({
    required this.success,
    required this.postId,
    this.duration = 0,
    this.percent = 0,
    this.completed = false,
  });

  factory ViewProgressResult.fromJson(Map<String, dynamic> json) {
    return ViewProgressResult(
      success: json['success'] as bool? ?? false,
      postId: json['post_id'] as String? ?? '',
      duration: json['duration'] as int? ?? 0,
      percent: json['percent'] as int? ?? 0,
      completed: json['completed'] as bool? ?? false,
    );
  }

  @override
  String toString() =>
      'ViewProgressResult(post: $postId, $percent%, completed: $completed)';
}

/// ════════════════════════════════════════════════════════════
/// DAILY VIEW DATA (for analytics chart)
/// ════════════════════════════════════════════════════════════

class DailyViewData {
  final DateTime date;
  final int views;
  final int uniqueViews;

  const DailyViewData({
    required this.date,
    this.views = 0,
    this.uniqueViews = 0,
  });

  factory DailyViewData.fromJson(Map<String, dynamic> json) {
    return DailyViewData(
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      views: json['views'] as int? ?? 0,
      uniqueViews: json['unique_views'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date': PostViewModel._formatDate(date),
      'views': views,
      'unique_views': uniqueViews,
    };
  }

  // ──── COMPUTED ────

  /// Formatted date "Jan 15"
  String get formattedDate {
    const months = [
      '',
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
    // Check if month index is valid
    if (date.month < 1 || date.month > 12) return '';
    return '${months[date.month]} ${date.day}';
  }

  /// Short date "1/15"
  String get shortDate => '${date.month}/${date.day}';

  /// Day of week "Mon"
  String get dayOfWeek {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    // date.weekday is 1-7 (Mon-Sun)
    if (date.weekday < 1 || date.weekday > 7) return '';
    return days[date.weekday - 1];
  }

  /// Repeat view ratio
  double get repeatRatio {
    if (uniqueViews == 0) return 0.0;
    return views / uniqueViews;
  }

  @override
  String toString() =>
      'DailyViewData($formattedDate: $views views, $uniqueViews unique)';
}

/// ════════════════════════════════════════════════════════════
/// SOURCE BREAKDOWN (views by source)
/// ════════════════════════════════════════════════════════════

class SourceBreakdownItem {
  final ViewSource source;
  final int count;
  final double percentage;

  const SourceBreakdownItem({
    required this.source,
    required this.count,
    this.percentage = 0.0,
  });

  String get label => source.label;
  String get emoji => source.emoji;
  String get colorHex => source.colorHex;

  String get formattedCount {
    if (count < 1000) return count.toString();
    if (count < 1000000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }

  String get formattedPercentage => '${percentage.toStringAsFixed(1)}%';

  @override
  String toString() =>
      'SourceBreakdown(${source.name}: $count ($formattedPercentage))';
}

/// ════════════════════════════════════════════════════════════
/// DEVICE BREAKDOWN (views by device)
/// ════════════════════════════════════════════════════════════

class DeviceBreakdownItem {
  final DeviceType device;
  final int count;
  final double percentage;

  const DeviceBreakdownItem({
    required this.device,
    required this.count,
    this.percentage = 0.0,
  });

  String get label => device.label;
  String get emoji => device.emoji;
  String get colorHex => device.colorHex;

  String get formattedCount {
    if (count < 1000) return count.toString();
    if (count < 1000000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }

  String get formattedPercentage => '${percentage.toStringAsFixed(1)}%';

  @override
  String toString() =>
      'DeviceBreakdown(${device.name}: $count ($formattedPercentage))';
}

/// ════════════════════════════════════════════════════════════
/// VIDEO ENGAGEMENT DATA
/// ════════════════════════════════════════════════════════════

class VideoEngagement {
  final double avgWatchTime;
  final double avgCompletion;
  final int completedCount;
  final double completionRate;

  const VideoEngagement({
    this.avgWatchTime = 0.0,
    this.avgCompletion = 0.0,
    this.completedCount = 0,
    this.completionRate = 0.0,
  });

  factory VideoEngagement.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return const VideoEngagement();
    return VideoEngagement(
      avgWatchTime: (json['avg_watch_time'] as num?)?.toDouble() ?? 0.0,
      avgCompletion: (json['avg_completion'] as num?)?.toDouble() ?? 0.0,
      completedCount: (json['completed_count'] as num?)?.toInt() ?? 0,
      completionRate: (json['completion_rate'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'avg_watch_time': avgWatchTime,
      'avg_completion': avgCompletion,
      'completed_count': completedCount,
      'completion_rate': completionRate,
    };
  }

  // ──── COMPUTED ────

  bool get hasData => avgWatchTime > 0 || completedCount > 0;

  /// Formatted average watch time "1m 30s"
  String get formattedAvgWatchTime {
    final totalSeconds = avgWatchTime.round();
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    if (mins == 0) return '${secs}s';
    if (secs == 0) return '${mins}m';
    return '${mins}m ${secs}s';
  }

  /// Formatted completion "75%"
  String get formattedAvgCompletion => '${avgCompletion.toStringAsFixed(1)}%';

  /// Formatted completion rate "45.5%"
  String get formattedCompletionRate => '${completionRate.toStringAsFixed(1)}%';

  /// Watch time quality label
  String get watchTimeQuality {
    if (avgWatchTime >= 30) return 'Excellent';
    if (avgWatchTime >= 15) return 'Good';
    if (avgWatchTime >= 5) return 'Average';
    return 'Low';
  }

  /// Completion quality label
  String get completionQuality {
    if (completionRate >= 70) return 'Excellent';
    if (completionRate >= 40) return 'Good';
    if (completionRate >= 20) return 'Average';
    return 'Low';
  }

  @override
  String toString() =>
      'VideoEngagement(avgWatch: $formattedAvgWatchTime, completion: $formattedCompletionRate)';
}

/// ════════════════════════════════════════════════════════════
/// 🎯 POST ANALYTICS (from get_post_analytics())
/// ════════════════════════════════════════════════════════════

class PostAnalytics {
  // ──── CORE METRICS ────
  final String postId;
  final int totalViews;
  final int uniqueViews;
  final int reactionsTotal;
  final int commentsCount;
  final int repostsCount;
  final int savesCount;
  final int sharesCount;
  final double engagementRate;

  // ──── BREAKDOWNS ────
  final List<DailyViewData> dailyViews;
  final List<SourceBreakdownItem> sourceBreakdown;
  final List<DeviceBreakdownItem> deviceBreakdown;

  // ──── VIDEO ENGAGEMENT ────
  final VideoEngagement videoEngagement;

  // ──── AD METRICS (if sponsored) ────
  final Map<String, dynamic>? adMetrics;
  final int ctaClicks;
  final double ctr;

  const PostAnalytics({
    required this.postId,
    this.totalViews = 0,
    this.uniqueViews = 0,
    this.reactionsTotal = 0,
    this.commentsCount = 0,
    this.repostsCount = 0,
    this.savesCount = 0,
    this.sharesCount = 0,
    this.engagementRate = 0.0,
    this.dailyViews = const [],
    this.sourceBreakdown = const [],
    this.deviceBreakdown = const [],
    this.videoEngagement = const VideoEngagement(),
    this.adMetrics,
    this.ctaClicks = 0,
    this.ctr = 0.0,
  });

  factory PostAnalytics.fromJson(Map<String, dynamic> json) {
    // Parse daily_views safely
    dynamic dailyViewsData = json['daily_views'];
    final List<DailyViewData> dailyList = [];
    if (dailyViewsData is List) {
      dailyList.addAll(
        dailyViewsData.map(
          (e) => DailyViewData.fromJson(e as Map<String, dynamic>),
        ),
      );
    } else if (dailyViewsData is Map) {
      dailyViewsData.forEach((key, value) {
        if (value is Map) {
          dailyList.add(DailyViewData.fromJson(value as Map<String, dynamic>));
        } else if (value is int) {
          // If it's a simple date-to-count map
          dailyList.add(
            DailyViewData(
              date: DateTime.tryParse(key.toString()) ?? DateTime.now(),
              views: value,
            ),
          );
        }
      });
    }

    // Parse source_breakdown safely
    dynamic sourceData = json['source_breakdown'];
    final List<SourceBreakdownItem> sourceList = [];
    if (sourceData is List) {
      sourceList.addAll(
        sourceData.map((e) {
          final s = ViewSource.tryFromString(e['source'] as String?);
          if (s == null) return null;
          return SourceBreakdownItem(
            source: s,
            count: e['count'] as int? ?? 0,
            percentage: (e['percentage'] as num?)?.toDouble() ?? 0.0,
          );
        }).whereType<SourceBreakdownItem>(),
      );
    } else if (sourceData is Map) {
      sourceData.forEach((key, value) {
        final s = ViewSource.tryFromString(key.toString());
        if (s != null && value is int) {
          sourceList.add(
            SourceBreakdownItem(source: s, count: value, percentage: 0.0),
          );
        }
      });
    }

    // Parse device_breakdown safely
    dynamic deviceData = json['device_breakdown'];
    final List<DeviceBreakdownItem> deviceList = [];
    if (deviceData is List) {
      deviceList.addAll(
        deviceData.map((e) {
          final d = DeviceType.fromString(e['device'] as String?);
          if (d == null) return null;
          return DeviceBreakdownItem(
            device: d,
            count: e['count'] as int? ?? 0,
            percentage: (e['percentage'] as num?)?.toDouble() ?? 0.0,
          );
        }).whereType<DeviceBreakdownItem>(),
      );
    } else if (deviceData is Map) {
      deviceData.forEach((key, value) {
        final d = DeviceType.fromString(key.toString());
        if (d != null && value is int) {
          deviceList.add(
            DeviceBreakdownItem(device: d, count: value, percentage: 0.0),
          );
        }
      });
    }

    return PostAnalytics(
      postId: json['post_id'] as String? ?? '',
      totalViews: _parseInt(json['total_views']),
      uniqueViews: _parseInt(json['unique_views']),
      reactionsTotal: _parseInt(json['reactions_count']),
      commentsCount: _parseInt(json['comments_count']),
      repostsCount: _parseInt(json['reposts_count']),
      savesCount: _parseInt(json['saves_count']),
      sharesCount: _parseInt(json['shares_count']),
      engagementRate: _parseDouble(json['engagement_rate']),
      dailyViews: dailyList,
      sourceBreakdown: sourceList,
      deviceBreakdown: deviceList,
      videoEngagement: VideoEngagement.fromJson(
        json['video_engagement'] as Map<String, dynamic>?,
      ),
      adMetrics: json['ad_metrics'] as Map<String, dynamic>?,
      ctaClicks: _parseInt(json['cta_clicks']),
      ctr: _parseDouble(json['ctr']),
    );
  }

  // ──── PARSING HELPERS ────

  static int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    if (value is Map) {
      if (value.containsKey('total')) return _parseInt(value['total']);
      if (value.containsKey('count')) return _parseInt(value['count']);
      int sum = 0;
      for (final entry in value.entries) {
        if (entry.key == 'total' || entry.key == 'count') continue;
        sum += _parseInt(entry.value);
      }
      return sum;
    }
    return 0;
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    if (value is Map) {
      if (value.containsKey('rate')) return _parseDouble(value['rate']);
      if (value.containsKey('percentage')) {
        return _parseDouble(value['percentage']);
      }
      if (value.containsKey('count')) return _parseDouble(value['count']);
      if (value.isNotEmpty) return _parseDouble(value.values.first);
    }
    return 0.0;
  }

  // ──── COMPUTED ────

  bool get hasSourceData => sourceBreakdown.isNotEmpty;
  bool get hasDeviceData => deviceBreakdown.isNotEmpty;
  bool get hasDailyData => dailyViews.isNotEmpty;
  bool get isAd => adMetrics != null;

  String get formattedTotalViews => _formatCount(totalViews);
  String get formattedUniqueViews => _formatCount(uniqueViews);
  String get formattedReactions => _formatCount(reactionsTotal);
  String get formattedComments => _formatCount(commentsCount);
  String get formattedReproduces => _formatCount(repostsCount);
  String get formattedSaves => _formatCount(savesCount);
  String get formattedReposts => _formatCount(repostsCount);
  String get formattedCtaClicks => _formatCount(ctaClicks);

  String get formattedEngagementRate => '${engagementRate.toStringAsFixed(1)}%';
  String get formattedCtr => '${ctr.toStringAsFixed(1)}%';

  String get formattedEngagement {
    final total = reactionsTotal + commentsCount + repostsCount + savesCount;
    return _formatCount(total);
  }

  String get formattedRepeatRate {
    if (totalViews <= 0 || uniqueViews <= 0) return '0%';
    final repeat = ((totalViews - uniqueViews) / totalViews * 100).clamp(
      0.0,
      100.0,
    );
    return '${repeat.toStringAsFixed(0)}%';
  }

  /// Views trend (mock calculation if not provided by backend)
  double get viewsTrend {
    // If not provided, we could calculate from dailyViews
    if (dailyViews.length < 2) return 0.0;
    // Compare last 7 days vs previous 7 days
    // This is just a placeholder logic, usually this comes from backend
    return 0.0;
  }

  String get trendLabel => 'vs last period';

  String get engagementQuality {
    if (engagementRate >= 5.0) return 'Excellent';
    if (engagementRate >= 3.0) return 'High';
    if (engagementRate >= 1.0) return 'Average';
    return 'Low';
  }

  String get engagementQualityColorHex {
    if (engagementRate >= 5.0) return '#4CAF50';
    if (engagementRate >= 3.0) return '#2196F3';
    if (engagementRate >= 1.0) return '#FFC107';
    return '#F44336';
  }

  static String _formatCount(int count) {
    if (count < 1000) return count.toString();
    if (count < 10000) {
      final formatted = (count / 1000).toStringAsFixed(1);
      return formatted.endsWith('.0')
          ? '${(count / 1000).floor()}K'
          : '${formatted}K';
    }
    if (count < 1000000) return '${(count / 1000).floor()}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }

  // ──── EMPTY ────

  static PostAnalytics empty(String postId) {
    return PostAnalytics(postId: postId);
  }
}

/// ════════════════════════════════════════════════════════════
/// STORY VIEWER ITEM
/// ════════════════════════════════════════════════════════════

class StoryViewer {
  final String viewerUserId;
  final String viewerUsername;
  final String? viewerDisplayName;
  final String? viewerProfileUrl;
  final DateTime viewedAt;
  final bool? isLiked;
  final bool isFollower;
  final bool isMutual;
  final int viewPercent;
  final int viewDurationSeconds;
  final bool completed;

  const StoryViewer({
    required this.viewerUserId,
    required this.viewerUsername,
    this.viewerDisplayName,
    this.viewerProfileUrl,
    required this.viewedAt,
    this.isLiked,
    this.isFollower = false,
    this.isMutual = false,
    this.viewPercent = 100,
    this.viewDurationSeconds = 0,
    this.completed = false,
  });

  factory StoryViewer.fromJson(Map<String, dynamic> json) {
    return StoryViewer(
      viewerUserId:
          json['user_id'] as String? ?? json['viewer_user_id'] as String? ?? '',
      viewerUsername:
          json['username'] as String? ??
          json['viewer_username'] as String? ??
          'Unknown',
      viewerDisplayName:
          json['display_name'] as String? ??
          json['viewer_display_name'] as String?,
      viewerProfileUrl:
          json['profile_url'] as String? ??
          json['viewer_profile_url'] as String?,
      viewedAt:
          DateTime.tryParse(json['viewed_at'] as String? ?? '') ??
          DateTime.now(),
      isLiked: json['is_liked'] as bool?,
      isFollower: json['is_follower'] as bool? ?? false,
      isMutual: json['is_mutual'] as bool? ?? false,
      viewPercent: (json['view_percent'] as num?)?.toInt() ?? 100,
      viewDurationSeconds:
          (json['view_duration_seconds'] as num?)?.toInt() ?? 0,
      completed: json['completed'] as bool? ?? false,
    );
  }

  String get timeAgo {
    final now = DateTime.now();
    final difference = now.difference(viewedAt);
    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h';
    } else {
      return '${difference.inDays}d';
    }
  }
}

class StoryViewersListModel {
  final String storyId;
  final List<StoryViewer> viewers;
  final int totalCount;
  final bool hasMore;
  final int offset;

  const StoryViewersListModel({
    required this.storyId,
    this.viewers = const [],
    this.totalCount = 0,
    this.hasMore = false,
    this.offset = 0,
  });

  factory StoryViewersListModel.fromJsonList(
    String storyId,
    List<dynamic> list, {
    int offset = 0,
    int limit = 50,
  }) {
    final viewers = list.map((e) => StoryViewer.fromJson(e)).toList();
    return StoryViewersListModel(
      storyId: storyId,
      viewers: viewers,
      totalCount: viewers.length, // approximate if not provided
      hasMore: viewers.length >= limit,
      offset: offset,
    );
  }

  StoryViewersListModel appendViewers(List<StoryViewer> newViewers) {
    return StoryViewersListModel(
      storyId: storyId,
      viewers: [...viewers, ...newViewers],
      totalCount: totalCount + newViewers.length,
      hasMore: newViewers.isNotEmpty,
      offset: offset + newViewers.length,
    );
  }

  String get formattedCount {
    if (totalCount < 1000) return totalCount.toString();
    return '${(totalCount / 1000).toStringAsFixed(1)}K';
  }

  String get viewerCountText {
    if (totalCount == 0) return 'No views yet';
    if (totalCount == 1) return '1 view';
    return '$totalCount views';
  }
}

/// ════════════════════════════════════════════════════════════
/// VIEW TRACKING LOCAL STATE
/// ════════════════════════════════════════════════════════════

class ViewTrackingState {
  final String postId;
  final bool isRecorded;
  final DateTime? recordedAt;
  final ViewSource source;
  final int durationSeconds;
  final int viewPercent;

  const ViewTrackingState({
    required this.postId,
    this.isRecorded = false,
    this.recordedAt,
    this.source = ViewSource.feed,
    this.durationSeconds = 0,
    this.viewPercent = 0,
  });

  bool get shouldRecord {
    if (!isRecorded) return true;
    final now = DateTime.now();
    // Allow re-recording views after 24 hours (example logic)
    // or just strict implementation: only once per day
    if (recordedAt == null) return true;
    return now.difference(recordedAt!).inHours >= 24;
  }

  ViewTrackingState updateProgress(int duration, int percent) {
    return ViewTrackingState(
      postId: postId,
      isRecorded: isRecorded,
      recordedAt: recordedAt,
      source: source,
      durationSeconds: duration,
      viewPercent: percent,
    );
  }
}

/// ════════════════════════════════════════════════════════════
/// 🚀 FUTURISTIC DUAL-PERSPECTIVE & AI TELEMETRY MODELS
/// ════════════════════════════════════════════════════════════

typedef PostViewerProfile = StoryViewer;

enum ViralityTier {
  hyperViral('Hyper-Viral', '⚡', '#FF007F'), // Neon magenta
  trending('Trending', '🔥', '#FF6D00'), // Neon amber/orange
  rising('Rising', '🚀', '#00F0FF'), // Cyberpunk cyan
  steady('Steady', '📈', '#00E676'), // Cyberpunk neon green
  normal('Normal', '👁️', '#90CAF9'); // Muted silver/blue

  final String label;
  final String emoji;
  final String hexColor;
  String get title => label;

  const ViralityTier(this.label, this.emoji, this.hexColor);

  static ViralityTier fromString(String? val) {
    if (val == null) return ViralityTier.normal;
    switch (val.toUpperCase()) {
      case 'HYPER_VIRAL':
        return ViralityTier.hyperViral;
      case 'TRENDING':
        return ViralityTier.trending;
      case 'RISING':
        return ViralityTier.rising;
      case 'STEADY':
        return ViralityTier.steady;
      default:
        return ViralityTier.normal;
    }
  }
}

class PublicTimelinePoint {
  final DateTime date;
  final int views;

  const PublicTimelinePoint({required this.date, required this.views});

  factory PublicTimelinePoint.fromJson(Map<String, dynamic> json) {
    return PublicTimelinePoint(
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      views: (json['views'] as num?)?.toInt() ?? 0,
    );
  }
}

class PublicPostTelemetry {
  final String postId;
  final int totalViews;
  final int uniqueViews;
  final int viewsToday;
  final int viewsYesterday;
  final int views7d;
  final int views30d;
  final double velocityPerHour;
  final double viralityScore;
  final ViralityTier viralityTier;
  final double averageCompletionPercent;
  final List<PublicTimelinePoint> timeline;
  final DateTime generatedAt;

  const PublicPostTelemetry({
    required this.postId,
    this.totalViews = 0,
    this.uniqueViews = 0,
    this.viewsToday = 0,
    this.viewsYesterday = 0,
    this.views7d = 0,
    this.views30d = 0,
    this.velocityPerHour = 0.0,
    this.viralityScore = 0.0,
    this.viralityTier = ViralityTier.normal,
    this.averageCompletionPercent = 0.0,
    this.timeline = const [],
    required this.generatedAt,
  });

  factory PublicPostTelemetry.fromJson(Map<String, dynamic> json) {
    final rawTimeline = json['timeline'] as List<dynamic>? ?? [];
    return PublicPostTelemetry(
      postId: json['post_id'] as String? ?? '',
      totalViews: (json['total_views'] as num?)?.toInt() ?? 0,
      uniqueViews: (json['unique_views'] as num?)?.toInt() ?? 0,
      viewsToday: (json['views_today'] as num?)?.toInt() ?? 0,
      viewsYesterday: (json['views_yesterday'] as num?)?.toInt() ?? 0,
      views7d: (json['views_7d'] as num?)?.toInt() ?? 0,
      views30d: (json['views_30d'] as num?)?.toInt() ?? 0,
      velocityPerHour: (json['velocity_per_hour'] as num?)?.toDouble() ?? 0.0,
      viralityScore: (json['virality_score'] as num?)?.toDouble() ?? 0.0,
      viralityTier: ViralityTier.fromString(json['virality_tier'] as String?),
      averageCompletionPercent:
          (json['average_completion_percent'] as num?)?.toDouble() ?? 0.0,
      timeline: rawTimeline
          .map((e) => PublicTimelinePoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      generatedAt:
          DateTime.tryParse(json['generated_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  factory PublicPostTelemetry.empty(String postId) {
    return PublicPostTelemetry(postId: postId, generatedAt: DateTime.now());
  }

  double get dayOverDayGrowthPercent {
    if (viewsYesterday == 0) {
      return viewsToday > 0 ? 100.0 : 0.0;
    }
    return ((viewsToday - viewsYesterday) / viewsYesterday) * 100.0;
  }

  double get growthPercentage {
    if (viewsYesterday == 0) return viewsToday > 0 ? 100.0 : 0.0;
    return ((viewsToday - viewsYesterday) / viewsYesterday) * 100.0;
  }

  String get formattedTotalViews => _formatCompact(totalViews);
  String get formattedUniqueViews => _formatCompact(uniqueViews);
  String get formattedViews7d => _formatCompact(views7d);
  String get formattedViews30d => _formatCompact(views30d);

  static String _formatCompact(int count) {
    if (count < 1000) return count.toString();
    if (count < 1000000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }
}

class RetentionPoint {
  final int secondOrBucket;
  final double retentionPercent; // 0..100
  final int dropOffCount;

  const RetentionPoint({
    required this.secondOrBucket,
    required this.retentionPercent,
    this.dropOffCount = 0,
  });
}

class NovaAiPostInsight {
  final double hookRetentionScore; // 0 - 100
  final String viralityDiagnosis;
  final String keyStrength;
  final String dropOffPointDescription;
  final List<String> actionableRecommendations;
  final String suggestedNextAction;
  final DateTime analyzedAt;

  const NovaAiPostInsight({
    required this.hookRetentionScore,
    required this.viralityDiagnosis,
    required this.keyStrength,
    required this.dropOffPointDescription,
    required this.actionableRecommendations,
    required this.suggestedNextAction,
    required this.analyzedAt,
  });

  factory NovaAiPostInsight.generate({
    required int totalViews,
    required int uniqueViews,
    required int reactionsCount,
    required int commentsCount,
    required int sharesCount,
    required double completionPercent,
    required double velocityPerHour,
  }) {
    double hookScore = 50.0;
    if (completionPercent >= 70) {
      hookScore += 35;
    } else if (completionPercent >= 40) {
      hookScore += 20;
    } else if (completionPercent > 0) {
      hookScore += (completionPercent * 0.4);
    }
    if (sharesCount > 5) hookScore += 15;
    hookScore = hookScore.clamp(10.0, 99.0);

    String diagnosis;
    String strength;
    String dropOff;
    final recommendations = <String>[];
    String nextAction;

    if (hookScore >= 80) {
      diagnosis =
          'Sensational Hook Retention! Your content is triggering high viral algorithmic signals.';
      strength =
          'Remarkable watch-through rate (${completionPercent.toStringAsFixed(1)}%) with exponential share velocity.';
      dropOff =
          'Minimal attrition: 85%+ audience remained through the key climax.';
      recommendations.add(
        'Pin a captivating comment asking followers for their opinion to spike discussion.',
      );
      recommendations.add(
        'Cross-promote this post into your Community Channel or Story immediately.',
      );
      recommendations.add(
        'Plan a Part 2 or follow-up reel while the engagement loop is active.',
      );
      nextAction = 'Share to Story with interactive Question sticker';
    } else if (hookScore >= 50) {
      diagnosis =
          'Steady Engagement with High Potential. The foundation is solid but retention can be optimized.';
      strength =
          'Strong initial clicks from feed with consistent reaction volume ($reactionsCount reactions).';
      dropOff =
          'Pacing slight dip around 30% watch time. Audiences seek faster payoff.';
      recommendations.add(
        'Trim introductory pauses in future reels to capture the first 2 seconds.',
      );
      recommendations.add(
        'Incorporate bold motion captions to hold eyes during sound-off scrolling.',
      );
      recommendations.add(
        'Engage and reply to every top comment to double comment thread activity.',
      );
      nextAction = 'Reply to top commenters to boost algorithmic heat';
    } else {
      diagnosis =
          'Emerging Post Velocity. Optimize discovery keywords and hook pacing.';
      strength =
          'Clean distribution footprint across $uniqueViews distinct viewers.';
      dropOff =
          'Noticeable drop-off in early frames. The visual or audio hook needs stronger intrigue.';
      recommendations.add(
        'Experiment with a high-contrast visual or curiosity-inducing question in frame 1.',
      );
      recommendations.add(
        'Include 3-5 niche academic/creative hashtags to hone discoverability.',
      );
      recommendations.add(
        'Publish at peak active student hours (6 PM - 9 PM) for maximum initial boost.',
      );
      nextAction = 'Update post caption with trending topic keywords';
    }

    return NovaAiPostInsight(
      hookRetentionScore: hookScore,
      viralityDiagnosis: diagnosis,
      keyStrength: strength,
      dropOffPointDescription: dropOff,
      actionableRecommendations: recommendations,
      suggestedNextAction: nextAction,
      analyzedAt: DateTime.now(),
    );
  }
}

// ============================================================
// PROFILE & CREATOR STUDIO TELEMETRY MODELS
// ============================================================

/// Summary of top performing content for profile analytics
class TopPostSummary {
  final String postId;
  final String postType; // 'post', 'reel', 'story'
  final String caption;
  final int viewsCount;
  final int reactionsCount;
  final int commentsCount;
  final int sharesCount;
  final DateTime createdAt;
  final String? firstMediaUrl;

  const TopPostSummary({
    required this.postId,
    required this.postType,
    required this.caption,
    required this.viewsCount,
    required this.reactionsCount,
    required this.commentsCount,
    required this.sharesCount,
    required this.createdAt,
    this.firstMediaUrl,
  });

  bool get isReel => postType.toLowerCase() == 'reel';
  bool get isStory => postType.toLowerCase() == 'story';
}

/// Profile-level content analytics data supporting both Creator Studio & Public Pulse
class ProfileAnalyticsData {
  final String userId;
  final String userName;
  final int totalViews;
  final int totalPosts;
  final int totalReels;
  final int totalStories;
  final int totalReactions;
  final int totalComments;
  final int totalShares;
  final int totalSaves;
  final int reelsViews;
  final int postsViews;
  final int storiesViews;
  final double avgEngagementRate;
  final double viralityScore;
  final ViralityTier viralityTier;
  final int viewsToday;
  final int viewsYesterday;
  final int views7d;
  final int views30d;
  final double velocityPerHour;
  final Map<ViewSource, int> viewsBySource;
  final Map<DeviceType, int> viewsByDevice;
  final List<PublicTimelinePoint> viewsTimeline;
  final List<TopPostSummary> topContent;
  final DateTime generatedAt;

  const ProfileAnalyticsData({
    required this.userId,
    required this.userName,
    required this.totalViews,
    required this.totalPosts,
    required this.totalReels,
    required this.totalStories,
    required this.totalReactions,
    required this.totalComments,
    required this.totalShares,
    required this.totalSaves,
    required this.reelsViews,
    required this.postsViews,
    required this.storiesViews,
    required this.avgEngagementRate,
    required this.viralityScore,
    required this.viralityTier,
    required this.viewsToday,
    required this.viewsYesterday,
    required this.views7d,
    required this.views30d,
    required this.velocityPerHour,
    required this.viewsBySource,
    required this.viewsByDevice,
    required this.viewsTimeline,
    required this.topContent,
    required this.generatedAt,
  });

  factory ProfileAnalyticsData.empty(String userId, [String? userName]) =>
      ProfileAnalyticsData(
        userId: userId,
        userName: userName ?? 'Creator',
        totalViews: 0,
        totalPosts: 0,
        totalReels: 0,
        totalStories: 0,
        totalReactions: 0,
        totalComments: 0,
        totalShares: 0,
        totalSaves: 0,
        reelsViews: 0,
        postsViews: 0,
        storiesViews: 0,
        avgEngagementRate: 0.0,
        viralityScore: 0.0,
        viralityTier: ViralityTier.normal,
        viewsToday: 0,
        viewsYesterday: 0,
        views7d: 0,
        views30d: 0,
        velocityPerHour: 0.0,
        viewsBySource: const {},
        viewsByDevice: const {},
        viewsTimeline: const [],
        topContent: const [],
        generatedAt: DateTime.now(),
      );

  String get formattedTotalViews => _formatCompact(totalViews);
  String get formattedTotalReactions => _formatCompact(totalReactions);
  String get formattedTotalComments => _formatCompact(totalComments);
  String get formattedReelsViews => _formatCompact(reelsViews);
  String get formattedPostsViews => _formatCompact(postsViews);
  String get formattedViews7d => _formatCompact(views7d);
  String get formattedViews30d => _formatCompact(views30d);

  double get growthPercentage => dayOverDayGrowth;

  double get dayOverDayGrowth {
    if (viewsYesterday == 0) return viewsToday > 0 ? 100.0 : 0.0;
    return (((viewsToday - viewsYesterday) / viewsYesterday) * 100.0).clamp(
      -100.0,
      999.0,
    );
  }

  static String _formatCompact(int count) {
    if (count < 1000) return count.toString();
    if (count < 1000000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }
}

/// Nova AI Social & View Model Intelligence Audit for Profile & Creator Studio
class NovaProfileAiInsight {
  final int creatorHealthScore; // 0 - 100
  final String viralityTrajectory;
  final String executiveSummary;
  final String keyStrength;
  final String growthGap;
  final String goldenHourToPost;
  final List<String> actionableHacks;
  final String benchmarkRating;
  final String communitySpotlight;
  final List<String> audienceVibeTags;
  final DateTime generatedAt;

  String get summary => executiveSummary;
  String get keyTakeaway => viralityTrajectory;
  List<String> get strengths => [keyStrength, ...audienceVibeTags];
  List<String> get growthOpportunities => [
    growthGap,
    if (goldenHourToPost.isNotEmpty)
      'Optimal posting window: $goldenHourToPost',
  ];
  String get suggestedNextAction => actionableHacks.isNotEmpty
      ? actionableHacks.first
      : 'Continue publishing during peak audience hours.';

  const NovaProfileAiInsight({
    required this.creatorHealthScore,
    required this.viralityTrajectory,
    required this.executiveSummary,
    required this.keyStrength,
    required this.growthGap,
    required this.goldenHourToPost,
    required this.actionableHacks,
    required this.benchmarkRating,
    required this.communitySpotlight,
    required this.audienceVibeTags,
    required this.generatedAt,
  });
}
