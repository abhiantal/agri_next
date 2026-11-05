import 'dart:convert';

enum CallType { voice, video }

enum CallStatus {
  idle,
  calling, // Caller initiated, waiting for response
  ringing, // Receiver device is ringing
  connected, // Both parties connected, call in progress
  ended, // Normal hangup
  rejected, // Receiver declined
  busy, // Receiver already in another call
  missed, // Timed out without answer
}

class CallModel {
  final String callId;
  final String callerId;
  final String callerName;
  final String? callerAvatar;
  final String receiverId;
  final String receiverName;
  final String? receiverAvatar;
  final String chatId;
  final CallType type;
  final CallStatus status;
  final DateTime? startedAt;
  final DateTime? connectedAt;
  final DateTime? endedAt;
  final int durationSeconds;
  final bool isMuted;
  final bool isCameraOff;
  final bool isSpeakerOn;

  const CallModel({
    required this.callId,
    required this.callerId,
    required this.callerName,
    this.callerAvatar,
    required this.receiverId,
    required this.receiverName,
    this.receiverAvatar,
    required this.chatId,
    required this.type,
    this.status = CallStatus.calling,
    this.startedAt,
    this.connectedAt,
    this.endedAt,
    this.durationSeconds = 0,
    this.isMuted = false,
    this.isCameraOff = false,
    this.isSpeakerOn = false,
  });

  bool get isVideo => type == CallType.video;
  bool get isVoice => type == CallType.voice;
  bool get isConnected => status == CallStatus.connected;
  bool get isEnded =>
      status == CallStatus.ended ||
      status == CallStatus.rejected ||
      status == CallStatus.busy ||
      status == CallStatus.missed;

  CallModel copyWith({
    String? callId,
    String? callerId,
    String? callerName,
    String? callerAvatar,
    String? receiverId,
    String? receiverName,
    String? receiverAvatar,
    String? chatId,
    CallType? type,
    CallStatus? status,
    DateTime? startedAt,
    DateTime? connectedAt,
    DateTime? endedAt,
    int? durationSeconds,
    bool? isMuted,
    bool? isCameraOff,
    bool? isSpeakerOn,
  }) {
    return CallModel(
      callId: callId ?? this.callId,
      callerId: callerId ?? this.callerId,
      callerName: callerName ?? this.callerName,
      callerAvatar: callerAvatar ?? this.callerAvatar,
      receiverId: receiverId ?? this.receiverId,
      receiverName: receiverName ?? this.receiverName,
      receiverAvatar: receiverAvatar ?? this.receiverAvatar,
      chatId: chatId ?? this.chatId,
      type: type ?? this.type,
      status: status ?? this.status,
      startedAt: startedAt ?? this.startedAt,
      connectedAt: connectedAt ?? this.connectedAt,
      endedAt: endedAt ?? this.endedAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      isMuted: isMuted ?? this.isMuted,
      isCameraOff: isCameraOff ?? this.isCameraOff,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
    );
  }

  Map<String, dynamic> toRow() => {
    'id': callId,
    'chat_id': chatId.isNotEmpty ? chatId : null,
    'caller_id': callerId,
    'receiver_id': receiverId,
    'is_video': isVideo ? 1 : 0,
    'status': status.name,
    'started_at': (startedAt ?? DateTime.now()).toIso8601String(),
    'connected_at': connectedAt?.toIso8601String(),
    'ended_at': endedAt?.toIso8601String(),
    'duration_seconds': durationSeconds,
    'metadata': jsonEncode({
      'caller_name': callerName,
      'caller_avatar': callerAvatar,
      'receiver_name': receiverName,
      'receiver_avatar': receiverAvatar,
    }),
    'created_at': (startedAt ?? DateTime.now()).toIso8601String(),
    'updated_at': DateTime.now().toIso8601String(),
  };

