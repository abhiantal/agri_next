import 'dart:convert';
import '../../core/notification_content_builder.dart';

/// Immutable models representing a notification.
///
/// FIXES (cumulative, vs. the original file):
///  - targetId now checks both snake_case (what every SQL trigger
///    actually inserts: task_id, goal_id, bucket_id, battle_id,
///    connection_id) and camelCase (what locally-scheduled client alarms
///    use).
///  - senderName / senderAvatar / senderId now also check snake_case
///    AND camelCase variants.
///  - hasPersonAvatar canonical check.
///  - Auto-resolves missing or generic titles and bodies dynamically via
///    [NotificationContentBuilder] to ensure zero duplication between SQL triggers
///    and client UI.
class NotificationModel {
  final String id;
  final String userId;
  final String title;
  final String body;
  final Map<String, dynamic> payload;
  final String type;
  final bool isRead;
  final DateTime createdAt;
  final DateTime? readAt;

  const NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.payload,
    required this.type,
    required this.isRead,
    required this.createdAt,
    this.readAt,
  });

  /// Factory method to create a NotificationModel from JSON (PowerSync/Supabase).
  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final type = json['notification_type'] as String? ?? 'system';
    Map<String, dynamic> payloadMap = {};
    if (json['data'] is Map) {
      payloadMap = Map<String, dynamic>.from(json['data'] as Map);
    } else if (json['data'] is String &&
        (json['data'] as String).trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(json['data'] as String);
        if (decoded is Map) payloadMap = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }

    var title = (json['title'] as String? ?? '').trim();
    var body = (json['body'] as String? ?? '').trim();
    final sanitizedBody = NotificationContentBuilder.sanitizeContent(body);
    final needsTitleRepair = NotificationContentBuilder.isHeaderOrPlaceholder(
      title,
    );
    final needsBodyRepair = sanitizedBody.isEmpty;

    if (needsTitleRepair || needsBodyRepair) {
      final copy = NotificationContentBuilder.buildFromRemoteData(
        typeValue: type,
        rawTitle: title,
        rawBody: body,
        data: payloadMap,
      );
      if (needsTitleRepair || title.isEmpty) {
        title = copy.title;
      }
      if (needsBodyRepair) {
        body = copy.body;
      }
    }

    return NotificationModel(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      title: title,
      body: body,
      payload: payloadMap,
      type: type,
      isRead:
          json['opened'] == 1 ||
          json['opened'] == true ||
          json['is_read'] == 1 ||
          json['is_read'] == true,
      createdAt:
          (DateTime.tryParse(
                    json['sent_at'] as String? ??
                        json['created_at'] as String? ??
                        '',
                  ) ??
                  DateTime.now())
              .toLocal(),
      readAt: json['opened_at'] != null
          ? DateTime.tryParse(json['opened_at'] as String)?.toLocal()
          : (json['read_at'] != null
                ? DateTime.tryParse(json['read_at'] as String)?.toLocal()
                : null),
    );
  }

  /// Factory method to create a NotificationModel from the synced 'notifications' table (PowerSync).
  factory NotificationModel.fromSyncedTable(Map<String, dynamic> json) {
    Map<String, dynamic> info = {};
    try {
      final rawInfo = json['notification_info'];
      if (rawInfo is String && rawInfo.trim().isNotEmpty) {
        final decoded = jsonDecode(rawInfo);
        if (decoded is Map) {
          info = Map<String, dynamic>.from(decoded);
        }
      } else if (rawInfo is Map) {
        info = Map<String, dynamic>.from(rawInfo);
      }
    } catch (_) {}

    final type =
        info['type'] as String? ??
        json['notification_type'] as String? ??
        json['type'] as String? ??
        'system';

    Map<String, dynamic> payloadMap = {};
    try {
      final rawData = info['data'] ?? json['data'];
      if (rawData is Map) {
        payloadMap = Map<String, dynamic>.from(rawData);
      } else if (rawData is String && rawData.trim().isNotEmpty) {
        final decoded = jsonDecode(rawData);
        if (decoded is Map) {
          payloadMap = Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}

    var title = (info['title'] as String? ?? json['title'] as String? ?? '')
        .trim();
    var body = (info['body'] as String? ?? json['body'] as String? ?? '')
        .trim();
    final sanitizedBody = NotificationContentBuilder.sanitizeContent(body);
    final needsTitleRepair = NotificationContentBuilder.isHeaderOrPlaceholder(
      title,
    );
    final needsBodyRepair = sanitizedBody.isEmpty;

    if (needsTitleRepair || needsBodyRepair) {
      final copy = NotificationContentBuilder.buildFromRemoteData(
        typeValue: type,
        rawTitle: title,
        rawBody: body,
        data: payloadMap,
      );
      if (needsTitleRepair || title.isEmpty) {
        title = copy.title;
      }
      if (needsBodyRepair) {
        body = copy.body;
      }
    }

    return NotificationModel(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      title: title,
      body: body,
      payload: payloadMap,
      type: type,
      isRead:
          json['is_read'] == 1 ||
          json['is_read'] == true ||
          json['opened'] == 1 ||
          json['opened'] == true,
      createdAt:
          (DateTime.tryParse(json['created_at'] as String? ?? '') ??
                  DateTime.tryParse(json['sent_at'] as String? ?? '') ??
                  DateTime.now())
              .toLocal(),
      readAt: json['read_at'] != null
          ? DateTime.tryParse(json['read_at'] as String)?.toLocal()
          : (json['opened_at'] != null
                ? DateTime.tryParse(json['opened_at'] as String)?.toLocal()
                : null),
    );
  }

  /// Converts the models to JSON for potential serialization.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'body': body,
      'data': payload,
      'notification_type': type,
      'opened': isRead,
      'sent_at': createdAt.toIso8601String(),
      'opened_at': readAt?.toIso8601String(),
    };
  }

  /// Creates a copy of the models with updated fields.
  NotificationModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? body,
    Map<String, dynamic>? payload,
    String? type,
    bool? isRead,
    DateTime? createdAt,
    DateTime? readAt,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      body: body ?? this.body,
      payload: payload ?? this.payload,
      type: type ?? this.type,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      readAt: readAt ?? this.readAt,
    );
  }

  String get senderName =>
      payload['sender_name'] as String? ??
      payload['senderName'] as String? ??
      payload['name'] as String? ??
      'Someone';

  String? get senderAvatar =>
      payload['sender_avatar'] as String? ??
      payload['senderAvatar'] as String? ??
      payload['avatar_url'] as String? ??
      payload['avatarUrl'] as String?;

  String? get senderId =>
      payload['sender_id'] as String? ??
      payload['senderId'] as String? ??
      payload['author_id'] as String?;

  /// Checks both snake_case (what every SQL trigger actually inserts) and
  /// camelCase (what locally-scheduled client alarms use).
  String? get targetId =>
      payload['targetId'] as String? ??
      payload['target_id'] as String? ??
      payload['id'] as String? ??
      payload['post_id'] as String? ??
      payload['postId'] as String? ??
      payload['chat_id'] as String? ??
      payload['chatId'] as String? ??
      payload['taskId'] as String? ??
      payload['task_id'] as String? ??
      payload['goalId'] as String? ??
      payload['goal_id'] as String? ??
      payload['bucketId'] as String? ??
      payload['bucket_id'] as String? ??
      payload['battle_id'] as String? ??
      payload['battleId'] as String? ??
      payload['connection_id'] as String? ??
      payload['connectionId'] as String?;

  String? get thumbnailUrl =>
      payload['thumbnail_url'] as String? ??
      payload['post_thumbnail'] as String? ??
      payload['image_url'] as String? ??
      payload['media_url'] as String?;

  bool get isInteraction =>
      type == 'like' ||
      type == 'comment' ||
      type == 'follow' ||
      type == 'mention' ||
      type.startsWith('social_');

  bool get isChat =>
      type == 'chat' || type == 'message' || type.startsWith('chat_');

  /// NEW: canonical "does this notification carry a real person's avatar"
  /// check. Mirrors _usesPersonAvatar() in firebase_notification_core.dart
  /// exactly — keep these two in sync if you add a new person-driven
  /// notification type. Use this (not isInteraction/isChat individually)
  /// anywhere in the UI that decides whether to render a round profile
  /// photo vs. a generic category icon.
  bool get hasPersonAvatar {
    const personTypes = {
      'chat_new_message',
      'chat_mention',
      'chat_invite_received',
      'social_new_reaction',
      'social_new_comment',
      'social_new_reply',
      'social_new_follower',
      'social_new_unfollower',
      'mention',
      'competition_new_follower',
      'competition_new_unfollower',
      'competition_added_as_member',
      'mentorship_request',
      'mentorship_response',
      'mentorship_encouragement',
      'mentee_milestone',
    };
    return personTypes.contains(type);
  }
}
