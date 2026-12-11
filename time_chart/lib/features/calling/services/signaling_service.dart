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
  Timer? _catchUpTimer;

  String? _activeCallId;
  int _generation = 0;
  bool _isSyncingCatchUp = false;
  CallStatus? _lastObservedSessionStatus;

  /// Send an individual signaling message (offer, answer, reoffer, reanswer, ready, media_state, bye)
  Future<void> sendSignal({
    required String callId,
    required String toUser,
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final currentUserId = _client.auth.currentUser?.id;
      if (currentUserId == null || toUser.isEmpty || callId.isEmpty) return;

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

  /// Batch ICE candidates using a fixed 50ms window so the first fast host/STUN
  /// candidates always flush promptly instead of being delayed by gathering bursts.
  void sendCandidate({
    required String callId,
    required String toUser,
    required Map<String, dynamic> candidate,
  }) {
    if (_activeCallId != null && _activeCallId != callId) return;
    _candidateBuffer.add(candidate);
    if (_candidateDebounceTimer != null) return;
    final gen = _generation;
    _candidateDebounceTimer = Timer(const Duration(milliseconds: 50), () async {
      _candidateDebounceTimer = null;
      if (gen != _generation || _candidateBuffer.isEmpty) return;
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
    });
  }

  /// Stop periodic catch-up sync once WebRTC peer connection is established
  void stopCatchUpSync() {
    _catchUpTimer?.cancel();
    _catchUpTimer = null;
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
    final gen = ++_generation;
    _activeCallId = callId;
    _lastObservedSessionStatus = null;
    _processedSignalIds.clear();

    // 0. Ensure JWT token is fresh & synced to Realtime before subscribing
    if (_client.auth.currentSession != null) {
      await SupabaseService.ensureFreshRealtimeSession(_client);
    }
    if (gen != _generation) return;

    // Helper to fetch & replay any missed signals + check authoritative call status
    Future<void> syncMissedSignalsAndStatus() async {
      if (gen != _generation || _isSyncingCatchUp) return;
      _isSyncingCatchUp = true;
      try {
        try {
          final historical = await _client
              .from('call_signals')
              .select('id, type, payload, from_user, created_at')
              .eq('call_id', callId)
              .order('created_at', ascending: true);

          if (gen != _generation) return;
          for (final row in historical) {
            final id = row['id']?.toString() ?? '';
            final fromUser = row['from_user']?.toString() ?? '';
            final type = row['type']?.toString() ?? '';
            final rawPayload = row['payload'];
            final payload = rawPayload is Map
                ? Map<String, dynamic>.from(rawPayload)
                : <String, dynamic>{};

            if (id.isEmpty || _processedSignalIds.contains(id)) continue;
            _processedSignalIds.add(id);
            if (fromUser != currentUserId) {
              onSignalReceived(type, payload, fromUser);
            }
          }
        } catch (e) {
          logW(
            '⚠️ [SignalingService] Catch-up signal sync note for $callId: $e',
          );
        }

        if (gen != _generation) return;
        try {
          final sessionRow = await _client
              .from('call_sessions')
              .select('status')
              .eq('id', callId)
              .maybeSingle();
          if (gen != _generation || sessionRow == null) return;
          final statusStr = sessionRow['status']?.toString();
          if (statusStr != null) {
            final status = CallStatus.values.firstWhere(
              (s) => s.name == statusStr,
              orElse: () => CallStatus.calling,
            );
            if (_lastObservedSessionStatus != status) {
              _lastObservedSessionStatus = status;
              onStatusChanged(status);
            }
          }
        } catch (_) {}
      } finally {
        _isSyncingCatchUp = false;
      }
    }

    // 1. Subscribe to realtime postgres_changes on call_signals BEFORE fetching backlog
    //    so zero signals slip between initial select and WebSocket subscription.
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
            if (gen != _generation) return;
            try {
              final newRecord = payload.newRecord;
              final id = newRecord['id']?.toString() ?? '';
              final fromUser = newRecord['from_user']?.toString() ?? '';
              final type = newRecord['type']?.toString() ?? '';
              final rawRecordPayload = newRecord['payload'];
              final recordPayload = rawRecordPayload is Map
                  ? Map<String, dynamic>.from(rawRecordPayload)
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
          if (gen != _generation) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(syncMissedSignalsAndStatus());
          } else if (error != null) {
            if (SupabaseService.isJwtExpiredError(error)) {
              logI(
                '🔄 [SignalingService] Refreshing expired JWT on call_signals channel',
              );
              unawaited(
                SupabaseService.ensureFreshRealtimeSession(
                  _client,
                  forceRefresh: true,
                ),
              );
            } else {
              logW(
                '⚠️ [SignalingService] call_signals channel status $status: $error',
              );
            }
          }
        });

    // 2. Subscribe to realtime postgres_changes on call_sessions row for status changes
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
            if (gen != _generation) return;
            try {
              final newRecord = payload.newRecord;
              final statusStr = newRecord['status']?.toString();
              if (statusStr != null) {
                final status = CallStatus.values.firstWhere(
                  (s) => s.name == statusStr,
                  orElse: () => CallStatus.calling,
                );
                if (_lastObservedSessionStatus != status) {
                  _lastObservedSessionStatus = status;
                  logI(
                    '🔄 [SignalingService] Call session status updated: ${status.name}',
                  );
                  onStatusChanged(status);
                }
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
          if (gen != _generation) return;
          if (error != null) {
            if (SupabaseService.isJwtExpiredError(error)) {
              logI(
                '🔄 [SignalingService] Refreshing expired JWT on session_status channel',
              );
              unawaited(
                SupabaseService.ensureFreshRealtimeSession(
                  _client,
                  forceRefresh: true,
                ),
              );
            } else {
              logW(
                '⚠️ [SignalingService] session_status channel status $status: $error',
              );
            }
          }
        });

    // 3. Immediate backlog sync + periodic safety catch-up until connected
    await syncMissedSignalsAndStatus();
    if (gen != _generation) return;

    _catchUpTimer?.cancel();
    _catchUpTimer = Timer.periodic(const Duration(milliseconds: 650), (_) {
      if (gen != _generation) {
        _catchUpTimer?.cancel();
        return;
      }
      unawaited(syncMissedSignalsAndStatus());
    });
  }

  /// Cleanly unsubscribe and release all channel resources
  Future<void> unsubscribe() async {
    ++_generation;
    _activeCallId = null;
    _isSyncingCatchUp = false;
    _lastObservedSessionStatus = null;
    _candidateDebounceTimer?.cancel();
    _candidateDebounceTimer = null;
    _catchUpTimer?.cancel();
    _catchUpTimer = null;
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
