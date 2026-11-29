// FILE: lib/features/personal/bucket_model/providers/bucket_provider.dart
//
// NEW PLAN — May 2026
// ─────────────────────────────────────────────────────────────────────────────
// Key responsibilities:
//   • Expose bucket list + CRUD to the UI.
//   • Enforce lock rules (no mutation on locked buckets except post/share).
//   • Run a periodic due_date finalisation check (every app resume / load).
//   • Trigger AI summary + full insights enrichment on first-time completion.
//   • Provide granular checklist operations with optimistic UI updates.
//   • Three-level AI insight pipeline:
//       L1 → Feedback Insights  (per feedback, async after submission)
//       L2 → Item Insights      (per checklist item, async after toggle/done)
//       L3 → Bucket Insights    (goal-level, async after completion/finalise)
// ─────────────────────────────────────────────────────────────────────────────
import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/ai_services/features/personal/bucket_ai_service.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';

class BucketProvider extends ChangeNotifier {
  final BucketRepository _repository;
  final BucketAiService _aiService;
  final BucketNotificationService _notificationService;

  BucketProvider({
    BucketRepository? repository,
    BucketAiService? aiService,
    BucketNotificationService? notificationService,
  }) : _repository = repository ?? BucketRepository(),
       _aiService = aiService ?? BucketAiService(),
       _notificationService =
           notificationService ?? BucketNotificationService();

  List<BucketModel> _buckets = [];
  bool _isLoading = false;
  bool _isDisposed = false;
  String? _error;
  String? _userId;
  StreamSubscription<List<BucketModel>>? _bucketsSubscription;

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  // ── Insight Loading States ──────────────────────────────────────────────
  final Set<String> _loadingInsights = {};
  final Set<String> _loadingItemInsights = {};
  final Set<String> _loadingFeedbackInsights = {};

  // ── Pagination ──────────────────────────────────────────────────────────
  int _offset = 0;
  bool _hasMore = true;
  static const int _pageSize = 20;

  // ─────────────────────────────────────────────────────────────────────────
  // GETTERS
  // ─────────────────────────────────────────────────────────────────────────

  List<BucketModel> get buckets => List.unmodifiable(_buckets);
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasMore => _hasMore;

  // ── Counts ──────────────────────────────────────────────────────────────
  int get totalBuckets => _buckets.length;
  int get completedCount => _buckets.where((b) => b.isCompleted).length;
  int get missedCount => _buckets.where((b) => b.isMissed).length;
  int get activeBuckets => _buckets.where((b) => !b.isLocked).length;

  // ── Filtered Lists ──────────────────────────────────────────────────────
  List<BucketModel> get activeBucketList =>
      _buckets.where((b) => !b.isLocked).toList();
  List<BucketModel> get completedBucketList =>
      _buckets.where((b) => b.isCompleted).toList();
  List<BucketModel> get missedBucketList =>
      _buckets.where((b) => b.isMissed).toList();

  // ── Stats ───────────────────────────────────────────────────────────────
  double get averageProgress {
    if (_buckets.isEmpty) return 0.0;
    return _buckets.fold(0.0, (sum, b) => sum + b.metadata.progress) /
        _buckets.length;
  }

  double get totalPointsEarned =>
      _buckets.fold(0.0, (sum, b) => sum + b.metadata.netTotalPoints);

  double get overallCompletionRate {
    if (_buckets.isEmpty) return 0.0;
    return completedCount / _buckets.length * 100;
  }

  // ── Insight Loading States ──────────────────────────────────────────────
  bool isBucketInsightsLoading(String bucketId) =>
      _loadingInsights.contains(bucketId);
  bool isItemInsightsLoading(String itemId) =>
      _loadingItemInsights.contains(itemId);
  bool isFeedbackInsightsLoading(String feedbackId) =>
      _loadingFeedbackInsights.contains(feedbackId);

  // ── Finders ─────────────────────────────────────────────────────────────
  BucketModel? getById(String bucketId) {
    try {
      return _buckets.firstWhere((b) => b.id == bucketId);
    } catch (_) {
      return null;
    }
  }

  ChecklistItem? getItemById(String bucketId, String itemId) {
    try {
      return getById(bucketId)?.checklist.firstWhere((i) => i.id == itemId);
    } catch (_) {
      return null;
    }
  }

