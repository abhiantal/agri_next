import 'dart:convert';
import 'package:time_chart/media_utility/universal_media_service.dart';

// Simplified but fully compatible PostModel.dart

class PostModel {
  final String id;
  final String userId;
  final String? username;
  final String? displayName;
  final String? profileUrl;
  final PostType postType;
  final String? caption;
  final PostMediaList media;

  /// Resolves the storage bucket based on media path or postType/sourceType
  MediaBucket get mediaBucket {
    // If the post has media items with explicit bucket indicators in their URL, prioritize that
    if (media.isNotEmpty) {
      for (final m in media.items) {
        final url = m.url;
        for (final b in MediaBucket.values) {
          if (url.contains('/${b.bucketName}/') ||
              url.startsWith('${b.bucketName}/')) {
            return b;
          }
        }
      }
    }

    final effectiveType = sourceType ?? postType.name;
    switch (effectiveType) {
      case 'day_task':
        return MediaBucket.dailyTaskMedia;
      case 'weekly_task':
        return MediaBucket.weeklyTaskMedia;
      case 'long_goal':
        return MediaBucket.longGoalsMedia;
      case 'bucket_model':
        return MediaBucket.bucketMedia;
      case 'diary_entry':
        return MediaBucket.diaryMedia;
      default:
        switch (postType) {
          case PostType.day_task:
            return MediaBucket.dailyTaskMedia;
          case PostType.weekly_task:
            return MediaBucket.weeklyTaskMedia;
          case PostType.long_goal:
            return MediaBucket.longGoalsMedia;
          case PostType.bucket_model:
            return MediaBucket.bucketMedia;
          case PostType.diary_entry:
            return MediaBucket.diaryMedia;
          default:
            return MediaBucket.socialMedia;
        }
    }
  }

  // Interactions
  final int likesCount;
  final Map<String, dynamic>? reactionsCountRaw;
  final int commentsCount;
  final int viewsCount;
  final int repostsCount;
  final int savesCount;
  final int sharesCount;
  final bool hasReacted;
  final String? userReaction;
  final bool hasSaved;
  final bool hasReposted;
  final bool allowReposts;
  final String? repostId;
  final String? repostedByUserId;
  final String? repostedByUsername;
  final String? repostedByDisplayName;
  final String? repostedByProfileUrl;
  final String? repostQuote;
  final DateTime? repostedAt;

  // Original Author Metadata (Preserved for Reposts & Attribution)
  final String? originalAuthorUserId;
  final String? originalAuthorUsername;
  final String? originalAuthorDisplayName;
  final String? originalAuthorProfileUrl;

  // Source / Shared
  final String? sourceId;
  final String? sourceType;

  final DateTime publishedAt;

  final PollData? pollData;
  final ArticleData? articleData;
  final PostVisibility visibility;
  final AdData? adData;
  final bool includeCalendar;
  final bool includeGallery;
  final Map<String, dynamic>? sourceData;

  // COMPATIBILITY PLACEHOLDERS
  bool get isDeleted => false;
  String? get originalPostId => null;
  List<String> get hashtags => [];
  List<String> get mentionedUsernames => [];
  bool get hasReelAudio => false;
  bool get hasLinkPreview => false;
  int get durationSeconds => 0;

  bool get allowComments => true;
  bool get allowReactions => true;
  bool get allowSaves => true;
  final bool isPinned;

  /// Whether the advertisement's boost duration has finished
  bool get isAdExpired =>
      postType == PostType.advertisement && (adData?.isExpired ?? false);

  /// Automatically converts expired advertisements into private posts without deleting
  PostVisibility get effectiveVisibility =>
      isAdExpired ? PostVisibility.private : visibility;

  /// Whether this post card represents a reposted item
  bool get isRepost =>
      (repostedByUserId != null && repostedByUserId!.isNotEmpty) ||
      (repostedByUsername != null && repostedByUsername!.isNotEmpty) ||
      (repostId != null && repostId!.isNotEmpty);

