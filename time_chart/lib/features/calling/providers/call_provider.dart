// ==============================================================================
// FILE: lib/features/calling/providers/call_provider.dart
// PURPOSE: Strict VoIP State Machine & Monitored Call Lifecycle Manager
// ==============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';
import '../models/call_model.dart';
import '../services/webrtc_call_service.dart';
import '../services/call_api_service.dart';
import '../services/call_ringtone_service.dart';
import '../services/incoming_call_coordinator.dart';

class CallProvider extends ChangeNotifier {
  final WebRTCCallService _webrtcService = WebRTCCallService();
  final CallApiService _callApi = CallApiService();
  final CallRingtoneService _ringtoneService = CallRingtoneService();
  final SupabaseClient? _injectedSupabaseClient;
  final Future<bool> Function(SupabaseClient client, {bool forceRefresh})?
  _ensureFreshSessionOverride;

  CallProvider({
    SupabaseClient? supabaseClient,
    Future<bool> Function(SupabaseClient client, {bool forceRefresh})?
    ensureFreshSession,
  }) : _injectedSupabaseClient = supabaseClient,
       _ensureFreshSessionOverride = ensureFreshSession;

  CallModel? _activeCall;
  CallModel? get activeCall => _activeCall;

  CallModel? _incomingCall;
  CallModel? get incomingCall => _incomingCall;

  bool _isDisposed = false;
  bool get isDisposed => _isDisposed;
  bool _isEnding = false;

  bool _isMuted = false;
  bool get isMuted => _isMuted;

  bool _isCameraOff = false;
  bool get isCameraOff => _isCameraOff;

  bool _isSpeakerOn = false;
  bool get isSpeakerOn => _isSpeakerOn;

  bool _isRemoteMuted = false;
  bool get isRemoteMuted => _isRemoteMuted;

  bool _isRemoteCameraOff = false;
  bool get isRemoteCameraOff => _isRemoteCameraOff;

  final Stopwatch _callStopwatch = Stopwatch();
  Timer? _tickerTimer;
  Timer? _heartbeatTimer;
  Timer? _outgoingRingTimeoutTimer;
  Timer? _autoExitTimer;

  String? _currentUserId;
  String? get currentUserId => _currentUserId;

  ManagedRealtimeSubscription? _incomingRealtimeSub;
  StreamSubscription? _powerSyncIncomingCallSub;

  @visibleForTesting
  bool get isIncomingRealtimeSubscribed =>
      _incomingRealtimeSub?.isSubscribed ?? false;

  @visibleForTesting
  bool get hasActiveIncomingChannel => _incomingRealtimeSub?.channel != null;

  final Set<String> _handledCallIds = {};
  final List<Timer> _pendingTimers = [];

  WebRTCCallService get webrtcService => _webrtcService;
  RTCVideoRenderer get localRenderer => _webrtcService.localRenderer;
  RTCVideoRenderer get remoteRenderer => _webrtcService.remoteRenderer;

  int get callDurationSeconds => _callStopwatch.elapsed.inSeconds;

