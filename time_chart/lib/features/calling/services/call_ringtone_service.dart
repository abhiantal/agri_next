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
  bool get isPlaying => _isPlaying;

  /// Play incoming call ringtone on loop
  Future<void> playIncomingRingtone() async {
    try {
      await stop();
      final player = AudioPlayer();
      _player = player;
      _isPlaying = true;
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(1.0);

      // Configure audio context for phone ringtone
      try {
        await player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: true,
              stayAwake: true,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.notificationRingtone,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.ambient,
              options: const {
                AVAudioSessionOptions.mixWithOthers,
                AVAudioSessionOptions.duckOthers,
              },
            ),
          ),
        );
      } catch (e) {
        logW('⚠️ CallRingtoneService: Could not configure audio context: $e');
      }

      await player.play(AssetSource('sounds/chat_call_ringtone.wav'));
      logI('🔔 CallRingtoneService: Playing incoming call ringtone');
    } catch (e) {
      _isPlaying = false;
      logW('⚠️ CallRingtoneService: Failed to play incoming ringtone: $e');
    }
  }

  /// Play outgoing call ringback dialing tone on loop
  Future<void> playOutgoingRingtone() async {
    try {
      await stop();
      final player = AudioPlayer();
      _player = player;
      _isPlaying = true;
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
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playAndRecord,
              options: const {
                AVAudioSessionOptions.defaultToSpeaker,
              },
            ),
          ),
        );
      } catch (e) {
        logW('⚠️ CallRingtoneService: Could not configure audio context: $e');
      }

      await player.play(AssetSource('sounds/chat_outgoing_ringtone.wav'));
      logI('📞 CallRingtoneService: Playing outgoing ringback tone');
    } catch (e) {
      _isPlaying = false;
      logW('⚠️ CallRingtoneService: Failed to play outgoing ringback tone: $e');
    }
  }

  /// Stop active ringtone playback and immediately release player
  Future<void> stop() async {
    _isPlaying = false;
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