  /// Helper to check if a specific user is the original creator or the reposter
  bool isOwnedOrRepostedBy(String? currentUserId) {
    if (currentUserId == null || currentUserId.isEmpty) return false;
    if (userId == currentUserId) return true;
    if (repostedByUserId == currentUserId) return true;
    if (originalAuthorUserId == currentUserId) return true;
    return false;
  }

  PostModel({
    required this.id,
    required this.userId,
    this.username,
    this.displayName,
    this.profileUrl,
    required this.postType,
    this.caption,
    required this.media,
    this.likesCount = 0,
    this.reactionsCountRaw,
    this.commentsCount = 0,
    this.viewsCount = 0,
    this.repostsCount = 0,
    this.savesCount = 0,
    this.sharesCount = 0,
    this.hasReacted = false,
    this.userReaction,
    this.hasSaved = false,
    this.hasReposted = false,
    this.allowReposts = true,
    this.repostId,
    this.repostedByUserId,
    this.repostedByUsername,
    this.repostedByDisplayName,
    this.repostedByProfileUrl,
    this.repostQuote,
    this.repostedAt,
    this.originalAuthorUserId,
    this.originalAuthorUsername,
    this.originalAuthorDisplayName,
    this.originalAuthorProfileUrl,
    this.sourceId,
    this.sourceType,
    required this.publishedAt,
    this.pollData,
    this.articleData,
    this.visibility = PostVisibility.public,
    this.adData,
    this.includeCalendar = false,
    this.includeGallery = false,
    this.sourceData,
    this.isPinned = false,
  });

