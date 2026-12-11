import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';

class TtsService {
  final FlutterTts _flutterTts = FlutterTts();
  AudioPlayer? _alarmSpeechPlayer;
  StreamSubscription<void>? _playerCompleteSub;
  Completer<void>? _activeSpeechCompleter;
  Future<void>? _initFuture;
  bool _isInitialized = false;
  bool _isAborted = false;

  static final AudioContext _alarmSpeechAudioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.speech,
      usageType: AndroidUsageType.alarm,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
  );

  TtsService() {
    unawaited(_initTts());
  }

  Future<void> _initTts() {
    if (_isInitialized) return Future<void>.value();
    return _initFuture ??= _performInit();
  }

  Future<void> _performInit() async {
    try {
      try {
        await _flutterTts.setLanguage("en-US");
      } catch (_) {}
      try {
        await _flutterTts.setSpeechRate(0.5);
      } catch (_) {}
      try {
        await _flutterTts.setVolume(1.0);
      } catch (_) {}
      try {
        await _flutterTts.setPitch(1.0);
      } catch (_) {}
      try {
        await _flutterTts.setQueueMode(0);
      } catch (_) {}
      try {
        await _flutterTts.awaitSpeakCompletion(true);
      } catch (_) {}
      try {
        await _flutterTts.awaitSynthCompletion(true);
      } catch (_) {}
      _isInitialized = true;
    } catch (_) {
      _initFuture = null;
    }
  }

  /// Strips emoji pictographs/variation selectors so TTS engines don't read
  /// glyph names or pause silently on symbol characters.
  static String normalizeSpeechText(String raw) {
    final cleaned = raw
        .replaceAll(
          RegExp(
            r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0E}\u{FE0F}\u{200D}]',
            unicode: true,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isNotEmpty ? cleaned : raw.trim();
  }

  /// Returns available local/system voices on the user's device, preferring
  /// English and offline voices first.
  Future<List<Map<String, String>>> getAvailableVoices() async {
    await _initTts();
    try {
      final dynamic rawVoices = await _flutterTts.getVoices;
      if (rawVoices is List) {
        final List<Map<String, String>> result = [];
        for (final voice in rawVoices) {
          if (voice is Map) {
            final name = (voice['name'] ?? '').toString();
            final locale = (voice['locale'] ?? '').toString();
            final isNetworkOnly =
                name.toLowerCase().contains('network') ||
                voice['network_required'] == true ||
                voice['network_required']?.toString().toLowerCase() == 'true';
            if (name.isNotEmpty && !isNetworkOnly) {
              result.add({'name': name, 'locale': locale});
            }
          }
        }
        result.sort((a, b) {
          final aEn = (a['locale'] ?? '').toLowerCase().startsWith('en')
              ? 0
              : 1;
          final bEn = (b['locale'] ?? '').toLowerCase().startsWith('en')
              ? 0
              : 1;
          if (aEn != bEn) return aEn.compareTo(bEn);
          return (a['name'] ?? '').compareTo(b['name'] ?? '');
        });
        return result;
      }
    } catch (_) {}
    return [];
  }

  bool _isUsableLocalEnglishVoice(Map voice) {
    final name = (voice['name'] ?? '').toString().toLowerCase();
    final locale = (voice['locale'] ?? '').toString().toLowerCase();
    final isNetworkOnly =
        name.contains('network') ||
        voice['network_required'] == true ||
        voice['network_required']?.toString().toLowerCase() == 'true';
    final isEnglish = locale.isEmpty || locale.startsWith('en');
    return name.isNotEmpty && isEnglish && !isNetworkOnly;
  }

  /// Configures voice parameters according to requested voice type:
  /// 'mentor', 'male', 'female', 'nova', 'cosmic', 'custom', or 'default'.
  Future<void> applyVoiceSettings(
    String voiceType, {
    String? customVoiceName,
    String? customVoiceLocale,
    double volume = 1.0,
  }) async {
    await _initTts();
    try {
      await _flutterTts.setVolume(volume.clamp(0.0, 1.0));
    } catch (_) {}

    try {
      if (voiceType == 'custom' &&
          customVoiceName != null &&
          customVoiceName.isNotEmpty) {
        final voiceResult = await _flutterTts.setVoice({
          "name": customVoiceName,
          "locale": (customVoiceLocale != null && customVoiceLocale.isNotEmpty)
              ? customVoiceLocale
              : "en-US",
        });
        if (voiceResult == 0) {
          try {
            await _flutterTts.clearVoice();
          } catch (_) {}
          await _flutterTts.setLanguage("en-US");
        }
        await _flutterTts.setPitch(1.0);
        await _flutterTts.setSpeechRate(0.5);
        return;
      }

      // Restore clean en-US default voice before checking persona overrides so
      // switching back from male/female/custom never leaves an old voice stuck.
      try {
        await _flutterTts.clearVoice();
      } catch (_) {}
      try {
        await _flutterTts.setLanguage("en-US");
      } catch (_) {}

      if (voiceType == 'male' || voiceType == 'female') {
        final dynamic voices = await _flutterTts.getVoices;
        if (voices is List && voices.isNotEmpty) {
          for (final voice in voices) {
            if (voice is Map && _isUsableLocalEnglishVoice(voice)) {
              final name = (voice['name'] ?? '').toString().toLowerCase();
              final gender = (voice['gender'] ?? '').toString().toLowerCase();

              final bool isExplicitMale =
                  gender == 'male' ||
                  (name.contains('male') && !name.contains('female')) ||
                  name.contains('m-local') ||
                  name.contains('sfg') ||
                  name.contains('iob') ||
                  name.contains('iom') ||
                  name.contains('iol') ||
                  name.contains('olb') ||
                  name.contains('rdb') ||
                  name.contains('cbi');

              final bool isExplicitFemale =
                  gender == 'female' ||
                  name.contains('female') ||
                  name.contains('f-local') ||
                  name.contains('sfd') ||
                  name.contains('tpf') ||
                  name.contains('tpc') ||
                  name.contains('fis');

              if (voiceType == 'male' && isExplicitMale) {
                await _flutterTts.setVoice({
                  "name": voice['name'].toString(),
                  "locale": voice['locale']?.toString() ?? "en-US",
                });
                break;
              } else if (voiceType == 'female' && isExplicitFemale) {
                await _flutterTts.setVoice({
                  "name": voice['name'].toString(),
                  "locale": voice['locale']?.toString() ?? "en-US",
                });
                break;
              }
            }
          }
        }
      }

      // Apply pitch & speech rate tuning
      if (voiceType == 'nova') {
        await _flutterTts.setPitch(1.12);
        await _flutterTts.setSpeechRate(0.51);
      } else if (voiceType == 'mentor') {
        await _flutterTts.setPitch(0.92);
        await _flutterTts.setSpeechRate(0.47);
      } else if (voiceType == 'cosmic') {
        await _flutterTts.setPitch(1.05);
        await _flutterTts.setSpeechRate(0.50);
      } else if (voiceType == 'male') {
        await _flutterTts.setPitch(0.86);
        await _flutterTts.setSpeechRate(0.48);
      } else if (voiceType == 'female') {
        await _flutterTts.setPitch(1.14);
        await _flutterTts.setSpeechRate(0.51);
      } else {
        await _flutterTts.setPitch(1.0);
        await _flutterTts.setSpeechRate(0.5);
      }
    } catch (_) {}
  }

  /// Generates a spoken daily focus briefing text from NOVA
  String formatNovaDailyBriefing({
    required String userName,
    required List<String> topTasks,
    String? motivationalQuote,
  }) {
    final greeting =
        "Good morning ${userName.isNotEmpty ? userName : 'there'}! This is Nova, your Time Chart assistant.";
    if (topTasks.isEmpty) {
      return "$greeting You have a clean slate today. What would you like to accomplish first?";
    }
    final taskList = topTasks.take(3).map((t) => "- $t").join(", ");
    final quote =
        motivationalQuote ??
        "Consistency is the bridge between goals and achievement.";
    return "$greeting Today, you have ${topTasks.length} key commitments: $taskList. $quote Let's make today count!";
  }

  /// Speaks text directly out loud with specified voice type.
  /// When [useAlarmStream] is true on Android, synthesizes speech to WAV and
  /// plays it via Android's Alarm stream (`AndroidUsageType.alarm`) so hardware
  /// Alarm volume controls it cleanly instead of Media volume.
  /// Returns `true` if speech playback succeeded or was started cleanly.
  Future<bool> speakText(
    String text, {
    String voiceType = 'default',
    String? customVoiceName,
    String? customVoiceLocale,
    double volume = 1.0,
    bool useAlarmStream = false,
  }) async {
    final spokenText = normalizeSpeechText(text);
    if (spokenText.isEmpty) return false;

    await _stopInternal(markAborted: false);
    _isAborted = false;

    await applyVoiceSettings(
      voiceType,
      customVoiceName: customVoiceName,
      customVoiceLocale: customVoiceLocale,
      volume: volume,
    );
    if (_isAborted) return false;

    if (useAlarmStream && !kIsWeb && Platform.isAndroid) {
      final played = await _speakViaAlarmStream(spokenText, volume: volume);
      if (played) return true;
      if (_isAborted) return false;
    }

    return await _speakDirectWithFallback(spokenText, volume: volume);
  }

  Future<bool> _speakDirectWithFallback(
    String spokenText, {
    required double volume,
  }) async {
    try {
      final dynamic result = await _flutterTts
          .speak(spokenText, focus: true)
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () async {
              try {
                await _flutterTts.stop();
              } catch (_) {}
              return 1;
            },
          );
      if (_isAborted) return false;
      if (result == 1 || result == null) {
        return true;
      }
    } catch (_) {
      if (_isAborted) return false;
    }

    // Recovery attempt: reset to device default English voice if custom/gender
    // voice failed or native engine was briefly wedged.
    try {
      await _flutterTts.stop();
      try {
        await _flutterTts.clearVoice();
      } catch (_) {}
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setVolume(volume.clamp(0.1, 1.0));
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(0.5);
      final dynamic retryResult = await _flutterTts
          .speak(spokenText, focus: true)
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () async {
              try {
                await _flutterTts.stop();
              } catch (_) {}
              return 1;
            },
          );
      return !_isAborted && (retryResult == 1 || retryResult == null);
    } catch (_) {
      return false;
    }
  }

  Future<bool> _speakViaAlarmStream(
    String text, {
    required double volume,
  }) async {
    final String fileName =
        'nova_alarm_tts_${DateTime.now().millisecondsSinceEpoch}.wav';
    final String? synthPath = await _synthesizeToFilePath(text, fileName);
    if (synthPath == null) return false;
    if (_isAborted) {
      _deleteTempFileBestEffort(synthPath);
      return false;
    }

    final completer = Completer<void>();
    try {
      final player = _alarmSpeechPlayer ??= AudioPlayer(
        playerId: 'nova_alarm_tts',
      );
      await player.setReleaseMode(ReleaseMode.stop);
      try {
        await player.setAudioContext(_alarmSpeechAudioContext);
      } catch (_) {}
      await player.setVolume(volume.clamp(0.1, 1.0));
      await _playerCompleteSub?.cancel();
      _activeSpeechCompleter = completer;
      _playerCompleteSub = player.onPlayerComplete.listen((_) {
        if (!completer.isCompleted) completer.complete();
      });
      await player.play(DeviceFileSource(synthPath));
      if (!_isAborted) {
        await completer.future.timeout(
          const Duration(seconds: 30),
          onTimeout: () {},
        );
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      if (identical(_activeSpeechCompleter, completer)) {
        _activeSpeechCompleter = null;
      }
      try {
        await _playerCompleteSub?.cancel();
      } catch (_) {}
      _playerCompleteSub = null;
      _deleteTempFileBestEffort(synthPath);
    }
  }

  void _deleteTempFileBestEffort(String path) {
    try {
      final file = File(path);
      if (file.existsSync()) {
        file.delete().ignore();
      }
    } catch (_) {}
  }

  /// Stop any ongoing speech
  Future<void> stop() => _stopInternal(markAborted: true);

  Future<void> _stopInternal({required bool markAborted}) async {
    if (markAborted) {
      _isAborted = true;
    }
    final completer = _activeSpeechCompleter;
    _activeSpeechCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    try {
      await _playerCompleteSub?.cancel();
    } catch (_) {}
    _playerCompleteSub = null;
    try {
      await _alarmSpeechPlayer?.stop();
    } catch (_) {}
    try {
      await _flutterTts.stop();
    } catch (_) {}
  }

  /// Releases any underlying audio player resources.
  Future<void> dispose() async {
    await stop();
    try {
      await _alarmSpeechPlayer?.dispose();
    } catch (_) {}
    _alarmSpeechPlayer = null;
  }

  /// Generates an audio file from the given text and returns its absolute path.
  Future<String?> generateAudioFile(
    String text,
    String fileName, {
    String voiceType = 'default',
    String? customVoiceName,
    String? customVoiceLocale,
    double volume = 1.0,
  }) async {
    try {
      await applyVoiceSettings(
        voiceType,
        customVoiceName: customVoiceName,
        customVoiceLocale: customVoiceLocale,
        volume: volume,
      );
      return await _synthesizeToFilePath(text, fileName);
    } catch (_) {}
    return null;
  }

  Future<String?> _synthesizeToFilePath(String text, String fileName) async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        Directory? targetDir;
        try {
          targetDir = await getTemporaryDirectory();
        } catch (_) {}
        targetDir ??= await (() async {
          try {
            return await getApplicationSupportDirectory();
          } catch (_) {
            return null;
          }
        })();
        targetDir ??= await (() async {
          try {
            return await getApplicationDocumentsDirectory();
          } catch (_) {
            return null;
          }
        })();

        if (targetDir != null) {
          final fullPath =
              '${targetDir.path}${Platform.pathSeparator}$fileName';
          final dynamic result = await _flutterTts
              .synthesizeToFile(text, fullPath, true)
              .timeout(const Duration(seconds: 10), onTimeout: () => 0);
          if (result == 1) {
            final file = File(fullPath);
            for (int attempt = 0; attempt < 10; attempt++) {
              if (await file.exists() && (await file.length()) > 44) {
                return fullPath;
              }
              await Future.delayed(const Duration(milliseconds: 80));
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
