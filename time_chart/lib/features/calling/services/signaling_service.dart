// ==============================================================================
// FILE: lib/features/calling/services/signaling_service.dart
// PURPOSE: Persistent, Authenticated, Zero-Loss WebRTC Signaling via call_signals
// ==============================================================================

import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/services/supabase_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';

class SignalingService {
  static final SignalingService _instance = SignalingService._internal();
  factory SignalingService() => _instance;
  SignalingService._internal();

  SupabaseClient get _client => Supabase.instance.client;

  RealtimeChannel? _signalsChannel;
  RealtimeChannel? _sessionRowChannel;

  final Set<String> _processedSignalIds = {};
  final List<Map<String, dynamic>> _candidateBuffer = [];
  Timer? _candidateDebounceTimer;

  /// Send an individual signaling message (offer, answer, ready, media_state, bye)
  Future<void> sendSignal({
    required String callId,
    required String toUser,
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final currentUserId = _client.auth.currentUser?.id;
      if (currentUserId == null) return;

      await _client.from('call_signals').insert({
        'call_id': callId,
        'from_user': currentUserId,
        'to_user': toUser,
        'type': type,
        'payload': payload,
      });

      logI('📤 [SignalingService] Dispatched signal: $type for call: $callId');
    } catch (e) {
      if (type == 'bye') {
        logI('ℹ️ [SignalingService] Session closed before bye: $e');
      } else {
        logE(
          '❌ [SignalingService] Failed to send signal: $type for call: $callId',
          error: e,
        );
      }
    }
  }

  /// Batch ICE candidates and debounce inserts (100ms) to prevent database row flooding
  void sendCandidate({
    required String callId,
    required String toUser,
    required Map<String, dynamic> candidate,
  }) {
    _candidateBuffer.add(candidate);
    _candidateDebounceTimer?.cancel();
    _candidateDebounceTimer = Timer(
      const Duration(milliseconds: 100),
      () async {
        if (_candidateBuffer.isEmpty) return;
        final candidatesToSend = List<Map<String, dynamic>>.from(
          _candidateBuffer,
        );
        _candidateBuffer.clear();

        await sendSignal(
          callId: callId,
          toUser: toUser,
          type: 'candidate',
          payload: {'candidates': candidatesToSend},
        );
      },
    );
  }

  /// Subscribe to signaling messages and session updates for an active call
  Future<void> subscribe({
    required String callId,
    required String currentUserId,
    required Function(
      String type,
      Map<String, dynamic> payload,
      String fromUser,
    )
    onSignalReceived,
    required Function(CallStatus status) onStatusChanged,
  }) async {
    await unsubscribe();
    _processedSignalIds.clear();

    // 0. Ensure JWT token is fresh & synced to Realtime before subscribing
    if (_client.auth.currentSession != null) {
      await SupabaseService.ensureFreshRealtimeSession(_client);
    }

    // 1. Fetch historical signals for late joiner support (e.g. cold start Accept)
    try {
      final historical = await _client
          .from('call_signals')
          .select('id, type, payload, from_user, created_at')
          .eq('call_id', callId)
          .order('created_at', ascending: true);

      for (final row in historical) {
        final id = row['id']?.toString() ?? '';
        final fromUser = row['from_user']?.toString() ?? '';
        final type = row['type']?.toString() ?? '';
        final payload = row['payload'] is Map
            ? Map<String, dynamic>.from(row['payload'])
            : <String, dynamic>{};

        if (id.isNotEmpty && !_processedSignalIds.contains(id)) {
          _processedSignalIds.add(id);
          // Only process signals destined for or relevant to current user
          if (fromUser != currentUserId) {
            onSignalReceived(type, payload, fromUser);
          }
        }
      }
    } catch (e) {
      logW(
        '⚠️ [SignalingService] Failed to fetch historical signals for $callId: $e',
      );
    }

    // 2. Subscribe to realtime postgres_changes on call_signals
    _signalsChannel = _client.channel('signals_$callId');
    _signalsChannel!
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'call_signals',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'call_id',
            value: callId,
          ),
          callback: (payload) {
            try {
              final newRecord = payload.newRecord;
              final id = newRecord['id']?.toString() ?? '';
              final fromUser = newRecord['from_user']?.toString() ?? '';
              final type = newRecord['type']?.toString() ?? '';
              final recordPayload = newRecord['payload'] is Map
                  ? Map<String, dynamic>.from(newRecord['payload'])
                  : <String, dynamic>{};

              if (fromUser == currentUserId) return; // Skip own signals
              if (id.isNotEmpty && _processedSignalIds.contains(id)) return;
              if (id.isNotEmpty) _processedSignalIds.add(id);

              logI(
                '📥 [SignalingService] Live signal received: $type for call: $callId',
              );
              onSignalReceived(type, recordPayload, fromUser);
            } catch (e) {
              logE(
                '❌ [SignalingService] Error handling incoming signal',
                error: e,
              );
            }
          },
        )
        .subscribe((status, [error]) {
          if (error != null) {
            if (SupabaseService.isJwtExpiredError(error)) {
              logI('🔄 [SignalingService] Refreshing expired JWT on call_signals channel');
              unawaited(SupabaseService.ensureFreshRealtimeSession(_client, forceRefresh: true));
            } else {
              logW('⚠️ [SignalingService] call_signals channel status $status: $error');
            }
          }
        });

    // 3. Subscribe to realtime postgres_changes on call_sessions row for status changes
    _sessionRowChannel = _client.channel('session_status_$callId');
    _sessionRowChannel!
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'call_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: callId,
          ),
          callback: (payload) {
            try {
              final newRecord = payload.newRecord;
              final statusStr = newRecord['status']?.toString();
              if (statusStr != null) {
                final status = CallStatus.values.firstWhere(
                  (s) => s.name == statusStr,
                  orElse: () => CallStatus.calling,
                );
                logI(
                  '🔄 [SignalingService] Call session status updated: ${status.name}',
                );
                onStatusChanged(status);
              }
            } catch (e) {
              logE(
                '❌ [SignalingService] Error processing session row update',
                error: e,
              );
            }
          },
        )
        .subscribe((status, [error]) {
          if (error != null) {
            if (SupabaseService.isJwtExpiredError(error)) {
              logI('🔄 [SignalingService] Refreshing expired JWT on session_status channel');
              unawaited(SupabaseService.ensureFreshRealtimeSession(_client, forceRefresh: true));
            } else {
              logW('⚠️ [SignalingService] session_status channel status $status: $error');
            }
          }
        });
  }

  /// Cleanly unsubscribe and release all channel resources
  Future<void> unsubscribe() async {
    _candidateDebounceTimer?.cancel();
    _candidateDebounceTimer = null;
    _candidateBuffer.clear();
    _processedSignalIds.clear();

    if (_signalsChannel != null) {
      try {
        await _signalsChannel?.unsubscribe();
        _client.removeChannel(_signalsChannel!);
      } catch (_) {}
      _signalsChannel = null;
    }

    if (_sessionRowChannel != null) {
      try {
        await _sessionRowChannel?.unsubscribe();
        _client.removeChannel(_sessionRowChannel!);
      } catch (_) {}
      _sessionRowChannel = null;
    }
  }
}