  PostModel copyWith({
    String? id,
    String? userId,
    String? username,
    String? displayName,
    String? profileUrl,
    PostType? postType,
    String? caption,
    PostMediaList? media,
    int? likesCount,
    Map<String, dynamic>? reactionsCountRaw,
    int? commentsCount,
    int? viewsCount,
    int? repostsCount,
    int? savesCount,
    int? sharesCount,
    bool? hasReacted,
    String? userReaction,
    bool? hasSaved,
    bool? hasReposted,
    bool? allowReposts,
    String? repostId,
    String? repostedByUserId,
    String? repostedByUsername,
    String? repostedByDisplayName,
    String? repostedByProfileUrl,
    String? repostQuote,
    DateTime? repostedAt,
    String? originalAuthorUserId,
    String? originalAuthorUsername,
    String? originalAuthorDisplayName,
    String? originalAuthorProfileUrl,
    String? sourceId,
    String? sourceType,
    DateTime? publishedAt,
    PollData? pollData,
    ArticleData? articleData,
    PostVisibility? visibility,
    AdData? adData,
    bool? includeCalendar,
    bool? includeGallery,
    Map<String, dynamic>? sourceData,
    bool? isPinned,
  }) {
    return PostModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      profileUrl: profileUrl ?? this.profileUrl,
      postType: postType ?? this.postType,
      caption: caption ?? this.caption,
      media: media ?? this.media,
      likesCount: likesCount ?? this.likesCount,
      reactionsCountRaw: reactionsCountRaw ?? this.reactionsCountRaw,
      commentsCount: commentsCount ?? this.commentsCount,
      viewsCount: viewsCount ?? this.viewsCount,
      repostsCount: repostsCount ?? this.repostsCount,
      savesCount: savesCount ?? this.savesCount,
      sharesCount: sharesCount ?? this.sharesCount,
      hasReacted: hasReacted ?? this.hasReacted,
      userReaction: userReaction ?? this.userReaction,
      hasSaved: hasSaved ?? this.hasSaved,
      hasReposted: hasReposted ?? this.hasReposted,
      allowReposts: allowReposts ?? this.allowReposts,
      repostId: repostId ?? this.repostId,
      repostedByUserId: repostedByUserId ?? this.repostedByUserId,
      repostedByUsername: repostedByUsername ?? this.repostedByUsername,
      repostedByDisplayName:
          repostedByDisplayName ?? this.repostedByDisplayName,
      repostedByProfileUrl: repostedByProfileUrl ?? this.repostedByProfileUrl,
      repostQuote: repostQuote ?? this.repostQuote,
      repostedAt: repostedAt ?? this.repostedAt,
      originalAuthorUserId: originalAuthorUserId ?? this.originalAuthorUserId,
      originalAuthorUsername:
          originalAuthorUsername ?? this.originalAuthorUsername,
      originalAuthorDisplayName:
          originalAuthorDisplayName ?? this.originalAuthorDisplayName,
      originalAuthorProfileUrl:
          originalAuthorProfileUrl ?? this.originalAuthorProfileUrl,
      sourceId: sourceId ?? this.sourceId,
      sourceType: sourceType ?? this.sourceType,
      publishedAt: publishedAt ?? this.publishedAt,
      pollData: pollData ?? this.pollData,
      articleData: articleData ?? this.articleData,
      visibility: visibility ?? this.visibility,
      adData: adData ?? this.adData,
      includeCalendar: includeCalendar ?? this.includeCalendar,
      includeGallery: includeGallery ?? this.includeGallery,
      sourceData: sourceData ?? this.sourceData,
      isPinned: isPinned ?? this.isPinned,
    );
  }

  static bool _asBool(dynamic val, [bool defaultValue = false]) {
    if (val == null) return defaultValue;
    if (val is bool) return val;
    if (val is num) return val == 1;
    if (val is String) {
      final s = val.toLowerCase().trim();
      return s == 'true' || s == '1' || s == 't';
    }
    return defaultValue;
  }

  static Map<String, dynamic>? _decodeJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  factory PostModel.fromJson(Map<String, dynamic> json) {
    final reactionsRaw = _parseJsonbRaw(json['reactions_count']);
    final reactions = reactionsRaw is Map<String, dynamic>
        ? reactionsRaw
        : (reactionsRaw is Map
              ? Map<String, dynamic>.from(reactionsRaw)
              : <String, dynamic>{});

    final pollMap = _decodeJsonMap(json['poll_data']);
    final articleMap = _decodeJsonMap(json['article_data']);
    final adDataMap = _decodeJsonMap(json['ad_data']);
    final sourceDataMap = _decodeJsonMap(json['source_data']);

    final rawPostType = _parsePostType(json['post_type']);
    final mediaList = PostMediaList.fromJson(json['media']);

    return PostModel(
      id: json['id'] ?? json['post_id'] ?? '',
      userId: json['user_id'] ?? '',
      username:
          json['username'] ??
          json['user_profiles']?['username'] ??
          'Unknown User',
      displayName:
          json['display_name'] ?? json['user_profiles']?['display_name'],
      profileUrl: json['profile_url'] ?? json['user_profiles']?['profile_url'],
      postType: rawPostType,
      caption: json['caption'] ?? json['content_text'],
      media: mediaList,
      likesCount:
          (reactions['total'] as num?)?.toInt() ??
          (json['likes_count'] as num?)?.toInt() ??
          0,
      reactionsCountRaw: reactions,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
      repostsCount: (json['reposts_count'] as num?)?.toInt() ?? 0,
      savesCount:
          (json['saves_count'] as num?)?.toInt() ??
          (_asBool(json['has_saved']) ? 1 : 0),
      sharesCount: (json['shares_count'] as num?)?.toInt() ?? 0,
      hasReacted: _asBool(json['has_reacted']),
      userReaction: json['user_reaction'],
      hasSaved: _asBool(json['has_saved']),
      hasReposted: _asBool(json['has_reposted']),
      allowReposts: json['allow_reposts'] != null
          ? _asBool(json['allow_reposts'])
          : true,
      repostId: json['repost_id'] as String?,
      repostedByUserId: json['reposted_by_user_id'] as String?,
      repostedByUsername: json['reposted_by_username'] as String?,
      repostedByDisplayName: json['reposted_by_display_name'] as String?,
      repostedByProfileUrl: json['reposted_by_profile_url'] as String?,
      repostQuote: json['repost_quote'] as String?,
      repostedAt: json['reposted_at'] != null
          ? _parseDateTime(json['reposted_at'])
          : null,
      originalAuthorUserId: json['original_author_user_id'] as String?,
      originalAuthorUsername: json['original_author_username'] as String?,
      originalAuthorDisplayName:
          json['original_author_display_name'] as String?,
      originalAuthorProfileUrl: json['original_author_profile_url'] as String?,
      sourceId: json['source_id'],
      sourceType: json['source_type'] as String?,
      publishedAt: _parseDateTime(json['published_at']),
      pollData: pollMap != null ? PollData.fromJson(pollMap) : null,
      articleData: articleMap != null ? ArticleData.fromJson(articleMap) : null,
      visibility: _parseVisibility(json['visibility']),
      adData: adDataMap != null ? AdData.fromJson(adDataMap) : null,
      includeCalendar: _asBool(json['include_calendar']),
      includeGallery: _asBool(json['include_gallery']),
      sourceData: sourceDataMap,
      isPinned: _asBool(json['is_pinned']),
    );
  }

  static DateTime _parseDateTime(dynamic val) {
    if (val == null) return DateTime.now();
    if (val is DateTime) return val;
    String s = val.toString();
    if (s.isEmpty) return DateTime.now();

    // Handle space between date and time (standard in some DBs)
    if (s.contains(' ') && !s.contains('T')) {
      s = s.replaceFirst(' ', 'T');
    }

    // Ensure it's treated as UTC if no offset exists (standard for our DB)
    if (!s.contains('Z') && !s.contains('+') && !s.contains('-')) {
      s += 'Z';
    }
    return DateTime.tryParse(s)?.toLocal() ?? DateTime.now();
  }

  static PostType _parsePostType(dynamic type) {
    if (type == null) return PostType.article;
    final t = type.toString().toLowerCase().trim();
    if (t == 'reel') return PostType.reel;
    if (t == 'story') return PostType.story;
    if (t == 'text') return PostType.article;

    return PostType.values.firstWhere(
      (e) => e.name.toLowerCase() == t,
      orElse: () => PostType.article,
    );
  }

  static PostVisibility _parseVisibility(dynamic val) {
    if (val == null) return PostVisibility.public;
    final s = val.toString().toLowerCase();
    return PostVisibility.values.firstWhere(
      (e) => e.name == s,
      orElse: () => PostVisibility.public,
    );
  }

  // UI Helpers
  String get timeAgo {
    final duration = DateTime.now().difference(publishedAt);
    if (duration.inMinutes < 1) return 'now';
    if (duration.inHours < 1) return '${duration.inMinutes}m';
    if (duration.inDays < 1) return '${duration.inHours}h';
    return '${duration.inDays}d';
  }

  bool get hasMedia => media.isNotEmpty;
  bool get hasVideo => media.any((m) => m.isVideo);
  bool get isReel =>
      postType == PostType.reel ||
      (media.isNotEmpty && media.first.type == 'reel');
  bool get isStory =>
      postType == PostType.story ||
      (media.isNotEmpty && media.first.type == 'story');
  bool get isShared => [
    PostType.day_task,
    PostType.weekly_task,
    PostType.long_goal,
    PostType.bucket_model,
    PostType.diary_entry,
    PostType.article,
  ].contains(postType);
  bool get isBGDW => [
    PostType.day_task,
    PostType.weekly_task,
    PostType.long_goal,
    PostType.bucket_model,
    PostType.diary_entry,
  ].contains(postType);

  /// Whether this post counts against daily subscription post quotas.
  /// Standard social feed posts (media, article, poll, reel, repost, ad) count towards quota;
  /// shared BGDW posts and ephemeral 24-hour stories are completely exempt.
  bool get isCountedInDailyQuota => !isBGDW && !isStory;
  String? get firstImageUrl => media.isNotEmpty ? media.first.url : null;
  bool get isLive => false;
  PostMetrics get metrics => PostMetrics(
    views: viewsCount,
    likesCount: likesCount,
    savesCount: savesCount,
    impressions: viewsCount,
    commentsCount: commentsCount,
    sharesCount: sharesCount,
  );
  PostReactionsCount get reactionsCount =>
      PostReactionsCount(total: likesCount);
  Content get content => Content(text: caption ?? '', media: media);
  bool get isEdited => false;
  bool get isSponsored => adData != null && !isAdExpired;
  bool get isArticle => postType == PostType.article;
  bool get isVerified => false;
  DateTime get createdAt => publishedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'username': username,
    'display_name': displayName,
    'profile_url': profileUrl,
    'post_type': postType.name,
    'caption': caption,
    'media': media.toJson(),
    'reactions_count': reactionsCountRaw,
    'comments_count': commentsCount,
    'views_count': viewsCount,
    'reposts_count': repostsCount,
    'saves_count': savesCount,
    'shares_count': sharesCount,
    'has_reacted': hasReacted,
    'user_reaction': userReaction,
    'has_saved': hasSaved,
    'has_reposted': hasReposted,
    'allow_reposts': allowReposts ? 1 : 0,
    'repost_id': repostId,
    'reposted_by_user_id': repostedByUserId,
    'reposted_by_username': repostedByUsername,
    'reposted_by_display_name': repostedByDisplayName,
    'reposted_by_profile_url': repostedByProfileUrl,
    'repost_quote': repostQuote,
    'reposted_at': repostedAt?.toUtc().toIso8601String(),
    'original_author_user_id': originalAuthorUserId,
    'original_author_username': originalAuthorUsername,
    'original_author_display_name': originalAuthorDisplayName,
    'original_author_profile_url': originalAuthorProfileUrl,
    'source_id': sourceId,
    'source_type': sourceType,
    'published_at': publishedAt.toUtc().toIso8601String(),
    'poll_data': pollData?.toJson(),
    'article_data': articleData?.toJson(),
    'visibility': visibility.name,
    'ad_data': adData?.toJson(),
    'include_calendar': includeCalendar ? 1 : 0,
    'include_gallery': includeGallery ? 1 : 0,
    'is_pinned': isPinned ? 1 : 0,
  };

  /// Returns a clean, minimal snapshot containing only the relevant post data
  /// for sharing in chats, stripping ephemeral viewer states (user_reaction, has_reacted, has_saved)
  /// and internal sync flags (include_calendar, include_gallery).
  Map<String, dynamic> toShareSnapshot() {
    final map = <String, dynamic>{
      'id': id,
      'user_id': userId,
      'username': username,
      'display_name': displayName,
      'profile_url': profileUrl,
      'post_type': postType.name,
      'caption': caption,
      'media': media.toJson(),
      'reactions_count': reactionsCountRaw,
      'comments_count': commentsCount,
      'views_count': viewsCount,
      'reposts_count': repostsCount,
      'published_at': publishedAt.toUtc().toIso8601String(),
      'visibility': visibility.name,
    };
    if (sourceId != null && sourceId!.isNotEmpty) {
      map['source_id'] = sourceId;
    }
    if (sourceType != null && sourceType!.isNotEmpty) {
      map['source_type'] = sourceType;
    }
    if (pollData != null) {
      map['poll_data'] = pollData!.toJson();
    }
    if (articleData != null) {
      map['article_data'] = articleData!.toJson();
    }
    return map;
  }
}

