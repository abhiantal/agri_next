// ============================================================
// FILE: lib/features/calling/repositories/call_session_repository.dart
// PURPOSE: PowerSync SQLite & Supabase persistence for WebRTC Call Sessions
// ============================================================

import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';

class CallSessionRepository {
  static final CallSessionRepository _instance =
      CallSessionRepository._internal();
  factory CallSessionRepository() => _instance;
  CallSessionRepository._internal();

  final _powerSync = PowerSyncService();
  static const String _tableName = 'call_sessions';

  /// Insert a new call session record when a call is placed or received
  Future<bool> createCallSession(CallModel call) async {
    try {
      if (call.callId.isEmpty) return false;
      final row = call.toRow();
      await _powerSync.insert(_tableName, row);
      logI('📞 Recorded call session: ${call.callId} (${call.type.name})');
      return true;
    } catch (e) {
      logE('❌ Failed to insert call session', error: e);
      return false;
    }
  }

  /// Update call status and timestamps
  Future<bool> updateCallStatus(
    String callId,
    CallStatus status, {
    DateTime? connectedAt,
    DateTime? endedAt,
    int? durationSeconds,
  }) async {
    try {
      if (callId.isEmpty) return false;

      final now = DateTime.now().toIso8601String();
      final updates = <String, dynamic>{
        'status': status.name,
        'updated_at': now,
      };

      if (connectedAt != null) {
        updates['connected_at'] = connectedAt.toIso8601String();
      }
      if (endedAt != null) {
        updates['ended_at'] = endedAt.toIso8601String();
      }
      if (durationSeconds != null) {
        updates['duration_seconds'] = durationSeconds;
      }

      await _powerSync.update(_tableName, updates, callId);
      logI('📞 Updated call $callId status -> ${status.name}');
      return true;
    } catch (e) {
      logE('❌ Failed to update call session $callId', error: e);
      return false;
    }
  }

  /// Fetch call history for a user
  Future<List<CallModel>> getCallHistory(String userId) async {
    try {
      if (userId.isEmpty) return [];
      final rows = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE caller_id = ? OR receiver_id = ?
        ORDER BY created_at DESC
        LIMIT 100
        ''',
        parameters: [userId, userId],
      );
      return rows.map((r) => CallModel.fromJson(r)).toList();
    } catch (e) {
      logW('Failed to query call history: $e');
      return [];
    }
  }

  /// Stream real-time call history for a user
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

  /// Stream active incoming calls for a user where status is 'calling'
  Stream<List<CallModel>> watchActiveIncomingCalls(String userId) {
    if (userId.isEmpty) return const Stream.empty();
    const query = '''
      SELECT * FROM call_sessions
      WHERE receiver_id = ? AND status = 'calling'
      ORDER BY created_at DESC
      LIMIT 1
    ''';

    return _powerSync
        .watchQuery(query, parameters: [userId])
        .map((rows) => rows.map((r) => CallModel.fromJson(r)).toList());
  }
}
