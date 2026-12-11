// ============================================================
// FILE: lib/media_utility/media_picker.dart
// Enhanced Media Picker - Fixed Rotation & Improved UI
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_compress/video_compress.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:file_picker/file_picker.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/logger.dart';
import 'bottom_sheets/enhanced_media_picker_bottom_sheet.dart';
import 'camera_capture_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'image_rotation_fixer.dart';
import 'enhanced_audio_recorder.dart';
import 'video_trimmer_view.dart';
import '../core/utils/security_service.dart';
import 'media_asset_model.dart';
import 'media_editor_suite_screen.dart';
import 'universal_media_service.dart';

// ============================================================
// ENHANCED MEDIA COMPRESSOR - WITH ROTATION FIX
// ============================================================

class EnhancedMediaCompressor {
  /// Compress image natively with automatic EXIF rotation fix (~40-100 ms)
  static Future<File?> compressImage(
    File file, {
    int quality = 75,
    int minWidth = 1280,
    int minHeight = 1280,
    bool fixRotation = true,
  }) async {
    try {
      if (!await file.exists()) return file;
      final size = await file.length();
      final isJpg = [
        '.jpg',
        '.jpeg',
      ].contains(path.extension(file.path).toLowerCase());
      if (isJpg && size <= 900 * 1024) {
        final needsFix =
            fixRotation && await ImageRotationFixer.needsRotationFix(file);
        if (!needsFix) return file;
      }

      final tempDir = await getTemporaryDirectory();
      final filename = path.basenameWithoutExtension(file.path);
      final targetPath = path.join(
        tempDir.path,
        '${filename}_compressed_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );

      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: quality,
        minWidth: minWidth,
        minHeight: minHeight,
        format: CompressFormat.jpeg,
        keepExif: false,
        autoCorrectionAngle: fixRotation,
      );

      if (result != null &&
          await File(result.path).exists() &&
          await File(result.path).length() > 0) {
        final compressedSize = await result.length();
        final reduction = size > 0
            ? ((size - compressedSize) / size * 100).toStringAsFixed(1)
            : '0.0';
        logD('Image compressed natively: $reduction% smaller');

        return File(result.path);
      }

      return file;
    } catch (e, stackTrace) {
      logE('Error compressing image: $e', error: e, stackTrace: stackTrace);
      return file;
    }
  }

