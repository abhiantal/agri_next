// lib/features/personal/task_model/week_task/repositories/week_task_repository.dart
import 'dart:io';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/notifications/services/weekly_task_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import '../models/week_task_model.dart';
import 'package:time_chart/ai_services/features/personal/weekly_task_ai_service.dart';

// ──────────────────────────────────────────────────────────────────────────
// STATUS CONSTANTS
// ──────────────────────────────────────────────────────────────────────────
class DayStatus {
  static const String inProgress = 'inProgress';
  static const String completed = 'completed';
  static const String missed = 'missed';
  static const String skipped = 'skipped';
  static const String pending = 'pending';
}

class TaskStatus {
  static const String inProgress = 'inProgress';
  static const String active = 'inProgress';
  static const String onHold = 'onHold';
  static const String completed = 'completed';
  static const String missed = 'missed';
  static const String pending = 'pending';
  static const String upcoming = 'upcoming';
  static const String failed = 'failed';
  static const String cancelled = 'cancelled';
}

// ============================================================
// MAIN REPOSITORY CLASS
// ============================================================

class WeekTaskRepository {
  final String? currentUserId;
  WeekTaskRepository({
    this.currentUserId,
    PowerSyncService? powerSync,
    UniversalMediaService? mediaService,
    WeeklyTaskNotificationService? notificationService,
    WeeklyTaskAIService? aiService,
    SupabaseClient? supabaseClient,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _mediaService = mediaService ?? UniversalMediaService(),
       _notificationService =
           notificationService ?? WeeklyTaskNotificationService(),
       _aiService = aiService ?? WeeklyTaskAIService(),
       _supabaseOverride = supabaseClient;

  final PowerSyncService _powerSync;
  final UniversalMediaService _mediaService;
  final WeeklyTaskNotificationService _notificationService;
  final SupabaseClient? _supabaseOverride;
  final WeeklyTaskAIService _aiService;
  final Set<String> _evaluatingDayIds = <String>{};
  final Set<String> _evaluatingWeekIds = <String>{};

  SupabaseClient? get _supabase {
    if (_supabaseOverride != null) return _supabaseOverride;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static const String _tableName = 'weekly_tasks';
  static final DateFormat _dateFmt = DateFormat('yyyy-MM-dd');

  final _jsonbColumns = const [
    'sub_types',
    'about_task',
    'indicators',
    'timeline',
    'feedback',
    'metadata',
    'weekly_info',
    'social_info',
    'share_info',
  ];

  // ─────────────────────────────────────────────────────────────────────
  // HELPER FUNCTIONS
  // ─────────────────────────────────────────────────────────────────────

  String _fmtDate(DateTime d) => _dateFmt.format(d);
  DateTime _parseDate(String s) => DateTime.tryParse(s) ?? DateTime.now();

  List<String> _workingDays(WeekTaskModel task) =>
      (task.timeline?.workingDays ?? []).map((d) => d.toLowerCase()).toList();

  bool _isScheduled(WeekTaskModel task, DateTime date) {
    final days = _workingDays(task);
    if (days.isEmpty) return false;
    final dayName = DateFormat('EEEE').format(date).toLowerCase();
    return days.contains(dayName);
  }

  DateTime _dayStart(WeekTaskModel task, DateTime date) {
    final slot = task.timeline?.dailyTimeSlot;
    final parts = slot?.startTime?.split(':') ?? ['09', '00'];
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts[0]) ?? 9,
      parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
  }

  DateTime _dayEnd(WeekTaskModel task, DateTime date) {
    final slot = task.timeline?.dailyTimeSlot;
    final parts = slot?.endTime?.split(':') ?? ['17', '00'];
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts[0]) ?? 17,
      parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
  }

  bool _isWithinDailyWindow(WeekTaskModel task, DateTime date) {
    final now = DateTime.now();
    final start = _dayStart(task, date);
    final end = _dayEnd(task, date);
    return now.isAfter(start) && now.isBefore(end);
  }

  bool _isTaskLocked(WeekTaskModel task) {
    final status = task.indicators?.status ?? '';
    if (status == TaskStatus.completed) return true;
    final endStr = task.timeline?.endDate;
    if (endStr == null) return false;
    final end = DateTime.tryParse(endStr);
    if (end == null) return false;
    final deadline = DateTime(end.year, end.month, end.day, 23, 59, 59, 999);
    return DateTime.now().isAfter(deadline);
  }

  List<DateTime> _scheduledDatesUpToNow(WeekTaskModel task) {
    final startStr = task.timeline?.startDate;
    if (startStr == null) return [];
    final start = DateTime.tryParse(startStr);
    if (start == null) return [];
    final endStr = task.timeline?.endDate;
    final taskEnd = endStr != null ? DateTime.tryParse(endStr) : null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final endDay = taskEnd != null
        ? DateTime(taskEnd.year, taskEnd.month, taskEnd.day)
        : null;
    final limit = (endDay != null && endDay.isBefore(today)) ? endDay : today;

    final result = <DateTime>[];
    var cursor = DateTime(start.year, start.month, start.day);
    while (!cursor.isAfter(limit)) {
      if (_isScheduled(task, cursor)) result.add(cursor);
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    return result;
  }

  WeekTaskModel? _rowToModel(Map<String, dynamic> row) {
    try {
      final map = _powerSync.parseJsonbFields(row, _jsonbColumns);
      return WeekTaskModel.fromJson(map);
    } catch (e, st) {
      logE('_rowToModel error', error: e, stackTrace: st);
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // CRUD OPERATIONS
  // ─────────────────────────────────────────────────────────────────────

  Stream<List<WeekTaskModel>> watchUserTasks(
    String userId, {
    String? status,
    int limit = 50,
  }) {
    var query =
        '''
      SELECT * FROM $_tableName
      WHERE user_id = ?
      AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)
    ''';
    final args = <Object?>[userId, _tableName];
    if (status != null) {
      query += " AND json_extract(indicators, '\$.status') = ?";
      args.add(status);
    }
    query += ' ORDER BY created_at DESC LIMIT ?';
    args.add(limit);
    return _powerSync
        .watchQuery(query, parameters: args)
        .map(
          (rows) => rows.map(_rowToModel).whereType<WeekTaskModel>().toList(),
        );
  }

  Future<WeekTaskModel?> getTaskById(String taskId) async {
    try {
      final excluded = await _powerSync.executeQuery(
        'SELECT 1 FROM local_sync_exclusions WHERE excluded_id = ? AND table_name = ?',
        parameters: [taskId, _tableName],
      );
      if (excluded.isNotEmpty) return null;
      final result = await _powerSync.getById(_tableName, taskId);
      if (result != null) {
        return _rowToModel(result);
      }

      logI('⚠️ Task not found locally: $taskId. Trying Supabase...');
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      final supabase = _supabase;
      if (hasInternet && supabase != null) {
        try {
          final response = await supabase
              .from(_tableName)
              .select()
              .eq('id', taskId)
              .maybeSingle();
          if (response != null) {
            return _rowToModel(response);
          }
        } catch (e) {
          logI('Supabase fallback error: $e');
        }
      }
      return null;
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'getTaskById');
      return null;
    }
  }

  Future<List<WeekTaskModel>> getUserTasks(
    String userId, {
    int limit = 50,
  }) async {
    try {
      final rows = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)
        ORDER BY created_at DESC LIMIT ?
        ''',
        parameters: [userId, _tableName, limit],
      );
      return rows.map(_rowToModel).whereType<WeekTaskModel>().toList();
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'getUserTasks');
      return [];
    }
  }

  Future<WeekTaskModel?> createTask(WeekTaskModel task) async {
    try {
      final hours = task.timeline?.hoursPerDay ?? 1;
      final durationBonus = calculateDurationBonus(hours);
      final existingMeta = task.metadata ?? const Metadata();
      final initialMeta = existingMeta.copyWith(
        durationBonus: durationBonus,
        pointsEarned: existingMeta.pointsEarned > 0
            ? existingMeta.pointsEarned
            : durationBonus,
        netTotalPoints: existingMeta.netTotalPoints != 0
            ? existingMeta.netTotalPoints
            : durationBonus,
      );

      var enriched = task.copyWith(
        id: task.id != null && task.id!.isNotEmpty
            ? task.id
            : const Uuid().v4(),
        indicators: (task.indicators ?? const Indicators()).copyWith(
          status: task.indicators?.status ?? TaskStatus.pending,
        ),
        feedback:
            task.feedback ??
            const Feedback(
              dailyProgressList: DailyProgressList(dailyFeedbacks: []),
            ),
        metadata: initialMeta,
        weeklyInfo: task.weeklyInfo ?? const WeeklyInfo(weeks: []),
        timeline: task.timeline ?? const Timeline(),
        aboutTask: task.aboutTask ?? const AboutTask(),
      );

      final sanitizedCategoryId =
          (task.categoryId != null &&
              RegExp(
                r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
              ).hasMatch(task.categoryId!.trim()))
          ? task.categoryId!.trim()
          : null;

      final data = enriched.toJson();
      data['category_id'] = sanitizedCategoryId;
      data['user_id'] ??= currentUserId;
      if (data['user_id'] == null) {
        ErrorHandler.showErrorSnackbar('Not logged in', title: 'Session Error');
        return null;
      }
      await _powerSync.insert(_tableName, data);
      _notificationService.scheduleNotificationsForTask(enriched);
      SubscriptionNotificationService()
          .checkWeeklyTaskLimitsOffline(data['user_id'].toString())
          .ignore();
      return enriched;
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'createTask');
      return null;
    }
  }

  Future<bool> updateTask(WeekTaskModel task) async {
    try {
      await _powerSync.update(_tableName, task.toJson(), task.id!);
      _notificationService.rescheduleNotificationsForTask(task);
      return true;
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'updateTask');
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // SKIP DAY
  // ─────────────────────────────────────────────────────────────────────

  Future<WeekTaskModel?> skipDay({
    required String taskId,
    required DateTime date,
    String reason = 'Holiday / Skip',
  }) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) throw Exception('Task not found');
      if (task.indicators?.status == TaskStatus.completed) {
        throw Exception('Cannot skip on a completed task.');
      }
      if (!_isScheduled(task, date)) {
        throw Exception('${_fmtDate(date)} is not a scheduled day.');
      }
      final skippedEntry = DailyFeedback(
        dayId: const Uuid().v4(),
        dayOfWeek: DateFormat('EEEE').format(date),
        scheduledDate: _fmtDate(date),
        feedbackCount: 0,
        content: null,
        metrics: DailyMetrics(
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 0,
          netPoints: 0,
          rating: 0.0,
          timeSpentHours: 0.0,
          isComplete: false,
          status: DayStatus.skipped,
          submissionQuality: reason,
        ),
      );
      final updated = _upsertDailyEntry(task, skippedEntry);
      await updateTask(updated);
      return await _recalculateAndSave(updated);
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'skipDay');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // ADD FEEDBACK
  // ─────────────────────────────────────────────────────────────────────

  Future<WeekTaskModel?> updateDailyFeedbackMediaUrl({
    required String taskId,
    required DateTime date,
    required String mediaUrl,
  }) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) return null;

      final existing = _getDayEntry(task, date);
      if (existing == null) return null;

      final updatedContent = existing.content?.copyWith(
        mediaUrls: [MediaUrl(type: 'image', url: mediaUrl)],
      );

      final updatedEntry = existing.copyWith(content: updatedContent);
      final updatedTask = _upsertDailyEntry(task, updatedEntry);

      await updateTask(updatedTask);
      return updatedTask;
    } catch (e) {
      logE('Failed to update daily feedback media url', error: e);
      return null;
    }
  }

  Future<WeekTaskModel?> addFeedback({
    required String taskId,
    required DateTime date,
    required String feedbackText,
    List<String>? mediaPaths,
    bool markDayCompleted = false,
  }) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) throw Exception('Task not found');

      // ── R1: Write Lock After End Date ──
      if (_isTaskLocked(task)) throw Exception('Task is locked.');

      if (!_isScheduled(task, date)) throw Exception('Not a scheduled day.');

      // ── R2: Session Window Only Between Start and End Time ──
      if (!_isWithinDailyWindow(task, date)) {
        final now = DateTime.now();
        final start = _dayStart(task, date);
        if (now.isBefore(start)) {
          throw Exception(
            'Session has not started yet. Feedback window opens at ${task.timeline?.dailyTimeSlot?.startTime ?? "scheduled time"}.',
          );
        } else {
          throw Exception(
            'Session has ended. Feedback window closed at ${task.timeline?.dailyTimeSlot?.endTime ?? "scheduled time"}.',
          );
        }
      }

      final existing = _getDayEntry(task, date);
      final feedbackNumber = (existing?.feedbackCount ?? 0) + 1;
      final uploaded = <MediaUrl>[];

      // Upload media files
      for (final path in (mediaPaths ?? [])) {
        final parts = path.contains(',') ? path.split(',') : [path];
        for (final part in parts) {
          final trimmed = part.trim();
          if (trimmed.isEmpty) continue;
          final detectedType = EnhancedMediaFile.detectMediaType(trimmed);
          final typeStr = switch (detectedType) {
            MediaFileType.video => 'video',
            MediaFileType.audio => 'audio',
            MediaFileType.document => 'document',
            _ => 'image',
          };
          if (trimmed.startsWith('http') ||
              (trimmed.contains('/') && !File(trimmed).existsSync())) {
            uploaded.add(MediaUrl(type: typeStr, url: trimmed));
          } else {
            final url = await _uploadFeedbackMedia(
              task.userId ?? '',
              taskId,
              trimmed,
              feedbackNumber,
            );
            if (url != null) uploaded.add(MediaUrl(type: typeStr, url: url));
          }
        }
      }

      final prevContent = existing?.content;
      final combinedText = prevContent?.feedbackText == null
          ? feedbackText
          : '${prevContent!.feedbackText}\n$feedbackText';
      final combinedMedia = [...?prevContent?.mediaUrls, ...uploaded];

      final newContent = FeedbackContent(
        feedbackText: combinedText,
        mediaUrls: combinedMedia,
      );

      final wordCount = _wordCount(combinedText);
      final mediaCount = combinedMedia.length;
      final qScore = WeeklyTaskAIService.calculateFeedbackQualityScore(
        wordCount: wordCount,
        mediaCount: mediaCount,
        isOnTime: true,
      );
      final qualityTier = WeeklyTaskAIService.mapQualityScoreToTier(qScore);

      final now = DateTime.now();
      final dayEnd = _dayEnd(task, date);
      final isPastEnd = now.isAfter(dayEnd);
      final isExplicitlyCompleted = markDayCompleted || isPastEnd;

      // Between startingTime and endingTime without explicit completion,
      // task/day remains strictly inProgress! AI evaluation is suppressed until session completion.
      final newEntry = DailyFeedback(
        dayId: existing?.dayId ?? const Uuid().v4(),
        dayOfWeek: DateFormat('EEEE').format(date),
        scheduledDate: _fmtDate(date),
        feedbackCount: (existing?.feedbackCount ?? 0) + 1,
        feedbackTimestamps: [
          ...?existing?.feedbackTimestamps,
          now.toIso8601String(),
        ],
        content: newContent,
        metrics: (existing?.metrics ?? const DailyMetrics()).copyWith(
          status: isExplicitlyCompleted
              ? DayStatus.completed
              : DayStatus.inProgress,
          isComplete: isExplicitlyCompleted,
          submissionQuality: isExplicitlyCompleted
              ? ((existing?.metrics?.submissionQuality != null &&
                        existing!.metrics!.submissionQuality!.isNotEmpty)
                    ? existing.metrics!.submissionQuality
                    : qualityTier)
              : existing?.metrics?.submissionQuality,
        ),
        dayInsights: existing?.dayInsights,
      );

      final updated = _upsertDailyEntry(task, newEntry);
      final savedTask = await _recalculateAndSave(updated);

      // Trigger AI verification and all 3 insight levels (Day, Week, Task) upon session completion
      if (isExplicitlyCompleted && savedTask != null) {
        final targetDayId = newEntry.dayId ?? '';
        final userId = savedTask.userId ?? currentUserId ?? '';
        if (userId.isNotEmpty && targetDayId.isNotEmpty) {
          _runAsyncDailyVerification(
            userId: userId,
            taskId: taskId,
            dayId: targetDayId,
            date: date,
          );
          _generateDayInsightsIfNeeded(
            userId: userId,
            taskId: taskId,
            dayId: targetDayId,
          );

          // Find active week for this date to update Weekly Insights on daily cycle
          String? targetWeekId;
          for (final w in savedTask.weeklyInfo?.weeks ?? <Week>[]) {
            if (w.startDate != null && w.endDate != null) {
              final s = DateTime.tryParse(w.startDate!);
              final e = DateTime.tryParse(w.endDate!);
              if (s != null && e != null) {
                final eEndOfDay = DateTime(e.year, e.month, e.day, 23, 59, 59);
                if (date.isAfter(s.subtract(const Duration(seconds: 1))) &&
                    date.isBefore(eEndOfDay.add(const Duration(seconds: 1)))) {
                  targetWeekId = w.weekId;
                  break;
                }
              }
            }
          }
          targetWeekId ??=
              savedTask.weeklyInfo?.weeks?.firstOrNull?.weekId ?? 'week_1';

          // R10: Update all insight levels (Day, Week, Task) on every day-to-day action!
          _generateWeeklyInsightsIfNeeded(
            userId: userId,
            taskId: taskId,
            weekId: targetWeekId,
            forceRefresh: true,
          );
          _refreshTaskInsightsIfNeeded(userId: userId, taskId: taskId);
        }
      }

      return savedTask;
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'addFeedback');
      rethrow;
    }
  }

  /// Explicitly completes today's working session early or on time,
  /// setting the day status to completed and triggering single-run AI evaluation & day insights.
  Future<WeekTaskModel?> completeDaySession({
    required String taskId,
    required DateTime date,
    String? feedbackText,
    List<String>? mediaPaths,
  }) async {
    final task = await getTaskById(taskId);
    if (task == null) throw Exception('Task not found');
    final existing = _getDayEntry(task, date);
    final currentText =
        feedbackText ??
        existing?.content?.feedbackText ??
        'Completed scheduled daily focus session';
    return await addFeedback(
      taskId: taskId,
      date: date,
      feedbackText: currentText,
      mediaPaths: mediaPaths,
      markDayCompleted: true,
    );
  }

  Future<void> _runAsyncDailyVerification({
    required String userId,
    required String taskId,
    required String dayId,
    required DateTime date,
  }) async {
    final evalKey = '$taskId-$dayId';
    if (_evaluatingDayIds.contains(evalKey)) return;
    _evaluatingDayIds.add(evalKey);

    try {
      final task = await getTaskById(taskId);
      if (task == null) return;
      final targetEntry = task.feedback?.dailyProgressList?.dailyFeedbacks
          ?.firstWhere(
            (d) => d.dayId == dayId,
            orElse: () => const DailyFeedback(),
          );
      if (targetEntry == null || targetEntry.dayId == null) return;

      // Only run once: if insights exist and already graded, skip
      if (targetEntry.dayInsights != null &&
          targetEntry.metrics?.submissionQuality != null &&
          targetEntry.metrics!.submissionQuality != 'pending') {
        logI(
          'Day $dayId already verified with insights, skipping async verification',
        );
        return;
      }

      // Must be terminal state: completed or missed
      final st = targetEntry.metrics?.status;
      final isComplete = targetEntry.metrics?.isComplete == true;
      if (!isComplete && st != DayStatus.completed && st != DayStatus.missed) {
        logI('Day $dayId is still inProgress, deferring verification');
        return;
      }

      final result = await _aiService.verifyDayFeedback(
        task: task,
        dayProgress: targetEntry,
      );

      final updatedEntry = _applyVerification(targetEntry, result);
      final updatedDailies =
          (task.feedback?.dailyProgressList?.dailyFeedbacks ?? [])
              .map((d) => d.dayId == dayId ? updatedEntry : d)
              .toList();

      final updatedTask = task.copyWith(
        feedback: (task.feedback ?? const Feedback()).copyWith(
          dailyProgressList: DailyProgressList(dailyFeedbacks: updatedDailies),
        ),
      );
      await updateTask(updatedTask);
    } catch (e) {
      logW('Async daily verification background note: $e');
    } finally {
      _evaluatingDayIds.remove(evalKey);
    }
  }

  Future<void> _generateDayInsightsIfNeeded({
    required String userId,
    required String taskId,
    required String dayId,
    bool forceRefresh = false,
  }) async {
    final evalKey = 'day-insight-$taskId-$dayId';
    if (_evaluatingDayIds.contains(evalKey)) return;
    _evaluatingDayIds.add(evalKey);

    try {
      final task = await getTaskById(taskId);
      if (task == null) return;
      final targetEntry = task.feedback?.dailyProgressList?.dailyFeedbacks
          ?.firstWhere(
            (d) => d.dayId == dayId,
            orElse: () => const DailyFeedback(),
          );
      if (targetEntry == null || targetEntry.dayId == null) return;

      // Only skip if insights exist and forceRefresh is false
      if (!forceRefresh && targetEntry.dayInsights != null) {
        logI('Day insights already exist for $dayId, skipping generation');
        return;
      }

      // Check if session has concluded (terminal condition)
      final st = targetEntry.metrics?.status;
      final isComplete = targetEntry.metrics?.isComplete == true;
      if (!isComplete && st != DayStatus.completed && st != DayStatus.missed) {
        logI('Day session $dayId not yet completed, deferring day insights');
        return;
      }

      final insightsMap = await _aiService.generateDayInsights(
        userId: userId,
        task: task,
        feedback: targetEntry,
      );

      final updatedEntry = targetEntry.copyWith(
        dayInsights: DayInsights.fromJson(insightsMap),
      );

      final updatedDailies =
          (task.feedback?.dailyProgressList?.dailyFeedbacks ?? [])
              .map((d) => d.dayId == dayId ? updatedEntry : d)
              .toList();

      final updatedTask = task.copyWith(
        feedback: (task.feedback ?? const Feedback()).copyWith(
          dailyProgressList: DailyProgressList(dailyFeedbacks: updatedDailies),
        ),
      );
      await updateTask(updatedTask);
    } catch (e) {
      logE('Silent day insight generation failed', error: e);
    } finally {
      _evaluatingDayIds.remove(evalKey);
    }
  }

  Future<String?> _uploadFeedbackMedia(
    String userId,
    String taskId,
    String filePath,
    int feedbackNumber,
  ) async {
    try {
      final file = File(filePath);
      if (!file.existsSync()) return null;
      final urls = await _mediaService.uploadTaskMedia(
        files: [file],
        taskType: 'weekly',
        taskId: taskId,
        isFeedback: true,
        feedbackNumber: 'feedback-$feedbackNumber',
      );
      return urls.isNotEmpty ? urls.first : null;
    } catch (e) {
      logE('Media upload failed', error: e);
      return null;
    }
  }

  DailyFeedback? _getDayEntry(WeekTaskModel task, DateTime date) {
    final key = _fmtDate(date);
    final feedbacks = task.feedback?.dailyProgressList?.dailyFeedbacks;
    if (feedbacks == null) return null;
    for (final d in feedbacks) {
      if (d.scheduledDate == key) return d;
    }
    return null;
  }

  WeekTaskModel _upsertDailyEntry(WeekTaskModel task, DailyFeedback entry) {
    final list = List<DailyFeedback>.from(
      task.feedback?.dailyProgressList?.dailyFeedbacks ?? [],
    );
    final idx = list.indexWhere((d) => d.scheduledDate == entry.scheduledDate);
    if (idx >= 0) {
      list[idx] = entry;
    } else {
      list.add(entry);
    }
    list.sort(
      (a, b) => (a.scheduledDate ?? '').compareTo(b.scheduledDate ?? ''),
    );
    return task.copyWith(
      feedback: Feedback(
        dailyProgressList: DailyProgressList(dailyFeedbacks: list),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // SCORING & RECALCULATION (Core Business Logic)
  // ─────────────────────────────────────────────────────────────────────

  Future<WeekTaskModel?> recalculateTask(String taskId) async {
    final task = await getTaskById(taskId);
    if (task == null) return null;
    return await _recalculateAndSave(task);
  }

  Future<WeekTaskModel?> _recalculateAndSave(WeekTaskModel task) async {
    final now = DateTime.now();

    // ── Step 1: Backfill scheduled days ──
    var dailies = _backfillScheduledDays(task);

    // ── Step 2: Evaluation & AI Verification (Terminal states only) ──
    for (int i = 0; i < dailies.length; i++) {
      final day = dailies[i];
      final status = day.metrics?.status ?? '';
      if (status == DayStatus.skipped) continue;

      final hasFeedback = (day.feedbackCount ?? 0) >= 1;
      final date = _parseDate(day.scheduledDate ?? '');
      final dayEnd = _dayEnd(task, date);
      final isPastEndTime = now.isAfter(dayEnd);
      final isTerminal =
          isPastEndTime ||
          day.metrics?.isComplete == true ||
          status == DayStatus.completed;

      if (hasFeedback) {
        final isVerified =
            day.metrics?.submissionQuality != null &&
            day.metrics!.submissionQuality!.isNotEmpty &&
            day.metrics!.submissionQuality != 'pending';

        // Only run verification once for terminal states
        if (isTerminal && !isVerified) {
          try {
            final result = await _aiService.verifyDayFeedback(
              task: task,
              dayProgress: day,
            );
            dailies[i] = _applyVerification(day, result);
          } catch (e) {
            logW('AI verification failed: $e');
          }
        }
        dailies[i] = _calculateDailyMetrics(dailies[i], task, evalTime: now);
      } else {
        dailies[i] = _calculateDailyMetrics(day, task, evalTime: now);
      }
    }

    // ── Step 3: Build weekly info (Level 2) ──
    task = task.copyWith(
      feedback: Feedback(
        dailyProgressList: DailyProgressList(dailyFeedbacks: dailies),
      ),
    );

    final weeklyInfo = _buildWeeklyInfo(task, dailies);

    // ── Step 5: Build metadata (Level 1) ──
    final metadata = _buildMetadata(task, dailies, weeklyInfo);

    // ── Step 6: Derive task status ──
    String newStatus = task.indicators?.status ?? TaskStatus.active;
    if (newStatus != TaskStatus.onHold && newStatus != TaskStatus.completed) {
      newStatus = _deriveTaskStatus(
        task,
        dailies,
        now,
        currentProgress: metadata.progress,
      );
    }

    // ── Step 7: Update task ──
    task = task.copyWith(
      weeklyInfo: weeklyInfo,
      metadata: metadata.copyWith(status: newStatus),
      indicators:
          task.indicators?.copyWith(status: newStatus) ??
          Indicators(status: newStatus),
      updatedAt: now.toIso8601String(),
    );

    await updateTask(task);

    // ── Step 8: Trigger End-of-Week insights for ended weeks strictly once ──
    final userId = task.userId ?? currentUserId ?? '';
    if (userId.isNotEmpty && task.id != null) {
      for (final w in (weeklyInfo.weeks ?? <Week>[])) {
        final wEnd = w.endDate != null ? DateTime.tryParse(w.endDate!) : null;
        final isEnded =
            wEnd != null &&
            now.isAfter(DateTime(wEnd.year, wEnd.month, wEnd.day, 23, 59, 59));
        if (isEnded && w.weeklyInsights == null && w.weekId != null) {
          _generateWeeklyInsightsIfNeeded(
            userId: userId,
            taskId: task.id!,
            weekId: w.weekId!,
          );
        }
      }
    }

    // ── Step 9: R8 - Auto-repeat ──
    final endStr = task.timeline?.endDate;
    if (endStr != null) {
      final end = DateTime.tryParse(endStr);
      if (end != null && now.isAfter(end)) await _autoRepeat(task);
    }

    await _notificationService.rescheduleNotificationsForTask(task);
    return task;
  }

  // ─────────────────────────────────────────────────────────────────────
  // END-OF-WEEK INSIGHTS HELPERS
  // ─────────────────────────────────────────────────────────────────────

  Future<void> _generateWeeklyInsightsIfNeeded({
    required String userId,
    required String taskId,
    required String weekId,
    bool forceRefresh = false,
  }) async {
    final evalKey = 'week-insight-$taskId-$weekId';
    if (_evaluatingWeekIds.contains(evalKey)) return;
    _evaluatingWeekIds.add(evalKey);

    try {
      final task = await getTaskById(taskId);
      if (task == null) return;

      final targetWeek = task.weeklyInfo?.weeks?.firstWhere(
        (w) => w.weekId == weekId,
        orElse: () => const Week(),
      );

      if (targetWeek?.weekId == null) return;

      if (!forceRefresh) {
        // Only generate if insights don't already exist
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

      final insightsJson = await _aiService.generateWeeklyInsights(
        userId: userId,
        task: task,
        week: targetWeek!,
      );

      final updatedWeeks = (task.weeklyInfo?.weeks ?? []).map((w) {
        if (w.weekId == weekId) {
          return w.copyWith(
            weeklyInsights: WeeklyInsights.fromJson(insightsJson),
          );
        }
        return w;
      }).toList();

      final updatedTask = task.copyWith(
        weeklyInfo: (task.weeklyInfo ?? const WeeklyInfo()).copyWith(
          weeks: updatedWeeks,
        ),
      );

      await updateTask(updatedTask);

      // Also refresh Task Insights at the end of the week!
      await _refreshTaskInsightsIfNeeded(userId: userId, taskId: taskId);
    } catch (e) {
      logE('Silent weekly insight generation failed', error: e);
    } finally {
      _evaluatingWeekIds.remove(evalKey);
    }
  }

  Future<void> _refreshTaskInsightsIfNeeded({
    required String userId,
    required String taskId,
  }) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) return;

      final taskInsightsJson = await _aiService.generateTaskInsights(
        userId: userId,
        task: task,
      );

      final updatedMeta = (task.metadata ?? const Metadata()).copyWith(
        taskInsights: TaskInsights.fromJson(taskInsightsJson),
      );

      final updatedTask = task.copyWith(metadata: updatedMeta);
      await updateTask(updatedTask);
    } catch (e) {
      logW('Silent task insights update note: $e');
    }
  }

  /// Public method invoked by OfflineAiUpgradeManager when internet connectivity is restored
  Future<void> refreshAllInsights({
    required String userId,
    required String taskId,
  }) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) return;

      // 1. Refresh latest day insights if available
      final dailies = task.feedback?.dailyProgressList?.dailyFeedbacks ?? [];
      final lastCompletedDay = dailies.lastWhere(
        (d) => d.metrics?.isComplete == true,
        orElse: () => dailies.isNotEmpty ? dailies.last : const DailyFeedback(),
      );
      if (lastCompletedDay.dayId != null) {
        await _generateDayInsightsIfNeeded(
          userId: userId,
          taskId: taskId,
          dayId: lastCompletedDay.dayId!,
          forceRefresh: true,
        );
      }

      // 2. Refresh active week insights
      final activeWeek = task.weeklyInfo?.weeks?.firstWhere(
        (w) => w.isCompleted != true,
        orElse: () => task.weeklyInfo?.weeks?.last ?? const Week(),
      );
      if (activeWeek?.weekId != null) {
        await _generateWeeklyInsightsIfNeeded(
          userId: userId,
          taskId: taskId,
          weekId: activeWeek!.weekId!,
          forceRefresh: true,
        );
      }

      // 3. Refresh task-level insights
      await _refreshTaskInsightsIfNeeded(userId: userId, taskId: taskId);

      logI(
        '✨ Successfully refreshed all insight levels (Day, Week, Task) for WeekTask: $taskId',
      );
    } catch (e) {
      logW('Failed to refreshAllInsights for WeekTask $taskId: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // LEVEL 3: DAILY SCORING
  // ─────────────────────────────────────────────────────────────────────

  DailyFeedback _calculateDailyMetrics(
    DailyFeedback day,
    WeekTaskModel task, {
    DateTime? evalTime,
  }) {
    final now = evalTime ?? DateTime.now();
    final date = _parseDate(day.scheduledDate ?? '');
    final dayStart = _dayStart(task, date);
    final dayEnd = _dayEnd(task, date);
    final isPastEndTime = now.isAfter(dayEnd);
    final isBetweenStartAndEnd = now.isAfter(dayStart) && now.isBefore(dayEnd);
    final feedbackCount = day.feedbackCount ?? 0;
    final bool isExplicitlyComplete = day.metrics?.isComplete == true;

    // ── R3: Automatic Missed-Day Detection ──
    if (feedbackCount == 0) {
      if (isPastEndTime) {
        final failureInsights =
            day.dayInsights ??
            const DayInsights(
              strengths: [
                'Scheduled Day Registered: Scheduled session was tracked on calendar.',
              ],
              areasForImprovement: [
                'Session Incomplete: No feedback was recorded during the scheduled focus window.',
              ],
              recommendations: [
                'Set an alarm 15 minutes before the session to protect the allocated focus time.',
              ],
              tomorrowFocus: 'Resume focus on the next scheduled working day',
            );

        return day.copyWith(
          metrics: DailyMetrics(
            progress: 0,
            pointsEarned: 0,
            penaltyPoints: 100,
            netPoints: -100,
            rating: 0.0,
            timeSpentHours: 0.0,
            isComplete: false,
            status: DayStatus.missed,
            submissionQuality: null,
          ),
          dayInsights: failureInsights,
        );
      } else if (isBetweenStartAndEnd) {
        return day.copyWith(
          metrics: DailyMetrics(
            progress: 0,
            pointsEarned: 0,
            penaltyPoints: 0,
            netPoints: 0,
            rating: 0.0,
            timeSpentHours: 0.0,
            isComplete: false,
            status: DayStatus.inProgress,
            submissionQuality: null,
          ),
        );
      } else {
        return day.copyWith(
          metrics: DailyMetrics(
            progress: 0,
            pointsEarned: 0,
            penaltyPoints: 0,
            netPoints: 0,
            rating: 0.0,
            timeSpentHours: 0.0,
            isComplete: false,
            status: DayStatus.pending,
            submissionQuality: null,
          ),
        );
      }
    }

    // ── Check AI verification ──
    final subQuality = day.metrics?.submissionQuality;
    final aiFailed = subQuality == 'verified:fail';

    if (aiFailed) {
      final failureInsights =
          day.dayInsights ??
          const DayInsights(
            strengths: [
              'Attempt Logged: User submitted a daily feedback entry.',
            ],
            areasForImprovement: [
              'Verification Failed: Verification rubric standards were not met.',
            ],
            recommendations: [
              'Provide detailed written reflections or clear visual proof of work.',
            ],
            tomorrowFocus: 'Ensure verifiable proof in next scheduled session',
          );

      // ── R4: AI Authenticity Verification Failed (Resets points to 0, rating to 0.0, progress to 0) ──
      return day.copyWith(
        metrics: DailyMetrics(
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 100,
          netPoints: -100,
          rating: 0.0,
          timeSpentHours: (task.timeline?.hoursPerDay?.toDouble() ?? 1.0),
          isComplete: isPastEndTime || isExplicitlyComplete,
          status: (isPastEndTime || isExplicitlyComplete)
              ? DayStatus.missed
              : DayStatus.inProgress,
          submissionQuality: 'verified:fail',
        ),
        dayInsights: failureInsights,
      );
    }

    final wordCount = _wordCount(day.content?.feedbackText ?? '');
    final mediaCount = day.content?.mediaUrls?.length ?? 0;
    final durationHrs = task.timeline?.hoursPerDay?.toDouble() ?? 1.0;

    // Calculate standardized quality score (0 - 100)
    final qScore = WeeklyTaskAIService.calculateFeedbackQualityScore(
      wordCount: wordCount,
      mediaCount: mediaCount,
      isOnTime: true,
    );

    // ── Standardized Positive Points (Capped at 50 max) ──
    // 1. Base completion points: 15 pts for completing scheduled session
    int totalEarned = 15;

    // 2. Feedback Quality Contribution: 1 to 10 pts
    if (wordCount >= 5 || mediaCount > 0) {
      totalEarned += (qScore / 10).round().clamp(1, 10).toInt();
    }

    // 3. Media Bonus: +3 pts per photo (up to 10 pts)
    if (mediaCount > 0) {
      totalEarned += (mediaCount * 3).clamp(3, 10).toInt();
    }

    // Daily feedback positive points capped at 50 max
    totalEarned = totalEarned.clamp(0, 50).toInt();

    // ── Calculate penalties (only after session window has ended or session is complete) ──
    int totalPenalty = 0;
    if (isPastEndTime || isExplicitlyComplete) {
      final totalSlots = (durationHrs * 60 / 20).floor();
      final int slotPenalty = _slotPenalty(day, task, date, totalSlots);
      totalPenalty = slotPenalty;
    }

    // ── Final score ──
    final int netPoints = totalEarned - totalPenalty;
    final int progress = (netPoints > 0 ? (netPoints / 50.0 * 100) : 0)
        .clamp(0, 100)
        .toInt();

    // ── Composite Daily Rating (0.0 to 5.0) ──
    final double rating = _calculateDailyRating(
      netPoints: netPoints,
      qualityScore: qScore,
      wordCount: wordCount,
      mediaCount: mediaCount,
    );

    final String dayStatus = (isExplicitlyComplete || isPastEndTime)
        ? DayStatus.completed
        : DayStatus.inProgress;
    final bool isComplete = isExplicitlyComplete || isPastEndTime;

    return day.copyWith(
      metrics: DailyMetrics(
        progress: progress,
        pointsEarned: totalEarned,
        penaltyPoints: totalPenalty,
        netPoints: netPoints,
        rating: rating,
        timeSpentHours: durationHrs,
        isComplete: isComplete,
        status: dayStatus,
        submissionQuality:
            day.metrics?.submissionQuality ??
            WeeklyTaskAIService.mapQualityScoreToTier(qScore),
      ),
      dayInsights: day.dayInsights,
    );
  }

  int _slotPenalty(
    DailyFeedback day,
    WeekTaskModel task,
    DateTime date,
    int totalSlots,
  ) {
    if (totalSlots <= 0) return 0;

    final start = _dayStart(task, date);
    int missedSlots = 0;

    final timestamps = (day.feedbackTimestamps ?? [])
        .map((ts) => DateTime.tryParse(ts))
        .where((dt) => dt != null)
        .cast<DateTime>()
        .toList();

    for (int slot = 1; slot <= totalSlots; slot++) {
      final slotStart = start.add(Duration(minutes: (slot - 1) * 20));
      final windowStart = slotStart.subtract(const Duration(minutes: 2));
      final windowEnd = slotStart.add(const Duration(minutes: 22));

      final hasFeedback = timestamps.any(
        (ts) => ts.isAfter(windowStart) && ts.isBefore(windowEnd),
      );

      if (!hasFeedback) missedSlots++;
    }

    return missedSlots * 10;
  }

  int _wordCount(String text) =>
      text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

  /// Duration Bonus credited ONE TIME directly to task metadata based on scheduled hoursPerDay.
  static int calculateDurationBonus(int hoursPerDay) {
    if (hoursPerDay < 1) return 5;
    if (hoursPerDay <= 2) return 10;
    if (hoursPerDay <= 3) return 15;
    if (hoursPerDay <= 4) return 20;
    if (hoursPerDay <= 5) return 30;
    if (hoursPerDay <= 6) return 40;
    if (hoursPerDay <= 7) return 50;
    if (hoursPerDay <= 8) return 70;
    if (hoursPerDay <= 9) return 80;
    return 100;
  }

  double _calculateDailyRating({
    required int netPoints,
    required int qualityScore,
    required int wordCount,
    required int mediaCount,
  }) {
    if (netPoints <= 0) return 0.0;
    final completionRatio = (netPoints / 50.0).clamp(0.0, 1.0);
    final qualityRatio = (qualityScore / 100.0).clamp(0.0, 1.0);
    final evidenceRatio =
        (mediaCount > 0 ? 0.7 : 0.0) + (wordCount >= 30 ? 0.3 : 0.0);

    final composite =
        (0.40 * completionRatio + 0.40 * qualityRatio + 0.20 * evidenceRatio)
            .clamp(0.0, 1.0);
    final raw = 1.0 + (4.0 * composite);
    return (raw * 10).roundToDouble() / 10.0;
  }

  DailyFeedback _applyVerification(DailyFeedback day, dynamic result) {
    final passed = result.isPass as bool? ?? false;
    final quality =
        result.submissionQuality as String? ??
        (passed ? 'good' : 'insufficient');
    return day.copyWith(
      metrics: (day.metrics ?? DailyMetrics()).copyWith(
        submissionQuality: passed ? quality : 'verified:fail',
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // LEVEL 2: WEEKLY AGGREGATION
  // ─────────────────────────────────────────────────────────────────────

  WeeklyInfo _buildWeeklyInfo(WeekTaskModel task, List<DailyFeedback> dailies) {
    final weekMap = <int, List<DailyFeedback>>{};

    for (final d in dailies) {
      final date = _parseDate(d.scheduledDate ?? '');
      final weekNum = _isoWeekNumber(date);
      weekMap.putIfAbsent(weekNum, () => []).add(d);
    }

    final existingWeeks = task.weeklyInfo?.weeks ?? [];
    final weeks = <Week>[];

    for (final entry in weekMap.entries) {
      final weekNum = entry.key;
      final weekDays = entry.value;

      final refDate = _parseDate(weekDays.first.scheduledDate ?? '');
      final firstDay = refDate.subtract(Duration(days: refDate.weekday - 1));
      final lastDay = refDate.add(Duration(days: 7 - refDate.weekday));

      // ── R6: Weekly Aggregation & Consistency ──
      final skippedDays = weekDays
          .where((d) => d.metrics?.status == DayStatus.skipped)
          .length;
      final effectiveDays = weekDays.length - skippedDays;

      final totalEarned = weekDays.fold<int>(
        0,
        (s, d) => s + (d.metrics?.pointsEarned ?? 0),
      );
      final totalPenalty = weekDays.fold<int>(
        0,
        (s, d) => s + (d.metrics?.penaltyPoints ?? 0),
      );
      final totalNet = totalEarned - totalPenalty;

      final maxPossible = effectiveDays * 50;
      final progress = (totalNet > 0 && maxPossible > 0)
          ? (totalNet / maxPossible * 100).clamp(0, 100).toInt()
          : 0;

      final ratedDays = weekDays
          .where((d) => (d.metrics?.rating ?? 0) > 0)
          .length;
      final totalRating = weekDays
          .map((d) => d.metrics?.rating ?? 0.0)
          .fold(0.0, (a, b) => a + b);
      final avgRating = (totalNet <= 0 || ratedDays == 0)
          ? 0.0
          : (totalRating / ratedDays).clamp(0.0, 5.0);

      final completed = weekDays
          .where((d) => d.metrics?.status == DayStatus.completed)
          .length;
      final consistency = effectiveDays > 0
          ? ((completed / effectiveDays) * 100).clamp(0, 100).toInt()
          : 0;

      final existing = existingWeeks.firstWhere(
        (w) => w.weekNumber == weekNum,
        orElse: () => Week(weekId: const Uuid().v4(), weekNumber: weekNum),
      );

      final now = DateTime.now();
      final isPastEndDate = now.isAfter(lastDay.add(const Duration(days: 1)));
      final isWeekComplete =
          (completed == effectiveDays && effectiveDays > 0) ||
          (existing.isCompleted == true) ||
          (isPastEndDate && effectiveDays > 0);

      weeks.add(
        Week(
          weekId: existing.weekId,
          weekNumber: weekNum,
          startDate: _fmtDate(firstDay),
          endDate: _fmtDate(lastDay),
          isCompleted: isWeekComplete,
          metrics: WeekMetrics(
            progress: progress,
            pointsEarned: totalEarned,
            penaltyPoints: totalPenalty,
            netPoints: totalNet,
            rating: double.parse(avgRating.toStringAsFixed(2)),
            completedDays: completed,
            totalScheduledDays: effectiveDays,
            missedDays: weekDays
                .where((d) => d.metrics?.status == DayStatus.missed)
                .length,
            streakDays: _streakFromDays(weekDays),
            consistencyPercentage: consistency,
          ),
          weeklyInsights: existing.weeklyInsights,
        ),
      );
    }

    weeks.sort((a, b) => (a.weekNumber ?? 0).compareTo(b.weekNumber ?? 0));

    return WeeklyInfo(
      currentWeek: weeks.isNotEmpty ? 'week_${weeks.last.weekNumber}' : null,
      totalWeeks: weeks.length,
      weeks: weeks,
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // LEVEL 1: OVERALL AGGREGATION
  // ─────────────────────────────────────────────────────────────────────

  Metadata _buildMetadata(
    WeekTaskModel task,
    List<DailyFeedback> dailies,
    WeeklyInfo weeklyInfo,
  ) {
    final effective = dailies
        .where((d) => d.metrics?.status != DayStatus.skipped)
        .toList();

    final durationBonus =
        (task.metadata?.durationBonus != null &&
            task.metadata!.durationBonus > 0)
        ? task.metadata!.durationBonus
        : calculateDurationBonus(task.timeline?.hoursPerDay ?? 1);

    final dailyEarned = effective.fold<int>(
      0,
      (s, d) => s + (d.metrics?.pointsEarned ?? 0),
    );
    final totalPenalty = effective.fold<int>(
      0,
      (s, d) => s + (d.metrics?.penaltyPoints ?? 0),
    );
    final totalEarned = dailyEarned + durationBonus;
    final totalNet = totalEarned - totalPenalty;

    final maxPossible = effective.length * 50;
    final progress = (totalNet > 0 && maxPossible > 0)
        ? (totalNet / maxPossible * 100).clamp(0, 100).toInt()
        : 0;

    final ratedDays = effective
        .where((d) => (d.metrics?.rating ?? 0) > 0)
        .length;
    final totalRating = effective
        .map((d) => d.metrics?.rating ?? 0.0)
        .fold(0.0, (a, b) => a + b);
    final avgRating = (totalNet <= 0 || ratedDays == 0)
        ? 0.0
        : (totalRating / ratedDays).clamp(0.0, 5.0);

    // ── R7: Consistency Score ──
    final consistencyScore = _consistencyFromNets(
      effective.map((d) => d.metrics?.netPoints ?? 0).toList(),
    ).toDouble();

    final missedDates = dailies
        .where((d) => d.metrics?.status == DayStatus.missed)
        .map((d) => d.scheduledDate ?? '')
        .where((s) => s.isNotEmpty)
        .toList();

    String? bestDay, worstDay;
    if (effective.isNotEmpty) {
      final sorted = [...effective]
        ..sort(
          (a, b) =>
              (a.metrics?.netPoints ?? 0).compareTo(b.metrics?.netPoints ?? 0),
        );
      worstDay = sorted.first.scheduledDate;
      bestDay = sorted.last.scheduledDate;
    }

    final completionRate = effective.isNotEmpty
        ? ((effective
                          .where(
                            (d) => d.metrics?.status == DayStatus.completed,
                          )
                          .length /
                      effective.length) *
                  100)
              .round()
        : 0;

    // ── R7: Gamified Reward Tiers (8-Level System) ──
    int highestTierLevel = 0;
    String highestTierName = 'none';
    List<String> unlockedTiers = [];

    if (progress >= 60 && avgRating >= 2.0) {
      highestTierLevel = 1;
      highestTierName = 'Spark';
      unlockedTiers.add('Spark');
    }
    if (progress >= 70 && avgRating >= 3.0 && completionRate >= 40) {
      highestTierLevel = 2;
      highestTierName = 'Flame';
      unlockedTiers.add('Flame');
    }
    if (progress >= 80 && avgRating >= 3.5 && completionRate >= 70) {
      highestTierLevel = 3;
      highestTierName = 'Ember';
      unlockedTiers.add('Ember');
    }
    if (progress >= 85 && avgRating >= 4.0 && completionRate >= 80) {
      highestTierLevel = 4;
      highestTierName = 'Blaze';
      unlockedTiers.add('Blaze');
    }
    if (progress >= 90 && avgRating >= 4.2 && completionRate >= 85) {
      highestTierLevel = 5;
      highestTierName = 'Crystal';
      unlockedTiers.add('Crystal');
    }
    if (progress >= 93 && avgRating >= 4.5 && completionRate >= 90) {
      highestTierLevel = 6;
      highestTierName = 'Prism';
      unlockedTiers.add('Prism');
    }
    if (progress >= 96 && avgRating >= 4.7 && completionRate >= 95) {
      highestTierLevel = 7;
      highestTierName = 'Radiant';
      unlockedTiers.add('Radiant');
    }
    if (progress >= 99 && avgRating >= 4.9 && completionRate >= 98) {
      highestTierLevel = 8;
      highestTierName = 'Nova';
      unlockedTiers.add('Nova');
    }

    final rewardsSummary = RewardsSummary(
      totalRewardsEarned: unlockedTiers.length,
      highestTierAchieved: highestTierName,
      highestTierLevel: highestTierLevel,
      totalRewardPoints: totalEarned,
      totalAchievementBonus: 0,
      rewardTiersUnlocked: unlockedTiers,
      lastRewardEarned: unlockedTiers.isNotEmpty
          ? DateTime.now().toIso8601String()
          : null,
    );

    return Metadata(
      progress: progress,
      pointsEarned: totalEarned,
      durationBonus: durationBonus,
      penaltyPoints: totalPenalty,
      netTotalPoints: totalNet,
      rating: double.parse(avgRating.toStringAsFixed(2)),
      consistencyScore: consistencyScore,
      totalScheduledDays: effective.length,
      completedDays: effective
          .where((d) => d.metrics?.status == DayStatus.completed)
          .length,
      missedDays: effective
          .where((d) => d.metrics?.status == DayStatus.missed)
          .length,
      missedDates: missedDates,
      bestDay: bestDay ?? '',
      worstDay: worstDay ?? '',
      status: task.indicators?.status ?? '',
      rewardsSummary: rewardsSummary,
      taskInsights: task.metadata?.taskInsights,
    );
  }

  int _consistencyFromNets(List<int> nets) {
    if (nets.isEmpty) return 0;
    if (nets.length == 1) return nets.first > 0 ? 100 : 0;

    final mean = nets.reduce((a, b) => a + b) / nets.length;
    if (mean <= 0) return 0;

    final variance =
        nets.map((n) => math.pow(n - mean, 2)).reduce((a, b) => a + b) /
        nets.length;
    final stdDev = math.sqrt(variance);
    final cv = stdDev / mean;

    return (100 * (1 - cv.clamp(0.0, 1.0))).toInt();
  }

  int _streakFromDays(List<DailyFeedback> days) {
    int streak = 0;
    for (final d in days.reversed) {
      if (d.metrics?.status == DayStatus.completed) {
        streak++;
      } else if (d.metrics?.status == DayStatus.skipped) {
        continue;
      } else {
        break;
      }
    }
    return streak;
  }

  int _isoWeekNumber(DateTime date) {
    final utcDate = DateTime.utc(date.year, date.month, date.day);
    final thursday = utcDate.add(
      Duration(days: 4 - (utcDate.weekday == 7 ? 7 : utcDate.weekday)),
    );
    final jan1 = DateTime.utc(thursday.year, 1, 1);
    return ((thursday.difference(jan1).inDays) ~/ 7) + 1;
  }

  // ─────────────────────────────────────────────────────────────────────
  // HELPER: Backfill Scheduled Days
  // ─────────────────────────────────────────────────────────────────────

  List<DailyFeedback> _backfillScheduledDays(WeekTaskModel task) {
    final existing = Map<String, DailyFeedback>.fromEntries(
      (task.feedback?.dailyProgressList?.dailyFeedbacks ?? [])
          .where((d) => d.scheduledDate != null)
          .map((d) => MapEntry(d.scheduledDate!, d)),
    );

    final scheduled = _scheduledDatesUpToNow(task);
    for (final date in scheduled) {
      final key = _fmtDate(date);
      if (!existing.containsKey(key)) {
        existing[key] = DailyFeedback(
          dayId: const Uuid().v4(),
          dayOfWeek: DateFormat('EEEE').format(date),
          scheduledDate: key,
          feedbackCount: 0,
          metrics: DailyMetrics(status: DayStatus.pending),
        );
      }
    }

    final list = existing.values.toList()
      ..sort(
        (a, b) => (a.scheduledDate ?? '').compareTo(b.scheduledDate ?? ''),
      );

    return list;
  }

  // ─────────────────────────────────────────────────────────────────────
  // DERIVE TASK STATUS
  // ─────────────────────────────────────────────────────────────────────

  String _deriveTaskStatus(
    WeekTaskModel task,
    List<DailyFeedback> dailies,
    DateTime now, {
    int currentProgress = 0,
  }) {
    if (task.indicators?.status == TaskStatus.cancelled) {
      return TaskStatus.cancelled;
    }
    if (task.indicators?.status == TaskStatus.onHold) {
      return TaskStatus.onHold;
    }

    final startStr = task.timeline?.startDate;
    final endStr = task.timeline?.endDate;

    DateTime? start;
    if (startStr != null) {
      start = DateTime.tryParse(startStr);
      if (start != null) {
        if (now.isBefore(start.subtract(const Duration(days: 1)))) {
          return TaskStatus.pending;
        } else if (now.isBefore(start)) {
          return TaskStatus.upcoming;
        }
      }
    }

    if (endStr != null) {
      final end = DateTime.tryParse(endStr);
      if (end != null) {
        final endOfTask = DateTime(
          end.year,
          end.month,
          end.day,
          23,
          59,
          59,
          999,
        );
        if (now.isAfter(endOfTask)) {
          final effective = dailies
              .where((d) => d.metrics?.status != DayStatus.skipped)
              .toList();
          final completed = effective
              .where((d) => d.metrics?.status == DayStatus.completed)
              .length;
          final allDone = effective.isNotEmpty && completed == effective.length;
          final progress = currentProgress;
          final avgRating = task.metadata?.rating ?? 0.0;
          final meetsThresholds = (progress >= 70 && avgRating >= 3.5);

          if (allDone || meetsThresholds) {
            return TaskStatus.completed;
          }
          final isHighPriority =
              task.indicators?.priority?.toLowerCase() == 'high';
          return isHighPriority ? TaskStatus.failed : TaskStatus.missed;
        }
      }
    }

    return TaskStatus.inProgress;
  }

  // ─────────────────────────────────────────────────────────────────────
  // R8: AUTO-REPEAT LOGIC
  // ─────────────────────────────────────────────────────────────────────

  Future<void> _autoRepeat(WeekTaskModel task) async {
    final startStr = task.timeline?.startDate;
    final endStr = task.timeline?.endDate;
    if (startStr == null || endStr == null) return;

    final startDate = DateTime.tryParse(startStr);
    final expectedEnd = DateTime.tryParse(endStr);
    if (startDate == null || expectedEnd == null) return;

    final nextWeekStart = startDate.add(const Duration(days: 7));
    if (!nextWeekStart.isBefore(expectedEnd)) return;

    final existing = await _powerSync.executeQuery(
      "SELECT 1 FROM $_tableName WHERE user_id IS ? AND category_id IS ? AND category_type IS ? AND json_extract(about_task, '\$.task_name') IS ? AND json_extract(timeline, '\$.start_date') = ?",
      parameters: [
        task.userId,
        task.categoryId,
        task.categoryType,
        task.aboutTask?.taskName,
        _fmtDate(nextWeekStart),
      ],
    );
    if (existing.isNotEmpty) return;

    final newTask = WeekTaskModel(
      id: const Uuid().v4(),
      userId: task.userId,
      categoryId: task.categoryId,
      categoryType: task.categoryType,
      subTypes: task.subTypes,
      aboutTask: task.aboutTask,
      indicators: Indicators(
        status: TaskStatus.pending,
        priority: task.indicators?.priority,
      ),
      timeline: Timeline(
        isUnspecified: task.timeline?.isUnspecified,
        workingDays: task.timeline?.workingDays,
        hoursPerDay: task.timeline?.hoursPerDay,
        startDate: _fmtDate(nextWeekStart),
        endDate: _fmtDate(expectedEnd.add(const Duration(days: 7))),
        dailyTimeSlot: task.timeline?.dailyTimeSlot,
        totalWeeks: task.timeline?.totalWeeks,
        totalDays: task.timeline?.totalDays,
      ),
      weeklyInfo: null,
      metadata: Metadata(status: TaskStatus.pending, progress: 0),
      feedback: Feedback(
        dailyProgressList: DailyProgressList(dailyFeedbacks: []),
      ),
      socialInfo: const WeeklyTaskSocialInfo(isPosted: false),
      shareInfo: const WeeklyTaskShareInfo(isShared: false),
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
    );

    await createTask(newTask);
  }

  // ─────────────────────────────────────────────────────────────────────
  // ADDITIONAL REQUIRED METHODS
  // ─────────────────────────────────────────────────────────────────────

  Future<bool> canAddFeedback(String taskId, {DateTime? date}) async {
    final task = await getTaskById(taskId);
    if (task == null) return false;
    final target = date ?? DateTime.now();
    if (_isTaskLocked(task)) return false;
    if (!_isScheduled(task, target)) return false;
    return _isWithinDailyWindow(task, target);
  }

  Future<Duration> getTimeUntilNextFeedback(
    String taskId, {
    DateTime? date,
  }) async {
    final task = await getTaskById(taskId);
    if (task == null) return Duration.zero;
    final target = date ?? DateTime.now();
    final dayEnd = _dayEnd(task, target);
    final now = DateTime.now();
    if (now.isAfter(dayEnd)) return Duration.zero;
    return dayEnd.difference(now);
  }

  Future<WeekTaskModel?> addMediaFeedback({
    required String taskId,
    required DateTime date,
    required String filePath,
    required String text,
    bool markDayCompleted = false,
  }) async {
    return addFeedback(
      taskId: taskId,
      date: date,
      feedbackText: text,
      mediaPaths: [filePath],
      markDayCompleted: markDayCompleted,
    );
  }

  Future<WeekTaskModel?> addFinalText({
    required String taskId,
    required DateTime date,
    required String text,
    bool markDayCompleted = false,
  }) async {
    return addFeedback(
      taskId: taskId,
      date: date,
      feedbackText: text,
      markDayCompleted: markDayCompleted,
    );
  }

  Future<void> autoMarkMissedDays(String userId) async {
    final tasks = await getUserTasks(userId, limit: 200);
    final now = DateTime.now();

    for (final task in tasks) {
      if (task.indicators?.status == TaskStatus.completed ||
          task.indicators?.status == TaskStatus.onHold ||
          task.indicators?.status == TaskStatus.cancelled) {
        continue;
      }

      // Check if there is actually any scheduled day that needs to be evaluated
      final scheduledDates = _scheduledDatesUpToNow(task);
      final existingDailies = Map<String, DailyFeedback>.fromEntries(
        (task.feedback?.dailyProgressList?.dailyFeedbacks ?? [])
            .where((d) => d.scheduledDate != null)
            .map((d) => MapEntry(d.scheduledDate!, d)),
      );

      bool needsRecalculation = false;
      for (final date in scheduledDates) {
        final key = _fmtDate(date);
        final day = existingDailies[key];
        final dayEnd = _dayEnd(task, date);
        final isPastEndTime = now.isAfter(dayEnd);

        if (day == null) {
          if (isPastEndTime) {
            needsRecalculation = true;
            break;
          }
        } else {
          final status = day.metrics?.status ?? '';
          if (status != DayStatus.completed &&
              status != DayStatus.missed &&
              status != DayStatus.skipped) {
            if (isPastEndTime) {
              needsRecalculation = true;
              break;
            }
          }
        }
      }

      if (needsRecalculation) {
        await _recalculateAndSave(task);
      }
    }
  }

  Future<Map<String, dynamic>> getTaskStats(String userId) async {
    final tasks = await getUserTasks(userId);
    return {
      'total': tasks.length,
      'completed': tasks
          .where((t) => t.indicators?.status == TaskStatus.completed)
          .length,
      'active': tasks
          .where((t) => t.indicators?.status == TaskStatus.active)
          .length,
      'on_hold': tasks
          .where((t) => t.indicators?.status == TaskStatus.onHold)
          .length,
    };
  }

  Future<Map<String, dynamic>> getStreakStats(String userId) async {
    final tasks = await getUserTasks(userId);
    int longestStreak = 0;
    for (final task in tasks) {
      final weeks = task.weeklyInfo?.weeks ?? [];
      for (final week in weeks) {
        final streak = week.metrics?.streakDays ?? 0;
        if (streak > longestStreak) longestStreak = streak;
      }
    }
    return {'longest_streak': longestStreak, 'current_streak': 0};
  }

  Future<String?> createPostFromTask(
    WeekTaskModel task, {
    String? caption,
    String visibility = 'public',
  }) async {
    try {
      final post = await PostRepository().createPostFromSource(
        postType: 'weekly_task',
        sourceId: task.id,
        caption: caption,
        visibility: visibility,
      );
      return post?.id;
    } catch (e) {
      logE('createPostFromTask error', error: e);
      return null;
    }
  }

  Future<bool> deletePost(String postId, String userId) async {
    try {
      return await PostRepository().deletePost(postId);
    } catch (e) {
      logE('deletePost error', error: e);
      return false;
    }
  }

  Future<List<WeekTaskModel>> getTasksForDate(
    String userId,
    DateTime date,
  ) async {
    try {
      final tasks = await getUserTasks(userId);
      return tasks.where((task) {
        final startStr = task.timeline?.startDate;
        final endStr = task.timeline?.endDate;
        if (startStr == null || endStr == null) return false;

        final start = DateTime.tryParse(startStr);
        final end = DateTime.tryParse(endStr);
        if (start == null || end == null) return false;

        final d = DateTime(date.year, date.month, date.day);
        final s = DateTime(start.year, start.month, start.day);
        final e = DateTime(end.year, end.month, end.day);

        if (d.isBefore(s) || d.isAfter(e)) return false;
        return _isScheduled(task, date);
      }).toList();
    } catch (e, st) {
      logE('getTasksForDate error', error: e, stackTrace: st);
      return [];
    }
  }

  Future<bool> deleteTask(String taskId) async {
    try {
      logI('🗑️ Cascade deleting weekly task: $taskId');
      final task = await getTaskById(taskId);

      // 1. Write to local_sync_exclusions table to prevent resurrecting deleted task
      try {
        await _powerSync.execute(
          'INSERT OR REPLACE INTO local_sync_exclusions (excluded_id, table_name, created_at) VALUES (?, ?, ?)',
          [taskId, _tableName, DateTime.now().toIso8601String()],
        );
      } catch (e) {
        logW('Could not write to local_sync_exclusions: $e');
      }

      // 2. Attached Storage Media deletion from Supabase Storage (weekly-task-media bucket)
      if (task != null) {
        try {
          final mediaUrls = <String>[];
          final mainMedia = task.aboutTask?.mediaUrl;
          if (mainMedia != null && mainMedia.isNotEmpty) {
            mediaUrls.add(mainMedia);
          }
          final feedbacks =
              task.feedback?.dailyProgressList?.dailyFeedbacks ?? [];
          for (final day in feedbacks) {
            for (final m in day.content?.mediaUrls ?? <MediaUrl>[]) {
              if (m.url != null && m.url!.isNotEmpty) {
                mediaUrls.add(m.url!);
              }
            }
          }

          for (final url in mediaUrls) {
            await _mediaService
                .deleteSingle(
                  mediaUrl: url,
                  bucket: MediaBucket.weeklyTaskMedia,
                )
                .catchError((_) => false);
          }
        } catch (e) {
          logW('Error removing storage media for weekly task $taskId: $e');
        }
      }

      // 3. Supabase Cloud cascade deletion (weekly_tasks, posts, chat_messages)
      try {
        final supabase = _supabase;
        if (supabase != null) {
          await supabase.from('posts').delete().eq('source_id', taskId);
          await supabase
              .from('chat_messages')
              .delete()
              .eq('shared_content_id', taskId);
          await supabase.from('weekly_tasks').delete().eq('id', taskId);
        }
      } catch (e) {
        logW('Supabase cloud delete failed (might be offline): $e');
      }

      // 4. Local PowerSync cascade deletion
      await _powerSync.deleteWhere('posts', 'source_id = ?', [taskId]);
      await _powerSync.deleteWhere('chat_messages', 'shared_content_id = ?', [
        taskId,
      ]);
      await _powerSync.delete(_tableName, taskId);

      // 5. Cancel notifications
      await _notificationService.cancelNotificationsForTask(taskId);

      logI('✅ Successfully cascade deleted weekly task: $taskId');
      return true;
    } catch (e, stack) {
      logE('❌ Error deleting week task', error: e, stackTrace: stack);
      return false;
    }
  }
}
