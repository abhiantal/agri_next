// FILE: lib/features/personal/bucket_model/repositories/bucket_repository.dart
//
// NEW PLAN — May 2026
// ─────────────────────────────────────────────────────────────────────────────
// • All mutations check isLocked before proceeding.
// • addFeedbackToItem triggers L1 AI verification + insights async.
// • toggleChecklistItem triggers L2 item insights async.
// • finaliseBucket triggers L3 bucket insights async.
// • Post/share are ALWAYS allowed even on locked buckets.
//
// AI INSIGHT PIPELINE:
//   L1 → Feedback Insights  (per feedback, after submission)
//   L2 → Item Insights      (per checklist item, after toggle/done)
//   L3 → Bucket Insights    (goal-level, after completion/finalise)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/ai_services/features/personal/bucket_ai_service.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

class BucketRepository {
  static final BucketRepository _instance = BucketRepository._internal();
  factory BucketRepository() => _instance;
  BucketRepository._internal();

  SupabaseClient? _trySupabaseClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  final _powerSync = PowerSyncService();
  final _aiService = BucketAiService();

  static const String _tableName = 'bucket_models';

  final _jsonbColumns = [
    'details',
    'checklist',
    'timeline',
    'metadata',
    'social_info',
    'share_info',
  ];

  // In-memory mutex sets to prevent duplicate concurrent AI evaluations
  final Set<String> _evaluatingFeedbackIds = {};
  final Set<String> _evaluatingItemIds = {};
  final Set<String> _evaluatingBucketIds = {};

  // ─────────────────────────────────────────────────────────────────────────
  // ATOMIC CHECKLIST ACTIONS
  // ─────────────────────────────────────────────────────────────────────────

  /// Add a feedback entry to a checklist item.
  ///
  /// Flow:
  ///   1. Guard: bucket must not be locked.
  ///   2. Append feedback (isAiVerified = null — pending).
  ///   3. If markItemCompleted is true or item already done: item.done = true.
  ///   4. Recalculate scores.
  ///   5. Persist.
  ///   6. Fire L1 AI verification + insights strictly once ONLY when item is completed.
  Future<BucketModel?> addFeedbackToItem({
    required String bucketId,
    required String itemId,
    required ChecklistFeedback feedback,
    bool markItemCompleted = false,
  }) async {
    try {
      logI(
        '📝 Adding feedback to item $itemId in bucket $bucketId (markCompleted: $markItemCompleted)',
      );

      final bucket = await getBucket(bucketId);
      if (bucket == null) throw Exception('Bucket not found: $bucketId');
      if (bucket.isLocked) {
        throw Exception('Bucket is locked — no further updates allowed.');
      }

      // Append with isAiVerified = null (pending verification)
      final pendingFeedback = feedback.copyWith(isAiVerified: null);

      final updatedChecklist = bucket.checklist.map((item) {
        if (item.id != itemId) return item;
        final shouldMarkDone = markItemCompleted || item.done;
        return item.copyWith(
          feedbacks: [...item.feedbacks, pendingFeedback],
          done: shouldMarkDone,
          date: shouldMarkDone ? (item.date ?? DateTime.now()) : item.date,
        );
      }).toList();

      final updatedBucket = bucket
          .copyWith(checklist: updatedChecklist)
          .recalculateRewards();

      final success = await updateBucket(updatedBucket);
      if (!success) return null;

      final targetItem = updatedBucket.checklist
          .where((i) => i.id == itemId)
          .firstOrNull;
      if (targetItem == null) {
        logW('⚠️ Checklist item $itemId missing after update');
        return updatedBucket;
      }

      // AI verification & Item Insights run ONLY if item is completed
      if (targetItem.done) {
        _runL1FeedbackInsightsAsync(
          bucketId: bucketId,
          itemId: itemId,
          feedbackId: pendingFeedback.id,
        );
      } else {
        logI(
          '⏸️ Item $itemId is in-progress: AI verification deferred until item completion.',
        );
      }

      // Milestone detection (25%, 50%, 75%, 100%) & Bucket AI triggers
      await _checkAndTriggerMilestones(
        previousBucket: bucket,
        updatedBucket: updatedBucket,
      );

      return updatedBucket;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Add feedback to checklist item');
      rethrow;
    }
  }

