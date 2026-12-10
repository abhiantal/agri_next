// services/universal_media_service.dart
// ============================================================
// COMPLETELY FIXED - Offline-First Media Service
// Community Background and Chat Wallpaper Uploads Enabled
// Key fixes:
// 1. RLS-compliant paths: always starts with userId
// 2. Proper signed URL generation for private buckets
// 3. Reliable cache hits using storage_path as primary key
// 4. Background sync queue that actually works
// 5. Fast offline access via local file cache
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';

import '../widgets/logger.dart';
import '../widgets/app_snackbar.dart';
import '../services/powersync_service.dart';
import '../services/supabase_service.dart';
import '../media_utility/media_asset_model.dart';

// ============================================================
// BUCKET CONFIGURATION
// ============================================================

enum MediaBucket {
  // -------------------------------------------
  // avatars for: user, group, and community & wallpapers/backgrounds
  // -------------------------------------------
  // Path: {userId}/{chatId}/chat-wallpaper/{hash}.ext
  /// Path: {userId}/general/user-avatars/{hash}.ext
  /// Path: {userId}/{groupId}/group-avatars/{hash}.ext
  /// Path: {userId}/{communityId}/community-avatars/{hash}.ext
  /// Path: {userId}/{communityId}/community-background/{hash}.ext
  userAvatars(
    'user-avatars',
    15,
    true,
  ), // 15MB  - PUBLIC bucket (avatars, chat wallpapers, community backgrounds)

  /// Main: {userId}/{bucketId}/bucket-media/{hash}.ext
  /// Feedback: {userId}/{bucketId}/{feedbackNumber}/{hash}.ext
  bucketMedia('bucket-media', 50, false), // 50MB - private

  /// Main: {userId}/{taskId}/daily-task-media/{hash}.ext
  /// Feedback: {userId}/{taskId}/{feedbackNumber}/{hash}.ext
  dailyTaskMedia(
    'daily-task-media',
    50,
    false,
  ), // 50MB - private (consistent with weekly/long-goal)

  /// Main: {userId}/{taskId}/weekly-task-media/{hash}.ext
  /// Feedback: {userId}/{taskId}/{feedbackNumber}/{hash}.ext
  weeklyTaskMedia('weekly-task-media', 50, false), // 50MB - private

  /// Main: {userId}/{goalId}/long-goals-media/{hash}.ext
  /// Feedback: {userId}/{goalId}/{feedbackNumber}/{hash}.ext
  longGoalsMedia('long-goals-media', 50, false), // 50MB - private

  /// Posts: {userId}/{postId}/social/{hash}.ext
  /// Comments: {userId}/{postId}/comment/{hash}.ext
  socialMedia('social-media', 100, false), // 100MB - private (signed URLs)

  /// Path: {userId}/{chatId}/chat-media/{hash}.ext
  chatMedia(
    'chat-media',
    50,
    false,
  ), // 50MB - private (chat docs, videos, audios)

  /// Path: {userId}/{diaryId}/diary-media/{hash}.ext
  diaryMedia('diary-media', 50, false), // 50MB - private

  /// Path: {userId}/{noteId}/notes-media/{hash}.ext
  notesMedia('notes-media', 50, false); // 50MB - private

  const MediaBucket(this.bucketName, this.maxSizeMB, this.isPublic);
  final String bucketName;
  final int maxSizeMB;
  final bool
  isPublic; // true = public bucket, use getPublicUrl; false = private, use signed URL

  int get maxSizeBytes => maxSizeMB * 1024 * 1024;

  String get displayName {
    switch (this) {
      case MediaBucket.userAvatars:
        return 'Avatars & Wallpapers';
      case MediaBucket.bucketMedia:
        return 'Bucket Media';
      case MediaBucket.dailyTaskMedia:
        return 'Daily Task Media';
      case MediaBucket.weeklyTaskMedia:
        return 'Weekly Task Media';
      case MediaBucket.longGoalsMedia:
        return 'Long Goal Media';
      case MediaBucket.socialMedia:
        return 'Social Media';
      case MediaBucket.chatMedia:
        return 'Chat Attachments';
      case MediaBucket.diaryMedia:
        return 'Diary Media';
      case MediaBucket.notesMedia:
        return 'Notes Media';
    }
  }

  String get formattedSizeLimit => '${maxSizeMB}MB';
}

// ============================================================
// STORAGE STATS
// ============================================================

class StorageStats {
  final Map<String, int> bucketStats;
  final int totalFiles;
  final int totalSize;

  StorageStats({
    required this.bucketStats,
    this.totalFiles = 0,
    this.totalSize = 0,
  });
}

// ============================================================
// URL UPDATE EVENT
// ============================================================

class UrlUpdateEvent {
  final String storagePath;
  final String newUrl;
  String get newHttpsUrl => newUrl;
  UrlUpdateEvent(this.storagePath, this.newUrl);
}

// ============================================================
// UNIVERSAL MEDIA STORAGE SERVICE - OFFLINE FIRST (FIXED)
// ============================================================

class UniversalMediaService {
  static final UniversalMediaService _instance =
      UniversalMediaService._internal();
  factory UniversalMediaService() => _instance;
  UniversalMediaService._internal();

  SupabaseClient get _supabase => Supabase.instance.client;
  final PowerSyncService _powerSync = PowerSyncService();

  // Signed URL cache to avoid hammering Supabase — valid 1 hour, cached 50 min
  final Map<String, _CachedUrl> _signedUrlCache = {};

  // In-flight upload deduplication map to prevent simultaneous duplicate network uploads
  final Map<String, Future<String?>> _inFlightUploads = {};

  final _urlUpdateController = StreamController<UrlUpdateEvent>.broadcast();
  Stream<UrlUpdateEvent> get urlUpdates => _urlUpdateController.stream;

  bool _uploadQueueRunning = false;

  // ============================================================
  // INITIALIZATION
  // ============================================================

  Future<void> init() async {
    try {
      logI('🚀 Initializing UniversalMediaService...');

      logD('✓ media_cache_index table verified by PowerSync');

      // 3. Create cache directories
      logD('📁 Ensuring media cache directories...');
      final documentsDir = await getApplicationDocumentsDirectory();
      for (var bucket in MediaBucket.values) {
        final dir = Directory(
          p.join(documentsDir.path, 'media_cache', bucket.bucketName),
        );
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
      }

      // 4. Purge stale/empty cache entries left over from before the fix
      logD('🧹 Purging stale empty cache entries...');
      _purgeStaleCacheEntries();

      // 5. Start upload queue processor
      logD('🔄 Starting upload queue processor...');
      _processUploadQueue();

      logI('✅ UniversalMediaService initialized');
    } catch (e, stackTrace) {
      logE('❌ Failed to init media service', error: e, stackTrace: stackTrace);
    }
  }

  // ============================================================
  // UPLOAD - SINGLE FILE
  // ============================================================

