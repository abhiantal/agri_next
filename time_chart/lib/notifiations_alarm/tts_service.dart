import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

class TtsService {
  final FlutterTts _flutterTts = FlutterTts();
  bool _isInitialized = false;

  TtsService() {
    _initTts();
  }

  Future<void> _initTts() async {
    if (_isInitialized) return;
    try {
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.awaitSpeakCompletion(true);
    } catch (_) {}
    _isInitialized = true;
  }

  /// Returns available system voices on the user's device
  Future<List<Map<String, String>>> getAvailableVoices() async {
    await _initTts();
    try {
      final List<dynamic>? voices = await _flutterTts.getVoices;
      if (voices != null) {
        List<Map<String, String>> result = [];
        for (var voice in voices) {
          if (voice is Map) {
            final name = (voice['name'] ?? '').toString();
            final locale = (voice['locale'] ?? '').toString();
            if (name.isNotEmpty) {
              result.add({'name': name, 'locale': locale});
            }
          }
        }
        return result;
      }
    } catch (_) {}
    return [];
  }

  /// Configures voice parameters according to requested voice type:
  /// 'male', 'female', 'custom', or 'default'
  Future<void> applyVoiceSettings(
    String voiceType, {
    String? customVoiceName,
    String? customVoiceLocale,
    double volume = 1.0,
  }) async {
    await _initTts();
    await _flutterTts.setVolume(volume.clamp(0.0, 1.0));
    try {
      if (voiceType == 'custom' &&
          customVoiceName != null &&
          customVoiceName.isNotEmpty) {
        await _flutterTts.setVoice({
          "name": customVoiceName,
          "locale": (customVoiceLocale != null && customVoiceLocale.isNotEmpty)
              ? customVoiceLocale
              : "en-US",
        });
        await _flutterTts.setPitch(1.0);
        await _flutterTts.setSpeechRate(0.5);
        return;
      }

      // 1. Attempt to set explicit matching male/female system voice
      final List<dynamic>? voices = await _flutterTts.getVoices;
      if (voices != null && voices.isNotEmpty) {
        for (var voice in voices) {
          if (voice is Map) {
            final name = (voice['name'] ?? '').toString().toLowerCase();
            final gender = (voice['gender'] ?? '').toString().toLowerCase();

            bool isExplicitMale =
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

            bool isExplicitFemale =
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

      // 2. Apply pitch & speech rate tuning
      if (voiceType == 'nova') {
        await _flutterTts.setPitch(1.15);
        await _flutterTts.setSpeechRate(0.51);
      } else if (voiceType == 'mentor') {
        await _flutterTts.setPitch(0.90);
        await _flutterTts.setSpeechRate(0.47);
      } else if (voiceType == 'cosmic') {
        await _flutterTts.setPitch(1.05);
        await _flutterTts.setSpeechRate(0.50);
      } else if (voiceType == 'male') {
        await _flutterTts.setPitch(0.60); // Deep male pitch
        await _flutterTts.setSpeechRate(0.48);
      } else if (voiceType == 'female') {
        await _flutterTts.setPitch(1.35); // High female pitch
        await _flutterTts.setSpeechRate(0.52);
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

  /// Speaks text directly out loud with specified voice type
  Future<void> speakText(
    String text, {
    String voiceType = 'default',
    String? customVoiceName,
    String? customVoiceLocale,
    double volume = 1.0,
  }) async {
    await applyVoiceSettings(
      voiceType,
      customVoiceName: customVoiceName,
      customVoiceLocale: customVoiceLocale,
      volume: volume,
    );
    await _flutterTts.speak(text);
  }

  /// Stop any ongoing speech
  Future<void> stop() async {
    try {
      await _flutterTts.stop();
    } catch (_) {}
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

      if (Platform.isAndroid || Platform.isIOS) {
        var result = await _flutterTts.synthesizeToFile(text, fileName);
        if (result == 1) {
          final List<Directory?> candidateDirs = [];
          if (Platform.isAndroid) {
            try { candidateDirs.add(await getExternalStorageDirectory()); } catch (_) {}
            try { candidateDirs.add(await getApplicationDocumentsDirectory()); } catch (_) {}
            try { candidateDirs.add(await getTemporaryDirectory()); } catch (_) {}
          } else if (Platform.isIOS) {
            try { candidateDirs.add(await getApplicationDocumentsDirectory()); } catch (_) {}
            try { candidateDirs.add(await getTemporaryDirectory()); } catch (_) {}
          }

          // Poll for up to 1200ms for TTS synthesis file to be written to disk
          for (int attempt = 0; attempt < 12; attempt++) {
            for (final dir in candidateDirs) {
              if (dir != null) {
                final path = "${dir.path}/$fileName";
                final file = File(path);
                if (await file.exists() && (await file.length()) > 0) {
                  return path;
                }
              }
            }
            await Future.delayed(const Duration(milliseconds: 100));
          }
        }
      }
    } catch (_) {}
    return null;
  }
}

