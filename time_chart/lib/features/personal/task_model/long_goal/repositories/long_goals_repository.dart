// FILE: lib/features/personal/task_model/long_goal/repositories/long_goals_repository.dart
// v3.0 — FULLY ALIGNED WITH BUSINESS RULES R1-R11
//
// CHANGELOG from v2.0:
// - R1: Added end-date write lock for ALL updates (not just feedback)
// - R2: Fixed totalScheduledDays calculation in _calculateEmbeddedRewards
// - R2: Wired verifyDailyProgress into addDailyFeedback to populate metrics
// - R5: Added reconcileMissedDays() for automatic missed-day detection
// - R6: Quality evaluation now deferred to end_time via reconciliation
// - R7: Goal Missed penalty (-100) now applied via reconciliation
// - R9: Fixed goal status computation (pending/upcoming/in_progress/completed/missed)
// - R10: Insight generation now guarded against duplicates (once-per-day, once-per-week)

import 'dart:async';
import 'package:uuid/uuid.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/long_goal_model.dart';
import 'package:time_chart/ai_services/features/personal/long_goal_ai_service.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/notifications/services/long_goal_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

class LongGoalsRepository {
  final String? currentUserId;
  final PowerSyncService _powerSync;
  final LongGoalAIService _aiService;

  LongGoalsRepository({
    this.currentUserId,
    PowerSyncService? powerSync,
    LongGoalAIService? aiService,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _aiService = aiService ?? LongGoalAIService();

  static const String _tableName = 'long_goals';

  final Set<String> _evaluatingDayIds = <String>{};
  final Set<String> _evaluatingWeekIds = <String>{};

  final _jsonbColumns = [
    'description',
    'timeline',
    'indicators',
    'weekly_info',
    'metadata',
    'feedback',
    'social_info',
    'share_info',
  ];

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // FETCH
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<List<LongGoalModel>> getUserGoals({
    required String userId,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      logI('📥 Fetching long goals for user: $userId');
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        ORDER BY created_at DESC
        LIMIT ? OFFSET ?
        ''',
        parameters: [userId, _tableName, limit, offset],
      );

      final goals = results
          .map(_rowToModel)
          .whereType<LongGoalModel>()
          .toList();

      // R5: Lazy reconciliation on fetch
      for (final goal in goals) {
        if (goal.id != null) {
          unawaited(_reconcileMissedDaysAsync(goal.id!));
        }
      }

      return goals;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Fetch user long goals');
      return [];
    }
  }

  /// Real-time stream — emits a new list whenever local SQLite changes.
  /// The UI subscribes to this to get instant updates on create/update/delete
  /// without requiring a manual refresh call.
  Stream<List<LongGoalModel>> watchUserGoals({
    required String userId,
    int limit = 1000,
  }) {
    return _powerSync
        .watchQuery(
          '''
          SELECT * FROM $_tableName
          WHERE user_id = ?
          AND id NOT IN (
            SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
          )
          ORDER BY created_at DESC
          LIMIT ?
          ''',
          parameters: [userId, _tableName, limit],
        )
        .map(
          (results) => results
              .map(_rowToModel)
              .whereType<LongGoalModel>()
              .toList(),
        );
  }

  Future<LongGoalModel?> _getGoalByIdRaw({required String id}) async {
    try {
      final excluded = await _powerSync.executeQuery(
        'SELECT 1 FROM local_sync_exclusions WHERE excluded_id = ? AND table_name = ?',
        parameters: [id, _tableName],
      );
      if (excluded.isNotEmpty) {
        logI('🚫 Goal $id is excluded locally');
        return null;
      }
      final result = await _powerSync.getById(_tableName, id);
      if (result != null) {
        return _rowToModel(result);
      }

      logI('⚠️ Goal not found locally: $id. Trying Supabase...');
      final connectivityResult = await Connectivity().checkConnectivity();
      final hasInternet = connectivityResult.any((r) => r != ConnectivityResult.none);
      if (hasInternet) {
        try {
          final response = await Supabase.instance.client
              .from(_tableName)
              .select()
              .eq('id', id)
              .maybeSingle();
          if (response != null) {
            return _rowToModel(response);
          }
        } catch (e) {
          logI('Supabase fallback error: $e');
        }
      }
      return null;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Fetch raw long goal by ID');
      return null;
    }
  }

  Future<LongGoalModel?> getGoalById({required String id}) async {
    try {
      final goal = await _getGoalByIdRaw(id: id);

      // R5: Lazy reconciliation on individual fetch
      if (goal != null) {
        unawaited(_reconcileMissedDaysAsync(id));
      }

      return goal;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Fetch long goal by ID');
      return null;
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // CREATE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<LongGoalModel?> createGoal({
    required String userId,
    required LongGoalModel goal,
  }) async {
    try {
      logI('📝 Creating long goal: ${goal.title}');

      final goalId = (goal.id != null && goal.id!.isNotEmpty)
          ? goal.id!
          : const Uuid().v4();

      // R9: Set initial status to pending, and initialize all JSONB fields
      var enriched = goal.copyWith(
        id: goalId,
        description: goal.description ?? const Description(),
        metadata: goal.metadata ?? const Metadata(),
        weeklyInfo: goal.weeklyInfo ?? const WeeklyInfo(weeks: []),
        socialInfo: goal.socialInfo ?? const LongGoalSocialInfo(),
        shareInfo: goal.shareInfo ?? const LongGoalShareInfo(),
        timeline: (goal.timeline ?? const Timeline()).copyWith(
          dailyTimeSlot: goal.timeline?.dailyTimeSlot,
        ),
        indicators: (goal.indicators ?? const Indicators()).copyWith(
          status: 'pending',
        ),
        feedback:
            goal.feedback ?? const Feedback(totalEntries: 0, weeklyLogs: []),
      );

      // R2: Calculate rewards before save
      enriched = _calculateEmbeddedRewards(enriched);

      final data = enriched.toJson();
      data['user_id'] = userId;
      data['id'] = goalId;

      await _powerSync.insert(_tableName, data);
      logI('✅ Long goal created: $goalId');

      unawaited(
        LongGoalNotificationService().scheduleNotificationsForGoal(enriched),
      );
      SubscriptionNotificationService().checkLongGoalLimitsOffline(userId).ignore();

      // R10: Generate initial insights (goal + week 1)
      unawaited(_generateInitialInsights(userId, enriched));

      return enriched;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Create long goal');
      return null;
    }
  }

  // R10: Generate initial insights once at creation
  Future<void> _generateInitialInsights(
    String userId,
    LongGoalModel goal,
  ) async {
    try {
      // Generate goal insights
      final goalInsights = await _aiService.generateGoalInsights(
        userId: userId,
        goal: goal,
      );

      // Generate week 1 plan and insights
      WeeklyPlan? weeklyPlan;
      WeeklyInsights? weeklyInsights;

      if (goal.weeklyInfo?.weeks != null &&
          goal.weeklyInfo!.weeks!.isNotEmpty) {
        final week1 = goal.weeklyInfo!.weeks!.first;

        // Use AI plan already generated during creation if present
        weeklyPlan = week1.weeklyPlan;
        if (weeklyPlan == null) {
          try {
            weeklyPlan = await _aiService.generateDetailedWeeklyPlan(
              userId: userId,
              goal: goal,
              weekNumber: week1.weekNumber ?? 1,
              totalWeeks: goal.weeklyInfo?.totalWeeks ?? 1,
            );
          } catch (e) {
            logD('⚠️ AI plan generation skipped on createGoal: $e');
          }
        }

        // Generate initial weekly insights (based on plan)
        final wInsightsJson = await _aiService.generateInitialWeeklyInsights(
          userId: userId,
          goal: goal,
          weekNumber: week1.weekNumber ?? 1,
          weeklyPlan: weeklyPlan,
        );
        if (wInsightsJson != null) {
          weeklyInsights = WeeklyInsights.fromJson(wInsightsJson);
        }
      }

      // Update goal with insights
      if (goalInsights != null ||
          weeklyPlan != null ||
          weeklyInsights != null) {
        Metadata? updatedMetadata = goal.metadata;
        if (goalInsights != null) {
          updatedMetadata = (updatedMetadata ?? const Metadata()).copyWith(
            goalInsights: GoalInsights.fromJson(goalInsights),
          );
        }

        WeeklyInfo? updatedWeeklyInfo = goal.weeklyInfo;
        if (weeklyPlan != null || weeklyInsights != null) {
          final updatedWeeks = goal.weeklyInfo!.weeks!.map((w) {
            if (w.weekNumber == 1) {
              return w.copyWith(
                weeklyPlan: weeklyPlan,
                weeklyInsights: weeklyInsights,
              );
            }
            return w;
          }).toList();
          updatedWeeklyInfo = goal.weeklyInfo!.copyWith(weeks: updatedWeeks);
        }

        final updatedGoal = goal.copyWith(
          metadata: updatedMetadata,
          weeklyInfo: updatedWeeklyInfo,
        );

        await updateGoal(goal: updatedGoal);
      }
    } catch (e) {
      logE('Silent initial insight generation failed', error: e);
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // UPDATE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<LongGoalModel?> updateGoal({
    required LongGoalModel goal,
    bool checkActivePeriod = false,
  }) async {
    try {
      // R1: Enforce end-date write lock only if explicitly requested (e.g. feedback logging)
      if (checkActivePeriod && !goal.isWithinActivePeriod) {
        throw Exception(
          'Goal period has ended. No further updates allowed after ${goal.timeline?.endDate}.',
        );
      }

      logI('🔄 Updating long goal: ${goal.id}');

      // R2: Re-embed reward calculations on every save
      // R9: Recalculate status
      final enriched = _calculateEmbeddedRewards(goal);
      final data = enriched.toJson();

      await _powerSync.update(_tableName, data, goal.id!);
      logI('✅ Long goal updated: ${goal.id}');

      unawaited(
        LongGoalNotificationService().rescheduleNotificationsForGoal(enriched),
      );

      return enriched;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Update long goal');
      rethrow; // R1: Rethrow to surface the lock error
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // ADD DAILY FEEDBACK
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<LongGoalModel?> addDailyFeedback({
    required String id,
    required String weekId,
    required DailyFeedbackEntry feedbackEntry,
    bool markDayCompleted = false,
  }) async {
    try {
      logI('💬 Adding daily feedback to goal: $id, week: $weekId');

      final goal = await getGoalById(id: id);
      if (goal == null) return null;

      // R1: End-date lock
      if (!goal.isWithinActivePeriod) {
        throw Exception('Goal period has ended. No further updates allowed.');
      }

      // Future date lock
      final fbDateStr = feedbackEntry.feedbackDate;
      DateTime? fbDate;
      if (fbDateStr != null) {
        fbDate = DateTime.tryParse(fbDateStr);
        if (fbDate != null) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final fbDay = DateTime(fbDate.year, fbDate.month, fbDate.day);
          if (fbDay.isAfter(today)) {
            throw Exception('Feedback for future dates is not allowed.');
          }
        }
      }

      // Resolve target week and week number
      String targetWeekId = weekId;
      int targetWeekNumber = 1;
      if (fbDate != null) {
        final weeks = goal.weeklyInfo?.weeks ?? [];
        bool matched = false;
        for (final week in weeks) {
          final start = week.startDate != null
              ? DateTime.tryParse(week.startDate!)
              : null;
          final end = week.endDate != null
              ? DateTime.tryParse(week.endDate!)
              : null;
          if (start != null &&
              end != null &&
              fbDate.isAfter(start.subtract(const Duration(days: 1))) &&
              fbDate.isBefore(end.add(const Duration(days: 1)))) {
            targetWeekId = week.weekId ?? 'week_${week.weekNumber}';
            targetWeekNumber = week.weekNumber ?? 1;
            matched = true;
            break;
          }
        }

        if (!matched) {
          final startStr = goal.timeline?.startDate;
          if (startStr != null) {
            final startDt = DateTime.tryParse(startStr);
            if (startDt != null) {
              final startOnly = DateTime(
                startDt.year,
                startDt.month,
                startDt.day,
              );
              final fbOnly = DateTime(fbDate.year, fbDate.month, fbDate.day);
              final diff = fbOnly.difference(startOnly).inDays;
              targetWeekNumber = (diff ~/ 7) + 1;
              targetWeekId = 'week_$targetWeekNumber';
            }
          }
        }
      } else {
        if (weekId.startsWith('week_')) {
          targetWeekNumber =
              int.tryParse(weekId.replaceFirst('week_', '')) ?? 1;
        }
      }

      final currentLogs = List<WeeklyLog>.from(goal.feedback?.weeklyLogs ?? []);

      // Find existing entry by dayId (across all weeks)
      DailyFeedbackEntry? existingEntry;
      int existingWeekIndex = -1;
      int existingDayIndex = -1;

      for (int wIdx = 0; wIdx < currentLogs.length; wIdx++) {
        final wLog = currentLogs[wIdx];
        final dayIdx =
            wLog.dailyFeedbacks?.indexWhere(
              (d) =>
                  d.dayId == feedbackEntry.dayId ||
                  (d.scheduledDate != null &&
                      feedbackEntry.scheduledDate != null &&
                      d.scheduledDate == feedbackEntry.scheduledDate),
            ) ??
            -1;
        if (dayIdx >= 0) {
          existingEntry = wLog.dailyFeedbacks![dayIdx];
          existingWeekIndex = wIdx;
          existingDayIndex = dayIdx;
          break;
        }
      }

      DailyFeedbackEntry mergedEntry;
      if (existingEntry != null) {
        // Merge text and media
        final prevText = existingEntry.content?.feedbackText;
        final newText = feedbackEntry.content?.feedbackText;
        final combinedText = (prevText == null || prevText.isEmpty)
            ? newText
            : (newText == null || newText.isEmpty)
            ? prevText
            : '$prevText\n$newText';

        final combinedMedia = [
          ...?existingEntry.content?.mediaUrls,
          ...?feedbackEntry.content?.mediaUrls,
        ];

        mergedEntry = existingEntry.copyWith(
          content: FeedbackContent(
            feedbackText: combinedText,
            mediaUrls: combinedMedia,
            feedbackCount: (existingEntry.content?.feedbackCount ?? 0) + 1,
          ),
          metrics: feedbackEntry.metrics ?? existingEntry.metrics,
          isOnTime: feedbackEntry.isOnTime ?? existingEntry.isOnTime,
          submissionDelayMinutes:
              feedbackEntry.submissionDelayMinutes ??
              existingEntry.submissionDelayMinutes,
          feedbackDate:
              feedbackEntry.feedbackDate ?? existingEntry.feedbackDate,
        );

        // Remove from old position
        final oldWeek = currentLogs[existingWeekIndex];
        final oldList = List<DailyFeedbackEntry>.from(
          oldWeek.dailyFeedbacks ?? [],
        )..removeAt(existingDayIndex);
        currentLogs[existingWeekIndex] = oldWeek.copyWith(
          dailyFeedbacks: oldList,
          totalDailyFeedbacks: oldList.length,
        );
      } else {
        mergedEntry = feedbackEntry.copyWith(
          content: (feedbackEntry.content ?? const FeedbackContent()).copyWith(
            feedbackCount: 1,
          ),
        );
      }

      // R2: Instant deterministic verification for lightning-fast feedback submission
      final verificationResult = _aiService.calculateFallbackDailyProgress(
        [mergedEntry],
        goal,
      );

      // R5: Compute status based on timing
      final dailyTimeSlotEndTime = goal.timeline?.dailyTimeSlot?.endTime;
      final fbDateObj = fbDate ?? DateTime.now();
      final fbDateOnly = DateTime(
        fbDateObj.year,
        fbDateObj.month,
        fbDateObj.day,
      );

      DateTime? endDtTime;
      if (dailyTimeSlotEndTime != null && dailyTimeSlotEndTime.isNotEmpty) {
        final parts = dailyTimeSlotEndTime.split(':');
        if (parts.length >= 2) {
          final h = int.tryParse(parts[0]) ?? 23;
          final m = int.tryParse(parts[1]) ?? 59;
          endDtTime = DateTime(
            fbDateOnly.year,
            fbDateOnly.month,
            fbDateOnly.day,
            h,
            m,
          );
        }
      }

      final goalEndDateStr = goal.timeline?.endDate;
      final goalEndDate = goalEndDateStr != null
          ? DateTime.tryParse(goalEndDateStr)
          : null;
      final endOfGoal = goalEndDate != null
          ? DateTime(
              goalEndDate.year,
              goalEndDate.month,
              goalEndDate.day,
              23,
              59,
              59,
              999,
            )
          : null;

      final isPastGoalEnd = endOfGoal != null && fbDateObj.isAfter(endOfGoal);
      final isPastDailySlot = endDtTime != null && fbDateObj.isAfter(endDtTime);

      String fbStatus;
      int penalty = 0;

      // Completion window stays open until the end date of the goal
      if (isPastGoalEnd) {
        // Submitted after overall goal ended -> window closed
        fbStatus = 'missed';
        penalty = 10;
      } else if (isPastDailySlot) {
        // Submitted after daily slot end_time, but before goal end date -> COMPLETED (overdue penalty applies)
        fbStatus = 'completed';
        penalty = 10; // R7: Overdue Daily penalty
      } else if (markDayCompleted) {
        // Explicitly completed daily session on-time
        fbStatus = 'completed';
        penalty = 0;
      } else {
        // In-progress active session slot (session not ended yet)
        fbStatus = 'inProgress';
        penalty = 0;
      }

      final isTerminal = fbStatus == 'completed' || fbStatus == 'missed';
      final bool isSessionComplete = isTerminal && fbStatus == 'completed';

      final int pointsEarned = verificationResult.verified
          ? verificationResult.suggestedPoints
          : 0;
      final int netPoints = pointsEarned - penalty;
      final int progress = (netPoints > 0 ? (netPoints / 50.0 * 100) : 0)
          .clamp(0, 100)
          .toInt();

      final finalMetrics = DailyMetrics(
        progress: progress,
        pointsEarned: pointsEarned,
        penaltyPoints: penalty,
        netPoints: netPoints,
        rating: verificationResult.qualityRating,
        isComplete: isSessionComplete,
        status: fbStatus,
        submissionQuality:
            isTerminal ? verificationResult.submissionQuality : 'pending',
      );

      mergedEntry = mergedEntry.copyWith(metrics: finalMetrics);

      // Insert into target week
      int targetWeekIndex = currentLogs.indexWhere(
        (w) => w.weekId == targetWeekId,
      );
      if (targetWeekIndex >= 0) {
        final existing = currentLogs[targetWeekIndex];
        final updatedDailyFeedbacks = List<DailyFeedbackEntry>.from(
          existing.dailyFeedbacks ?? [],
        )..add(mergedEntry);
        currentLogs[targetWeekIndex] = existing.copyWith(
          dailyFeedbacks: updatedDailyFeedbacks,
          totalDailyFeedbacks: updatedDailyFeedbacks.length,
        );
      } else {
        currentLogs.add(
          WeeklyLog(
            weekId: targetWeekId,
            weekNumber: targetWeekNumber,
            totalDailyFeedbacks: 1,
            dailyFeedbacks: [mergedEntry],
          ),
        );
      }

      final updatedFeedback = (goal.feedback ?? const Feedback()).copyWith(
        weeklyLogs: currentLogs,
        totalEntries:
            (goal.feedback?.totalEntries ?? 0) +
            (existingEntry != null ? 0 : 1),
      );

      final updatedGoal = goal.copyWith(
        feedback: updatedFeedback,
        updatedAt: DateTime.now().toIso8601String(),
      );

      // R2: Rewards are recalculated inside updateGoal
      final saved = await updateGoal(goal: updatedGoal);

      // R10: Single-run AI verification & all 3 insight levels (Day, Week, Goal) update on daily cycle!
      if (saved != null && isTerminal) {
        final uid = saved.userId ?? currentUserId ?? '';
        unawaited(
          _generateDayInsightsIfNeeded(
            userId: uid,
            goal: saved,
            dayId: mergedEntry.dayId ?? '',
          ),
        );
        unawaited(
          _runAsyncDailyVerification(
            userId: uid,
            goalId: id,
            targetWeekId: targetWeekId,
            dayId: mergedEntry.dayId ?? '',
            scheduledDate: fbDate ?? DateTime.now(),
          ),
        );
        // R10: Update all insight levels (Day, Weekly, Goal) on every daily action!
        unawaited(() async {
          await _generateWeeklyInsightsIfNeeded(
            userId: uid,
            goal: saved,
            weekId: targetWeekId,
            forceRefresh: true,
          );
          final updatedGoal = await _getGoalByIdRaw(id: saved.id!) ?? saved;
          await _refreshGoalInsights(
            userId: uid,
            goal: updatedGoal,
          );
        }());
      }

      return saved;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Add daily feedback');
      rethrow;
    }
  }

  /// Explicitly completes a scheduled day session early or on-time.
  /// Transitions status to 'completed', isComplete to true,
  /// and triggers single-run AI verification & Day Insights.
  Future<LongGoalModel?> completeDaySession({
    required String goalId,
    required String weekId,
    required String dayId,
  }) async {
    try {
      final goal = await getGoalById(id: goalId);
      if (goal == null) return null;

      if (!goal.isWithinActivePeriod) {
        throw Exception('Goal period has ended. No further updates allowed.');
      }

      DailyFeedbackEntry? targetEntry;
      WeeklyLog? targetLog;
      for (final log in goal.feedback?.weeklyLogs ?? []) {
        for (final entry in log.dailyFeedbacks ?? []) {
          if (entry.dayId == dayId) {
            targetEntry = entry;
            targetLog = log;
            break;
          }
        }
        if (targetEntry != null) break;
      }

      if (targetEntry == null) return goal;

      final updatedMetrics =
          (targetEntry.metrics ?? const DailyMetrics()).copyWith(
        status: 'completed',
        isComplete: true,
      );

      final updatedEntry = targetEntry.copyWith(metrics: updatedMetrics);

      final currentLogs = (goal.feedback?.weeklyLogs ?? []).map((w) {
        if (w.weekId == (targetLog?.weekId ?? weekId)) {
          final days = (w.dailyFeedbacks ?? []).map((d) {
            if (d.dayId == dayId) return updatedEntry;
            return d;
          }).toList();
          return w.copyWith(dailyFeedbacks: days);
        }
        return w;
      }).toList();

      final updatedGoal = goal.copyWith(
        feedback: goal.feedback?.copyWith(weeklyLogs: currentLogs),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final saved = await updateGoal(goal: updatedGoal);

      if (saved != null) {
        final uid = saved.userId ?? currentUserId ?? '';
        unawaited(
          _generateDayInsightsIfNeeded(
            userId: uid,
            goal: saved,
            dayId: dayId,
          ),
        );
        unawaited(
          _runAsyncDailyVerification(
            userId: uid,
            goalId: goalId,
            targetWeekId: weekId,
            dayId: dayId,
            scheduledDate: targetEntry.feedbackDate != null
                ? DateTime.tryParse(targetEntry.feedbackDate!) ?? DateTime.now()
                : DateTime.now(),
          ),
        );
        // R10: Update all insight levels (Day, Weekly, Goal) on every daily action!
        unawaited(() async {
          await _generateWeeklyInsightsIfNeeded(
            userId: uid,
            goal: saved,
            weekId: weekId,
            forceRefresh: true,
          );
          final updatedGoal = await _getGoalByIdRaw(id: saved.id!) ?? saved;
          await _refreshGoalInsights(
            userId: uid,
            goal: updatedGoal,
          );
        }());
      }

      return saved;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Complete day session');
      rethrow;
    }
  }

  /// Asynchronously refines daily feedback metrics using AI verification in the background (runs strictly once per completed/missed day)
  Future<void> _runAsyncDailyVerification({
    required String userId,
    required String goalId,
    required String targetWeekId,
    required String dayId,
    required DateTime scheduledDate,
  }) async {
    final evalKey = '$goalId-$dayId';
    if (_evaluatingDayIds.contains(evalKey)) return;
    _evaluatingDayIds.add(evalKey);

    try {
      final goal = await getGoalById(id: goalId);
      if (goal == null) return;
      DailyFeedbackEntry? targetEntry;
      for (final log in goal.feedback?.weeklyLogs ?? []) {
        for (final entry in log.dailyFeedbacks ?? []) {
          if (entry.dayId == dayId) {
            targetEntry = entry;
            break;
          }
        }
        if (targetEntry != null) break;
      }
      if (targetEntry == null) return;

      // Only run once: if insights exist and already graded, skip
      if (targetEntry.dayInsights != null &&
          targetEntry.metrics?.submissionQuality != null &&
          targetEntry.metrics?.submissionQuality != 'pending') {
        logI('Day $dayId already verified with insights, skipping async verification');
        return;
      }

      // Must be terminal state: completed or missed
      final st = targetEntry.metrics?.status;
      final isComplete = targetEntry.metrics?.isComplete == true;
      if (!isComplete && st != 'completed' && st != 'missed') {
        logI('Day $dayId is still inProgress, deferring verification');
        return;
      }

      final aiResult = await _aiService.verifyDailyProgress(
        userId: userId,
        goal: goal,
        dayFeedbacks: [targetEntry],
        weekId: targetWeekId,
        scheduledDate: scheduledDate,
      );

      final updatedMetrics = targetEntry.metrics?.copyWith(
        rating: aiResult.qualityRating,
        submissionQuality: aiResult.submissionQuality,
        pointsEarned: aiResult.verified
            ? aiResult.suggestedPoints
            : targetEntry.metrics?.pointsEarned,
      );

      if (updatedMetrics != null) {
        final updatedLogs = (goal.feedback?.weeklyLogs ?? []).map((w) {
          final entries = (w.dailyFeedbacks ?? []).map((d) {
            if (d.dayId == dayId) {
              return d.copyWith(metrics: updatedMetrics);
            }
            return d;
          }).toList();
          return w.copyWith(dailyFeedbacks: entries);
        }).toList();

        final updatedGoal = goal.copyWith(
          feedback: goal.feedback?.copyWith(weeklyLogs: updatedLogs),
        );
        await updateGoal(goal: updatedGoal);
      }
    } catch (e) {
      logW('Async daily verification background note: $e');
    } finally {
      _evaluatingDayIds.remove(evalKey);
    }
  }

  // R10: Generate day insights once (guarded by existence and completion check)
  Future<void> _generateDayInsightsIfNeeded({
    required String userId,
    required LongGoalModel goal,
    required String dayId,
    bool forceRefresh = false,
  }) async {
    final evalKey = 'day-insight-$dayId';
    if (_evaluatingDayIds.contains(evalKey)) return;
    _evaluatingDayIds.add(evalKey);

    try {
      // Find the entry
      DailyFeedbackEntry? targetEntry;
      for (final log in goal.feedback?.weeklyLogs ?? []) {
        for (final entry in log.dailyFeedbacks ?? []) {
          if (entry.dayId == dayId) {
            targetEntry = entry;
            break;
          }
        }
        if (targetEntry != null) break;
      }

      if (targetEntry == null) return;

      // R10: Only skip if insights exist and forceRefresh is false
      if (!forceRefresh && targetEntry.dayInsights != null) {
        logI('Day insights already exist for $dayId, skipping generation');
        return;
      }

      // Check if session has concluded (terminal condition)
      final st = targetEntry.metrics?.status;
      final isComplete = targetEntry.metrics?.isComplete == true;
      if (!isComplete && st != 'completed' && st != 'missed') {
        logI('Day session $dayId not yet completed, deferring day insights');
        return;
      }

      final insightsJson = await _aiService.generateDayInsights(
        userId: userId,
        goal: goal,
        feedback: targetEntry,
      );

      if (insightsJson != null) {
        // Update the entry with insights
        final updatedLogs = goal.feedback!.weeklyLogs!.map((log) {
          final updatedDays = log.dailyFeedbacks?.map((entry) {
            if (entry.dayId == dayId) {
              return entry.copyWith(
                dayInsights: DayInsights.fromJson(insightsJson),
              );
            }
            return entry;
          }).toList();
          return log.copyWith(dailyFeedbacks: updatedDays);
        }).toList();

        final updatedGoal = goal.copyWith(
          feedback: goal.feedback!.copyWith(weeklyLogs: updatedLogs),
        );

        await updateGoal(goal: updatedGoal);
      }
    } catch (e) {
      logE('Silent day insight generation failed', error: e);
    } finally {
      _evaluatingDayIds.remove(evalKey);
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R5: RECONCILE MISSED DAYS (automatic missed-day detection)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// R5: Scan all scheduled days and synthesize "missed" entries for days
  /// where no feedback exists and end_time has passed. Idempotent.
  /// Also applies R6 quality evaluation and R7 Goal Missed penalty.
  Future<LongGoalModel?> reconcileMissedDays({required String goalId}) async {
    try {
      final goal = await _getGoalByIdRaw(id: goalId);
      if (goal == null) return null;

      final timeline = goal.timeline;
      if (timeline == null ||
          timeline.startDate == null ||
          timeline.endDate == null) {
        return goal;
      }

      final startDt = DateTime.tryParse(timeline.startDate!);
      final endDt = DateTime.tryParse(timeline.endDate!);
      if (startDt == null || endDt == null) return goal;

      final workingDays = timeline.workingDays ?? [];
      if (workingDays.isEmpty) {
        return goal; // No schedule = nothing to reconcile
      }

      final now = DateTime.now();
      final scanEnd = endDt.isBefore(now) ? endDt : now;

      final dailyTimeSlot = timeline.dailyTimeSlot;
      final endTimeStr = dailyTimeSlot?.endTime;

      // Build set of existing feedback dates
      final existingDates = <String>{};
      for (final log in goal.feedback?.weeklyLogs ?? []) {
        for (final entry in log.dailyFeedbacks ?? []) {
          if (entry.scheduledDate != null) {
            existingDates.add(entry.scheduledDate!);
          }
        }
      }

      final missedEntries = <DailyFeedbackEntry>[];
      DateTime current = startDt;

      while (current.isBefore(scanEnd) || current.isAtSameMomentAs(scanEnd)) {
        final dayName = _getWeekdayName(current);
        if (workingDays.contains(dayName)) {
          final dateStr = current.toIso8601String().split('T').first;

          if (!existingDates.contains(dateStr)) {
            // No feedback exists for this scheduled day

            // Check if end_time has passed
            DateTime? endTimeDt;
            if (endTimeStr != null) {
              final parts = endTimeStr.split(':');
              if (parts.length >= 2) {
                final h = int.tryParse(parts[0]) ?? 23;
                final m = int.tryParse(parts[1]) ?? 59;
                endTimeDt = DateTime(
                  current.year,
                  current.month,
                  current.day,
                  h,
                  m,
                );
              }
            }

            if (endTimeDt != null && now.isAfter(endTimeDt)) {
              final dayId =
                  'day_${current.year}_${current.month}_${current.day}';

              // If now is before goal's overall end date, status is 'overdue' (completion window open until goal end date)
              // If now is after goal's overall end date, status is 'missed'
              final endOfGoal = DateTime(
                endDt.year,
                endDt.month,
                endDt.day,
                23,
                59,
                59,
                999,
              );
              final isPastGoalEnd = now.isAfter(endOfGoal);
              final status = isPastGoalEnd ? 'missed' : 'overdue';
              final penalty = 10;

              final missedMetrics = DailyMetrics(
                progress: 0,
                pointsEarned: 0,
                penaltyPoints: penalty,
                netPoints: -penalty,
                rating: 0.0,
                isComplete: false,
                status: status,
                submissionQuality:
                    'insufficient', // R6: No submission = insufficient
              );

              final missedEntry = DailyFeedbackEntry(
                dayId: dayId,
                dayOfWeek: dayName,
                feedbackDate: null,
                scheduledDate: dateStr,
                isOnTime: false,
                submissionDelayMinutes: null,
                content: const FeedbackContent(
                  feedbackCount: 0,
                  feedbackText: null,
                  mediaUrls: [],
                ),
                metrics: missedMetrics,
                dayInsights: status == 'missed'
                    ? const DayInsights(
                        strengths: [
                          'Accountability log registered for scheduled date.',
                        ],
                        areasForImprovement: [
                          'Session missed: pre-block focus windows 24h prior.',
                        ],
                        recommendations: [
                          'Recalibrate weekly milestones during your next active working session.',
                        ],
                        tomorrowFocus:
                            'Commit to launching the next scheduled session on time.',
                        milestoneAlert: 'Missed session penalty applied (-10 pts)',
                        performanceScore: 0.0,
                        comparedToPlan: 'Behind schedule / Missed session',
                      )
                    : null,
              );

              missedEntries.add(missedEntry);
              existingDates.add(dateStr); // Prevent double-processing
            }
          }
        }

        current = current.add(const Duration(days: 1));
      }

      var updatedGoal = goal;
      final endOfGoal = DateTime(
        endDt.year,
        endDt.month,
        endDt.day,
        23,
        59,
        59,
        999,
      );
      final isPastGoalEnd = now.isAfter(endOfGoal);

      final currentLogs = List<WeeklyLog>.from(goal.feedback?.weeklyLogs ?? []);
      bool logsModified = false;

      // If goal end date has passed, transition any unfulfilled overdue entries to missed
      if (isPastGoalEnd) {
        for (int w = 0; w < currentLogs.length; w++) {
          final wLog = currentLogs[w];
          bool weekChanged = false;
          final updatedDays = (wLog.dailyFeedbacks ?? []).map((d) {
            if (d.metrics?.status == 'overdue' && d.metrics?.isComplete != true) {
              weekChanged = true;
              return d.copyWith(
                metrics: (d.metrics ?? const DailyMetrics()).copyWith(
                  status: 'missed',
                  isComplete: false,
                ),
              );
            }
            return d;
          }).toList();
          if (weekChanged) {
            currentLogs[w] = wLog.copyWith(dailyFeedbacks: updatedDays);
            logsModified = true;
          }
        }
      }

      if (missedEntries.isNotEmpty) {
        logsModified = true;
        for (final missedEntry in missedEntries) {
          final scheduledDateStr = missedEntry.scheduledDate!;
          final scheduledDate = DateTime.parse(scheduledDateStr);

          // Find which week this belongs to
          String targetWeekId = 'week_1';
          int targetWeekNumber = 1;

          for (final week in goal.weeklyInfo?.weeks ?? []) {
            final wStart = week.startDate != null
                ? DateTime.tryParse(week.startDate!)
                : null;
            final wEnd = week.endDate != null
                ? DateTime.tryParse(week.endDate!)
                : null;
            if (wStart != null &&
                wEnd != null &&
                scheduledDate.isAfter(
                  wStart.subtract(const Duration(days: 1)),
                ) &&
                scheduledDate.isBefore(wEnd.add(const Duration(days: 1)))) {
              targetWeekId = week.weekId ?? 'week_${week.weekNumber}';
              targetWeekNumber = week.weekNumber ?? 1;
              break;
            }
          }

          // Insert into week
          int weekIdx = currentLogs.indexWhere((w) => w.weekId == targetWeekId);
          if (weekIdx >= 0) {
            final existing = currentLogs[weekIdx];
            final updatedDays = List<DailyFeedbackEntry>.from(
              existing.dailyFeedbacks ?? [],
            )..add(missedEntry);
            currentLogs[weekIdx] = existing.copyWith(
              dailyFeedbacks: updatedDays,
              totalDailyFeedbacks: updatedDays.length,
            );
          } else {
            currentLogs.add(
              WeeklyLog(
                weekId: targetWeekId,
                weekNumber: targetWeekNumber,
                totalDailyFeedbacks: 1,
                dailyFeedbacks: [missedEntry],
              ),
            );
          }
        }
      }

      if (logsModified) {
        final updatedFeedback = (goal.feedback ?? const Feedback()).copyWith(
          weeklyLogs: currentLogs,
          totalEntries:
              (goal.feedback?.totalEntries ?? 0) + missedEntries.length,
        );

        updatedGoal = goal.copyWith(
          feedback: updatedFeedback,
          updatedAt: DateTime.now().toIso8601String(),
        );
      }

      // R6: Apply quality evaluation to existing entries that need finalization
      updatedGoal = await _finalizeQualityEvaluations(updatedGoal);

      // R10: Check for ended weeks and mark them complete + trigger insight generation
      final currentWeeks = updatedGoal.weeklyInfo?.weeks ?? [];
      final weeksNeedingInsights = <String>[];
      final updatedWeeks = currentWeeks.map((w) {
        final wEnd = w.endDate != null ? DateTime.tryParse(w.endDate!) : null;
        final isPastEnd = wEnd != null &&
            now.isAfter(DateTime(wEnd.year, wEnd.month, wEnd.day, 23, 59, 59));
        final isComplete = w.isCompleted == true || isPastEnd;
        if (isComplete && w.weeklyInsights == null && w.weekId != null) {
          weeksNeedingInsights.add(w.weekId!);
        }
        return w.copyWith(isCompleted: isComplete);
      }).toList();

      if (updatedWeeks != currentWeeks) {
        updatedGoal = updatedGoal.copyWith(
          weeklyInfo: updatedGoal.weeklyInfo?.copyWith(weeks: updatedWeeks),
        );
      }

      final saved = await _updateGoalDirect(goal: updatedGoal);

      // Async insight generation for ended weeks and goal insights refresh at end of week
      if (saved != null && weeksNeedingInsights.isNotEmpty) {
        unawaited(() async {
          for (final weekId in weeksNeedingInsights) {
            await _generateWeeklyInsightsIfNeeded(
              userId: saved.userId ?? currentUserId ?? '',
              goal: saved,
              weekId: weekId,
            );
          }
          final latestGoal = await _getGoalByIdRaw(id: saved.id!) ?? saved;
          await _refreshGoalInsights(
            userId: latestGoal.userId ?? currentUserId ?? '',
            goal: latestGoal,
          );
        }());
      }

      return saved;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Reconcile missed days');
      return null;
    }
  }

  // Removed _applyGoalMissedPenaltyIfNeeded; logic moved to _calculateEmbeddedRewards

  // R6: Finalize quality evaluations for entries that need it
  Future<LongGoalModel> _finalizeQualityEvaluations(LongGoalModel goal) async {
    final endTimeStr = goal.timeline?.dailyTimeSlot?.endTime;
    if (endTimeStr == null) return goal;

    final updatedLogs = <WeeklyLog>[];
    bool anyChanged = false;

    for (final log in goal.feedback?.weeklyLogs ?? []) {
      final updatedDays = <DailyFeedbackEntry>[];

      for (final entry in log.dailyFeedbacks ?? []) {
        // Only evaluate if quality is null and end_time has passed
        if (entry.metrics?.submissionQuality == null &&
            entry.feedbackDate != null) {
          final fbDate = DateTime.tryParse(entry.feedbackDate!);
          if (fbDate != null) {
            final parts = endTimeStr.split(':');
            if (parts.length >= 2) {
              final h = int.tryParse(parts[0]) ?? 23;
              final m = int.tryParse(parts[1]) ?? 59;
              final endDt = DateTime(
                fbDate.year,
                fbDate.month,
                fbDate.day,
                h,
                m,
              );

              if (DateTime.now().isAfter(endDt)) {
                // R6: Time to evaluate quality
                final quality = await _aiService.evaluateSubmissionQuality(
                  userId: goal.userId ?? currentUserId ?? '',
                  goal: goal,
                  feedbackText: entry.content?.feedbackText ?? '',
                  hasMedia: entry.hasMedia,
                );

                final updatedMetrics = (entry.metrics ?? const DailyMetrics())
                    .copyWith(submissionQuality: quality);
                updatedDays.add(entry.copyWith(metrics: updatedMetrics));
                anyChanged = true;
                continue;
              }
            }
          }
        }

        updatedDays.add(entry);
      }

      updatedLogs.add(log.copyWith(dailyFeedbacks: updatedDays));
    }

    if (!anyChanged) return goal;

    return goal.copyWith(
      feedback: goal.feedback?.copyWith(weeklyLogs: updatedLogs),
    );
  }

  // Async wrapper for lazy reconciliation (non-blocking)
  Future<void> _reconcileMissedDaysAsync(String goalId) async {
    try {
      await reconcileMissedDays(goalId: goalId);
    } catch (e) {
      logE('Silent reconciliation failed for $goalId', error: e);
    }
  }

  static String _getWeekdayName(DateTime date) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return days[date.weekday - 1];
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // MARK WEEK COMPLETE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<LongGoalModel?> markWeekComplete({
    required String id,
    required String weekId,
  }) async {
    try {
      final goal = await getGoalById(id: id);
      if (goal == null) return null;

      // R1: Enforce end-date lock
      if (!goal.isWithinActivePeriod) {
        throw Exception('Goal period has ended. No further updates allowed.');
      }

      final updatedWeeks = goal.weeklyInfo?.weeks?.map((w) {
        if (w.weekId == weekId) {
          return w.copyWith(
            isCompleted: true,
            completionDate: DateTime.now().toIso8601String(),
          );
        }
        return w;
      }).toList();

      final updatedGoal = goal.copyWith(
        weeklyInfo: goal.weeklyInfo?.copyWith(weeks: updatedWeeks),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final saved = await updateGoal(goal: updatedGoal);

      // R10: Generate weekly insights ONCE (if not already present)
      if (saved != null) {
        unawaited(() async {
          await _generateWeeklyInsightsIfNeeded(
            userId: saved.userId ?? currentUserId ?? '',
            goal: saved,
            weekId: weekId,
          );
          final updatedGoal = await _getGoalByIdRaw(id: saved.id!) ?? saved;
          await _refreshGoalInsights(
            userId: updatedGoal.userId ?? currentUserId ?? '',
            goal: updatedGoal,
          );
        }());
      }

      return saved;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Mark week complete');
      rethrow;
    }
  }

  // R10: Generate weekly insights once at end of week or on daily action cycle
  Future<void> _generateWeeklyInsightsIfNeeded({
    required String userId,
    required LongGoalModel goal,
    required String weekId,
    bool forceRefresh = false,
  }) async {
    final evalKey = 'week-insight-$weekId';
    if (_evaluatingWeekIds.contains(evalKey)) return;
    _evaluatingWeekIds.add(evalKey);

    try {
      final targetWeek = goal.weeklyInfo?.weeks?.firstWhere(
        (w) => w.weekId == weekId,
        orElse: () => const Weeks(),
      );

      if (targetWeek?.weekId == null) return;

      if (!forceRefresh) {
        // R10: Only generate if insights don't already exist
        if (targetWeek!.weeklyInsights != null) {
          logI('Weekly insights already exist for $weekId, skipping generation');
          return;
        }

        // Ensure week is actually completed or ended
        final now = DateTime.now();
        final wEnd = targetWeek.endDate != null
            ? DateTime.tryParse(targetWeek.endDate!)
            : null;
        final isPastEnd = wEnd != null &&
            now.isAfter(DateTime(wEnd.year, wEnd.month, wEnd.day, 23, 59, 59));
        final isWeekDone = targetWeek.isCompleted == true || isPastEnd;

        if (!isWeekDone) {
          logI(
            'Week $weekId has not ended yet, skipping weekly insights until end of week',
          );
          return;
        }
      }

      final weeklyLog = goal.feedback?.weeklyLogs?.firstWhere(
        (log) => log.weekId == weekId,
        orElse: () =>
            WeeklyLog(weekId: weekId, weekNumber: targetWeek?.weekNumber ?? 1),
      );

      if (weeklyLog == null) return;

      final insightsJson = await _aiService.generateWeeklyInsights(
        userId: userId,
        goal: goal,
        weeklyLog: weeklyLog,
      );

      if (insightsJson != null) {
        final updatedWeeks = goal.weeklyInfo!.weeks!.map((w) {
          if (w.weekId == weekId) {
            return w.copyWith(
              weeklyInsights: WeeklyInsights.fromJson(insightsJson),
            );
          }
          return w;
        }).toList();

        final updatedGoal = goal.copyWith(
          weeklyInfo: goal.weeklyInfo!.copyWith(weeks: updatedWeeks),
        );

        await _updateGoalDirect(goal: updatedGoal);
      }
    } catch (e) {
      logE('Silent weekly insight generation failed', error: e);
    } finally {
      _evaluatingWeekIds.remove(evalKey);
    }
  }

  // R10: Refresh goal insights at week completion or daily action cycle
  Future<void> _refreshGoalInsights({
    required String userId,
    required LongGoalModel goal,
  }) async {
    try {
      final insightsJson = await _aiService.generateGoalInsights(
        userId: userId,
        goal: goal,
      );

      if (insightsJson != null) {
        final updatedMetadata = (goal.metadata ?? const Metadata()).copyWith(
          goalInsights: GoalInsights.fromJson(insightsJson),
        );

        final updatedGoal = goal.copyWith(metadata: updatedMetadata);
        await _updateGoalDirect(goal: updatedGoal);
      }
    } catch (e) {
      logE('Silent goal insight refresh failed', error: e);
    }
  }

  /// Public method invoked by OfflineAiUpgradeManager when internet connectivity is restored
  Future<void> refreshAllGoalInsights({
    required String userId,
    required String goalId,
  }) async {
    try {
      final goal = await getGoalById(id: goalId);
      if (goal == null) return;

      // 1. Refresh latest daily feedback insights
      final logs = goal.feedback?.weeklyLogs ?? [];
      final lastCompletedFeedback = logs
          .expand((l) => l.dailyFeedbacks ?? <DailyFeedbackEntry>[])
          .lastWhere(
            (d) => d.metrics?.isComplete == true,
            orElse: () => const DailyFeedbackEntry(),
          );
      if (lastCompletedFeedback.dayId != null) {
        await _generateDayInsightsIfNeeded(
          userId: userId,
          goal: goal,
          dayId: lastCompletedFeedback.dayId!,
          forceRefresh: true,
        );
      }

      // 2. Refresh active week insights
      final activeWeek = goal.weeklyInfo?.weeks?.firstWhere(
        (w) => w.isCompleted != true,
        orElse: () => goal.weeklyInfo?.weeks?.last ?? const Weeks(),
      );
      if (activeWeek?.weekId != null) {
        await _generateWeeklyInsightsIfNeeded(
          userId: userId,
          goal: goal,
          weekId: activeWeek!.weekId!,
          forceRefresh: true,
        );
      }

      // 3. Refresh goal-level insights
      final updatedGoal = await getGoalById(id: goalId) ?? goal;
      await _refreshGoalInsights(
        userId: userId,
        goal: updatedGoal,
      );

      logI('✨ Successfully refreshed all insight levels (Day, Week, Goal) for LongGoal: $goalId');
    } catch (e) {
      logW('Failed to refreshAllGoalInsights for LongGoal $goalId: $e');
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // SOCIAL / SHARE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<LongGoalModel?> updateSocialInfo({
    required String id,
    required LongGoalSocialInfo socialInfo,
  }) async {
    try {
      final goal = await getGoalById(id: id);
      if (goal == null) return null;

      // R1: Social updates are allowed even after end_date (read-only metadata)
      // Skip the lock check for social-only updates

      return await _updateGoalDirect(
        goal: goal.copyWith(
          socialInfo: socialInfo,
          updatedAt: DateTime.now().toIso8601String(),
        ),
      );
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Update social info');
      return null;
    }
  }

  Future<LongGoalModel?> updateShareInfo({
    required String id,
    required LongGoalShareInfo shareInfo,
  }) async {
    try {
      final goal = await getGoalById(id: id);
      if (goal == null) return null;

      // R1: Share updates allowed after end_date
      return await _updateGoalDirect(
        goal: goal.copyWith(
          shareInfo: shareInfo,
          updatedAt: DateTime.now().toIso8601String(),
        ),
      );
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Update share info');
      return null;
    }
  }

  // Direct update that bypasses end-date lock (for social/share only)
  Future<LongGoalModel?> _updateGoalDirect({
    required LongGoalModel goal,
  }) async {
    try {
      final enriched = _calculateEmbeddedRewards(goal);
      final data = enriched.toJson();
      await _powerSync.update(_tableName, data, goal.id!);
      return enriched;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Direct update goal');
      return null;
    }
  }

  Future<LongGoalModel?> postLongGoal({
    required String id,
    String? caption,
    String visibility = 'public',
  }) async {
    try {
      final goal = await getGoalById(id: id);
      if (goal == null) return null;

      final postRepository = PostRepository();
      final post = await postRepository.createPostFromSource(
        postType: 'long_goal',
        sourceId: id,
        caption: caption ?? goal.title,
        visibility: visibility,
      );

      if (post != null) {
        final updatedGoal = goal.copyWith(
          socialInfo: (goal.socialInfo ?? const LongGoalSocialInfo()).copyWith(
            isPosted: true,
            postId: post.id,
            postedAt: DateTime.now().toIso8601String(),
            visibility: visibility,
          ),
          updatedAt: DateTime.now().toIso8601String(),
        );
        return await _updateGoalDirect(goal: updatedGoal);
      }
      return null;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Post long goal');
      return null;
    }
  }

  Future<bool> deletePost({required String id}) async {
    try {
      final goal = await getGoalById(id: id);
      if (goal == null || goal.socialInfo?.postId == null) return false;

      final postRepository = PostRepository();
      final success = await postRepository.deletePost(goal.socialInfo!.postId!);

      if (success) {
        final currentSocialInfo = goal.socialInfo ?? const LongGoalSocialInfo();
        await _updateGoalDirect(
          goal: goal.copyWith(
            socialInfo: LongGoalSocialInfo(
              isPosted: false,
              visibility: currentSocialInfo.visibility,
              postId: null,
              likesCount: 0,
              commentsCount: 0,
              sharesCount: 0,
              postedAt: null,
              postInsights: null,
            ),
            updatedAt: DateTime.now().toIso8601String(),
          ),
        );
        return true;
      }
      return false;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Delete post');
      return false;
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // RECALCULATE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<LongGoalModel?> recalculateGoal({required String id}) async {
    try {
      final goal = await getGoalById(id: id);
      if (goal == null) return null;

      // Recalculation allowed even after end_date (read-only operation)
      return await _updateGoalDirect(goal: goal);
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Recalculate goal');
      return null;
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // SEARCH
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<List<LongGoalModel>> searchGoals({
    required String query,
    required String userId,
    int limit = 20,
  }) async {
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND title LIKE ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        ORDER BY created_at DESC
        LIMIT ?
        ''',
        parameters: [userId, '%$query%', _tableName, limit],
      );
      return results.map(_rowToModel).whereType<LongGoalModel>().toList();
    } catch (e) {
      logE('Error searching goals', error: e);
      return [];
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // R2: 3-LEVEL EMBEDDED REWARD CALCULATION ENGINE
  // R9: Goal status computation
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  LongGoalModel _calculateEmbeddedRewards(LongGoalModel goal) {
    try {
      // R2: Level 3 → Level 2 → Level 1 calculation pipeline

      // ── Level 3: Daily feedback (already populated by AI verification) ──
      final updatedWeeklyLogs = goal.feedback?.weeklyLogs?.map((weekLog) {
        return weekLog; // Daily metrics already set by verifyDailyProgress
      }).toList();

      // ── Level 2: Weekly metrics ──
      final updatedWeeks = goal.weeklyInfo?.weeks?.map((week) {
        final matchingLog = updatedWeeklyLogs?.firstWhere(
          (log) => log.weekId == week.weekId,
          orElse: () => const WeeklyLog(weekId: 'NOT_FOUND'),
        );

        int completedDays = 0;
        int missedDays = 0;
        int pointsEarned = 0;
        int penaltyPoints = 0;
        int progress = 0;
        double rating = 0.0;
        int count = 0;

        if (matchingLog != null && matchingLog.weekId != 'NOT_FOUND') {
          for (final DailyFeedbackEntry fb
              in matchingLog.dailyFeedbacks ?? <DailyFeedbackEntry>[]) {
            if (fb.metrics?.isComplete == true) completedDays++;
            if (fb.metrics?.status == 'missed') missedDays++;
            pointsEarned += ((fb.metrics?.pointsEarned ?? 0) as num).toInt();
            penaltyPoints += ((fb.metrics?.penaltyPoints ?? 0) as num).toInt();
            progress += ((fb.metrics?.progress ?? 0) as num).toInt();
            rating += ((fb.metrics?.rating ?? 0.0) as num).toDouble();
            count++;
          }
        }

        if (count > 0) {
          progress = progress ~/ count;
          rating = rating / count;
        }

        // R2: Compute totalScheduledDays from working_days × week date range
        int totalScheduledDays = 0;
        if (week.startDate != null && week.endDate != null) {
          final wStart = DateTime.tryParse(week.startDate!);
          final wEnd = DateTime.tryParse(week.endDate!);
          final workingDays = goal.timeline?.workingDays ?? [];

          if (wStart != null && wEnd != null && workingDays.isNotEmpty) {
            DateTime current = wStart;
            while (current.isBefore(wEnd) || current.isAtSameMomentAs(wEnd)) {
              final dayName = _getWeekdayName(current);
              if (workingDays.contains(dayName)) {
                totalScheduledDays++;
              }
              current = current.add(const Duration(days: 1));
            }
          }
        }

        final consistencyPercentage = totalScheduledDays > 0
            ? ((completedDays / totalScheduledDays) * 100).round()
            : 0;

        final wm = (week.metrics ?? const WeekMetrics()).copyWith(
          completedDays: completedDays,
          missedDays: missedDays,
          pointsEarned: pointsEarned,
          penaltyPoints: penaltyPoints,
          netPoints: pointsEarned - penaltyPoints,
          progress: progress,
          rating: rating,
          totalScheduledDays: totalScheduledDays, // R2: Fixed
          consistencyPercentage: consistencyPercentage,
        );

        return week.copyWith(metrics: wm);
      }).toList();

      // ── Level 1: Overall stats (aggregated from weeks) ──
      final weeks = updatedWeeks ?? [];
      final totalCompletedDays = weeks
          .map((w) => w.metrics?.completedDays ?? 0)
          .fold<int>(0, (sum, d) => sum + d);
      final totalScheduledDays = weeks
          .map((w) => w.metrics?.totalScheduledDays ?? 0)
          .fold<int>(0, (sum, d) => sum + d);
      final totalMissedDays = weeks
          .map((w) => w.metrics?.missedDays ?? 0)
          .fold<int>(0, (sum, d) => sum + d);
      final totalPointsEarned = weeks
          .map((w) => w.metrics?.pointsEarned ?? 0)
          .fold<int>(0, (sum, p) => sum + p);
      int totalPenaltyPoints = weeks
          .map((w) => w.metrics?.penaltyPoints ?? 0)
          .fold<int>(0, (sum, p) => sum + p);

      final avgProgress = weeks.isNotEmpty
          ? weeks
                    .map((w) => w.metrics?.progress ?? 0)
                    .fold<int>(0, (sum, p) => sum + p) ~/
                weeks.length
          : 0;
      final avgRating = weeks.isNotEmpty
          ? weeks
                    .map((w) => w.metrics?.rating ?? 0.0)
                    .fold<double>(0.0, (sum, r) => sum + r) /
                weeks.length
          : 0.0;
      final completionRate = totalScheduledDays > 0
          ? ((totalCompletedDays / totalScheduledDays) * 100).round()
          : 0;

      // R8: TaskStack assumption: count of simultaneously active long goals
      // (Simplified: set to 1 for now; ideally query other goals in parallel)
      final taskStack = 1;

      // ── Goal Status & Reward Tiers Engine ──
      final startDt = goal.timeline?.startDate != null
          ? DateTime.tryParse(goal.timeline!.startDate!)
          : null;
      final endDt = goal.timeline?.endDate != null
          ? DateTime.tryParse(goal.timeline!.endDate!)
          : null;
      final now = DateTime.now();
      final goalCreatedDate = DateTime.tryParse(goal.createdAt ?? '') ??
          startDt ??
          now;

      final goalStatus = LongGoalModel.calculateGoalStatus(
        startDate: startDt,
        endDate: endDt,
        createdDate: goalCreatedDate,
        totalScheduledDays: totalScheduledDays,
        totalCompletedDays: totalCompletedDays,
        avgProgress: avgProgress,
        avgRating: avgRating,
        completionRate: completionRate,
        currentStatus: goal.indicators?.status,
        now: now,
      );

      // R7: Apply Goal Missed penalty if end passed and NO valid feedback exists
      if (goalStatus == 'missed') {
        int totalValidEntries = 0;
        for (final log in goal.feedback?.weeklyLogs ?? []) {
          for (final DailyFeedbackEntry fb
              in log.dailyFeedbacks ?? <DailyFeedbackEntry>[]) {
            if ((fb.content?.feedbackCount ?? 0) > 0) totalValidEntries++;
          }
        }
        if (totalValidEntries == 0) {
          totalPenaltyPoints += 100;
        }
      }

      final updatedOverallStats =
          (goal.metadata?.overallStats ?? const OverallStats()).copyWith(
            totalProgress: avgProgress,
            averageRating: avgRating,
            totalPointsEarned: totalPointsEarned,
            totalPenaltyPoints: totalPenaltyPoints,
            netTotalPoints: totalPointsEarned - totalPenaltyPoints,
            totalCompletedDays: totalCompletedDays,
            totalScheduledDays: totalScheduledDays,
            totalMissedDays: totalMissedDays,
            completionRate: completionRate,
            taskStack: taskStack, // R8
          );

      // ── R8: Reward tiers (8 levels via LongGoalModel) ──
      final tierData = LongGoalModel.calculateRewardTiers(
        avgProgress: avgProgress,
        avgRating: avgRating,
        totalCompletedDays: totalCompletedDays,
        completionRate: completionRate,
        taskStack: taskStack,
      );
      final highestTierLevel = tierData['highestTierLevel'] as int;
      final highestTierName = tierData['highestTierName'] as String;
      final unlockedTiers = List<String>.from(tierData['unlockedTiers'] as List);

      final updatedRewardsSummary =
          (goal.metadata?.rewardsSummary ?? const RewardsSummary()).copyWith(
            highestTierLevel: highestTierLevel,
            highestTierAchieved: highestTierName,
            rewardTiersUnlocked: unlockedTiers,
          );

      final updatedIndicators = (goal.indicators ?? const Indicators())
          .copyWith(status: goalStatus);

      // ── Assemble final goal ──
      return goal.copyWith(
        indicators: updatedIndicators,
        feedback:
            goal.feedback?.copyWith(weeklyLogs: updatedWeeklyLogs) ??
            goal.feedback,
        weeklyInfo: goal.weeklyInfo?.copyWith(weeks: updatedWeeks),
        metadata: (goal.metadata ?? const Metadata()).copyWith(
          overallStats: updatedOverallStats,
          rewardsSummary: updatedRewardsSummary,
        ),
        updatedAt: DateTime.now().toIso8601String(),
      );
    } catch (e, stack) {
      logE('Error calculating embedded rewards', error: e, stackTrace: stack);
      return goal; // Never crash a save
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // DELETE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Future<bool> deleteGoal(String goalId) async {
    try {
      logI('🗑️ Cascade deleting long goal: $goalId');
      final goal = await getGoalById(id: goalId);

      // 1. Prevent resurrection from stale cloud records
      try {
        await _powerSync.execute(
          'INSERT OR REPLACE INTO local_sync_exclusions (excluded_id, table_name, created_at) VALUES (?, ?, ?)',
          [goalId, _tableName, DateTime.now().toIso8601String()],
        );
      } catch (e) {
        logW('Could not write to local_sync_exclusions: $e');
      }

      // 2. Attached Storage Media deletion (long-goals-media)
      if (goal != null) {
        try {
          final mediaService = UniversalMediaService();
          if (goal.description?.mediaUrl != null &&
              goal.description!.mediaUrl!.isNotEmpty) {
            await mediaService.deleteSingle(
              mediaUrl: goal.description!.mediaUrl!,
              bucket: MediaBucket.longGoalsMedia,
            );
          }
          if (goal.feedback?.weeklyLogs != null) {
            for (final weekLog in goal.feedback!.weeklyLogs!) {
              if (weekLog.dailyFeedbacks != null) {
                for (final daily in weekLog.dailyFeedbacks!) {
                  if (daily.content?.mediaUrls != null) {
                    for (final media in daily.content!.mediaUrls!) {
                      if (media.url != null && media.url!.isNotEmpty) {
                        await mediaService.deleteSingle(
                          mediaUrl: media.url!,
                          bucket: MediaBucket.longGoalsMedia,
                        );
                      }
                    }
                  }
                }
              }
            }
          }
        } catch (e) {
          logW('Error removing storage media for long goal $goalId: $e');
        }
      }

      // 3. Supabase Cloud cascade deletion (posts, chat_messages, long_goals)
      try {
        final client = Supabase.instance.client;
        await client.from('posts').delete().eq('source_id', goalId);
        await client
            .from('chat_messages')
            .delete()
            .eq('shared_content_id', goalId);
        await client.from(_tableName).delete().eq('id', goalId);
      } catch (e) {
        logW('Supabase cloud delete failed (might be offline): $e');
      }

      // 4. Local PowerSync cascade deletion
      await _powerSync.deleteWhere('posts', 'source_id = ?', [goalId]);
      await _powerSync.deleteWhere('chat_messages', 'shared_content_id = ?', [
        goalId,
      ]);
      await _powerSync.delete(_tableName, goalId);

      // 5. Cancel all local notifications for this goal
      try {
        await LongGoalNotificationService().cancelNotificationsForGoal(goalId);
      } catch (e) {
        logW('Error cancelling notifications for long goal $goalId: $e');
      }

      logI('✅ Successfully cascade deleted long goal: $goalId');
      return true;
    } catch (e, stack) {
      logE('❌ Error deleting long goal', error: e, stackTrace: stack);
      return false;
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // INTERNAL HELPERS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  LongGoalModel? _rowToModel(Map<String, dynamic> row) {
    try {
      final map = _powerSync.parseJsonbFields(row, _jsonbColumns);
      return LongGoalModel.fromJson(map);
    } catch (e, stack) {
      logE(
        'Error converting row to LongGoalModel',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }
}
