import 'dart:convert';
// ============================================================
// ?? repositories/post_view_repository.dart
// Post View Repository - View tracking & analytics operations
// Uses PowerSync for offline-first + Supabase RPC for analytics
// ============================================================

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:uuid/uuid.dart';

class PostViewRepository {
  final PowerSyncService _powerSync;
  final SupabaseClient? _injectedSupabase;
  SupabaseClient get _supabase => _injectedSupabase ?? Supabase.instance.client;

  // Local tracking state to prevent duplicate API calls
  final Map<String, ViewTrackingState> _trackingStates = {};

  PostViewRepository({PowerSyncService? powerSync, SupabaseClient? supabase})
    : _powerSync = powerSync ?? PowerSyncService(),
      _injectedSupabase = supabase;

  String? get _currentUserId =>
      _powerSync.currentUserId ?? _supabase.auth.currentUser?.id;

  // ============================================================
  // RECORD VIEW
  // ============================================================

  /// Record a view on a post (with deduplication)
  Future<RecordViewResult> recordView({
    required String postId,
    ViewSource source = ViewSource.feed,
    int? durationSeconds,
    int? viewPercent,
    bool? completed,
  }) async {
    try {
      final userId = _currentUserId;

      // Check local tracking state first
      final existingState = _trackingStates[postId];
      if (existingState != null && !existingState.shouldRecord) {
        logD('View already recorded today for $postId, skipping');
        return RecordViewResult(
          success: true,
          isNewView: false,
          action: ViewRecordAction.updated,
        );
      }

      // Determine device type and platform
      final deviceType = _getDeviceType();
      final platform = _getPlatform();

      final response = await _supabase.rpc(
        'record_view',
        params: {
          'p_post_id': postId,
          'p_user_id': userId,
          'p_view_source': source.name,
          'p_view_duration_seconds': durationSeconds,
          'p_view_percent': viewPercent,
          'p_completed': completed,
          'p_device_type': deviceType?.name,
          'p_platform': platform?.name,
        },
      );

      final result = RecordViewResult.fromJson(
        Map<String, dynamic>.from(response as Map),
      );

      // Update local tracking state
      _trackingStates[postId] = ViewTrackingState(
        postId: postId,
        isRecorded: true,
        recordedAt: DateTime.now(),
        source: source,
      );

      if (result.isNewView) {
        logI('? Recorded new view for post: $postId');
      }

      return result;
    } catch (e, stack) {
      ErrorHandler.handleError(
        e,
        stack,
        'recordView (falling back to offline loop)',
      );

      try {
        final userId = _currentUserId;
        if (userId != null) {
          final today = DateTime.now();
          final dateStr =
              '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

          await _powerSync.insert('post_views', {
            'id': const Uuid().v4(),
            'post_id': postId,
            'user_id': userId,
            'view_date': dateStr,
            'view_source': source.name,
            'view_duration_seconds': durationSeconds ?? 0,
            'view_percent': viewPercent ?? 0,
            'completed': (completed == true) ? 1 : 0,
            'clicked_cta': 0,
            'device_type': _getDeviceType()?.name,
            'platform': _getPlatform()?.name,
            'created_at': today.toIso8601String(),
            'updated_at': today.toIso8601String(),
          });
          logI(
            'Recorded VIEW offline in local PowerSync database for post: $postId',
          );
        }
      } catch (localE) {
        logE('Failed to save offline view locally', error: localE);
      }

      // Track state locally to prevent repeated failing RPCs and duplicates
      _trackingStates[postId] = ViewTrackingState(
        postId: postId,
        isRecorded: true,
        recordedAt: DateTime.now(),
        source: source,
      );

      // Return success anyway for offline support
      return RecordViewResult(
        success: true,
        isNewView: true,
        action: ViewRecordAction.recorded,
      );
    }
  }

  /// Record view with debounce (for scroll-based viewing)
  Future<void> recordViewDebounced({
    required String postId,
    ViewSource source = ViewSource.feed,
    Duration minViewTime = const Duration(seconds: 2),
  }) async {
    // Check if already tracked
    if (_trackingStates[postId]?.isRecorded == true) {
      return;
    }

    // Mark as pending
    _trackingStates[postId] = ViewTrackingState(postId: postId, source: source);

    // Wait for minimum view time
    await Future.delayed(minViewTime);

    // Check if still viewing (not scrolled away)
    if (_trackingStates[postId]?.isRecorded == false) {
      await recordView(postId: postId, source: source);
    }
  }

