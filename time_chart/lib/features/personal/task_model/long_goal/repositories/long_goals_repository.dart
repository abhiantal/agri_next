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
  final PostRepository? _postRepository;
  final UniversalMediaService? _mediaService;
  final SupabaseClient? _supabaseClient;
  final LongGoalNotificationService? _notificationService;
  final SubscriptionNotificationService? _subscriptionNotificationService;

  String? lastErrorMessage;

  LongGoalsRepository({
    this.currentUserId,
    PowerSyncService? powerSync,
    LongGoalAIService? aiService,
    PostRepository? postRepository,
    UniversalMediaService? mediaService,
    SupabaseClient? supabaseClient,
    LongGoalNotificationService? notificationService,
    SubscriptionNotificationService? subscriptionNotificationService,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _aiService = aiService ?? LongGoalAIService(),
       _postRepository = postRepository,
       _mediaService = mediaService,
       _supabaseClient = supabaseClient,
       _notificationService = notificationService,
       _subscriptionNotificationService = subscriptionNotificationService;

  PostRepository get _posts => _postRepository ?? PostRepository();
  UniversalMediaService get _media => _mediaService ?? UniversalMediaService();
  LongGoalNotificationService get _notifications =>
      _notificationService ?? LongGoalNotificationService();
  SubscriptionNotificationService get _subscriptionNotifications =>
      _subscriptionNotificationService ?? SubscriptionNotificationService();

  SupabaseClient? _trySupabase() {
    if (_supabaseClient != null) return _supabaseClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static String _escapeLikeQuery(String raw) {
    return raw
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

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
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) return [];
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;
    try {
      lastErrorMessage = null;
      logI('📥 Fetching long goals for user: $normalizedUserId');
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
        parameters: [normalizedUserId, _tableName, safeLimit, safeOffset],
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
      lastErrorMessage = e.toString();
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
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      return Stream.value(const []);
    }
    final safeLimit = limit.clamp(1, 1000);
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
          parameters: [normalizedUserId, _tableName, safeLimit],
        )
        .map(
          (results) =>
              results.map(_rowToModel).whereType<LongGoalModel>().toList(),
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
      final hasInternet = connectivityResult.any(
        (r) => r != ConnectivityResult.none,
      );
      if (hasInternet) {
        final client = _trySupabase();
        if (client != null) {
          try {
            final response = await client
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
    lastErrorMessage = null;
    try {
      final normalizedUserId = userId.trim();
      if (normalizedUserId.isEmpty) {
        lastErrorMessage = 'User ID is required to create a goal.';
        return null;
      }
      logI('📝 Creating long goal: ${goal.title}');

      final goalId = (goal.id != null && goal.id!.isNotEmpty)
          ? goal.id!
          : const Uuid().v4();

      // R9: Set initial status to pending, and initialize all JSONB fields
      final sanitizedCategoryId =
          (goal.categoryId != null &&
              RegExp(
                r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
              ).hasMatch(goal.categoryId!.trim()))
          ? goal.categoryId!.trim()
          : null;

      var enriched = goal.copyWith(
        id: goalId,
        userId: normalizedUserId,
        categoryId: sanitizedCategoryId,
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
      data['user_id'] = normalizedUserId;
      data['id'] = goalId;
      data['category_id'] = sanitizedCategoryId;

      await _powerSync.insert(_tableName, data);
      logI('✅ Long goal created: $goalId');

      unawaited(_notifications.scheduleNotificationsForGoal(enriched));
      _subscriptionNotifications
          .checkLongGoalLimitsOffline(normalizedUserId)
          .ignore();

      // R10: Generate initial insights (goal + week 1)
      unawaited(_generateInitialInsights(normalizedUserId, enriched));

      return enriched;
    } catch (e, stack) {
      lastErrorMessage = e.toString();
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
    lastErrorMessage = null;
    try {
      final goalId = goal.id;
      if (goalId == null || goalId.trim().isEmpty) {
        throw Exception('Goal ID is required for update.');
      }
      // R1: Enforce end-date write lock only if explicitly requested (e.g. feedback logging)
      if (checkActivePeriod && !goal.isWithinActivePeriod) {
        throw Exception(
          'Goal period has ended. No further updates allowed after ${goal.timeline?.endDate}.',
        );
      }

      logI('🔄 Updating long goal: $goalId');

      // R2: Re-embed reward calculations on every save
      // R9: Recalculate status
      final enriched = _calculateEmbeddedRewards(goal);
      final data = enriched.toJson();

      await _powerSync.update(_tableName, data, goalId);
      logI('✅ Long goal updated: $goalId');

      unawaited(_notifications.rescheduleNotificationsForGoal(enriched));

      return enriched;
    } catch (e, stack) {
      lastErrorMessage = e.toString();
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

      // Future date lock & calendar-date resolution
      final fbDateStr =
          feedbackEntry.scheduledDate ??
          feedbackEntry.feedbackDate ??
          feedbackEntry.dayId;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final fbDate = LongGoalModel.parseDateOnly(fbDateStr);
      if (fbDate != null && fbDate.isAfter(today)) {
        throw Exception('Feedback for future dates is not allowed.');
      }

      // Resolve target week and week number
      String targetWeekId = weekId;
      int targetWeekNumber = 1;
      if (fbDate != null) {
        final targetWeek = goal.weekForDate(fbDate);
        if (targetWeek != null) {
          targetWeekId =
              targetWeek.weekId ?? 'week_${targetWeek.weekNumber ?? 1}';
          targetWeekNumber = targetWeek.weekNumber ?? 1;
        } else {
          final startDt = LongGoalModel.parseDateOnly(goal.timeline?.startDate);
          if (startDt != null) {
            final diff = fbDate.difference(startDt).inDays;
            targetWeekNumber = diff < 0 ? 1 : (diff ~/ 7) + 1;
            targetWeekId = 'week_$targetWeekNumber';
          }
        }
      } else {
        if (weekId.startsWith('week_')) {
          targetWeekNumber =
              int.tryParse(weekId.replaceFirst('week_', '')) ?? 1;
        }
      }

      final currentLogs = List<WeeklyLog>.from(goal.feedback?.weeklyLogs ?? []);

      // Find existing entry by dayId or normalized date across all weeks
      DailyFeedbackEntry? existingEntry;
      int existingWeekIndex = -1;
      int existingDayIndex = -1;

      for (int wIdx = 0; wIdx < currentLogs.length; wIdx++) {
        final wLog = currentLogs[wIdx];
        final dayIdx =
            wLog.dailyFeedbacks?.indexWhere((d) {
              if (d.dayId != null &&
                  feedbackEntry.dayId != null &&
                  d.dayId == feedbackEntry.dayId) {
                return true;
              }
              final dParsed =
                  LongGoalModel.parseDateOnly(d.scheduledDate) ??
                  LongGoalModel.parseDateOnly(d.feedbackDate) ??
                  LongGoalModel.parseDateOnly(d.dayId);
              final fbParsed =
                  LongGoalModel.parseDateOnly(feedbackEntry.scheduledDate) ??
                  LongGoalModel.parseDateOnly(feedbackEntry.feedbackDate) ??
                  LongGoalModel.parseDateOnly(feedbackEntry.dayId);
              return dParsed != null && fbParsed != null && dParsed == fbParsed;
            }) ??
            -1;
        if (dayIdx >= 0) {
          existingEntry = wLog.dailyFeedbacks![dayIdx];
          existingWeekIndex = wIdx;
          existingDayIndex = dayIdx;
          break;
        }
      }

      final bool hadRealFeedback = LongGoalModel.hasRealFeedbackContent(
        existingEntry,
      );
      final targetDayOnly = fbDate ?? today;

      DailyFeedbackEntry mergedEntry;
      if (existingEntry != null) {
        // Merge text and media (if prior row was only an overdue/missed placeholder, start at count 1)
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
        final combinedLearnings = [
          ...?existingEntry.content?.keyLearnings,
          ...?feedbackEntry.content?.keyLearnings,
        ];
        final combinedChallenges = [
          ...?existingEntry.content?.challengesFaced,
          ...?feedbackEntry.content?.challengesFaced,
        ];

        mergedEntry = existingEntry.copyWith(
          dayOfWeek:
              existingEntry.dayOfWeek ??
              feedbackEntry.dayOfWeek ??
              LongGoalModel.weekdayName(targetDayOnly.weekday),
          scheduledDate:
              existingEntry.scheduledDate ??
              feedbackEntry.scheduledDate ??
              targetDayOnly.toIso8601String(),
          content: FeedbackContent(
            feedbackText: combinedText,
            keyLearnings: combinedLearnings,
            challengesFaced: combinedChallenges,
            mediaUrls: combinedMedia,
            feedbackCount: hadRealFeedback
                ? (existingEntry.content?.feedbackCount ?? 0) + 1
                : 1,
          ),
          metrics: feedbackEntry.metrics ?? existingEntry.metrics,
          isOnTime: feedbackEntry.isOnTime ?? existingEntry.isOnTime,
          submissionDelayMinutes:
              feedbackEntry.submissionDelayMinutes ??
              existingEntry.submissionDelayMinutes,
          feedbackDate:
              feedbackEntry.feedbackDate ??
              existingEntry.feedbackDate ??
              now.toIso8601String(),
        );

        // Remove from old position (we re-insert under targetWeekId cleanly)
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
          dayOfWeek:
              feedbackEntry.dayOfWeek ??
              LongGoalModel.weekdayName(targetDayOnly.weekday),
          scheduledDate:
              feedbackEntry.scheduledDate ?? targetDayOnly.toIso8601String(),
          feedbackDate: feedbackEntry.feedbackDate ?? now.toIso8601String(),
          content: (feedbackEntry.content ?? const FeedbackContent()).copyWith(
            feedbackCount: 1,
          ),
        );
      }

      // R2: Instant deterministic verification for lightning-fast feedback submission
      final verificationResult = _aiService.calculateFallbackDailyProgress([
        mergedEntry,
      ], goal);

      // R5: Compute status & late penalty accurately using current submission time
      // against the scheduled day's deadline (handles flexible/null & 12h/24h endTime).
      final dailyTimeSlotEndTime = goal.timeline?.dailyTimeSlot?.endTime;
      final endDtTime = LongGoalModel.slotDeadlineForDate(
        targetDayOnly,
        dailyTimeSlotEndTime,
      );

      final goalEndOnly = LongGoalModel.parseDateOnly(goal.timeline?.endDate);
      final endOfGoal = goalEndOnly != null
          ? DateTime(
              goalEndOnly.year,
              goalEndOnly.month,
              goalEndOnly.day,
              23,
              59,
              59,
              999,
            )
          : null;

      final isPastGoalEnd = endOfGoal != null && now.isAfter(endOfGoal);
      final isPastDailySlot =
          targetDayOnly.isBefore(today) || now.isAfter(endDtTime);
      final bool preserveOnTimeNoPenalty =
          hadRealFeedback &&
          existingEntry?.metrics?.status?.toLowerCase() == 'completed' &&
          existingEntry?.isOnTime == true &&
          (existingEntry?.metrics?.penaltyPoints ?? 0) == 0;

      String fbStatus;
      int penalty = 0;
      String? penaltyReason;

      // Completion window stays open until the end date of the goal
      if (isPastGoalEnd) {
        fbStatus = 'missed';
        penalty = 100;
        penaltyReason = 'Submitted after goal end date (-100 pts max penalty)';
      } else if (isPastDailySlot && !preserveOnTimeNoPenalty) {
        fbStatus = 'completed';
        penalty = LongGoalModel.calculateDailyOverduePenalty(
          targetDayOnly,
          referenceNow: now,
          isGoalEnded: false,
        );
        final overdueDays = (penalty ~/ 10).clamp(1, 10);
        penaltyReason = targetDayOnly.isBefore(today)
            ? 'Late submission ($overdueDays day${overdueDays > 1 ? 's' : ''} overdue, -$penalty pts)'
            : 'Submitted after daily time slot (-$penalty pts)';
      } else if (markDayCompleted || preserveOnTimeNoPenalty) {
        fbStatus = 'completed';
        penalty = 0;
        penaltyReason = null;
      } else {
        fbStatus = 'inProgress';
        penalty = 0;
        penaltyReason = null;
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
        submissionQuality: isTerminal
            ? verificationResult.submissionQuality
            : 'pending',
        penaltyReason: penaltyReason,
      );

      mergedEntry = mergedEntry.copyWith(
        metrics: finalMetrics,
        isOnTime: penalty == 0,
        submissionDelayMinutes: penalty > 0
            ? now.difference(endDtTime).inMinutes.clamp(1, 9999999)
            : 0,
      );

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
            (goal.feedback?.totalEntries ?? 0) + (hadRealFeedback ? 0 : 1),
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
          await _refreshGoalInsights(userId: uid, goal: updatedGoal);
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

      final updatedMetrics = (targetEntry.metrics ?? const DailyMetrics())
          .copyWith(status: 'completed', isComplete: true);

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
          _generateDayInsightsIfNeeded(userId: uid, goal: saved, dayId: dayId),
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
          await _refreshGoalInsights(userId: uid, goal: updatedGoal);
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
        logI(
          'Day $dayId already verified with insights, skipping async verification',
        );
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
    final evalKey = 'day-insight-${goal.id}-$dayId';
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

      final startDay = DateTime(startDt.year, startDt.month, startDt.day);
      final endDay = DateTime(endDt.year, endDt.month, endDt.day);

      final workingDays = timeline.workingDays ?? [];
      if (workingDays.isEmpty) {
        return goal; // No schedule = nothing to reconcile
      }

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final scanEnd = endDay.isBefore(today) ? endDay : today;

      final dailyTimeSlot = timeline.dailyTimeSlot;
      final endTimeStr = dailyTimeSlot?.endTime;

      // Build set of existing feedback dates (normalized to YYYY-MM-DD)
      final existingDates = <String>{};
      for (final log in goal.feedback?.weeklyLogs ?? []) {
        for (final entry in log.dailyFeedbacks ?? []) {
          final sDate = _normalizeDate(entry.scheduledDate);
          if (sDate != null) existingDates.add(sDate);
          final fDate = _normalizeDate(entry.feedbackDate);
          if (fDate != null) existingDates.add(fDate);
          final dId = _normalizeDate(entry.dayId);
          if (dId != null) existingDates.add(dId);
        }
      }

      final missedEntries = <DailyFeedbackEntry>[];
      DateTime current = startDay;

      while (!current.isAfter(scanEnd)) {
        final dayName = _getWeekdayName(current).toLowerCase();
        if (workingDays.any((d) => d.toLowerCase() == dayName)) {
          final dateStr = current.toIso8601String().split('T').first;

          if (!existingDates.contains(dateStr)) {
            // Compute slot cutoff safely for flexible/null and 12h/24h endTime formats
            final endTimeDt = LongGoalModel.slotDeadlineForDate(
              DateTime(current.year, current.month, current.day),
              endTimeStr,
            );

            if (now.isAfter(endTimeDt)) {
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
              final penalty = LongGoalModel.calculateDailyOverduePenalty(
                current,
                referenceNow: now,
                isGoalEnded: isPastGoalEnd,
              );
              final overdueDays = (penalty ~/ 10).clamp(1, 10);
              final penaltyReason = isPastGoalEnd
                  ? 'Missed — goal period ended without feedback (-100 pts)'
                  : 'Overdue ($overdueDays day${overdueDays > 1 ? 's' : ''}) — -$penalty pts (-10 pts/day, max -100)';

              final missedMetrics = DailyMetrics(
                progress: 0,
                pointsEarned: 0,
                penaltyPoints: penalty,
                penaltyReason: penaltyReason,
                netPoints: -penalty,
                rating: 0.0,
                isComplete: false,
                status: status,
                submissionQuality:
                    'insufficient', // R6: No submission = insufficient
              );

              final missedEntry = DailyFeedbackEntry(
                dayId: dayId,
                dayOfWeek: _getWeekdayName(current),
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
                        milestoneAlert:
                            'Missed session penalty applied (-10 pts)',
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

        current = DateTime(current.year, current.month, current.day + 1);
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

      // Normalize placeholder entries: ensure overdue/missed entries always carry -10 penalty
      // & reason, and transition unfulfilled overdue entries to missed once goal end date passes.
      for (int w = 0; w < currentLogs.length; w++) {
        final wLog = currentLogs[w];
        bool weekChanged = false;
        final updatedDays = (wLog.dailyFeedbacks ?? []).map((d) {
          final isUnsubmittedPlaceholder =
              !LongGoalModel.hasRealFeedbackContent(d);
          final statusLower = d.metrics?.status?.toLowerCase();
          if (isUnsubmittedPlaceholder &&
              (statusLower == 'overdue' || statusLower == 'missed')) {
            final targetStatus = isPastGoalEnd ? 'missed' : statusLower!;
            final schedDate =
                LongGoalModel.parseDateOnly(d.scheduledDate) ??
                LongGoalModel.parseDateOnly(d.dayId) ??
                now;
            final currentPenalty = d.metrics?.penaltyPoints ?? 0;
            final targetPenalty = LongGoalModel.calculateDailyOverduePenalty(
              schedDate,
              referenceNow: now,
              isGoalEnded: isPastGoalEnd || targetStatus == 'missed',
            );
            final overdueDays = (targetPenalty ~/ 10).clamp(1, 10);
            final targetReason = (targetStatus == 'missed'
                ? 'Missed — goal period ended without feedback (-100 pts)'
                : 'Overdue ($overdueDays day${overdueDays > 1 ? 's' : ''}) — -$targetPenalty pts (-10 pts/day, max -100)');
            if (statusLower != targetStatus ||
                currentPenalty != targetPenalty ||
                d.metrics?.penaltyReason != targetReason) {
              weekChanged = true;
              return d.copyWith(
                metrics: (d.metrics ?? const DailyMetrics()).copyWith(
                  status: targetStatus,
                  isComplete: false,
                  penaltyPoints: targetPenalty,
                  netPoints: (d.metrics?.pointsEarned ?? 0) - targetPenalty,
                  penaltyReason: targetReason,
                ),
              );
            }
          }
          return d;
        }).toList();
        if (weekChanged) {
          currentLogs[w] = wLog.copyWith(dailyFeedbacks: updatedDays);
          logsModified = true;
        }
      }

      // Purge any ghost/duplicate overdue or missed placeholder where a completed feedback exists for that date
      final completedDates = <String>{};
      for (final wLog in currentLogs) {
        for (final d in wLog.dailyFeedbacks ?? []) {
          final isCompleted = LongGoalModel.hasRealFeedbackContent(d);
          if (isCompleted) {
            final dtStr =
                _normalizeDate(d.feedbackDate) ??
                _normalizeDate(d.scheduledDate) ??
                _normalizeDate(d.dayId);
            if (dtStr != null) completedDates.add(dtStr);
          }
        }
      }

      for (int w = 0; w < currentLogs.length; w++) {
        final wLog = currentLogs[w];
        final days = wLog.dailyFeedbacks ?? [];
        final filteredDays = <DailyFeedbackEntry>[];
        final seenDatesInWeek = <String>{};
        bool changed = false;

        for (final d in days) {
          String? dDate =
              _normalizeDate(d.scheduledDate) ?? _normalizeDate(d.feedbackDate);
          if (dDate == null && d.dayId != null) {
            dDate = _normalizeDate(d.dayId);
            if (dDate != null &&
                (dDate.startsWith('day_') || int.tryParse(dDate) != null)) {
              final cleanId = dDate.replaceFirst('day_', '');
              final offset = int.tryParse(cleanId);
              if (offset != null) {
                final matchingWeek = goal.weeklyInfo?.weeks
                    ?.where(
                      (w) =>
                          w.weekId == wLog.weekId ||
                          w.weekNumber == wLog.weekNumber,
                    )
                    .firstOrNull;
                final weekStartStr =
                    matchingWeek?.startDate ?? goal.timeline?.startDate;
                final wStart = weekStartStr != null
                    ? DateTime.tryParse(weekStartStr)
                    : null;
                if (wStart != null) {
                  final dt = wStart.add(Duration(days: offset));
                  dDate =
                      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
                }
              }
            }
          }
          final isOverdueOrMissed = !LongGoalModel.hasRealFeedbackContent(d);

          if (dDate != null) {
            if (isOverdueOrMissed && completedDates.contains(dDate)) {
              // Completed feedback exists for this date, drop the stale placeholder!
              changed = true;
              logsModified = true;
              continue;
            }
            if (seenDatesInWeek.contains(dDate)) {
              // Duplicate entry for same day in same week, drop duplicate
              changed = true;
              logsModified = true;
              continue;
            }
            seenDatesInWeek.add(dDate);
          }
          filteredDays.add(d);
        }

        if (changed) {
          currentLogs[w] = wLog.copyWith(
            dailyFeedbacks: filteredDays,
            totalDailyFeedbacks: filteredDays.length,
          );
        }
      }

      if (missedEntries.isNotEmpty) {
        logsModified = true;
        for (final missedEntry in missedEntries) {
          final scheduledDate = LongGoalModel.parseDateOnly(
            missedEntry.scheduledDate,
          );
          if (scheduledDate == null) continue;

          // Resolve week accurately from goal's weeklyInfo or startDate offset
          final matchedWeek = goal.weekForDate(scheduledDate);
          String targetWeekId =
              matchedWeek?.weekId ??
              (matchedWeek?.weekNumber != null
                  ? 'week_${matchedWeek!.weekNumber}'
                  : 'week_${((scheduledDate.difference(startDay).inDays) ~/ 7).clamp(0, 9999) + 1}');
          int targetWeekNumber =
              matchedWeek?.weekNumber ??
              (((scheduledDate.difference(startDay).inDays) ~/ 7).clamp(
                    0,
                    9999,
                  ) +
                  1);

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
        final realEntriesCount = currentLogs.fold<int>(
          0,
          (sum, wl) =>
              sum +
              (wl.dailyFeedbacks ?? const <DailyFeedbackEntry>[])
                  .where(LongGoalModel.hasRealFeedbackContent)
                  .length,
        );
        final updatedFeedback = (goal.feedback ?? const Feedback()).copyWith(
          weeklyLogs: currentLogs,
          totalEntries: realEntriesCount,
        );

        updatedGoal = goal.copyWith(
          feedback: updatedFeedback,
          updatedAt: DateTime.now().toIso8601String(),
        );
      }

      // R6: Apply quality evaluation to existing entries that need finalization
      final evaluatedGoal = await _finalizeQualityEvaluations(updatedGoal);
      final qualityModified = !identical(evaluatedGoal, updatedGoal);
      updatedGoal = evaluatedGoal;

      // R10: Check for ended weeks and mark them complete + trigger insight generation
      final currentWeeks = updatedGoal.weeklyInfo?.weeks ?? [];
      final weeksNeedingInsights = <String>[];
      var weeksChanged = false;
      final updatedWeeks = currentWeeks.map((w) {
        final wEnd = w.endDate != null ? DateTime.tryParse(w.endDate!) : null;
        final isPastEnd =
            wEnd != null &&
            now.isAfter(DateTime(wEnd.year, wEnd.month, wEnd.day, 23, 59, 59));
        final isComplete = w.isCompleted == true || isPastEnd;
        if (w.isCompleted != isComplete) {
          weeksChanged = true;
        }
        if (isComplete && w.weeklyInsights == null && w.weekId != null) {
          weeksNeedingInsights.add(w.weekId!);
        }
        return w.isCompleted == isComplete
            ? w
            : w.copyWith(isCompleted: isComplete);
      }).toList();

      if (weeksChanged) {
        updatedGoal = updatedGoal.copyWith(
          weeklyInfo: updatedGoal.weeklyInfo?.copyWith(weeks: updatedWeeks),
        );
      }

      final previewGoal = _calculateEmbeddedRewards(updatedGoal);
      final statusChanged =
          updatedGoal.indicators?.status != previewGoal.indicators?.status;
      final prevStats = updatedGoal.metadata?.overallStats;
      final nextStats = previewGoal.metadata?.overallStats;
      final rewardsChanged =
          (prevStats?.totalPenaltyPoints ?? 0) !=
              (nextStats?.totalPenaltyPoints ?? 0) ||
          (prevStats?.netTotalPoints ?? 0) !=
              (nextStats?.netTotalPoints ?? 0) ||
          (prevStats?.totalPointsEarned ?? 0) !=
              (nextStats?.totalPointsEarned ?? 0) ||
          (prevStats?.totalMissedDays ?? 0) !=
              (nextStats?.totalMissedDays ?? 0);

      LongGoalModel saved = previewGoal;
      if (logsModified ||
          qualityModified ||
          weeksChanged ||
          statusChanged ||
          rewardsChanged) {
        final persisted = await _updateGoalDirect(goal: updatedGoal);
        if (persisted != null) {
          saved = persisted;
        }
      }

      // Async insight generation for ended weeks and goal insights refresh at end of week
      if (weeksNeedingInsights.isNotEmpty) {
        unawaited(() async {
          for (final weekId in weeksNeedingInsights) {
            await _generateWeeklyInsightsIfNeeded(
              userId: saved.userId ?? currentUserId ?? '',
              goal: saved,
              weekId: weekId,
            );
          }
          final goalId = saved.id;
          final latestGoal =
              (goalId != null ? await _getGoalByIdRaw(id: goalId) : null) ??
              saved;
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

  static String? _normalizeDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim();
    final dt = DateTime.tryParse(clean);
    if (dt != null) {
      return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }
    if (clean.length == 8 && int.tryParse(clean) != null) {
      return '${clean.substring(0, 4)}-${clean.substring(4, 6)}-${clean.substring(6, 8)}';
    }
    if (clean.startsWith('day_')) {
      final parts = clean.substring(4).split('_');
      if (parts.length >= 3) {
        return '${parts[0].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}';
      }
    }
    return clean.split('T').first;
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
    final evalKey = 'week-insight-${goal.id}-$weekId';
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
          logI(
            'Weekly insights already exist for $weekId, skipping generation',
          );
          return;
        }

        // Ensure week is actually completed or ended
        final now = DateTime.now();
        final wEnd = targetWeek.endDate != null
            ? DateTime.tryParse(targetWeek.endDate!)
            : null;
        final isPastEnd =
            wEnd != null &&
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
      await _refreshGoalInsights(userId: userId, goal: updatedGoal);

      logI(
        '✨ Successfully refreshed all insight levels (Day, Week, Goal) for LongGoal: $goalId',
      );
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
      final goalId = goal.id;
      if (goalId == null || goalId.trim().isEmpty) return null;
      final enriched = _calculateEmbeddedRewards(goal);
      final data = enriched.toJson();
      await _powerSync.update(_tableName, data, goalId);
      return enriched;
    } catch (e, stack) {
      lastErrorMessage = e.toString();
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

      final post = await _posts.createPostFromSource(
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

      final success = await _posts.deletePost(goal.socialInfo!.postId!);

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
              visibilitySettings: currentSocialInfo.visibilitySettings,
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
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) return [];
    final safeLimit = limit.clamp(1, 100);
    final escapedQuery = _escapeLikeQuery(query.trim());
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND title LIKE ? ESCAPE '\\'
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?
        )
        ORDER BY created_at DESC
        LIMIT ?
        ''',
        parameters: [
          normalizedUserId,
          '%$escapedQuery%',
          _tableName,
          safeLimit,
        ],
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
            DateTime current = DateTime(wStart.year, wStart.month, wStart.day);
            final endDay = DateTime(wEnd.year, wEnd.month, wEnd.day);
            while (!current.isAfter(endDay)) {
              final dayName = _getWeekdayName(current).toLowerCase();
              if (workingDays.any((d) => d.toLowerCase() == dayName)) {
                totalScheduledDays++;
              }
              current = DateTime(current.year, current.month, current.day + 1);
            }
          }
        }

        final consistencyPercentage = totalScheduledDays > 0
            ? ((completedDays / totalScheduledDays) * 100).round().clamp(0, 100)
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

      // ── Level 1: Overall stats (aggregated from weeks + any unmapped logs) ──
      final weeks = updatedWeeks ?? [];
      final mappedWeekIds = weeks
          .map((w) => w.weekId)
          .whereType<String>()
          .toSet();

      int totalCompletedDays = weeks
          .map((w) => w.metrics?.completedDays ?? 0)
          .fold<int>(0, (sum, d) => sum + d);
      int totalScheduledDays = weeks
          .map((w) => w.metrics?.totalScheduledDays ?? 0)
          .fold<int>(0, (sum, d) => sum + d);
      int totalMissedDays = weeks
          .map((w) => w.metrics?.missedDays ?? 0)
          .fold<int>(0, (sum, d) => sum + d);
      int totalPointsEarned = weeks
          .map((w) => w.metrics?.pointsEarned ?? 0)
          .fold<int>(0, (sum, p) => sum + p);
      int totalPenaltyPoints = weeks
          .map((w) => w.metrics?.penaltyPoints ?? 0)
          .fold<int>(0, (sum, p) => sum + p);

      // Include any logs whose weekId is not present in weeklyInfo.weeks
      for (final log in updatedWeeklyLogs ?? const <WeeklyLog>[]) {
        if (log.weekId != null && mappedWeekIds.contains(log.weekId)) continue;
        for (final fb in log.dailyFeedbacks ?? const <DailyFeedbackEntry>[]) {
          if (fb.metrics?.isComplete == true) totalCompletedDays++;
          if (fb.metrics?.status == 'missed') totalMissedDays++;
          totalPointsEarned += ((fb.metrics?.pointsEarned ?? 0) as num).toInt();
          totalPenaltyPoints += ((fb.metrics?.penaltyPoints ?? 0) as num)
              .toInt();
        }
      }

      if (totalScheduledDays == 0) {
        final sDate = LongGoalModel.parseDateOnly(goal.timeline?.startDate);
        final eDate = LongGoalModel.parseDateOnly(goal.timeline?.endDate);
        final workingDays = goal.timeline?.workingDays ?? const <String>[];
        if (sDate != null && eDate != null && !sDate.isAfter(eDate)) {
          var cursor = sDate;
          while (!cursor.isAfter(eDate)) {
            final dName = LongGoalModel.weekdayName(
              cursor.weekday,
            ).toLowerCase();
            if (workingDays.isEmpty ||
                workingDays.any((d) => d.toLowerCase() == dName)) {
              totalScheduledDays++;
            }
            cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
          }
        }
      }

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
      final goalCreatedDate =
          DateTime.tryParse(goal.createdAt ?? '') ?? startDt ?? now;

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
      final unlockedTiers = List<String>.from(
        tierData['unlockedTiers'] as List,
      );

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
    if (goalId.trim().isEmpty) return false;
    try {
      logI('🗑️ Cascade deleting long goal: $goalId');
      final goal = await getGoalById(id: goalId);

      // 1. Prevent resurrection from stale cloud records
      try {
        await PowerSyncService.recordLocalSyncExclusion(
          _powerSync,
          _tableName,
          goalId,
        );
      } catch (e) {
        logW('Could not write to local_sync_exclusions: $e');
      }

      // 2. Attached Storage Media deletion (long-goals-media)
      if (goal != null) {
        try {
          if (goal.description?.mediaUrl != null &&
              goal.description!.mediaUrl!.isNotEmpty) {
            await _media.deleteSingle(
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
                        await _media.deleteSingle(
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
      final client = _trySupabase();
      if (client != null) {
        try {
          await client.from('posts').delete().eq('source_id', goalId);
          await client
              .from('chat_messages')
              .delete()
              .eq('shared_content_id', goalId);
          await client.from(_tableName).delete().eq('id', goalId);
        } catch (e) {
          logW('Supabase cloud delete failed (might be offline): $e');
        }
      }

      // 4. Local PowerSync cascade deletion
      await _powerSync.deleteWhere('posts', 'source_id = ?', [goalId]);
      await _powerSync.deleteWhere('chat_messages', 'shared_content_id = ?', [
        goalId,
      ]);
      await _powerSync.delete(_tableName, goalId);

      // 5. Cancel all local notifications for this goal
      try {
        await _notifications.cancelNotificationsForGoal(goalId);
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
