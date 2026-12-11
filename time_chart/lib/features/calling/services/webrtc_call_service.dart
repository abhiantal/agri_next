// ==============================================================================
// FILE: lib/features/calling/services/webrtc_call_service.dart
// PURPOSE: Hardened WebRTC Engine with Session-Isolated Signaling & Security
// ==============================================================================

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';
import 'call_session.dart';
import 'call_api_service.dart';
import 'ice_server_service.dart';
import 'signaling_service.dart';

class WebRTCCallService {
  static final WebRTCCallService _instance = WebRTCCallService._internal();
  factory WebRTCCallService() => _instance;
  WebRTCCallService._internal();

  RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  RTCVideoRenderer get localRenderer => _localRenderer;
  RTCVideoRenderer get remoteRenderer => _remoteRenderer;

  final CallApiService _callApi = CallApiService();
  final IceServerService _iceService = IceServerService();
  final SignalingService _signalingService = SignalingService();

  CallSession? _activeSession;
  String? _currentCallId;
  Completer<String?>? _pendingOfferCompleter;
  Future<void>? _initRenderersFuture;
  bool _renderersInitialized = false;
  bool get areRenderersInitialized => _renderersInitialized;

  Function(MediaStream stream)? onLocalStreamReceived;
  Function(MediaStream stream)? onRemoteStreamReceived;
  Function(bool isMuted)? onRemoteMuteChanged;
  Function(bool isCameraOff)? onRemoteCameraChanged;
  Function()? onLocalCameraFallback;
  Function(CallStatus status)? onSessionStatusChanged;
  Function(bool isReconnecting)? onReconnectingChanged;

  final bool _isScreenSharing = false;
  bool get isScreenSharing => _isScreenSharing;

  /// Pre-warm WebRTC runtime (WARP 2-RTT handshake + Android communication ADM),
  /// video renderers, and ICE servers before or alongside call RPCs.
  Future<void> prewarm() async {
    try {
      await _ensureWebRTCInitialized();
      await Future.wait([initializeRenderers(), _iceService.getIceServers()]);
    } catch (_) {}
  }