  /// Process gallery image - always fix rotation natively (very fast)
  static Future<File> processGalleryImage(File file) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final filename = path.basenameWithoutExtension(file.path);
      final targetPath = path.join(
        tempDir.path,
        '${filename}_fixed_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );

      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: 95,
        format: CompressFormat.jpeg,
        keepExif: false,
        autoCorrectionAngle: true,
      );
      return (result != null &&
              File(result.path).existsSync() &&
              File(result.path).lengthSync() > 0)
          ? File(result.path)
          : file;
    } catch (e) {
      logE('Error natively fixing rotation: $e');
      return file;
    }
  }

  static Future<File?> compressVideo(
    File file, {
    VideoQuality quality = VideoQuality.MediumQuality,
  }) async {
    try {
      if (!await file.exists()) return file;
      final size = await file.length();

      // Skip video compression for files <= 45 MB for instant capture/pick handoff
      if (size <= 45 * 1024 * 1024) {
        logD(
          '⚡ [Fast Video] Video under 45MB (${(size / (1024 * 1024)).toStringAsFixed(1)}MB), skipping compression',
        );
        return file;
      }

      // Prevent concurrent VideoCompress native calls which crash Android native memory
      if (VideoCompress.isCompressing) {
        logW('⚠️ VideoCompress busy, skipping duplicate compression');
        return file;
      }

      // Inspect duration quickly (< 15ms) before attempting heavy transcode
      double durationSec = 0;
      try {
        final info = await VideoCompress.getMediaInfo(file.path);
        durationSec = ((info.duration ?? 0) / 1000).toDouble();
      } catch (e) {
        logW('Could not read video metadata in compressVideo: $e');
      }

      // For videos >= 2 minutes (120s), re-encoding takes too long. Safely return original if <= 120MB.
      if (durationSec >= 120 && size <= 120 * 1024 * 1024) {
        logI(
          '⚡ [Fast Video] Video duration ${durationSec.toStringAsFixed(0)}s and size ${(size / (1024 * 1024)).toStringAsFixed(1)}MB <= 120MB. Skipping heavy re-encode.',
        );
        return file;
      }

      // Use LowQuality whenever compressing >45MB so hardware encoder finishes 3-4x faster
      final VideoQuality effectiveQuality =
          quality == VideoQuality.MediumQuality
          ? VideoQuality.LowQuality
          : quality;

      // Hard 18s ceiling so video compression can never stall for 1+ minute
      const timeoutDuration = Duration(seconds: 18);

      logD(
        '⚡ Starting fast video compression: ${file.path} (timeout: ${timeoutDuration.inSeconds}s, quality: $effectiveQuality)',
      );
      final info =
          await VideoCompress.compressVideo(
            file.path,
            quality: effectiveQuality,
            deleteOrigin: false,
            includeAudio: true,
          ).timeout(
            timeoutDuration,
            onTimeout: () {
              logW(
                '⚠️ Video compression reached ${timeoutDuration.inSeconds}s limit, safely returning original file',
              );
              try {
                VideoCompress.cancelCompression();
              } catch (_) {}
              return null;
            },
          );

      if (info != null && info.file != null && info.file!.existsSync()) {
        final originalSize = size;
        final compressedSize = await info.file!.length();
        final reduction = ((originalSize - compressedSize) / originalSize * 100)
            .toStringAsFixed(1);
        logD('⚡ Video compressed natively: $reduction% smaller');
        return info.file;
      }
      return file;
    } catch (e, stackTrace) {
      logE(
        'Error compressing video, safely returning original file: $e',
        error: e,
        stackTrace: stackTrace,
      );
      try {
        await VideoCompress.cancelCompression();
      } catch (_) {}
      return file;
    }
  }

  static Future<File?> compressMedia(
    File file, {
    bool fixRotation = true,
    VideoQuality videoQuality = VideoQuality.MediumQuality,
  }) async {
    final extension = path.extension(file.path).toLowerCase();

    if (['.jpg', '.jpeg', '.png', '.webp', '.heic'].contains(extension)) {
      return await compressImage(file, fixRotation: fixRotation);
    }

    if (['.mp4', '.mov', '.avi', '.mkv'].contains(extension)) {
      return await compressVideo(file, quality: videoQuality);
    }

    return file;
  }

  /// Check if a file actually needs compression based on its size and duration
  static Future<bool> shouldCompress(File file, String mediaType) async {
    try {
      if (!await file.exists()) return false;
      final size = await file.length();
      if (mediaType == 'image') {
        // Skip compression for images already smaller than 1.5 MB for lightning speed
        return size > 1500 * 1024;
      } else if (mediaType == 'video') {
        // Skip compression dialog entirely for videos <= 45 MB for instant capture/pick
        if (size <= 45 * 1024 * 1024) return false;

        // For longer videos <= 120 MB, skip re-encoding to prevent >1 min stalls
        try {
          final info = await VideoCompress.getMediaInfo(file.path);
          final durationSec = ((info.duration ?? 0) / 1000).toDouble();
          if (durationSec >= 120 && size <= 120 * 1024 * 1024) {
            logI(
              '⚡ [Fast Video] Video duration ${durationSec.toStringAsFixed(0)}s <= 120MB, skipping compression dialog.',
            );
            return false;
          }
        } catch (e) {
          logW('Could not read video metadata for shouldCompress: $e');
        }

        return true;
      }
    } catch (_) {}
    return false;
  }

  static String detectMediaType(String filePath) {
    if (filePath.isEmpty) return 'image';

    final extension = path
        .extension(filePath)
        .toLowerCase()
        .replaceAll('.', '');

    const videoExtensions = ['mp4', 'mov', 'avi', 'mkv', 'flv', 'webm', 'm4v'];
    const imageExtensions = [
      'jpg',
      'jpeg',
      'png',
      'gif',
      'webp',
      'bmp',
      'heic',
    ];
    const audioExtensions = ['mp3', 'wav', 'aac', 'flac', 'ogg', 'm4a'];
    const documentExtensions = [
      'pdf',
      'doc',
      'docx',
      'xls',
      'xlsx',
      'ppt',
      'pptx',
      'txt',
    ];

    if (videoExtensions.contains(extension)) return 'video';
    if (imageExtensions.contains(extension)) return 'image';
    if (audioExtensions.contains(extension)) return 'audio';
    if (documentExtensions.contains(extension)) return 'document';

    return 'image';
  }

  static String getContentType(String filePath) {
    final extension = path
        .extension(filePath)
        .toLowerCase()
        .replaceAll('.', '');

    const typeMap = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'heic': 'image/heic',
      'bmp': 'image/bmp',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'avi': 'video/x-msvideo',
      'mkv': 'video/x-matroska',
      'flv': 'video/x-flv',
      'webm': 'video/webm',
      'm4v': 'video/x-m4v',
      'mp3': 'audio/mpeg',
      'wav': 'audio/wav',
      'ogg': 'audio/ogg',
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'pdf': 'application/pdf',
      'doc': 'application/msword',
      'docx':
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx':
          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'txt': 'text/plain',
    };

    return typeMap[extension] ?? 'application/octet-stream';
  }

  static void cancelCompression() {
    VideoCompress.cancelCompression();
  }

  static Subscription subscribeToProgress(Function(double) onProgress) {
    return VideoCompress.compressProgress$.subscribe(onProgress);
  }
}