// ignore_for_file: constant_identifier_names
enum PostType {
  // Names are intentionally snake_case — they are serialized directly via
  // PostTypeExtension.name and must match backend DB column/API values.
  day_task,
  weekly_task,
  long_goal,
  bucket_model,
  diary_entry,
  advertisement,
  article,
  video,
  image,
  poll,
  audio,
  reel,
  story;

  /// Backwards compatibility alias for legacy text post references
  static const PostType text = PostType.article;
}

enum PostVisibility { public, followers, following, private }

enum PostStatus { draft, published, scheduled, archived }

extension PostTypeExtension on PostType {
  String get name => toString().split('.').last;

  /// Whether this post type is a BGDW (Bucket, Goal, Day-Task, Week-Task, Diary) post.
  bool get isBGDW =>
      this == PostType.day_task ||
      this == PostType.weekly_task ||
      this == PostType.long_goal ||
      this == PostType.bucket_model ||
      this == PostType.diary_entry;

  /// Whether this post type counts against daily subscription post quotas.
  /// Standard social feed posts count towards quota; shared BGDW posts and stories are exempt.
  bool get isCountedInDailyQuota => !isBGDW && this != PostType.story;
}

class PostMediaList {
  final List<PostMedia> items;

  const PostMediaList({this.items = const []});