  String get formattedDuration {
    final s = callDurationSeconds;
    final minutes = (s ~/ 60).toString().padLeft(2, '0');
    final seconds = (s % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// Initialize listener for current user
  void initialize({required String userId}) {
    if (_currentUserId == userId && _incomingRealtimeSub != null) return;
    _currentUserId = userId;

    _setupIncomingCallSubscription(userId);

    _webrtcService.onRemoteStreamReceived = (_) {
      logI('🎥 [CallProvider] Remote media stream attached');
      notifyListeners();
    };

    _webrtcService.onRemoteMuteChanged = (muted) {
      _isRemoteMuted = muted;
      notifyListeners();
    };

    _webrtcService.onRemoteCameraChanged = (camOff) {
      _isRemoteCameraOff = camOff;
      notifyListeners();
    };
  }

  void _setupIncomingCallSubscription(String userId) {
    _incomingRealtimeSub?.disposeSync();
    _incomingRealtimeSub = null;

    logI(
      '📡 [CallProvider] Registering Realtime & PowerSync incoming call listeners for $userId',
    );

    _incomingRealtimeSub = ManagedRealtimeSubscription(
      tag: 'CallProvider',
      clientResolver: () =>
          _injectedSupabaseClient ?? Supabase.instance.client,
      ensureFreshSession: _ensureFreshSessionOverride,
      buildChannel: (client) => client
          .channel('user_incoming_calls_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'call_sessions',
            callback: (payload) {
              try {
                final newRow = payload.newRecord;
                final receiverId = newRow['receiver_id']?.toString();
                final callerId = newRow['caller_id']?.toString();

                // Only process records relevant to this user
                if (receiverId != userId && callerId != userId) return;

                final callId = newRow['id']?.toString();
                final status = newRow['status']?.toString();

                if (receiverId == userId && status == 'calling') {
                  logI(
                    '📞 [CallProvider] Realtime incoming call received for $userId (callId: $callId)',
                  );
                  final call = CallModel.fromJson(newRow);
                  handleIncomingCall(call);
                } else if (callId != null &&
                    (status == 'cancelled' ||
                        status == 'ended' ||
                        status == 'rejected' ||
                        status == 'busy' ||
                        status == 'missed' ||
                        status == 'failed')) {
                  if (_incomingCall?.callId == callId) {
                    logI(
                      '📞 [CallProvider] Realtime incoming call $callId terminated ($status)',
                    );
                    _incomingCall = null;
                    _ringtoneService.stop();
                    unawaited(IncomingCallCoordinator().endIncomingCall(callId));
                    notifyListeners();
                  } else if (_activeCall?.callId == callId &&
                      !_activeCall!.isTerminated) {
                    logI(
                      '📞 [CallProvider] Realtime active call $callId terminated ($status)',
                    );
                    _transitionToTerminal(
                      status == 'cancelled'
                          ? CallStatus.cancelled
                          : (status == 'missed'
                                ? CallStatus.missed
                                : (status == 'rejected'
                                      ? CallStatus.rejected
                                      : (status == 'busy'
                                            ? CallStatus.busy
                                            : (status == 'failed'
                                                  ? CallStatus.failed
                                                  : CallStatus.ended)))),
                    );
                  }
                }
              } catch (e) {
                logE(
                  '❌ [CallProvider] Error processing Realtime call event',
                  error: e,
                );
              }
            },
          ),
      onStatusChanged: (status, [error]) {
        logI('📡 [CallProvider] Realtime channel status: $status');
      },
    )..start();

    _watchPowerSyncIncomingCalls(userId);
  }

  void _watchPowerSyncIncomingCalls(String userId) {
    _powerSyncIncomingCallSub?.cancel();
    try {
      final powerSync = PowerSyncService();
      if (powerSync.isReady) {
        _powerSyncIncomingCallSub = powerSync.db
            .watch(
              'SELECT * FROM call_sessions WHERE receiver_id = ? AND status = ? ORDER BY created_at DESC LIMIT 1',
              parameters: [userId, 'calling'],
            )
            .listen((rows) {
              if (rows.isNotEmpty) {
                final row = rows.first;
                final call = CallModel.fromJson(row);
                logI(
                  '📞 [CallProvider] PowerSync detected incoming call: ${call.callId}',
                );
                handleIncomingCall(call);
              }
            });
      }
    } catch (e) {
      logW('⚠️ [CallProvider] PowerSync incoming call watcher note: $e');
    }
  }

  /// Handle incoming call offered via PushKit / FCM Data / Realtime
  Future<void> handleIncomingCall(CallModel call) async {
    final callId = call.callId;
    if (_handledCallIds.contains(callId)) {
      logI('🛡️ [CallProvider] Ignoring already handled call: $callId');
      return;
    }

    // If currently engaged in an active call, immediately respond as busy
    if (_activeCall != null && !_activeCall!.isTerminated) {
      logI('⚠️ [CallProvider] Busy in call, responding with busy to $callId');
      unawaited(_callApi.endCall(callId, reason: 'busy'));
      return;
    }

    _handledCallIds.add(callId);
    // Evict old entries after 2 minutes
    final evictTimer = Timer(const Duration(minutes: 2), () {
      _handledCallIds.remove(callId);
    });
    _pendingTimers.add(evictTimer);

    // Expose incoming call synchronously before profile enrichment so immediate
    // CallKit/notification Accept actions never see a null incomingCall window.
    _incomingCall = call;
    _ringtoneService.playIncomingRingtone(callId: callId);
    notifyListeners();

    // Trigger native OS CallKit / full-screen incoming UI
    unawaited(IncomingCallCoordinator().showIncomingCall(call));

    // Acknowledge ringing state to backend
    unawaited(_callApi.markRinging(callId));

    final enriched = await _enrichCallWithCallerProfile(call);
    if (_isDisposed) return;
    if (_incomingCall?.callId == callId &&
        (enriched.callerName != call.callerName ||
            enriched.callerAvatar != call.callerAvatar)) {
      _incomingCall = enriched;
      notifyListeners();
    }
  }

  /// Start an outgoing call
  Future<void> startCall({
    required String callerId,
    required String callerName,
    String? callerAvatar,
    required String receiverId,
    required String receiverName,
    String? receiverAvatar,
    required String chatId,
    required CallType type,
  }) async {
    final callId = const Uuid().v4();
    _handledCallIds.add(callId);

    _activeCall = CallModel(
      callId: callId,
      callerId: callerId,
      callerName: callerName,
      callerAvatar: callerAvatar,
      receiverId: receiverId,
      receiverName: receiverName,
      receiverAvatar: receiverAvatar,
      chatId: chatId,
      type: type,
      status: CallStatus.calling,
      startedAt: DateTime.now().toUtc(),
      isSpeakerOn: type == CallType.video,
    );

    _isMuted = false;
    _isCameraOff = false;
    _isRemoteMuted = false;
    _isRemoteCameraOff = false;
    _isSpeakerOn = type == CallType.video;
    _callStopwatch.reset();
    _isEnding = false;
    notifyListeners();

    // Play outgoing dialing ringback tone
    _ringtoneService.playOutgoingRingtone(callId: callId);

    // Create session in Supabase DB via authoritative RPC
    try {
      await _callApi.createCall(
        callId: callId,
        receiverId: receiverId,
        chatId: chatId,
        isVideo: type == CallType.video,
        metadata: {
          'caller_name': callerName,
          'caller_avatar': callerAvatar,
          'receiver_name': receiverName,
          'receiver_avatar': receiverAvatar,
        },
      );
    } catch (e) {
      logE('❌ [CallProvider] Failed to register call on server', error: e);
      _transitionToTerminal(CallStatus.failed);
      return;
    }

    if (_isDisposed ||
        _activeCall == null ||
        _activeCall!.callId != callId ||
        _activeCall!.isTerminated) {
      return;
    }

    // 45s safety timeout for unanswered outgoing call
    _outgoingRingTimeoutTimer?.cancel();
    _outgoingRingTimeoutTimer = Timer(const Duration(seconds: 45), () {
      if (_activeCall?.callId == callId &&
          _activeCall?.status == CallStatus.calling) {
        logI('⏱️ [CallProvider] Outgoing call timed out (45s)');
        endCall(reason: 'missed');
      }
    });

    // Initiate WebRTC peer negotiation
    final success = await _webrtcService.initiateCall(
      call: _activeCall!,
      onConnected: () {
        _onCallConnected();
      },
      onEnded: () {
        endCall(reason: 'ended');
      },
      onRejected: (reason) {
        final termStatus = reason.contains('busy')
            ? CallStatus.busy
            : CallStatus.rejected;
        _transitionToTerminal(termStatus);
      },
      onFailed: (error) {
        _transitionToTerminal(CallStatus.failed);
      },
    );

    if (!_isDisposed &&
        _activeCall != null &&
        !_activeCall!.isTerminated &&
        !success) {
      _transitionToTerminal(CallStatus.failed);
    }
  }

  /// Accept incoming call
  Future<void> acceptIncomingCall() async {
    if (_incomingCall == null) return;
    final call = _incomingCall!;
    _incomingCall = null;

    _ringtoneService.stop();
    unawaited(IncomingCallCoordinator().endIncomingCall(call.callId));

    _activeCall = call.copyWith(status: CallStatus.connecting);
    _isMuted = false;
    _isCameraOff = false;
    _isSpeakerOn = call.isVideo;
    _isEnding = false;
    notifyListeners();

    // Notify backend that user answered (connecting)
    await _callApi.answerCall(call.callId);

    if (_isDisposed ||
        _activeCall == null ||
        _activeCall!.callId != call.callId ||
        _activeCall!.isTerminated) {
      return;
    }

    final success = await _webrtcService.acceptCall(
      call: call,
      onConnected: () {
        _onCallConnected();
      },
      onEnded: () {
        endCall(reason: 'ended');
      },
      onFailed: (error) {
        logE('❌ [CallProvider] Accept call failed: $error');
        _transitionToTerminal(CallStatus.failed);
      },
    );

    if (!_isDisposed &&
        _activeCall != null &&
        !_activeCall!.isTerminated &&
        !success) {
      _transitionToTerminal(CallStatus.failed);
    }
  }

  /// Reject incoming call
  Future<void> rejectIncomingCall() async {
    if (_incomingCall == null) return;
    final call = _incomingCall!;
    final callId = call.callId;
    _incomingCall = null;
    _ringtoneService.stop();
    unawaited(IncomingCallCoordinator().endIncomingCall(callId));
    notifyListeners();

    await _callApi.endCall(
      callId,
      reason: 'rejected',
      receiverId: call.callerId,
    );
  }

  /// Internal handler when RTCPeerConnection enters connected state and media flows
  void _onCallConnected() {
    if (_activeCall == null || _activeCall!.isTerminated) return;
    _outgoingRingTimeoutTimer?.cancel();
    _outgoingRingTimeoutTimer = null;
    _ringtoneService.stop();

    _callStopwatch.reset();
    _callStopwatch.start();

    _startTicker();
    _startHeartbeat();

    _activeCall = _activeCall!.copyWith(
      status: CallStatus.connected,
      connectedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
    logI(
      '🎉 [CallProvider] Call ${_activeCall!.callId} connected & stopwatch started',
    );
  }

  void _startTicker() {
    _tickerTimer?.cancel();
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_callStopwatch.isRunning) {
        notifyListeners();
      }
    });
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_activeCall?.isConnected == true) {
        _callApi.sendHeartbeat(_activeCall!.callId);
      }
    });
  }

  void _transitionToTerminal(CallStatus terminalStatus) {
    _outgoingRingTimeoutTimer?.cancel();
    _outgoingRingTimeoutTimer = null;
    _tickerTimer?.cancel();
    _tickerTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _callStopwatch.stop();
    _ringtoneService.stop();

    if (!_isDisposed && _activeCall != null && !_activeCall!.isTerminated) {
      final terminatedCallId = _activeCall!.callId;
      _activeCall = _activeCall!.copyWith(
        status: terminalStatus,
        endedAt: DateTime.now().toUtc(),
        durationSeconds: callDurationSeconds,
      );
      notifyListeners();

      // Auto-exit screen after 1.5 seconds so user can see final status
      _autoExitTimer?.cancel();
      _autoExitTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!_isDisposed &&
            _activeCall?.callId == terminatedCallId &&
            _activeCall?.isTerminated == true) {
          _activeCall = null;
          notifyListeners();
        }
      });
    }
  }

  /// End active call idempotently
  Future<void> endCall({String reason = 'ended'}) async {
    if (_isEnding) return;
    _isEnding = true;

    _outgoingRingTimeoutTimer?.cancel();
    _outgoingRingTimeoutTimer = null;
    _tickerTimer?.cancel();
    _tickerTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _ringtoneService.stop();

    if (_incomingCall != null) {
      final incId = _incomingCall!.callId;
      _incomingCall = null;
      unawaited(IncomingCallCoordinator().endIncomingCall(incId));
    }

    final call = _activeCall;
    if (call != null) {
      _callStopwatch.stop();
      final targetUserId = _currentUserId == call.callerId
          ? call.receiverId
          : call.callerId;

      unawaited(IncomingCallCoordinator().endIncomingCall(call.callId));

      // WebRTC teardown FIRST (sends 'bye' signal while session is still active in DB!)
      try {
        await _webrtcService.endCall(targetUserId: targetUserId);
      } catch (e) {
        logW('⚠️ [CallProvider] WebRTC endCall note: $e');
      }

      // Authoritative DB termination AFTER WebRTC teardown
      await _callApi.endCall(
        call.callId,
        reason: reason,
        receiverId: targetUserId,
      );

      _transitionToTerminal(
        reason == 'cancelled'
            ? CallStatus.cancelled
            : (reason == 'missed' ? CallStatus.missed : CallStatus.ended),
      );
    }

    _incomingCall = null;
    _isEnding = false;
  }

  void toggleMute() {
    _isMuted = !_isMuted;
    final otherId = _activeCall != null
        ? (_currentUserId == _activeCall!.callerId
              ? _activeCall!.receiverId
              : _activeCall!.callerId)
        : null;
    _webrtcService.toggleMute(_isMuted, targetUserId: otherId);
    _activeCall = _activeCall?.copyWith(isMuted: _isMuted);
    notifyListeners();
  }

  void toggleCamera() {
    _isCameraOff = !_isCameraOff;
    final otherId = _activeCall != null
        ? (_currentUserId == _activeCall!.callerId
              ? _activeCall!.receiverId
              : _activeCall!.callerId)
        : null;
    _webrtcService.toggleCamera(_isCameraOff, targetUserId: otherId);
    _activeCall = _activeCall?.copyWith(isCameraOff: _isCameraOff);
    notifyListeners();
  }

  void toggleSpeaker() {
    _isSpeakerOn = !_isSpeakerOn;
    _webrtcService.setSpeakerphoneOn(_isSpeakerOn);
    _activeCall = _activeCall?.copyWith(isSpeakerOn: _isSpeakerOn);
    notifyListeners();
  }

  Future<void> switchCamera() async {
    await _webrtcService.switchCamera();
    notifyListeners();
  }

  Future<CallModel> _enrichCallWithCallerProfile(CallModel call) async {
    if (call.callerName.isNotEmpty &&
        call.callerName != 'User' &&
        call.callerAvatar != null &&
        call.callerAvatar!.isNotEmpty) {
      return call;
    }
    try {
      final powerSync = PowerSyncService();
      if (powerSync.isReady) {
        final rows = await powerSync.db.getAll(
          'SELECT username, display_name, profile_url FROM user_profiles WHERE user_id = ? OR id = ? LIMIT 1',
          [call.callerId, call.callerId],
        );
        if (rows.isNotEmpty) {
          final row = rows.first;
          final name = (row['display_name'] as String?)?.trim();
          final username = (row['username'] as String?)?.trim();
          final avatar = row['profile_url'] as String?;
          final resolved = (name != null && name.isNotEmpty)
              ? name
              : ((username != null && username.isNotEmpty)
                    ? username
                    : call.callerName);
          return call.copyWith(
            callerName: resolved,
            callerAvatar: avatar ?? call.callerAvatar,
          );
        }
      }
    } catch (_) {}
    return call;
  }

  /// Clear all state and stop services
  void clear() {
    _outgoingRingTimeoutTimer?.cancel();
    _tickerTimer?.cancel();
    _heartbeatTimer?.cancel();
    _autoExitTimer?.cancel();
    _autoExitTimer = null;
    _ringtoneService.stop();
    for (final t in _pendingTimers) {
      t.cancel();
    }
    _pendingTimers.clear();
    _incomingRealtimeSub?.disposeSync();
    _incomingRealtimeSub = null;
    _powerSyncIncomingCallSub?.cancel();
    _powerSyncIncomingCallSub = null;
    _webrtcService.endCall();
    _activeCall = null;
    _incomingCall = null;
    _isEnding = false;
    _currentUserId = null;
    notifyListeners();
  }

  /// Legacy alias for notification handlers
  Future<void> handleIncomingCallFromNotification(CallModel call) async {
    await handleIncomingCall(call);
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _outgoingRingTimeoutTimer?.cancel();
    _tickerTimer?.cancel();
    _heartbeatTimer?.cancel();
    _autoExitTimer?.cancel();
    _autoExitTimer = null;
    _ringtoneService.stop();
    for (final t in _pendingTimers) {
      t.cancel();
    }
    _pendingTimers.clear();
    _incomingRealtimeSub?.disposeSync();
    _incomingRealtimeSub = null;
    _powerSyncIncomingCallSub?.cancel();
    _powerSyncIncomingCallSub = null;
    _webrtcService.dispose();
    super.dispose();
  }
}
