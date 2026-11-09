import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';

class WebRTCCallService {
  static final WebRTCCallService _instance = WebRTCCallService._internal();
  factory WebRTCCallService() => _instance;
  WebRTCCallService._internal();

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  MediaStream? _screenStream;
  bool _isScreenSharing = false;
  bool get isScreenSharing => _isScreenSharing;

  RealtimeChannel? _callRoomChannel;
  RealtimeChannel? _incomingListenerChannel;

  bool _renderersInitialized = false;
  bool get areRenderersInitialized => _renderersInitialized;

  final List<RTCIceCandidate> _remoteCandidateQueue = [];
  bool _isRemoteDescriptionSet = false;
  Timer? _disconnectGraceTimer;

  // Resilient multi-region ICE Server configuration (Google, Twilio, Mozilla STUN)
  final Map<String, dynamic> _configuration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:stun3.l.google.com:19302'},
      {'urls': 'stun:stun4.l.google.com:19302'},
      {'urls': 'stun:global.stun.twilio.com:3478'},
      {'urls': 'stun:stun.services.mozilla.com:3478'},
    ],
    'sdpSemantics': 'unified-plan',
    'iceCandidatePoolSize': 10,
  };

  /// Initialize video renderers
  Future<void> initializeRenderers() async {
    if (_renderersInitialized) return;
    try {
      await localRenderer.initialize();
      await remoteRenderer.initialize();
      _renderersInitialized = true;
      logI('✅ WebRTC: Renderers initialized successfully');
    } catch (e) {
      logE('❌ WebRTC: Failed to initialize renderers: $e');
    }
  }

  /// Listen for incoming calls for the given user ID
  void listenForIncomingCalls({
    required String currentUserId,
    required Function(CallModel call, String sdpOffer) onIncomingCall,
    required Function(String callId) onCallCancelled,
  }) {
    if (currentUserId.isEmpty) return;
    try {
      if (_incomingListenerChannel != null) {
        Supabase.instance.client.removeChannel(_incomingListenerChannel!);
      }
    } catch (_) {}

    final channelName = 'call_user_$currentUserId';
    _incomingListenerChannel = Supabase.instance.client.channel(
      channelName,
      opts: const RealtimeChannelConfig(ack: true),
    );

    _incomingListenerChannel!
        .onBroadcast(
          event: 'call_offer',
          callback: (payload) {
            try {
              final callData = payload['call'] as Map<String, dynamic>?;
              final sdp = payload['sdp'] as String? ?? '';
              if (callData != null) {
                final call = CallModel.fromJson(callData);
                logI(
                  '📞 WebRTC: Received incoming call offer from ${call.callerName}',
                );
                onIncomingCall(call, sdp);
              }
            } catch (e) {
              logE('❌ WebRTC: Error parsing incoming call payload: $e');
            }
          },
        )
        .onBroadcast(
          event: 'call_cancelled',
          callback: (payload) {
            final callId = payload['callId'] as String? ?? '';
            logI('📞 WebRTC: Received call_cancelled event for call $callId');
            onCallCancelled(callId);
          },
        )
        .subscribe((status, error) {
          logI(
            '📡 WebRTC: Incoming call channel ($channelName) subscribed: $status',
          );
        });
  }

  /// Stop listening for incoming calls
  void stopListeningForIncomingCalls() {
    if (_incomingListenerChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_incomingListenerChannel!);
      } catch (_) {}
      _incomingListenerChannel = null;
    }
  }

  /// Start a call as Caller
  Future<void> initiateCall({
    required CallModel call,
    required Function([int? connectedAtMs]) onConnected,
    required Function() onEnded,
    required Function(String reason) onRejected,
  }) async {
    await initializeRenderers();
    await _setupPeerConnection(onConnected: onConnected, onEnded: onEnded);
    await _startLocalStream(isVideo: call.isVideo);

    // Join shared room channel and wait for subscription
    await _joinCallRoom(
      callId: call.callId,
      onAnswerReceived: (sdp, connectedAtMs) async {
        await _handleRemoteAnswer(sdp);
        onConnected(connectedAtMs);
      },
      onCandidateReceived: (candidate) async {
        await _handleIceCandidate(candidate);
      },
      onEndedReceived: () {
        onEnded();
      },
      onRejectedReceived: (reason) {
        onRejected(reason);
      },
    );

    // Create SDP Offer
    final offer = await _peerConnection!.createOffer({
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': call.isVideo ? 1 : 0,
    });
    await _peerConnection!.setLocalDescription(offer);

    // Also support room-based offer delivery if receiver joins before broadcast arrives
    _callRoomChannel?.onBroadcast(
      event: 'need_offer',
      callback: (_) async {
        logI('📤 WebRTC: Receiver requested offer in room, re-broadcasting...');
        await _callRoomChannel?.sendBroadcastMessage(
          event: 'room_call_offer',
          payload: {'sdp': offer.sdp, 'type': offer.type},
        );
      },
    );

    // Notify receiver via their personal signaling channel
    _sendOfferToReceiver(call, offer);
  }

  /// Send call offer to receiver's dedicated channel with subscription await & retry
  Future<void> _sendOfferToReceiver(
    CallModel call,
    RTCSessionDescription offer,
  ) async {
    final receiverChannelName = 'call_user_${call.receiverId}';
    final receiverChannel = Supabase.instance.client.channel(
      receiverChannelName,
      opts: const RealtimeChannelConfig(ack: true),
    );

    final completer = Completer<bool>();
    receiverChannel.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        if (!completer.isCompleted) completer.complete(true);
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        if (!completer.isCompleted) completer.complete(false);
      }
    });

    final isSubscribed = await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => false,
    );

    logI(
      '📡 WebRTC: Receiver channel ($receiverChannelName) subscribed: $isSubscribed',
    );

    final offerPayload = {
      'call': call.toJson(),
      'sdp': offer.sdp,
      'type': offer.type,
    };

    // Send broadcast with retry to guarantee packet delivery
    for (int i = 0; i < 3; i++) {
      try {
        final res = await receiverChannel.sendBroadcastMessage(
          event: 'call_offer',
          payload: offerPayload,
        );
        logI('📤 WebRTC: Offer sent attempt ${i + 1} -> $res');
      } catch (e) {
        logW('⚠️ WebRTC: Failed to broadcast offer on attempt ${i + 1}: $e');
      }
      if (i < 2) {
        await Future.delayed(const Duration(milliseconds: 600));
      }
    }
  }

  /// Accept incoming call as Receiver
  Future<void> acceptCall({
    required CallModel call,
    required String sdpOffer,
    required Function([int? connectedAtMs]) onConnected,
    required Function() onEnded,
  }) async {
    await initializeRenderers();
    await _setupPeerConnection(onConnected: onConnected, onEnded: onEnded);
    await _startLocalStream(isVideo: call.isVideo);

    // Join shared room channel and wait for subscription
    await _joinCallRoom(
      callId: call.callId,
      onAnswerReceived: (String remoteSdp, int? remoteConnectedAtMs) {},
      onCandidateReceived: (candidate) async {
        await _handleIceCandidate(candidate);
      },
      onEndedReceived: () {
        onEnded();
      },
      onRejectedReceived: (String rejectionReason) {},
    );

    String effectiveOffer = sdpOffer;

    // Fallback: If sdpOffer was empty (e.g. from local DB trigger), ask caller in room
    if (effectiveOffer.isEmpty) {
      logI('📡 WebRTC: SDP Offer empty, requesting from caller in room...');
      final offerCompleter = Completer<String>();
      _callRoomChannel?.onBroadcast(
        event: 'room_call_offer',
        callback: (payload) {
          final sdp = payload['sdp'] as String?;
          if (sdp != null && !offerCompleter.isCompleted) {
            offerCompleter.complete(sdp);
          }
        },
      );
      await _callRoomChannel?.sendBroadcastMessage(
        event: 'need_offer',
        payload: {},
      );
      effectiveOffer = await offerCompleter.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => '',
      );
    }

    if (effectiveOffer.isEmpty) {
      logE('❌ WebRTC: Unable to establish call without SDP offer');
      return;
    }

    // Set remote offer
    final remoteDescription = RTCSessionDescription(effectiveOffer, 'offer');
    await _peerConnection!.setRemoteDescription(remoteDescription);
    await _drainCandidateQueue();

    // Create answer
    final answer = await _peerConnection!.createAnswer({
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': call.isVideo ? 1 : 0,
    });
    await _peerConnection!.setLocalDescription(answer);

    final connectedAtMs = DateTime.now().millisecondsSinceEpoch;
    // Broadcast answer to call room immediately
    _callRoomChannel?.sendBroadcastMessage(
      event: 'call_answer',
      payload: {
        'sdp': answer.sdp,
        'type': answer.type,
        'connected_at_ms': connectedAtMs,
      },
    );

    // Follow-up broadcast in background to ensure delivery
    unawaited(
      Future.delayed(const Duration(milliseconds: 250), () {
        _callRoomChannel?.sendBroadcastMessage(
          event: 'call_answer',
          payload: {
            'sdp': answer.sdp,
            'type': answer.type,
            'connected_at_ms': connectedAtMs,
          },
        );
      }),
    );

    logI('📥 WebRTC: Answer created and broadcasted (connectedAt: )');
    onConnected(connectedAtMs);
  }

  /// Reject incoming call
  Future<void> rejectCall({
    required CallModel call,
    String reason = 'Call declined',
  }) async {
    try {
      final channel = Supabase.instance.client.channel(
        'call_room_${call.callId}',
        opts: const RealtimeChannelConfig(ack: true),
      );
      channel.subscribe((status, error) async {
        if (status == RealtimeSubscribeStatus.subscribed) {
          await channel.sendBroadcastMessage(
            event: 'call_rejected',
            payload: {'reason': reason},
          );
          await channel.unsubscribe();
        }
      });
    } catch (_) {}
  }

  /// Join shared call room for exchanging signals
  Future<void> _joinCallRoom({
    required String callId,
    required Function(String sdp, int? connectedAtMs) onAnswerReceived,
    required Function(Map<String, dynamic> candidate) onCandidateReceived,
    required Function() onEndedReceived,
    required Function(String reason) onRejectedReceived,
  }) async {
    try {
      if (_callRoomChannel != null) {
        Supabase.instance.client.removeChannel(_callRoomChannel!);
      }
    } catch (_) {}

    _callRoomChannel = Supabase.instance.client.channel(
      'call_room_$callId',
      opts: const RealtimeChannelConfig(ack: true),
    );

    final completer = Completer<bool>();

    _callRoomChannel!
        .onBroadcast(
          event: 'call_answer',
          callback: (payload) {
            final sdp = payload['sdp'] as String?;
            final connectedAtMs = (payload['connected_at_ms'] as num?)?.toInt();
            if (sdp != null) {
              onAnswerReceived(sdp, connectedAtMs);
            }
          },
        )
        .onBroadcast(
          event: 'ice_candidate',
          callback: (payload) {
            final candidate = payload['candidate'] as Map<String, dynamic>?;
            if (candidate != null) {
              onCandidateReceived(candidate);
            }
          },
        )
        .onBroadcast(
          event: 'call_ended',
          callback: (_) {
            logI('📞 WebRTC: Partner hung up');
            onEndedReceived();
          },
        )
        .onBroadcast(
          event: 'call_rejected',
          callback: (payload) {
            final reason = payload['reason'] as String? ?? 'Declined';
            logI('📞 WebRTC: Call was rejected: $reason');
            onRejectedReceived(reason);
          },
        )
        .subscribe((status, error) {
          logI('📡 WebRTC: Call room channel status: $status');
          if (status == RealtimeSubscribeStatus.subscribed) {
            if (!completer.isCompleted) completer.complete(true);
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) {
            if (!completer.isCompleted) completer.complete(false);
          }
        });

    await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => false,
    );
  }

  /// Set up RTCPeerConnection and stream listeners
  Future<void> _setupPeerConnection({
    required Function() onConnected,
    required Function() onEnded,
  }) async {
    _peerConnection = await createPeerConnection(_configuration);
    _isRemoteDescriptionSet = false;
    _remoteCandidateQueue.clear();

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate == null) return;
      _callRoomChannel?.sendBroadcastMessage(
        event: 'ice_candidate',
        payload: {
          'candidate': {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        },
      );
    };

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      logI('🔌 WebRTC: Connection state changed -> $state');
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _disconnectGraceTimer?.cancel();
        _disconnectGraceTimer = null;
        onConnected();
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        // Disconnected is transient during mobile cellular/WiFi handoffs.
        // Wait 10 seconds before terminating to allow ICE reconnection.
        logW('⚠️ WebRTC: Connection disconnected, waiting 10s grace period...');
        _disconnectGraceTimer?.cancel();
        _disconnectGraceTimer = Timer(const Duration(seconds: 10), () {
          if (_peerConnection?.connectionState ==
              RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
            logE('❌ WebRTC: Reconnection timed out, ending call');
            onEnded();
          }
        });
      } else if (state ==
              RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _disconnectGraceTimer?.cancel();
        _disconnectGraceTimer = null;
        onEnded();
      }
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) async {
      logI('🎥 WebRTC: Remote track received: ${event.track.kind}');
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
      } else {
        _remoteStream ??= await createLocalMediaStream(
          'remote_stream_${DateTime.now().millisecondsSinceEpoch}',
        );
        _remoteStream!.addTrack(event.track);
      }
      remoteRenderer.srcObject = _remoteStream;
    };
  }

  /// Start local camera / microphone stream with permission verification and high-clarity constraints
  Future<void> _startLocalStream({required bool isVideo}) async {
    try {
      final micStatus = await Permission.microphone.request();
      if (!micStatus.isGranted) {
        logE('❌ WebRTC: Microphone permission denied');
      }

      if (isVideo) {
        final camStatus = await Permission.camera.request();
        if (!camStatus.isGranted) {
          logE('❌ WebRTC: Camera permission denied');
        }
      }
    } catch (e) {
      logW('⚠️ WebRTC: Permission check error: $e');
    }

    final mediaConstraints = <String, dynamic>{
      'audio': {
        'mandatory': {
          'echoCancellation': true,
          'googEchoCancellation': true,
          'googAutoGainControl': true,
          'googNoiseSuppression': true,
          'googHighpassFilter': true,
        },
        'optional': [],
      },
      'video': isVideo
          ? {
              'mandatory': {
                'minWidth': '1280',
                'minHeight': '720',
                'minFrameRate': '30',
              },
              'facingMode': 'user',
              'optional': [],
            }
          : false,
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia(
        mediaConstraints,
      );
      localRenderer.srcObject = _localStream;

      _localStream!.getTracks().forEach((track) {
        _peerConnection?.addTrack(track, _localStream!);
      });

      // Default speaker to on for video call, earpiece for voice
      await Helper.setSpeakerphoneOn(isVideo);
    } catch (e) {
      logW('⚠️ WebRTC: Failed to capture local media stream: $e');
    }
  }

  Future<void> _handleRemoteAnswer(String sdpAnswer) async {
    final remoteDescription = RTCSessionDescription(sdpAnswer, 'answer');
    await _peerConnection?.setRemoteDescription(remoteDescription);
    await _drainCandidateQueue();
    logI('✅ WebRTC: Remote description (answer) set successfully');
  }

  Future<void> _handleIceCandidate(Map<String, dynamic> candidateMap) async {
    try {
      final candidate = RTCIceCandidate(
        candidateMap['candidate'],
        candidateMap['sdpMid'],
        candidateMap['sdpMLineIndex'],
      );
      if (_isRemoteDescriptionSet && _peerConnection != null) {
        await _peerConnection?.addCandidate(candidate);
      } else {
        logI('🧊 WebRTC: Queueing candidate (remote description pending)');
        _remoteCandidateQueue.add(candidate);
      }
    } catch (e) {
      logE('❌ WebRTC: Error adding ICE candidate: $e');
    }
  }

  Future<void> _drainCandidateQueue() async {
    _isRemoteDescriptionSet = true;
    if (_remoteCandidateQueue.isEmpty || _peerConnection == null) return;
    logI('🧊 WebRTC: Draining ${_remoteCandidateQueue.length} queued ICE candidates');
    for (final c in _remoteCandidateQueue) {
      try {
        await _peerConnection?.addCandidate(c);
      } catch (e) {
        logW('⚠️ WebRTC: Error draining queued ICE candidate: $e');
      }
    }
    _remoteCandidateQueue.clear();
  }

  /// Toggle audio mute
  void toggleMute(bool isMuted) {
    _localStream?.getAudioTracks().forEach((track) {
      track.enabled = !isMuted;
    });
  }

  /// Toggle video camera on/off
  void toggleCamera(bool isCameraOff) {
    _localStream?.getVideoTracks().forEach((track) {
      track.enabled = !isCameraOff;
    });
  }

  /// Flip front/back camera
  Future<void> switchCamera() async {
    final videoTrack = _localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      await Helper.switchCamera(videoTrack);
    }
  }

  /// Toggle speakerphone
  Future<void> setSpeakerphoneOn(bool enable) async {
    await Helper.setSpeakerphoneOn(enable);
  }

  /// Toggle live OS screen sharing
  Future<bool> toggleScreenShare() async {
    if (_isScreenSharing) {
      await stopScreenShare();
      return false;
    } else {
      return await startScreenShare();
    }
  }

  /// Start live device screen sharing via WebRTC getDisplayMedia
  Future<bool> startScreenShare() async {
    try {
      final mediaConstraints = <String, dynamic>{'audio': false, 'video': true};

      _screenStream = await navigator.mediaDevices.getDisplayMedia(
        mediaConstraints,
      );
      if (_screenStream == null || _screenStream!.getVideoTracks().isEmpty) {
        return false;
      }

      final screenTrack = _screenStream!.getVideoTracks().first;

      // Swap existing camera track with screen track on WebRTC peer connection
      final senders = await _peerConnection?.getSenders() ?? [];
      for (final sender in senders) {
        if (sender.track?.kind == 'video') {
          await sender.replaceTrack(screenTrack);
          break;
        }
      }

      localRenderer.srcObject = _screenStream;
      _isScreenSharing = true;

      screenTrack.onEnded = () {
        stopScreenShare();
      };

      logI('🖥️ WebRTC: Screen sharing started');
      return true;
    } catch (e) {
      logE('❌ WebRTC: Failed to start screen sharing: $e');
      return false;
    }
  }

  /// Stop screen sharing and revert back to camera stream
  Future<void> stopScreenShare() async {
    if (!_isScreenSharing) return;
    try {
      _screenStream?.getTracks().forEach((track) => track.stop());
      await _screenStream?.dispose();
      _screenStream = null;

      final cameraTrack = _localStream?.getVideoTracks().firstOrNull;
      if (cameraTrack != null) {
        final senders = await _peerConnection?.getSenders() ?? [];
        for (final sender in senders) {
          if (sender.track?.kind == 'video') {
            await sender.replaceTrack(cameraTrack);
            break;
          }
        }
      }

      localRenderer.srcObject = _localStream;
      _isScreenSharing = false;
      logI('🖥️ WebRTC: Screen sharing stopped, reverted to camera');
    } catch (e) {
      logE('❌ WebRTC: Error stopping screen share: $e');
    }
  }

  /// End active call and release resources
  Future<void> endCall({String? receiverId, String? callId}) async {
    try {
      _disconnectGraceTimer?.cancel();
      _disconnectGraceTimer = null;
      _isRemoteDescriptionSet = false;
      _remoteCandidateQueue.clear();

      await _callRoomChannel?.sendBroadcastMessage(
        event: 'call_ended',
        payload: {},
      );

      if (receiverId != null && receiverId.isNotEmpty && callId != null) {
        try {
          final receiverChannel = Supabase.instance.client.channel(
            'call_user_$receiverId',
          );
          await receiverChannel.sendBroadcastMessage(
            event: 'call_cancelled',
            payload: {'callId': callId},
          );
        } catch (_) {}
      }

      await _callRoomChannel?.unsubscribe();
      try {
        if (_callRoomChannel != null) {
          Supabase.instance.client.removeChannel(_callRoomChannel!);
        }
      } catch (_) {}
      _callRoomChannel = null;

      _localStream?.getTracks().forEach((track) {
        track.stop();
      });
      await _localStream?.dispose();
      _localStream = null;

      _screenStream?.getTracks().forEach((track) {
        track.stop();
      });
      await _screenStream?.dispose();
      _screenStream = null;
      _isScreenSharing = false;

      await _peerConnection?.close();
      _peerConnection = null;

      if (_renderersInitialized) {
        try {
          localRenderer.srcObject = null;
        } catch (_) {}
        try {
          remoteRenderer.srcObject = null;
        } catch (_) {}
      }
      logI('🧹 WebRTC: Call ended, resources cleaned up');
    } catch (e) {
      logE('❌ WebRTC: Error during call teardown: $e');
    }
  }

  void dispose() {
    endCall();
    stopListeningForIncomingCalls();
    if (_renderersInitialized) {
      localRenderer.dispose();
      remoteRenderer.dispose();
      _renderersInitialized = false;
    }
  }
}