  /// Explicitly completes a checklist item, running single-run AI verification & item insights.
  Future<BucketModel?> completeChecklistItem({
    required String bucketId,
    required String itemId,
    String? text,
    List<ChecklistFeedbackMedia>? mediaUrls,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
  }) async {
    try {
      logI('🏁 Completing checklist item $itemId in bucket $bucketId');
      final bucket = await getBucket(bucketId);
      if (bucket == null) throw Exception('Bucket not found: $bucketId');
      if (bucket.isLocked) {
        throw Exception('Bucket is locked — no further updates allowed.');
      }

      if (!bucket.checklist.any((i) => i.id == itemId)) {
        throw Exception('Checklist item not found: $itemId');
      }
      ChecklistFeedback? newFeedback;

      if ((text != null && text.trim().isNotEmpty) ||
          (mediaUrls != null && mediaUrls.isNotEmpty)) {
        newFeedback = ChecklistFeedback(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          timestamp: DateTime.now(),
          content: ChecklistFeedbackContent(
            feedbackText: text?.trim() ?? 'Checklist milestone verified.',
            mediaUrls: mediaUrls ?? [],
            keyLearnings: keyLearnings ?? [],
            challengesFaced: challengesFaced ?? [],
          ),
          isAiVerified: null,
        );
      }

      final updatedChecklist = bucket.checklist.map((i) {
        if (i.id != itemId) return i;
        return i.copyWith(
          done: true,
          date: i.date ?? DateTime.now(),
          feedbacks: newFeedback != null
              ? [...i.feedbacks, newFeedback]
              : i.feedbacks,
        );
      }).toList();

      final updatedBucket = bucket
          .copyWith(checklist: updatedChecklist)
          .recalculateRewards();

      final success = await updateBucket(updatedBucket);
      if (!success) return null;

      if (newFeedback != null) {
        _runL1FeedbackInsightsAsync(
          bucketId: bucketId,
          itemId: itemId,
          feedbackId: newFeedback.id,
        );
      } else {
        _runL2ItemInsightsAsync(
          bucketId: bucketId,
          itemId: itemId,
          trigger: 'completed_no_feedback',
        );
      }

      // Milestone detection (25%, 50%, 75%, 100%) & Bucket AI triggers
      await _checkAndTriggerMilestones(
        previousBucket: bucket,
        updatedBucket: updatedBucket,
      );

      return updatedBucket;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Complete checklist item');
      rethrow;
    }
  }

  /// Toggle the done state of a checklist item.
  ///
  /// Flow:
  ///   1. Guard: bucket must not be locked.
  ///   2. Toggle done state.
  ///   3. Recalculate scores.
  ///   4. Persist.
  ///   5. Fire L2 item insights async if item marked done.
  ///   6. Fire L3 bucket insights async and notifications on milestones (25%, 50%, 75%, 100%).
  Future<BucketModel?> toggleChecklistItem({
    required String bucketId,
    required String itemId,
  }) async {
    try {
      logI('🔄 Toggling item $itemId in bucket $bucketId');

      final bucket = await getBucket(bucketId);
      if (bucket == null) throw Exception('Bucket not found: $bucketId');
      if (bucket.isLocked) {
        throw Exception('Bucket is locked — no further updates allowed.');
      }

      final previousItem = bucket.checklist
          .where((i) => i.id == itemId)
          .firstOrNull;
      if (previousItem == null) {
        logW('⚠️ Checklist item not found: $itemId');
        return null;
      }
      final wasItemDone = previousItem.done;

      final updatedChecklist = bucket.checklist.map((item) {
        if (item.id != itemId) return item;
        final newDone = !item.done;
        return item.copyWith(
          done: newDone,
          date: newDone ? DateTime.now() : null,
        );
      }).toList();

      final updatedBucket = bucket
          .copyWith(checklist: updatedChecklist)
          .recalculateRewards();

      final success = await updateBucket(updatedBucket);
      if (!success) return null;

      final nowItemDone = !wasItemDone;

      // L2: Item insights every time an item is checked/completed
      if (nowItemDone) {
        final itemWithFeedback = updatedBucket.checklist
            .where((i) => i.id == itemId)
            .firstOrNull;
        final unverifiedFeedback =
            itemWithFeedback?.feedbacks
                .where((f) => f.isAiVerified == null)
                .toList() ??
            [];
        if (unverifiedFeedback.isNotEmpty) {
          _runL1FeedbackInsightsAsync(
            bucketId: bucketId,
            itemId: itemId,
            feedbackId: unverifiedFeedback.last.id,
          );
        } else {
          _runL2ItemInsightsAsync(
            bucketId: bucketId,
            itemId: itemId,
            trigger: 'toggled_done',
          );
        }
      }

      // Milestone detection (25%, 50%, 75%, 100%) & Bucket AI triggers
      await _checkAndTriggerMilestones(
        previousBucket: bucket,
        updatedBucket: updatedBucket,
      );

      return updatedBucket;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Toggle checklist item');
      rethrow;
    }
  }

