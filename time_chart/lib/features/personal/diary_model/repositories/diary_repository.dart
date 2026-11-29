// FILE: lib/features/personal/diary_model/repositories/diary_repository.dart

import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/notifications/services/diary_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';

import '../models/diary_entry_model.dart';

class DiaryRepository {
  final PowerSyncService _powerSync;
  final UniversalMediaService _mediaService;
  final PostRepository? _postRepositoryOverride;
  final SupabaseClient? _supabaseOverride;
  static const String _tableName = 'diary_entries';

  /// Last human-readable validation/repository error (consumed by providers/UI).
  String? lastErrorMessage;

  static final DiaryRepository _instance = DiaryRepository._internal();

  factory DiaryRepository({
    PowerSyncService? powerSync,
    UniversalMediaService? mediaService,
    PostRepository? postRepository,
    SupabaseClient? supabaseClient,
  }) {
    if (powerSync == null &&
        mediaService == null &&
        postRepository == null &&
        supabaseClient == null) {
      return _instance;
    }
    return DiaryRepository._internal(
      powerSync: powerSync,
      mediaService: mediaService,
      postRepository: postRepository,
      supabaseClient: supabaseClient,
    );
  }

  DiaryRepository._internal({
    PowerSyncService? powerSync,
    UniversalMediaService? mediaService,
    PostRepository? postRepository,
    SupabaseClient? supabaseClient,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _mediaService = mediaService ?? UniversalMediaService(),
       _postRepositoryOverride = postRepository,
       _supabaseOverride = supabaseClient;

  PostRepository get _postRepository =>
      _postRepositoryOverride ?? PostRepository();

  SupabaseClient? get _trySupabase {
    if (_supabaseOverride != null) return _supabaseOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  final _jsonbColumns = [
    'mood',
    'content',
    'shot_qna',
    'attachments',
    'linked_items',
    'metadata',
    'insights',
    'settings',
    'social_info',
    'share_info',
  ];

  // === SECTION ===
  // 🔍 VALIDATE ENTRY DATE
  // === SECTION ===

  Future<bool> _validateEntryDate(DateTime entryDate, String userId) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateToCheck = DateTime(
      entryDate.year,
      entryDate.month,
      entryDate.day,
    );

    if (dateToCheck.isBefore(today)) {
      lastErrorMessage = 'Past entries are not allowed';
      return false;
    }

    if (dateToCheck.isAfter(today)) {
      lastErrorMessage = 'Future entries are not allowed';
      return false;
    }

    final existingEntry = await getEntryByDate(userId: userId, date: entryDate);
    if (existingEntry != null) {
      lastErrorMessage = 'Only one entry per day is allowed';
      return false;
    }

    return true;
  }

  // === SECTION ===
  // 📝 CREATE DIARY ENTRY
  // === SECTION ===

  Future<DiaryEntryModel?> createEntry({
    required String userId,
    required DateTime entryDate,
    String? id,
    String? title,
    DiaryContent? content,
    DiaryMood? mood,
    List<DiaryQnA>? shotQna,
    List<DiaryAttachment>? attachments,
    DiaryLinkedItems? linkedItems,
    DiarySettings? settings,
    DiaryMetadata? metadata,
    DiaryInsights? insights,
  }) async {
    try {
      lastErrorMessage = null;
      if (userId.trim().isEmpty) {
        logE(
          '❌ Action denied: Cannot create diary entry without active user session',
        );
        lastErrorMessage = 'You must be logged in to write a diary entry';
        return null;
      }

      if (!await _validateEntryDate(entryDate, userId)) {
        return null;
      }

      // Check subscription quota for Free tier (15 entries / month)
      final tierRows = await _powerSync.executeQuery(
        'SELECT subscription_tier FROM user_profiles WHERE user_id = ?',
        parameters: [userId],
      );
      final tierRow = tierRows.isNotEmpty ? tierRows.first : null;
      final tier = (tierRow?['subscription_tier'] ?? 'free')
          .toString()
          .toLowerCase();
      if (tier == 'free') {
        final monthStart =
            '${entryDate.year}-${entryDate.month.toString().padLeft(2, '0')}-01';
        final countRows = await _powerSync.executeQuery(
          'SELECT COUNT(*) as count FROM diary_entries WHERE user_id = ? AND entry_date >= ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)',
          parameters: [userId, monthStart, _tableName],
        );
        final countRow = countRows.isNotEmpty ? countRows.first : null;
        final rawCount = countRow?['count'];
        final count = rawCount is num
            ? rawCount.toInt()
            : int.tryParse(rawCount?.toString() ?? '') ?? 0;
        if (count >= 15) {
          logW('⚠️ Diary limit reached for Free tier: 15 entries this month.');
          lastErrorMessage =
              'Free Starter accounts allow up to 15 diary entries per month. Upgrade to Pro for unlimited journaling.';
          return null;
        }
      }

      logI('📝 Creating diary entry locally...');

      final entryId = id ?? const Uuid().v4();
      final dateStr = entryDate.toIso8601String().split('T')[0];
      final now = DateTime.now();
      final nowStr = now.toIso8601String();

      final entryNumber = await _getNextEntryNumber(userId);
      final consistencyScore = await _calculateConsistencyScore(
        userId,
        entryNumber,
      );

      // Create initial model
      final initialEntry = DiaryEntryModel(
        id: entryId,
        userId: userId,
        entryDate: entryDate,
        title: title,
        content: content,
        mood: mood,
        shotQna: shotQna,
        attachments: attachments,
        linkedItems: linkedItems,
        settings: settings,
        metadata: metadata,
        insights: insights,
        createdAt: now,
        updatedAt: now,
      );

      // Recalculate rewards
      final recalculated = initialEntry.recalculateRewards(
        customConsistency: consistencyScore,
      );

      final data = {
        'id': entryId,
        'user_id': userId,
        'entry_date': dateStr,
        'title': title,
        'content': content != null ? jsonEncode(content.toJson()) : null,
        'mood': jsonEncode(
          mood?.toJson() ??
              {'rating': 0, 'label': null, 'score': 0.0, 'emoji': null},
        ),
        'shot_qna': jsonEncode(shotQna?.map((q) => q.toJson()).toList() ?? []),
        'attachments': jsonEncode(
          attachments?.map((a) => a.toJson()).toList() ?? [],
        ),
        'linked_items': jsonEncode(
          linkedItems?.toJson() ??
              {
                'long_goals': [],
                'day_tasks': [],
                'weekly_tasks': [],
                'bucket_items': [],
              },
        ),
        'settings': jsonEncode(
          settings?.toJson() ??
              {'is_private': true, 'is_favorite': false, 'is_pinned': false},
        ),
        'metadata': recalculated.metadata != null
            ? jsonEncode(recalculated.metadata!.toJson())
            : null,
        'insights': recalculated.insights != null
            ? jsonEncode(recalculated.insights!.toJson())
            : null,
        'social_info': jsonEncode({
          'is_posted': false,
          'visibility': 'private',
          'post_id': null,
          'posted_at': null,
        }),
        'share_info': jsonEncode({
          'is_shared': false,
          'shared_with': [],
          'share_type': 'private',
        }),
        'created_at': nowStr,
        'updated_at': nowStr,
      };

      await _powerSync.insert(_tableName, data);
      logI('✅ Diary entry created locally: $entryId');

      // Handle notifications asynchronously
      _handleNotificationsPostCreate(userId).ignore();

      return recalculated;
    } catch (e, stackTrace) {
      logE('❌ Error creating diary entry', error: e, stackTrace: stackTrace);
      ErrorHandler.handleError(e, stackTrace, 'Create diary entry');
      return null;
    }
  }

  Future<void> _handleNotificationsPostCreate(String userId) async {
    try {
      final notifier = DiaryNotificationService();
      // Cancels remaining evening and night reminders for today since entry is logged
      await notifier.cancelTodayReminders(userId);
      // Check offline diary subscription limit notifications (4th warning, 5th limit reached)
      await SubscriptionNotificationService().checkDiaryLimitsOffline(userId);
    } catch (e) {
      logW('⚠️ Post-create notification setup failed: $e');
    }
  }

  int calculateStreak(List<DiaryEntryModel> entries) {
    if (entries.isEmpty) return 0;

    final sorted = List<DiaryEntryModel>.from(entries)
      ..sort((a, b) => b.entryDate.compareTo(a.entryDate));

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final latestDate = DateTime(
      sorted.first.entryDate.year,
      sorted.first.entryDate.month,
      sorted.first.entryDate.day,
    );

    if (latestDate != today &&
        latestDate != today.subtract(const Duration(days: 1))) {
      return 0;
    }

    int streak = 0;
    DateTime expectedDate = latestDate;

    for (final entry in sorted) {
      final entryDate = DateTime(
        entry.entryDate.year,
        entry.entryDate.month,
        entry.entryDate.day,
      );

      if (entryDate == expectedDate) {
        streak++;
        expectedDate = expectedDate.subtract(const Duration(days: 1));
      } else if (entryDate.isBefore(expectedDate)) {
        break;
      }
    }

    return streak;
  }

  // === SECTION ===
  // 📝 CREATE ENTRY WITH MEDIA
  // === SECTION ===

  Future<DiaryEntryModel?> createEntryWithMedia({
    required String userId,
    required DateTime entryDate,
    String? title,
    DiaryContent? content,
    DiaryMood? mood,
    List<DiaryQnA>? shotQna,
    List<File>? mediaFiles,
    DiaryLinkedItems? linkedItems,
    DiaryMetadata? metadata,
    DiaryInsights? insights,
    DiarySettings? settings,
    Function(double)? onUploadProgress,
  }) async {
    try {
      logI(
        '📝 Creating diary entry with ${mediaFiles?.length ?? 0} media files',
      );

      List<DiaryAttachment> attachments = [];
      final entryId = const Uuid().v4();

      if (mediaFiles != null && mediaFiles.isNotEmpty) {
        ErrorHandler.showLoading('Processing media...');
        final List<String> uploadedUrls;
        try {
          uploadedUrls = await _mediaService.uploadMultiple(
            files: mediaFiles,
            bucket: MediaBucket.diaryMedia,
            customPath: entryId,
            autoCompress: true,
            onProgress: onUploadProgress,
          );
        } finally {
          ErrorHandler.hideLoading();
        }

        for (int i = 0; i < uploadedUrls.length; i++) {
          final url = uploadedUrls[i];
          final file = mediaFiles[i];
          final mediaType = _detectMediaTypeFromFile(file);

          attachments.add(DiaryAttachment(type: mediaType, url: url));
        }
      }

      return await createEntry(
        userId: userId,
        entryDate: entryDate,
        id: entryId,
        title: title,
        content: content,
        mood: mood,
        shotQna: shotQna,
        attachments: attachments,
        linkedItems: linkedItems,
        metadata: metadata,
        insights: insights,
        settings: settings,
      );
    } catch (e, stackTrace) {
      ErrorHandler.hideLoading();
      logE(
        '❌ Error creating entry with media',
        error: e,
        stackTrace: stackTrace,
      );
      ErrorHandler.handleError(e, stackTrace, 'Create entry with media');
      return null;
    }
  }

  // === SECTION ===
  // 📝 UPDATE DIARY ENTRY
  // === SECTION ===

  Future<DiaryEntryModel?> updateEntry({
    required String entryId,
    String? title,
    DiaryContent? content,
    DiaryMood? mood,
    List<DiaryQnA>? shotQna,
    List<DiaryAttachment>? attachments,
    DiaryLinkedItems? linkedItems,
    DiarySettings? settings,
    DiaryMetadata? metadata,
    DiaryInsights? insights,
  }) async {
    try {
      logI('📝 Updating diary entry: $entryId');

      final entry = await getEntryById(entryId);
      if (entry == null) {
        throw Exception("Entry not found");
      }

      if (entry.isLocked) {
        throw Exception("Entry day has ended. No further edits allowed.");
      }

      final updatedModel = entry.copyWith(
        title: title ?? entry.title,
        content: content ?? entry.content,
        mood: mood ?? entry.mood,
        shotQna: shotQna ?? entry.shotQna,
        attachments: attachments ?? entry.attachments,
        linkedItems: linkedItems ?? entry.linkedItems,
        settings: settings ?? entry.settings,
        metadata: metadata ?? entry.metadata,
        insights: insights ?? entry.insights,
        updatedAt: DateTime.now(),
      );

      final recalculated = updatedModel.recalculateRewards();

      final dataToUpdate = {
        'title': recalculated.title,
        'content': recalculated.content != null
            ? jsonEncode(recalculated.content!.toJson())
            : null,
        'mood': recalculated.mood != null
            ? jsonEncode(recalculated.mood!.toJson())
            : null,
        'shot_qna': recalculated.shotQna != null
            ? jsonEncode(recalculated.shotQna!.map((q) => q.toJson()).toList())
            : null,
        'attachments': recalculated.attachments != null
            ? jsonEncode(
                recalculated.attachments!.map((a) => a.toJson()).toList(),
              )
            : null,
        'linked_items': recalculated.linkedItems != null
            ? jsonEncode(recalculated.linkedItems!.toJson())
            : null,
        'settings': recalculated.settings != null
            ? jsonEncode(recalculated.settings!.toJson())
            : null,
        'metadata': recalculated.metadata != null
            ? jsonEncode(recalculated.metadata!.toJson())
            : null,
        'insights': recalculated.insights != null
            ? jsonEncode(recalculated.insights!.toJson())
            : null,
        'updated_at': recalculated.updatedAt.toIso8601String(),
      };

      await _powerSync.update(_tableName, dataToUpdate, entryId);
      logI('✅ Diary entry updated successfully: $entryId');

      return recalculated;
    } catch (e, stackTrace) {
      logE('❌ Error updating diary entry', error: e, stackTrace: stackTrace);
      ErrorHandler.handleError(e, stackTrace, 'Update diary entry');
      rethrow;
    }
  }

  Future<DiaryEntryModel?> updateSocialInfo(
    String entryId,
    DiarySocialInfo socialInfo,
  ) async {
    try {
      logD('📱 Updating social info for entry: $entryId');
      await _powerSync.update(_tableName, {
        'social_info': jsonEncode(socialInfo.toJson()),
      }, entryId);
      return await getEntryById(entryId);
    } catch (e, stackTrace) {
      logE('❌ Error updating social info', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  Future<DiaryEntryModel?> updateShareInfo(
    String entryId,
    DiaryShareInfo shareInfo,
  ) async {
    try {
      logD('🔗 Updating share info for entry: $entryId');
      await _powerSync.update(_tableName, {
        'share_info': jsonEncode(shareInfo.toJson()),
      }, entryId);
      return await getEntryById(entryId);
    } catch (e, stackTrace) {
      logE('❌ Error updating share info', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  // === SECTION ===
  // 📱 POST / SOCIAL INTEGRATION
  // === SECTION ===

  Future<DiaryEntryModel?> postDiaryEntry({
    required String entryId,
    String? caption,
    String visibility = 'public',
  }) async {
    try {
      final entry = await getEntryById(entryId);
      if (entry == null) {
        logE('❌ Cannot post diary entry: entry $entryId not found');
        return null;
      }

      final post = await _postRepository.createPostFromSource(
        postType: 'diary_entry',
        sourceId: entryId,
        caption: caption ?? entry.title ?? 'Diary Entry',
        visibility: visibility,
      );

      if (post != null) {
        final updatedSocial = (entry.socialInfo ?? const DiarySocialInfo())
            .copyWith(
              isPosted: true,
              postId: post.id,
              postedAt: DateTime.now(),
              visibility: visibility,
            );
        return await updateSocialInfo(entryId, updatedSocial);
      }
      return null;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Post diary entry');
      return null;
    }
  }

  Future<bool> deleteDiaryPost({required String entryId}) async {
    try {
      final entry = await getEntryById(entryId);
      if (entry == null || entry.socialInfo?.postId == null) return false;

      final success = await _postRepository.deletePost(
        entry.socialInfo!.postId!,
      );
      if (success) {
        final currentSocial = entry.socialInfo ?? const DiarySocialInfo();
        final updatedSocial = DiarySocialInfo(
          isPosted: false,
          visibility: currentSocial.visibility,
          postId: null,
          likesCount: 0,
          commentsCount: 0,
          sharesCount: 0,
          postedAt: null,
          postInsights: null,
        );
        await updateSocialInfo(entryId, updatedSocial);
        return true;
      }
      return false;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Delete diary post');
      return false;
    }
  }

  // === SECTION ===
  // 📎 ADD MEDIA TO EXISTING ENTRY
  // === SECTION ===

  Future<List<DiaryAttachment>?> addMediaToEntry({
    required String entryId,
    required List<File> mediaFiles,
    Function(double)? onProgress,
  }) async {
    try {
      logI('📎 Adding ${mediaFiles.length} media files to entry: $entryId');

      lastErrorMessage = null;
      final entry = await getEntryById(entryId);
      if (entry == null) {
        logE('Entry not found: $entryId');
        lastErrorMessage = 'Entry not found';
        return null;
      }

      if (entry.isLocked) {
        throw Exception("Entry day has ended. No further edits allowed.");
      }

      ErrorHandler.showLoading('Uploading media...');
      final List<String> uploadedUrls;
      try {
        uploadedUrls = await _mediaService.uploadMultiple(
          files: mediaFiles,
          bucket: MediaBucket.diaryMedia,
          customPath: entryId,
          autoCompress: true,
          onProgress: onProgress,
        );
      } finally {
        ErrorHandler.hideLoading();
      }

      if (uploadedUrls.isEmpty) {
        logW('No media uploaded');
        return entry.attachments;
      }

      final newAttachments = <DiaryAttachment>[];
      for (int i = 0; i < uploadedUrls.length; i++) {
        final url = uploadedUrls[i];
        final file = mediaFiles[i];
        final mediaType = _detectMediaTypeFromFile(file);

        newAttachments.add(DiaryAttachment(type: mediaType, url: url));
      }

      final List<DiaryAttachment> allAttachments = [
        ...(entry.attachments ?? []),
        ...newAttachments,
      ];

      await updateEntry(entryId: entryId, attachments: allAttachments);

      return allAttachments;
    } catch (e, stackTrace) {
      ErrorHandler.hideLoading();
      logE('❌ Error adding media to entry', error: e, stackTrace: stackTrace);
      ErrorHandler.handleError(e, stackTrace, 'Add media to entry');
      return null;
    }
  }

  // === SECTION ===
  // 🗑️ REMOVE MEDIA FROM ENTRY
  // === SECTION ===

  Future<bool> removeMediaFromEntry({
    required String entryId,
    required String attachmentId,
  }) async {
    try {
      logI('🗑️ Removing media from entry: $entryId');

      final entry = await getEntryById(entryId);
      if (entry == null) {
        logE('Entry not found: $entryId');
        return false;
      }

      if (entry.isLocked) {
        throw Exception("Entry day has ended. No further edits allowed.");
      }

      final attachmentToDelete = entry.attachments?.firstWhere(
        (a) => a.url == attachmentId,
        orElse: () => DiaryAttachment(type: '', url: ''),
      );

      if (attachmentToDelete == null || attachmentToDelete.url.isEmpty) {
        logW('Attachment not found: $attachmentId');
        return false;
      }

      try {
        await _mediaService.deleteSingle(
          mediaUrl: attachmentToDelete.url,
          bucket: MediaBucket.diaryMedia,
        );
      } catch (e) {
        logW('⚠️ Error deleting from storage: $e');
      }

      final updatedAttachments =
          entry.attachments?.where((a) => a.url != attachmentId).toList() ?? [];

      await updateEntry(entryId: entryId, attachments: updatedAttachments);

      return true;
    } catch (e, stackTrace) {
      logE(
        '❌ Error removing media from entry',
        error: e,
        stackTrace: stackTrace,
      );
      ErrorHandler.handleError(e, stackTrace, 'Remove media from entry');
      return false;
    }
  }

  // === SECTION ===
  // 🤖 UPDATE AI SUMMARY
  // === SECTION ===

  Future<bool> updateAISummary({
    required String entryId,
    required String summary,
  }) async {
    try {
      logD('🤖 Updating AI summary for entry: $entryId');

      final entry = await getEntryById(entryId);
      if (entry == null) return false;

      final updatedInsights =
          entry.insights?.copyWith(summary: summary) ??
          DiaryInsights(summary: summary);

      await _powerSync.update(_tableName, {
        'insights': jsonEncode(updatedInsights.toJson()),
      }, entryId);

      logI('✅ AI summary updated for entry: $entryId');
      return true;
    } catch (e, stackTrace) {
      logE('❌ Error updating AI summary', error: e, stackTrace: stackTrace);
      ErrorHandler.handleError(e, stackTrace, 'Update AI summary');
      return false;
    }
  }

  // === SECTION ===
  // 🤖 UPDATE SENTIMENT SCORE
  // === SECTION ===

  Future<bool> updateSentimentScore({
    required String entryId,
    required double score,
  }) async {
    try {
      logI('🤖 Updating sentiment score for entry: $entryId to $score');

      final entry = await getEntryById(entryId);
      if (entry == null) return false;

      final currentMeta =
          entry.metadata ?? DiaryMetadata(wordCount: 0, hasAttachments: false);
      final updatedMeta = currentMeta.copyWith(sentimentScore: score);

      final updatedModel = entry.copyWith(metadata: updatedMeta);
      final recalculated = updatedModel.recalculateRewards();

      await _powerSync.update(_tableName, {
        'metadata': recalculated.metadata != null
            ? jsonEncode(recalculated.metadata!.toJson())
            : null,
        'updated_at': recalculated.updatedAt.toIso8601String(),
      }, entryId);

      logI(
        '✅ Sentiment score updated and points recalculated for entry: $entryId',
      );
      return true;
    } catch (e, stackTrace) {
      logE(
        '❌ Error updating sentiment score',
        error: e,
        stackTrace: stackTrace,
      );
      ErrorHandler.handleError(e, stackTrace, 'Update sentiment score');
      return false;
    }
  }

  // === SECTION ===
  // 🤖 UPDATE INSIGHTS
  // === SECTION ===

  Future<bool> updateInsights({
    required String entryId,
    required DiaryInsights insights,
  }) async {
    try {
      logD('🤖 Updating insights for entry: $entryId');

      final entry = await getEntryById(entryId);
      if (entry == null) return false;

      await _powerSync.update(_tableName, {
        'insights': jsonEncode(insights.toJson()),
        'updated_at': DateTime.now().toIso8601String(),
      }, entryId);

      logI('✅ Insights updated for entry: $entryId');
      return true;
    } catch (e, stackTrace) {
      logE('❌ Error updating insights', error: e, stackTrace: stackTrace);
      ErrorHandler.handleError(e, stackTrace, 'Update insights');
      return false;
    }
  }

  // === SECTION ===
  // 👤 FETCH & WATCH QUERIES
  // === SECTION ===

  DiaryEntryModel? _safeParseRow(Map<String, dynamic> row) {
    try {
      final parsed = _powerSync.parseJsonbFields(row, _jsonbColumns);
      return DiaryEntryModel.fromJson(parsed);
    } catch (e, stack) {
      logE(
        '❌ Failed to parse diary entry row ID ${row['id']}: $e',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }

  Future<List<DiaryEntryModel>> getUserEntries(
    String userId, {
    int limit = 100,
  }) async {
    try {
      return await getAllEntries(
        userId: userId,
        limit: limit,
        orderBy: 'entry_date',
        ascending: false,
      );
    } catch (e, stackTrace) {
      logE('❌ Error fetching user entries', error: e, stackTrace: stackTrace);
      return [];
    }
  }

  Stream<List<DiaryEntryModel>> watchUserEntries(
    String userId, {
    int limit = 100,
  }) {
    logD('👁️ Watching entries for user: $userId');
    return _powerSync
        .watchQuery(
          '''
          SELECT * FROM $_tableName
          WHERE user_id = ?
          AND id NOT IN (
            SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
          )
          ORDER BY entry_date DESC LIMIT ?
          ''',
          parameters: [userId, _tableName, limit],
        )
        .map((results) {
          return results
              .map(_safeParseRow)
              .whereType<DiaryEntryModel>()
              .toList();
        });
  }

  Future<DiaryEntryModel?> getEntryByDate({
    required String userId,
    required DateTime date,
  }) async {
    try {
      final dateStr = date.toIso8601String().split('T')[0];
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND entry_date = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        ''',
        parameters: [userId, dateStr, _tableName],
      );

      if (results.isEmpty) return null;

      return _safeParseRow(results.first);
    } catch (e, stackTrace) {
      logE('❌ Error fetching entry by date', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  Future<DiaryEntryModel?> getEntryById(String entryId) async {
    try {
      final excluded = await _powerSync.executeQuery(
        'SELECT 1 FROM local_sync_exclusions WHERE excluded_id = ? AND table_name = ?',
        parameters: [entryId, _tableName],
      );
      if (excluded.isNotEmpty) {
        logI('🚫 Diary entry $entryId is excluded locally');
        return null;
      }

      final results = await _powerSync.getById(_tableName, entryId);
      if (results != null) {
        return _safeParseRow(results);
      }

      logI('⚠️ Diary entry not found locally: $entryId. Trying Supabase...');
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      final supabase = _trySupabase;
      if (hasInternet && supabase != null) {
        try {
          final response = await supabase
              .from(_tableName)
              .select()
              .eq('id', entryId)
              .maybeSingle();
          if (response != null) {
            return DiaryEntryModel.fromJson(response);
          }
        } catch (e) {
          logI('Supabase fallback error: $e');
        }
      }
      return null;
    } catch (e, stackTrace) {
      logE('❌ Error fetching entry by ID', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  Future<List<DiaryEntryModel>> getAllEntries({
    required String userId,
    int limit = 50,
    int offset = 0,
    String orderBy = 'entry_date',
    bool ascending = false,
  }) async {
    try {
      const allowedOrderColumns = {
        'entry_date',
        'created_at',
        'updated_at',
        'title',
      };
      final safeOrderBy = allowedOrderColumns.contains(orderBy)
          ? orderBy
          : 'entry_date';
      final safeLimit = limit.clamp(1, 500);
      final safeOffset = offset < 0 ? 0 : offset;

      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        ORDER BY $safeOrderBy ${ascending ? "ASC" : "DESC"}
        LIMIT ? OFFSET ?
        ''',
        parameters: [userId, _tableName, safeLimit, safeOffset],
      );

      return results.map(_safeParseRow).whereType<DiaryEntryModel>().toList();
    } catch (e, stackTrace) {
      logE('❌ Error fetching all entries', error: e, stackTrace: stackTrace);
      return [];
    }
  }

  Future<List<DiaryEntryModel>> getEntriesByDateRange({
    required String userId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      final startStr = startDate.toIso8601String().split('T')[0];
      final endStr = endDate.toIso8601String().split('T')[0];

      final results = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE user_id = ? AND entry_date >= ? AND entry_date <= ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?) ORDER BY entry_date DESC',
        parameters: [userId, startStr, endStr, _tableName],
      );

      return results.map(_safeParseRow).whereType<DiaryEntryModel>().toList();
    } catch (e, stackTrace) {
      logE(
        '❌ Error fetching entries by date range',
        error: e,
        stackTrace: stackTrace,
      );
      return [];
    }
  }

  Future<List<DiaryEntryModel>> searchEntries({
    required String userId,
    required String query,
    int limit = 20,
  }) async {
    try {
      final results = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE user_id = ? AND (title LIKE ? OR content LIKE ?) AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?) ORDER BY entry_date DESC LIMIT ?',
        parameters: [userId, '%$query%', '%$query%', _tableName, limit],
      );

      return results.map(_safeParseRow).whereType<DiaryEntryModel>().toList();
    } catch (e, stackTrace) {
      logE('❌ Error searching entries', error: e, stackTrace: stackTrace);
      return [];
    }
  }

  Future<bool> toggleFavorite(String entryId, bool isFavorite) async {
    try {
      final entry = await getEntryById(entryId);
      if (entry == null) return false;

      final newSettings =
          (entry.settings ??
                  DiarySettings(
                    isFavorite: false,
                    isPinned: false,
                    isPrivate: true,
                  ))
              .copyWith(isFavorite: isFavorite);

      await _powerSync.update(_tableName, {
        'settings': jsonEncode(newSettings.toJson()),
      }, entryId);
      return true;
    } catch (e, stackTrace) {
      logE('❌ Error toggling favorite', error: e, stackTrace: stackTrace);
      return false;
    }
  }

  Future<bool> togglePinned(String entryId, bool isPinned) async {
    try {
      final entry = await getEntryById(entryId);
      if (entry == null) return false;

      final newSettings =
          (entry.settings ??
                  DiarySettings(
                    isFavorite: false,
                    isPinned: false,
                    isPrivate: true,
                  ))
              .copyWith(isPinned: isPinned);

      await _powerSync.update(_tableName, {
        'settings': jsonEncode(newSettings.toJson()),
      }, entryId);
      return true;
    } catch (e, stackTrace) {
      logE('❌ Error toggling pinned', error: e, stackTrace: stackTrace);
      return false;
    }
  }

  Future<bool> togglePrivate(String entryId, bool isPrivate) async {
    try {
      final entry = await getEntryById(entryId);
      if (entry == null) return false;

      final newSettings =
          (entry.settings ??
                  DiarySettings(
                    isFavorite: false,
                    isPinned: false,
                    isPrivate: true,
                  ))
              .copyWith(isPrivate: isPrivate);

      await _powerSync.update(_tableName, {
        'settings': jsonEncode(newSettings.toJson()),
      }, entryId);
      return true;
    } catch (e, stackTrace) {
      logE('❌ Error toggling private', error: e, stackTrace: stackTrace);
      return false;
    }
  }

  Future<List<DiaryEntryModel>> getFavoriteEntries({
    required String userId,
    int limit = 20,
  }) async {
    try {
      final results = await _powerSync.executeQuery(
        "SELECT * FROM $_tableName WHERE user_id = ? AND json_extract(settings, '\$.is_favorite') = 1 AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?) ORDER BY entry_date DESC LIMIT ?",
        parameters: [userId, _tableName, limit],
      );

      return results.map(_safeParseRow).whereType<DiaryEntryModel>().toList();
    } catch (e, stackTrace) {
      logE(
        '❌ Error fetching favorite entries',
        error: e,
        stackTrace: stackTrace,
      );
      return [];
    }
  }

  Future<List<DiaryEntryModel>> getPinnedEntries({
    required String userId,
  }) async {
    try {
      final results = await _powerSync.executeQuery(
        "SELECT * FROM $_tableName WHERE user_id = ? AND json_extract(settings, '\$.is_pinned') = 1 AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?) ORDER BY entry_date DESC",
        parameters: [userId, _tableName],
      );

      return results.map(_safeParseRow).whereType<DiaryEntryModel>().toList();
    } catch (e, stackTrace) {
      logE('❌ Error fetching pinned entries', error: e, stackTrace: stackTrace);
      return [];
    }
  }

  Future<List<DiaryEntryModel>> getEntriesByMood({
    required String userId,
    required String moodLabel,
    int limit = 20,
  }) async {
    try {
      final results = await _powerSync.executeQuery(
        "SELECT * FROM $_tableName WHERE user_id = ? AND json_extract(mood, '\$.label') = ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?) ORDER BY entry_date DESC LIMIT ?",
        parameters: [userId, moodLabel, _tableName, limit],
      );

      return results.map(_safeParseRow).whereType<DiaryEntryModel>().toList();
    } catch (e, stackTrace) {
      logE(
        '❌ Error fetching entries by mood',
        error: e,
        stackTrace: stackTrace,
      );
      return [];
    }
  }

  Future<Map<String, dynamic>?> getEntryWithContext(String entryId) async {
    try {
      final entry = await getEntryById(entryId);
      if (entry == null) return null;

      final recentEntries = await getAllEntries(
        userId: entry.userId,
        limit: 10,
        orderBy: 'entry_date',
        ascending: false,
      );

      return {
        'entry': entry,
        'recent_entries': recentEntries,
        'mood_stats': await getMoodStatistics(userId: entry.userId),
      };
    } catch (e, stackTrace) {
      logE(
        '❌ Error fetching entry with context',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<Map<String, dynamic>> getMoodStatistics({
    required String userId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      String sql =
          'SELECT mood, entry_date FROM $_tableName WHERE user_id = ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)';
      final params = <dynamic>[userId, _tableName];

      if (startDate != null) {
        sql += ' AND entry_date >= ?';
        params.add(startDate.toIso8601String().split('T')[0]);
      }

      if (endDate != null) {
        sql += ' AND entry_date <= ?';
        params.add(endDate.toIso8601String().split('T')[0]);
      }

      final results = await _powerSync.executeQuery(sql, parameters: params);

      final Map<String, int> moodCounts = {};
      int totalEntries = 0;
      double totalRating = 0;

      for (var row in results) {
        Map<String, dynamic>? mood;
        if (row['mood'] is String) {
          try {
            mood = jsonDecode(row['mood'] as String);
          } catch (_) {}
        } else if (row['mood'] is Map) {
          mood = row['mood'] as Map<String, dynamic>;
        }

        if (mood != null) {
          final label = mood['label'] as String?;
          final rating = mood['rating'] as num?;

          if (label != null) {
            moodCounts[label] = (moodCounts[label] ?? 0) + 1;
          }

          if (rating != null) {
            totalRating += rating.toDouble();
            totalEntries++;
          }
        }
      }

      String? mostCommonMood;
      if (moodCounts.isNotEmpty) {
        mostCommonMood = moodCounts.entries
            .reduce((a, b) => a.value > b.value ? a : b)
            .key;
      }

      final averageRating = totalEntries > 0 ? totalRating / totalEntries : 0.0;

      return {
        'totalEntries': totalEntries,
        'averageRating': averageRating,
        'mostCommonMood': mostCommonMood,
        'moodCounts': moodCounts,
      };
    } catch (e, stackTrace) {
      logE(
        '❌ Error calculating mood statistics',
        error: e,
        stackTrace: stackTrace,
      );
      return {};
    }
  }

  // === SECTION ===
  // 🗑️ DELETE ENTRY
  // === SECTION ===

  Future<bool> deleteEntry(String entryId) async {
    try {
      logW('🗑️ Deleting diary entry: $entryId');

      final entry = await getEntryById(entryId);

      // 1. Write tombstone to local_sync_exclusions table
      try {
        await _powerSync.execute(
          'INSERT OR REPLACE INTO local_sync_exclusions (excluded_id, table_name, created_at) VALUES (?, ?, ?)',
          [entryId, _tableName, DateTime.now().toIso8601String()],
        );
      } catch (e) {
        logW('Could not write to local_sync_exclusions: $e');
      }

      // 2. Attached Storage Media deletion
      if (entry != null && entry.attachments != null) {
        for (final attachment in entry.attachments!) {
          try {
            await _mediaService.deleteSingle(
              mediaUrl: attachment.url,
              bucket: MediaBucket.diaryMedia,
            );
          } catch (e) {
            logW(
              '⚠️ Failed to delete media from storage during entry deletion: $e',
            );
          }
        }
      }

      // 3. Supabase Cloud cascade deletion (diary_entries, posts, chat_messages)
      final supabase = _trySupabase;
      if (supabase != null) {
        try {
          await supabase.from('posts').delete().eq('source_id', entryId);
          await supabase
              .from('chat_messages')
              .delete()
              .eq('shared_content_id', entryId);
          await supabase.from(_tableName).delete().eq('id', entryId);
        } catch (e) {
          logW('Supabase cloud delete failed (might be offline): $e');
        }
      }

      // 4. Local PowerSync cascade deletion
      await _powerSync.execute('DELETE FROM posts WHERE source_id = ?', [
        entryId,
      ]);
      await _powerSync.execute(
        'DELETE FROM chat_messages WHERE shared_content_id = ?',
        [entryId],
      );

      await _powerSync.execute('DELETE FROM $_tableName WHERE id = ?', [
        entryId,
      ]);

      logI('✅ Diary entry deleted: $entryId');
      return true;
    } catch (e, stackTrace) {
      logE('❌ Error deleting diary entry', error: e, stackTrace: stackTrace);
      ErrorHandler.handleError(e, stackTrace, 'Delete diary entry');
      return false;
    }
  }

  Future<void> clearAllEntries() async {
    try {
      logW('🧹 Clearing all diary entries...');
      await _powerSync.execute('DELETE FROM $_tableName');
      logI('✅ All diary entries cleared');
    } catch (e, stackTrace) {
      logE('❌ Error clearing all entries', error: e, stackTrace: stackTrace);
    }
  }

  // === SECTION ===
  // 🛠️ PRIVATE UTILITIES
  // === SECTION ===

  Future<int> _getNextEntryNumber(String userId) async {
    try {
      final result = await _powerSync.executeQuery(
        'SELECT COUNT(*) as count FROM $_tableName WHERE user_id = ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)',
        parameters: [userId, _tableName],
      );
      if (result.isEmpty) return 1;
      final raw = result.first['count'];
      final count =
          (raw as num?)?.toInt() ?? int.tryParse(raw?.toString() ?? '') ?? 0;
      return count + 1;
    } catch (e) {
      logW('Error getting next entry number: $e');
      return 1;
    }
  }

  Future<double> _calculateConsistencyScore(
    String userId,
    int currentEntriesCount,
  ) async {
    try {
      final firstEntryResult = await _powerSync.executeQuery(
        'SELECT entry_date FROM $_tableName WHERE user_id = ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?) ORDER BY entry_date ASC LIMIT 1',
        parameters: [userId, _tableName],
      );

      if (firstEntryResult.isEmpty) return 100.0;

      final dateStr = firstEntryResult.first['entry_date']?.toString();
      if (dateStr == null) return 100.0;

      final firstDate = DateTime.tryParse(dateStr);
      if (firstDate == null) return 100.0;

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final totalDays =
          today
              .difference(
                DateTime(firstDate.year, firstDate.month, firstDate.day),
              )
              .inDays +
          1;

      if (totalDays <= 0) return 100.0;

      return (currentEntriesCount / totalDays * 100).clamp(0.0, 100.0);
    } catch (e) {
      logW('⚠️ Error calculating consistency score: $e');
      return 100.0;
    }
  }

  String _detectMediaTypeFromFile(File file) {
    final ext = file.path.split('.').last.toLowerCase();
    if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'].contains(ext)) {
      return 'image';
    }
    if (['mp4', 'mov', 'avi', 'mkv', 'webm'].contains(ext)) {
      return 'video';
    }
    if (['mp3', 'wav', 'aac', 'm4a', 'flac'].contains(ext)) {
      return 'audio';
    }
    return 'document';
  }
}
