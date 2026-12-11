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
import '../services/call_permission_service.dart';
import '../services/call_ringtone_service.dart';
import '../services/ice_server_service.dart';
import '../services/incoming_call_coordinator.dart';

class CallProvider extends ChangeNotifier with WidgetsBindingObserver {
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

  bool _isVideoSwapped = false;
  bool get isVideoSwapped => _isVideoSwapped;

  bool _isCallScreenVisible = false;
  bool get isCallScreenVisible => _isCallScreenVisible;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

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

  /// Track whether CallScreen is currently on top (used to show/hide minimized call bar)
  void setCallScreenVisible(bool visible) {
    if (_isCallScreenVisible == visible) return;
    _isCallScreenVisible = visible;
    notifyListeners();
  }

  /// Swap local and remote video feeds during a connected video call
  void toggleVideoSwap() {
    _isVideoSwapped = !_isVideoSwapped;
    notifyListeners();
  }

  /// Dismiss a terminated call immediately (e.g. user taps Close on failed/ended card)
  void dismissTerminatedCall() {
    _autoExitTimer?.cancel();
    _autoExitTimer = null;
    if (_activeCall != null && _activeCall!.isTerminated) {
      _activeCall = null;
      _errorMessage = null;
      notifyListeners();
    }
  }

  bool _observerAttached = false;

