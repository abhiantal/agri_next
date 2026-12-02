// ==============================================================================
// FILE: lib/features/calling/models/call_model.dart
// PURPOSE: Unified VoIP Call Data Model with Authoritative Status Definitions
// ==============================================================================

import 'dart:convert';

enum CallType { voice, video }

enum CallStatus {
  idle,
  calling, // Caller initiated, waiting for response
  ringing, // Receiver device is ringing
  connecting, // Establishing peer connection & ICE exchange
  connected, // Both parties connected, media active
  reconnecting, // Network change / temporary ICE disconnect
  ended, // Normal hangup
  rejected, // Receiver declined
  busy, // Receiver already in another call
  missed, // Timed out without answer (45s)
  failed, // Connection failed or ICE failed
  cancelled, // Caller cancelled before answer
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
  final Map<String, dynamic> metadata;
  final String? offerSdp;
  final String? answerSdp;
  final List<dynamic>? callerCandidates;
  final List<dynamic>? receiverCandidates;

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
    this.metadata = const {},
    this.offerSdp,
    this.answerSdp,
    this.callerCandidates,
    this.receiverCandidates,
  });

  String get id => callId;

  bool get isVideo => type == CallType.video;
  bool get isVoice => type == CallType.voice;
  bool get isConnected => status == CallStatus.connected;
  bool get isReconnecting => status == CallStatus.reconnecting;
  bool get isConnecting =>
      status == CallStatus.connecting ||
      status == CallStatus.ringing ||
      status == CallStatus.calling;

  /// True when the call has reached a final immutable state
  bool get isTerminated =>
      status == CallStatus.ended ||
      status == CallStatus.rejected ||
      status == CallStatus.busy ||
      status == CallStatus.missed ||
      status == CallStatus.failed ||
      status == CallStatus.cancelled;

  bool get isEnded => isTerminated;

  String get statusDisplay {
    switch (status) {
      case CallStatus.idle:
        return 'Idle';
      case CallStatus.calling:
        return 'Calling...';
      case CallStatus.ringing:
        return 'Ringing...';
      case CallStatus.connecting:
        return 'Connecting...';
      case CallStatus.connected:
        return 'Connected';
      case CallStatus.reconnecting:
        return 'Reconnecting...';
      case CallStatus.ended:
        return 'Call Ended';
      case CallStatus.rejected:
        return 'Declined';
      case CallStatus.busy:
        return 'User busy';
      case CallStatus.missed:
        return 'No answer';
      case CallStatus.failed:
        return 'Call failed';
      case CallStatus.cancelled:
        return 'Cancelled';
    }
  }

  String get formattedDuration {
    final minutes = (durationSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (durationSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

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
    Map<String, dynamic>? metadata,
    String? offerSdp,
    String? answerSdp,
    List<dynamic>? callerCandidates,
    List<dynamic>? receiverCandidates,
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
      metadata: metadata ?? this.metadata,
      offerSdp: offerSdp ?? this.offerSdp,
      answerSdp: answerSdp ?? this.answerSdp,
      callerCandidates: callerCandidates ?? this.callerCandidates,
      receiverCandidates: receiverCandidates ?? this.receiverCandidates,
    );
  }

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
      'is_video': isVideo,
      'status': status.name,
      'startedAt': startedAt?.toUtc().toIso8601String(),
      'connectedAt': connectedAt?.toUtc().toIso8601String(),
      'endedAt': endedAt?.toUtc().toIso8601String(),
      'durationSeconds': durationSeconds,
      'isMuted': isMuted,
      'isCameraOff': isCameraOff,
      'isSpeakerOn': isSpeakerOn,
      'metadata': metadata,
    };
  }

  Map<String, dynamic> toRow() {
    return {
      'id': callId,
      'caller_id': callerId,
      'caller_name': callerName,
      'caller_avatar': callerAvatar,
      'receiver_id': receiverId,
      'receiver_name': receiverName,
      'receiver_avatar': receiverAvatar,
      'chat_id': chatId,
      'is_video': isVideo ? 1 : 0,
      'status': status.name,
      'started_at': startedAt?.toUtc().toIso8601String(),
      'connected_at': connectedAt?.toUtc().toIso8601String(),
      'ended_at': endedAt?.toUtc().toIso8601String(),
      'duration_seconds': durationSeconds,
      if (offerSdp != null) 'offer_sdp': offerSdp,
      if (answerSdp != null) 'answer_sdp': answerSdp,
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

    bool parseBoolFlag(dynamic v) =>
        v == true || v == 1 || v == 'true' || v == '1';

    final isVideoVal =
        parseBoolFlag(json['is_video']) ||
        parseBoolFlag(json['isVideo']) ||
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

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      final s = val.toString().trim();
      if (s.isEmpty) return null;
      final parsed = DateTime.tryParse(s);
      return parsed?.toUtc();
    }

    final durRaw = json['durationSeconds'] ?? json['duration_seconds'];
    final durInt = (durRaw is num)
        ? durRaw.toInt()
        : (int.tryParse(durRaw?.toString() ?? '') ?? 0);

    String resolveNonEmptyName(List<dynamic> candidates, String fallback) {
      for (final candidate in candidates) {
        final text = candidate?.toString().trim();
        if (text != null && text.isNotEmpty) return text;
      }
      return fallback;
    }

    String? resolveNullableString(List<dynamic> candidates) {
      for (final candidate in candidates) {
        final text = candidate?.toString().trim();
        if (text != null && text.isNotEmpty) return text;
      }
      return null;
    }

    return CallModel(
      callId: id,
      callerId: callerId,
      callerName: resolveNonEmptyName([
        json['callerName'],
        parsedMeta['caller_name'],
        json['caller_name'],
      ], 'User'),
      callerAvatar: resolveNullableString([
        json['callerAvatar'],
        parsedMeta['caller_avatar'],
        json['caller_avatar'],
      ]),
      receiverId: receiverId,
      receiverName: resolveNonEmptyName([
        json['receiverName'],
        parsedMeta['receiver_name'],
        json['receiver_name'],
      ], 'User'),
      receiverAvatar: resolveNullableString([
        json['receiverAvatar'],
        parsedMeta['receiver_avatar'],
        json['receiver_avatar'],
      ]),
      chatId: chatId,
      type: callType,
      status: callStatus,
      startedAt: parseDate(json['startedAt'] ?? json['started_at']),
      connectedAt: parseDate(json['connectedAt'] ?? json['connected_at']),
      endedAt: parseDate(json['endedAt'] ?? json['ended_at']),
      durationSeconds: durInt,
      isMuted: parseBoolFlag(json['isMuted'] ?? json['is_muted']),
      isCameraOff: parseBoolFlag(json['isCameraOff'] ?? json['is_camera_off']),
      isSpeakerOn: parseBoolFlag(json['isSpeakerOn'] ?? json['is_speaker_on']),
      metadata: parsedMeta,
      offerSdp: json['offerSdp']?.toString() ?? json['offer_sdp']?.toString(),
      answerSdp:
          json['answerSdp']?.toString() ?? json['answer_sdp']?.toString(),
      callerCandidates:
          (json['callerCandidates'] ?? json['caller_candidates'])
              as List<dynamic>?,
      receiverCandidates:
          (json['receiverCandidates'] ?? json['receiver_candidates'])
              as List<dynamic>?,
    );
  }

  @override
  String toString() =>
      'CallModel(id: $callId, type: $type, status: $status, caller: $callerName, receiver: $receiverName)';
}