  factory PostMediaList.fromJson(dynamic json) {
    final v = _parseJsonbRaw(json);
    if (v == null) return const PostMediaList();
    if (v is List) {
      return PostMediaList(items: v.map((e) => PostMedia.fromJson(e)).toList());
    }
    if (v is Map<String, dynamic>) {
      final items = v['items'] ?? v['media_items'] ?? v['media'];
      if (items is List) {
        return PostMediaList(
          items: items.map((e) => PostMedia.fromJson(e)).toList(),
        );
      }
    }
    return const PostMediaList();
  }

  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
  int get length => items.length;
  PostMedia get first => items.first;
  bool any(bool Function(PostMedia) test) => items.any(test);
  Iterable<T> map<T>(T Function(PostMedia) f) => items.map(f);
  T firstWhere<T extends PostMedia>(
    bool Function(PostMedia) test, {
    PostMedia Function()? orElse,
  }) {
    return items.firstWhere(test, orElse: orElse) as T;
  }
}

class PostMedia {
  final String url;
  final String type;
  final String? thumbnail;
  final String id;

  PostMedia({
    required this.url,
    required this.type,
    this.id = '',
    this.thumbnail,
  });

  factory PostMedia.fromJson(dynamic v) {
    final json = _parseJsonMap(v) ?? {};
    if (json.isEmpty && v is String) {
      return PostMedia(url: v, type: 'image');
    }
    return PostMedia(
      url: json['url']?.toString() ?? '',
      type: json['type']?.toString() ?? 'image',
      id: json['id']?.toString() ?? '',
      thumbnail: json['thumbnail']?.toString(),
    );
  }

