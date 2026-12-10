// ==============================================================================
// FILE: lib/features/calling/services/call_session.dart
// PURPOSE: Isolated, Per-Call WebRTC Session with Hardware AEC & Monitored Audio
// ==============================================================================

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:time_chart/widgets/logger.dart';

class CallSession {
  final String callId;
  final bool isVideo;
  final bool isCaller;
  final RTCVideoRenderer localRenderer;
  final RTCVideoRenderer remoteRenderer;

  final void Function(Map<String, dynamic> candidate) onLocalCandidate;
  final void Function() onConnected;
  final void Function(String reason) onFailed;
  final void Function() onEnded;
  final void Function(MediaStream stream)? onRemoteStreamReceived;
  final void Function(MediaStream stream)? onLocalStreamReady;
  final void Function()? onLocalCameraFallback;
  final void Function(bool isReconnecting)? onReconnectingChanged;
  final void Function(String sdp)? onRenegotiationOffer;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _localVideoPreviewStream;
  MediaStream? _remoteStream;
  MediaStream? _screenStream;

  bool _isDisposed = false;
  bool _isRemoteDescriptionSet = false;
  bool _localTracksAttached = false;
  bool _hasConnectedOnce = false;
  bool _isReconnecting = false;
  final bool _isScreenSharing = false;
  bool get isScreenSharing => _isScreenSharing;
  bool get hasLocalVideo => (_localStream?.getVideoTracks().isNotEmpty ?? false);

  final List<RTCIceCandidate> _queuedRemoteCandidates = [];
  Timer? _statsMonitorTimer;
  Timer? _disconnectGraceTimer;
  int _iceRestartAttempts = 0;

  CallSession({
    required this.callId,
    required this.isVideo,
    required this.isCaller,
    required this.localRenderer,
    required this.remoteRenderer,
    required this.onLocalCandidate,
    required this.onConnected,
    required this.onFailed,
    required this.onEnded,
    this.onRemoteStreamReceived,
    this.onLocalStreamReady,
    this.onLocalCameraFallback,
    this.onReconnectingChanged,
    this.onRenegotiationOffer,
  });