  /// Cancel pending view recording (user scrolled away)
  void cancelPendingView(String postId) {
    final state = _trackingStates[postId];
    if (state != null && !state.isRecorded) {
      _trackingStates.remove(postId);
    }
  }

  // ============================================================
  // VIDEO PROGRESS TRACKING
  // ============================================================

  /// Update video view progress
  Future<ViewProgressResult> updateViewProgress({
    required String postId,
    required int durationSeconds,
    required int viewPercent,
    bool completed = false,
  }) async {
    try {
      final userId = _currentUserId;
      if (userId == null) {
        throw Exception('User not authenticated');
      }

      final response = await _supabase.rpc(
        'update_view_progress',
        params: {
          'p_post_id': postId,
          'p_user_id': userId,
          'p_duration_seconds': durationSeconds,
          'p_view_percent': viewPercent,
          'p_completed': completed,
        },
      );

      final result = ViewProgressResult.fromJson(
        Map<String, dynamic>.from(response as Map),
      );

      // Update local tracking state
      final existingState = _trackingStates[postId];
      _trackingStates[postId] =
          (existingState ?? ViewTrackingState(postId: postId)).updateProgress(
            durationSeconds,
            viewPercent,
          );

      logD('Updated view progress: $postId - $viewPercent%');

      return result;
    } catch (e, stack) {
      ErrorHandler.handleError(
        e,
        stack,
        'updateViewProgress (falling back to offline loop)',
      );

      try {
        final userId = _currentUserId;
        if (userId != null) {
          final today = DateTime.now();
          final dateStr =
              '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

          await _powerSync.execute(
            'UPDATE post_views SET view_duration_seconds = MAX(view_duration_seconds, ?), view_percent = MAX(view_percent, ?), completed = ? WHERE post_id = ? AND user_id = ? AND view_date = ?',
            [
              durationSeconds,
              viewPercent,
              completed ? 1 : 0,
              postId,
              userId,
              dateStr,
            ],
          );
          logI(
            '? Updated VIEW PROGRESS offline in local PowerSync database for post: $postId',
          );
        }
      } catch (localE) {
        logE('Failed to update offline progress locally', error: localE);
      }

      return ViewProgressResult(success: false, postId: postId);
    }
  }

  /// Mark video as completed
  Future<void> markVideoCompleted(String postId, int totalDuration) async {
    await updateViewProgress(
      postId: postId,
      durationSeconds: totalDuration,
      viewPercent: 100,
      completed: true,
    );
  }

  // ============================================================
  // AD CLICK TRACKING
  // ============================================================

  /// Record ad CTA click
  Future<RecordAdClickResult> recordAdClick(String postId) async {
    try {
      final userId = _currentUserId;
      if (userId == null) {
        throw Exception('User not authenticated');
      }

      final response = await _supabase.rpc(
        'record_ad_click',
        params: {'p_post_id': postId, 'p_user_id': userId},
      );

      final result = RecordAdClickResult.fromJson(
        Map<String, dynamic>.from(response as Map),
      );

      logI('? Recorded ad click for post: $postId');

      return result;
    } catch (e, stack) {
      ErrorHandler.handleError(
        e,
        stack,
        'recordAdClick (falling back to offline loop)',
      );

      try {
        final userId = _currentUserId;
        if (userId != null) {
          final today = DateTime.now();
          final dateStr =
              '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

          await _powerSync.execute(
            'UPDATE post_views SET clicked_cta = 1 WHERE post_id = ? AND user_id = ? AND view_date = ?',
            [postId, userId, dateStr],
          );
          logI(
            '? Recorded AD CLICK offline in local PowerSync database for post: $postId',
          );

          return RecordAdClickResult(success: true, postId: postId);
        }
      } catch (localE) {
        logE('Failed to record ad click locally', error: localE);
      }

      return RecordAdClickResult(success: false, postId: postId);
    }
  }

  // ============================================================
  // POST ANALYTICS
  // ============================================================

