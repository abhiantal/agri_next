// ==============================================================================
// FILE: lib/features/calling/services/webrtc_call_service.dart
// PURPOSE: Hardened WebRTC Engine with Session-Isolated Signaling & Security
// ==============================================================================

import 'dart:async';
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

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  final CallApiService _callApi = CallApiService();
  final IceServerService _iceService = IceServerService();
  final SignalingService _signalingService = SignalingService();

  CallSession? _activeSession;
  String? _currentCallId;
  bool _renderersInitialized = false;
  bool get areRenderersInitialized => _renderersInitialized;

  Function(MediaStream stream)? onRemoteStreamReceived;
  Function(bool isMuted)? onRemoteMuteChanged;
  Function(bool isCameraOff)? onRemoteCameraChanged;

  final bool _isScreenSharing = false;
  bool get isScreenSharing => _isScreenSharing;

  /// Initialize video renderers once
  Future<void> initializeRenderers() async {
    if (_renderersInitialized) return;
    try {
      await localRenderer.initialize();
      await remoteRenderer.initialize();
      _renderersInitialized = true;
      logI('✅ [WebRTCCallService] Video renderers initialized successfully');
    } catch (e) {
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

    await initializeRenderers();
    final iceServers = await _iceService.getIceServers();

    final session = CallSession(
      callId: call.callId,
      isVideo: call.isVideo,
      isCaller: true,
      localRenderer: localRenderer,
      remoteRenderer: remoteRenderer,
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
          _callApi.markConnected(call.callId);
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
      onRemoteStreamReceived: (stream) {
        if (_currentCallId == call.callId) {
          onRemoteStreamReceived?.call(stream);
        }
      },
    );

    _activeSession = session;
    final ready = await session.initialize(iceServers);
    if (!ready) {
      onFailed('Hardware capture failed');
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
          if (sdp != null && sdp.isNotEmpty) {
            await session.handleRemoteAnswer(sdp);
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
        if (status == CallStatus.rejected) {
          onRejected('Call declined');
        } else if (status == CallStatus.busy) {
          onRejected('User busy');
        } else if (status == CallStatus.ended ||
            status == CallStatus.missed ||
            status == CallStatus.cancelled) {
          onEnded();
        }
      },
    );

    // Create SDP offer
    final offerSdp = await session.createOffer();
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

    // Initial audio route: Speakerphone for video, Earpiece for voice
    await setSpeakerphoneOn(call.isVideo);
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

    await initializeRenderers();
    final iceServers = await _iceService.getIceServers();

    final session = CallSession(
      callId: call.callId,
      isVideo: call.isVideo,
      isCaller: false,
      localRenderer: localRenderer,
      remoteRenderer: remoteRenderer,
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
          _callApi.markConnected(call.callId);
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
      onRemoteStreamReceived: (stream) {
        if (_currentCallId == call.callId) {
          onRemoteStreamReceived?.call(stream);
        }
      },
    );

    _activeSession = session;
    final ready = await session.initialize(iceServers);
    if (!ready) {
      onFailed('Hardware capture failed');
      return false;
    }

    final completerOffer = Completer<String?>();

    // Subscribe to signals
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';
    await _signalingService.subscribe(
      callId: call.callId,
      currentUserId: currentUserId,
      onSignalReceived: (type, payload, fromUser) async {
        if (_currentCallId != call.callId) return;

        if (type == 'offer') {
          final sdp = payload['sdp']?.toString();
          if (sdp != null && !completerOffer.isCompleted) {
            completerOffer.complete(sdp);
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
        if (status == CallStatus.ended ||
            status == CallStatus.cancelled ||
            status == CallStatus.missed) {
          onEnded();
        }
      },
    );

    // Wait up to 8s for offer signal
    final offerSdp = await completerOffer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => null,
    );

    if (offerSdp == null || offerSdp.isEmpty) {
      logE(
        '❌ [WebRTCCallService] No SDP offer received within 8s for call: ${call.callId}',
      );
      onFailed('Could not retrieve call offer');
      return false;
    }

    // Generate answer
    final answerSdp = await session.createAnswer(offerSdp);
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

    await setSpeakerphoneOn(call.isVideo);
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

  /// Switch between speakerphone and earpiece
  Future<void> setSpeakerphoneOn(bool enable) async {
    try {
      await Helper.setSpeakerphoneOn(enable);
    } catch (e) {
      logW('⚠️ [WebRTCCallService] Helper.setSpeakerphoneOn note: $e');
    }
  }

  /// End active call and teardown all resources
  Future<void> endCall({String? targetUserId}) async {
    final callId = _currentCallId;
    _currentCallId = null;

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
    if (_activeSession != null) {
      await _activeSession!.dispose();
      _activeSession = null;
    }

    // Reset speakerphone back to normal
    try {
      await Helper.setSpeakerphoneOn(false);
    } catch (_) {}

    logI('🧹 [WebRTCCallService] Call $callId teardown complete');
  }

  void dispose() {
    onRemoteStreamReceived = null;
    onRemoteMuteChanged = null;
    onRemoteCameraChanged = null;
    endCall();
    if (_renderersInitialized) {
      localRenderer.dispose();
      remoteRenderer.dispose();
      _renderersInitialized = false;
    }
  }
}