  /// Initialize PeerConnection and local audio/video media stream
  Future<bool> initialize(List<Map<String, dynamic>> iceServers) async {
    if (_isDisposed) return false;

    try {
      final config = {
        'iceServers': iceServers,
        'sdpSemantics': 'unified-plan',
        'iceCandidatePoolSize': 4,
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
        'iceTransportPolicy': 'all',
      };

      _peerConnection = await createPeerConnection(config);
      if (_isDisposed) {
        await _closePeerConnectionSafely();
        return false;
      }

      _peerConnection!.onIceCandidate = (candidate) {
        if (_isDisposed || candidate.candidate == null || candidate.candidate!.isEmpty) {
          return;
        }
        onLocalCandidate({
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        });
      };

      _peerConnection!.onConnectionState = (state) {
        logI('🔌 [CallSession $callId] Connection state: $state');
        if (_isDisposed) return;

        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _handleConnectedState();
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          _handleDisconnectedState();
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          _handleFailedState();
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _disconnectGraceTimer?.cancel();
          onEnded();
        }
      };

      _peerConnection!.onIceConnectionState = (state) {
        logI('🧊 [CallSession $callId] ICE connection state: $state');
        if (_isDisposed) return;

        if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
            state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
          _handleConnectedState();
        } else if (state ==
            RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
          _handleDisconnectedState();
        } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
          _handleFailedState();
        }
      };

      _peerConnection!.onTrack = (event) async {
        if (_isDisposed) return;
        logI(
          '🎥 [CallSession $callId] Remote track arrived: ${event.track.kind} (streams=${event.streams.length})',
        );
        event.track.enabled = true;
        if (event.track.kind == 'audio') {
          try {
            unawaited(Helper.setVolume(1.0, event.track));
          } catch (_) {}
        }

        if (event.streams.isNotEmpty) {
          _remoteStream = event.streams[0];
        } else {
          _remoteStream ??= await createLocalMediaStream('remote_$callId');
          final alreadyAdded = _remoteStream!.getTracks().any(
            (t) => t.id == event.track.id,
          );
          if (!alreadyAdded) {
            await _remoteStream!.addTrack(event.track);
          }
        }

        if (_isDisposed) return;

        if ((event.track.kind == 'video' ||
                (_remoteStream?.getVideoTracks().isNotEmpty ?? false)) &&
            remoteRenderer.textureId != null) {
          await remoteRenderer.setSrcObject(stream: _remoteStream);
        }
        onRemoteStreamReceived?.call(_remoteStream!);
      };

      // Start local hardware media capture
      final streamAcquired = await _startLocalStream();
      if (!streamAcquired || _isDisposed) {
        return false;
      }

      // Unified Plan: Caller attaches local tracks before createOffer();
      // Answerer attaches local tracks inside createAnswer() AFTER setRemoteDescription(offer)
      // so tracks bind directly to the offer's existing transceivers without duplicate m-lines.
      if (isCaller) {
        await _attachLocalTracks();
      }

      return !_isDisposed;
    } catch (e) {
      logE('❌ [CallSession $callId] Init exception', error: e);
      return false;
    }
  }

  void _handleConnectedState() {
    _disconnectGraceTimer?.cancel();
    _disconnectGraceTimer = null;
    _iceRestartAttempts = 0;
    if (_isReconnecting) {
      _isReconnecting = false;
      onReconnectingChanged?.call(false);
    }
    _startMediaQualityMonitor();
    if (!_hasConnectedOnce) {
      _hasConnectedOnce = true;
      onConnected();
    }
  }

  void _handleDisconnectedState() {
    if (!_hasConnectedOnce) return;
    logW(
      '⚠️ [CallSession $callId] Disconnected, scheduling 12s grace period...',
    );
    if (!_isReconnecting) {
      _isReconnecting = true;
      onReconnectingChanged?.call(true);
    }
    _disconnectGraceTimer?.cancel();
    if (_iceRestartAttempts < 1 && isCaller) {
      Future.delayed(const Duration(seconds: 3), () {
        if (_isDisposed) return;
        final pcState = _peerConnection?.connectionState;
        final iceState = _peerConnection?.iceConnectionState;
        final stillDisconnected =
            pcState == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected;
        if (stillDisconnected && _iceRestartAttempts < 1) {
          _iceRestartAttempts++;
          logW(
            '⚠️ [CallSession $callId] Still disconnected after 3s — triggering proactive ICE restart...',
          );
          restartIce();
        }
      });
    }
    _disconnectGraceTimer = Timer(const Duration(seconds: 12), () {
      if (_isDisposed) return;
      final pcState = _peerConnection?.connectionState;
      final iceState = _peerConnection?.iceConnectionState;
      final stillDisconnected =
          pcState == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected;
      if (stillDisconnected) {
        logE('❌ [CallSession $callId] Reconnect grace period timed out');
        onEnded();
      }
    });
  }

  void _handleFailedState() {
    _disconnectGraceTimer?.cancel();
    if (_iceRestartAttempts < 1 && isCaller) {
      _iceRestartAttempts++;
      if (!_isReconnecting) {
        _isReconnecting = true;
        onReconnectingChanged?.call(true);
      }
      logW(
        '⚠️ [CallSession $callId] Connection failed, attempting 1x ICE restart...',
      );
      restartIce();
    } else if (_iceRestartAttempts < 1 && !isCaller) {
      _iceRestartAttempts++;
      if (!_isReconnecting) {
        _isReconnecting = true;
        onReconnectingChanged?.call(true);
      }
      // Give caller's ICE restart offer 6s before failing permanently
      _disconnectGraceTimer = Timer(const Duration(seconds: 6), () {
        if (_isDisposed) return;
        final pcState = _peerConnection?.connectionState;
        if (pcState == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          logE('❌ [CallSession $callId] Connection failed permanently');
          onFailed('Connection failed');
        }
      });
    } else {
      logE('❌ [CallSession $callId] Connection failed permanently');
      onFailed('Connection failed');
    }
  }

  /// Start microphone and camera with robust hardware echo-cancellation constraints
  Future<bool> _startLocalStream() async {
    final audioConstraints = <String, dynamic>{
      'echoCancellation': true,
      'noiseSuppression': true,
      'autoGainControl': true,
      'highpassFilter': true,
      'optional': [
        {'googEchoCancellation': true},
        {'googEchoCancellation2': true},
        {'googNoiseSuppression': true},
        {'googNoiseSuppression2': true},
        {'googAutoGainControl': true},
        {'googHighpassFilter': true},
        {'googTypingNoiseDetection': true},
      ],
    };

    MediaStream? stream;

    if (isVideo) {
      // Ladder: 720p -> 480p -> 360p -> audio fallback
      final resolutions = [
        {'w': 1280, 'h': 720},
        {'w': 640, 'h': 480},
        {'w': 480, 'h': 360},
      ];

      for (final res in resolutions) {
        if (_isDisposed) return false;
        try {
          stream = await navigator.mediaDevices.getUserMedia({
            'audio': audioConstraints,
            'video': {
              'facingMode': 'user',
              'width': {'ideal': res['w']},
              'height': {'ideal': res['h']},
              'frameRate': {'ideal': 30},
            },
          });
          break;
        } catch (e) {
          logW('⚠️ [CallSession $callId] Video capture ${res['w']}x${res['h']} failed: $e');
        }
      }

      if (stream == null) {
        // Fallback to audio-only if camera unavailable
        try {
          stream = await navigator.mediaDevices.getUserMedia({
            'audio': audioConstraints,
            'video': false,
          });
          onLocalCameraFallback?.call();
        } catch (e) {
          logE(
            '❌ [CallSession $callId] Failed to obtain microphone stream',
            error: e,
          );
          return false;
        }
      }
    } else {
      // Pure voice call
      try {
        stream = await navigator.mediaDevices.getUserMedia({
          'audio': audioConstraints,
          'video': false,
        });
      } catch (e) {
        logE(
          '❌ [CallSession $callId] Failed to obtain microphone stream',
          error: e,
        );
        return false;
      }
    }

    if (_isDisposed) {
      try {
        for (final t in stream.getTracks()) {
          t.stop();
        }
        await stream.dispose();
      } catch (_) {}
      return false;
    }

    _localStream = stream;

    // Attach VIDEO ONLY to local renderer to eliminate any possible local acoustic loopback
    if (isVideo && stream.getVideoTracks().isNotEmpty) {
      try {
        final videoOnlyStream = await createLocalMediaStream(
          'local_preview_$callId',
        );
        await videoOnlyStream.addTrack(stream.getVideoTracks().first);
        if (_isDisposed) {
          await videoOnlyStream.dispose();
          return false;
        }
        _localVideoPreviewStream = videoOnlyStream;
        if (localRenderer.textureId != null) {
          await localRenderer.setSrcObject(stream: videoOnlyStream);
        }
        onLocalStreamReady?.call(videoOnlyStream);
      } catch (e) {
        logW(
          '⚠️ [CallSession $callId] Local video preview attachment note: $e',
        );
      }
    } else if (isVideo) {
      onLocalCameraFallback?.call();
    }

    return true;
  }

  /// Attach local tracks to PeerConnection using Unified Plan addTrack with stream association
  Future<void> _attachLocalTracks() async {
    if (_localTracksAttached || _peerConnection == null || _localStream == null || _isDisposed) {
      return;
    }
    _localTracksAttached = true;

    final audioTracks = _localStream!.getAudioTracks();
    if (audioTracks.isNotEmpty) {
      await _peerConnection!.addTrack(audioTracks.first, _localStream!);
    }

    final videoTracks = _localStream!.getVideoTracks();
    if (isVideo && videoTracks.isNotEmpty) {
      await _peerConnection!.addTrack(videoTracks.first, _localStream!);
    }
  }

  /// Create optimized SDP Offer
  Future<String?> createOffer({bool iceRestart = false}) async {
    if (_peerConnection == null || _isDisposed) return null;
    try {
      await _attachLocalTracks();
      final constraints = iceRestart
          ? <String, dynamic>{'iceRestart': true}
          : <String, dynamic>{};
      final offer = await _peerConnection!.createOffer(constraints);
      final tunedSdp = _tuneOpusSdp(offer.sdp);
      final desc = RTCSessionDescription(tunedSdp, offer.type);
      await _peerConnection!.setLocalDescription(desc);
      return tunedSdp;
    } catch (e) {
      logE('❌ [CallSession $callId] createOffer error', error: e);
      return null;
    }
  }

  /// Set remote Offer and create optimized SDP Answer
  Future<String?> createAnswer(String offerSdp) async {
    if (_peerConnection == null || _isDisposed) return null;
    try {
      final remoteDesc = RTCSessionDescription(offerSdp, 'offer');
      await _peerConnection!.setRemoteDescription(remoteDesc);
      _isRemoteDescriptionSet = true;

      // Attach answerer local tracks AFTER setRemoteDescription(offer) for clean Unified Plan pairing
      await _attachLocalTracks();
      await _drainQueuedCandidates();

      final answer = await _peerConnection!.createAnswer({});
      final tunedSdp = _tuneOpusSdp(answer.sdp);
      final desc = RTCSessionDescription(tunedSdp, answer.type);
      await _peerConnection!.setLocalDescription(desc);
      return tunedSdp;
    } catch (e) {
      logE('❌ [CallSession $callId] createAnswer error', error: e);
      return null;
    }
  }

  /// Apply remote Answer (supports both initial answer and ICE-restart re-answer)
  Future<void> handleRemoteAnswer(
    String answerSdp, {
    bool isRenegotiation = false,
  }) async {
    if (_peerConnection == null || _isDisposed) return;
    if (_isRemoteDescriptionSet && !isRenegotiation) return;

    try {
      final desc = RTCSessionDescription(answerSdp, 'answer');
      await _peerConnection!.setRemoteDescription(desc);
      _isRemoteDescriptionSet = true;
      await _drainQueuedCandidates();
      logI('✅ [CallSession $callId] Remote answer configured (renegotiation=$isRenegotiation)');
    } catch (e) {
      logE('❌ [CallSession $callId] handleRemoteAnswer error', error: e);
    }
  }

  /// Add remote ICE candidate (or queue if remote description is pending)
  Future<void> addRemoteCandidate(Map<String, dynamic> candidateMap) async {
    if (_peerConnection == null || _isDisposed) return;
    try {
      final sdp = candidateMap['candidate'] as String?;
      if (sdp == null || sdp.isEmpty) return;

      final cand = RTCIceCandidate(
        sdp,
        candidateMap['sdpMid'] as String?,
        (candidateMap['sdpMLineIndex'] as num?)?.toInt(),
      );

      if (_isRemoteDescriptionSet) {
        await _peerConnection!.addCandidate(cand);
      } else {
        _queuedRemoteCandidates.add(cand);
      }
    } catch (e) {
      logE('❌ [CallSession $callId] addRemoteCandidate error', error: e);
    }
  }

  Future<void> _drainQueuedCandidates() async {
    if (_queuedRemoteCandidates.isEmpty || _peerConnection == null) return;
    logI(
      '🧊 [CallSession $callId] Draining ${_queuedRemoteCandidates.length} queued ICE candidates',
    );
    final pending = List<RTCIceCandidate>.from(_queuedRemoteCandidates);
    _queuedRemoteCandidates.clear();
    for (final c in pending) {
      try {
        await _peerConnection!.addCandidate(c);
      } catch (_) {}
    }
  }

  /// ICE restart on connection interruption (triggers real SDP renegotiation when caller)
  Future<void> restartIce() async {
    if (_peerConnection == null || _isDisposed) return;
    try {
      await _peerConnection!.restartIce();
      if (isCaller) {
        final sdp = await createOffer(iceRestart: true);
        if (sdp != null && sdp.isNotEmpty && !_isDisposed) {
          onRenegotiationOffer?.call(sdp);
        }
      }
    } catch (e) {
      logW('⚠️ [CallSession $callId] restartIce note: $e');
    }
  }

  /// Verify bi-directional audio packet reception via getStats
  void _startMediaQualityMonitor() {
    _statsMonitorTimer?.cancel();
    _statsMonitorTimer = Timer.periodic(const Duration(seconds: 3), (
      timer,
    ) async {
      if (_isDisposed || _peerConnection == null) {
        timer.cancel();
        return;
      }
      try {
        final reports = await _peerConnection!.getStats();
        int inboundPackets = 0;
        int outboundPackets = 0;

        for (final report in reports) {
          final kind = report.values['kind'] ?? report.values['mediaType'];
          if (report.type == 'inbound-rtp' && kind == 'audio') {
            inboundPackets +=
                (report.values['packetsReceived'] as num?)?.toInt() ?? 0;
          } else if (report.type == 'outbound-rtp' && kind == 'audio') {
            outboundPackets +=
                (report.values['packetsSent'] as num?)?.toInt() ?? 0;
          }
        }

        logI(
          '📊 [CallSession $callId] Audio packets: Sent=$outboundPackets, Received=$inboundPackets',
        );

        // Self-heal: If call has been connected for >6s and inbound packets remain 0, trigger one ICE restart
        if (timer.tick >= 2 &&
            inboundPackets == 0 &&
            _iceRestartAttempts < 1 &&
            isCaller) {
          _iceRestartAttempts++;
          logW(
            '⚠️ [CallSession $callId] Zero audio packets received! Triggering ICE restart...',
          );
          await restartIce();
        }
      } catch (_) {}
    });
  }

  /// Opus SDP tuning: Crystal clear VoIP, no clipping, no duplicate fmtp params
  @visibleForTesting
  static String tuneOpusSdp(String? sdp) {
    if (sdp == null || sdp.isEmpty) return sdp ?? '';
    final usesCrLf = sdp.contains('\r\n');
    final separator = usesCrLf ? '\r\n' : '\n';
    final lines = sdp.split(RegExp(r'\r?\n'));

    final tunedLines = lines.map((line) {
      var updated = line;
      if (updated.startsWith('a=fmtp:') && updated.contains('useinbandfec=1')) {
        updated = updated
            .replaceAll(';cng=1', '')
            .replaceAll('cng=1;', '')
            .replaceAll('cng=1', '');

        const desiredParams = <String, String>{
          'usedtx': '0',
          'stereo': '0',
          'sprop-stereo': '0',
          'maxaveragebitrate': '32000',
          'minptime': '10',
        };
        for (final entry in desiredParams.entries) {
          if (!RegExp('(^|[;\\s])${entry.key}=').hasMatch(updated)) {
            updated = '$updated;${entry.key}=${entry.value}';
          }
        }
      }
      return updated;
    }).toList();

    return tunedLines.join(separator);
  }

  String _tuneOpusSdp(String? sdp) => tuneOpusSdp(sdp);

  void toggleMute(bool isMuted) {
    final tracks = _localStream?.getAudioTracks();
    if (tracks == null) return;
    for (final track in tracks) {
      track.enabled = !isMuted;
    }
  }

  void toggleCamera(bool isCameraOff) {
    final tracks = _localStream?.getVideoTracks();
    if (tracks == null) return;
    for (final track in tracks) {
      track.enabled = !isCameraOff;
    }
  }

  Future<void> switchCamera() async {
    final videoTrack = _localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      await Helper.switchCamera(videoTrack);
    }
  }

  Future<void> _closePeerConnectionSafely() async {
    try {
      await _peerConnection?.close();
    } catch (_) {}
    _peerConnection = null;
  }

  /// Cleanly teardown session
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;

    _statsMonitorTimer?.cancel();
    _statsMonitorTimer = null;
    _disconnectGraceTimer?.cancel();
    _disconnectGraceTimer = null;
    _queuedRemoteCandidates.clear();

    try {
      if (localRenderer.textureId != null) {
        await localRenderer.setSrcObject(stream: null);
      }
      if (remoteRenderer.textureId != null) {
        await remoteRenderer.setSrcObject(stream: null);
      }
    } catch (_) {}

    try {
      await _localVideoPreviewStream?.dispose();
    } catch (_) {}
    _localVideoPreviewStream = null;

    try {
      if (_localStream != null) {
        for (final t in _localStream!.getTracks()) {
          t.stop();
        }
        await _localStream!.dispose();
      }
    } catch (_) {}
    _localStream = null;

    try {
      if (_screenStream != null) {
        for (final t in _screenStream!.getTracks()) {
          t.stop();
        }
        await _screenStream!.dispose();
      }
    } catch (_) {}
    _screenStream = null;

    try {
      if (_remoteStream != null) {
        for (final t in _remoteStream!.getTracks()) {
          t.stop();
        }
        await _remoteStream!.dispose();
      }
    } catch (_) {}
    _remoteStream = null;

    await _closePeerConnectionSafely();

    logI('🧹 [CallSession $callId] All WebRTC resources cleanly released');
  }
}
