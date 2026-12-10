// ============================================================
// FILE: lib/media_utility/media_asset_model.dart
// Media Asset Model - UPDATED
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';

enum MediaType { image, video, audio }

class MediaAssetModel {
  final String id;
  final File file;
  File? editedFile;
  final MediaType type;

  List<DrawStroke> drawingPaths = [];

  double brightness = 0.0;
  double contrast = 0.0;
  double saturation = 0.0;

  double cropLeft = 0.0;
  double cropTop = 0.0;
  double cropRight = 1.0;
  double cropBottom = 1.0;

  Duration? videoTrimStart;
  Duration? videoTrimEnd;
  Duration? videoDuration;
  File? audioOverlay;
  double videoVolume = 1.0;
  double audioOverlayVolume = 0.5;

  ColorFilter? appliedFilter;
  String? filterName;

  MediaAssetModel({
    required this.id,
    required this.file,
    required this.type,
    this.editedFile,
    this.videoDuration,
    this.appliedFilter,
    this.filterName,
  });

  MediaAssetModel copyWith({
    File? file,
    File? editedFile,
    MediaType? type,
    List<DrawStroke>? drawingPaths,
    double? brightness,
    double? contrast,
    double? saturation,
    Duration? videoTrimStart,
    Duration? videoTrimEnd,
    ColorFilter? appliedFilter,
    String? filterName,
  }) {
    return MediaAssetModel(
        id: id,
        file: file ?? this.file,
        type: type ?? this.type,
        editedFile: editedFile ?? this.editedFile,
        videoDuration: videoDuration,
        appliedFilter: appliedFilter ?? this.appliedFilter,
        filterName: filterName ?? this.filterName,
      )
      ..drawingPaths = drawingPaths ?? List.from(this.drawingPaths)
      ..brightness = brightness ?? this.brightness
      ..contrast = contrast ?? this.contrast
      ..saturation = saturation ?? this.saturation
      ..videoTrimStart = videoTrimStart ?? this.videoTrimStart
      ..videoTrimEnd = videoTrimEnd ?? this.videoTrimEnd;
  }

  bool get hasEdits {
    final normalizedFilter = filterName?.trim().toLowerCase();
    final hasRealFilterName =
        normalizedFilter != null &&
        normalizedFilter.isNotEmpty &&
        normalizedFilter != 'original' &&
        normalizedFilter != 'normal' &&
        normalizedFilter != 'none';
    return drawingPaths.isNotEmpty ||
        hasRealFilterName ||
        appliedFilter != null ||
        brightness != 0 ||
        contrast != 0 ||
        saturation != 0 ||
        editedFile != null;
  }
}

class DrawStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  DrawStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });
}

enum MediaFileType { image, video, audio, document }

class EnhancedMediaFile {
  final String id;
  final String url;
  final MediaFileType type;
  final String? fileName;
  final int? size;
  final DateTime? uploadedAt;
  final double? aspectRatio;
  final Duration? duration;
  final bool isLocal;
  final String? thumbnailUrl;

  EnhancedMediaFile({
    required this.id,
    required this.url,
    required this.type,
    this.fileName,
    this.size,
    this.uploadedAt,
    this.aspectRatio,
    this.duration,
    this.isLocal = false,
    this.thumbnailUrl,
  });

  factory EnhancedMediaFile.fromUrl({
    required String id,
    required String url,
    String? fileName,
    int? size,
    DateTime? uploadedAt,
    String? thumbnailUrl,
    MediaFileType? type,
  }) {
    final effectiveType = type ?? detectMediaType(url);
    final isThumbVideo =
        thumbnailUrl != null &&
        detectMediaType(thumbnailUrl) == MediaFileType.video;
    return EnhancedMediaFile(
      id: id,
      url: url,
      type: effectiveType,
      fileName: fileName ?? _extractFileName(url),
      size: size,
      uploadedAt: uploadedAt ?? DateTime.now(),
      isLocal: false,
      thumbnailUrl: isThumbVideo ? null : thumbnailUrl,
    );
  }

  factory EnhancedMediaFile.fromFile({
    required File file,
    String? id,
    MediaFileType? type,
  }) {
    final path = file.path;
    return EnhancedMediaFile(
      id: id ?? path,
      url: path,
      type: type ?? detectMediaType(path),
      fileName: path.split(RegExp(r'[/\\]')).last,
      size: file.existsSync() ? file.lengthSync() : 0,
      uploadedAt: DateTime.now(),
      isLocal: true,
    );
  }

  static MediaFileType detectMediaType(String url) {
    try {
      String cleanPath;
      if (url.startsWith('http://') ||
          url.startsWith('https://') ||
          url.startsWith('file://')) {
        cleanPath = Uri.parse(url).path.toLowerCase();
      } else {
        cleanPath = url.split('?').first.split('#').first.toLowerCase();
      }

      if (cleanPath.endsWith('.jpg') ||
          cleanPath.endsWith('.jpeg') ||
          cleanPath.endsWith('.png') ||
          cleanPath.endsWith('.gif') ||
          cleanPath.endsWith('.webp') ||
          cleanPath.endsWith('.heic') ||
          cleanPath.endsWith('.heif') ||
          cleanPath.endsWith('.bmp')) {
        return MediaFileType.image;
      }

      if (cleanPath.endsWith('.mp4') ||
          cleanPath.endsWith('.mov') ||
          cleanPath.endsWith('.avi') ||
          cleanPath.endsWith('.mkv') ||
          cleanPath.endsWith('.webm') ||
          cleanPath.endsWith('.3gp') ||
          cleanPath.endsWith('.m4v') ||
          cleanPath.endsWith('.flv')) {
        return MediaFileType.video;
      }

      if (cleanPath.endsWith('.mp3') ||
          cleanPath.endsWith('.wav') ||
          cleanPath.endsWith('.aac') ||
          cleanPath.endsWith('.flac') ||
          cleanPath.endsWith('.ogg') ||
          cleanPath.endsWith('.m4a') ||
          cleanPath.endsWith('.opus')) {
        return MediaFileType.audio;
      }

      if (cleanPath.endsWith('.pdf') ||
          cleanPath.endsWith('.doc') ||
          cleanPath.endsWith('.docx') ||
          cleanPath.endsWith('.txt') ||
          cleanPath.contains('/notes-media/') ||
          cleanPath.contains('\\notes-media\\')) {
        return MediaFileType.document;
      }

      return MediaFileType.image;
    } catch (e) {
      return MediaFileType.image;
    }
  }

  static String _extractFileName(String url) {
    try {
      final segments = Uri.parse(
        url,
      ).pathSegments.where((s) => s.isNotEmpty).toList();
      return segments.isNotEmpty ? segments.last : 'media_file';
    } catch (e) {
      return 'media_file';
    }
  }

  bool get supportsFullScreen =>
      type == MediaFileType.image ||
      type == MediaFileType.video ||
      type == MediaFileType.audio ||
      type == MediaFileType.document;
}

List<EnhancedMediaFile> convertUrlsToEnhancedMedia(List<String> urls) {
  return urls.asMap().entries.map((entry) {
    return EnhancedMediaFile.fromUrl(
      id: '${entry.value}_${entry.key}',
      url: entry.value,
    );
  }).toList();
}
