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

  /// Play incoming call ringtone (delegated to CallKit; kept here as safe stub)
  Future<void> playIncomingRingtone({String? callId}) async {
    // Incoming calls ring natively through CallKit with system ringtone
    logI(
      '🔔 [CallRingtoneService] Incoming ringtone managed natively via CallKit',
    );
  }

  /// Play outgoing call dialing ringback tone seamlessly
  Future<void> playOutgoingRingtone({String? callId}) async {
    if (_isPlaying && _currentTone == 'outgoing') return;

    final int token = ++_sessionToken;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;

    try {
      await _teardownCurrentPlayer();
      if (_sessionToken != token) return;

      final player = AudioPlayer();
      _player = player;
      _isPlaying = true;
      _currentTone = 'outgoing';

      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(0.85);

      if (_sessionToken != token) {
        try {
          await player.stop();
          await player.dispose();
        } catch (_) {}
        return;
      }

      await player.play(AssetSource('sounds/chat_outgoing_ringtone.wav'));
      logI('📞 [CallRingtoneService] Playing outgoing ringback tone');

      // Safety watchdog: stop ringback after 45s
      _watchdogTimer = Timer(const Duration(seconds: 45), () {
        if (_sessionToken == token && _isPlaying) {
          logI(
            '⏱️ [CallRingtoneService] Watchdog timeout (45s), stopping ringback',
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
        '⚠️ [CallRingtoneService] Failed to play outgoing ringback tone: $e',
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