// ============================================================
// MEDIA PICKER CONFIG
// ============================================================

class MediaPickerConfig {
  final MediaBucket? bucket;
  final bool allowCamera;
  final bool allowGallery;
  final bool allowImage;
  final bool allowVideo;
  final bool allowAudio;
  final bool allowDocument;
  final bool autoCompress;
  final bool fixRotation;
  final int imageQuality;
  final VideoQuality videoQuality;
  final Duration? maxVideoDuration;
  final int? maxFileSizeMB;

  const MediaPickerConfig({
    this.bucket,
    this.allowCamera = true,
    this.allowGallery = true,
    this.allowImage = true,
    this.allowVideo = true,
    this.allowAudio = true,
    this.allowDocument = true,
    this.autoCompress = true,
    this.fixRotation = true,
    this.imageQuality = 75,
    this.videoQuality = VideoQuality.MediumQuality,
    this.maxVideoDuration,
    this.maxFileSizeMB,
  });

  int get effectiveMaxFileSizeMB => maxFileSizeMB ?? bucket?.maxSizeMB ?? 50;
  int get effectiveMaxFileSizeBytes => effectiveMaxFileSizeMB * 1024 * 1024;
  String get bucketDisplayName =>
      bucket != null ? bucket!.displayName : 'Media';

  MediaPickerConfig copyWith({
    MediaBucket? bucket,
    bool? allowCamera,
    bool? allowGallery,
    bool? allowImage,
    bool? allowVideo,
    bool? allowAudio,
    bool? allowDocument,
    bool? autoCompress,
    bool? fixRotation,
    int? imageQuality,
    VideoQuality? videoQuality,
    Duration? maxVideoDuration,
    int? maxFileSizeMB,
  }) {
    return MediaPickerConfig(
      bucket: bucket ?? this.bucket,
      allowCamera: allowCamera ?? this.allowCamera,
      allowGallery: allowGallery ?? this.allowGallery,
      allowImage: allowImage ?? this.allowImage,
      allowVideo: allowVideo ?? this.allowVideo,
      allowAudio: allowAudio ?? this.allowAudio,
      allowDocument: allowDocument ?? this.allowDocument,
      autoCompress: autoCompress ?? this.autoCompress,
      fixRotation: fixRotation ?? this.fixRotation,
      imageQuality: imageQuality ?? this.imageQuality,
      videoQuality: videoQuality ?? this.videoQuality,
      maxVideoDuration: maxVideoDuration ?? this.maxVideoDuration,
      maxFileSizeMB: maxFileSizeMB ?? this.maxFileSizeMB,
    );
  }
}

// ============================================================
// ENHANCED MEDIA PICKER
// ============================================================

class EnhancedMediaPicker {
  static const _videoExtensions = <String>{
    '.mp4',
    '.mov',
    '.avi',
    '.mkv',
    '.webm',
    '.3gp',
    '.m4v',
  };

  static bool _isVideoPath(String filePath) {
    return _videoExtensions.contains(path.extension(filePath).toLowerCase());
  }

  /// Picks image/video files via Android's permissionless System Photo Picker
  /// (no READ_MEDIA_IMAGES / READ_MEDIA_VIDEO storage permissions needed).
  static Future<List<XFile>> pickSystemGalleryFiles({
    bool allowMultiple = false,
    int? maxSelection,
    bool allowImage = true,
    bool allowVideo = false,
    int imageQuality = 85,
    bool fixRotation = true,
    int? maxFileSizeMB,
  }) async {
    final picker = ImagePicker();
    final wantImage = allowImage || !allowVideo;
    final wantVideo = allowVideo;
    final int? pickerLimit = (maxSelection != null && maxSelection >= 2)
        ? maxSelection
        : null;

    SecurityService().ignoreNextLifecycle();

    List<XFile> picked = [];
    if (allowMultiple) {
      if (wantImage && wantVideo) {
        picked = await picker.pickMultipleMedia(
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: imageQuality,
          limit: pickerLimit,
        );
      } else if (wantVideo) {
        picked = await picker.pickMultipleMedia(limit: pickerLimit);
        picked = picked.where((f) => _isVideoPath(f.path)).toList();
      } else {
        picked = await picker.pickMultiImage(
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: imageQuality,
          limit: pickerLimit,
        );
      }
      if (maxSelection != null && picked.length > maxSelection) {
        picked = picked.take(maxSelection).toList();
      }
    } else {
      XFile? single;
      if (wantImage && wantVideo) {
        single = await picker.pickMedia(
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: imageQuality,
        );
      } else if (wantVideo) {
        single = await picker.pickVideo(source: ImageSource.gallery);
      } else {
        single = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: imageQuality,
        );
      }
      if (single != null) picked = [single];
    }

