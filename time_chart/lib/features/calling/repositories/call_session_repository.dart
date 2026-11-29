// ==============================================================================
// FILE: lib/features/calling/repositories/call_session_repository.dart
// PURPOSE: Read-only PowerSync Call History & Supabase Query Gateway
// NOTE: All state writes (create, update, end) are handled via CallApiService RPCs
// ==============================================================================

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';
import '../services/call_api_service.dart';

class CallSessionRepository {
  static final CallSessionRepository _instance =
      CallSessionRepository._internal();
  factory CallSessionRepository() => _instance;
  CallSessionRepository._internal();

  final _powerSync = PowerSyncService();
  final _callApi = CallApiService();
  static const String _tableName = 'call_sessions';

  /// Create a new call session record using authoritative RPC
  Future<bool> createCallSession(CallModel call) async {
    try {
      if (call.callId.isEmpty) return false;
      final res = await _callApi.createCall(
        callId: call.callId,
        receiverId: call.receiverId,
        chatId: call.chatId.isNotEmpty ? call.chatId : null,
        isVideo: call.isVideo,
        metadata: {
          'caller_name': call.callerName,
          'caller_avatar': call.callerAvatar,
          'receiver_name': call.receiverName,
          'receiver_avatar': call.receiverAvatar,
        },
      );
      return res != null;
    } catch (e) {
      logE(
        '❌ [CallSessionRepository] createCallSession failed for ${call.callId}',
        error: e,
      );
      return false;
    }
  }

  /// Update call status and timestamps via authoritative RPC
  Future<bool> updateCallStatus(
    String callId,
    CallStatus status, {
    DateTime? connectedAt,
    DateTime? endedAt,
    int? durationSeconds,
    String? receiverId,
  }) async {
    try {
      if (callId.isEmpty) return false;

      switch (status) {
        case CallStatus.ringing:
          return await _callApi.markRinging(callId);
        case CallStatus.connecting:
          return await _callApi.answerCall(callId);
        case CallStatus.connected:
          return await _callApi.markConnected(callId);
        case CallStatus.ended:
          final res = await _callApi.endCall(callId, reason: 'ended');
          return res != null;
        case CallStatus.rejected:
          final res = await _callApi.endCall(callId, reason: 'rejected');
          return res != null;
        case CallStatus.busy:
          final res = await _callApi.endCall(callId, reason: 'busy');
          return res != null;
        case CallStatus.missed:
          final res = await _callApi.endCall(callId, reason: 'missed');
          return res != null;
        case CallStatus.failed:
          final res = await _callApi.endCall(callId, reason: 'failed');
          return res != null;
        case CallStatus.cancelled:
          final res = await _callApi.endCall(callId, reason: 'cancelled');
          return res != null;
        default:
          return true;
      }
    } catch (e) {
      logE(
        '❌ [CallSessionRepository] updateCallStatus error for $callId ($status)',
        error: e,
      );
      return false;
    }
  }

  /// Fetch single call session by ID from Supabase
  Future<CallModel?> getCallSession(String callId) async {
    try {
      if (callId.isEmpty) return null;
      final res = await Supabase.instance.client
          .from(_tableName)
          .select()
          .eq('id', callId)
          .maybeSingle();

      if (res != null) {
        return CallModel.fromJson(res);
      }

      if (_powerSync.isReady) {
        final rows = await _powerSync.executeQuery(
          'SELECT * FROM $_tableName WHERE id = ? LIMIT 1',
          parameters: [callId],
        );
        if (rows.isNotEmpty) {
          return CallModel.fromJson(rows.first);
        }
      }
      return null;
    } catch (e) {
      logW('⚠️ [CallSessionRepository] Failed to get call session $callId: $e');
      return null;
    }
  }

  /// Stream historical call logs for a user (PowerSync read-only)
  Stream<List<CallModel>> watchCallHistory(String userId) {
    if (userId.isEmpty) return const Stream.empty();
    const query = '''
      SELECT * FROM call_sessions
      WHERE caller_id = ? OR receiver_id = ?
      ORDER BY created_at DESC
      LIMIT 100
    ''';

    return _powerSync
        .watchQuery(query, parameters: [userId, userId])
        .map((rows) => rows.map((r) => CallModel.fromJson(r)).toList());
  }
}