  Future<String?> uploadSingle({
    required File file,
    required MediaBucket bucket,
    String? customPath, // subfolder under userId (e.g. chatId, taskId)
    String? exactStoragePath, // override full path (must start with userId)
    bool autoCompress = true,
    Function(double)? onProgress,
  }) async {
    final results = await uploadMultiple(
      files: [file],
      bucket: bucket,
      customPath: customPath,
      exactStoragePath: exactStoragePath,
      autoCompress: autoCompress,
      onProgress: onProgress,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Prime the in-memory cache with a local file path for instant zero-lag UI rendering
  /// even before the background network upload starts or completes.
  void primeLocalCache(String storagePath, String localFilePath) {
    if (storagePath.isEmpty || localFilePath.isEmpty) return;
    _signedUrlCache[storagePath] = _CachedUrl(
      localFilePath,
      DateTime.now().add(const Duration(hours: 24)),
    );
  }

  /// Canonical storage path generator ensuring 100% adherence to storage specifications:
  /// - userAvatars:
  ///     {userId}/general/user-avatars/{hash}.ext
  ///     {userId}/{chatId}/chat-wallpaper/{hash}.ext
  ///     {userId}/{groupId}/grup-avatars/{hash}.ext (or group-avatars)
  ///     {userId}/{communityId}/communty-avatars/{hash}.ext (or community-avatars)
  /// - bucketMedia:
  ///     Main: {userId}/{bucketId}/bucket-media/{hash}.ext
  ///     Feedback: {userId}/{bucketId}/{feedbackNumber}/{hash}.ext
  /// - dailyTaskMedia:
  ///     Main: {userId}/{taskId}/daily-task-media/{hash}.ext
  ///     Feedback: {userId}/{taskId}/{feedbackNumber}/{hash}.ext
  /// - weeklyTaskMedia:
  ///     Main: {userId}/{taskId}/weekly-task-media/{hash}.ext
  ///     Feedback: {userId}/{taskId}/{feedbackNumber}/{hash}.ext
  /// - longGoalsMedia:
  ///     Main: {userId}/{goalId}/long-goals-media/{hash}.ext
  ///     Feedback: {userId}/{goalId}/{feedbackNumber}/{hash}.ext
  /// - socialMedia:
  ///     Posts: {userId}/{postId}/social/{hash}.ext
  ///     Comments: {userId}/{postId}/comment/{hash}.ext
  /// - chatMedia:
  ///     {userId}/{chatId}/chat-media/{hash}.ext
  /// - diaryMedia:
  ///     {userId}/{diaryId}/diary-media/{hash}.ext
  String getCanonicalStoragePath({
    required String userId,
    required MediaBucket bucket,
    required String uniqueName,
    String? customPath,
    String? overrideBucketFolder,
  }) {
    String cleanCustom = '';
    if (customPath != null && customPath.isNotEmpty) {
      cleanCustom = customPath.startsWith(userId)
          ? customPath.substring(userId.length).replaceAll(RegExp(r'^/'), '')
          : customPath;
    }
    cleanCustom = cleanCustom.replaceAll(RegExp(r'^/+|/+$'), '');

    switch (bucket) {
      case MediaBucket.userAvatars:
        if (cleanCustom.isEmpty || cleanCustom == 'general') {
          return '$userId/general/user-avatars/$uniqueName';
        }
        if (cleanCustom.contains('/')) {
          final parts = cleanCustom.split('/');
          return '$userId/${parts[0]}/${parts[1]}/$uniqueName';
        }
        if (overrideBucketFolder != null) {
          return '$userId/$cleanCustom/$overrideBucketFolder/$uniqueName';
        }
        return '$userId/$cleanCustom/user-avatars/$uniqueName';

      case MediaBucket.bucketMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        if (cleanCustom.contains('/')) {
          final parts = cleanCustom.split('/');
          return '$userId/${parts[0]}/${parts[1]}/$uniqueName';
        }
        final sub = overrideBucketFolder ?? 'bucket-media';
        return '$userId/$cleanCustom/$sub/$uniqueName';

      case MediaBucket.dailyTaskMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        if (cleanCustom.contains('/')) {
          final parts = cleanCustom.split('/');
          return '$userId/${parts[0]}/${parts[1]}/$uniqueName';
        }
        final sub = overrideBucketFolder ?? 'daily-task-media';
        return '$userId/$cleanCustom/$sub/$uniqueName';

      case MediaBucket.weeklyTaskMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        if (cleanCustom.contains('/')) {
          final parts = cleanCustom.split('/');
          return '$userId/${parts[0]}/${parts[1]}/$uniqueName';
        }
        final sub = overrideBucketFolder ?? 'weekly-task-media';
        return '$userId/$cleanCustom/$sub/$uniqueName';

      case MediaBucket.longGoalsMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        if (cleanCustom.contains('/')) {
          final parts = cleanCustom.split('/');
          return '$userId/${parts[0]}/${parts[1]}/$uniqueName';
        }
        final sub = overrideBucketFolder ?? 'long-goals-media';
        return '$userId/$cleanCustom/$sub/$uniqueName';

      case MediaBucket.socialMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        if (cleanCustom.contains('/')) {
          final parts = cleanCustom.split('/');
          return '$userId/${parts[0]}/${parts[1]}/$uniqueName';
        }
        final sub = overrideBucketFolder ?? 'social';
        return '$userId/$cleanCustom/$sub/$uniqueName';

      case MediaBucket.chatMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        final chatId = cleanCustom.contains('/')
            ? cleanCustom.split('/')[0]
            : cleanCustom;
        return '$userId/$chatId/chat-media/$uniqueName';

      case MediaBucket.diaryMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        final diaryId = cleanCustom.contains('/')
            ? cleanCustom.split('/')[0]
            : cleanCustom;
        return '$userId/$diaryId/diary-media/$uniqueName';

      case MediaBucket.notesMedia:
        if (cleanCustom.isEmpty) cleanCustom = 'general';
        final noteId = cleanCustom.contains('/')
            ? cleanCustom.split('/')[0]
            : cleanCustom;
        return '$userId/$noteId/notes-media/$uniqueName';
    }
  }

  Future<String> predictStoragePath({
    required File file,
    required MediaBucket bucket,
    String? customPath,
    String? overrideBucketFolder,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not authenticated');

    final fileName = p.basename(file.path);
    final ext = p.extension(fileName);
    final hashSnippet = await _computeFastHash(file);
    final uniqueName = '$hashSnippet$ext';

    return getCanonicalStoragePath(
      userId: userId,
      bucket: bucket,
      uniqueName: uniqueName,
      customPath: customPath,
      overrideBucketFolder: overrideBucketFolder,
    );
  }

  // ============================================================
  // STORAGE METRICS
  // ============================================================

  Future<double> getCacheSize() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final cacheDir = Directory(p.join(appDir.path, 'media_cache'));

      if (!await cacheDir.exists()) return 0.0;

      int totalBytes = 0;
      await for (final file in cacheDir.list(recursive: true)) {
        if (file is File) {
          totalBytes += await file.length();
        }
      }
      return totalBytes / (1024 * 1024); // Return in MB
    } catch (e) {
      logW('Failed to get cache size: $e');
      return 0.0;
    }
  }

  /// Ensure Supabase auth session is valid and not expired before calling Storage API
  Future<void> _ensureFreshAuthSession() async {
    try {
      final client = Supabase.instance.client;
      final session = client.auth.currentSession;
      if (session != null &&
          (session.isExpired ||
              SupabaseService.isSessionExpiringSoon(session) ||
              (session.expiresAt != null &&
                  DateTime.fromMillisecondsSinceEpoch(
                        session.expiresAt! * 1000,
                      ).difference(DateTime.now()).inSeconds <
                      60))) {
        logI(
          'Storage: Auth session expired or expiring — refreshing before storage call...',
        );
        await SupabaseService.refreshSessionLocked(
          client,
          forceRefresh: true,
        );
      }
    } catch (e) {
      logW('Storage: Auth session refresh warning: $e');
    }
  }

  /// Find existing uploaded media by file SHA-256 content hash
  /// Note: Only consider media as existing if it has a valid remote public_url or signed_url!
  /// Scoped to the specific [bucket] so public features (like socialMedia) never reuse
  /// files uploaded to private buckets (like chatMedia or diaryMedia), preventing RLS permission errors.
  Future<Map<String, dynamic>?> findExistingMediaByHash(
    String fileHashSnippet, {
    MediaBucket? bucket,
  }) async {
    try {
      final String query;
      final List<dynamic> params;
      if (bucket != null) {
        query =
            '''SELECT storage_path, public_url, signed_url, local_path, bucket_name 
                   FROM media_cache_index 
                   WHERE bucket_name = ? AND storage_path LIKE ? AND (public_url IS NOT NULL OR signed_url IS NOT NULL)
                   LIMIT 1''';
        params = [bucket.bucketName, '%/$fileHashSnippet%'];
      } else {
        query =
            '''SELECT storage_path, public_url, signed_url, local_path, bucket_name 
                   FROM media_cache_index 
                   WHERE storage_path LIKE ? AND (public_url IS NOT NULL OR signed_url IS NOT NULL)
                   LIMIT 1''';
        params = ['%/$fileHashSnippet%'];
      }
      final rows = await _powerSync.executeQuery(query, parameters: params);
      if (rows.isNotEmpty) {
        return rows.first;
      }
    } catch (e) {
      logW('findExistingMediaByHash lookup error: $e');
    }
    return null;
  }

  // ============================================================
  // FILE SIZE VALIDATION & WARNINGS
  // ============================================================

  /// Validates if a file exceeds the bucket's maximum allowed size limit.
  /// If [showWarning] is true, pops up a warning toast/snackbar immediately informing the user.
  /// Returns `true` if file is valid and within limits, `false` if it exceeds the limit.
  static bool validateFileSize(
    File file,
    MediaBucket bucket, {
    bool showWarning = true,
  }) {
    try {
      if (!file.existsSync()) return true;
      final int sizeBytes = file.lengthSync();
      if (sizeBytes > bucket.maxSizeBytes) {
        final sizeMB = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
        final fileName = p.basename(file.path);
        logW(
          '⚠️ [File Size Error] "$fileName" ($sizeMB MB) exceeds limit of ${bucket.maxSizeMB} MB for "${bucket.displayName}" (${bucket.bucketName})',
        );
        if (showWarning) {
          AppSnackbar.warning(
            'File Too Large (${bucket.displayName})',
            description:
                '"$fileName" is $sizeMB MB, which exceeds the ${bucket.maxSizeMB} MB limit. Please select a smaller file.',
          );
        }
        return false;
      }
    } catch (e) {
      logW('Error checking file size: $e');
    }
    return true;
  }

  // ============================================================
  // UPLOAD - MULTIPLE FILES
  // FIXED: RLS requires path[0] == auth.uid()
  //        Path format: userId/[customPath/]bucketName/uniqueFileName
  // ============================================================

  Future<String> _computeFastHash(File file) async {
    try {
      final length = await file.length();
      if (length <= 512 * 1024) {
        final bytes = await file.readAsBytes();
        return sha256.convert(bytes).toString().substring(0, 16);
      }
      // For large files, fast sample hash (first 32KB + length + last 32KB) taking < 1ms
      final raf = await file.open(mode: FileMode.read);
      try {
        final head = await raf.read(32 * 1024);
        List<int> tail = [];
        if (length > 64 * 1024) {
          await raf.setPosition(length - 32 * 1024);
          tail = await raf.read(32 * 1024);
        }
        final bytes = <int>[
          ...head,
          ...utf8.encode(length.toString()),
          ...tail,
        ];
        return sha256.convert(bytes).toString().substring(0, 16);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return DateTime.now().millisecondsSinceEpoch.toRadixString(16);
    }
  }

  Future<List<String>> uploadMultiple({
    required List<File> files,
    required MediaBucket bucket,
    String? customPath,
    String? exactStoragePath,
    String? overrideBucketFolder,
    bool autoCompress = true,
    Function(double)? onProgress,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      logE('uploadMultiple: user not authenticated');
      return [];
    }

    try {
      // 1. Ensure auth token is fresh once before batch
      await _ensureFreshAuthSession();

      final appDir = await getApplicationDocumentsDirectory();
      int processedCount = 0;
      final totalFiles = files.length;
      final isOnline = PowerSyncService().isOnline;

      // 2. Process all files in parallel for lightning-fast concurrent upload
      final uploadTasks = files.map((file) async {
        final fileName = p.basename(file.path);
        final ext = p.extension(fileName);

        // Pre-upload File Size Validation
        if (!validateFileSize(file, bucket, showWarning: true)) {
          logW('Skipping upload of oversized file: $fileName');
          return null;
        }

        // Fast hash for deduplication
        final hashSnippet = await _computeFastHash(file);
        final uniqueName = '$hashSnippet$ext';

        // Build canonical storage path first
        String storagePath;
        if (files.length == 1 && exactStoragePath != null) {
          storagePath = _ensureUserIdPrefix(
            _sanitizeStoragePath(exactStoragePath),
            userId,
          );
        } else {
          storagePath = getCanonicalStoragePath(
            userId: userId,
            bucket: bucket,
            uniqueName: uniqueName,
            customPath: customPath,
            overrideBucketFolder: overrideBucketFolder,
          );
        }

        // Deduplication 1: In-flight upload deduplication (concurrency safe)
        if (_inFlightUploads.containsKey(storagePath)) {
          logI(
            '⚡ [Media Deduplication] Joining in-flight upload for $storagePath',
          );
          final result = await _inFlightUploads[storagePath];
          processedCount++;
          onProgress?.call(processedCount / totalFiles);
          return result ?? storagePath;
        }

        // Deduplication 2: Check if identical media was already uploaded in local index
        final existingMedia = await findExistingMediaByHash(
          hashSnippet,
          bucket: bucket,
        );
        if (existingMedia != null) {
          final existingPath = existingMedia['storage_path'] as String;
          final existingUrl =
              existingMedia['public_url'] as String? ??
              existingMedia['signed_url'] as String?;
          if (existingUrl != null) {
            _urlUpdateController.add(UrlUpdateEvent(existingPath, existingUrl));
          }
          logI(
            '⚡ [Media Deduplication] Reusing existing media in ${bucket.bucketName}: $existingPath (Zero duplicate upload!)',
          );
          processedCount++;
          onProgress?.call(processedCount / totalFiles);
          return existingPath;
        }

        // Background caching helper - non-blocking
        Future<void> cacheFileLocally(String? pubUrl) async {
          try {
            final cacheDir = Directory(
              p.join(appDir.path, 'media_cache', bucket.bucketName),
            );
            if (!await cacheDir.exists())
              await cacheDir.create(recursive: true);
            final cachePath = p.join(cacheDir.path, uniqueName);
            if (file.path != cachePath && !File(cachePath).existsSync()) {
              await file.copy(cachePath);
            }
            await _upsertCacheIndex(
              storagePath: storagePath,
              bucketName: bucket.bucketName,
              localPath: cachePath,
              publicUrl: pubUrl,
            );
          } catch (_) {}
        }

        // Deduplication 3: Check if file already exists remotely in Supabase bucket
        if (isOnline) {
          try {
            String? existingRemoteUrl;
            if (bucket.isPublic) {
              final checkUrl = _supabase.storage
                  .from(bucket.bucketName)
                  .getPublicUrl(storagePath);
              final headResp = await http
                  .head(Uri.parse(checkUrl))
                  .timeout(const Duration(seconds: 3));
              if (headResp.statusCode == 200) {
                existingRemoteUrl = checkUrl;
              }
            } else {
              existingRemoteUrl = await _supabase.storage
                  .from(bucket.bucketName)
                  .createSignedUrl(storagePath, 3600);
            }

            if (existingRemoteUrl != null) {
              logI(
                '⚡ [Storage Deduplication] File already exists in Supabase bucket (${bucket.bucketName}): $storagePath. Skipping duplicate upload!',
              );
              _signedUrlCache[storagePath] = _CachedUrl(
                existingRemoteUrl,
                DateTime.now().add(const Duration(hours: 1)),
              );
              _urlUpdateController.add(
                UrlUpdateEvent(storagePath, existingRemoteUrl),
              );
              unawaited(
                cacheFileLocally(bucket.isPublic ? existingRemoteUrl : null),
              );
              processedCount++;
              onProgress?.call(processedCount / totalFiles);
              return storagePath;
            }
          } catch (_) {
            // Object not found remotely — proceed with upload
          }
        }

        Future<void> enqueueForRetry() async {
          try {
            await _powerSync.execute(
              '''INSERT OR REPLACE INTO media_sync_queue 
                 (id, local_path, bucket_name, storage_path, status, retry_count, created_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?)''',
              [
                storagePath,
                file.path,
                bucket.bucketName,
                storagePath,
                'pending',
                0,
                DateTime.now().toIso8601String(),
              ],
            );
            logI(
              '📡 Enqueued file for offline/background upload retry: $storagePath',
            );
            unawaited(_processUploadQueue());
          } catch (queueErr) {
            logE(
              'Failed to enqueue file upload: $storagePath',
              error: queueErr,
            );
          }
        }

        // Fast-fail if offline
        if (!isOnline) {
          await enqueueForRetry();
          unawaited(cacheFileLocally(null));
          processedCount++;
          onProgress?.call(processedCount / totalFiles);
          return storagePath;
        }

        final uploadCompleter = Completer<String?>();
        _inFlightUploads[storagePath] = uploadCompleter.future;

        try {
          final fileExt = p.extension(storagePath).toLowerCase();
          final mimeType = _mimeFromExtension(fileExt);

          // Fast direct upload
          await _supabase.storage
              .from(bucket.bucketName)
              .upload(
                storagePath,
                file,
                fileOptions: FileOptions(
                  upsert: true,
                  contentType: mimeType,
                  cacheControl: '36000',
                ),
              );

          logI('⚡ [Fast Upload] File uploaded: $storagePath');

          // Immediately register local path in cache for instant UI display
          _signedUrlCache[storagePath] = _CachedUrl(
            file.path,
            DateTime.now().add(const Duration(hours: 1)),
          );

          final publicUrl = bucket.isPublic
              ? _supabase.storage
                    .from(bucket.bucketName)
                    .getPublicUrl(storagePath)
              : null;

          if (publicUrl != null) {
            _urlUpdateController.add(UrlUpdateEvent(storagePath, publicUrl));
          } else {
            _urlUpdateController.add(UrlUpdateEvent(storagePath, file.path));
          }

          // Persist to local disk cache and index asynchronously
          unawaited(cacheFileLocally(publicUrl));

          uploadCompleter.complete(storagePath);
          processedCount++;
          onProgress?.call(processedCount / totalFiles);
          return storagePath;
        } catch (uploadError) {
          uploadCompleter.complete(null);
          logE('Failed to upload file: $storagePath', error: uploadError);
          final errStr = uploadError.toString();
          final isPayloadTooLarge =
              errStr.contains('413') ||
              errStr.contains('Payload too large') ||
              errStr.contains('exceeded the maximum allowed size') ||
              errStr.contains('The object exceeded the maximum allowed size');

          if (isPayloadTooLarge) {
            AppSnackbar.warning(
              'Upload Limit Exceeded (413)',
              description:
                  'File "$fileName" exceeds the maximum allowed size of ${bucket.maxSizeMB} MB for ${bucket.displayName}.',
            );
          }

          await enqueueForRetry();
          unawaited(cacheFileLocally(null));
          processedCount++;
          onProgress?.call(processedCount / totalFiles);
          return storagePath;
        } finally {
          _inFlightUploads.remove(storagePath);
        }
      });

      final completedResults = await Future.wait(uploadTasks);
      return completedResults.whereType<String>().toList();
    } catch (e, stack) {
      logE('uploadMultiple failed', error: e, stackTrace: stack);
      return [];
    }
  }

  // ============================================================
  // CONVENIENCE WRAPPERS
  // ============================================================

  Future<List<String>> uploadBucketMedia(
    List<File> files, {
    String? bucketId,
  }) => uploadMultiple(
    files: files,
    bucket: MediaBucket.bucketMedia,
    customPath: bucketId,
  );

  Future<List<String>> uploadTaskMedia({
    List<File>? files,
    File? file,
    required String taskType,
    String? taskId,
    bool isFeedback = false,
    String? feedbackNumber,
  }) async {
    final List<File> filesToUpload = files ?? (file != null ? [file] : []);
    if (filesToUpload.isEmpty) return [];

    final MediaBucket bucket;
    switch (taskType) {
      case 'weekly':
        bucket = MediaBucket.weeklyTaskMedia;
        break;
      case 'long_goal':
        bucket = MediaBucket.longGoalsMedia;
        break;
      default:
        bucket = MediaBucket.dailyTaskMedia;
    }

    return uploadMultiple(
      files: filesToUpload,
      bucket: bucket,
      customPath: taskId, // goes under userId/taskId/
      overrideBucketFolder: isFeedback ? feedbackNumber ?? 'feedback' : null,
    );
  }

  Future<String?> uploadAvatar(
    File file, {
    String? userId,
    String? groupId,
    String? communityId,
  }) async {
    final uid = userId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return null;

    final ext = p.extension(file.path);
    final hashSnippet = await _computeFastHash(file);
    final uniqueName = '$hashSnippet$ext';

    String exactPath;
    if (groupId != null) {
      exactPath = '$uid/$groupId/group-avatars/$uniqueName';
    } else if (communityId != null) {
      exactPath = '$uid/$communityId/community-avatars/$uniqueName';
    } else {
      exactPath = '$uid/general/user-avatars/$uniqueName';
    }

    return uploadSingle(
      file: file,
      bucket: MediaBucket.userAvatars,
      exactStoragePath: exactPath,
    );
  }

  Future<String?> uploadWallpaper(
    File file, {
    required String chatId,
    String? userId,
  }) async {
    final uid = userId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return null;

    final ext = p.extension(file.path);
    final hashSnippet = await _computeFastHash(file);
    final uniqueName = '$hashSnippet$ext';

    final exactPath = '$uid/$chatId/chat-wallpaper/$uniqueName';

    final storagePath = await uploadSingle(
      file: file,
      bucket: MediaBucket.userAvatars,
      exactStoragePath: exactPath,
    );

    if (storagePath != null) {
      return Supabase.instance.client.storage
          .from(MediaBucket.userAvatars.bucketName)
          .getPublicUrl(storagePath);
    }
    return null;
  }

  Future<String?> uploadCommunityBackground(
    File file, {
    required String communityId,
    String? userId,
  }) async {
    final uid = userId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return null;

    final ext = p.extension(file.path);
    final hashSnippet = await _computeFastHash(file);
    final uniqueName = '$hashSnippet$ext';

    final exactPath = '$uid/$communityId/community-background/$uniqueName';

    final storagePath = await uploadSingle(
      file: file,
      bucket: MediaBucket.userAvatars,
      exactStoragePath: exactPath,
    );

    if (storagePath != null) {
      return Supabase.instance.client.storage
          .from(MediaBucket.userAvatars.bucketName)
          .getPublicUrl(storagePath);
    }
    return null;
  }

  // ============================================================
  // RESOLVE URL — Main method used by UI to get a displayable URL
  // Priority: local file → in-memory signed URL cache → DB signed URL → fetch new signed URL
  // ============================================================

  bool _isLocalAbsolutePath(String path) {
    if (path.isEmpty) return false;
    if (path.startsWith('/') || path.startsWith('file://')) return true;
    if (path.length >= 3 &&
        path[1] == ':' &&
        (path[2] == '\\' || path[2] == '/')) {
      return true;
    }
    return false;
  }

  String _sanitizeStoragePath(String path) {
    if (path.isEmpty) return path;
    final parts = path.split('/');
    final sanitizedParts = <String>[];
    for (final part in parts) {
      if (sanitizedParts.isEmpty || sanitizedParts.last != part) {
        sanitizedParts.add(part);
      }
    }
    return sanitizedParts.join('/');
  }

  Future<String?> resolveUrl(
    String? storagePath,
    MediaBucket fallbackBucket,
  ) async {
    if (storagePath == null || storagePath.isEmpty) return null;

    // Fast-path: if it is already an absolute local path, return it immediately
    if (!storagePath.startsWith('http') && _isLocalAbsolutePath(storagePath)) {
      if (File(storagePath).existsSync()) {
        return storagePath;
      }
    }

    // Infer bucket if path contains it, overriding the fallback
    MediaBucket bucket = _inferBucketFromPath(storagePath) ?? fallbackBucket;

    // Normalize: strip full URL to just storage path
    String normalizedPath = _normalizeToStoragePath(storagePath, bucket);

    // Safeguard: If a storage path mistakenly had '/social-media/' injected into a feedback path, strip it
    if (normalizedPath.contains('/social-media/') &&
        normalizedPath.contains('/feedback-')) {
      normalizedPath = normalizedPath.replaceAll('/social-media/', '/');
    }

    // Auto-correct: If a legacy path stored the path without any folder,
    // ensure the bucket folder is inserted. Do not modify paths that already
    // contain any standard subfolder.
    final hasKnownSubfolder =
        normalizedPath.contains('/feedback-') ||
        normalizedPath.contains('/chat-wallpaper/') ||
        normalizedPath.contains('/grup-avatars/') ||
        normalizedPath.contains('/group-avatars/') ||
        normalizedPath.contains('/communty-avatars/') ||
        normalizedPath.contains('/community-avatars/') ||
        normalizedPath.contains('/community-background/') ||
        normalizedPath.contains('/user-avatars/') ||
        normalizedPath.contains('/bucket-media/') ||
        normalizedPath.contains('/daily-task-media/') ||
        normalizedPath.contains('/weekly-task-media/') ||
        normalizedPath.contains('/long-goals-media/') ||
        normalizedPath.contains('/social/') ||
        normalizedPath.contains('/comment/') ||
        normalizedPath.contains('/chat-media/') ||
        normalizedPath.contains('/diary-media/') ||
        normalizedPath.contains('/${bucket.bucketName}/');

    String? userId;
    try {
      userId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {}
    if (userId != null &&
        normalizedPath.startsWith('$userId/') &&
        !hasKnownSubfolder) {
      normalizedPath = normalizedPath.replaceFirst(
        '$userId/',
        '$userId/${bucket.bucketName}/',
      );
    }

    // If normalizedPath is a custom feedback path and bucket was defaulted to socialMedia,
    // infer the true module bucket from local DB if possible
    if (normalizedPath.contains('/feedback-') &&
        bucket == MediaBucket.socialMedia) {
      final parts = normalizedPath.split('/');
      // Format: $userId/$modelId/feedback-$N/...
      final modelId = parts.length > 1 ? parts[1] : null;
      if (modelId != null) {
        try {
          final isDay = await _powerSync.querySingle(
            'SELECT 1 FROM day_tasks WHERE id = ?',
            parameters: [modelId],
          );
          if (isDay != null) {
            bucket = MediaBucket.dailyTaskMedia;
          } else {
            final isWeek = await _powerSync.querySingle(
              'SELECT 1 FROM weekly_tasks WHERE id = ?',
              parameters: [modelId],
            );
            if (isWeek != null) {
              bucket = MediaBucket.weeklyTaskMedia;
            } else {
              final isGoal = await _powerSync.querySingle(
                'SELECT 1 FROM long_goals WHERE id = ?',
                parameters: [modelId],
              );
              if (isGoal != null) {
                bucket = MediaBucket.longGoalsMedia;
              } else {
                final isBucket = await _powerSync.querySingle(
                  'SELECT 1 FROM bucket_models WHERE id = ?',
                  parameters: [modelId],
                );
                if (isBucket != null) {
                  bucket = MediaBucket.bucketMedia;
                }
              }
            }
          }
        } catch (_) {}
      }
    }

    // If normalization returned an absolute path and it didn't exist (checked above),
    // it's not a valid storage path for Supabase.
    if (normalizedPath.startsWith('/') ||
        normalizedPath.startsWith('file://') ||
        normalizedPath.contains(':\\')) {
      logW(
        'resolveUrl: Invalid storage path (local path leaked): $normalizedPath. This absolute path was likely accidentally persisted from a local cache instead of a clean storage path.',
      );
      return null;
    }

    // 1. Check local file cache first (instant, works offline)
    final localPath = await _getLocalPath(normalizedPath);
    if (localPath != null) {
      await _updateLastAccessed(normalizedPath);
      return localPath;
    }

    // 2. Check in-memory signed URL cache
    final cached = _signedUrlCache[normalizedPath];
    if (cached != null && !cached.isExpired) {
      // Trigger background download for next time
      _downloadAndCacheBackground(cached.url, normalizedPath, bucket);
      return cached.url;
    }

    // 3. Check DB for saved signed/public URL
    Map<String, dynamic>? dbRow;
    try {
      dbRow = await _powerSync.querySingle(
        'SELECT public_url, signed_url, signed_url_expires_at, local_path, bucket_name FROM media_cache_index WHERE storage_path = ?',
        parameters: [normalizedPath],
      );
    } catch (e) {
      logE('resolveUrl: DB read failed', error: e);
    }

    if (dbRow != null) {
      final dbBucketName = dbRow['bucket_name'] as String?;
      if (dbBucketName != null) {
        for (final b in MediaBucket.values) {
          if (b.bucketName == dbBucketName) {
            bucket = b;
            break;
          }
        }
      }

      final dbLocalPath = dbRow['local_path'] as String?;
      if (dbLocalPath != null && File(dbLocalPath).existsSync()) {
        return dbLocalPath;
      }

      // Check if saved signed URL is still valid
      final expiresAtStr = dbRow['signed_url_expires_at'] as String?;
      if (expiresAtStr != null) {
        final expiresAt = DateTime.tryParse(expiresAtStr);
        if (expiresAt != null &&
            expiresAt.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
          final signedUrl = dbRow['signed_url'] as String?;
          if (signedUrl != null) {
            _signedUrlCache[normalizedPath] = _CachedUrl(signedUrl, expiresAt);
            _downloadAndCacheBackground(signedUrl, normalizedPath, bucket);
            return signedUrl;
          }
        }
      }

      // Use public_url for public buckets
      if (bucket.isPublic) {
        final publicUrl = dbRow['public_url'] as String?;
        if (publicUrl != null) {
          _downloadAndCacheBackground(publicUrl, normalizedPath, bucket);
          return publicUrl;
        }
      }
    }

    // 4. Fetch fresh URL from Supabase (or fast offline disk lookup)
    if (!_powerSync.isOnline) {
      final diskFile = await findFileOnDisk(normalizedPath, bucket);
      if (diskFile != null) {
        return diskFile;
      }
      return null;
    }

    return await _fetchFreshUrl(normalizedPath, bucket);
  }

  // ============================================================
  // BACKWARD COMPAT — getValidSignedUrl used by _UrlResolver
  // ============================================================

  Future<String?> getValidSignedUrl(String? pathOrUrl) async {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return null;

    // Fast-path: if it is already an absolute local path, return it immediately
    if (!pathOrUrl.startsWith('http') && _isLocalAbsolutePath(pathOrUrl)) {
      if (File(pathOrUrl).existsSync()) {
        return pathOrUrl;
      }
    }

    // Try to infer bucket from path/URL
    MediaBucket? bucket;
    String storagePath = pathOrUrl;

    if (pathOrUrl.startsWith('http')) {
      for (var b in MediaBucket.values) {
        if (pathOrUrl.contains('/${b.bucketName}/')) {
          bucket = b;
          // Extract storage path from URL
          final uri = Uri.parse(pathOrUrl);
          final segments = uri.pathSegments;
          final bucketIdx = segments.indexOf(b.bucketName);
          if (bucketIdx != -1 && bucketIdx + 1 < segments.length) {
            storagePath = segments.sublist(bucketIdx + 1).join('/');
            // Remove query params
            storagePath = storagePath.split('?').first;
          }
          break;
        }
      }
      // If we couldn't find the bucket, return URL as-is (might be external)
      if (bucket == null) return pathOrUrl;
      storagePath = _sanitizeStoragePath(storagePath);
    } else {
      // Storage path — infer bucket from first path segment pattern
      storagePath = _sanitizeStoragePath(pathOrUrl);
      bucket = _inferBucketFromPath(storagePath);
      if (bucket == null) {
        if (!_powerSync.isOnline) {
          final candidates = [
            MediaBucket.dailyTaskMedia,
            MediaBucket.diaryMedia,
            MediaBucket.socialMedia,
            MediaBucket.bucketMedia,
            MediaBucket.weeklyTaskMedia,
            MediaBucket.longGoalsMedia,
            MediaBucket.chatMedia,
          ];
          for (var cand in candidates) {
            final diskFile = await findFileOnDisk(storagePath, cand);
            if (diskFile != null) {
              return diskFile;
            }
          }
          return null;
        }

        // Robust scanning: try to find the file inside candidate buckets
        final candidates = [
          MediaBucket.dailyTaskMedia,
          MediaBucket.diaryMedia,
          MediaBucket.socialMedia,
          MediaBucket.bucketMedia,
          MediaBucket.weeklyTaskMedia,
          MediaBucket.longGoalsMedia,
          MediaBucket.chatMedia,
        ];
        for (var cand in candidates) {
          try {
            // Quick check if the object exists
            await _supabase.storage
                .from(cand.bucketName)
                .createSignedUrl(storagePath, 10);
            bucket = cand;
            logI(
              '🔍 Successfully auto-resolved legacy storage path to bucket: ${cand.bucketName}',
            );
            break;
          } catch (_) {}
        }
      }
      if (bucket == null) return pathOrUrl;
    }

    return resolveUrl(storagePath, bucket);
  }

  // ============================================================
  // AVATAR URL (PUBLIC BUCKET)
  // ============================================================

  Future<String?> getValidAvatarUrl(String? path) async {
    if (path == null || path.isEmpty) return null;

    // Already a full HTTP URL with token or external profile URL (e.g. Google OAuth) — return as-is
    if (path.startsWith('http')) {
      if (path.contains('token=') || !path.contains('/user-avatars/')) {
        return path;
      }
    }

    // Fast-path: if it is already an absolute local path, return it immediately
    if (!path.startsWith('http') && _isLocalAbsolutePath(path)) {
      if (File(path).existsSync()) {
        return path;
      }
    }

    const bucket = MediaBucket.userAvatars;
    final storagePath = _normalizeToStoragePath(path, bucket);

    // If normalization returned an absolute path, it's not a valid storage path
    if (_isLocalAbsolutePath(storagePath)) {
      logW(
        'getValidAvatarUrl: Invalid storage path (local path leaked): $storagePath. 🚨 Please check if Onboarding or ProfileProvider is accidentally saving the display URL instead of the storage path.',
      );
      return null;
    }

    // 1. Local cache
    final localPath = await _getLocalPath(storagePath);
    if (localPath != null) return localPath;

    // 2. Public URL (user-avatars bucket is public)
    try {
      final publicUrl = _supabase.storage
          .from(bucket.bucketName)
          .getPublicUrl(storagePath);

      if (publicUrl.isNotEmpty) {
        // Optimization: if it's already a full URL, don't download in background again here
        // as resolveUrl might be called later. But for avatars we often want immediate cache.
        _downloadAndCacheBackground(publicUrl, storagePath, bucket);
        return publicUrl;
      }
    } catch (e) {
      logW('getValidAvatarUrl: getPublicUrl failed: $e');
    }

    // 3. Signed URL fallback
    try {
      final signedUrl = await _supabase.storage
          .from(bucket.bucketName)
          .createSignedUrl(storagePath, 3600);
      _downloadAndCacheBackground(signedUrl, storagePath, bucket);
      return signedUrl;
    } catch (e) {
      final errMsg = e.toString();
      if (errMsg.contains('SocketException') ||
          errMsg.contains('Failed host lookup')) {
        logW('📡 [Media] getValidAvatarUrl: Network unavailable');
        if (path.startsWith('http')) return path;
        return null;
      }
      logE('getValidAvatarUrl: createSignedUrl failed', error: e);
      if (path.startsWith('http')) return path;
      return null;
    }
  }

  // ============================================================
  // RETRIEVE MEDIA LIST
  // ============================================================

  Future<List<EnhancedMediaFile>> retrieve({
    required MediaBucket bucket,
    String? customPath,
    List<String>? specificUrls,
    int? limit,
  }) async {
    final results = <EnhancedMediaFile>[];

    if (specificUrls != null) {
      for (var pathOrUrl in specificUrls) {
        results.add(await _resolveToMediaFile(pathOrUrl, bucket));
      }
      return results;
    }

    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'temp';
    final searchPrefix = customPath != null ? '$userId/$customPath' : userId;

    final rows = await _powerSync.executeQuery(
      '''SELECT * FROM media_cache_index 
         WHERE bucket_name = ? AND storage_path LIKE ? 
         ORDER BY created_at DESC LIMIT ?''',
      parameters: [bucket.bucketName, '$searchPrefix%', limit ?? 50],
    );

    for (var row in rows) {
      results.add(await _mapRowToMedia(row, bucket));
    }

    // Background sync to fetch any new remote files
    _syncRemoteFolderBackground(bucket, searchPrefix);

    return results;
  }

  // ============================================================
  // DOWNLOAD FILE
  // ============================================================

  Future<File?> downloadFile({
    required String mediaUrl,
    required MediaBucket bucket,
    String? fileName,
  }) async {
    try {
      final fileN =
          fileName ?? p.basename(Uri.parse(mediaUrl).path).replaceAll('%', '_');
      final appDir = await getApplicationDocumentsDirectory();
      final savePath = p.join(
        appDir.path,
        'media_cache',
        bucket.bucketName,
        fileN,
      );
      final file = File(savePath);
      if (await file.exists()) return file;

      final response = await http
          .get(Uri.parse(mediaUrl))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        await file.writeAsBytes(response.bodyBytes);
        return file;
      }
    } catch (e) {
      final errMsg = e.toString();
      if (errMsg.contains('SocketException') ||
          errMsg.contains('Failed host lookup') ||
          errMsg.contains('Timeout')) {
        logW('📡 [Media] downloadFile: Network unavailable');
        return null;
      }
      logE('downloadFile failed', error: e);
    }
    return null;
  }

  // ============================================================
  // DELETE
  // ============================================================

  Future<bool> deleteSingle({
    required String mediaUrl,
    required MediaBucket bucket,
  }) async {
    try {
      final storagePath = _normalizeToStoragePath(mediaUrl, bucket);

      // Invalidate memory cache immediately
      _signedUrlCache.remove(storagePath);

      // Remove from local cache
      final row = await _powerSync.querySingle(
        'SELECT local_path FROM media_cache_index WHERE storage_path = ?',
        parameters: [storagePath],
      );
      if (row != null) {
        final localPath = row['local_path'] as String?;
        if (localPath != null) {
          try {
            final f = File(localPath);
            if (f.existsSync()) await f.delete();
          } catch (_) {}
        }
      }

      await _powerSync.execute(
        'DELETE FROM media_cache_index WHERE storage_path = ?',
        [storagePath],
      );

      // Delete from Supabase in background
      _supabase.storage.from(bucket.bucketName).remove([storagePath]).ignore();

      return true;
    } catch (e) {
      logE('deleteSingle failed', error: e);
      return false;
    }
  }

  Future<int> deleteAllUserMedia({
    required MediaBucket bucket,
    String? subfolder,
  }) async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return 0;

      final prefix = subfolder != null ? '$userId/$subfolder' : userId;

      final rows = await _powerSync.executeQuery(
        'SELECT storage_path, local_path FROM media_cache_index WHERE bucket_name = ? AND storage_path LIKE ?',
        parameters: [bucket.bucketName, '$prefix%'],
      );

      for (final row in rows) {
        final localPath = row['local_path'] as String?;
        if (localPath != null) {
          try {
            await File(localPath).delete();
          } catch (_) {}
        }
      }

      await _powerSync.execute(
        'DELETE FROM media_cache_index WHERE bucket_name = ? AND storage_path LIKE ?',
        [bucket.bucketName, '$prefix%'],
      );

      return rows.length;
    } catch (e) {
      logE('deleteAllUserMedia failed', error: e);
      return 0;
    }
  }