  /// Get detailed analytics for a post (post owner only)
  Future<PostAnalytics> getPostAnalytics({
    required String postId,
    int days = 30,
  }) async {
    try {
      final userId = _currentUserId;
      if (userId == null) {
        throw Exception('User not authenticated');
      }

      final response = await _supabase.rpc(
        'get_post_analytics',
        params: {'p_post_id': postId, 'p_user_id': userId, 'p_days': days},
      );

      return PostAnalytics.fromJson(Map<String, dynamic>.from(response as Map));
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'getPostAnalytics');
      return PostAnalytics.empty(postId);
    }
  }

  /// Get basic view count (from local cache first)
  Future<int> getViewCount(String postId) async {
    try {
      final result = await _powerSync.querySingle(
        'SELECT views_count FROM posts WHERE id = ?',
        parameters: [postId],
      );

      return (result?['views_count'] as int?) ?? 0;
    } catch (e) {
      return 0;
    }
  }

  /// Stream view count with real-time updates
  Stream<int> watchViewCount(String postId) {
    return _powerSync
        .watchQuery(
          'SELECT views_count FROM posts WHERE id = ?',
          parameters: [postId],
        )
        .map((results) {
          if (results.isEmpty) return 0;
          return (results.first['views_count'] as int?) ?? 0;
        });
  }

  // ============================================================
  // PUBLIC TELEMETRY (Safe dual-perspective for viewers & community)
  // ============================================================

  /// Fetch public telemetry for post pulse, virality, and timeline
  Future<PublicPostTelemetry> getPublicPostTelemetry({
    required String postId,
    int days = 30,
  }) async {
    try {
      final response = await _supabase.rpc(
        'get_public_post_telemetry',
        params: {'p_post_id': postId, 'p_days': days},
      );

      if (response != null && response is Map) {
        return PublicPostTelemetry.fromJson(
          Map<String, dynamic>.from(response),
        );
      }
    } catch (e) {
      logW(
        'getPublicPostTelemetry RPC not yet deployed on Supabase. Using PowerSync fallback.',
      );
    }

    // Offline / Local PowerSync fallback (computed from real post_views rows)
    try {
      final row = await _powerSync.querySingle(
        'SELECT views_count, reactions_count, comments_count, shares_count FROM posts WHERE id = ?',
        parameters: [postId],
      );

      final viewStats = await _powerSync.querySingle(
        '''
        SELECT
          COUNT(*) as recorded_views,
          COUNT(DISTINCT CASE WHEN user_id IS NOT NULL THEN user_id END) as unique_views,
          SUM(CASE WHEN DATE(view_date) = DATE('now') THEN 1 ELSE 0 END) as views_today,
          SUM(CASE WHEN DATE(view_date) = DATE('now', '-1 day') THEN 1 ELSE 0 END) as views_yesterday,
          SUM(CASE WHEN DATE(view_date) >= DATE('now', '-6 days') THEN 1 ELSE 0 END) as views_7d,
          SUM(CASE WHEN DATE(view_date) >= DATE('now', ?) THEN 1 ELSE 0 END) as views_30d,
          AVG(COALESCE(view_percent, 0)) as avg_completion
        FROM post_views
        WHERE post_id = ?
        ''',
        parameters: ['-$days days', postId],
      );

      final timelineRows = await _powerSync.executeQuery(
        '''
        SELECT view_date, COUNT(*) as views
        FROM post_views
        WHERE post_id = ? AND DATE(view_date) >= DATE('now', '-6 days')
        GROUP BY view_date
        ORDER BY view_date ASC
        ''',
        parameters: [postId],
      );

      final timelineByDay = <String, int>{};
      for (final r in timelineRows) {
        final d = r['view_date']?.toString().split('T').first;
        if (d != null && d.isNotEmpty) {
          timelineByDay[d] = (r['views'] as num?)?.toInt() ?? 0;
        }
      }

      final now = DateTime.now();
      final timeline = List<PublicTimelinePoint>.generate(7, (idx) {
        final date = now.subtract(Duration(days: 6 - idx));
        final key = date.toIso8601String().split('T').first;
        return PublicTimelinePoint(date: date, views: timelineByDay[key] ?? 0);
      });

      final totalViews =
          (row?['views_count'] as num?)?.toInt() ??
          (viewStats?['recorded_views'] as num?)?.toInt() ??
          0;
      final uniqueViews = (viewStats?['unique_views'] as num?)?.toInt() ?? 0;
      final viewsToday = (viewStats?['views_today'] as num?)?.toInt() ?? 0;
      final viewsYesterday =
          (viewStats?['views_yesterday'] as num?)?.toInt() ?? 0;
      final views7d = (viewStats?['views_7d'] as num?)?.toInt() ?? 0;
      final views30d = (viewStats?['views_30d'] as num?)?.toInt() ?? totalViews;
      final avgCompletion =
          (viewStats?['avg_completion'] as num?)?.toDouble() ?? 0.0;
      final commentsCount = (row?['comments_count'] as num?)?.toInt() ?? 0;
      final sharesCount = (row?['shares_count'] as num?)?.toInt() ?? 0;

      final viralityScore =
          ((sharesCount * 4.0 + commentsCount * 2.0) / (totalViews + 10) * 100)
              .clamp(0.0, 100.0);
      final viralityTier = viralityScore >= 80
          ? ViralityTier.hyperViral
          : viralityScore >= 60
          ? ViralityTier.trending
          : viralityScore >= 35
          ? ViralityTier.rising
          : viralityScore >= 15
          ? ViralityTier.steady
          : ViralityTier.normal;

      return PublicPostTelemetry(
        postId: postId,
        totalViews: totalViews,
        uniqueViews: uniqueViews,
        viewsToday: viewsToday,
        viewsYesterday: viewsYesterday,
        views7d: views7d,
        views30d: views30d,
        velocityPerHour: viewsToday > 0 ? (viewsToday / 24.0) : 0.0,
        viralityScore: viralityScore,
        viralityTier: viralityTier,
        averageCompletionPercent: avgCompletion,
        timeline: timeline,
        generatedAt: DateTime.now(),
      );
    } catch (_) {
      return PublicPostTelemetry.empty(postId);
    }
  }

  /// Get viewers of a post (alias with PostViewerProfile)
  Future<List<PostViewerProfile>> getPostViewers({
    required String postId,
    int limit = 50,
    int offset = 0,
  }) async {
    final res = await getStoryViewers(
      storyId: postId,
      limit: limit,
      offset: offset,
    );
    return res.viewers;
  }

  // ============================================================
  // STORY VIEWERS
  // ============================================================

  /// Get story viewers (story owner only)
  Future<StoryViewersListModel> getStoryViewers({
    required String storyId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final userId = _currentUserId;
      if (userId == null) {
        throw Exception('User not authenticated');
      }

      final response = await _supabase.rpc(
        'get_story_viewers',
        params: {
          'p_post_id': storyId,
          'p_user_id': userId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );

      final list = (response as List<dynamic>?) ?? [];

      return StoryViewersListModel.fromJsonList(
        storyId,
        list,
        offset: offset,
        limit: limit,
      );
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'getStoryViewers');
      return StoryViewersListModel(storyId: storyId);
    }
  }

  /// Stream story viewers with real-time updates
  Stream<StoryViewersListModel> watchStoryViewers({
    required String storyId,
    int limit = 50,
  }) async* {
    yield await getStoryViewers(storyId: storyId, limit: limit);

    // Listen for new views
    yield* _supabase
        .from('post_views')
        .stream(primaryKey: ['id'])
        .eq('post_id', storyId)
        .order('created_at', ascending: false)
        .limit(limit)
        .asyncMap((_) => getStoryViewers(storyId: storyId, limit: limit));
  }

  // ============================================================
  // VIEW HISTORY
  // ============================================================

  /// Get user's view history
  Future<List<PostViewModel>> getViewHistory({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final userId = _currentUserId;
      if (userId == null) return [];

      final results = await _powerSync.executeQuery(
        '''
        SELECT pv.* 
        FROM post_views pv
        WHERE pv.user_id = ?
        ORDER BY pv.created_at DESC
        LIMIT ? OFFSET ?
        ''',
        parameters: [userId, limit, offset],
      );

      return results.map((r) => PostViewModel.fromJson(r)).toList();
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'getViewHistory');
      return [];
    }
  }

  /// Check if user has viewed a post today
  Future<bool> hasViewedToday(String postId) async {
    // Check local state first
    final state = _trackingStates[postId];
    if (state != null) {
      return !state.shouldRecord;
    }

    try {
      final userId = _currentUserId;
      if (userId == null) return false;

      final today = DateTime.now();
      final dateStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      final result = await _powerSync.querySingle(
        '''
        SELECT 1 FROM post_views 
        WHERE post_id = ? AND user_id = ? AND view_date = ?
        ''',
        parameters: [postId, userId, dateStr],
      );

      return result != null;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // AGGREGATE STATISTICS
  // ============================================================

  /// Get total views for all user's posts
  Future<int> getTotalViewsForUser(String userId) async {
    try {
      final result = await _powerSync.querySingle(
        '''
        SELECT SUM(views_count) as total 
        FROM posts 
        WHERE user_id = ?
        ''',
        parameters: [userId],
      );

      return (result?['total'] as int?) ?? 0;
    } catch (e) {
      return 0;
    }
  }

  /// Get views breakdown by source for user's posts
  Future<Map<ViewSource, int>> getViewsBySource({
    required String userId,
    int days = 30,
  }) async {
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT pv.view_source, COUNT(*) as count
        FROM post_views pv
        JOIN posts p ON p.id = pv.post_id
        WHERE p.user_id = ?
        AND pv.view_date >= date('now', '-$days days')
        GROUP BY pv.view_source
        ''',
        parameters: [userId],
      );

      final breakdown = <ViewSource, int>{};
      for (final row in results) {
        final source = ViewSource.tryFromString(row['view_source'] as String?);
        if (source != null) {
          breakdown[source] = (row['count'] as int?) ?? 0;
        }
      }

      return breakdown;
    } catch (e) {
      return {};
    }
  }

  /// Load comprehensive ProfileAnalyticsData for either owner or viewer perspective
  Future<ProfileAnalyticsData> getProfileAnalyticsData({
    required String userId,
    String? userName,
    int days = 30,
  }) async {
    try {
      // 1. Fetch user's content stats from posts table
      final postsQuery = await _powerSync.executeQuery(
        '''
        SELECT id, post_type, caption, views_count, reactions_count, comments_count, shares_count, saves_count, created_at, media
        FROM posts
        WHERE user_id = ?
        ORDER BY views_count DESC
        ''',
        parameters: [userId],
      );

      int totalViews = 0;
      int totalPosts = 0;
      int totalReels = 0;
      int totalStories = 0;
      int totalReactions = 0;
      int totalComments = 0;
      int totalShares = 0;
      int totalSaves = 0;
      int reelsViews = 0;
      int postsViews = 0;
      int storiesViews = 0;
      final List<TopPostSummary> topContent = [];

      for (final row in postsQuery) {
        final postType = (row['post_type'] as String? ?? 'post').toLowerCase();
        final vCount = (row['views_count'] as num?)?.toInt() ?? 0;
        final cCount = (row['comments_count'] as num?)?.toInt() ?? 0;
        final sCount = (row['shares_count'] as num?)?.toInt() ?? 0;
        final svCount = (row['saves_count'] as num?)?.toInt() ?? 0;

        int rCount = 0;
        final rawReactions = row['reactions_count'];
        if (rawReactions is int) {
          rCount = rawReactions;
        } else if (rawReactions is String && rawReactions.isNotEmpty) {
          try {
            final decoded = jsonDecode(rawReactions);
            if (decoded is Map && decoded['total'] is int) {
              rCount = decoded['total'] as int;
            } else if (decoded is int) {
              rCount = decoded;
            }
          } catch (_) {}
        }

        totalViews += vCount;
        totalComments += cCount;
        totalShares += sCount;
        totalReactions += rCount;
        totalSaves += svCount;

        if (postType == 'reel') {
          totalReels++;
          reelsViews += vCount;
        } else if (postType == 'story') {
          totalStories++;
          storiesViews += vCount;
        } else {
          totalPosts++;
          postsViews += vCount;
        }

        if (topContent.length < 5) {
          String? firstMediaUrl;
          final rawMedia = row['media'];
          if (rawMedia is String && rawMedia.isNotEmpty) {
            try {
              final parsed = jsonDecode(rawMedia);
              if (parsed is List && parsed.isNotEmpty && parsed[0] is Map) {
                firstMediaUrl = parsed[0]['url'] as String?;
              }
            } catch (_) {}
          }

          DateTime createdAt = DateTime.now();
          if (row['created_at'] != null) {
            createdAt =
                DateTime.tryParse(row['created_at'].toString()) ??
                DateTime.now();
          }

          topContent.add(
            TopPostSummary(
              postId: row['id'] as String,
              postType: postType,
              caption: row['caption'] as String? ?? '',
              viewsCount: vCount,
              reactionsCount: rCount,
              commentsCount: cCount,
              sharesCount: sCount,
              createdAt: createdAt,
              firstMediaUrl: firstMediaUrl,
            ),
          );
        }
      }

      // 2. Fetch traffic sources and real view windows from post_views
      final viewsBySource = await getViewsBySource(userId: userId, days: days);

      final windowRow = await _powerSync.querySingle(
        '''
        SELECT
          SUM(CASE WHEN DATE(pv.view_date) = DATE('now') THEN 1 ELSE 0 END) as views_today,
          SUM(CASE WHEN DATE(pv.view_date) = DATE('now', '-1 day') THEN 1 ELSE 0 END) as views_yesterday,
          SUM(CASE WHEN DATE(pv.view_date) >= DATE('now', '-6 days') THEN 1 ELSE 0 END) as views_7d,
          SUM(CASE WHEN DATE(pv.view_date) >= DATE('now', ?) THEN 1 ELSE 0 END) as views_30d
        FROM post_views pv
        JOIN posts p ON p.id = pv.post_id
        WHERE p.user_id = ?
        ''',
        parameters: ['-$days days', userId],
      );

      final timelineRows = await _powerSync.executeQuery(
        '''
        SELECT pv.view_date as view_date, COUNT(*) as views
        FROM post_views pv
        JOIN posts p ON p.id = pv.post_id
        WHERE p.user_id = ? AND DATE(pv.view_date) >= DATE('now', '-6 days')
        GROUP BY pv.view_date
        ORDER BY pv.view_date ASC
        ''',
        parameters: [userId],
      );

      final timelineByDay = <String, int>{};
      for (final r in timelineRows) {
        final d = r['view_date']?.toString().split('T').first;
        if (d != null && d.isNotEmpty) {
          timelineByDay[d] = (r['views'] as num?)?.toInt() ?? 0;
        }
      }

      final now = DateTime.now();
      final timeline = List<PublicTimelinePoint>.generate(7, (idx) {
        final date = now.subtract(Duration(days: 6 - idx));
        final key = date.toIso8601String().split('T').first;
        return PublicTimelinePoint(date: date, views: timelineByDay[key] ?? 0);
      });

      final viewsToday = (windowRow?['views_today'] as num?)?.toInt() ?? 0;
      final viewsYesterday =
          (windowRow?['views_yesterday'] as num?)?.toInt() ?? 0;
      final views7d = (windowRow?['views_7d'] as num?)?.toInt() ?? 0;
      final views30d = (windowRow?['views_30d'] as num?)?.toInt() ?? totalViews;

      // 3. Compute virality and engagement rate
      final totalEngagements =
          totalReactions + totalComments + totalShares + totalSaves;
      final avgEngagementRate = totalViews > 0
          ? ((totalEngagements / totalViews) * 100.0).clamp(0.0, 100.0)
          : 0.0;

      final viralityScore =
          ((totalShares * 3.5 + totalComments * 2.0 + totalReactions * 0.8) /
                  (totalViews + 15) *
                  100.0)
              .clamp(0.0, 100.0);
      final viralityTier = viralityScore >= 80
          ? ViralityTier.hyperViral
          : viralityScore >= 60
          ? ViralityTier.trending
          : viralityScore >= 35
          ? ViralityTier.rising
          : viralityScore >= 15
          ? ViralityTier.steady
          : ViralityTier.normal;

      return ProfileAnalyticsData(
        userId: userId,
        userName: userName ?? 'Creator',
        totalViews: totalViews,
        totalPosts: totalPosts,
        totalReels: totalReels,
        totalStories: totalStories,
        totalReactions: totalReactions,
        totalComments: totalComments,
        totalShares: totalShares,
        totalSaves: totalSaves,
        reelsViews: reelsViews,
        postsViews: postsViews,
        storiesViews: storiesViews,
        avgEngagementRate: avgEngagementRate,
        viralityScore: viralityScore,
        viralityTier: viralityTier,
        viewsToday: viewsToday,
        viewsYesterday: viewsYesterday,
        views7d: views7d,
        views30d: views30d,
        velocityPerHour: viewsToday > 0 ? (viewsToday / 24.0) : 0.0,
        viewsBySource: viewsBySource,
        viewsByDevice: const {},
        viewsTimeline: timeline,
        topContent: topContent,
        generatedAt: DateTime.now(),
      );
    } catch (e) {
      logE('Error building ProfileAnalyticsData', error: e);
      return ProfileAnalyticsData.empty(userId, userName);
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  DeviceType? _getDeviceType() {
    // Simple detection based on screen size would be done in UI
    // Here we just detect platform
    if (Platform.isIOS || Platform.isAndroid) {
      return DeviceType.mobile;
    }
    return DeviceType.desktop;
  }

  ViewPlatform? _getPlatform() {
    if (Platform.isIOS) return ViewPlatform.ios;
    if (Platform.isAndroid) return ViewPlatform.android;
    return ViewPlatform.web;
  }

  /// Clear local tracking state (e.g., on logout)
  void clearTrackingState() {
    _trackingStates.clear();
  }

  /// Get current tracking state for a post
  ViewTrackingState? getTrackingState(String postId) {
    return _trackingStates[postId];
  }
}
