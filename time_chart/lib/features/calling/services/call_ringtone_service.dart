// ==============================================================================
// FILE: lib/features/calling/services/call_ringtone_service.dart
// PURPOSE: Low-Latency Outgoing Ringback Dialing Tone Manager
// ==============================================================================

import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:time_chart/widgets/logger.dart';

class CallRingtoneService {
  static final CallRingtoneService _instance = CallRingtoneService._internal();
  factory CallRingtoneService() => _instance;
  CallRingtoneService._internal();

  AudioPlayer? _player;
  bool _isPlaying = false;
  String? _currentTone;
  int _sessionToken = 0;
  Timer? _watchdogTimer;

  bool get isPlaying => _isPlaying;

  static final AudioContext _outgoingAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: true,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.voiceCommunicationSignalling,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playAndRecord,
      options: const {
        AVAudioSessionOptions.allowBluetooth,
        AVAudioSessionOptions.mixWithOthers,
      },
    ),
  );

  static final AudioContext _incomingAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: true,
      stayAwake: true,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.notificationRingtone,
      audioFocus: AndroidAudioFocus.gainTransient,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
  );

  /// Play incoming call ringtone natively or via in-app fallback when CallKit
  /// notifications are disabled/unavailable.
  Future<void> playIncomingRingtone({
    String? callId,
    bool forceInApp = false,
  }) async {
    if (!forceInApp) {
      logI(
        '🔔 [CallRingtoneService] Incoming ringtone delegated to CallKit (fallback ready)',
      );
      return;
    }
    await _startTone(
      toneKey: 'incoming',
      assetPath: 'sounds/digital_bell.mp3',
      volume: 1.0,
      audioContext: _incomingAudioContext,
    );
  }

  /// Play outgoing call dialing ringback tone without stealing WebRTC audio focus
  Future<void> playOutgoingRingtone({String? callId}) async {
    await _startTone(
      toneKey: 'outgoing',
      assetPath: 'sounds/chat_outgoing_ringtone.wav',
      volume: 0.75,
      audioContext: _outgoingAudioContext,
    );
  }

  Future<void> _startTone({
    required String toneKey,
    required String assetPath,
    required double volume,
    required AudioContext audioContext,
  }) async {
    if (_isPlaying && _currentTone == toneKey) return;

    final int token = ++_sessionToken;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;

    try {
      await _teardownCurrentPlayer();
      if (_sessionToken != token) return;

      final player = AudioPlayer();
      _player = player;
      _isPlaying = true;
      _currentTone = toneKey;

      await player.setAudioContext(audioContext);
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(volume);

      if (_sessionToken != token) {
        try {
          await player.stop();
          await player.dispose();
        } catch (_) {}
        return;
      }

      await player.play(AssetSource(assetPath));
      logI('📞 [CallRingtoneService] Playing $toneKey tone');

      // Safety watchdog: stop tone after 45s
      _watchdogTimer = Timer(const Duration(seconds: 45), () {
        if (_sessionToken == token && _isPlaying) {
          logI(
            '⏱️ [CallRingtoneService] Watchdog timeout (45s), stopping $toneKey tone',
          );
          stop();
        }
      });
    } catch (e) {
      if (_sessionToken == token) {
        _isPlaying = false;
        _currentTone = null;
      }
      logW(
        '⚠️ [CallRingtoneService] Failed to play $toneKey tone: $e',
      );
    }
  }

  /// Stop active ringback tone immediately
  Future<void> stop() async {
    ++_sessionToken;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _isPlaying = false;
    _currentTone = null;
    await _teardownCurrentPlayer();
  }

  Future<void> _teardownCurrentPlayer() async {
    final player = _player;
    _player = null;
    if (player != null) {
      try {
        await player.stop();
        await player.dispose();
      } catch (_) {}
    }
  }
}
