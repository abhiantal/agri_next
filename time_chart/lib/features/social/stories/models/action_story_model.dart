// ============================================================
// FILE: lib/features/social/stories/models/action_story_model.dart
// PURPOSE: Proof-of-Action Stories Model (24-hour disappearing life updates, task wins, goals)
// ============================================================

import 'dart:convert';

enum StoryType {
  taskMilestone, // Completed Day/Weekly task with proof
  goalProgress, // Milestone reached on Long Goal
  quickMoment, // Photo/Video life snapshot
  motivation, // Nova AI daily thought or reflection
}

class ActionStoryItem {
  final String id;
  final String userId;
  final StoryType type;
  final String mediaUrl;
  final String? caption;
  final String? taskTitle;
  final int? completionPercentage;
  final int durationSeconds;
  final int viewsCount;
  final int cheersCount;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool isViewed;

  const ActionStoryItem({
    required this.id,
    this.userId = '',
    required this.type,
    required this.mediaUrl,
    this.caption,
    this.taskTitle,
    this.completionPercentage,
    this.durationSeconds = 5,
    this.viewsCount = 0,
    this.cheersCount = 0,
    this.metadata = const {},
    required this.createdAt,
    this.expiresAt,
    this.isViewed = false,
  });

  Duration get duration =>
      Duration(seconds: durationSeconds > 0 ? durationSeconds : 5);

  bool get isExpired {
    final nowUtc = DateTime.now().toUtc();
    if (expiresAt != null) {
      return nowUtc.isAfter(expiresAt!.toUtc());
    }
    return nowUtc.difference(createdAt.toUtc()).inHours >= 24;
  }

  ActionStoryItem copyWith({
    String? id,
    String? userId,
    StoryType? type,
    String? mediaUrl,
    String? caption,
    String? taskTitle,
    int? completionPercentage,
    int? durationSeconds,
    int? viewsCount,
    int? cheersCount,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    DateTime? expiresAt,
    bool? isViewed,
  }) {
    return ActionStoryItem(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      type: type ?? this.type,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      caption: caption ?? this.caption,
      taskTitle: taskTitle ?? this.taskTitle,
      completionPercentage: completionPercentage ?? this.completionPercentage,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      viewsCount: viewsCount ?? this.viewsCount,
      cheersCount: cheersCount ?? this.cheersCount,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      isViewed: isViewed ?? this.isViewed,
    );
  }

  Map<String, dynamic> toRow() => {
    'id': id,
    'user_id': userId,
    'type': type.name,
    'media_url': mediaUrl,
    'caption': caption,
    'task_title': taskTitle,
    'completion_percentage': completionPercentage,
    'duration_seconds': durationSeconds,
    'views_count': viewsCount,
    'cheers_count': cheersCount,
    'metadata': jsonEncode(metadata),
    'created_at': createdAt.toUtc().toIso8601String(),
    'expires_at': (expiresAt ?? createdAt.add(const Duration(hours: 24)))
        .toUtc()
        .toIso8601String(),
  };

  Map<String, dynamic> toSupabaseMap() => {
    'id': id,
    'user_id': userId,
    'type': type.name,
    'media_url': mediaUrl,
    'caption': caption,
    'task_title': taskTitle,
    'completion_percentage': completionPercentage,
    'duration_seconds': durationSeconds,
    'views_count': viewsCount,
    'cheers_count': cheersCount,
    'metadata': metadata,
    'created_at': createdAt.toUtc().toIso8601String(),
    'expires_at': (expiresAt ?? createdAt.add(const Duration(hours: 24)))
        .toUtc()
        .toIso8601String(),
  };