  ChecklistFeedback? getFeedbackById(
    String bucketId,
    String itemId,
    String feedbackId,
  ) {
    try {
      return getItemById(
        bucketId,
        itemId,
      )?.feedbacks.firstWhere((f) => f.id == feedbackId);
    } catch (_) {
      return null;
    }
  }

  bool isBucketLocked(String bucketId) => getById(bucketId)?.isLocked ?? false;

  // ─────────────────────────────────────────────────────────────────────────
  // LOAD
  // ─────────────────────────────────────────────────────────────────────────

  List<BucketModel> _deduplicateBuckets(List<BucketModel> list) {
    final Map<String, BucketModel> uniqueMap = {};
    for (final bucket in list) {
      final key = bucket.id;
      if (key.isNotEmpty) {
        uniqueMap[key] = bucket;
      }
    }
    return uniqueMap.values.toList();
  }

  void clear() {
    _bucketsSubscription?.cancel();
    _bucketsSubscription = null;
    _buckets.clear();
    _loadingInsights.clear();
    _loadingItemInsights.clear();
    _loadingFeedbackInsights.clear();
    _userId = null;
    _offset = 0;
    _hasMore = true;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  void updateAuth(AuthProvider auth) {
    final isAuthenticated = auth.isAuthenticated;
    String? fallbackAuthId;
    try {
      fallbackAuthId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      fallbackAuthId = null;
    }
    final newUserId = auth.currentUser?.id ?? fallbackAuthId;

    if (!isAuthenticated || newUserId == null) {
      if (_userId != null) {
        clear();
      }
      return;
    }

    if (_userId != null && _userId != newUserId) {
      clear();
      loadBuckets(newUserId);
    } else if (_userId == null || _bucketsSubscription == null) {
      loadBuckets(newUserId);
    }
  }

  /// Loads buckets for [userId]; attaches a live PowerSync stream when [refresh]
  /// is true, or appends the next page when paginating offline.
  Future<void> loadBuckets(String userId, {bool refresh = true}) async {
    _userId = userId;
    if (refresh) {
      _offset = 0;
      _hasMore = false; // Live stream returns full user dataset (limit 1000)
      _setLoading(true);
      await _bucketsSubscription?.cancel();
      _bucketsSubscription = _repository
          .watchUserBuckets(userId)
          .listen(
            (buckets) {
              _buckets = _deduplicateBuckets(buckets);
              _offset = _buckets.length;
              _error = null;
              _setLoading(false);
              notifyListeners();
              // Keep background finalisation pass
              _runFinalisationPass(userId);
            },
            onError: (e, s) {
              logE('Bucket stream error', error: e, stackTrace: s);
              _error = 'Failed to sync buckets';
              _setLoading(false);
              notifyListeners();
            },
          );
      return;
    }

    // Legacy / manual pagination path when called with refresh = false
    try {
      if (!_hasMore || _isLoading) return;
      _isLoading = true;

      logI('Loading buckets for $userId (offset: $_offset)');

      final List<BucketModel> fetched = await _repository.getUserBuckets(
        userId,
        limit: _pageSize,
        offset: _offset,
      );

      _buckets = _deduplicateBuckets([..._buckets, ...fetched]);
      _hasMore = fetched.length >= _pageSize;
      _offset += fetched.length;
      _error = null;

      logI('Loaded ${fetched.length} buckets. Total: ${_buckets.length}');

      // Background finalisation — non-blocking
      _runFinalisationPass(userId);
    } catch (e, s) {
      logE('Error loading buckets', error: e, stackTrace: s);
      _error = 'Failed to load buckets';
      AppSnackbar.error('Failed to load buckets');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreBuckets() async {
    if (_userId != null) await loadBuckets(_userId!, refresh: false);
  }

  Future<BucketModel?> refreshBucket(String bucketId) async {
    try {
      final fresh = await _repository.getBucket(bucketId);
      if (fresh != null) _patchInMemory(fresh);
      return fresh;
    } catch (e, s) {
      logE('Error refreshing bucket $bucketId', error: e, stackTrace: s);
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FINALISATION PASS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _runFinalisationPass(String userId) async {
    try {
      final pending = await _repository.getPendingFinalisationBuckets(userId);
      if (pending.isEmpty) return;

      logI('Finalisation: ${pending.length} bucket(s) to finalise');

      for (final bucket in pending) {
        final finalised = await _repository.finaliseBucket(bucket.id);
        if (finalised != null) {
          _patchInMemory(finalised);
        }
      }
    } catch (e, s) {
      logE('Finalisation pass error', error: e, stackTrace: s);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CRUD
  // ─────────────────────────────────────────────────────────────────────────

  Future<BucketModel?> createBucket(BucketModel bucket) async {
    try {
      // Optimistic update
      _buckets.insert(0, bucket);
      notifyListeners();

      final created = await _repository.createBucket(bucket);
      if (created == null) {
        // Rollback
        _buckets.remove(bucket);
        notifyListeners();
        return null;
      }

      final idx = _buckets.indexOf(bucket);
      if (idx != -1) {
        _buckets[idx] = created;
      } else {
        _buckets.insert(0, created);
      }
      notifyListeners();

      // Initial AI summary & local notification schedule
      _generateAISummaryAsync(created);
      unawaited(_notificationService.scheduleNotificationsForBucket(created));

      return created;
    } catch (e, s) {
      logE('Error creating bucket', error: e, stackTrace: s);
      // Rollback
      _buckets.remove(bucket);
      notifyListeners();
      return null;
    }
  }

  /// General update. Blocked on locked buckets unless [isSocialAction] = true.
  Future<bool> updateBucket(
    BucketModel bucket, {
    bool isSocialAction = false,
  }) async {
    try {
      final existing = getById(bucket.id) ?? bucket;

      if (existing.isLocked && !isSocialAction) {
        AppSnackbar.warning('Bucket is locked. No further updates allowed.');
        return false;
      }

      final oldMedia = existing.details.mediaUrl;
      final newMedia = bucket.details.mediaUrl;
      final toDelete = oldMedia.where((m) => !newMedia.contains(m)).toList();

      BucketModel updated;
      try {
        updated = bucket.recalculateRewards();
      } catch (e, s) {
        logE('recalculateRewards failed', error: e, stackTrace: s);
        AppSnackbar.error('Calculation error. Please try again.');
        return false;
      }

      // Optimistic update (0ms latency)
      final previousBucket = existing;
      _patchInMemory(updated);

      final wasCompleted = existing.isCompleted;
      final success = await _repository.updateBucket(updated);
      if (!success) {
        // Rollback before touching media files
        _patchInMemory(previousBucket);
        return false;
      }

      // Delete removed storage media only AFTER DB persistence succeeds
      if (toDelete.isNotEmpty) {
        unawaited(
          Future(() async {
            for (final media in toDelete) {
              if (media.isNotEmpty) {
                try {
                  await UniversalMediaService().deleteSingle(
                    mediaUrl: media,
                    bucket: MediaBucket.bucketMedia,
                  );
                  logI('🗑️ Deleted old media: $media');
                } catch (_) {}
              }
            }
          }),
        );
      }

      // Reschedule local notifications for updated timeline/status
      unawaited(_notificationService.scheduleNotificationsForBucket(updated));

      // On first completion: fire all AI pipelines
      if (updated.isCompleted && !wasCompleted) {
        _generateAISummaryAsync(updated);
        _triggerBucketInsightsAsync(updated.id, trigger: 'first_completion');
      }

      return true;
    } catch (e, s) {
      logE('Error updating bucket', error: e, stackTrace: s);
      return false;
    }
  }

  /// Explicitly finalises and evaluates the bucket (e.g. from options menu or auto-timer)
  Future<BucketModel?> finaliseBucket(String bucketId) async {
    try {
      final finalised = await _repository.finaliseBucket(bucketId);
      if (finalised != null) {
        _patchInMemory(finalised);
        notifyListeners();
      }
      return finalised;
    } catch (e, s) {
      logE('Error finalising bucket $bucketId', error: e, stackTrace: s);
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CHECKLIST OPERATIONS
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> toggleChecklistItem(String bucketId, String itemId) async {
    if (_guardLocked(bucketId)) return false;
    try {
      // Optimistic update
      final bucket = getById(bucketId);
      if (bucket != null) {
        final optimistic = bucket.copyWith(
          checklist: bucket.checklist.map((i) {
            if (i.id != itemId) return i;
            return i.copyWith(done: !i.done);
          }).toList(),
        );
        _patchInMemory(optimistic);
      }

      final updated = await _repository.toggleChecklistItem(
        bucketId: bucketId,
        itemId: itemId,
      );

      if (updated != null) {
        _patchInMemory(updated);
        return true;
      }

      // Revert optimistic on failure
      if (bucket != null) _patchInMemory(bucket);
      return false;
    } catch (e, s) {
      logE('Error toggling item', error: e, stackTrace: s);
      AppSnackbar.error('Failed to update item');
      // Revert
      final original = await _repository.getBucket(bucketId);
      if (original != null) _patchInMemory(original);
      return false;
    }
  }

  /// Explicitly completes a checklist item, triggering single-run AI evaluation & item insights.
  Future<bool> completeChecklistItem({
    required String bucketId,
    required String itemId,
    String? text,
    List<ChecklistFeedbackMedia>? mediaUrls,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
  }) async {
    if (_guardLocked(bucketId)) return false;
    try {
      _loadingItemInsights.add(itemId);
      notifyListeners();

      final updated = await _repository.completeChecklistItem(
        bucketId: bucketId,
        itemId: itemId,
        text: text,
        mediaUrls: mediaUrls,
        keyLearnings: keyLearnings,
        challengesFaced: challengesFaced,
      );

      if (updated != null) {
        _patchInMemory(updated);
        AppSnackbar.success('Milestone completed & verified!');
        return true;
      }
      return false;
    } catch (e, s) {
      logE('Error completing checklist item', error: e, stackTrace: s);
      AppSnackbar.error('Failed to complete task');
      return false;
    } finally {
      _loadingItemInsights.remove(itemId);
      notifyListeners();
    }
  }

  Future<bool> addChecklistItem(String bucketId, ChecklistItem item) async {
    if (_guardLocked(bucketId)) return false;
    try {
      final bucket = getById(bucketId);
      if (bucket == null) return false;
      return await updateBucket(
        bucket.copyWith(checklist: [...bucket.checklist, item]),
      );
    } catch (e, s) {
      logE('Error adding checklist item', error: e, stackTrace: s);
      return false;
    }
  }

  Future<bool> updateChecklistItem(
    String bucketId,
    String itemId,
    ChecklistItem updatedItem,
  ) async {
    if (_guardLocked(bucketId)) return false;
    try {
      final bucket = getById(bucketId);
      if (bucket == null) return false;
      final newChecklist = bucket.checklist
          .map((i) => i.id == itemId ? updatedItem : i)
          .toList();
      return await updateBucket(bucket.copyWith(checklist: newChecklist));
    } catch (e, s) {
      logE('Error updating checklist item', error: e, stackTrace: s);
      return false;
    }
  }

  Future<bool> deleteChecklistItem(String bucketId, String itemId) async {
    if (_guardLocked(bucketId)) return false;
    try {
      final bucket = getById(bucketId);
      if (bucket == null) return false;
      final newChecklist = bucket.checklist
          .where((i) => i.id != itemId)
          .toList();
      return await updateBucket(bucket.copyWith(checklist: newChecklist));
    } catch (e, s) {
      logE('Error deleting checklist item', error: e, stackTrace: s);
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FEEDBACK OPERATIONS
  // ─────────────────────────────────────────────────────────────────────────

  /// Add feedback to a checklist item.
  ///
  /// L1 (Feedback Insights) fires asynchronously in repository ONLY if item is completed.
  Future<bool> addFeedbackToItem({
    required String bucketId,
    required String itemId,
    required ChecklistFeedback feedback,
    bool markItemCompleted = false,
  }) async {
    if (_guardLocked(bucketId)) return false;
    try {
      if (markItemCompleted) {
        _loadingFeedbackInsights.add(feedback.id);
        notifyListeners();
      }

      final updated = await _repository.addFeedbackToItem(
        bucketId: bucketId,
        itemId: itemId,
        feedback: feedback,
        markItemCompleted: markItemCompleted,
      );

      if (updated != null) {
        _patchInMemory(updated);
        if (markItemCompleted) {
          AppSnackbar.success(
            'Milestone completed — AI verification in progress…',
          );
        } else {
          AppSnackbar.success('Progress note saved.');
        }
        return true;
      }
      return false;
    } catch (e, s) {
      logE('Error adding feedback', error: e, stackTrace: s);
      AppSnackbar.error('Failed to add feedback');
      return false;
    } finally {
      if (markItemCompleted) {
        _loadingFeedbackInsights.remove(feedback.id);
        notifyListeners();
      }
    }
  }

  /// Update only the media URL of a specific feedback entry.
  Future<void> updateFeedbackMediaUrl({
    required String bucketId,
    required String itemId,
    required String feedbackId,
    required String mediaUrl,
    String mediaType = 'image',
  }) async {
    try {
      final bucket = getById(bucketId);
      if (bucket == null) return;

      final newChecklist = bucket.checklist.map((item) {
        if (item.id != itemId) return item;
        final newFeedbacks = item.feedbacks.map((f) {
          if (f.id != feedbackId) return f;
          return f.copyWith(
            content: f.content.copyWith(
              mediaUrls: [
                ...f.content.mediaUrls,
                ChecklistFeedbackMedia(type: mediaType, url: mediaUrl),
              ],
            ),
          );
        }).toList();
        return item.copyWith(feedbacks: newFeedbacks);
      }).toList();

      final updatedBucket = bucket.copyWith(checklist: newChecklist);
      final success = await _repository.updateBucket(updatedBucket);
      if (success) _patchInMemory(updatedBucket);
    } catch (e) {
      logE('Feedback media update failed', error: e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // AI INSIGHT PIPELINE  (Three Levels)
  // ─────────────────────────────────────────────────────────────────────────

  // ── L1: Feedback Insights ────────────────────────────────────────────────
  // Triggered by repository._verifyFeedbackWithInsightsAsync automatically.
  // No explicit trigger needed here.

  // ── L2: Item Insights ────────────────────────────────────────────────────

  /// Manual trigger: refresh item-level AI insights for a specific item.
  Future<void> refreshItemInsights(String bucketId, String itemId) async {
    await _triggerItemInsightsAsync(bucketId, itemId, trigger: 'manual');
  }

  Future<void> _triggerItemInsightsAsync(
    String bucketId,
    String itemId, {
    required String trigger,
  }) async {
    final connectivity = await Connectivity().checkConnectivity();
    final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
    if (!hasInternet && trigger != 'manual') return;

    if (_loadingItemInsights.contains(itemId)) return;
    try {
      _loadingItemInsights.add(itemId);
      notifyListeners();

      logI('L2 Item Insights [$trigger]: $itemId');

      final bucket = getById(bucketId) ?? await _repository.getBucket(bucketId);
      if (bucket == null) return;

      final item = bucket.checklist.firstWhere(
        (i) => i.id == itemId,
        orElse: () => throw Exception('Item not found'),
      );

      // B10: Only generate if itemInsights is null, unless manual refresh
      if (trigger != 'manual' && item.itemInsights != null) {
        logI('L2 Item Insights skipped: already generated for $itemId');
        return;
      }

      final result = await _aiService.generateItemInsights(
        bucket: bucket,
        item: item,
      );

      final updatedItem = item.copyWith(
        itemInsights: ItemInsights(
          completionQuality: result.completionQuality,
          totalFeedbackCount: item.feedbacks.length,
          verifiedFeedbackCount: item.feedbacks
              .where((f) => f.isAiVerified == true)
              .length,
          strengths: result.strengths,
          timeToCompletion: result.timeToCompletion,
          engagementScore: result.engagementScore,
          recommendations: result.recommendations,
        ),
      );

      final patchedChecklist = bucket.checklist
          .map((i) => i.id == itemId ? updatedItem : i)
          .toList();

      final patchedBucket = bucket.copyWith(checklist: patchedChecklist);
      await _repository.updateBucket(patchedBucket);
      _patchInMemory(patchedBucket);

      logI('✅ L2 Item Insights updated: $itemId');
    } catch (e) {
      logE('L2 Item Insights failed: $e');
    } finally {
      _loadingItemInsights.remove(itemId);
      notifyListeners();
    }
  }

  // ── L3: Bucket Insights ──────────────────────────────────────────────────

  /// Manual trigger: refresh bucket-level AI insights.
  Future<bool> generateBucketInsights(String bucketId) async {
    try {
      AppSnackbar.loading(title: 'Generating Goal Insights…');
      await _triggerBucketInsightsAsync(bucketId, trigger: 'manual');
      AppSnackbar.hideLoading();
      return true;
    } catch (e) {
      AppSnackbar.hideLoading();
      return false;
    }
  }

  Future<void> _triggerBucketInsightsAsync(
    String bucketId, {
    required String trigger,
  }) async {
    final connectivity = await Connectivity().checkConnectivity();
    final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
    if (!hasInternet && trigger != 'manual') return;

    if (_loadingInsights.contains(bucketId)) return;
    try {
      _loadingInsights.add(bucketId);
      notifyListeners();

      logI('L3 Bucket Insights [$trigger]: $bucketId');

      final bucket = getById(bucketId) ?? await _repository.getBucket(bucketId);
      if (bucket == null) return;

      final result = await _aiService.generateBucketInsights(bucket: bucket);
      if (result == null) return;

      final fresh = getById(bucketId) ?? bucket;
      final updated = fresh.copyWith(
        metadata: fresh.metadata.copyWith(
          bucketInsights: DetailedBucketInsights(
            strengths: result.strengths,
            areasForImprovement: result.areasForImprovement,
            patterns: result.patterns,
            achievementHighlights: result.achievementHighlights,
            personalGrowth: result.personalGrowth,
            recommendations: result.recommendations,
            comparisonToPeers: result.comparisonToPeers,
            milestoneSignificance: result.milestoneSignificance,
          ),
        ),
      );

      await _repository.updateBucket(updated);
      _patchInMemory(updated);

      logI('✅ L3 Bucket Insights updated: $bucketId');
    } catch (e) {
      logE('L3 Bucket Insights failed: $e');
    } finally {
      _loadingInsights.remove(bucketId);
      notifyListeners();
    }
  }

  // ── AI Summary (plan / suggestion) ──────────────────────────────────────

  Future<bool> generateAISummary(String bucketId) async {
    try {
      AppSnackbar.loading(title: 'Generating AI Summary…');

      final bucket = getById(bucketId);
      if (bucket == null) {
        AppSnackbar.hideLoading();
        return false;
      }

      final summary = await _aiService.generateBucketSummary(
        bucket: bucket,
        userId: _userId ?? bucket.userId,
      );

      AppSnackbar.hideLoading();
      if (summary == null) return false;

      final updated = bucket.copyWith(
        metadata: bucket.metadata.copyWith(
          insights: BucketInsights(
            summary: summary.summary,
            suggestion: summary.suggestion,
            plan: summary.aiPlan,
          ),
        ),
      );

      final success = await _repository.updateBucket(updated);
      if (success) _patchInMemory(updated);
      AppSnackbar.success('AI Summary refreshed!');
      return success;
    } catch (e, s) {
      AppSnackbar.hideLoading();
      logE('Error generating AI summary', error: e, stackTrace: s);
      return false;
    }
  }

  Future<void> _generateAISummaryAsync(BucketModel bucket) async {
    try {
      final summary = await _aiService.generateBucketSummary(
        bucket: bucket,
        userId: _userId ?? bucket.userId,
      );
      if (summary == null) return;

      final fresh = getById(bucket.id) ?? bucket;
      final updated = fresh.copyWith(
        metadata: fresh.metadata.copyWith(
          insights: BucketInsights(
            summary: summary.summary,
            suggestion: summary.suggestion,
            plan: summary.aiPlan,
          ),
        ),
      );

      await _repository.updateBucket(updated);
      _patchInMemory(updated);
    } catch (e) {
      logE('Async AI summary failed: ${bucket.id}', error: e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // POST & SHARE
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> postBucket({
    required String bucketId,
    String? snapshotUrl,
    String? caption,
  }) async {
    try {
      _setLoading(true);

      final postId = await _repository.postBucket(
        bucketId: bucketId,
        snapshotUrl: snapshotUrl,
        caption: caption,
      );

      if (postId == null) return false;

      final bucket = getById(bucketId);
      if (bucket == null) return false;

      final updated = bucket.copyWith(
        socialInfo: bucket.socialInfo.copyWith(
          isPosted: true,
          postId: postId,
          visibility: 'public',
          postedAt: DateTime.now(),
        ),
      );

      await _repository.updateBucket(updated);
      _patchInMemory(updated);
      AppSnackbar.success('Bucket posted successfully!');
      return true;
    } catch (e, s) {
      logE('Error posting bucket', error: e, stackTrace: s);
      AppSnackbar.error('Failed to post bucket');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> removePost(String bucketId) async {
    try {
      _setLoading(true);

      final bucket = getById(bucketId);
      if (bucket == null) throw Exception('Bucket not found');

      final postId = bucket.socialInfo.postId;
      if (postId != null && postId.isNotEmpty) {
        final success = await PostRepository().deletePost(postId);
        if (!success) {
          logE('Failed to delete post $postId');
          return false;
        }
      }

      final updated = bucket.copyWith(
        socialInfo: BucketSocialInfo(
          isPosted: false,
          visibility: bucket.socialInfo.visibility,
          postId: null,
          likesCount: 0,
          commentsCount: 0,
          sharesCount: 0,
          postedAt: null,
          postInsights: null,
        ),
      );

      await _repository.updateBucket(updated);
      _patchInMemory(updated);
      AppSnackbar.success('Post removed');
      return true;
    } catch (e, s) {
      logE('Error removing post', error: e, stackTrace: s);
      AppSnackbar.error('Failed to remove post');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> shareBucketViaChat({
    required String bucketId,
    required String chatId,
    String? messageText,
  }) async {
    if (_userId == null) return false;
    try {
      _setLoading(true);

      final bucket = getById(bucketId);
      if (bucket == null) return false;

      await ChatRepository().sendSharedContent(
        chatId: chatId,
        contentType: SharedContentType.bucketModel,
        contentId: bucketId,
        caption: messageText,
        metadata: bucket.toShareSnapshot(),
      );

      final currentSharedUsers = List<SharedWithUser>.from(
        bucket.shareInfo.shareAnalytics?.sharedWithUsers ?? [],
      );
      if (!currentSharedUsers.any((u) => u.userId == chatId)) {
        currentSharedUsers.add(
          SharedWithUser(
            userId: chatId,
            displayName: 'Chat',
            sharedAt: DateTime.now(),
          ),
        );
      }

      final updated = bucket.copyWith(
        shareInfo: bucket.shareInfo.copyWith(
          isShared: true,
          shareType: 'private',
          shareCount: bucket.shareInfo.shareCount + 1,
          lastSharedAt: DateTime.now(),
          shareAnalytics:
              (bucket.shareInfo.shareAnalytics ?? const ShareAnalytics())
                  .copyWith(sharedWithUsers: currentSharedUsers),
        ),
      );

      await _repository.updateBucket(updated);
      _patchInMemory(updated);
      AppSnackbar.success('Bucket shared successfully!');
      return true;
    } catch (e, s) {
      logE('Error sharing bucket', error: e, stackTrace: s);
      AppSnackbar.error('Failed to share bucket');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DELETE
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> deleteBucket(String bucketId) async {
    try {
      final index = _buckets.indexWhere((b) => b.id == bucketId);
      final removedBucket = index != -1 ? _buckets[index] : null;

      // Instant optimistic UI removal (0ms)
      if (index != -1) {
        _buckets.removeAt(index);
        notifyListeners();
      }

      // Delete from local/remote DB with full cascade (exclusions, storage media, Supabase cloud, notifications)
      final success = await _repository.deleteBucket(bucketId);
      if (success) {
        return true;
      }

      // Rollback on genuine DB error
      if (removedBucket != null) {
        _buckets.insert(index.clamp(0, _buckets.length), removedBucket);
        notifyListeners();
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error deleting bucket', error: e, stackTrace: stack);
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITIES
  // ─────────────────────────────────────────────────────────────────────────

  bool _guardLocked(String bucketId) {
    if (isBucketLocked(bucketId)) {
      AppSnackbar.warning('Bucket is locked. No further updates allowed.');
      return true;
    }
    return false;
  }

  void _patchInMemory(BucketModel bucket) {
    final key = bucket.id;
    if (key.isEmpty) return;
    final idx = _buckets.indexWhere((b) => (b.id) == key);
    if (idx != -1) {
      _buckets[idx] = bucket;
    } else {
      _buckets.insert(0, bucket);
    }
    _buckets = _deduplicateBuckets(_buckets);
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _bucketsSubscription?.cancel();
    _buckets.clear();
    _loadingInsights.clear();
    _loadingItemInsights.clear();
    _loadingFeedbackInsights.clear();
    super.dispose();
  }
}