  bool get isVideo {
    final lowerUrl = url.toLowerCase();
    return type == 'video' ||
        type == 'reel' ||
        lowerUrl.contains('.mp4') ||
        lowerUrl.contains('.mov') ||
        lowerUrl.contains('.avi') ||
        lowerUrl.contains('.webm') ||
        lowerUrl.contains('.mkv');
  }

  bool get isAudio {
    final lowerUrl = url.toLowerCase();
    return type == 'audio' ||
        lowerUrl.contains('.mp3') ||
        lowerUrl.contains('.wav') ||
        lowerUrl.contains('.m4a') ||
        lowerUrl.contains('.aac');
  }

  bool get isImage => !isVideo && !isAudio;

  Map<String, dynamic> toJson() => {
    'url': url,
    'type': type,
    'id': id,
    'thumbnail': thumbnail,
  };
}

class PollData {
  final String question;
  final List<PollOption> options;
  final List<String> voters;
  final DateTime? endsAt;

  PollData({
    required this.question,
    required this.options,
    this.voters = const [],
    this.endsAt,
  });

  factory PollData.fromJson(Map<String, dynamic> json) {
    return PollData(
      question: json['question'] ?? '',
      options: _parseJsonbList(json['options'], (e) => PollOption.fromJson(e)),
      voters: _parseJsonbStringList(json['voters']),
      endsAt: (json['ends_at'] ?? json['endsAt']) != null
          ? DateTime.tryParse((json['ends_at'] ?? json['endsAt']).toString())
          : null,
    );
  }

  int get totalVotes => options.fold(0, (sum, o) => sum + o.votes);

  bool get isEnded => endsAt != null && endsAt!.isBefore(DateTime.now());

  bool hasUserVoted(String userId) => voters.contains(userId);

  String? getUserVote(String userId) {
    for (final option in options) {
      if (option.voters.contains(userId)) return option.id;
    }
    return null;
  }

  double getOptionPercent(String optionId) {
    if (totalVotes == 0) return 0.0;
    final option = options.firstWhere(
      (o) => o.id == optionId,
      orElse: () => PollOption(id: '', text: ''),
    );
    return (option.votes / totalVotes) * 100;
  }

  Map<String, dynamic> toJson() => {
    'question': question,
    'options': {'items': options.map((e) => e.toJson()).toList()},
    'voters': {'items': voters},
    'ends_at': endsAt?.toIso8601String(),
  };
}

