// ==============================================================================
// FILE: lib/features/calling/services/call_session.dart
// PURPOSE: Isolated, Per-Call WebRTC Session with Hardware AEC & Monitored Audio
// ==============================================================================

import 'dart:async';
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

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  MediaStream? _screenStream;

  bool _isDisposed = false;
  bool _isRemoteDescriptionSet = false;
  final bool _isScreenSharing = false;
  bool get isScreenSharing => _isScreenSharing;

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
  });

  /// Initialize PeerConnection and local audio/video media stream
  Future<bool> initialize(List<Map<String, dynamic>> iceServers) async {
    if (_isDisposed) return false;

    try {
      final config = {
        'iceServers': iceServers,
        'sdpSemantics': 'unified-plan',
        'iceCandidatePoolSize': 2,
      };

      _peerConnection = await createPeerConnection(config);

      _peerConnection!.onIceCandidate = (candidate) {
        if (_isDisposed || candidate.candidate == null) return;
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
          _disconnectGraceTimer?.cancel();
          _disconnectGraceTimer = null;
          _iceRestartAttempts = 0;
          _startMediaQualityMonitor();
          onConnected();
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          logW(
            '⚠️ [CallSession $callId] Disconnected, scheduling 10s grace period...',
          );
          _disconnectGraceTimer?.cancel();
          _disconnectGraceTimer = Timer(const Duration(seconds: 10), () {
            if (_isDisposed) return;
            if (_peerConnection?.connectionState ==
                RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
              logE('❌ [CallSession $callId] Reconnect grace period timed out');
              onEnded();
            }
          });
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          _disconnectGraceTimer?.cancel();
          if (_iceRestartAttempts < 1) {
            _iceRestartAttempts++;
            logW(
              '⚠️ [CallSession $callId] Connection failed, attempting 1x ICE restart...',
            );
            restartIce();
          } else {
            logE('❌ [CallSession $callId] Connection failed permanently');
            onFailed('Connection failed');
          }
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _disconnectGraceTimer?.cancel();
          onEnded();
        }
      };

      _peerConnection!.onTrack = (event) async {
        if (_isDisposed) return;
        logI(
          '🎥 [CallSession $callId] Remote track arrived: ${event.track.kind}',
        );
        if (event.streams.isNotEmpty) {
          _remoteStream = event.streams[0];
        } else {
          _remoteStream ??= await createLocalMediaStream('remote_$callId');
          _remoteStream!.addTrack(event.track);
        }

        if (event.track.kind == 'video') {
          remoteRenderer.srcObject = _remoteStream;
        }
        onRemoteStreamReceived?.call(_remoteStream!);
      };

      // Start local hardware media capture
      final streamAcquired = await _startLocalStream();
      return streamAcquired;
    } catch (e) {
      logE('❌ [CallSession $callId] Init exception', error: e);
      return false;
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
        } catch (_) {}
      }

      if (stream == null) {
        // Fallback to audio-only if camera unavailable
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
        stream.getTracks().forEach((t) => t.stop());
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
        videoOnlyStream.addTrack(stream.getVideoTracks().first);
        localRenderer.srcObject = videoOnlyStream;
      } catch (e) {
        logW(
          '⚠️ [CallSession $callId] Local video preview attachment note: $e',
        );
      }
    }

    // Add audio track with transceiver
    final audioTracks = stream.getAudioTracks();
    if (audioTracks.isNotEmpty && _peerConnection != null) {
      await _peerConnection!.addTransceiver(
        track: audioTracks.first,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv),
      );
    }

    // Add video track with transceiver if video call
    final videoTracks = stream.getVideoTracks();
    if (isVideo && videoTracks.isNotEmpty && _peerConnection != null) {
      await _peerConnection!.addTransceiver(
        track: videoTracks.first,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv),
      );
    }

    return true;
  }

  /// Create optimized SDP Offer
  Future<String?> createOffer() async {
    if (_peerConnection == null || _isDisposed) return null;
    try {
      final offer = await _peerConnection!.createOffer({});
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

  /// Apply remote Answer
  Future<void> handleRemoteAnswer(String answerSdp) async {
    if (_peerConnection == null || _isDisposed || _isRemoteDescriptionSet) {
      return;
    }
    try {
      final desc = RTCSessionDescription(answerSdp, 'answer');
      await _peerConnection!.setRemoteDescription(desc);
      _isRemoteDescriptionSet = true;
      await _drainQueuedCandidates();
      logI('✅ [CallSession $callId] Remote answer configured');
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
    for (final c in _queuedRemoteCandidates) {
      try {
        await _peerConnection!.addCandidate(c);
      } catch (_) {}
    }
    _queuedRemoteCandidates.clear();
  }

  /// ICE restart on connection interruption
  Future<void> restartIce() async {
    if (_peerConnection == null || _isDisposed) return;
    try {
      await _peerConnection!.restartIce();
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
          if (report.type == 'inbound-rtp' &&
              report.values['mediaType'] == 'audio') {
            inboundPackets +=
                (report.values['packetsReceived'] as num?)?.toInt() ?? 0;
          } else if (report.type == 'outbound-rtp' &&
              report.values['mediaType'] == 'audio') {
            outboundPackets +=
                (report.values['packetsSent'] as num?)?.toInt() ?? 0;
          }
        }

        logI(
          '📊 [CallSession $callId] Audio packets: Sent=$outboundPackets, Received=$inboundPackets',
        );

        // Self-heal: If call has been connected for >6s and inbound packets remain 0, trigger one ICE restart
        if (timer.tick >= 2 && inboundPackets == 0 && _iceRestartAttempts < 1) {
          _iceRestartAttempts++;
          logW(
            '⚠️ [CallSession $callId] Zero audio packets received! Triggering ICE restart...',
          );
          restartIce();
        }
      } catch (_) {}
    });
  }

  /// Opus SDP tuning: Crystal clear VoIP, no clipping, no Comfort Noise distortion
  String _tuneOpusSdp(String? sdp) {
    if (sdp == null || sdp.isEmpty) return sdp ?? '';
    var tuned = sdp;
    // Replace any legacy invalid cng parameter
    tuned = tuned.replaceAll(';cng=1', '');
    tuned = tuned.replaceAll('cng=1;', '');
    tuned = tuned.replaceAll('cng=1', '');

    if (tuned.contains('useinbandfec=1')) {
      tuned = tuned.replaceAll(
        'useinbandfec=1',
        'useinbandfec=1;usedtx=0;stereo=0;sprop-stereo=0;maxaveragebitrate=32000;minptime=10',
      );
    }
    return tuned;
  }

  void toggleMute(bool isMuted) {
    _localStream?.getAudioTracks().forEach((track) {
      track.enabled = !isMuted;
    });
  }

  void toggleCamera(bool isCameraOff) {
    _localStream?.getVideoTracks().forEach((track) {
      track.enabled = !isCameraOff;
    });
  }

  Future<void> switchCamera() async {
    final videoTrack = _localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      await Helper.switchCamera(videoTrack);
    }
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
      _localStream?.getTracks().forEach((t) => t.stop());
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;

    try {
      _screenStream?.getTracks().forEach((t) => t.stop());
      await _screenStream?.dispose();
    } catch (_) {}
    _screenStream = null;

    try {
      _remoteStream?.getTracks().forEach((t) => t.stop());
      await _remoteStream?.dispose();
    } catch (_) {}
    _remoteStream = null;

    try {
      await _peerConnection?.close();
    } catch (_) {}
    _peerConnection = null;

    try {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    } catch (_) {}

    logI('🧹 [CallSession $callId] All WebRTC resources cleanly released');
  }
}