  Future<void> clearCache() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(appDir.path, 'media_cache'));
      if (await dir.exists()) await dir.delete(recursive: true);
      if (_powerSync.isInitialized) {
        try {
          await _powerSync.execute('DELETE FROM media_cache_index');
        } catch (_) {}
      }
      _signedUrlCache.clear();
    } catch (e) {
      logE('clearCache failed', error: e);
    }
  }

  Future<StorageStats> getStorageStats() async {
    final stats = <String, int>{};
    for (var b in MediaBucket.values) {
      stats[b.bucketName] = 0;
    }
    return StorageStats(bucketStats: stats);
  }

  /// Clears the local_path from the DB cache entry for the given storage path
  /// and removes it from the in-memory signed URL cache. Used to force a
  /// fresh remote resolution after a corrupt local file is detected.
  Future<void> purgeLocalCache(String pathOrUrl) async {
    try {
      // Normalize: strip leading bucket name if present
      String storagePath = pathOrUrl;

      // Remove from in-memory signed URL cache
      _signedUrlCache.remove(storagePath);

      // Clear local_path in DB (keep the row so the signed_url is still there)
      await _powerSync.execute(
        'UPDATE media_cache_index SET local_path = NULL WHERE storage_path = ?',
        [storagePath],
      );
      logD('🧹 Purged corrupt local cache for: $storagePath');
    } catch (e) {
      logW('purgeLocalCache failed for $pathOrUrl: $e');
    }
  }

  // ============================================================
  // PATH & URL HELPERS
  // ============================================================

  String generateStoragePath({
    required MediaBucket bucket,
    required String fileName,
    String? userId,
    String? customPath,
  }) {
    final uid =
        userId ?? Supabase.instance.client.auth.currentUser?.id ?? 'temp';

    return getCanonicalStoragePath(
      userId: uid,
      bucket: bucket,
      uniqueName: fileName,
      customPath: customPath,
    );
  }

  String getPublicUrl({
    required MediaBucket bucket,
    required String storagePath,
  }) {
    return _supabase.storage.from(bucket.bucketName).getPublicUrl(storagePath);
  }

  Future<bool> verifyBucketAccess(MediaBucket bucket) async =>
      Supabase.instance.client.auth.currentUser != null;

  // ============================================================
  // BACKGROUND UPLOAD QUEUE PROCESSOR (FIXED)
  // ============================================================

  Future<void> _processUploadQueue() async {
    if (_uploadQueueRunning) return;
    _uploadQueueRunning = true;

    try {
      if (!_powerSync.isReady) {
        await _powerSync.waitForReady(timeout: const Duration(seconds: 15));
      }
      if (!_powerSync.isReady) {
        _uploadQueueRunning = false;
        return;
      }

      while (true) {
        List<Map<String, dynamic>> pending = [];
        try {
          pending = await _powerSync.executeQuery(
            "SELECT * FROM media_sync_queue WHERE status = 'pending' AND retry_count < 5 ORDER BY created_at LIMIT 3",
          );
        } catch (e) {
          if (e.toString().contains('ClosedException') ||
              e.toString().contains('Database is closed') ||
              e.toString().contains('not initialized')) {
            logI('Media queue processor paused: Database not ready or closed');
            break;
          }
          logE('Error fetching media_sync_queue: $e');
          break;
        }

        if (pending.isEmpty) break;

        for (var task in pending) {
          final id = task['id'] as String;
          final localPath = task['local_path'] as String;
          final storagePath = task['storage_path'] as String;
          final bucketName = task['bucket_name'] as String;
          final retryCount = (task['retry_count'] as int?) ?? 0;

          final file = File(localPath);
          if (!file.existsSync()) {
            await _powerSync.execute(
              "UPDATE media_sync_queue SET status = 'failed_missing' WHERE id = ?",
              [id],
            );
            continue;
          }

          // Verify path RLS safety and bucket limits
          final currentUserId = Supabase.instance.client.auth.currentUser?.id;
          String finalPath = storagePath;

          final bucket = MediaBucket.values.firstWhere(
            (b) => b.bucketName == bucketName,
            orElse: () => MediaBucket.bucketMedia,
          );

          // Fast-fail if file exceeds bucket limit
          if (file.lengthSync() > bucket.maxSizeBytes) {
            logW(
              'Queue file exceeds limit: ${file.path} (${file.lengthSync()} > ${bucket.maxSizeBytes} bytes for ${bucket.bucketName})',
            );
            await _powerSync.execute(
              "UPDATE media_sync_queue SET status = 'failed_file_too_large' WHERE id = ?",
              [id],
            );
            continue;
          }

          if (currentUserId != null) {
            // Ensure fresh session token before upload
            await _ensureFreshAuthSession();
            if (!storagePath.startsWith(currentUserId)) {
              finalPath = '$currentUserId/$storagePath';
              logW('Fixed non-compliant path: $storagePath → $finalPath');
              await _powerSync.execute(
                "UPDATE media_sync_queue SET storage_path = ? WHERE id = ?",
                [finalPath, id],
              );
            }
          }

          try {
            // Detect MIME type from file extension for correct Content-Type header
            final ext = p.extension(finalPath).toLowerCase();
            final mimeType = _mimeFromExtension(ext);

            await _supabase.storage
                .from(bucketName)
                .upload(
                  finalPath,
                  file,
                  fileOptions: FileOptions(upsert: true, contentType: mimeType),
                );

            // Generate appropriate URL based on bucket type
            String? resolvedUrl;
            try {
              final bucket = MediaBucket.values.firstWhere(
                (b) => b.bucketName == bucketName,
              );
              if (bucket.isPublic) {
                resolvedUrl = _supabase.storage
                    .from(bucketName)
                    .getPublicUrl(finalPath);
              } else {
                resolvedUrl = await _supabase.storage
                    .from(bucketName)
                    .createSignedUrl(finalPath, 3600 * 24); // 24h signed URL
              }
            } catch (_) {}

            // Update cache index with remote URL
            await _powerSync.execute(
              '''UPDATE media_cache_index 
                 SET public_url = ?, signed_url = ?, signed_url_expires_at = ?
                 WHERE storage_path = ?''',
              [
                resolvedUrl,
                resolvedUrl,
                DateTime.now().add(const Duration(hours: 23)).toIso8601String(),
                finalPath,
              ],
            );

            await _powerSync.execute(
              "DELETE FROM media_sync_queue WHERE id = ?",
              [id],
            );

            if (resolvedUrl != null) {
              _urlUpdateController.add(UrlUpdateEvent(finalPath, resolvedUrl));
            }
            logI('✓ Uploaded: $finalPath');
          } catch (e) {
            final errStr = e.toString();
            logE(
              '⛔ Upload failed for $finalPath in $bucketName (User: $currentUserId)',
              error: e,
            );

            // Permanent failures — don't retry endlessly
            if (errStr.contains('403') ||
                errStr.contains('413') ||
                errStr.contains('Payload too large') ||
                errStr.contains('exceeded the maximum allowed size') ||
                errStr.contains('row-level security') ||
                errStr.contains('Unauthorized')) {
              await _powerSync.execute(
                "UPDATE media_sync_queue SET status = 'failed_permanent' WHERE id = ?",
                [id],
              );
            } else {
              await _powerSync.execute(
                "UPDATE media_sync_queue SET retry_count = ? WHERE id = ?",
                [retryCount + 1, id],
              );
            }
          }
        }

        // Small delay between batches
        await Future.delayed(const Duration(milliseconds: 500));
      }
    } finally {
      _uploadQueueRunning = false;
    }
  }

  // ============================================================
  // FETCH FRESH URL FROM SUPABASE
  // ============================================================

  Future<String?> _fetchFreshUrl(String storagePath, MediaBucket bucket) async {
    try {
      String url;
      DateTime? expiresAt;

      if (bucket.isPublic) {
        url = _supabase.storage
            .from(bucket.bucketName)
            .getPublicUrl(storagePath);
        // Public URLs don't expire
      } else {
        // Private bucket — generate signed URL valid for 24 hours (86400s)
        const expirySeconds = 86400;
        url = await _supabase.storage
            .from(bucket.bucketName)
            .createSignedUrl(storagePath, expirySeconds);
        expiresAt = DateTime.now().add(const Duration(seconds: expirySeconds));
      }

      // Cache in memory
      _signedUrlCache[storagePath] = _CachedUrl(
        url,
        expiresAt ?? DateTime.now().add(const Duration(days: 365)),
      );

      // Cache in DB
      await _powerSync.execute(
        '''INSERT OR REPLACE INTO media_cache_index 
           (id, storage_path, bucket_name, local_path, public_url, signed_url, signed_url_expires_at, created_at, last_accessed)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        [
          storagePath,
          storagePath,
          bucket.bucketName,
          null,
          bucket.isPublic ? url : null,
          bucket.isPublic ? null : url,
          expiresAt?.toIso8601String(),
          DateTime.now().toIso8601String(),
          DateTime.now().toIso8601String(),
        ],
      );

      // Download in background for offline access
      _downloadAndCacheBackground(url, storagePath, bucket);

      return url;
    } catch (e) {
      final errMsg = e.toString();
      if (errMsg.contains('SocketException') ||
          errMsg.contains('Failed host lookup')) {
        logW('📡 [Media] _fetchFreshUrl: Network unavailable for $storagePath');
        return null;
      }
      // 404 means the file was not found in the specified bucket.
      // If this is a feedback path or bucket was socialMedia, attempt recovery
      // by checking candidate module buckets before evicting.
      if (errMsg.contains('404') ||
          errMsg.contains('not_found') ||
          errMsg.contains('Object not found')) {
        final isFeedback = storagePath.contains('/feedback-');
        if (isFeedback || bucket == MediaBucket.socialMedia) {
          final candidateBuckets = [
            MediaBucket.dailyTaskMedia,
            MediaBucket.weeklyTaskMedia,
            MediaBucket.longGoalsMedia,
            MediaBucket.bucketMedia,
            MediaBucket.diaryMedia,
          ];
          for (final candidate in candidateBuckets) {
            if (candidate == bucket) continue;
            final pathsToTry = <String>[storagePath];
            if (storagePath.contains('/${bucket.bucketName}/')) {
              pathsToTry.add(
                storagePath.replaceAll(
                  '/${bucket.bucketName}/',
                  '/${candidate.bucketName}/',
                ),
              );
              pathsToTry.add(
                storagePath.replaceAll('/${bucket.bucketName}/', '/'),
              );
            }

            for (final candPath in pathsToTry) {
              try {
                final candidateUrl = await _supabase.storage
                    .from(candidate.bucketName)
                    .createSignedUrl(candPath, 3600);
                final candidateExpiresAt = DateTime.now().add(
                  const Duration(hours: 1),
                );
                logI(
                  '🔍 [Media] _fetchFreshUrl: Successfully recovered file from candidate bucket: ${candidate.bucketName} ($candPath)',
                );

                _signedUrlCache[storagePath] = _CachedUrl(
                  candidateUrl,
                  candidateExpiresAt,
                );

                try {
                  await _powerSync.execute(
                    '''INSERT OR REPLACE INTO media_cache_index 
                       (id, storage_path, bucket_name, local_path, public_url, signed_url, signed_url_expires_at, created_at, last_accessed)
                       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)''',
                    [
                      storagePath,
                      storagePath,
                      candidate.bucketName,
                      null,
                      candidate.isPublic ? candidateUrl : null,
                      candidate.isPublic ? null : candidateUrl,
                      candidateExpiresAt.toIso8601String(),
                      DateTime.now().toIso8601String(),
                      DateTime.now().toIso8601String(),
                    ],
                  );
                } catch (_) {}

                _downloadAndCacheBackground(
                  candidateUrl,
                  storagePath,
                  candidate,
                );
                return candidateUrl;
              } catch (_) {
                // Try next path/candidate
              }
            }
          }
        }

        // Self-healing: if file is missing in remote storage, check if we have it locally on disk!
        final localDiskPath = await findFileOnDisk(storagePath, bucket);
        if (localDiskPath != null &&
            File(localDiskPath).existsSync() &&
            File(localDiskPath).lengthSync() > 0) {
          logI(
            '🚀 [Media Self-Healing] Found local file for missing remote object ($storagePath). Auto-uploading now...',
          );
          try {
            await _ensureFreshAuthSession();
            final file = File(localDiskPath);
            final ext = p.extension(storagePath).toLowerCase();
            final mimeType = _mimeFromExtension(ext);
            await _supabase.storage
                .from(bucket.bucketName)
                .upload(
                  storagePath,
                  file,
                  fileOptions: FileOptions(upsert: true, contentType: mimeType),
                );
            logI(
              '✅ [Media Self-Healing] Successfully auto-uploaded missing file to $storagePath',
            );
            final freshUrl = bucket.isPublic
                ? _supabase.storage
                      .from(bucket.bucketName)
                      .getPublicUrl(storagePath)
                : await _supabase.storage
                      .from(bucket.bucketName)
                      .createSignedUrl(storagePath, 3600);
            await _upsertCacheIndex(
              storagePath: storagePath,
              bucketName: bucket.bucketName,
              localPath: localDiskPath,
              publicUrl: freshUrl,
            );
            _urlUpdateController.add(UrlUpdateEvent(storagePath, freshUrl));
            return freshUrl;
          } catch (healErr) {
            logE(
              '❌ [Media Self-Healing] Failed to auto-upload local file: $healErr',
            );
          }
        }

        logW(
          '🗑️ [Media] _fetchFreshUrl: File not found in storage (deleted?): $storagePath',
        );
        _signedUrlCache.remove(storagePath); // clear memory cache
        try {
          await _powerSync.execute(
            'DELETE FROM media_cache_index WHERE storage_path = ?',
            [storagePath],
          );
        } catch (_) {}
        return null;
      }
      logE('_fetchFreshUrl failed for $storagePath', error: e);
      return null;
    }
  }

  // ============================================================
  // DOWNLOAD & CACHE (BACKGROUND)
  // ============================================================

  Future<void> _downloadAndCacheBackground(
    String url,
    String storagePath,
    MediaBucket bucket,
  ) async {
    // Check if already cached locally
    final existing = await _getLocalPath(storagePath);
    if (existing != null) return;

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final fileName = p.basename(storagePath);
      final safeFileName = Uri.decodeComponent(
        fileName,
      ).replaceAll(RegExp(r'[^\w\.\-]'), '_');
      final savePath = p.join(
        appDir.path,
        'media_cache',
        bucket.bucketName,
        safeFileName,
      );
      final file = File(savePath);

      if (await file.exists()) {
        // Only consider the file valid if it has actual content
        if (await file.length() > 0) {
          // Update DB with local path
          await _powerSync.execute(
            'UPDATE media_cache_index SET local_path = ? WHERE storage_path = ?',
            [file.path, storagePath],
          );
          return;
        } else {
          // Empty file — delete it so we download a fresh copy
          try {
            await file.delete();
          } catch (_) {}
        }
      }

      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        final cleanPath = url.startsWith('file://')
            ? url.replaceFirst('file://', '')
            : url;
        final localSrc = File(cleanPath);
        if (await localSrc.exists()) {
          if (!await file.parent.exists()) {
            await file.parent.create(recursive: true);
          }
          await localSrc.copy(file.path);
          await _powerSync.execute(
            'UPDATE media_cache_index SET local_path = ? WHERE storage_path = ?',
            [file.path, storagePath],
          );
          logI('✓ Cached locally from local source: $storagePath');
        }
        return;
      }

      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        await file.writeAsBytes(response.bodyBytes);
        await _powerSync.execute(
          'UPDATE media_cache_index SET local_path = ? WHERE storage_path = ?',
          [file.path, storagePath],
        );
        logI('✓ Cached locally: $storagePath');
      }
    } catch (e) {
      final errMsg = e.toString();
      if (errMsg.contains('SocketException') ||
          errMsg.contains('Failed host lookup') ||
          errMsg.contains('Timeout')) {
        // Silent warning for background download
        logD('📡 [Media] Background cache failed: Network unavailable');
        return;
      }
      logE('_downloadAndCacheBackground failed', error: e);
    }
  }

  // ============================================================
  // BACKGROUND REMOTE SYNC
  // ============================================================

  Future<void> _syncRemoteFolderBackground(
    MediaBucket bucket,
    String prefix,
  ) async {
    try {
      final files = await _supabase.storage
          .from(bucket.bucketName)
          .list(path: prefix);
      for (var f in files) {
        if (f.name.endsWith('/')) continue; // skip folders
        final storagePath = '$prefix/${f.name}';
        final exists = await _powerSync.querySingle(
          'SELECT 1 FROM media_cache_index WHERE storage_path = ?',
          parameters: [storagePath],
        );
        if (exists == null) {
          await _fetchFreshUrl(storagePath, bucket);
        }
      }
    } catch (e) {
      final errMsg = e.toString();
      if (errMsg.contains('SocketException') ||
          errMsg.contains('Failed host lookup')) {
        logW('📡 [Media] _syncRemoteFolderBackground: Network unavailable');
        return;
      }
      logE('_syncRemoteFolderBackground failed', error: e);
    }
  }

  // ============================================================
  // HELPER: GET LOCAL PATH
  // ============================================================

  Future<String?> _getLocalPath(
    String storagePath, [
    MediaBucket? bucket,
  ]) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();

      final row = await _powerSync.querySingle(
        'SELECT local_path, bucket_name FROM media_cache_index WHERE storage_path = ?',
        parameters: [storagePath],
      );

      if (row != null) {
        final localPath = row['local_path'] as String?;
        if (localPath != null) {
          final file = File(localPath);
          if (file.existsSync() && file.lengthSync() > 0) {
            return localPath;
          }

          // Re-anchor check: sandbox container path might have changed across app launches/updates
          final relIndex = localPath.indexOf('media_cache');
          if (relIndex != -1) {
            final relPath = localPath.substring(relIndex);
            final reanchored = File(p.join(appDir.path, relPath));
            if (reanchored.existsSync() && reanchored.lengthSync() > 0) {
              try {
                await _powerSync.execute(
                  'UPDATE media_cache_index SET local_path = ? WHERE storage_path = ?',
                  [reanchored.path, storagePath],
                );
              } catch (_) {}
              return reanchored.path;
            }
          }
        }
      }

      // Check on disk directly by filename
      final diskPath = await findFileOnDisk(storagePath, bucket);
      if (diskPath != null) {
        try {
          await _powerSync.execute(
            '''INSERT OR REPLACE INTO media_cache_index 
               (id, storage_path, bucket_name, local_path, created_at, last_accessed)
               VALUES (?, ?, ?, ?, ?, ?)''',
            [
              storagePath,
              storagePath,
              bucket?.bucketName ?? 'general',
              diskPath,
              DateTime.now().toIso8601String(),
              DateTime.now().toIso8601String(),
            ],
          );
        } catch (_) {}
        return diskPath;
      }
    } catch (_) {}
    return null;
  }

  /// Locate a media file on local disk in any media_cache folder by filename/basename
  Future<String?> findFileOnDisk(
    String pathOrUrl, [
    MediaBucket? preferredBucket,
  ]) async {
    try {
      final fileName = p.basename(pathOrUrl).split('?').first;
      if (fileName.isEmpty || !fileName.contains('.')) return null;

      final appDir = await getApplicationDocumentsDirectory();

      // 1. Check preferred bucket first
      if (preferredBucket != null) {
        final preferredFile = File(
          p.join(
            appDir.path,
            'media_cache',
            preferredBucket.bucketName,
            fileName,
          ),
        );
        if (preferredFile.existsSync() && preferredFile.lengthSync() > 0) {
          return preferredFile.path;
        }
      }

      // 2. Check all bucket folders
      for (final b in MediaBucket.values) {
        if (b == preferredBucket) continue;
        final file = File(
          p.join(appDir.path, 'media_cache', b.bucketName, fileName),
        );
        if (file.existsSync() && file.lengthSync() > 0) {
          return file.path;
        }
      }

      // 3. Check root media_cache folder
      final rootCacheFile = File(p.join(appDir.path, 'media_cache', fileName));
      if (rootCacheFile.existsSync() && rootCacheFile.lengthSync() > 0) {
        return rootCacheFile.path;
      }
    } catch (_) {}
    return null;
  }

  /// Runs once at startup in background. Finds all DB rows where local_path
  /// points to a file that is missing or empty, and NULLs out those entries
  /// so the next resolution fetches a fresh signed URL instead.
  Future<void> _purgeStaleCacheEntries() async {
    try {
      if (!_powerSync.isReady) {
        await _powerSync.waitForReady(timeout: const Duration(seconds: 15));
      }
      if (!_powerSync.isReady) return;

      final rows = await _powerSync.executeQuery(
        'SELECT storage_path, local_path FROM media_cache_index WHERE local_path IS NOT NULL',
      );
      for (final row in rows) {
        final localPath = row['local_path'] as String?;
        final storagePath = row['storage_path'] as String?;
        if (localPath == null || storagePath == null) continue;
        final file = File(localPath);
        final valid = file.existsSync() && file.lengthSync() > 0;
        if (!valid) {
          try {
            if (file.existsSync()) file.deleteSync();
          } catch (_) {}
          await _powerSync.execute(
            'UPDATE media_cache_index SET local_path = NULL WHERE storage_path = ?',
            [storagePath],
          );
          logD('🧹 Purged stale cache entry: $storagePath');
        }
      }
    } catch (e) {
      logW('_purgeStaleCacheEntries failed: $e');
    }
  }

  Future<void> _updateLastAccessed(String storagePath) async {
    try {
      await _powerSync.execute(
        'UPDATE media_cache_index SET last_accessed = ? WHERE storage_path = ?',
        [DateTime.now().toIso8601String(), storagePath],
      );
    } catch (_) {}
  }

  Future<void> _upsertCacheIndex({
    required String storagePath,
    required String bucketName,
    String? localPath,
    String? publicUrl,
  }) async {
    await _powerSync.execute(
      '''INSERT OR REPLACE INTO media_cache_index 
         (id, storage_path, bucket_name, local_path, public_url, created_at, last_accessed)
         VALUES (?, ?, ?, ?, ?, ?, ?)''',
      [
        storagePath,
        storagePath,
        bucketName,
        localPath,
        publicUrl,
        DateTime.now().toIso8601String(),
        DateTime.now().toIso8601String(),
      ],
    );

    // Broadcast update so any listening UI widgets instantly refresh
    if (localPath != null || publicUrl != null) {
      _urlUpdateController.add(
        UrlUpdateEvent(storagePath, localPath ?? publicUrl ?? storagePath),
      );
    }
  }

  // ============================================================
  // HELPER: NORMALIZE PATH
  // Strips full Supabase URL to just the storage path inside the bucket
  // ============================================================

  String _normalizeToStoragePath(String pathOrUrl, MediaBucket bucket) {
    if (pathOrUrl.isEmpty) return pathOrUrl;

    String normalized;
    if (!pathOrUrl.startsWith('http')) {
      final normalizedPath = pathOrUrl.replaceAll('\\', '/');

      // If it looks like an absolute local path, it's NOT a storage path
      if (_isLocalAbsolutePath(pathOrUrl)) {
        return pathOrUrl;
      }

      // Already a storage path — strip bucket prefix ONLY if it's the very first segment
      // Do not strip if it's prefixed by userId/ (which is the correct RLS path)
      if (normalizedPath.startsWith('${bucket.bucketName}/')) {
        normalized = normalizedPath.substring(bucket.bucketName.length + 1);
      } else {
        normalized = normalizedPath;
      }
    } else {
      // Parse URL and extract path after bucket name
      try {
        final uri = Uri.parse(pathOrUrl);
        final segments = uri.pathSegments;
        final bucketIdx = segments.indexOf(bucket.bucketName);
        if (bucketIdx != -1 && bucketIdx + 1 < segments.length) {
          normalized = segments
              .sublist(bucketIdx + 1)
              .join('/')
              .split('?')
              .first;
        } else {
          normalized = pathOrUrl;
        }
      } catch (_) {
        normalized = pathOrUrl;
      }
    }

    return _sanitizeStoragePath(normalized);
  }

  /// Maps a file extension (e.g. '.jpg') to its MIME type string.
  /// Used to set the Content-Type header when uploading to Supabase Storage
  /// so the bucket's allowed_mime_types filter accepts the file.
  String _mimeFromExtension(String ext) {
    switch (ext) {
      // Images
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      case '.heic':
        return 'image/heic';
      case '.heif':
        return 'image/heif';
      case '.bmp':
        return 'image/bmp';
      case '.tiff':
        return 'image/tiff';
      case '.svg':
        return 'image/svg+xml';
      // Videos
      case '.mp4':
        return 'video/mp4';
      case '.webm':
        return 'video/webm';
      case '.mov':
        return 'video/quicktime';
      case '.avi':
        return 'video/x-msvideo';
      case '.mkv':
        return 'video/x-matroska';
      case '.3gp':
        return 'video/3gpp';
      // Audio
      case '.mp3':
        return 'audio/mpeg';
      case '.wav':
        return 'audio/wav';
      case '.ogg':
        return 'audio/ogg';
      case '.m4a':
        return 'audio/x-m4a';
      case '.aac':
        return 'audio/aac';
      case '.flac':
        return 'audio/flac';
      // Documents
      case '.pdf':
        return 'application/pdf';
      case '.txt':
        return 'text/plain';
      case '.md':
        return 'text/markdown';
      case '.csv':
        return 'text/csv';
      case '.doc':
        return 'application/msword';
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.xls':
        return 'application/vnd.ms-excel';
      case '.xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case '.ppt':
        return 'application/vnd.ms-powerpoint';
      case '.pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      default:
        return 'application/octet-stream'; // safe fallback
    }
  }

  String _ensureUserIdPrefix(String path, String userId) {
    if (userId.isEmpty) return path;
    if (path == userId || path.startsWith('$userId/')) return path;
    final clean = path.replaceAll(RegExp(r'^/'), '');
    return '$userId/$clean';
  }

  MediaBucket? _inferBucketFromPath(String storagePath) {
    if (storagePath.isEmpty) return null;

    // 1. Direct matches for exact bucket name
    for (var b in MediaBucket.values) {
      if (storagePath.contains('/${b.bucketName}/') ||
          storagePath.startsWith('${b.bucketName}/')) {
        return b;
      }
    }

    // 2. Specific subfolders & path conventions
    if (storagePath.contains('/chat-wallpaper/') ||
        storagePath.contains('/grup-avatars/') ||
        storagePath.contains('/group-avatars/') ||
        storagePath.contains('/communty-avatars/') ||
        storagePath.contains('/community-avatars/') ||
        storagePath.contains('/community-background/') ||
        storagePath.contains('/user-avatars/')) {
      return MediaBucket.userAvatars;
    }

    if (storagePath.contains('/social/') || storagePath.contains('/comment/')) {
      return MediaBucket.socialMedia;
    }

    if (storagePath.contains('/bucket-media/')) {
      return MediaBucket.bucketMedia;
    }

    if (storagePath.contains('/daily-task-media/')) {
      return MediaBucket.dailyTaskMedia;
    }

    if (storagePath.contains('/weekly-task-media/')) {
      return MediaBucket.weeklyTaskMedia;
    }

    if (storagePath.contains('/long-goals-media/')) {
      return MediaBucket.longGoalsMedia;
    }

    if (storagePath.contains('/chat-media/')) {
      return MediaBucket.chatMedia;
    }

    if (storagePath.contains('/diary-media/')) {
      return MediaBucket.diaryMedia;
    }

    if (storagePath.contains('/notes-media/')) {
      return MediaBucket.notesMedia;
    }

    return null;
  }

  // ============================================================
  // RESOLVE TO ENHANCED MEDIA FILE
  // ============================================================

  Future<EnhancedMediaFile> _resolveToMediaFile(
    String pathOrUrl,
    MediaBucket bucket,
  ) async {
    // Check local first
    final storagePath = _normalizeToStoragePath(pathOrUrl, bucket);
    final localPath = await _getLocalPath(storagePath);

    if (localPath != null) {
      return EnhancedMediaFile(
        id: storagePath,
        url: localPath,
        type: EnhancedMediaFile.detectMediaType(localPath),
        isLocal: true,
        fileName: p.basename(localPath),
      );
    }

    // Get remote URL
    final url = await resolveUrl(storagePath, bucket);
    return EnhancedMediaFile(
      id: storagePath,
      url: url ?? pathOrUrl,
      type: EnhancedMediaFile.detectMediaType(storagePath),
      isLocal: false,
      fileName: p.basename(storagePath),
    );
  }

  Future<EnhancedMediaFile> _mapRowToMedia(
    Map<String, dynamic> row,
    MediaBucket bucket,
  ) async {
    final storagePath = row['storage_path'] as String;
    final localPath = row['local_path'] as String?;

    if (localPath != null && File(localPath).existsSync()) {
      return EnhancedMediaFile(
        id: storagePath,
        url: localPath,
        type: EnhancedMediaFile.detectMediaType(localPath),
        isLocal: true,
        fileName: p.basename(localPath),
      );
    }

    final publicUrl = row['public_url'] as String?;
    final signedUrl = row['signed_url'] as String?;
    final url = publicUrl ?? signedUrl ?? storagePath;

    return EnhancedMediaFile(
      id: storagePath,
      url: url,
      type: EnhancedMediaFile.detectMediaType(storagePath),
      isLocal: false,
      fileName: p.basename(storagePath),
    );
  }
}

// ============================================================
// CACHED URL (IN-MEMORY SIGNED URL CACHE)
// ============================================================

class _CachedUrl {
  final String url;
  final DateTime expiresAt;

  _CachedUrl(this.url, this.expiresAt);

  bool get isExpired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 5)));
}

// Global instance
final mediaService = UniversalMediaService();