  /// Initialize listener for current user
  void initialize({required String userId}) {
    if (_currentUserId == userId && _incomingRealtimeSub != null) return;
    _currentUserId = userId;

    if (!_observerAttached) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _observerAttached = true;
      } catch (_) {}
    }

    _setupIncomingCallSubscription(userId);
    if (_injectedSupabaseClient == null) {
      unawaited(IceServerService().getIceServers());
      unawaited(_pollPendingIncomingCall(userId));
    }

    _webrtcService.onLocalStreamReceived = (_) {
      logI('🎥 [CallProvider] Local media stream attached');
      notifyListeners();
    };

    _webrtcService.onRemoteStreamReceived = (_) {
      logI('🎥 [CallProvider] Remote media stream attached');
      notifyListeners();
    };

    _webrtcService.onLocalCameraFallback = () {
      if (!_isCameraOff) {
        _isCameraOff = true;
        _activeCall = _activeCall?.copyWith(isCameraOff: true);
        notifyListeners();
      }
    };

    _webrtcService.onRemoteMuteChanged = (muted) {
      _isRemoteMuted = muted;
      notifyListeners();
    };

    _webrtcService.onRemoteCameraChanged = (camOff) {
      _isRemoteCameraOff = camOff;
      notifyListeners();
    };

    _webrtcService.onSessionStatusChanged = (status) {
      if (_activeCall == null || _activeCall!.isTerminated) return;
      if (_activeCall!.isConnected) return;
      if (status == CallStatus.connecting) {
        unawaited(_ringtoneService.stop());
      }
      if (status == CallStatus.ringing || status == CallStatus.connecting) {
        if (_activeCall!.status != status) {
          _activeCall = _activeCall!.copyWith(status: status);
          notifyListeners();
        }
      }
    };

    _webrtcService.onReconnectingChanged = (isReconnecting) {
      if (_activeCall == null || _activeCall!.isTerminated) return;
      if (isReconnecting && _activeCall!.status == CallStatus.connected) {
        _activeCall = _activeCall!.copyWith(status: CallStatus.reconnecting);
        notifyListeners();
      } else if (!isReconnecting &&
          _activeCall!.status == CallStatus.reconnecting) {
        _activeCall = _activeCall!.copyWith(status: CallStatus.connected);
        notifyListeners();
      }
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
      clientResolver: () => _injectedSupabaseClient ?? Supabase.instance.client,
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
                    _activeCall?.callId == callId &&
                    !_activeCall!.isTerminated &&
                    !_activeCall!.isConnected &&
                    (status == 'ringing' || status == 'connecting')) {
                  if (status == 'connecting') {
                    unawaited(_ringtoneService.stop());
                  }
                  final nextStatus = status == 'ringing'
                      ? CallStatus.ringing
                      : CallStatus.connecting;
                  if (_activeCall!.status != nextStatus) {
                    _activeCall = _activeCall!.copyWith(status: nextStatus);
                    notifyListeners();
                  }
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
                    unawaited(
                      IncomingCallCoordinator().endIncomingCall(callId),
                    );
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
        if (status == RealtimeSubscribeStatus.subscribed &&
            _injectedSupabaseClient == null &&
            !_isDisposed &&
            _currentUserId == userId) {
          unawaited(_pollPendingIncomingCall(userId));
        }
      },
    )..start();

    _watchPowerSyncIncomingCalls(userId);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !_isDisposed &&
        _currentUserId != null &&
        _injectedSupabaseClient == null) {
      unawaited(_pollPendingIncomingCall(_currentUserId!));
    }
  }

  Future<void> _pollPendingIncomingCall(String userId) async {
    if (_isDisposed ||
        userId.isEmpty ||
        (_activeCall != null && !_activeCall!.isTerminated) ||
        _incomingCall != null) {
      return;
    }
    try {
      final client = _injectedSupabaseClient ?? Supabase.instance.client;
      if (client.auth.currentSession == null) return;
      final cutoff = DateTime.now()
          .toUtc()
          .subtract(const Duration(seconds: 55))
          .toIso8601String();
      final rows = await client
          .from('call_sessions')
          .select('*')
          .eq('receiver_id', userId)
          .inFilter('status', ['calling', 'ringing'])
          .gte('started_at', cutoff)
          .order('created_at', ascending: false)
          .limit(1);
      if (_isDisposed || _currentUserId != userId) return;
      if (rows.isNotEmpty) {
        final call = CallModel.fromJson(Map<String, dynamic>.from(rows.first));
        if (!_handledCallIds.contains(call.callId)) {
          logI(
            '📞 [CallProvider] Direct poll recovered incoming call: ${call.callId}',
          );
          unawaited(handleIncomingCall(call));
        }
      }
    } catch (_) {}
  }

  void _watchPowerSyncIncomingCalls(String userId) {
    _powerSyncIncomingCallSub?.cancel();
    unawaited(_attachPowerSyncIncomingWatcher(userId));
  }

  Future<void> _attachPowerSyncIncomingWatcher(String userId) async {
    try {
      final powerSync = PowerSyncService();
      if (!powerSync.isReady) {
        try {
          await powerSync.waitForReady().timeout(const Duration(seconds: 20));
        } catch (_) {
          return;
        }
      }
      if (_isDisposed || _currentUserId != userId || !powerSync.isReady) return;
      _powerSyncIncomingCallSub?.cancel();
      _powerSyncIncomingCallSub = powerSync.db
          .watch(
            'SELECT * FROM call_sessions WHERE receiver_id = ? AND status IN (?, ?) ORDER BY created_at DESC LIMIT 1',
            parameters: [userId, 'calling', 'ringing'],
          )
          .listen((rows) {
            if (rows.isNotEmpty) {
              final row = rows.first;
              final call = CallModel.fromJson(row);
              // Ignore stale offline PowerSync rows older than 55s to prevent ghost ringing
              if (call.startedAt != null &&
                  DateTime.now().toUtc().difference(call.startedAt!).inSeconds >
                      55) {
                return;
              }
              logI(
                '📞 [CallProvider] PowerSync detected incoming call: ${call.callId}',
              );
              handleIncomingCall(call);
            }
          });
    } catch (e) {
      logW('⚠️ [CallProvider] PowerSync incoming call watcher note: $e');
    }
  }

  /// Handle incoming call offered via PushKit / FCM Data / Realtime
  Future<void> handleIncomingCall(
    CallModel call, {
    bool showSystemUi = true,
  }) async {
    final callId = call.callId;
    if (callId.isEmpty || call.isTerminated) return;
    if (_currentUserId != null && call.callerId == _currentUserId) return;

    // Stale incoming call guard (ignore calls older than 55 seconds)
    if (call.startedAt != null &&
        DateTime.now().toUtc().difference(call.startedAt!).inSeconds > 55) {
      logI('🛡️ [CallProvider] Ignoring stale incoming call: $callId');
      return;
    }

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
    notifyListeners();

    if (showSystemUi) {
      unawaited(_presentIncomingCallAlerts(call));
      // Acknowledge ringing state to backend
      unawaited(_callApi.markRinging(callId));
    }

    final enriched = await _enrichCallWithCallerProfile(call);
    if (_isDisposed) return;
    if (_incomingCall?.callId == callId &&
        (enriched.callerName != call.callerName ||
            enriched.callerAvatar != call.callerAvatar)) {
      _incomingCall = enriched;
      notifyListeners();
    }
  }

  Future<void> _presentIncomingCallAlerts(CallModel call) async {
    final callId = call.callId;
    final hasNotif = await CallPermissionService().hasNotificationPermission();
    final shown = await IncomingCallCoordinator().showIncomingCall(call);
    if (_isDisposed || _incomingCall?.callId != callId) return;
    if (!hasNotif || !shown) {
      await _ringtoneService.playIncomingRingtone(
        callId: callId,
        forceInApp: true,
      );
    } else {
      await _ringtoneService.playIncomingRingtone(callId: callId);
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
    if (_activeCall != null && !_activeCall!.isTerminated) {
      logW('⚠️ [CallProvider] Ignoring startCall: another call is active');
      return;
    }
    if (receiverId.isEmpty || receiverId == callerId) {
      logW('⚠️ [CallProvider] Invalid call recipient');
      return;
    }

    _autoExitTimer?.cancel();
    _autoExitTimer = null;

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
    _isVideoSwapped = false;
    _isSpeakerOn = type == CallType.video;
    _errorMessage = null;
    _callStopwatch.reset();
    _isEnding = false;
    notifyListeners();

    // Pre-warm WebRTC WARP engine, video renderers, & ICE cache concurrently with RPC
    final prewarmFuture = _webrtcService.prewarm();

    // Play outgoing dialing ringback tone
    unawaited(_ringtoneService.playOutgoingRingtone(callId: callId));

    // Create session in Supabase DB via authoritative RPC
    final callMeta = {
      'caller_name': callerName,
      'caller_avatar': callerAvatar,
      'receiver_name': receiverName,
      'receiver_avatar': receiverAvatar,
    };
    try {
      await _callApi.createCall(
        callId: callId,
        receiverId: receiverId,
        chatId: chatId,
        isVideo: type == CallType.video,
        metadata: callMeta,
      );
      await prewarmFuture;
    } catch (e) {
      final errStr = e.toString();
      var recovered = false;
      if (errStr.contains('Another call is already in progress')) {
        recovered = await _cleanupStaleOutgoingCall(callerId);
        if (recovered &&
            !_isDisposed &&
            _activeCall?.callId == callId &&
            !_activeCall!.isTerminated) {
          try {
            await _callApi.createCall(
              callId: callId,
              receiverId: receiverId,
              chatId: chatId,
              isVideo: type == CallType.video,
              metadata: callMeta,
            );
          } catch (retryErr) {
            logE(
              '❌ [CallProvider] Failed to register call on server retry',
              error: retryErr,
            );
            _transitionToTerminal(
              CallStatus.failed,
              errorMessage: 'Another call is still ending. Please try again.',
            );
            return;
          }
        }
      }
      if (!recovered) {
        logE('❌ [CallProvider] Failed to register call on server', error: e);
        _transitionToTerminal(
          CallStatus.failed,
          errorMessage: 'Unable to reach server. Check your connection.',
        );
        return;
      }
    }

    if (_isDisposed ||
        _isEnding ||
        _activeCall == null ||
        _activeCall!.callId != callId ||
        _activeCall!.isTerminated) {
      return;
    }

    // 45s safety timeout for unanswered outgoing call
    _outgoingRingTimeoutTimer?.cancel();
    _outgoingRingTimeoutTimer = Timer(const Duration(seconds: 45), () {
      if (_activeCall?.callId == callId &&
          (_activeCall?.status == CallStatus.calling ||
              _activeCall?.status == CallStatus.ringing)) {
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
        _transitionToTerminal(CallStatus.failed, errorMessage: error);
      },
    );

    if (!_isDisposed &&
        _activeCall != null &&
        _activeCall!.callId == callId &&
        !_activeCall!.isTerminated &&
        !success) {
      _transitionToTerminal(
        CallStatus.failed,
        errorMessage: _errorMessage ?? 'Could not connect call',
      );
    }
  }

  /// Cleans up any orphaned non-connected outgoing session left by an abrupt app kill
  Future<bool> _cleanupStaleOutgoingCall(String callerId) async {
    try {
      final client = _injectedSupabaseClient ?? Supabase.instance.client;
      final stale = await client
          .from('call_sessions')
          .select('id, status')
          .eq('caller_id', callerId)
          .inFilter('status', ['calling', 'ringing', 'connecting'])
          .limit(3);
      var cleaned = false;
      for (final row in stale) {
        final id = row['id']?.toString();
        if (id != null && id.isNotEmpty) {
          await _callApi.endCall(id, reason: 'cancelled');
          cleaned = true;
        }
      }
      return cleaned;
    } catch (_) {
      return false;
    }
  }

  /// Accept incoming call
  Future<void> acceptIncomingCall() async {
    if (_incomingCall == null) return;
    final call = _incomingCall!;
    _incomingCall = null;

    _autoExitTimer?.cancel();
    _autoExitTimer = null;

    // Synchronously transition into connecting before any awaits so immediate
    // callers / UI / cancellation checks observe connecting state.
    _activeCall = call.copyWith(status: CallStatus.connecting);
    _isMuted = false;
    _isCameraOff = false;
    _isRemoteMuted = false;
    _isRemoteCameraOff = false;
    _isVideoSwapped = false;
    _isSpeakerOn = call.isVideo;
    _errorMessage = null;
    _isEnding = false;
    notifyListeners();

    unawaited(_ringtoneService.stop());
    await IncomingCallCoordinator().markIncomingCallAccepted(call);

    if (_isDisposed ||
        _isEnding ||
        _activeCall == null ||
        _activeCall!.callId != call.callId ||
        _activeCall!.isTerminated) {
      return;
    }

    // Start WebRTC WARP + renderer + ICE prewarm concurrently with permissions & RPC
    final prewarmFuture = _webrtcService.prewarm();

    // Request permissions headlessly if arriving from CallKit / notification tap
    final hasMic = await CallPermissionService().requestHeadlessPermissions(
      isVideo: call.isVideo,
    );
    if (!hasMic &&
        !_isDisposed &&
        !_isEnding &&
        _activeCall?.callId == call.callId &&
        !_activeCall!.isTerminated) {
      await _callApi.endCall(
        call.callId,
        reason: 'failed',
        receiverId: call.callerId,
      );
      _transitionToTerminal(
        CallStatus.failed,
        errorMessage: 'Microphone permission is required to answer calls.',
      );
      return;
    }

    if (_isDisposed ||
        _isEnding ||
        _activeCall == null ||
        _activeCall!.callId != call.callId ||
        _activeCall!.isTerminated) {
      return;
    }

    // Notify backend that user answered (connecting) while finishing prewarm
    await Future.wait([_callApi.answerCall(call.callId), prewarmFuture]);

    if (_isDisposed ||
        _isEnding ||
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
        _transitionToTerminal(CallStatus.failed, errorMessage: error);
      },
    );

    if (!_isDisposed &&
        _activeCall != null &&
        _activeCall!.callId == call.callId &&
        !_activeCall!.isTerminated &&
        !success) {
      _transitionToTerminal(
        CallStatus.failed,
        errorMessage: _errorMessage ?? 'Could not connect call',
      );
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

    if (!_callStopwatch.isRunning) {
      _callStopwatch.reset();
      _callStopwatch.start();
    }

    _startTicker();
    _startHeartbeat();

    unawaited(IncomingCallCoordinator().markCallConnected(_activeCall!.callId));

    // Explicitly enforce audio route for BOTH video (speaker/BT) & voice (earpiece/BT)
    // and re-sync briefly after CallKit Telecom state transition finishes.
    final wantSpeaker = _isSpeakerOn;
    unawaited(
      _webrtcService.setSpeakerphoneOn(
        wantSpeaker,
        preferBluetooth: wantSpeaker,
      ),
    );
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!_isDisposed &&
          _activeCall != null &&
          !_activeCall!.isTerminated &&
          _activeCall!.isConnected) {
        unawaited(
          _webrtcService.setSpeakerphoneOn(
            _isSpeakerOn,
            preferBluetooth: _isSpeakerOn,
          ),
        );
      }
    });

    _activeCall = _activeCall!.copyWith(
      status: CallStatus.connected,
      connectedAt: _activeCall!.connectedAt ?? DateTime.now().toUtc(),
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
      final status = _activeCall?.status;
      if (status == CallStatus.connected || status == CallStatus.reconnecting) {
        _callApi.sendHeartbeat(_activeCall!.callId);
      }
    });
  }

  void _transitionToTerminal(
    CallStatus terminalStatus, {
    String? errorMessage,
  }) {
    _outgoingRingTimeoutTimer?.cancel();
    _outgoingRingTimeoutTimer = null;
    _tickerTimer?.cancel();
    _tickerTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _callStopwatch.stop();
    _ringtoneService.stop();

    if (errorMessage != null) {
      _errorMessage = errorMessage;
    }

    if (!_isDisposed && _activeCall != null && !_activeCall!.isTerminated) {
      final terminatedCallId = _activeCall!.callId;
      final targetUserId = _currentUserId == _activeCall!.callerId
          ? _activeCall!.receiverId
          : _activeCall!.callerId;

      _activeCall = _activeCall!.copyWith(
        status: terminalStatus,
        endedAt: DateTime.now().toUtc(),
        durationSeconds: callDurationSeconds,
      );
      notifyListeners();

      unawaited(IncomingCallCoordinator().endIncomingCall(terminatedCallId));

      // Ensure WebRTC hardware & signaling are ALWAYS released on any terminal transition
      if (!_isEnding) {
        unawaited(_webrtcService.endCall(targetUserId: targetUserId));
      }

      // Auto-exit screen after brief delay so user can read final status
      final exitDelay = terminalStatus == CallStatus.failed
          ? const Duration(milliseconds: 2400)
          : const Duration(milliseconds: 1500);
      _autoExitTimer?.cancel();
      _autoExitTimer = Timer(exitDelay, () {
        if (!_isDisposed &&
            _activeCall?.callId == terminatedCallId &&
            _activeCall?.isTerminated == true) {
          _activeCall = null;
          _errorMessage = null;
          notifyListeners();
        }
      });
    }
  }

  /// End active call idempotently
  Future<void> endCall({String reason = 'ended'}) async {
    if (_activeCall != null && _activeCall!.isTerminated) {
      // Do not wipe terminal status early on duplicate/trailing callbacks;
      // explicit user Close button calls dismissTerminatedCall().
      return;
    }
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

      // Normalize caller hangup before connection to 'cancelled' so receiver gets call_cancelled push
      final effectiveReason =
          (reason == 'ended' &&
              call.connectedAt == null &&
              _currentUserId == call.callerId)
          ? 'cancelled'
          : reason;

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
        reason: effectiveReason,
        receiverId: targetUserId,
      );

      _transitionToTerminal(
        effectiveReason == 'cancelled'
            ? CallStatus.cancelled
            : (effectiveReason == 'missed'
                  ? CallStatus.missed
                  : (effectiveReason == 'rejected'
                        ? CallStatus.rejected
                        : (effectiveReason == 'failed'
                              ? CallStatus.failed
                              : CallStatus.ended))),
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
    unawaited(
      _webrtcService.setSpeakerphoneOn(_isSpeakerOn, preferBluetooth: false),
    );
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
    unawaited(_webrtcService.endCall());
    _activeCall = null;
    _incomingCall = null;
    _errorMessage = null;
    _isCallScreenVisible = false;
    _isVideoSwapped = false;
    _isEnding = false;
    _currentUserId = null;
    notifyListeners();
  }

  /// Legacy alias for notification handlers
  Future<void> handleIncomingCallFromNotification(
    CallModel call, {
    bool showSystemUi = true,
  }) async {
    await handleIncomingCall(call, showSystemUi: showSystemUi);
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
    if (_observerAttached) {
      _observerAttached = false;
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
    }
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
