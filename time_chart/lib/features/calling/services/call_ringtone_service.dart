// ============================================================
// FILE: lib/features/calling/services/call_ringtone_service.dart
// PURPOSE: Low-latency audio playback manager for incoming & outgoing VoIP ringtones
// ============================================================

import 'package:audioplayers/audioplayers.dart';
import 'package:time_chart/widgets/logger.dart';

class CallRingtoneService {
  static final CallRingtoneService _instance = CallRingtoneService._internal();
  factory CallRingtoneService() => _instance;
  CallRingtoneService._internal();

  AudioPlayer? _player;
  bool _isPlaying = false;
  String? _currentTone;
  bool get isPlaying => _isPlaying;

  /// Play incoming call ringtone on continuous loop without stutter or interruptions
  Future<void> playIncomingRingtone() async {
    // If already looping incoming ringtone, do not disrupt or restart!
    if (_isPlaying && _currentTone == 'incoming') return;

    try {
      await stop();
      final player = AudioPlayer();
      _player = player;
      _isPlaying = true;
      _currentTone = 'incoming';

      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(1.0);

      // Configure audio context for continuous phone ringtone (exclusive focus, voice communication stream)
      try {
        await player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: true,
              stayAwake: true,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.voiceCommunication,
              audioFocus: AndroidAudioFocus.gainTransientExclusive,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const {
                AVAudioSessionOptions.defaultToSpeaker,
              },
            ),
          ),
        );
      } catch (e) {
        logW('⚠️ CallRingtoneService: Could not configure audio context: $e');
      }

      await player.play(AssetSource('sounds/chat_call_ringtone.wav'));
      logI('🔔 CallRingtoneService: Playing incoming call ringtone (looping)');
    } catch (e) {
      _isPlaying = false;
      _currentTone = null;
      logW('⚠️ CallRingtoneService: Failed to play incoming ringtone: $e');
    }
  }

  /// Play outgoing call ringback dialing tone on continuous loop
  Future<void> playOutgoingRingtone() async {
    if (_isPlaying && _currentTone == 'outgoing') return;

    try {
      await stop();
      final player = AudioPlayer();
      _player = player;
      _isPlaying = true;
      _currentTone = 'outgoing';

      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(0.85);

      try {
        await player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: true,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.voiceCommunication,
              audioFocus: AndroidAudioFocus.gainTransientExclusive,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playAndRecord,
              options: const {AVAudioSessionOptions.defaultToSpeaker},
            ),
          ),
        );
      } catch (e) {
        logW('⚠️ CallRingtoneService: Could not configure audio context: $e');
      }

      await player.play(AssetSource('sounds/chat_outgoing_ringtone.wav'));
      logI('📞 CallRingtoneService: Playing outgoing ringback tone (looping)');
    } catch (e) {
      _isPlaying = false;
      _currentTone = null;
      logW('⚠️ CallRingtoneService: Failed to play outgoing ringback tone: $e');
    }
  }

  /// Stop active ringtone playback and immediately release player
  Future<void> stop() async {
    _isPlaying = false;
    _currentTone = null;
    final p = _player;
    _player = null;
    if (p != null) {
      try {
        await p.stop();
        await p.dispose();
      } catch (e) {
        logW('⚠️ CallRingtoneService: Error stopping player: $e');
      }
    }
  }
}
