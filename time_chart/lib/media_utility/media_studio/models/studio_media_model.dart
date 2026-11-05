// ============================================================
// FILE: lib/media_utility/media_studio/models/studio_media_model.dart
// PURPOSE: Unified State and Project Models for Creative Media Studio
// ============================================================

import 'dart:io';
import '../../media_asset_model.dart';
import '../../media_display.dart';

class StudioAudioTrack {
  final String id;
  final String title;
  final String artist;
  final String duration;
  final String pathOrUrl;
  final bool isLocal;
  final bool isVoiceover;
  double volume; // 0.0 to 1.0

  StudioAudioTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.pathOrUrl,
    this.isLocal = false,
    this.isVoiceover = false,
    this.volume = 1.0,
  });

  StudioAudioTrack copyWith({
    String? id,
    String? title,
    String? artist,
    String? duration,
    String? pathOrUrl,
    bool? isLocal,
    bool? isVoiceover,
    double? volume,
  }) {
    return StudioAudioTrack(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      duration: duration ?? this.duration,
      pathOrUrl: pathOrUrl ?? this.pathOrUrl,
      isLocal: isLocal ?? this.isLocal,
      isVoiceover: isVoiceover ?? this.isVoiceover,
      volume: volume ?? this.volume,
    );
  }
}

class MediaStudioResult {
  final List<MediaAssetModel> assets;
  final List<EnhancedMediaFile> mediaFiles;
  final StudioAudioTrack? audioTrack;
  final File? voiceoverFile;

  const MediaStudioResult({
    required this.assets,
    required this.mediaFiles,
    this.audioTrack,
    this.voiceoverFile,
  });
}