class PollOption {
  final String id;
  final String text;
  final int votes;
  final List<String> voters;

  PollOption({
    required this.id,
    required this.text,
    this.votes = 0,
    this.voters = const [],
  });

  factory PollOption.fromJson(Map<String, dynamic> json) {
    final votersList = _parseJsonbStringList(json['voters']);
    return PollOption(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      votes: (json['votes'] is num)
          ? (json['votes'] as num).toInt()
          : (int.tryParse(json['votes']?.toString() ?? '') ??
                votersList.length),
      voters: votersList,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'votes': votes,
    'voters': {'items': voters},
  };
}

class ArticleData {
  final String content;

  ArticleData({required this.content});

  factory ArticleData.fromJson(Map<String, dynamic> json) =>
      ArticleData(content: json['content'] ?? '');
  Map<String, dynamic> toJson() => {'content': content};
}

class AdData {
  final String id;
  final String title;
  final String? advertiserName;
  final String? ctaText;
  final String? ctaType;
  final String? ctaUrl;
  final bool hasCta;
  final DateTime? expiresAt;
  final String? boostPackageId;

  AdData({
    required this.id,
    required this.title,
    this.advertiserName,
    this.ctaText,
    this.ctaType,
    this.ctaUrl,
    this.hasCta = true,
    this.expiresAt,
    this.boostPackageId,
  });

  /// True when the boost duration has elapsed
  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  factory AdData.fromJson(Map<String, dynamic> json) => AdData(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    advertiserName: json['advertiser_name'] ?? json['advertiserName'],
    ctaText: json['cta_text'] ?? json['ctaText'],
    ctaType: json['cta_type'] ?? json['ctaType'],
    ctaUrl: json['cta_url'] ?? json['ctaUrl'],
    hasCta: json['hasCta'] ?? true,
    expiresAt: json['expires_at'] != null
        ? DateTime.tryParse(json['expires_at'].toString())
        : null,
    boostPackageId: json['boost_package_id'] ?? json['boostPackageId'],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'advertiser_name': advertiserName,
    'cta_text': ctaText,
    'cta_type': ctaType,
    'cta_url': ctaUrl,
    'hasCta': hasCta,
    'expires_at': expiresAt?.toIso8601String(),
    'boost_package_id': boostPackageId,
  };
}

class PostLocation {
  final double latitude;
  final double longitude;
  final String? name;
  bool get hasName => name != null && name!.isNotEmpty;

  PostLocation({required this.latitude, required this.longitude, this.name});
  factory PostLocation.fromJson(Map<String, dynamic> json) => PostLocation(
    latitude: (json['latitude'] ?? json['lat'] ?? 0.0).toDouble(),
    longitude: (json['longitude'] ?? json['lng'] ?? 0.0).toDouble(),
    name: json['name'],
  );
  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'name': name,
  };
}

class LinkPreview {
  final String url;
  final String? title;
  final String? image;
  LinkPreview({required this.url, this.title, this.image});
  factory LinkPreview.fromJson(Map<String, dynamic> json) => LinkPreview(
    url: json['url'] ?? '',
    title: json['title'],
    image: json['image'],
  );
  Map<String, dynamic> toJson() => {'url': url, 'title': title, 'image': image};
}

class StoryData {
  final int duration;
  StoryData({this.duration = 5});
  factory StoryData.fromJson(Map<String, dynamic> json) =>
      StoryData(duration: json['duration'] ?? 5);
  Map<String, dynamic> toJson() => {'duration': duration};
}

class ReelAudioData {
  final String title;
  ReelAudioData({required this.title});
  factory ReelAudioData.fromJson(Map<String, dynamic> json) =>
      ReelAudioData(title: json['title'] ?? '');
  Map<String, dynamic> toJson() => {'title': title};
}

class ReelEffects {
  final List<ReelEffect> items;

  const ReelEffects({this.items = const []});

