import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user-picked custom audio files into app support storage so Android
/// temp-cache eviction cannot remove alarm/timer tones before they fire.
class CustomAudioStorage {
  CustomAudioStorage._();

  static const String defaultAlarmFallback = 'assets/sounds/alarm_default.mp3';
  static const String _customTracksPrefsKey = 'custom_alarm_audio_library_v1';

  /// Copies [sourcePath] into persistent `<appSupport>/custom_audio/`.
  /// Falls back to [sourcePath] if copying fails or storage is unavailable.
  static Future<String> persistPickedAudioFile({
    required String sourcePath,
    required String fileName,
  }) async {
    try {
      final src = File(sourcePath);
      if (!await src.exists()) return sourcePath;

      final dir = await getApplicationSupportDirectory();
      final audioDir = Directory(
        '${dir.path}${Platform.pathSeparator}custom_audio',
      );
      if (!await audioDir.exists()) {
        await audioDir.create(recursive: true);
      }

      final sanitized = fileName.trim().replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );
      final safeName = sanitized.isNotEmpty ? sanitized : 'custom_tone.mp3';
      final destPath =
          '${audioDir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}_$safeName';

      await src.copy(destPath);
      return destPath;
    } catch (_) {
      return sourcePath;
    }
  }

  /// Ensures local custom file paths still exist on disk; otherwise falls back
  /// to [fallback] so scheduled alarms never ring in total silence.
  static String resolvePlayablePath(
    String rawPath, {
    String fallback = defaultAlarmFallback,
  }) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return fallback;
    if (trimmed.startsWith('assets/')) return trimmed;
    try {
      if (File(trimmed).existsSync()) {
        return trimmed;
      }
    } catch (_) {}
    return fallback;
  }

  /// Loads all durable custom audio tracks saved by the user.
  /// Entries whose files are no longer present on disk are pruned safely.
  static Future<List<Map<String, String>>> loadCustomTracks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_customTracksPrefsKey);
      if (raw == null || raw.isEmpty) return const <Map<String, String>>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <Map<String, String>>[];

      final valid = <Map<String, String>>[];
      final seenPaths = <String>{};
      bool changed = false;

      for (final item in decoded) {
        if (item is! Map) {
          changed = true;
          continue;
        }
        final path = (item['path'] ?? '').toString().trim();
        final title = (item['title'] ?? '').toString().trim();
        if (path.isEmpty ||
            path.startsWith('assets/') ||
            !seenPaths.add(path) ||
            !_trackExists(path)) {
          changed = true;
          continue;
        }
        valid.add(<String, String>{
          'path': path,
          'title': title.isNotEmpty ? title : _deriveTitleFromPath(path),
        });
      }

      if (changed) {
        await prefs.setString(_customTracksPrefsKey, jsonEncode(valid));
      }
      return valid;
    } catch (_) {
      return const <Map<String, String>>[];
    }
  }

  /// Adds (or promotes) a user-picked audio track in persistent storage so all
  /// added tunes remain selectable across sheets and sessions.
  static Future<List<Map<String, String>>> addCustomTrack({
    required String path,
    required String title,
  }) async {
    final trimmedPath = path.trim();
    if (trimmedPath.isEmpty || trimmedPath.startsWith('assets/')) {
      return await loadCustomTracks();
    }
    final resolvedTitle = title.trim().isNotEmpty
        ? title.trim()
        : _deriveTitleFromPath(trimmedPath);
    try {
      final existing = await loadCustomTracks();
      final updated = <Map<String, String>>[
        <String, String>{'path': trimmedPath, 'title': resolvedTitle},
        ...existing.where((t) => t['path'] != trimmedPath),
      ];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_customTracksPrefsKey, jsonEncode(updated));
      return updated;
    } catch (_) {
      return <Map<String, String>>[
        <String, String>{'path': trimmedPath, 'title': resolvedTitle},
      ];
    }
  }

  /// Removes a saved custom audio track by its file [path].
  static Future<List<Map<String, String>>> removeCustomTrack(
    String path,
  ) async {
    final trimmedPath = path.trim();
    try {
      final existing = await loadCustomTracks();
      final updated = existing
          .where((t) => t['path'] != trimmedPath)
          .toList(growable: false);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_customTracksPrefsKey, jsonEncode(updated));
      return updated;
    } catch (_) {
      return const <Map<String, String>>[];
    }
  }

  static bool _trackExists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  static String _deriveTitleFromPath(String path) {
    final fileName = path.split(RegExp(r'[/\\]')).last;
    return fileName
        .replaceFirst(RegExp(r'^\d+_'), '')
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
        .trim();
  }
}
