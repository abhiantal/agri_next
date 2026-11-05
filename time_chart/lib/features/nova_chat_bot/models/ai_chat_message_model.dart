// lib/ai_services/features/ai_chat/models/ai_chat_message_model.dart

class AiChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final String? provider;
  final bool fromMemPalace;
  final bool isError;
  final String? mediaPath;
  final String? mediaType; // 'image', 'audio', 'video'
  final bool? isLiked; // true = liked, false = disliked, null = unrated
  final String? replyToText;

  const AiChatMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.provider,
    this.fromMemPalace = false,
    this.isError = false,
    this.mediaPath,
    this.mediaType,
    this.isLiked,
    this.replyToText,
  });

  AiChatMessage copyWith({
    String? id,
    String? text,
    bool? isUser,
    DateTime? timestamp,
    String? provider,
    bool? fromMemPalace,
    bool? isError,
    String? mediaPath,
    String? mediaType,
    bool? isLiked,
    String? replyToText,
  }) =>
      AiChatMessage(
        id: id ?? this.id,
        text: text ?? this.text,
        isUser: isUser ?? this.isUser,
        timestamp: timestamp ?? this.timestamp,
        provider: provider ?? this.provider,
        fromMemPalace: fromMemPalace ?? this.fromMemPalace,
        isError: isError ?? this.isError,
        mediaPath: mediaPath ?? this.mediaPath,
        mediaType: mediaType ?? this.mediaType,
        isLiked: isLiked ?? this.isLiked,
        replyToText: replyToText ?? this.replyToText,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'text': text,
    'isUser': isUser,
    'timestamp': timestamp.toIso8601String(),
    'provider': provider,
    'fromMemPalace': fromMemPalace,
    'isError': isError,
    'mediaPath': mediaPath,
    'mediaType': mediaType,
    'isLiked': isLiked,
    'replyToText': replyToText,
  };

  factory AiChatMessage.fromMap(Map<String, dynamic> map) => AiChatMessage(
    id: map['id'] as String,
    text: map['text'] as String,
    isUser: map['isUser'] as bool? ?? (map['is_user'] == 1),
    timestamp:
        DateTime.tryParse(map['timestamp'] as String? ?? '') ?? DateTime.now(),
    provider: map['provider'] as String?,
    fromMemPalace:
        map['fromMemPalace'] as bool? ?? (map['from_mempalace'] == 1),
    isError: map['isError'] as bool? ?? (map['is_error'] == 1),
    mediaPath: map['mediaPath'] as String? ?? map['media_path'] as String?,
    mediaType: map['mediaType'] as String? ?? map['media_type'] as String?,
    isLiked: map['isLiked'] as bool? ??
        (map['is_liked'] == null ? null : (map['is_liked'] == 1)),
    replyToText:
        map['replyToText'] as String? ?? map['reply_to_text'] as String?,
  );
}

class AiChatSession {
  final String id;
  final String title;
  final String preview;
  final String persona;
  final bool isMemPalaceActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AiChatSession({
    required this.id,
    required this.title,
    required this.preview,
    required this.persona,
    this.isMemPalaceActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'preview': preview,
    'persona': persona,
    'is_mempalace_active': isMemPalaceActive ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory AiChatSession.fromMap(Map<String, dynamic> map) => AiChatSession(
    id: map['id'] as String,
    title: (map['title'] as String?)?.isNotEmpty == true
        ? map['title'] as String
        : 'New Conversation',
    preview: map['preview'] as String? ?? '',
    persona: map['persona'] as String? ?? 'Balanced Motivator',
    isMemPalaceActive: (map['is_mempalace_active'] is int)
        ? (map['is_mempalace_active'] as int) == 1
        : true,
    createdAt:
        DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
    updatedAt:
        DateTime.tryParse(map['updated_at'] as String? ?? '') ?? DateTime.now(),
  );
}
