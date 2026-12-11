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
  bool get hasLocalVideo =>
      (_localStream?.getVideoTracks().isNotEmpty ?? false);

  final List<RTCIceCandidate> _queuedRemoteCandidates = [];
  Timer? _statsMonitorTimer;
  Timer? _disconnectGraceTimer;
  int _iceRestartAttempts = 0;
  DateTime? _lastIceRestartAt;
  int _prevInboundAudioPackets = 0;
  int _prevInboundVideoPackets = 0;
  int _prevInboundPacketsLost = 0;
  int _currentVideoMaxBitrate = 1100000;
  double _currentVideoScale = 1.0;
  int _healthyQualityTicks = 0;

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
        if (_isDisposed ||
            candidate.candidate == null ||
            candidate.candidate!.isEmpty) {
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
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          _handleFailedState();
        } else if (state ==
            RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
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

        if (event.track.kind == 'video' && remoteRenderer.textureId != null) {
          await remoteRenderer.setSrcObject(stream: _remoteStream);
        } else if ((_remoteStream?.getVideoTracks().isNotEmpty ?? false) &&
            remoteRenderer.textureId != null &&
            remoteRenderer.srcObject?.id != _remoteStream?.id) {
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
    if (_canTriggerIceRestart() && isCaller) {
      Future.delayed(const Duration(seconds: 2), () {
        if (_isDisposed) return;
        final pcState = _peerConnection?.connectionState;
        final iceState = _peerConnection?.iceConnectionState;
        final stillDisconnected =
            pcState ==
                RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected;
        if (stillDisconnected && _canTriggerIceRestart()) {
          _recordIceRestartAttempt();
          logW(
            '⚠️ [CallSession $callId] Still disconnected after 2s — triggering proactive ICE restart...',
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
          pcState ==
              RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          iceState == RTCIceConnectionState.RTCIceConnectionStateDisconnected;
      if (stillDisconnected) {
        logE('❌ [CallSession $callId] Reconnect grace period timed out');
        onEnded();
      }
    });
  }

  void _handleFailedState() {
    _disconnectGraceTimer?.cancel();
    if (_canTriggerIceRestart() && isCaller) {
      _recordIceRestartAttempt();
      if (!_isReconnecting) {
        _isReconnecting = true;
        onReconnectingChanged?.call(true);
      }
      logW(
        '⚠️ [CallSession $callId] Connection failed, attempting ICE restart ($_iceRestartAttempts/2)...',
      );
      restartIce();
    } else if (_canTriggerIceRestart() && !isCaller) {
      _recordIceRestartAttempt();
      if (!_isReconnecting) {
        _isReconnecting = true;
        onReconnectingChanged?.call(true);
      }
      // Give caller's ICE restart offer 7s before failing permanently
      _disconnectGraceTimer = Timer(const Duration(seconds: 7), () {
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

  bool _canTriggerIceRestart() {
    if (_iceRestartAttempts >= 2) return false;
    if (_lastIceRestartAt == null) return true;
    return DateTime.now().difference(_lastIceRestartAt!) >=
        const Duration(seconds: 4);
  }

  void _recordIceRestartAttempt() {
    _iceRestartAttempts++;
    _lastIceRestartAt = DateTime.now();
  }

  /// Start microphone and camera with robust hardware + delay-agnostic AEC
  Future<bool> _startLocalStream() async {
    final audioConstraints = <String, dynamic>{
      'echoCancellation': true,
      'noiseSuppression': true,
      'autoGainControl': true,
      'highpassFilter': true,
      'channelCount': 1,
      'optional': [
        {'googEchoCancellation': true},
        {'googEchoCancellation2': true},
        {'googDAEchoCancellation': true},
        {'googNoiseSuppression': true},
        {'googNoiseSuppression2': true},
        {'googAutoGainControl': true},
        {'googAutoGainControl2': true},
        {'googHighpassFilter': true},
        {'googTypingNoiseDetection': true},
        {'echoCancellation': true},
      ],
    };

    MediaStream? stream;

    if (isVideo) {
      // Mobile-tuned P2P ladder (avoids flutter_webrtc 1.7 GetUserMediaImpl
      // {'ideal': ...} bug on native by passing concrete numeric constraints).
      final resolutions = [
        {'w': 960, 'h': 540, 'fps': 24},
        {'w': 640, 'h': 480, 'fps': 24},
        {'w': 480, 'h': 360, 'fps': 20},
      ];

      for (final res in resolutions) {
        if (_isDisposed) return false;
        try {
          final videoConstraints = kIsWeb
              ? <String, dynamic>{
                  'facingMode': 'user',
                  'width': {'ideal': res['w']},
                  'height': {'ideal': res['h']},
                  'frameRate': {'ideal': res['fps']},
                }
              : <String, dynamic>{
                  'facingMode': 'user',
                  'width': res['w'],
                  'height': res['h'],
                  'frameRate': res['fps'],
                };
          stream = await navigator.mediaDevices.getUserMedia({
            'audio': audioConstraints,
            'video': videoConstraints,
          });
          break;
        } catch (e) {
          logW(
            '⚠️ [CallSession $callId] Video capture ${res['w']}x${res['h']}@${res['fps']} failed: $e',
          );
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
    if (_localTracksAttached ||
        _peerConnection == null ||
        _localStream == null ||
        _isDisposed) {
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
      final tunedSdp = tuneCallSdp(offer.sdp, isVideo: isVideo);
      final desc = RTCSessionDescription(tunedSdp, offer.type);
      await _peerConnection!.setLocalDescription(desc);
      unawaited(_configureSenderParameters());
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
      final tunedSdp = tuneCallSdp(answer.sdp, isVideo: isVideo);
      final desc = RTCSessionDescription(tunedSdp, answer.type);
      await _peerConnection!.setLocalDescription(desc);
      unawaited(_configureSenderParameters());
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
      logI(
        '✅ [CallSession $callId] Remote answer configured (renegotiation=$isRenegotiation)',
      );
    } catch (e) {
      logE('❌ [CallSession $callId] handleRemoteAnswer error', error: e);
    }
  }

  /// Add remote ICE candidate (or queue if peer connection / remote description is pending)
  Future<void> addRemoteCandidate(Map<String, dynamic> candidateMap) async {
    if (_isDisposed) return;
    try {
      final sdp = candidateMap['candidate'] as String?;
      if (sdp == null || sdp.isEmpty) return;

      final cand = RTCIceCandidate(
        sdp,
        candidateMap['sdpMid'] as String?,
        (candidateMap['sdpMLineIndex'] as num?)?.toInt(),
      );

      if (_peerConnection != null && _isRemoteDescriptionSet) {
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

  /// Monitor bi-directional audio/video health and adapt video bitrate smoothly
  void _startMediaQualityMonitor() {
    _statsMonitorTimer?.cancel();
    _prevInboundAudioPackets = 0;
    _prevInboundVideoPackets = 0;
    _prevInboundPacketsLost = 0;
    _healthyQualityTicks = 0;

    _statsMonitorTimer = Timer.periodic(const Duration(seconds: 3), (
      timer,
    ) async {
      if (_isDisposed || _peerConnection == null) {
        timer.cancel();
        return;
      }
      try {
        final reports = await _peerConnection!.getStats();
        int inboundAudioPackets = 0;
        int outboundAudioPackets = 0;
        int inboundVideoPackets = 0;
        int inboundPacketsLost = 0;
        double currentRttSeconds = 0.0;

        for (final report in reports) {
          final kind = report.values['kind'] ?? report.values['mediaType'];
          if (report.type == 'inbound-rtp' && kind == 'audio') {
            inboundAudioPackets +=
                (report.values['packetsReceived'] as num?)?.toInt() ?? 0;
            inboundPacketsLost +=
                (report.values['packetsLost'] as num?)?.toInt() ?? 0;
          } else if (report.type == 'inbound-rtp' && kind == 'video') {
            inboundVideoPackets +=
                (report.values['packetsReceived'] as num?)?.toInt() ?? 0;
            inboundPacketsLost +=
                (report.values['packetsLost'] as num?)?.toInt() ?? 0;
          } else if (report.type == 'outbound-rtp' && kind == 'audio') {
            outboundAudioPackets +=
                (report.values['packetsSent'] as num?)?.toInt() ?? 0;
          } else if (report.type == 'candidate-pair' &&
              report.values['nominated'] == true) {
            currentRttSeconds =
                (report.values['currentRoundTripTime'] as num?)?.toDouble() ??
                currentRttSeconds;
          }
        }

        final audioDelta = inboundAudioPackets - _prevInboundAudioPackets;
        final videoDelta = inboundVideoPackets - _prevInboundVideoPackets;
        final totalPacketDelta = audioDelta + videoDelta;
        final lossDelta = (inboundPacketsLost - _prevInboundPacketsLost).clamp(
          0,
          1000000,
        );
        _prevInboundAudioPackets = inboundAudioPackets;
        _prevInboundVideoPackets = inboundVideoPackets;
        _prevInboundPacketsLost = inboundPacketsLost;

        logI(
          '📊 [CallSession $callId] Audio(tx=$outboundAudioPackets, rx=$inboundAudioPackets) Video(rx=$inboundVideoPackets) LossDelta=$lossDelta RTT=${(currentRttSeconds * 1000).round()}ms',
        );

        // Adaptive video congestion control: avoid macroblock collapse on 4G
        if (isVideo && totalPacketDelta > 0) {
          final lossRatio = lossDelta / (totalPacketDelta + lossDelta);
          await _adaptVideoBitrate(
            lossRatio: lossRatio,
            rttSec: currentRttSeconds,
          );
        }

        // Self-heal: If call stays connected >6s with 0 inbound audio packets, trigger ICE restart
        if (timer.tick >= 2 &&
            inboundAudioPackets == 0 &&
            _canTriggerIceRestart() &&
            isCaller) {
          _recordIceRestartAttempt();
          logW(
            '⚠️ [CallSession $callId] Zero audio packets received! Triggering ICE restart...',
          );
          await restartIce();
        }
      } catch (_) {}
    });
  }

  /// Configure RTP sender priorities & bitrate caps (Audio high-priority, Video balanced)
  Future<void> _configureSenderParameters() async {
    if (_peerConnection == null || _isDisposed) return;
    try {
      final senders = await _peerConnection!.getSenders();
      for (final sender in senders) {
        final kind = sender.track?.kind;
        if (kind != 'audio' && kind != 'video') continue;
        final params = sender.parameters;
        final encodings = params.encodings;
        if (encodings == null || encodings.isEmpty) continue;

        if (kind == 'audio') {
          for (final enc in encodings) {
            enc.maxBitrate = 40000;
            enc.networkPriority = RTCPriorityType.high;
            enc.priority = RTCPriorityType.high;
          }
        } else if (kind == 'video') {
          params.degradationPreference = RTCDegradationPreference.BALANCED;
          for (final enc in encodings) {
            enc.minBitrate = 220000;
            enc.maxBitrate = _currentVideoMaxBitrate;
            enc.maxFramerate = 24;
            enc.scaleResolutionDownBy = _currentVideoScale;
            enc.networkPriority = RTCPriorityType.medium;
            enc.priority = RTCPriorityType.medium;
          }
        }
        await sender.setParameters(params);
      }
    } catch (_) {}
  }

  Future<void> _adaptVideoBitrate({
    required double lossRatio,
    required double rttSec,
  }) async {
    int targetBitrate = _currentVideoMaxBitrate;
    double targetScale = _currentVideoScale;

    if (lossRatio > 0.05 || rttSec > 0.35) {
      _healthyQualityTicks = 0;
      if (_currentVideoMaxBitrate > 650000) {
        targetBitrate = 650000;
        targetScale = 1.25;
      } else {
        targetBitrate = 380000;
        targetScale = 1.5;
      }
    } else if (lossRatio < 0.015 && rttSec < 0.18) {
      _healthyQualityTicks++;
      if (_healthyQualityTicks >= 2 && _currentVideoMaxBitrate < 1100000) {
        targetBitrate = _currentVideoMaxBitrate < 650000 ? 650000 : 1100000;
        targetScale = targetBitrate >= 1100000 ? 1.0 : 1.25;
        _healthyQualityTicks = 0;
      }
    }

    if (targetBitrate != _currentVideoMaxBitrate ||
        targetScale != _currentVideoScale) {
      _currentVideoMaxBitrate = targetBitrate;
      _currentVideoScale = targetScale;
      await _configureSenderParameters();
    }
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

  /// Full call SDP optimization: tunes Opus audio + sets clean video bitrate floor/cap
  @visibleForTesting
  static String tuneCallSdp(String? sdp, {bool isVideo = false}) {
    final audioTuned = tuneOpusSdp(sdp);
    if (!isVideo || audioTuned.isEmpty) return audioTuned;

    final usesCrLf = audioTuned.contains('\r\n');
    final separator = usesCrLf ? '\r\n' : '\n';
    final lines = audioTuned.split(RegExp(r'\r?\n'));
    final output = <String>[];
    bool inVideoSection = false;
    bool insertedVideoBitrate = false;

    for (final line in lines) {
      if (line.startsWith('m=')) {
        inVideoSection = line.startsWith('m=video');
        insertedVideoBitrate = false;
      }

      // Skip existing b=AS in video section so we set an explicit ceiling
      if (inVideoSection && line.startsWith('b=AS:')) {
        continue;
      }

      var updated = line;
      if (inVideoSection &&
          updated.startsWith('a=fmtp:') &&
          !updated.contains('apt=')) {
        if (!updated.contains('x-google-start-bitrate=')) {
          updated = '$updated;x-google-start-bitrate=650';
        }
        if (!updated.contains('x-google-min-bitrate=')) {
          updated = '$updated;x-google-min-bitrate=220';
        }
        if (!updated.contains('x-google-max-bitrate=')) {
          updated = '$updated;x-google-max-bitrate=1200';
        }
      }

      output.add(updated);

      if (inVideoSection && !insertedVideoBitrate && line.startsWith('c=IN ')) {
        output.add('b=AS:1200');
        insertedVideoBitrate = true;
      }
    }

    return output.join(separator);
  }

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