    if (picked.isEmpty) return [];

    final int? maxBytes = maxFileSizeMB != null
        ? maxFileSizeMB * 1024 * 1024
        : null;
    final results = <XFile>[];
    final rejectedNames = <String>[];

    for (final xFile in picked) {
      File fileObj = File(xFile.path);
      if (maxBytes != null &&
          fileObj.existsSync() &&
          fileObj.lengthSync() > maxBytes) {
        final sizeMB = (fileObj.lengthSync() / (1024 * 1024)).toStringAsFixed(
          1,
        );
        rejectedNames.add('${path.basename(xFile.path)} ($sizeMB MB)');
        continue;
      }

      if (fixRotation && !_isVideoPath(fileObj.path)) {
        fileObj = await ImageRotationFixer.fixRotation(
          fileObj,
          maxDimension: 1920,
        );
      }
      results.add(XFile(fileObj.path));
    }

    if (rejectedNames.isNotEmpty) {
      AppSnackbar.warning(
        'File(s) Exceeded Limit',
        description:
            '${rejectedNames.length} file(s) exceeded the $maxFileSizeMB MB limit and were skipped.',
      );
    }

    return results;
  }

  static Future<XFile?> pickMedia(
    BuildContext context, {
    MediaPickerConfig? config,
  }) async {
    final cfg = config ?? const MediaPickerConfig();

    if (!context.mounted) return null;

    final result = await EnhancedMediaPickerBottomSheet.show(
      context: context,
      config: cfg,
    );

    XFile? pickedFile;

    if (result is Map<String, dynamic>) {
      final source = result['source'] as ImageSource;
      final mediaType = result['mediaType'] as String;
      if (!context.mounted) return null;
      pickedFile = await _pickSingleMedia(context, source, mediaType, cfg);
    } else if (result is XFile) {
      pickedFile = result;
    }

    if (pickedFile == null || !context.mounted) return null;

    // Validate file size limit immediately
    final file = File(pickedFile.path);
    if (file.existsSync() &&
        file.lengthSync() > cfg.effectiveMaxFileSizeBytes) {
      final sizeMB = (file.lengthSync() / (1024 * 1024)).toStringAsFixed(1);
      final fileName = path.basename(pickedFile.path);
      logW(
        'Picked file "$fileName" ($sizeMB MB) exceeds limit of ${cfg.effectiveMaxFileSizeMB} MB for ${cfg.bucketDisplayName}',
      );
      AppSnackbar.warning(
        'File Exceeds Size Limit (${cfg.bucketDisplayName})',
        description:
            'Selected "$fileName" is $sizeMB MB. The maximum limit is ${cfg.effectiveMaxFileSizeMB} MB. Please choose a smaller file.',
      );
      return null;
    }

    final edited = await _routeThroughEditor(context, [pickedFile]);
    return edited.isNotEmpty ? edited.first : null;
  }

  static Future<List<XFile>> pickMultipleMedia(
    BuildContext context, {
    MediaPickerConfig? config,
    int maxFiles = 10,
  }) async {
    final cfg = config ?? const MediaPickerConfig();

    if (!context.mounted) return [];

    try {
      final result = await EnhancedMediaPickerBottomSheet.show(
        context: context,
        config: cfg,
        allowMultiple: true,
        maxFiles: maxFiles,
      );

      List<XFile> files = [];

      if (result is Map<String, dynamic>) {
        if (!context.mounted) return [];
        final source = result['source'] as ImageSource;
        final mediaType = result['mediaType'] as String;
        final allowMultiple = result['allowMultiple'] == true;

        if (source == ImageSource.gallery &&
            allowMultiple &&
            mediaType != 'document' &&
            !mediaType.startsWith('audio')) {
          files = await pickSystemGalleryFiles(
            allowMultiple: true,
            maxSelection: maxFiles,
            allowImage: cfg.allowImage || !cfg.allowVideo,
            allowVideo: cfg.allowVideo,
            imageQuality: cfg.imageQuality,
            fixRotation: cfg.fixRotation,
            maxFileSizeMB: cfg.effectiveMaxFileSizeMB,
          );
        } else if (mediaType == 'document' && allowMultiple) {
          SecurityService().ignoreNextLifecycle();
          final pickerResult = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: [
              'pdf',
              'doc',
              'docx',
              'xls',
              'xlsx',
              'ppt',
              'pptx',
            ],
          );
          if (pickerResult.isNotEmpty) {
            files = pickerResult
                .where((f) => f.path != null)
                .take(maxFiles)
                .map((f) => XFile(f.path!))
                .toList();
          }
        } else {
          final file = await _pickSingleMedia(context, source, mediaType, cfg);
          if (file != null) files = [file];
        }
      } else if (result is List<XFile>) {
        files = result;
      } else if (result is XFile) {
        files = [result];
      }

      // Check all picked files against max file size limit
      if (files.isNotEmpty) {
        final validFiles = <XFile>[];
        final rejectedNames = <String>[];

        for (final f in files) {
          final fileObj = File(f.path);
          if (fileObj.existsSync() &&
              fileObj.lengthSync() > cfg.effectiveMaxFileSizeBytes) {
            final sizeMB = (fileObj.lengthSync() / (1024 * 1024))
                .toStringAsFixed(1);
            rejectedNames.add('${path.basename(f.path)} ($sizeMB MB)');
          } else {
            validFiles.add(f);
          }
        }

        if (rejectedNames.isNotEmpty) {
          AppSnackbar.warning(
            'File(s) Exceeded Limit (${cfg.bucketDisplayName})',
            description:
                '${rejectedNames.length} file(s) exceeded the ${cfg.effectiveMaxFileSizeMB} MB limit and were skipped.',
          );
        }

        files = validFiles;
      }

      if (files.isNotEmpty && context.mounted) {
        files = await _routeThroughEditor(context, files);
      }

      if (files.isNotEmpty && cfg.autoCompress && context.mounted) {
        return await _processMultipleFiles(context, files, cfg);
      }

      return files;
    } catch (e) {
      logE('Error picking multiple media: $e');
      if (context.mounted) {
        snackbarService.showError('Failed to pick media');
      }
      return [];
    }
  }

  static Future<XFile?> _pickSingleMedia(
    BuildContext context,
    ImageSource source,
    String mediaType,
    MediaPickerConfig config,
  ) async {
    // Camera
    if (source == ImageSource.camera &&
        (mediaType == 'image' ||
            mediaType == 'video' ||
            mediaType == 'media')) {
      final result = await Navigator.push<dynamic>(
        context,
        MaterialPageRoute(
          builder: (context) =>
              CameraCaptureScreen(allowVideo: config.allowVideo),
        ),
      );

      if (result is List<XFile> && result.isNotEmpty) {
        return result.first;
      } else if (result is CameraCaptureResult && result.files.isNotEmpty) {
        return result.files.first;
      }
      return null;
    }

    // Other types
    final picker = ImagePicker();

    try {
      XFile? file;

      switch (mediaType) {
        case 'audio_file':
          SecurityService().ignoreNextLifecycle();
          final result = await FilePicker.pickFile(type: FileType.audio);
          if (result != null && result.path != null) {
            file = XFile(result.path!);
          }
          break;

        case 'audio_record':
          if (!context.mounted) return null;
          file = await _showAudioRecorder(context);
          break;

        case 'document':
          SecurityService().ignoreNextLifecycle();
          final result = await FilePicker.pickFile(
            type: FileType.custom,
            allowedExtensions: [
              'pdf',
              'doc',
              'docx',
              'xls',
              'xlsx',
              'ppt',
              'pptx',
            ],
          );
          if (result != null && result.path != null) {
            file = XFile(result.path!);
          }
          break;

        case 'image':
        case 'media':
          if (source == ImageSource.gallery) {
            final picked = await pickSystemGalleryFiles(
              allowMultiple: false,
              allowImage: mediaType == 'image' || config.allowImage,
              allowVideo: mediaType == 'media' && config.allowVideo,
              imageQuality: config.imageQuality,
              fixRotation: config.fixRotation,
              maxFileSizeMB: config.effectiveMaxFileSizeMB,
            );
            if (picked.isNotEmpty) {
              file = picked.first;
            }
          } else {
            SecurityService().ignoreNextLifecycle();
            file = await picker.pickImage(
              source: source,
              maxWidth: 1920,
              maxHeight: 1920,
              imageQuality: config.imageQuality,
            );
            // Fast header EXIF check + native rotation fix only when needed
            if (file != null && config.fixRotation) {
              final fixed = await ImageRotationFixer.fixRotation(
                File(file.path),
                maxDimension: 1920,
              );
              file = XFile(fixed.path);
            }
          }
          break;

        case 'video':
          if (source == ImageSource.gallery) {
            final picked = await pickSystemGalleryFiles(
              allowMultiple: false,
              allowImage: false,
              allowVideo: true,
              fixRotation: false,
              maxFileSizeMB: config.effectiveMaxFileSizeMB,
            );
            if (picked.isNotEmpty) {
              file = picked.first;
            }
          } else {
            SecurityService().ignoreNextLifecycle();
            file = await picker.pickVideo(
              source: source,
              maxDuration: config.maxVideoDuration,
            );
          }
          break;
      }

      if (file == null) return null;

      // Trimming for video files
      final lowerPath = file.path.toLowerCase();
      if (lowerPath.endsWith('.mp4') ||
          lowerPath.endsWith('.mov') ||
          lowerPath.endsWith('.avi') ||
          lowerPath.endsWith('.mkv')) {
        if (context.mounted) {
          final trimmedPath = await Navigator.push<String>(
            context,
            MaterialPageRoute(
              builder: (context) => VideoTrimmerView(
                file: File(file!.path),
                maxDurationInSeconds: 60.0,
              ),
            ),
          );
          if (trimmedPath != null) {
            file = XFile(trimmedPath);
          } else {
            // User cancelled trimming
            return null;
          }
        }
      }

      // Size validation
      if (config.maxFileSizeMB != null) {
        final fileSize = await File(file.path).length();
        final sizeMB = fileSize / (1024 * 1024);
        if (sizeMB > config.maxFileSizeMB!) {
          if (context.mounted) {
            snackbarService.showError(
              'File too large',
              description: 'Max size: ${config.maxFileSizeMB}MB',
            );
          }
          return null;
        }
      }

      // Compression
      if (config.autoCompress &&
          (mediaType == 'image' || mediaType == 'video')) {
        if (context.mounted) {
          final fileToCompress = File(file.path);
          final needsComp = await EnhancedMediaCompressor.shouldCompress(
            fileToCompress,
            mediaType,
          );
          if (!context.mounted) return file;
          if (needsComp) {
            return await _compressWithAnimation(
              context,
              file,
              mediaType,
              config,
            );
          }
        }
      }

      return file;
    } catch (e) {
      logE('Error picking media: $e');
      if (context.mounted) {
        snackbarService.showError('Failed to pick media');
      }
      return null;
    }
  }

  static Future<XFile?> _showAudioRecorder(BuildContext context) async {
    if (!context.mounted) return null;

    return await EnhancedAudioRecorder.show(context);
  }

  static Future<XFile?> _compressWithAnimation(
    BuildContext context,
    XFile file,
    String mediaType,
    MediaPickerConfig config,
  ) async {
    if (!context.mounted) return file;

    final compressedFile = await showDialog<File?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CompressionDialog(
        file: File(file.path),
        mediaType: mediaType,
        config: config,
      ),
    );

    if (compressedFile != null) {
      return XFile(compressedFile.path);
    }

    return file;
  }

  static Future<List<XFile>> _processMultipleFiles(
    BuildContext context,
    List<XFile> files,
    MediaPickerConfig config,
  ) async {
    // Fast parallel pre-check: if all files already fit thresholds, bypass the dialog
    final checkResults = await Future.wait<bool>(
      files.map((f) async {
        final mediaType = EnhancedMediaCompressor.detectMediaType(f.path);
        return EnhancedMediaCompressor.shouldCompress(File(f.path), mediaType);
      }),
    );
    final anyNeedsCompression = checkResults.any((needed) => needed);

    if (!anyNeedsCompression) {
      logD(
        '⚡ [Instant Pick] All ${files.length} selected files within size limits. Bypassing compression dialog.',
      );
      return files;
    }

    final processedFiles = <XFile>[];

    // Show batch processing dialog
    if (context.mounted) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _BatchProcessingDialog(
          files: files,
          config: config,
          onProcessed: (processed) {
            processedFiles.addAll(processed);
          },
        ),
      );
    }

    return processedFiles.isNotEmpty ? processedFiles : files;
  }

  static Future<List<XFile>> _routeThroughEditor(
    BuildContext context,
    List<XFile> files,
  ) async {
    if (files.isEmpty) return files;

    // Separate editable and non-editable files
    final editableFiles = <XFile>[];
    final nonEditableFiles = <XFile>[];

    for (final x in files) {
      final ext = path.extension(x.path).toLowerCase();
      if ([
        '.mp4',
        '.mov',
        '.avi',
        '.mkv',
        '.jpg',
        '.jpeg',
        '.png',
        '.webp',
        '.heic',
      ].contains(ext)) {
        editableFiles.add(x);
      } else {
        nonEditableFiles.add(x);
      }
    }

    if (editableFiles.isEmpty) {
      return files;
    }

    final assets = editableFiles.map((x) {
      final ext = path.extension(x.path).toLowerCase();
      final type = ['.mp4', '.mov', '.avi', '.mkv'].contains(ext)
          ? MediaType.video
          : MediaType.image;
      return MediaAssetModel(
        id: DateTime.now().millisecondsSinceEpoch.toString() + x.name,
        file: File(x.path),
        type: type,
      );
    }).toList();

    final editedAssets = await Navigator.push<List<MediaAssetModel>>(
      context,
      MaterialPageRoute(
        builder: (context) => MediaEditorScreen(mediaAssets: assets),
      ),
    );

    if (editedAssets != null && editedAssets.isNotEmpty) {
      final processedFiles = editedAssets
          .map((e) => XFile(e.editedFile?.path ?? e.file.path))
          .toList();
      return [...processedFiles, ...nonEditableFiles];
    }

    // If canceled, return empty list
    return [];
  }
}