  Future<void> _ensureWebRTCInitialized() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (WebRTC.initialized) return;
    try {
      await WebRTC.initialize(
        options: <String, dynamic>{
          'enableWARP': true,
          'androidUseHardwareAudioProcessing': true,
          'androidAudioConfiguration': AndroidAudioConfiguration.communication
              .toMap(),
          'audioSampleRate': 48000,
        },
      );
    } catch (e) {
      logW('⚠️ [WebRTCCallService] WebRTC.initialize note: $e');
    }
  }

  /// Initialize video renderers safely (coalesces concurrent attempts and resets
  /// failed renderers so RTCVideoRenderer's internal Completer never deadlocks).
  Future<void> initializeRenderers() {
    if (_renderersInitialized &&
        _localRenderer.textureId != null &&
        _remoteRenderer.textureId != null) {
      return Future.value();
    }
    if (_initRenderersFuture != null) {
      return _initRenderersFuture!;
    }
    final future = _doInitializeRenderers();
    _initRenderersFuture = future;
    future.whenComplete(() {
      if (identical(_initRenderersFuture, future)) {
        _initRenderersFuture = null;
      }
    });
    return future;
  }

  Future<void> _doInitializeRenderers() async {
    try {
      if (_localRenderer.textureId == null) {
        await _localRenderer.initialize();
      }
      if (_remoteRenderer.textureId == null) {
        await _remoteRenderer.initialize();
      }
      _renderersInitialized =
          _localRenderer.textureId != null && _remoteRenderer.textureId != null;
      logI('✅ [WebRTCCallService] Video renderers initialized successfully');
    } catch (e) {
      _renderersInitialized = false;
      // Discard partially-initialized renderers whose internal Completer never completed
      _localRenderer = RTCVideoRenderer();
      _remoteRenderer = RTCVideoRenderer();
      logE(
        '❌ [WebRTCCallService] Failed to initialize video renderers',
        error: e,
      );
    }
  }

  /// Start a call as Caller
  Future<bool> initiateCall({
    required CallModel call,
    required Function() onConnected,
    required Function() onEnded,
    required Function(String reason) onRejected,
    required Function(String error) onFailed,
  }) async {
    await endCall(); // Ensure any previous session is fully cleaned up
    _currentCallId = call.callId;

    await _ensureWebRTCInitialized();
    final prepResults = await Future.wait<dynamic>([
      _configureAndroidAudioForCall(),
      initializeRenderers(),
      _iceService.getIceServers(),
    ]);
    if (_currentCallId != call.callId) return false;

    final iceServers = prepResults[2] as List<Map<String, dynamic>>;

    final session = CallSession(
      callId: call.callId,
      isVideo: call.isVideo,
      isCaller: true,
      localRenderer: _localRenderer,
      remoteRenderer: _remoteRenderer,
      onLocalCandidate: (candidate) {
        if (_currentCallId == call.callId) {
          _signalingService.sendCandidate(
            callId: call.callId,
            toUser: call.receiverId,
            candidate: candidate,
          );
        }
      },
      onConnected: () {
        if (_currentCallId == call.callId) {
          _signalingService.stopCatchUpSync();
          unawaited(_callApi.markConnected(call.callId));
          onConnected();
        }
      },
      onFailed: (reason) {
        if (_currentCallId == call.callId) {
          onFailed(reason);
        }
      },
      onEnded: () {
        if (_currentCallId == call.callId) {
          onEnded();
        }
      },
      onLocalStreamReady: (stream) {
        if (_currentCallId == call.callId) {
          onLocalStreamReceived?.call(stream);
        }
      },
      onLocalCameraFallback: () {
        if (_currentCallId == call.callId) {
          onLocalCameraFallback?.call();
        }
      },
      onReconnectingChanged: (isReconnecting) {
        if (_currentCallId == call.callId) {
          onReconnectingChanged?.call(isReconnecting);
        }
      },
      onRenegotiationOffer: (sdp) {
        if (_currentCallId == call.callId) {
          unawaited(
            _signalingService.sendSignal(
              callId: call.callId,
              toUser: call.receiverId,
              type: 'offer',
              payload: {
                'sdp': sdp,
                'isVideo': call.isVideo,
                'renegotiation': true,
              },
            ),
          );
        }
      },
      onRemoteStreamReceived: (stream) {
        if (_currentCallId == call.callId) {
          onRemoteStreamReceived?.call(stream);
        }
      },
    );

    _activeSession = session;
    final ready = await session.initialize(iceServers);
    if (_currentCallId != call.callId) {
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      return false;
    }
    if (!ready) {
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      onFailed('Microphone or camera access unavailable');
      return false;
    }

    // Subscribe to signaling for this call
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';
    await _signalingService.subscribe(
      callId: call.callId,
      currentUserId: currentUserId,
      onSignalReceived: (type, payload, fromUser) async {
        if (_currentCallId != call.callId) return;

        if (type == 'answer') {
          final sdp = payload['sdp']?.toString();
          final isRenegotiation = payload['renegotiation'] == true;
          if (sdp != null && sdp.isNotEmpty) {
            await session.handleRemoteAnswer(
              sdp,
              isRenegotiation: isRenegotiation,
            );
          }
        } else if (type == 'candidate') {
          final candidates = payload['candidates'] as List<dynamic>?;
          if (candidates != null) {
            for (final c in candidates) {
              if (c is Map) {
                await session.addRemoteCandidate(Map<String, dynamic>.from(c));
              }
            }
          }
        } else if (type == 'media_state') {
          final isMuted = payload['isMuted'] as bool?;
          final isCameraOff = payload['isCameraOff'] as bool?;
          if (isMuted != null) onRemoteMuteChanged?.call(isMuted);
          if (isCameraOff != null) onRemoteCameraChanged?.call(isCameraOff);
        } else if (type == 'bye') {
          onEnded();
        }
      },
      onStatusChanged: (status) {
        if (_currentCallId != call.callId) return;
        if (status == CallStatus.ringing || status == CallStatus.connecting) {
          onSessionStatusChanged?.call(status);
        } else if (status == CallStatus.rejected) {
          onRejected('Call declined');
        } else if (status == CallStatus.busy) {
          onRejected('User busy');
        } else if (status == CallStatus.ended ||
            status == CallStatus.missed ||
            status == CallStatus.cancelled) {
          onEnded();
        } else if (status == CallStatus.failed) {
          onFailed('Call failed');
        }
      },
    );

    if (_currentCallId != call.callId) {
      await _signalingService.unsubscribe();
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      return false;
    }

    // Create SDP offer
    final offerSdp = await session.createOffer();
    if (_currentCallId != call.callId) {
      await _signalingService.unsubscribe();
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      return false;
    }
    if (offerSdp == null || offerSdp.isEmpty) {
      onFailed('SDP offer generation failed');
      return false;
    }

    // Send offer signal via persisted call_signals table
    await _signalingService.sendSignal(
      callId: call.callId,
      toUser: call.receiverId,
      type: 'offer',
      payload: {'sdp': offerSdp, 'isVideo': call.isVideo},
    );

    if (_currentCallId != call.callId) return false;

    // Route speakerphone cleanly on video vs earpiece/headset on voice
    await setSpeakerphoneOn(call.isVideo, preferBluetooth: true);
    return true;
  }

  /// Accept incoming call as Receiver
  Future<bool> acceptCall({
    required CallModel call,
    required Function() onConnected,
    required Function() onEnded,
    required Function(String error) onFailed,
  }) async {
    await endCall();
    _currentCallId = call.callId;

    await _ensureWebRTCInitialized();
    final prepResults = await Future.wait<dynamic>([
      _configureAndroidAudioForCall(),
      initializeRenderers(),
      _iceService.getIceServers(),
    ]);
    if (_currentCallId != call.callId) return false;

    final iceServers = prepResults[2] as List<Map<String, dynamic>>;

    final session = CallSession(
      callId: call.callId,
      isVideo: call.isVideo,
      isCaller: false,
      localRenderer: _localRenderer,
      remoteRenderer: _remoteRenderer,
      onLocalCandidate: (candidate) {
        if (_currentCallId == call.callId) {
          _signalingService.sendCandidate(
            callId: call.callId,
            toUser: call.callerId,
            candidate: candidate,
          );
        }
      },
      onConnected: () {
        if (_currentCallId == call.callId) {
          _signalingService.stopCatchUpSync();
          unawaited(_callApi.markConnected(call.callId));
          onConnected();
        }
      },
      onFailed: (reason) {
        if (_currentCallId == call.callId) {
          onFailed(reason);
        }
      },
      onEnded: () {
        if (_currentCallId == call.callId) {
          onEnded();
        }
      },
      onLocalStreamReady: (stream) {
        if (_currentCallId == call.callId) {
          onLocalStreamReceived?.call(stream);
        }
      },
      onLocalCameraFallback: () {
        if (_currentCallId == call.callId) {
          onLocalCameraFallback?.call();
        }
      },
      onReconnectingChanged: (isReconnecting) {
        if (_currentCallId == call.callId) {
          onReconnectingChanged?.call(isReconnecting);
        }
      },
      onRemoteStreamReceived: (stream) {
        if (_currentCallId == call.callId) {
          onRemoteStreamReceived?.call(stream);
        }
      },
    );

    _activeSession = session;

    final completerOffer = Completer<String?>();
    _pendingOfferCompleter = completerOffer;

    // Subscribe to signaling CONCURRENTLY with hardware media init so caller's
    // offer & ICE candidates begin arriving before getUserMedia even finishes.
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';
    final signalingFuture = _signalingService.subscribe(
      callId: call.callId,
      currentUserId: currentUserId,
      onSignalReceived: (type, payload, fromUser) async {
        if (_currentCallId != call.callId) return;

        if (type == 'offer') {
          final sdp = payload['sdp']?.toString();
          final isRenegotiation = payload['renegotiation'] == true;
          if (sdp != null && sdp.isNotEmpty) {
            if (!completerOffer.isCompleted) {
              completerOffer.complete(sdp);
            } else if (isRenegotiation) {
              final reAnswer = await session.createAnswer(sdp);
              if (reAnswer != null &&
                  reAnswer.isNotEmpty &&
                  _currentCallId == call.callId) {
                await _signalingService.sendSignal(
                  callId: call.callId,
                  toUser: call.callerId,
                  type: 'answer',
                  payload: {'sdp': reAnswer, 'renegotiation': true},
                );
              }
            }
          }
        } else if (type == 'candidate') {
          final candidates = payload['candidates'] as List<dynamic>?;
          if (candidates != null) {
            for (final c in candidates) {
              if (c is Map) {
                await session.addRemoteCandidate(Map<String, dynamic>.from(c));
              }
            }
          }
        } else if (type == 'media_state') {
          final isMuted = payload['isMuted'] as bool?;
          final isCameraOff = payload['isCameraOff'] as bool?;
          if (isMuted != null) onRemoteMuteChanged?.call(isMuted);
          if (isCameraOff != null) onRemoteCameraChanged?.call(isCameraOff);
        } else if (type == 'bye') {
          if (!completerOffer.isCompleted) completerOffer.complete(null);
          onEnded();
        }
      },
      onStatusChanged: (status) {
        if (_currentCallId != call.callId) return;
        if (status == CallStatus.ended ||
            status == CallStatus.cancelled ||
            status == CallStatus.missed) {
          if (!completerOffer.isCompleted) completerOffer.complete(null);
          onEnded();
        } else if (status == CallStatus.failed) {
          if (!completerOffer.isCompleted) completerOffer.complete(null);
          onFailed('Call failed');
        }
      },
    );

    final initResults = await Future.wait<dynamic>([
      session.initialize(iceServers),
      signalingFuture,
    ]);
    final ready = initResults[0] as bool;

    if (_currentCallId != call.callId) {
      if (!completerOffer.isCompleted) completerOffer.complete(null);
      _pendingOfferCompleter = null;
      await _signalingService.unsubscribe();
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      return false;
    }
    if (!ready) {
      if (!completerOffer.isCompleted) completerOffer.complete(null);
      _pendingOfferCompleter = null;
      await _signalingService.unsubscribe();
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      onFailed('Microphone or camera access unavailable');
      return false;
    }

    // Wait up to 15s for offer signal (with periodic catch-up sync running)
    final offerSdp = await completerOffer.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
    if (identical(_pendingOfferCompleter, completerOffer)) {
      _pendingOfferCompleter = null;
    }

    if (_currentCallId != call.callId) {
      await _signalingService.unsubscribe();
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      return false;
    }

    if (offerSdp == null || offerSdp.isEmpty) {
      logE(
        '❌ [WebRTCCallService] No SDP offer received within 15s for call: ${call.callId}',
      );
      onFailed('Could not retrieve call offer');
      return false;
    }

    // Generate answer
    final answerSdp = await session.createAnswer(offerSdp);
    if (_currentCallId != call.callId) {
      await _signalingService.unsubscribe();
      await session.dispose();
      if (identical(_activeSession, session)) _activeSession = null;
      return false;
    }
    if (answerSdp == null || answerSdp.isEmpty) {
      onFailed('Failed to create SDP answer');
      return false;
    }

    // Send answer signal
    await _signalingService.sendSignal(
      callId: call.callId,
      toUser: call.callerId,
      type: 'answer',
      payload: {'sdp': answerSdp},
    );

    if (_currentCallId != call.callId) return false;

    // Enforce explicit route for BOTH video (speaker/BT) and voice (earpiece/BT)
    // so Android never keeps speakerphone stuck on from a prior call or ringtone.
    await setSpeakerphoneOn(call.isVideo, preferBluetooth: true);
    return true;
  }

  /// Toggle audio mute and broadcast media state
  void toggleMute(bool isMuted, {String? targetUserId}) {
    _activeSession?.toggleMute(isMuted);
    if (_currentCallId != null && targetUserId != null) {
      _signalingService.sendSignal(
        callId: _currentCallId!,
        toUser: targetUserId,
        type: 'media_state',
        payload: {'isMuted': isMuted},
      );
    }
  }

  /// Toggle camera on/off and broadcast media state
  void toggleCamera(bool isCameraOff, {String? targetUserId}) {
    _activeSession?.toggleCamera(isCameraOff);
    if (_currentCallId != null && targetUserId != null) {
      _signalingService.sendSignal(
        callId: _currentCallId!,
        toUser: targetUserId,
        type: 'media_state',
        payload: {'isCameraOff': isCameraOff},
      );
    }
  }

  /// Switch front/back camera
  Future<void> switchCamera() async {
    await _activeSession?.switchCamera();
  }

  Future<void> _configureAndroidAudioForCall() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await AndroidNativeAudioManagement.setAndroidAudioConfiguration(
        AndroidAudioConfiguration(
          manageAudioFocus: true,
          androidAudioMode: AndroidAudioMode.inCommunication,
          androidAudioFocusMode: AndroidAudioFocusMode.gain,
          androidAudioStreamType: AndroidAudioStreamType.voiceCall,
          androidAudioAttributesUsageType:
              AndroidAudioAttributesUsageType.voiceCommunication,
          androidAudioAttributesContentType:
              AndroidAudioAttributesContentType.speech,
          forceHandleAudioRouting: false,
        ),
      );
    } catch (e) {
      logW('⚠️ [WebRTCCallService] Android audio configuration note: $e');
    }
  }

  /// Switch between speakerphone, earpiece, and Bluetooth cleanly
  Future<void> setSpeakerphoneOn(
    bool enable, {
    bool preferBluetooth = false,
  }) async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        try {
          await Helper.ensureAudioSession();
        } catch (_) {}
      }
      if (enable &&
          preferBluetooth &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        await Helper.setSpeakerphoneOnButPreferBluetooth();
      } else {
        await Helper.setSpeakerphoneOn(enable);
      }
    } catch (e) {
      logW('⚠️ [WebRTCCallService] Helper.setSpeakerphoneOn note: $e');
    }
  }

  /// End active call and teardown all resources
  Future<void> endCall({String? targetUserId}) async {
    final callId = _currentCallId;
    _currentCallId = null;

    if (_pendingOfferCompleter != null &&
        !_pendingOfferCompleter!.isCompleted) {
      _pendingOfferCompleter!.complete(null);
    }
    _pendingOfferCompleter = null;

    if (callId != null && targetUserId != null) {
      try {
        await _signalingService.sendSignal(
          callId: callId,
          toUser: targetUserId,
          type: 'bye',
          payload: {},
        );
      } catch (_) {}
    }

    await _signalingService.unsubscribe();
    final session = _activeSession;
    _activeSession = null;
    if (session != null) {
      await session.dispose();
    }

    // Reset speakerphone & Android communication routing back to normal
    try {
      await Helper.setSpeakerphoneOn(false);
    } catch (_) {}
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Helper.clearAndroidCommunicationDevice();
      } catch (_) {}
    }

    logI('🧹 [WebRTCCallService] Call $callId teardown complete');
  }

  void dispose() {
    onLocalStreamReceived = null;
    onRemoteStreamReceived = null;
    onRemoteMuteChanged = null;
    onRemoteCameraChanged = null;
    onLocalCameraFallback = null;
    onSessionStatusChanged = null;
    onReconnectingChanged = null;
    unawaited(endCall());
    if (_renderersInitialized) {
      try {
        _localRenderer.dispose();
      } catch (_) {}
      try {
        _remoteRenderer.dispose();
      } catch (_) {}
      _renderersInitialized = false;
    }
  }
}
