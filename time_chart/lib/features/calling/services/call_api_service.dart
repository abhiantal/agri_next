// ==============================================================================
// FILE: lib/features/calling/services/call_api_service.dart
// PURPOSE: Authoritative PostgreSQL RPC Client for WebRTC Call State Machine
// ==============================================================================

import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/logger.dart';

class CallApiService {
  static final CallApiService _instance = CallApiService._internal();
  factory CallApiService() => _instance;
  CallApiService._internal();

  SupabaseClient get _client => Supabase.instance.client;

  /// Dispatch VoIP call push via Edge Function to wake up receiver device
  Future<void> _dispatchCallPush({
    required String type,
    required String callId,
    required String receiverId,
    String? chatId,
    bool isVideo = false,
    Map<String, dynamic>? metadata,
  }) async {
    if (receiverId.isEmpty || callId.isEmpty) return;
    final callerId = _client.auth.currentUser?.id ?? '';
    final callerName = (metadata?['caller_name'] ?? 'Someone').toString();
    final callerAvatar = (metadata?['caller_avatar'] ?? '').toString();

    final body = {
      'type': type,
      'call_id': callId,
      'callId': callId,
      'caller_id': callerId,
      'callerId': callerId,
      'caller_name': callerName,
      'callerName': callerName,
      'caller_avatar': callerAvatar,
      'callerAvatar': callerAvatar,
      'receiver_id': receiverId,
      'receiverId': receiverId,
      'user_id': receiverId,
      'userId': receiverId,
      if (chatId != null && chatId.isNotEmpty) 'chat_id': chatId,
      if (chatId != null && chatId.isNotEmpty) 'chatId': chatId,
      'is_video': isVideo,
      'isVideo': isVideo,
    };

    try {
      // Deploy script publishes Edge Function under flat slug 'send-call-push'
      final res = await _client.functions.invoke('send-call-push', body: body);
      logI(
        '📲 [CallApiService] send-call-push dispatched for $callId ($type), response: ${res.data}',
      );
    } catch (e) {
      try {
        final res = await _client.functions.invoke(
          'voip/send-call-push',
          body: body,
        );
        logI(
          '📲 [CallApiService] voip/send-call-push fallback dispatched for $callId ($type), response: ${res.data}',
        );
      } catch (err) {
        logW('⚠️ [CallApiService] Both VoIP push function paths failed: $err');
      }
    }
  }

  /// Authoritative call creation via RPC call_create
  Future<Map<String, dynamic>?> createCall({
    required String callId,
    required String receiverId,
    String? chatId,
    required bool isVideo,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final res = await _client.rpc(
        'call_create',
        params: {
          'p_call_id': callId,
          'p_receiver_id': receiverId,
          'p_chat_id': (chatId != null && chatId.isNotEmpty) ? chatId : null,
          'p_is_video': isVideo,
          'p_metadata': metadata ?? {},
        },
      );
      logI('📞 [CallApiService] call_create RPC succeeded for callId: $callId');

      // Dispatch VoIP push to receiver via send-call-push Edge Function
      unawaited(
        _dispatchCallPush(
          type: 'incoming_call',
          callId: callId,
          receiverId: receiverId,
          chatId: chatId,
          isVideo: isVideo,
          metadata: metadata,
        ),
      );

      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
      return null;
    } catch (e) {
      logE(
        '❌ [CallApiService] call_create RPC failed for callId: $callId',
        error: e,
      );
      rethrow;
    }
  }

  /// Notify that receiver device has started ringing
  Future<bool> markRinging(String callId) async {
    try {
      final res = await _client.rpc(
        'call_ringing',
        params: {'p_call_id': callId},
      );
      logI('🔔 [CallApiService] call_ringing RPC result for $callId: $res');
      return res == true;
    } catch (e) {
      logW(
        '⚠️ [CallApiService] call_ringing RPC failed for callId: $callId: $e',
      );
      return false;
    }
  }

  /// Receiver answers call (state -> connecting)
  Future<bool> answerCall(String callId) async {
    try {
      final res = await _client.rpc(
        'call_answer',
        params: {'p_call_id': callId},
      );
      logI('📥 [CallApiService] call_answer RPC result for $callId: $res');
      return res == true;
    } catch (e) {
      logW(
        '⚠️ [CallApiService] call_answer RPC failed for callId: $callId: $e',
      );
      return false;
    }
  }

  /// Media flow confirmed (state -> connected)
  Future<bool> markConnected(String callId) async {
    try {
      final res = await _client.rpc(
        'call_connected',
        params: {'p_call_id': callId},
      );
      logI('🎉 [CallApiService] call_connected RPC result for $callId: $res');
      return res == true;
    } catch (e) {
      logW(
        '⚠️ [CallApiService] call_connected RPC failed for callId: $callId: $e',
      );
      return false;
    }
  }

  /// Heartbeat during connected call
  Future<bool> sendHeartbeat(String callId) async {
    try {
      final res = await _client.rpc(
        'call_heartbeat',
        params: {'p_call_id': callId},
      );
      return res == true;
    } catch (e) {
      logW(
        '⚠️ [CallApiService] call_heartbeat RPC failed for callId: $callId: $e',
      );
      return false;
    }
  }

  /// End call with reason (First terminal state wins server-side)
  Future<Map<String, dynamic>?> endCall(
    String callId, {
    String reason = 'ended',
    String? receiverId,
  }) async {
    try {
      final res = await _client.rpc(
        'call_end',
        params: {'p_call_id': callId, 'p_reason': reason},
      );
      logI(
        '🧹 [CallApiService] call_end RPC ($reason) succeeded for callId: $callId',
      );

      if (receiverId != null && (reason == 'cancelled' || reason == 'missed')) {
        unawaited(
          _dispatchCallPush(
            type: 'call_cancelled',
            callId: callId,
            receiverId: receiverId,
          ),
        );
      }

      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
      return null;
    } catch (e) {
      logE(
        '❌ [CallApiService] call_end RPC failed for callId: $callId (reason: $reason)',
        error: e,
      );
      return null;
    }
  }
}
