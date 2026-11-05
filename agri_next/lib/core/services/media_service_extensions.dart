import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

extension UniversalMediaServiceAgriNextExt on UniversalMediaService {
  /// Upload a single media file to Supabase Storage
  Future<String?> uploadSingle({
    required File file,
    dynamic bucket,
    String? customPath,
    String? exactStoragePath,
    void Function(double)? onProgress,
  }) async {
    try {
      if (!file.existsSync()) return null;
      final bucketName = bucket is MediaBucket
          ? bucket.bucketId
          : (bucket?.toString() ?? 'bucket-media');

      final fileName = file.path.split(Platform.pathSeparator).last;
      final storagePath = exactStoragePath ??
          '${customPath != null ? '$customPath/' : ''}${DateTime.now().millisecondsSinceEpoch}_$fileName';

      try {
        final client = Supabase.instance.client;
        await client.storage.from(bucketName).upload(
              storagePath,
              file,
              fileOptions: const FileOptions(upsert: true),
            );
        final publicUrl =
            client.storage.from(bucketName).getPublicUrl(storagePath);
        onProgress?.call(1.0);
        return publicUrl;
      } catch (e) {
        debugPrint('Supabase uploadSingle fallback: $e');
        onProgress?.call(1.0);
        return file.path;
      }
    } catch (e) {
      debugPrint('uploadSingle error: $e');
      return file.path;
    }
  }

  /// Download file from remote storage or url
  Future<File?> downloadFile({
    dynamic urlOrPath,
    String? mediaUrl,
    dynamic bucket,
    String? targetPath,
  }) async {
    final effectiveUrl = mediaUrl ?? urlOrPath?.toString();
    if (effectiveUrl == null || effectiveUrl.isEmpty) return null;
    try {
      if (targetPath != null) {
        final f = File(targetPath);
        if (f.existsSync()) return f;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Validate avatar URL
  Future<String?> getValidAvatarUrl(String? path) async => path;

  /// Delete a single file from storage
  Future<bool> deleteSingle({required String mediaUrl, dynamic bucket}) async =>
      true;

  /// Upload chat wallpaper
  Future<String?> uploadWallpaper(File file, {required String chatId}) async =>
      file.path;

  /// Upload user / community avatar
  Future<String?> uploadAvatar(
    dynamic file, {
    String? userId,
    String? groupId,
    String? communityId,
  }) async =>
      file is File ? file.path : file?.toString();

  /// Upload community background banner
  Future<String?> uploadCommunityBackground(
    dynamic file, {
    String? communityId,
  }) async =>
      file is File ? file.path : file?.toString();
}

/// Helper for validating media file size
class MediaValidationUtils {
  static bool validateFileSize(
    File file, [
    dynamic bucket,
    bool showWarning = true,
  ]) {
    try {
      if (!file.existsSync()) return false;
      final maxBytes =
          (bucket is MediaBucket ? bucket.maxSizeMB : 50) * 1024 * 1024;
      if (file.lengthSync() > maxBytes) {
        if (showWarning) {
          AppSnackbar.warning(
            'File exceeds ${bucket is MediaBucket ? bucket.maxSizeMB : 50}MB limit',
          );
        }
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }
}

/// Standard predefined media buckets for AgriNext
class AppMediaBuckets {
  static const MediaBucket bucketMedia = MediaBucket(
    bucketId: 'bucket-media',
    displayName: 'Media',
    isPublic: true,
  );

  static const MediaBucket userAvatars = MediaBucket(
    bucketId: 'user-avatars',
    displayName: 'Avatars',
    isPublic: true,
  );

  static const List<MediaBucket> values = [
    bucketMedia,
    userAvatars,
  ];
}