// ============================================================
// AUDIO RECORDER DIALOG - IMPROVED UI
// ============================================================

// ============================================================
// COMPRESSION DIALOG - IMPROVED
// ============================================================

class _CompressionDialog extends StatefulWidget {
  final File file;
  final String mediaType;
  final MediaPickerConfig config;

  const _CompressionDialog({
    required this.file,
    required this.mediaType,
    required this.config,
  });

  @override
  State<_CompressionDialog> createState() => _CompressionDialogState();
}

class _CompressionDialogState extends State<_CompressionDialog>
    with TickerProviderStateMixin {
  late AnimationController _rotationController;
  late AnimationController _progressController;
  late Animation<double> _progressAnimation;

  double _progress = 0.0;
  Subscription? _subscription;
  bool _isCompressing = true;
  String _statusMessage = 'Optimizing...';

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _progressController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _progressAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _progressController, curve: Curves.easeInOut),
    );

    _startCompression();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_rotationController.isAnimating) _rotationController.stop();
    } else if (!_rotationController.isAnimating) {
      _rotationController.repeat();
    }
  }

  Future<void> _startCompression() async {
    if (widget.mediaType == 'video') {
      _subscription = EnhancedMediaCompressor.subscribeToProgress((progress) {
        if (mounted) {
          setState(() {
            _progress = progress / 100;
            _statusMessage = 'Compressing video... ${progress.toInt()}%';
          });
        }
      });
    }

    File? compressed;

    try {
      if (widget.mediaType == 'image') {
        setState(() => _statusMessage = 'Fixing orientation...');

        compressed = await EnhancedMediaCompressor.compressImage(
          widget.file,
          quality: widget.config.imageQuality,
          fixRotation: widget.config.fixRotation,
        );
      } else if (widget.mediaType == 'video') {
        compressed = await EnhancedMediaCompressor.compressVideo(
          widget.file,
          quality: widget.config.videoQuality,
        );
      }

      if (mounted) {
        setState(() {
          _isCompressing = false;
          _statusMessage = 'Complete!';
        });
        _progressController.forward();
        Navigator.pop(context, compressed ?? widget.file);
      }
    } catch (e) {
      logE('Compression error: $e');
      if (mounted) {
        setState(() {
          _isCompressing = false;
          _statusMessage = 'Failed';
        });
        await Future.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        Navigator.pop(context, widget.file);
      }
    }
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _progressController.dispose();
    _subscription?.unsubscribe();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: theme.dialogTheme.backgroundColor ?? theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _isCompressing
                  ? RotationTransition(
                      turns: _rotationController,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              theme.colorScheme.primary,
                              theme.colorScheme.secondary,
                            ],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.auto_fix_high_rounded,
                          size: 40,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : AnimatedBuilder(
                      animation: _progressAnimation,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: 0.8 + (_progressAnimation.value * 0.2),
                          child: Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.green.withValues(alpha: 0.4),
                                  blurRadius: 20,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              size: 48,
                              color: Colors.white,
                            ),
                          ),
                        );
                      },
                    ),
            ),

            const SizedBox(height: 24),

            // Title
            Text(
              _isCompressing ? 'Optimizing Media' : 'Complete!',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            // Status
            Text(
              _statusMessage,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),

            // Progress Bar
            if (widget.mediaType == 'video' &&
                _progress > 0 &&
                _isCompressing) ...[
              const SizedBox(height: 24),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: FuturisticLinearLoadingIndicator(
                  value: _progress,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    theme.colorScheme.primary,
                  ),
                  minHeight: 8,
                ),
              ),
            ],

            // Skip / Use Original Button for long video operations
            if (_isCompressing && widget.mediaType == 'video') ...[
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () {
                  try {
                    VideoCompress.cancelCompression();
                  } catch (_) {}
                  if (context.mounted) {
                    Navigator.pop(context, widget.file);
                  }
                },
                icon: const Icon(Icons.fast_forward_rounded, size: 18),
                label: const Text('Use Original (Skip)'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// BATCH PROCESSING DIALOG
// ============================================================

class _BatchProcessingDialog extends StatefulWidget {
  final List<XFile> files;
  final MediaPickerConfig config;
  final Function(List<XFile>) onProcessed;

  const _BatchProcessingDialog({
    required this.files,
    required this.config,
    required this.onProcessed,
  });

  @override
  State<_BatchProcessingDialog> createState() => _BatchProcessingDialogState();
}

class _BatchProcessingDialogState extends State<_BatchProcessingDialog> {
  int _currentIndex = 0;
  final List<XFile> _processedFiles = [];
  bool _isComplete = false;

  @override
  void initState() {
    super.initState();
    _processFiles();
  }

  Future<void> _processFiles() async {
    final results = List<XFile>.from(widget.files);
    if (!widget.config.autoCompress) {
      if (!mounted) return;
      setState(() => _isComplete = true);
      widget.onProcessed(results);
      if (mounted) Navigator.pop(context);
      return;
    }

    final imageIndices = <int>[];
    final videoIndices = <int>[];
    for (int i = 0; i < widget.files.length; i++) {
      final mediaType = EnhancedMediaCompressor.detectMediaType(
        widget.files[i].path,
      );
      if (mediaType == 'image') {
        imageIndices.add(i);
      } else if (mediaType == 'video') {
        videoIndices.add(i);
      }
    }

    int completedCount = 0;
    // Compress images in bounded concurrent batches of 3 for sub-second speedup
    const int maxConcurrency = 3;
    for (int start = 0; start < imageIndices.length; start += maxConcurrency) {
      if (!mounted) break;
      final end = (start + maxConcurrency).clamp(0, imageIndices.length);
      final chunk = imageIndices.sublist(start, end);
      await Future.wait(
        chunk.map((idx) async {
          final fileObj = File(widget.files[idx].path);
          if (await EnhancedMediaCompressor.shouldCompress(fileObj, 'image')) {
            final compressed = await EnhancedMediaCompressor.compressMedia(
              fileObj,
              fixRotation: widget.config.fixRotation,
              videoQuality: widget.config.videoQuality,
            );
            if (compressed != null) {
              results[idx] = XFile(compressed.path);
            }
          }
          completedCount++;
        }),
      );
      if (mounted) {
        setState(
          () => _currentIndex = (completedCount - 1).clamp(
            0,
            widget.files.length - 1,
          ),
        );
      }
    }

    // Videos execute sequentially to avoid hardware codec contention
    for (final idx in videoIndices) {
      if (!mounted) break;
      setState(
        () => _currentIndex = completedCount.clamp(0, widget.files.length - 1),
      );
      final fileObj = File(widget.files[idx].path);
      if (await EnhancedMediaCompressor.shouldCompress(fileObj, 'video')) {
        final compressed = await EnhancedMediaCompressor.compressMedia(
          fileObj,
          fixRotation: widget.config.fixRotation,
          videoQuality: widget.config.videoQuality,
        );
        if (compressed != null) {
          results[idx] = XFile(compressed.path);
        }
      }
      completedCount++;
    }

    _processedFiles
      ..clear()
      ..addAll(results);

    if (!mounted) return;
    setState(() => _isComplete = true);
    widget.onProcessed(_processedFiles);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = (_currentIndex + 1) / widget.files.length;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: theme.dialogTheme.backgroundColor ?? theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _isComplete
                  ? const Icon(
                      Icons.check_circle_rounded,
                      size: 64,
                      color: Colors.green,
                    )
                  : SizedBox(
                      width: 64,
                      height: 64,
                      child: FuturisticLoadingIndicator(
                        value: progress,
                        strokeWidth: 4,
                        color: theme.colorScheme.primary,
                      ),
                    ),
            ),
            const SizedBox(height: 24),
            Text(
              _isComplete ? 'Complete!' : 'Processing Files',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${_currentIndex + 1} of ${widget.files.length} files',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (!_isComplete) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () {
                  try {
                    VideoCompress.cancelCompression();
                  } catch (_) {}
                  for (int j = _currentIndex; j < widget.files.length; j++) {
                    if (!_processedFiles.contains(widget.files[j])) {
                      _processedFiles.add(widget.files[j]);
                    }
                  }
                  widget.onProcessed(_processedFiles);
                  if (context.mounted) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.fast_forward_rounded, size: 18),
                label: const Text('Use Originals (Skip)'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
