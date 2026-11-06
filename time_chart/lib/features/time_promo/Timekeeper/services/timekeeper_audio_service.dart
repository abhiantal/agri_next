import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';

/// Available built-in alarm sounds with human-friendly titles
class BuiltInAlarmSound {
  final String title;
  final String assetPath;
  final String description;

  const BuiltInAlarmSound({
    required this.title,
    required this.assetPath,
    required this.description,
  });
}

class TimekeeperAudioService {
  static TimekeeperAudioService? _instance;
  TimekeeperAudioService._();

  static TimekeeperAudioService get instance =>
      _instance ??= TimekeeperAudioService._();

  final AudioPlayer _player = AudioPlayer();
  String? _currentlyPreviewingPath;
  StreamSubscription? _playerCompleteSub;

  /// Default pre-bundled sound library
  static const List<BuiltInAlarmSound> defaultSounds = [
    BuiltInAlarmSound(
      title: 'Default Alarm',
      assetPath: 'assets/sounds/alarm_default.mp3',
      description: 'Lively, crisp standard wake-up call',
    ),
    BuiltInAlarmSound(
      title: 'Morning Breeze',
      assetPath: 'assets/sounds/morning_breeze.mp3',
      description: 'Gentle, soothing natural acoustic vibe',
    ),
    BuiltInAlarmSound(
      title: 'Gentle Chime',
      assetPath: 'assets/sounds/gentle_chime.mp3',
      description: 'Peaceful harmonic bells',
    ),
    BuiltInAlarmSound(
      title: 'Classic Alarm',
      assetPath: 'assets/sounds/classic_alarm.mp3',
      description: 'Traditional mechanical twin-bell alarm clock',
    ),
    BuiltInAlarmSound(
      title: 'Digital Bell',
      assetPath: 'assets/sounds/digital_bell.mp3',
      description: 'Modern digital rhythmic beep',
    ),
  ];

  String? get currentlyPreviewingPath => _currentlyPreviewingPath;

  /// Preview a sound (either asset path or local file system path)
  Future<void> previewSound(String path, {double volume = 1.0}) async {
    try {
      if (_currentlyPreviewingPath == path) {
        // Toggle stop if already playing the same sound
        await stopPreview();
        return;
      }

      await _player.stop();
      _currentlyPreviewingPath = path;
      await _player.setVolume(volume.clamp(0.0, 1.0));

      if (path.startsWith('assets/')) {
        // Asset sound
        final cleanPath = path.replaceFirst('assets/', '');
        await _player.play(AssetSource(cleanPath));
      } else {
        // Local device audio file
        await _player.play(DeviceFileSource(path));
      }

      await _playerCompleteSub?.cancel();
      _playerCompleteSub = _player.onPlayerComplete.listen((_) {
        _currentlyPreviewingPath = null;
      });
    } catch (_) {
      _currentlyPreviewingPath = null;
    }
  }

  /// Stop any active audio preview
  Future<void> stopPreview() async {
    try {
      await _playerCompleteSub?.cancel();
      _playerCompleteSub = null;
      await _player.stop();
    } catch (_) {}
    _currentlyPreviewingPath = null;
  }

  /// Pick custom audio file from device storage
  Future<Map<String, String>?> pickCustomSound() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg', 'aac'],
      );

      if (file != null && file.path != null) {
        final fileName = file.name;
        return {
          'path': file.path!,
          'title': fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), ''),
        };
      }
    } catch (_) {}
    return null;
  }

  final AudioPlayer _alarmFallbackPlayer = AudioPlayer();
  bool _isFallbackPlaying = false;

  bool get isFallbackPlaying => _isFallbackPlaying;

  /// Play fallback alarm audio loop if native alarm audio is silent or custom
  Future<void> playAlarmFallback(String soundPath, double volume) async {
    try {
      if (_isFallbackPlaying) return;
      _isFallbackPlaying = true;
      await _alarmFallbackPlayer.setReleaseMode(ReleaseMode.loop);
      await _alarmFallbackPlayer.setVolume(volume.clamp(0.1, 1.0));

      final cleanPath = soundPath.trim().isNotEmpty
          ? soundPath.trim()
          : 'assets/sounds/alarm_default.mp3';

      if (cleanPath.startsWith('assets/')) {
        final assetRel = cleanPath.replaceFirst('assets/', '');
        await _alarmFallbackPlayer.play(AssetSource(assetRel));
      } else {
        await _alarmFallbackPlayer.play(DeviceFileSource(cleanPath));
      }
    } catch (_) {
      _isFallbackPlaying = false;
    }
  }

  /// Stop fallback alarm audio loop
  Future<void> stopAlarmFallback() async {
    try {
      _isFallbackPlaying = false;
      await _alarmFallbackPlayer.stop();
    } catch (_) {}
  }

  void dispose() {
    _playerCompleteSub?.cancel();
    _player.dispose();
    _alarmFallbackPlayer.dispose();
  }
}
