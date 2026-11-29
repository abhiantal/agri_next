// ============================================================
// 📁 providers/post_view_provider.dart
// Post View Provider - State management for views & analytics
// ============================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import '../models/post_views_model.dart';
import '../repositories/post_view_repository.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';

class PostViewProvider extends ChangeNotifier {
  final PostViewRepository _repository;
  bool _isDisposed = false;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  // Analytics Cache
  final Map<String, PostAnalytics> _analyticsCache = {};

  // Viewer List Cache (Story ID -> List Model)
  final Map<String, StoryViewersListModel> _storyViewersCache = {};

  // Public Telemetry Cache (Post ID -> PublicPostTelemetry)
  final Map<String, PublicPostTelemetry> _publicTelemetryCache = {};

  // Profile Analytics Cache (UserId_Days -> ProfileAnalyticsData)
  final Map<String, ProfileAnalyticsData> _profileAnalyticsCache = {};

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  PostViewProvider({PostViewRepository? repository})
    : _repository = repository ?? PostViewRepository();

  // ============================================================
  // VIEW RECORDING
  // ============================================================

  /// Record a view (with debounce handled in UI or repo)
  Future<RecordViewResult> recordView({
    required String postId,
    ViewSource source = ViewSource.feed,
  }) async {
    try {
      return await _repository.recordView(postId: postId, source: source);
    } catch (e, stack) {
      ErrorHandler.logError(e.toString(), stack);
      // Return failed/empty result on error
      return RecordViewResult(
        success: false,
        isNewView: false,
        action: ViewRecordAction.recorded, // or none
      );
    }
  }

  /// Record view with manual debounce (if needed strictly here)
  Future<void> recordViewDebounced({
    required String postId,
    ViewSource source = ViewSource.feed,
  }) async {
    await _repository.recordViewDebounced(postId: postId, source: source);
  }

  Future<void> recordViewWithDebounce({
    required String postId,
    ViewSource source = ViewSource.feed,
  }) async {
    return recordViewDebounced(postId: postId, source: source);
  }

  /// Update video progress
  Future<void> updateVideoProgress({
    required String postId,
    required int duration,
    required int percent,
    bool completed = false,
  }) async {
    try {
      await _repository.updateViewProgress(
        postId: postId,
        durationSeconds: duration,
        viewPercent: percent,
        completed: completed,
      );
    } catch (e) {
      // Background operation, just log
      logE('Error updating video progress', error: e);
    }
  }

  /// Record ad click
  Future<void> recordAdClick(String postId) async {
    try {
      await _repository.recordAdClick(postId);
    } catch (e) {
      logE('Error recording ad click', error: e);
    }
  }

  // ============================================================
  // ANALYTICS LOADING
  // ============================================================

  /// Load stats for a post
  Future<PostAnalytics> loadAnalytics({
    required String postId,
    int days = 30,
    bool forceRefresh = false,
  }) async {
    // Return cached if available and not forcing refresh
    if (!forceRefresh && _analyticsCache.containsKey(postId)) {
      return _analyticsCache[postId]!;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final analytics = await _repository.getPostAnalytics(
        postId: postId,
        days: days,
      );
      _analyticsCache[postId] = analytics;
      return analytics;
    } catch (e) {
      _error = 'Failed to load analytics: ${e.toString()}';
      // ErrorHandler.showErrorSnackbar(_error!);
      return PostAnalytics.empty(postId); // fail gracefully
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Get cached analytics
  PostAnalytics? getCachedAnalytics(String postId) {
    return _analyticsCache[postId];
  }

  /// Clear specific cache
  void clearAnalyticsCache(String postId) {
    _analyticsCache.remove(postId);
    _publicTelemetryCache.remove(postId);
    notifyListeners();
  }

  // ============================================================
  // PUBLIC TELEMETRY (For viewers / community)
  // ============================================================

  /// Load public telemetry for viewers
  Future<PublicPostTelemetry> loadPublicTelemetry({
    required String postId,
    int days = 30,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _publicTelemetryCache.containsKey(postId)) {
      return _publicTelemetryCache[postId]!;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final telemetry = await _repository.getPublicPostTelemetry(
        postId: postId,
        days: days,
      );
      _publicTelemetryCache[postId] = telemetry;
      return telemetry;
    } catch (e) {
      _error = 'Failed to load telemetry: ${e.toString()}';
      return PublicPostTelemetry.empty(postId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Get cached public telemetry
  PublicPostTelemetry? getCachedPublicTelemetry(String postId) {
    return _publicTelemetryCache[postId];
  }

  // ============================================================
  // STORY VIEWERS
  // ============================================================

  /// Load story viewers
  Future<void> loadStoryViewers({
    required String storyId,
    bool refresh = false,
  }) async {
    if (!refresh && _storyViewersCache.containsKey(storyId)) return;

    _isLoading = true;
    notifyListeners();

    try {
      final viewers = await _repository.getStoryViewers(storyId: storyId);
      _storyViewersCache[storyId] = viewers;
    } catch (e) {
      _error = 'Failed to load viewers';
      // ErrorHandler.showErrorSnackbar(_error!);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load more viewers (pagination)
  Future<void> loadMoreStoryViewers(String storyId) async {
    final current = _storyViewersCache[storyId];
    if (current == null || !current.hasMore || _isLoading) return;

    _isLoading = true;
    notifyListeners();

    try {
      final nextBatch = await _repository.getStoryViewers(
        storyId: storyId,
        offset: current.viewers.length,
      );

      _storyViewersCache[storyId] = current.appendViewers(nextBatch.viewers);
    } catch (e) {
      _error = 'Failed to load more viewers';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  StoryViewersListModel? getStoryViewers(String storyId) {
    return _storyViewersCache[storyId];
  }

  // ============================================================
  // STREAMS
  // ============================================================

  Stream<int> watchViewCount(String postId) =>
      _repository.watchViewCount(postId);

  Stream<StoryViewersListModel> watchStoryViewers(String storyId) =>
      _repository.watchStoryViewers(storyId: storyId);

  /// Reset state
  void reset() {
    _analyticsCache.clear();
    _storyViewersCache.clear();
    _publicTelemetryCache.clear();
    _profileAnalyticsCache.clear();
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  // ============================================================
  // PROFILE & CREATOR STUDIO TELEMETRY
  // ============================================================

  /// Load profile analytics data with in-memory caching
  Future<ProfileAnalyticsData> loadProfileAnalytics({
    required String userId,
    String? userName,
    int days = 30,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '${userId}_$days';
    if (!forceRefresh && _profileAnalyticsCache.containsKey(cacheKey)) {
      return _profileAnalyticsCache[cacheKey]!;
    }

    try {
      final data = await _repository.getProfileAnalyticsData(
        userId: userId,
        userName: userName,
        days: days,
      );
      _profileAnalyticsCache[cacheKey] = data;
      notifyListeners();
      return data;
    } catch (e) {
      logE('Error loading profile analytics in provider', error: e);
      return ProfileAnalyticsData.empty(userId, userName);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    reset();
    super.dispose();
  }
}