  factory ActionStoryItem.fromJson(Map<String, dynamic> json) {
    dynamic rawMeta = json['metadata'];
    Map<String, dynamic> parsedMeta = {};
    if (rawMeta is String && rawMeta.isNotEmpty) {
      try {
        parsedMeta = Map<String, dynamic>.from(jsonDecode(rawMeta));
      } catch (_) {}
    } else if (rawMeta is Map) {
      parsedMeta = Map<String, dynamic>.from(rawMeta);
    }

    final isViewedRaw = json['is_viewed'];
    final isViewed =
        isViewedRaw == 1 || isViewedRaw == true || isViewedRaw == 'true';

    // Support both direct media_url and posts table media JSON array
    String mediaUrl = json['media_url']?.toString() ?? '';
    if (mediaUrl.isEmpty && json['media'] != null) {
      dynamic rawMedia = json['media'];
      if (rawMedia is String && rawMedia.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawMedia);
          if (decoded is List && decoded.isNotEmpty) {
            mediaUrl = decoded.first['url']?.toString() ?? '';
          }
        } catch (_) {}
      } else if (rawMedia is List && rawMedia.isNotEmpty) {
        mediaUrl = rawMedia.first['url']?.toString() ?? '';
      }
    }

    // Support article_data metadata from posts
    dynamic rawArticle = json['article_data'];
    if (rawArticle != null) {
      if (rawArticle is String && rawArticle.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawArticle);
          if (decoded is Map) {
            parsedMeta.addAll(Map<String, dynamic>.from(decoded));
          }
        } catch (_) {}
      } else if (rawArticle is Map) {
        parsedMeta.addAll(Map<String, dynamic>.from(rawArticle));
      }
    }

    // Parse cheers from reactions_count if present
    int cheers = (json['cheers_count'] as num?)?.toInt() ?? 0;
    if (cheers == 0 && json['reactions_count'] != null) {
      dynamic rawReactions = json['reactions_count'];
      if (rawReactions is String && rawReactions.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawReactions);
          if (decoded is Map) cheers = (decoded['total'] as num?)?.toInt() ?? 0;
        } catch (_) {}
      } else if (rawReactions is Map) {
        cheers = (rawReactions['total'] as num?)?.toInt() ?? 0;
      }
    }

    final createdAt = _parseDateTime(json['created_at']);
    final expiresAt = json['expires_at'] != null
        ? _parseDateTime(json['expires_at'])
        : createdAt.add(const Duration(hours: 24));

    return ActionStoryItem(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      type: StoryType.values.firstWhere(
        (e) => e.name == (json['type'] ?? parsedMeta['story_type']),
        orElse: () => StoryType.quickMoment,
      ),
      mediaUrl: mediaUrl,
      caption: json['caption']?.toString(),
      taskTitle:
          json['task_title']?.toString() ??
          parsedMeta['task_title']?.toString(),
      completionPercentage:
          (json['completion_percentage'] as num?)?.toInt() ??
          (parsedMeta['completion_percentage'] as num?)?.toInt(),
      durationSeconds:
          (json['duration_seconds'] as num?)?.toInt() ??
          (parsedMeta['duration_seconds'] as num?)?.toInt() ??
          5,
      viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
      cheersCount: cheers,
      metadata: parsedMeta,
      createdAt: createdAt,
      expiresAt: expiresAt,
      isViewed: isViewed,
    );
  }

  static DateTime _parseDateTime(dynamic raw) {
    if (raw == null) return DateTime.now().toUtc();
    if (raw is DateTime) return raw.toUtc();
    String str = raw.toString().trim();
    if (str.isEmpty) return DateTime.now().toUtc();
    if (RegExp(r'[+-]\d{2}$').hasMatch(str)) {
      str = '$str:00';
    }
    final parsed =
        DateTime.tryParse(str) ?? DateTime.tryParse(str.replaceAll(' ', 'T'));
    return parsed?.toUtc() ?? DateTime.now().toUtc();
  }

  factory ActionStoryItem.fromPostRow(Map<String, dynamic> row, bool isViewed) {
    return ActionStoryItem.fromJson({...row, 'is_viewed': isViewed});
  }

  Map<String, dynamic> toPostRow() {
    final isVideo =
        mediaUrl.toLowerCase().endsWith('.mp4') ||
        mediaUrl.toLowerCase().endsWith('.mov') ||
        mediaUrl.toLowerCase().endsWith('.avi');

    final mediaItem = {
      'id': '',
      'url': mediaUrl,
      'type': isVideo ? 'video' : 'image',
      'thumbnail': null,
    };

    final articleData = {
      'story_type': type.name,
      'duration_seconds': durationSeconds,
      if (taskTitle != null) 'task_title': taskTitle,
      if (completionPercentage != null)
        'completion_percentage': completionPercentage,
      ...metadata,
    };

    return {
      'id': id,
      'user_id': userId,
      'post_type': 'story',
      'caption': caption,
      'media': jsonEncode([mediaItem]),
      'media_count': 1,
      'article_data': jsonEncode(articleData),
      'visibility': 'public',
      'views_count': viewsCount,
      'reactions_count': jsonEncode({'total': cheersCount}),
      'created_at': createdAt.toUtc().toIso8601String(),
      'published_at': createdAt.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'type': type.name,
    'media_url': mediaUrl,
    'caption': caption,
    'task_title': taskTitle,
    'completion_percentage': completionPercentage,
    'duration_seconds': durationSeconds,
    'views_count': viewsCount,
    'cheers_count': cheersCount,
    'metadata': metadata,
    'created_at': createdAt.toIso8601String(),
    'expires_at': expiresAt?.toIso8601String(),
    'is_viewed': isViewed,
  };
}

class UserStoryGroup {
  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final bool isCurrentUser;
  final List<ActionStoryItem> stories;

  const UserStoryGroup({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.isCurrentUser = false,
    required this.stories,
  });

  bool get hasUnseenStories => stories.any((s) => !s.isViewed);
}