  Map<String, dynamic> toJson() {
    return {
      'callId': callId,
      'callerId': callerId,
      'callerName': callerName,
      'callerAvatar': callerAvatar,
      'receiverId': receiverId,
      'receiverName': receiverName,
      'receiverAvatar': receiverAvatar,
      'chatId': chatId,
      'type': type.name,
      'status': status.name,
      'startedAt': startedAt?.toIso8601String(),
      'connectedAt': connectedAt?.toIso8601String(),
      'endedAt': endedAt?.toIso8601String(),
      'durationSeconds': durationSeconds,
      'isMuted': isMuted,
      'isCameraOff': isCameraOff,
      'isSpeakerOn': isSpeakerOn,
    };
  }

  factory CallModel.fromJson(Map<String, dynamic> json) {
    dynamic rawMeta = json['metadata'];
    Map<String, dynamic> parsedMeta = {};
    if (rawMeta is String && rawMeta.isNotEmpty) {
      try {
        parsedMeta = Map<String, dynamic>.from(jsonDecode(rawMeta));
      } catch (_) {}
    } else if (rawMeta is Map) {
      parsedMeta = Map<String, dynamic>.from(rawMeta);
    }

    final id = json['callId']?.toString() ?? json['id']?.toString() ?? '';
    final callerId =
        json['callerId']?.toString() ?? json['caller_id']?.toString() ?? '';
    final receiverId =
        json['receiverId']?.toString() ?? json['receiver_id']?.toString() ?? '';
    final chatId =
        json['chatId']?.toString() ?? json['chat_id']?.toString() ?? '';

    final isVideoVal =
        json['is_video'] == 1 ||
        json['is_video'] == true ||
        json['type'] == 'video';
    final typeStr = json['type']?.toString();
    final callType = isVideoVal
        ? CallType.video
        : (typeStr != null
              ? CallType.values.firstWhere(
                  (e) => e.name == typeStr,
                  orElse: () => CallType.voice,
                )
              : CallType.voice);

    final statusStr = json['status']?.toString();
    final callStatus = statusStr != null
        ? CallStatus.values.firstWhere(
            (e) => e.name == statusStr,
            orElse: () => CallStatus.calling,
          )
        : CallStatus.calling;

    return CallModel(
      callId: id,
      callerId: callerId,
      callerName:
          json['callerName']?.toString() ??
          parsedMeta['caller_name']?.toString() ??
          json['caller_name']?.toString() ??
          'User',
      callerAvatar:
          json['callerAvatar']?.toString() ??
          parsedMeta['caller_avatar']?.toString() ??
          json['caller_avatar']?.toString(),
      receiverId: receiverId,
      receiverName:
          json['receiverName']?.toString() ??
          parsedMeta['receiver_name']?.toString() ??
          json['receiver_name']?.toString() ??
          'User',
      receiverAvatar:
          json['receiverAvatar']?.toString() ??
          parsedMeta['receiver_avatar']?.toString() ??
          json['receiver_avatar']?.toString(),
      chatId: chatId,
      type: callType,
      status: callStatus,
      startedAt: DateTime.tryParse(
        json['startedAt']?.toString() ?? json['started_at']?.toString() ?? '',
      ),
      connectedAt: DateTime.tryParse(
        json['connectedAt']?.toString() ??
            json['connected_at']?.toString() ??
            '',
      ),
      endedAt: DateTime.tryParse(
        json['endedAt']?.toString() ?? json['ended_at']?.toString() ?? '',
      ),
      durationSeconds:
          (json['durationSeconds'] ?? json['duration_seconds'] as num?)
              ?.toInt() ??
          0,
      isMuted: json['isMuted'] as bool? ?? false,
      isCameraOff: json['isCameraOff'] as bool? ?? false,
      isSpeakerOn: json['isSpeakerOn'] as bool? ?? false,
    );
  }

  @override
  String toString() =>
      'CallModel(id: $callId, type: $type, status: $status, caller: $callerName, receiver: $receiverName)';
}