  factory ReelEffects.fromJson(dynamic json) {
    if (json == null) return const ReelEffects();
    if (json is List) {
      return ReelEffects(
        items: json.map((e) => ReelEffect.fromJson(e)).toList(),
      );
    }
    if (json is Map<String, dynamic>) {
      return ReelEffects(
        items: (json['items'] as List? ?? [])
            .map((e) => ReelEffect.fromJson(e))
            .toList(),
      );
    }
    return const ReelEffects();
  }

  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };

  bool get isEmpty => items.isEmpty;
  int get length => items.length;
  Iterable<T> map<T>(T Function(ReelEffect) f) => items.map(f);
}

class ReelEffect {
  final String name;
  ReelEffect({required this.name});
  factory ReelEffect.fromJson(Map<String, dynamic> json) =>
      ReelEffect(name: json['name'] ?? '');
  Map<String, dynamic> toJson() => {'name': name};
}

class PostMetrics {
  final int views;
  final int likesCount;
  final int savesCount;
  final int impressions;
  final int commentsCount;
  final int sharesCount;
  PostMetrics({
    required this.views,
    required this.likesCount,
    required this.savesCount,
    required this.impressions,
    this.commentsCount = 0,
    this.sharesCount = 0,
  });
}

class PostReactionsCount {
  final int total;
  PostReactionsCount({required this.total});
}

class Content {
  final String text;
  final PostMediaList media;
  Content({required this.text, required this.media});
}

class FeedPost {
  final PostModel post;
  final String? username;
  final String? displayName;
  final String? profileUrl;
  bool get hasReacted => post.hasReacted;
  String? get userReaction => post.userReaction;

  FeedPost({
    required this.post,
    String? username,
    String? displayName,
    String? profileUrl,
  }) : username =
           username ??
           (post.isRepost
               ? (post.repostedByUsername ?? post.username)
               : post.username),
       displayName =
           displayName ??
           (post.isRepost
               ? (post.repostedByDisplayName ?? post.displayName)
               : post.displayName),
       profileUrl =
           profileUrl ??
           (post.isRepost
               ? (post.repostedByProfileUrl ?? post.profileUrl)
               : post.profileUrl);

  FeedPost copyWith({
    PostModel? post,
    String? username,
    String? displayName,
    String? profileUrl,
  }) => FeedPost(
    post: post ?? this.post,
    username: username ?? this.username,
    displayName: displayName ?? this.displayName,
    profileUrl: profileUrl ?? this.profileUrl,
  );

  String get id => post.id;
}

class ExplorePost {
  final PostModel post;
  ExplorePost({required this.post});
  factory ExplorePost.fromJson(Map<String, dynamic> json) =>
      ExplorePost(post: PostModel.fromJson(json));
}

class StoryGroup {
  final String userId;
  final List<PostModel> stories;
  StoryGroup({required this.userId, required this.stories});
}
// ============================================================
// HELPER FUNCTIONS
// ============================================================

Map<String, dynamic>? _parseJsonMap(dynamic val) {
  if (val == null) return null;
  if (val is Map) return Map<String, dynamic>.from(val);
  if (val is String && val.isNotEmpty) {
    try {
      return Map<String, dynamic>.from(jsonDecode(val));
    } catch (_) {}
  }
  return null;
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

List<T> _parseJsonbList<T>(
  dynamic json,
  T Function(Map<String, dynamic>) fromJson,
) {
  final v = _parseJsonbRaw(json);
  if (v == null) return [];
  if (v is List) {
    return v.whereType<Map<String, dynamic>>().map((e) => fromJson(e)).toList();
  }
  if (v is Map<String, dynamic> && v['items'] != null) {
    final items = v['items'] as List;
    return items
        .whereType<Map<String, dynamic>>()
        .map((e) => fromJson(e))
        .toList();
  }
  return [];
}

List<String> _parseJsonbStringList(dynamic json) {
  final v = _parseJsonbRaw(json);
  if (v == null) return [];
  if (v is List) {
    return List<String>.from(v.map((e) => e.toString()));
  }
  if (v is Map<String, dynamic> && v['items'] != null) {
    return List<String>.from((v['items'] as List).map((e) => e.toString()));
  }
  return [];
}