  /// Finalise a bucket after its due_date or 1-year deadline has passed.
  ///
  /// Flow:
  ///   1. Fetch & guard: already finalised → idempotent return.
  ///   2. Recalculate (applies missed penalty if criteria not met).
  ///   3. Attach standardized failure insights if missed.
  ///   4. Persist.
  ///   5. Fire notifications.
  ///   6. Fire L3 bucket insights async.
  Future<BucketModel?> finaliseBucket(String bucketId) async {
    try {
      logI('🔒 Finalising bucket $bucketId after due_date / deadline');

      final bucket = await getBucket(bucketId);
      if (bucket == null) throw Exception('Bucket not found: $bucketId');

      // Already finalised and locked — idempotent
      if (bucket.timeline.completeDate != null && bucket.isLocked) {
        return bucket;
      }

      final finalised = bucket.recalculateRewards();

      BucketModel toPersist = finalised;
      if (finalised.isMissed && finalised.metadata.bucketInsights == null) {
        const failureInsights = DetailedBucketInsights(
          strengths: [
            'Goal Initiated: Successfully articulated and scheduled the dream goal.',
          ],
          areasForImprovement: [
            'Timeline Expiration: Target completion window elapsed with remaining incomplete checklist items.',
          ],
          patterns: BucketPatterns(
            completionPace: 'delayed',
            documentationQuality: 'needs_improvement',
          ),
          achievementHighlights: [],
          personalGrowth: PersonalGrowth(
            planningSkills: 'Break milestones into smaller sub-tasks.',
          ),
          recommendations: [
            'Break down large milestones into smaller, weekly sub-deliverables to maintain consistent momentum.',
          ],
          comparisonToPeers: ComparisonToPeers(
            percentile: 25,
            message: 'Target renewal recommended.',
          ),
          milestoneSignificance:
              'Retrospective failure evaluated: renew schedule with protected commitment blocks.',
        );
        toPersist = finalised.copyWith(
          metadata: finalised.metadata.copyWith(
            bucketInsights: failureInsights,
          ),
        );
      }

      final bool needsUpdate =
          bucket.metadata.status != toPersist.metadata.status ||
          bucket.metadata.penaltyPoints != toPersist.metadata.penaltyPoints ||
          bucket.metadata.pointsEarned != toPersist.metadata.pointsEarned ||
          bucket.metadata.progress != toPersist.metadata.progress ||
          bucket.metadata.bucketInsights != toPersist.metadata.bucketInsights;

      if (needsUpdate) {
        await updateBucket(toPersist);

        if (toPersist.isMissed) {
          await BucketNotificationService().triggerMissedNotification(
            toPersist,
          );
          logI('⚠️ Missed notification fired for bucket $bucketId');
        } else if (toPersist.isCompleted) {
          await BucketNotificationService().triggerCompletionNotification(
            toPersist,
          );
          logI('✅ Completion notification fired for bucket $bucketId');
        }

        // L3: Full bucket insights after finalisation, only if not yet present
        if (toPersist.metadata.bucketInsights == null) {
          _runL3BucketInsightsAsync(
            bucketId: bucketId,
            trigger: 'finalisation',
          );
        }
        return toPersist;
      }

      return bucket;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Finalise bucket');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // AI INSIGHT PIPELINE — L1: FEEDBACK INSIGHTS
  // ─────────────────────────────────────────────────────────────────────────

  /// L1: Verify feedback + generate feedback-level insights strictly once.
  Future<void> _runL1FeedbackInsightsAsync({
    required String bucketId,
    required String itemId,
    required String feedbackId,
  }) async {
    if (_evaluatingFeedbackIds.contains(feedbackId)) {
      logI('⏭️ L1 Feedback Insights skipped: already evaluating $feedbackId');
      return;
    }
    _evaluatingFeedbackIds.add(feedbackId);

    try {
      logI('🤖 L1 Feedback Insights: $feedbackId');

      final bucket = await getBucket(bucketId);
      if (bucket == null) return;

      final item = bucket.checklist.firstWhere(
        (i) => i.id == itemId,
        orElse: () => throw Exception('Item not found: $itemId'),
      );

      final feedback = item.feedbacks.firstWhere(
        (f) => f.id == feedbackId,
        orElse: () => throw Exception('Feedback not found: $feedbackId'),
      );

      // Idempotency: skip if already verified
      if (feedback.isAiVerified != null) {
        logI(
          '⏭️ L1 Feedback Insights skipped: feedback $feedbackId already verified',
        );
        return;
      }

      // Full AI verification with quality assessment
      final result = await _aiService.verifyFeedbackWithInsights(
        bucket: bucket,
        item: item,
        feedbackText: feedback.content.feedbackText,
        mediaUrls: feedback.content.mediaUrls,
        keyLearnings: feedback.content.keyLearnings,
        challengesFaced: feedback.content.challengesFaced,
      );

      // Patch feedback with full insights
      final verifiedFeedback = feedback.copyWith(
        isAiVerified: result.verified,
        aiFeedback: result.reason,
        feedbackInsights: result.insights,
      );

      final patchedChecklist = bucket.checklist.map((i) {
        if (i.id != itemId) return i;
        return i.copyWith(
          feedbacks: i.feedbacks.map((f) {
            return f.id == feedbackId ? verifiedFeedback : f;
          }).toList(),
        );
      }).toList();

      final patchedBucket = bucket
          .copyWith(checklist: patchedChecklist)
          .recalculateRewards();

      await updateBucket(patchedBucket);

      logI(
        '✅ L1 Feedback Insights done: $feedbackId '
        '| verified=${result.verified} '
        '| quality=${result.submissionQuality} '
        '| score=${result.qualityScore}',
      );

      // Cascade → L2 item insights strictly once after feedback verification
      _runL2ItemInsightsAsync(
        bucketId: bucketId,
        itemId: itemId,
        trigger: 'feedback_verified',
      );
    } catch (e, s) {
      logE(
        '❌ L1 Feedback Insights failed: $feedbackId',
        error: e,
        stackTrace: s,
      );
    } finally {
      _evaluatingFeedbackIds.remove(feedbackId);
    }
  }

  /// Checks whether progress crossed any key milestone thresholds (25%, 50%, 75%, 100%)
  /// and triggers both the milestone notification and the L3 Bucket AI service.
  Future<void> _checkAndTriggerMilestones({
    required BucketModel previousBucket,
    required BucketModel updatedBucket,
  }) async {
    final prevProgress = previousBucket.metadata.progress;
    final newProgress = updatedBucket.metadata.progress;
    final bucketId = updatedBucket.bucketId;

    final milestones = [25, 50, 75, 100];
    for (final m in milestones) {
      if (prevProgress < m && newProgress >= m) {
        logI(
          '🎯 Milestone $m% reached for bucket $bucketId (was $prevProgress%, now $newProgress%)',
        );
        if (m < 100) {
          await BucketNotificationService().triggerMilestoneNotification(
            updatedBucket,
            m,
          );
        } else {
          await BucketNotificationService().triggerCompletionNotification(
            updatedBucket,
          );
        }

        // Run bucket inside AI service on every milestone progression (25%, 50%, 75%, 100%)
        _runL3BucketInsightsAsync(bucketId: bucketId, trigger: 'milestone_$m');
      }
    }

    if (updatedBucket.isCompleted &&
        !previousBucket.isCompleted &&
        newProgress < 100) {
      await BucketNotificationService().triggerCompletionNotification(
        updatedBucket,
      );
      _runL3BucketInsightsAsync(bucketId: bucketId, trigger: 'all_items_done');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // AI INSIGHT PIPELINE — L2: ITEM INSIGHTS
  // ─────────────────────────────────────────────────────────────────────────

  /// L2: Generate item-level insights for each checklist item check-in.
  Future<void> _runL2ItemInsightsAsync({
    required String bucketId,
    required String itemId,
    required String trigger,
  }) async {
    if (_evaluatingItemIds.contains(itemId)) {
      logI('⏭️ L2 Item Insights skipped: already evaluating item $itemId');
      return;
    }
    _evaluatingItemIds.add(itemId);

    try {
      logI('🤖 L2 Item Insights [$trigger]: $itemId');

      final bucket = await getBucket(bucketId);
      if (bucket == null) return;

      final item = bucket.checklist.firstWhere(
        (i) => i.id == itemId,
        orElse: () => throw Exception('Item not found: $itemId'),
      );

      final result = await _aiService.generateItemInsights(
        bucket: bucket,
        item: item,
      );

      final totalFeedbacks = item.feedbacks.length;
      final verifiedFeedbacks = item.feedbacks
          .where((f) => f.isAiVerified == true)
          .length;

      final updatedItem = item.copyWith(
        itemInsights: ItemInsights(
          completionQuality: result.completionQuality,
          totalFeedbackCount: totalFeedbacks,
          verifiedFeedbackCount: verifiedFeedbacks,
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
      await updateBucket(patchedBucket);

      logI(
        '✅ L2 Item Insights done: $itemId '
        '| quality=${result.completionQuality} '
        '| engagement=${result.engagementScore}',
      );
    } catch (e, s) {
      logE('❌ L2 Item Insights failed: $itemId', error: e, stackTrace: s);
    } finally {
      _evaluatingItemIds.remove(itemId);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // AI INSIGHT PIPELINE — L3: BUCKET INSIGHTS
  // ─────────────────────────────────────────────────────────────────────────

  /// L3: Generate comprehensive bucket-level insights at each milestone (25%, 50%, 75%, 100%)
  /// and upon finalisation/completion.
  Future<void> _runL3BucketInsightsAsync({
    required String bucketId,
    required String trigger,
  }) async {
    if (_evaluatingBucketIds.contains(bucketId)) {
      logI(
        '⏭️ L3 Bucket Insights skipped: already evaluating bucket $bucketId',
      );
      return;
    }
    _evaluatingBucketIds.add(bucketId);

    try {
      logI('🤖 L3 Bucket Insights [$trigger]: $bucketId');

      final bucket = await getBucket(bucketId);
      if (bucket == null) return;

      // Skip duplicate evaluation if already present for this exact milestone
      final currentMilestone =
          bucket.metadata.bucketInsights?.milestoneSignificance;
      if (trigger != 'manual' && currentMilestone == trigger) {
        logI('⏭️ L3 Bucket Insights skipped: already present for $trigger');
        return;
      }

      // Timing guard: evaluate on milestone progress (25%, 50%, 75%, 100%), full completion, or finalisation
      final isAllowed =
          trigger.startsWith('milestone_') ||
          bucket.isCompleted ||
          bucket.isMissed ||
          bucket.isLocked ||
          trigger == 'finalisation' ||
          trigger == 'all_items_done' ||
          trigger == 'manual';
      if (!isAllowed) {
        logI(
          '⏭️ L3 Bucket Insights deferred: bucket $bucketId is in-progress without milestone.',
        );
        return;
      }

      final result = await _aiService.generateBucketInsights(bucket: bucket);
      if (result == null) {
        logI('⚠️ L3 Bucket Insights: AI returned null — skipping');
        return;
      }

      // Re-fetch to avoid race conditions
      final fresh = await getBucket(bucketId) ?? bucket;

      final updatedMetadata = fresh.metadata.copyWith(
        bucketInsights: DetailedBucketInsights(
          strengths: result.strengths,
          areasForImprovement: result.areasForImprovement,
          patterns: result.patterns,
          achievementHighlights: result.achievementHighlights,
          personalGrowth: result.personalGrowth,
          recommendations: result.recommendations,
          comparisonToPeers: result.comparisonToPeers,
          milestoneSignificance: trigger.startsWith('milestone_')
              ? trigger
              : result.milestoneSignificance,
        ),
      );

      final updatedBucket = fresh.copyWith(metadata: updatedMetadata);
      await updateBucket(updatedBucket);

      logI(
        '✅ L3 Bucket Insights done: $bucketId '
        '| trigger=$trigger '
        '| milestoneSignificance=${updatedMetadata.bucketInsights?.milestoneSignificance}',
      );
    } catch (e, s) {
      logE('❌ L3 Bucket Insights failed: $bucketId', error: e, stackTrace: s);
    } finally {
      _evaluatingBucketIds.remove(bucketId);
    }
  }

  /// Refreshes insights for a bucket using online AI (invoked by OfflineAiUpgradeManager)
  Future<void> refreshBucketInsights({
    required String bucketId,
    required String userId,
  }) async {
    await _runL3BucketInsightsAsync(bucketId: bucketId, trigger: 'manual');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STANDARD CRUD
  // ─────────────────────────────────────────────────────────────────────────

  Future<BucketModel?> createBucket(BucketModel bucket) async {
    try {
      logI('Creating bucket in local database');
      final data = bucket.toJson();
      final currentId = _powerSync.currentUserId ?? '';

      if (currentId.isNotEmpty &&
          data['user_id'] != null &&
          data['user_id'].toString().trim().isNotEmpty &&
          data['user_id'].toString() != currentId) {
        logE('❌ Blocked bucket creation: user_id mismatch (potential IDOR)');
        AppSnackbar.error('Session verification failed');
        return null;
      }

      if (data['user_id'] == null ||
          data['user_id'].toString().trim().isEmpty) {
        if (currentId.isNotEmpty) {
          data['user_id'] = currentId;
        } else {
          logE('❌ Cannot create bucket without active user session');
          AppSnackbar.error(
            'Session Error',
            description: 'You must be logged in to create a bucket',
          );
          return null;
        }
      }

      if (bucket.id.isEmpty) data.remove('id');

      final id = await _powerSync.insert(_tableName, data);
      logI('✅ Bucket created locally: $id');
      SubscriptionNotificationService()
          .checkBucketLimitsOffline(data['user_id'].toString())
          .ignore();
      return bucket.copyWith(id: id);
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Create bucket');
      return null;
    }
  }

  Future<List<BucketModel>> getUserBuckets(
    String userId, {
    int? limit,
    int? offset,
    String? categoryType,
    String? statusFilter,
  }) async {
    try {
      logI('Fetching buckets for user: $userId');

      var sql =
          '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
      ''';
      final List<dynamic> args = [userId, _tableName];

      if (categoryType != null) {
        sql += ' AND category_type = ?';
        args.add(categoryType);
      }

      if (statusFilter != null) {
        sql += " AND json_extract(metadata, '\$.status') = ?";
        args.add(statusFilter);
      }

      sql += ' ORDER BY created_at DESC';

      if (limit != null) {
        sql += ' LIMIT ?';
        args.add(limit);
        if (offset != null) {
          sql += ' OFFSET ?';
          args.add(offset);
        }
      }

      final results = await _powerSync.executeQuery(sql, parameters: args);
      return results
          .map(
            (row) => BucketModel.fromJson(
              _powerSync.parseJsonbFields(row, _jsonbColumns),
            ),
          )
          .toList();
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Fetch user buckets');
      return [];
    }
  }

  /// Real-time stream — emits whenever the local SQLite bucket table changes.
  /// Subscribe from the provider to get instant UI updates on create/update/delete.
  Stream<List<BucketModel>> watchUserBuckets(
    String userId, {
    String? categoryType,
    String? statusFilter,
    int limit = 1000,
  }) {
    var sql =
        '''
      SELECT * FROM $_tableName
      WHERE user_id = ?
      AND id NOT IN (
        SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
      )
    ''';
    final List<dynamic> args = [userId, _tableName];

    if (categoryType != null) {
      sql += ' AND category_type = ?';
      args.add(categoryType);
    }
    if (statusFilter != null) {
      sql += " AND json_extract(metadata, '\$.status') = ?";
      args.add(statusFilter);
    }

    sql += ' ORDER BY created_at DESC LIMIT ?';
    args.add(limit);

    return _powerSync
        .watchQuery(sql, parameters: args)
        .map(
          (results) => results
              .map(
                (row) => BucketModel.fromJson(
                  _powerSync.parseJsonbFields(row, _jsonbColumns),
                ),
              )
              .toList(),
        );
  }

  Future<BucketModel?> getBucket(String bucketId) async {
    try {
      final excluded = await _powerSync.executeQuery(
        'SELECT 1 FROM local_sync_exclusions WHERE excluded_id = ? AND table_name = ?',
        parameters: [bucketId, _tableName],
      );
      if (excluded.isNotEmpty) {
        logI('🚫 Bucket $bucketId is excluded locally');
        return null;
      }

      final result = await _powerSync.getById(_tableName, bucketId);
      if (result != null) {
        return BucketModel.fromJson(
          _powerSync.parseJsonbFields(result, _jsonbColumns),
        );
      }

      logI('⚠️ Bucket not found locally: $bucketId. Trying Supabase...');
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      final supabase = _trySupabaseClient();
      if (hasInternet && supabase != null) {
        try {
          final response = await supabase
              .from(_tableName)
              .select()
              .eq('id', bucketId)
              .maybeSingle();
          if (response != null) {
            return BucketModel.fromJson(response);
          }
        } catch (e) {
          logI('Supabase fallback error: $e');
        }
      }
      return null;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Fetch bucket');
      return null;
    }
  }

  /// Internal update — no lock check.
  /// Lock checks happen at action level (addFeedback, toggle, etc.).
  Future<bool> updateBucket(BucketModel bucket) async {
    try {
      logI('Updating bucket locally: ${bucket.id}');
      await _powerSync.update(_tableName, bucket.toJson(), bucket.id);
      logI('✅ Bucket updated locally: ${bucket.id}');
      return true;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Update bucket');
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // QUERIES
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<BucketModel>> searchBuckets(
    String userId,
    String searchQuery,
  ) async {
    try {
      final q = '%$searchQuery%';
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        AND (
          title LIKE ?
          OR json_extract(details, '\$.description') LIKE ?
          OR json_extract(details, '\$.motivation')  LIKE ?
          OR category_type LIKE ?
        )
        ORDER BY created_at DESC
        ''',
        parameters: [userId, _tableName, q, q, q, q],
      );
      return results
          .map(
            (row) => BucketModel.fromJson(
              _powerSync.parseJsonbFields(row, _jsonbColumns),
            ),
          )
          .toList();
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Search buckets');
      return [];
    }
  }

  Future<List<BucketModel>> getBucketsByCategory(
    String userId,
    String categoryType,
  ) async {
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        AND category_type = ?
        ORDER BY created_at DESC
        ''',
        parameters: [userId, _tableName, categoryType],
      );
      return results
          .map(
            (row) => BucketModel.fromJson(
              _powerSync.parseJsonbFields(row, _jsonbColumns),
            ),
          )
          .toList();
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Fetch buckets by category');
      return [];
    }
  }

  Future<List<BucketModel>> getPendingFinalisationBuckets(String userId) async {
    try {
      final now = DateTime.now().toIso8601String();
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        AND json_extract(timeline, '\$.complete_date') IS NULL
        AND json_extract(timeline, '\$.due_date')      IS NOT NULL
        AND json_extract(timeline, '\$.due_date')      < ?
        ORDER BY json_extract(timeline, '\$.due_date') ASC
        ''',
        parameters: [userId, _tableName, now],
      );
      return results
          .map(
            (row) => BucketModel.fromJson(
              _powerSync.parseJsonbFields(row, _jsonbColumns),
            ),
          )
          .toList();
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Fetch pending finalisation buckets');
      return [];
    }
  }

  Future<List<BucketModel>> getUpcomingBuckets(
    String userId, {
    int days = 7,
  }) async {
    try {
      final now = DateTime.now().toIso8601String();
      final future = DateTime.now().add(Duration(days: days)).toIso8601String();
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        AND json_extract(timeline, '\$.complete_date') IS NULL
        AND json_extract(timeline, '\$.due_date')      >= ?
        AND json_extract(timeline, '\$.due_date')      <= ?
        ORDER BY json_extract(timeline, '\$.due_date') ASC
        ''',
        parameters: [userId, _tableName, now, future],
      );
      return results
          .map(
            (row) => BucketModel.fromJson(
              _powerSync.parseJsonbFields(row, _jsonbColumns),
            ),
          )
          .toList();
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Fetch upcoming buckets');
      return [];
    }
  }

  Future<Map<String, dynamic>> getUserStatistics(String userId) async {
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT
          COUNT(*) as totalBuckets,
          SUM(CASE WHEN json_extract(metadata, '\$.status') = 'completed'
              THEN 1 ELSE 0 END) as completedBuckets,
          SUM(CASE WHEN json_extract(metadata, '\$.status') = 'missed'
              THEN 1 ELSE 0 END) as missedBuckets,
          SUM(json_extract(metadata, '\$.points_earned'))    as totalPointsEarned,
          SUM(json_extract(metadata, '\$.penalty_points'))   as totalPenalty,
          SUM(json_extract(metadata, '\$.net_total_points')) as totalNetPoints,
          AVG(json_extract(metadata, '\$.rating'))           as averageRating,
          AVG(json_extract(metadata, '\$.progress'))         as averageProgress
        FROM $_tableName
        WHERE user_id = ?
          AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)
        ''',
        parameters: [userId, _tableName],
      );

      if (results.isEmpty) {
        return {
          'totalBuckets': 0,
          'completedBuckets': 0,
          'missedBuckets': 0,
          'activeBuckets': 0,
          'totalPointsEarned': 0,
          'totalPenalty': 0,
          'totalNetPoints': 0,
          'averageRating': 0.0,
          'averageProgress': 0.0,
          'completionRate': 0.0,
        };
      }

      final row = results.first;
      final totalBuckets = (row['totalBuckets'] as num?)?.toInt() ?? 0;
      final completedBuckets = (row['completedBuckets'] as num?)?.toInt() ?? 0;
      final missedBuckets = (row['missedBuckets'] as num?)?.toInt() ?? 0;

      return {
        'totalBuckets': totalBuckets,
        'completedBuckets': completedBuckets,
        'missedBuckets': missedBuckets,
        'activeBuckets': totalBuckets - completedBuckets - missedBuckets,
        'totalPointsEarned': (row['totalPointsEarned'] as num?)?.toInt() ?? 0,
        'totalPenalty': (row['totalPenalty'] as num?)?.toInt() ?? 0,
        'totalNetPoints': (row['totalNetPoints'] as num?)?.toInt() ?? 0,
        'averageRating': (row['averageRating'] as num?)?.toDouble() ?? 0.0,
        'averageProgress': (row['averageProgress'] as num?)?.toDouble() ?? 0.0,
        'completionRate': totalBuckets > 0
            ? (completedBuckets / totalBuckets * 100)
            : 0.0,
      };
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Fetch bucket statistics');
      return {};
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // POST / SHARE  (always allowed, even on locked buckets)
  // ─────────────────────────────────────────────────────────────────────────

  Future<String?> postBucket({
    required String bucketId,
    String? snapshotUrl,
    String? caption,
  }) async {
    try {
      if (bucketId.isEmpty) {
        logE('❌ Cannot post bucket: empty bucketId');
        return null;
      }

      final post = await PostRepository().createPostFromSource(
        postType: 'bucket_model',
        sourceId: bucketId,
        caption: caption,
        visibility: 'public',
      );

      if (post != null) {
        logI('✅ Bucket posted: $bucketId → post ${post.id}');
        return post.id;
      }
      logE('❌ Failed to create post for bucket $bucketId');
      return null;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Post bucket');
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BATCH / CLEANUP
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> batchUpdateBuckets(List<BucketModel> buckets) async {
    try {
      logI('Batch updating ${buckets.length} buckets');
      await _powerSync.transaction((db) async {
        for (final bucket in buckets) {
          final data = bucket.toJson();
          final keys = data.keys.where((k) => k != 'id').toList();
          final vals = keys.map((k) {
            final v = data[k];
            if (v is Map || v is List) return jsonEncode(v);
            if (v is DateTime) return v.toIso8601String();
            return v;
          }).toList()..add(bucket.id);
          final setClause = keys.map((k) => '$k = ?').join(', ');
          await db.execute(
            'UPDATE $_tableName SET $setClause WHERE id = ?',
            vals,
          );
        }
        return true;
      });
      logI('✅ Batch update successful');
      return true;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Batch update buckets');
      return false;
    }
  }

  Future<bool> deleteOldCompletedBuckets({
    required String userId,
    required int daysOld,
  }) async {
    try {
      final cutoff = DateTime.now()
          .subtract(Duration(days: daysOld))
          .toIso8601String();
      await _powerSync.deleteWhere(
        _tableName,
        "user_id = ? "
        "AND json_extract(metadata, '\$.status') = 'completed' "
        "AND json_extract(timeline, '\$.complete_date') < ?",
        [userId, cutoff],
      );
      logI('✅ Cleanup: old completed buckets removed');
      return true;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Cleanup old buckets');
      return false;
    }
  }

  Future<bool> deleteBucket(String bucketId) async {
    try {
      logI('🗑️ Cascade deleting bucket: $bucketId');
      final bucket = await getBucket(bucketId);

      // 1. Write tombstone to local_sync_exclusions table
      try {
        await _powerSync.execute(
          'INSERT OR REPLACE INTO local_sync_exclusions (excluded_id, table_name, created_at) VALUES (?, ?, ?)',
          [bucketId, _tableName, DateTime.now().toIso8601String()],
        );
      } catch (e) {
        logW('Could not write to local_sync_exclusions: $e');
      }

      // 2. Attached Storage Media deletion
      if (bucket != null) {
        try {
          final mediaService = UniversalMediaService();
          for (final url in bucket.details.mediaUrl) {
            if (url.isNotEmpty) {
              await mediaService.deleteSingle(
                mediaUrl: url,
                bucket: MediaBucket.bucketMedia,
              );
            }
          }
          for (final item in bucket.checklist) {
            for (final feedback in item.feedbacks) {
              for (final media in feedback.content.mediaUrls) {
                if (media.url.isNotEmpty) {
                  await mediaService.deleteSingle(
                    mediaUrl: media.url,
                    bucket: MediaBucket.bucketMedia,
                  );
                }
              }
            }
          }
        } catch (e) {
          logW('Error removing storage media for bucket $bucketId: $e');
        }
      }

      // 3. Supabase Cloud cascade deletion (bucket_models, posts, chat_messages)
      final supabase = _trySupabaseClient();
      if (supabase != null) {
        try {
          await supabase.from('posts').delete().eq('source_id', bucketId);
          await supabase
              .from('chat_messages')
              .delete()
              .eq('shared_content_id', bucketId);
          await supabase.from(_tableName).delete().eq('id', bucketId);
        } catch (e) {
          logW('Supabase cloud delete failed (might be offline): $e');
        }
      }

      // 4. Local PowerSync cascade deletion
      await _powerSync.deleteWhere('posts', 'source_id = ?', [bucketId]);
      await _powerSync.deleteWhere('chat_messages', 'shared_content_id = ?', [
        bucketId,
      ]);
      await _powerSync.delete(_tableName, bucketId);

      // 5. Cancel all scheduled notifications for the bucket
      try {
        await BucketNotificationService().cancelNotificationsForBucket(
          bucketId,
        );
      } catch (e) {
        logW('Error cancelling notifications for bucket $bucketId: $e');
      }

      logI('✅ Successfully cascade deleted bucket: $bucketId');
      return true;
    } catch (e, s) {
      ErrorHandler.handleError(e, s, 'Delete bucket');
      return false;
    }
  }
}
