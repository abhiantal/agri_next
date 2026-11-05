// ============================================================
// FILE: lib/features/day_task/providers/day_task_provider.dart
// v3 — Single feedback evaluation after deadline
// ============================================================

import 'package:flutter/material.dart' hide Feedback;
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'package:uuid/uuid.dart';
import '../../../../../../widgets/logger.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../../../notifications/services/day_task_notification_service.dart';
import '../models/day_task_model.dart';
import '../repositories/day_task_repository.dart';
import 'package:time_chart/ai_services/features/personal/day_task_ai_service.dart';

class DayTaskProvider extends ChangeNotifier {
  final DayTaskRepository _repository;
  final DayTaskAIService _aiService;
  StreamSubscription<List<DayTaskModel>>? _tasksSubscription;
  Timer? _evaluationTimer;
  final Set<String> _evaluatingTaskIds = <String>{};

  List<DayTaskModel> _tasks = [];
  bool _isLoading = false;
  String? _error;
  String? _currentUserId;

  List<DayTaskModel> get tasks => _tasks;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // -------------------------------------------------------------------------
  // COMPUTED GETTERS
  // -------------------------------------------------------------------------

  List<DayTaskModel> get todayTasks {
    final now = DateTime.now();
    return _tasks.where((t) => t.isScheduledOn(now)).toList();
  }

  List<DayTaskModel> tasksForDate(DateTime date) {
    return _tasks.where((t) => t.isScheduledOn(date)).toList();
  }

  bool hasTasksOnDate(DateTime date) {
    return _tasks.any((t) => t.isScheduledOn(date));
  }

  List<DateTime> get datesWithTasks {
    final dates = <DateTime>{};
    for (final t in _tasks) {
      final d = t.scheduledDate;
      dates.add(DateTime(d.year, d.month, d.day));
    }
    return dates.toList()..sort((a, b) => b.compareTo(a));
  }

  List<DayTaskModel> get activeTasks =>
      _tasks.where((t) => !t.metadata.isComplete).toList();

  List<DayTaskModel> get completedTasks =>
      _tasks.where((t) => t.metadata.isComplete).toList();

  int get totalPoints =>
      _tasks.fold(0, (sum, t) => sum + t.metadata.pointsEarned);

  int get totalNetPoints =>
      _tasks.fold(0, (sum, t) => sum + t.metadata.netPoints);

  // -------------------------------------------------------------------------
  // INITIALIZATION
  // -------------------------------------------------------------------------

  DayTaskProvider({DayTaskRepository? repository, DayTaskAIService? aiService})
    : _repository = repository ?? DayTaskRepository(),
      _aiService = aiService ?? DayTaskAIService() {
    _startEvaluationTimer();
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      _currentUserId = uid;
      loadTasks();
    }
  }

  void clear() {
    _tasksSubscription?.cancel();
    _tasksSubscription = null;
    _tasks = [];
    _currentUserId = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  void updateAuth(AuthProvider auth) {
    final isAuthenticated = auth.isAuthenticated;
    final newUserId =
        auth.currentUser?.id ?? Supabase.instance.client.auth.currentUser?.id;

    if (!isAuthenticated || newUserId == null) {
      if (_currentUserId != null) {
        logI('User logged out - clearing DayTaskProvider');
        clear();
      }
      return;
    }

    if (_currentUserId != null && _currentUserId != newUserId) {
      logI(
        'User switched from $_currentUserId to $newUserId - resetting DayTaskProvider',
      );
      clear();
      setUserId(newUserId);
    } else if (_currentUserId == null || _tasksSubscription == null) {
      setUserId(newUserId);
    }
  }

  void setUserId(String userId) {
    _currentUserId = userId;
    if (_tasksSubscription != null) return;
    loadTasks();
  }

  // -------------------------------------------------------------------------
  // EVALUATION TIMER - Checks every minute for tasks to evaluate
  // -------------------------------------------------------------------------

  void _startEvaluationTimer() {
    _evaluationTimer?.cancel();
    _evaluationTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _autoEvaluateCompletedTasks();
      _updateTaskStatuses();
    });
  }

  // -------------------------------------------------------------------------
  // GET TASK BY ID
  // -------------------------------------------------------------------------

  Future<DayTaskModel?> getDayTask(String taskId) async {
    try {
      return _tasks.firstWhere((t) => t.id == taskId);
    } catch (_) {
      try {
        final task = await _repository.getTaskById(taskId);
        if (task != null) {
          final idx = _tasks.indexWhere((t) => t.id == task.id);
          if (idx != -1) {
            _tasks[idx] = task;
          } else {
            _tasks.add(task);
          }
          notifyListeners();
        }
        return task;
      } catch (e) {
        logE('Error fetching task by ID', error: e);
        return null;
      }
    }
  }

  // -------------------------------------------------------------------------
  // ADD FEEDBACK (Multiple submissions allowed)
  // -------------------------------------------------------------------------

  Future<bool> addFeedback({
    required String taskId,
    required String feedbackText,
    List<String>? keyLearnings,
    List<String>? challengesFaced,
    List<String>? mediaUrls,
  }) async {
    try {
      if (taskId.isEmpty) {
        logE('❌ Cannot add feedback: task_id is empty');
        return false;
      }

      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      if (taskIndex == -1) {
        logE('❌ Task not found locally: $taskId');
        return false;
      }

      final task = _tasks[taskIndex];

      // Check if task is still active or overdue
      final now = DateTime.now();
      if (now.isBefore(task.timeline.startingTime)) {
        _error = 'Cannot submit feedback before task starts';
        notifyListeners();
        return false;
      }

      final taskDate =
          DateTime.tryParse(task.timeline.taskDate) ??
          task.timeline.startingTime;
      final endOfDay = DateTime(
        taskDate.year,
        taskDate.month,
        taskDate.day,
        23,
        59,
        59,
        999,
      );

      if (now.isAfter(endOfDay)) {
        _error = 'Task is locked. Feedback window closed at midnight.';
        notifyListeners();
        return false;
      }

      final newFeedbackItem = FeedbackItem(
        feedbackNumber: '${task.feedback.comments.items.length + 1}',
        text: feedbackText.trim(),
        mediaUrls: mediaUrls ?? [],
        timestamp: now.toUtc().toIso8601String(),
      );

      final updatedComments = task.feedback.comments.copyWith(
        items: [...task.feedback.comments.items, newFeedbackItem],
      );

      final updatedFeedback = task.feedback.copyWith(comments: updatedComments);

      // Status determination:
      // If submitted after endingTime (overdue window): concludes session -> completed!
      // If submitted during session (before endingTime): task strictly remains inProgress!
      final localNow = DateTime.now();
      final localEnding = task.timeline.endingTime.toLocal();
      final bool isPastEnding = localNow.isAfter(localEnding);
      final String nextStatus = isPastEnding ? 'completed' : 'inProgress';
      final bool nextIsComplete = isPastEnding;

      final updatedTask = task.copyWith(
        feedback: updatedFeedback,
        indicators: task.indicators.copyWith(status: nextStatus),
        timeline: task.timeline.copyWith(
          completionTime: isPastEnding
              ? (task.timeline.completionTime ?? localNow)
              : null,
          overdue: isPastEnding ? false : task.timeline.overdue,
        ),
        metadata: task.metadata.copyWith(
          isComplete: nextIsComplete,
          lastFeedbackAt: localNow,
        ),
        updatedAt: localNow,
      );

      final result = await _repository.updateTask(updatedTask);

      if (result != null) {
        final idx = _tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          _tasks[idx] = result;
          notifyListeners();
        }

        // Only evaluate and cancel notifications when session has concluded (past ending time)
        if (isPastEnding) {
          // Immediately cancel any pending local notifications and overdue alarms
          await DayTaskNotificationService().cancelNotificationsForTask(taskId);

          // Run AI evaluation in background ONLY ONCE upon completion
          if (result.metadata.taskInsights == null) {
            unawaited(_evaluateTask(result, forceComplete: true));
          }
        }
        return true;
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error adding feedback', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE TASK MEDIA URL
  // -------------------------------------------------------------------------

  Future<void> updateTaskMediaUrl({
    required String taskId,
    required String mediaUrl,
  }) async {
    try {
      final existingTask = await getDayTask(taskId);
      if (existingTask != null) {
        final updatedTask = existingTask.copyWith(
          aboutTask: existingTask.aboutTask.copyWith(mediaUrl: mediaUrl),
        );
        final updated = await _repository.updateTask(updatedTask);
        if (updated != null) {
          final index = _tasks.indexWhere((t) => t.id == taskId);
          if (index != -1) {
            _tasks[index] = updated;
            notifyListeners();
          }
        }
      }
    } catch (e) {
      logE('Silent media URL update failed', error: e);
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE FEEDBACK MEDIA
  // -------------------------------------------------------------------------

  Future<void> updateFeedbackMedia({
    required String taskId,
    required List<String> mediaUrls,
  }) async {
    try {
      final existingTask = await getDayTask(taskId);
      if (existingTask != null && mediaUrls.isNotEmpty) {
        final currentItems = existingTask.feedback.comments.items;
        if (currentItems.isNotEmpty) {
          final lastItem = currentItems.last;
          final updatedLastItem = lastItem.copyWith(mediaUrls: mediaUrls);
          final newItems = List<FeedbackItem>.from(currentItems);
          newItems[newItems.length - 1] = updatedLastItem;

          final updatedComments = existingTask.feedback.comments.copyWith(
            items: newItems,
          );
          final updatedFeedback = existingTask.feedback.copyWith(
            comments: updatedComments,
          );

          final updatedTask = existingTask.copyWith(
            feedback: updatedFeedback,
            updatedAt: DateTime.now(),
          );

          final updated = await _repository.updateTask(updatedTask);
          if (updated != null) {
            final index = _tasks.indexWhere((t) => t.id == taskId);
            if (index != -1) {
              _tasks[index] = updated;
              notifyListeners();
            }
          }
        }
      }
    } catch (e) {
      logE('Silent feedback media update failed', error: e);
    }
  }

  // -------------------------------------------------------------------------
  // AUTO EVALUATE COMPLETED TASKS (After deadline)
  // -------------------------------------------------------------------------

  Future<void> _autoEvaluateCompletedTasks() async {
    try {
      _currentUserId ??= Supabase.instance.client.auth.currentUser?.id;
      if (_tasks.isEmpty || _currentUserId == null) return;

      final now = DateTime.now();
      bool hasUpdates = false;

      for (final task in _tasks) {
        final taskDate =
            DateTime.tryParse(task.timeline.taskDate) ??
            task.timeline.startingTime;
        final endOfDay = DateTime(
          taskDate.year,
          taskDate.month,
          taskDate.day,
          23,
          59,
          59,
          999,
        );

        // 1. PAST MIDNIGHT LOCK (End of Day)
        if (now.isAfter(endOfDay)) {
          // If task already has insights, it has already been evaluated once
          if (task.metadata.taskInsights != null) continue;

          if (task.feedbackCount > 0) {
            logI('🎯 Auto-evaluating completed task past midnight: ${task.id}');
            await _evaluateTask(task, forceComplete: true);
            hasUpdates = true;
          } else {
            logI(
              '❌ Auto-missing task past midnight with 0 feedback: ${task.id}',
            );
            await _autoFailTask(task);
            hasUpdates = true;
          }
          continue;
        }

        // 2. PAST ENDING TIME (Between endingTime and Midnight)
        final taskEnding = task.timeline.endingTime.toLocal();
        if (now.isAfter(taskEnding) && now.isBefore(endOfDay)) {
          if (task.metadata.taskInsights != null) {
            continue; // Already evaluated once
          }

          if (task.feedbackCount > 0) {
            // Task has feedback -> Session concluded successfully! Mark completed & evaluate ONCE
            logI(
              '🎯 Session ended with feedback, evaluating and completing once: ${task.id}',
            );
            await _evaluateTask(task, forceComplete: true);
            hasUpdates = true;
          } else if (!task.timeline.overdue &&
              task.indicators.status != 'overdue') {
            // Session ended with 0 feedback: mark overdue
            logI(
              '⏰ Session ended with 0 feedback, transitioning to overdue: ${task.id}',
            );
            final overdueTask = task.copyWith(
              indicators: task.indicators.copyWith(status: 'overdue'),
              timeline: task.timeline.copyWith(overdue: true),
              updatedAt: now,
            );
            final updated = await _repository.updateTask(overdueTask);
            if (updated != null) {
              final idx = _tasks.indexWhere((t) => t.id == task.id);
              if (idx != -1) {
                _tasks[idx] = updated;
              }
              hasUpdates = true;
            }
          }
        }
      }

      if (hasUpdates) {
        notifyListeners();
      }
    } catch (e, stack) {
      logE('❌ Error in auto-evaluation', error: e, stackTrace: stack);
    }
  }

  // -------------------------------------------------------------------------
  // EVALUATE TASK (Internal method - runs ONLY ONCE per task)
  // -------------------------------------------------------------------------

  Future<void> _evaluateTask(
    DayTaskModel task, {
    bool forceComplete = false,
  }) async {
    if (_evaluatingTaskIds.contains(task.id)) {
      logI(
        '⚠️ Task ${task.id} evaluation already running in background. Skipping.',
      );
      return;
    }
    if (task.metadata.isComplete && task.metadata.taskInsights != null) {
      logI(
        'ℹ️ Task ${task.id} has already been evaluated with insights. Skipping.',
      );
      return;
    }

    _evaluatingTaskIds.add(task.id);
    try {
      _currentUserId ??= Supabase.instance.client.auth.currentUser?.id;
      if (_currentUserId == null) return;

      logI(
        '🤖 Running AI verification & insights for task: ${task.id} (${task.aboutTask.taskName})',
      );

      // Use AI service to process completion with verification and taskInsights
      final processedTask = await _aiService.processTaskCompletion(
        task,
        _currentUserId!,
      );

      if (processedTask != null) {
        // Recalculate with latest data
        final evaluatedTask = processedTask.recalculate();

        final bool shouldComplete =
            forceComplete || evaluatedTask.metadata.isComplete;
        final finalTask = shouldComplete
            ? evaluatedTask.copyWith(
                indicators: evaluatedTask.indicators.copyWith(
                  status: 'completed',
                ),
                timeline: evaluatedTask.timeline.copyWith(
                  completionTime:
                      evaluatedTask.timeline.completionTime ?? DateTime.now(),
                  overdue: false,
                ),
                metadata: evaluatedTask.metadata.copyWith(isComplete: true),
                updatedAt: DateTime.now(),
              )
            : evaluatedTask;

        final updated = await _repository.updateTask(finalTask);
        if (updated != null) {
          final idx = _tasks.indexWhere((t) => t.id == task.id);
          if (idx != -1) {
            _tasks[idx] = updated;
            notifyListeners();
          }
          if (shouldComplete) {
            await DayTaskNotificationService().cancelNotificationsForTask(
              task.id,
            );
          }
          if (finalTask.metadata.penalty?.aiPenaltyApplied == true) {
            await DayTaskNotificationService()
                .triggerVerificationFailedNotification(finalTask);
          }
        }
      }
    } catch (e, stack) {
      logE('❌ Error evaluating task', error: e, stackTrace: stack);
    } finally {
      _evaluatingTaskIds.remove(task.id);
    }
  }

  // -------------------------------------------------------------------------
  // AUTO FAIL TASK (No feedback after deadline - runs ONLY ONCE)
  // -------------------------------------------------------------------------

  Future<void> _autoFailTask(DayTaskModel task) async {
    try {
      if (task.metadata.taskInsights != null) return; // Already evaluated

      final now = DateTime.now();
      final status = task.indicators.priority == 'high' ? 'failed' : 'missed';
      final reason =
          'Task $status - no feedback submitted before midnight lock';

      final failureInsights = _aiService.generateFailureInsights(
        task,
        reason: reason,
      );

      final failedTask = task.copyWith(
        indicators: task.indicators.copyWith(status: status),
        metadata: task.metadata.copyWith(
          isComplete: true,
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 100,
          netPoints: -100,
          rating: 0.0,
          taskInsights: failureInsights,
          penalty: PenaltyInfo(penaltyPoints: 100, reason: reason),
        ),
        timeline: task.timeline.copyWith(completionTime: now, overdue: true),
        updatedAt: now,
      );

      final updated = await _repository.updateTask(failedTask);
      if (updated != null) {
        final idx = _tasks.indexWhere((t) => t.id == task.id);
        if (idx != -1) {
          _tasks[idx] = updated;
        }
        await DayTaskNotificationService().cancelNotificationsForTask(task.id);
      }
    } catch (e, stack) {
      logE('❌ Error auto-failing task', error: e, stackTrace: stack);
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE TASK STATUSES
  // -------------------------------------------------------------------------

  Future<void> _updateTaskStatuses() async {
    try {
      _currentUserId ??= Supabase.instance.client.auth.currentUser?.id;
      if (_tasks.isEmpty || _currentUserId == null) return;

      final now = DateTime.now();
      bool hasUpdates = false;
      final List<DayTaskModel> updatedTasks = List.from(_tasks);

      for (var i = 0; i < updatedTasks.length; i++) {
        var task = updatedTasks[i];
        if (task.metadata.isComplete) continue;

        final calculatedStatus = task.calculateStatus(now: now);
        if (task.indicators.status != calculatedStatus) {
          final updatedTask = task.copyWith(
            indicators: task.indicators.copyWith(status: calculatedStatus),
            updatedAt: now,
          );

          updatedTasks[i] = updatedTask;
          await _repository.updateTask(updatedTask);
          hasUpdates = true;
        }
      }

      if (hasUpdates) {
        _tasks = updatedTasks;
        notifyListeners();
      }
    } catch (e, stack) {
      logE('❌ Error updating task statuses', error: e, stackTrace: stack);
    }
  }

  @override
  void dispose() {
    _tasksSubscription?.cancel();
    _evaluationTimer?.cancel();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // LOAD TASKS
  // -------------------------------------------------------------------------

  Future<void> loadTasks({
    DateTime? date,
    DateTime? startDate,
    DateTime? endDate,
    String? status,
  }) async {
    _currentUserId ??= Supabase.instance.client.auth.currentUser?.id;
    if (_currentUserId == null) {
      _error = 'No authenticated user';
      notifyListeners();
      return;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _tasksSubscription?.cancel();

      _tasksSubscription = _repository
          .watchUserTasks(_currentUserId!, status: status, limit: 1000)
          .listen(
            (tasks) {
              _tasks = tasks;
              _isLoading = false;
              logI(
                '📡 DayTaskProvider tasks updated: ${_tasks.length} tasks for $_currentUserId',
              );
              _autoEvaluateCompletedTasks();
              _updateTaskStatuses();
              notifyListeners();
            },
            onError: (e) {
              _error = e.toString();
              _isLoading = false;
              logE('Error watching tasks', error: e);
              notifyListeners();
            },
          );
    } catch (e, stack) {
      _error = e.toString();
      _isLoading = false;
      logE('Error loading tasks', error: e, stackTrace: stack);
      notifyListeners();
    }
  }

  // -------------------------------------------------------------------------
  // CREATE TASK
  // -------------------------------------------------------------------------

  Future<bool> createTask({
    String? taskId,
    required String taskName,
    String? taskDescription,
    String? mediaUrl,
    required DateTime taskDate,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required String priority,
    String difficulty = 'medium',
    String visibility = 'private',
    String? categoryId,
    String? categoryType,
    String? subTypes,
    String? timezone,
    TaskLocationModel? location,
  }) async {
    _currentUserId ??= Supabase.instance.client.auth.currentUser?.id;
    if (_currentUserId == null) {
      _error = 'User not authenticated';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final now = DateTime.now();
      final startDateTime = DateTime(
        taskDate.year,
        taskDate.month,
        taskDate.day,
        startTime.hour,
        startTime.minute,
      );
      final endDateTime = DateTime(
        taskDate.year,
        taskDate.month,
        taskDate.day,
        endTime.hour,
        endTime.minute,
      );

      final initialStatus = _calculateInitialStatus(
        now,
        startDateTime,
        endDateTime,
      );

      final task = DayTaskModel(
        id: taskId ?? const Uuid().v4(),
        userId: _currentUserId!,
        categoryId:
            (categoryId != null &&
                categoryId != 'default' &&
                categoryId.trim().isNotEmpty)
            ? categoryId.trim()
            : '',
        categoryType: categoryType ?? 'General',
        subTypes: subTypes ?? 'Other',
        aboutTask: AboutTask(
          taskName: taskName,
          taskDescription: taskDescription,
          mediaUrl: mediaUrl,
          location: location,
        ),
        indicators: Indicators(
          status: initialStatus,
          priority: priority,
          difficulty: difficulty,
          visibility: visibility,
        ),
        timeline: Timeline(
          taskDate: taskDate.toIso8601String().split('T')[0],
          startingTime: startDateTime,
          endingTime: endDateTime,
          overdue: now.isAfter(endDateTime),
          timezone: timezone,
        ),
        feedback: Feedback(),
        metadata: Metadata(
          progress: 0,
          pointsEarned: 0,
          rating: 0.0,
          taskColor: '#667EEA',
          isComplete: false,
        ),
        socialInfo: DayTaskSocialInfo(isPosted: false, visibility: visibility),
        shareInfo: const DayTaskShareInfo(isShared: false),
        createdAt: now,
        updatedAt: now,
      );

      final initialColor = _colorToHex(task.indicators.priorityColor);
      final taskWithColor = task.copyWith(
        metadata: task.metadata.copyWith(taskColor: initialColor),
      );

      // Optimistic update
      _tasks.insert(0, taskWithColor);
      _tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();

      final created = await _repository.createTask(taskWithColor);
      if (created != null) {
        final idx = _tasks.indexWhere((t) => t.id == taskWithColor.id);
        if (idx != -1) {
          _tasks[idx] = created;
          notifyListeners();
        }
        return true;
      }

      // Rollback
      _tasks.removeWhere((t) => t.id == taskWithColor.id);
      _error = 'Failed to create task';
      return false;
    } catch (e, stack) {
      _error = e.toString();
      logE('❌ Error creating task', error: e, stackTrace: stack);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  String _calculateInitialStatus(DateTime now, DateTime start, DateTime end) {
    final endOfDay = DateTime(end.year, end.month, end.day, 23, 59, 59);
    if (now.isAfter(endOfDay)) return 'missed';

    final minToStart = start.difference(now).inMinutes;
    final minToEnd = end.difference(now).inMinutes;

    if (minToStart <= 0 && minToEnd > 0) return 'inProgress';
    if (minToStart > 0 && minToStart <= 60) return 'upcoming';
    return 'pending';
  }

  // -------------------------------------------------------------------------
  // COMPLETE TASK MANUALLY
  // -------------------------------------------------------------------------

  Future<bool> completeTaskManually(String taskId) async {
    try {
      _currentUserId ??= Supabase.instance.client.auth.currentUser?.id;
      if (_currentUserId == null) return false;

      final task = _tasks.firstWhere((t) => t.id == taskId);

      // Must have feedback to complete
      if (task.feedbackCount == 0) {
        _error = 'Please submit feedback before completing the task';
        notifyListeners();
        return false;
      }

      if (task.metadata.isComplete && task.metadata.taskInsights != null) {
        logI('Task $taskId is already completed and evaluated');
        return true;
      }

      final now = DateTime.now();
      final completedTask = task.copyWith(
        indicators: task.indicators.copyWith(status: 'completed'),
        timeline: task.timeline.copyWith(
          completionTime: task.timeline.completionTime ?? now,
          overdue: false,
        ),
        metadata: task.metadata.copyWith(isComplete: true),
        updatedAt: now,
      );

      final updated = await _repository.updateTask(completedTask);
      if (updated != null) {
        final idx = _tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          _tasks[idx] = updated;
          notifyListeners();
        }
        await DayTaskNotificationService().cancelNotificationsForTask(taskId);
        // Run AI evaluation once
        if (updated.metadata.taskInsights == null) {
          unawaited(_evaluateTask(updated, forceComplete: true));
        }
        return true;
      }
      return false;
    } catch (e, stack) {
      _error = e.toString();
      logE('❌ Error completing task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // SKIP TASK (Neutral - does not affect completion, penalty, or streak calculation)
  // -------------------------------------------------------------------------

  Future<bool> skipTask(String taskId, {String? reason}) async {
    try {
      final task = _tasks.firstWhere((t) => t.id == taskId);
      final now = DateTime.now();

      if (task.metadata.isComplete && task.metadata.taskInsights != null) {
        logI('Task $taskId is already completed/evaluated');
        return false;
      }

      final skippedTask = task.copyWith(
        indicators: task.indicators.copyWith(status: 'skipped'),
        metadata: task.metadata.copyWith(
          isComplete: false,
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 0,
          netPoints: 0,
        ),
        updatedAt: now,
      );

      final updated = await _repository.updateTask(skippedTask);
      if (updated != null) {
        final idx = _tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          _tasks[idx] = updated;
          notifyListeners();
        }
        await DayTaskNotificationService().cancelNotificationsForTask(taskId);
        return true;
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error skipping task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // MARK AS FAILED
  // -------------------------------------------------------------------------

  Future<bool> markTaskAsFailed(String taskId, {String? reason}) async {
    try {
      final task = _tasks.firstWhere((t) => t.id == taskId);
      final now = DateTime.now();

      if (task.metadata.isComplete && task.metadata.taskInsights != null) {
        logI('Task $taskId is already completed/evaluated');
        return false;
      }

      final failureInsights = _aiService.generateFailureInsights(
        task,
        reason: reason ?? 'Task manually marked as failed',
      );

      final failedTask = task.copyWith(
        indicators: task.indicators.copyWith(status: 'failed'),
        metadata: task.metadata.copyWith(
          isComplete: true,
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 100,
          netPoints: -100,
          rating: 0.0,
          taskInsights: failureInsights,
          penalty: PenaltyInfo(
            penaltyPoints: 100,
            reason: reason ?? 'Task manually marked as failed',
          ),
        ),
        timeline: task.timeline.copyWith(
          completionTime: now,
          overdue: now.isAfter(task.timeline.endingTime.toLocal()),
        ),
        updatedAt: now,
      );

      final updated = await _repository.updateTask(failedTask);
      if (updated != null) {
        final idx = _tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          _tasks[idx] = updated;
          notifyListeners();
        }
        await DayTaskNotificationService().cancelNotificationsForTask(taskId);
        return true;
      }
      return false;
    } catch (e, stack) {
      _error = e.toString();
      logE('❌ Error marking task as failed', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // CANCEL TASK
  // -------------------------------------------------------------------------

  Future<bool> cancelTask(String taskId) async {
    try {
      final task = _tasks.firstWhere((t) => t.id == taskId);
      final now = DateTime.now();

      final cancelledTask = task.copyWith(
        indicators: task.indicators.copyWith(status: 'cancelled'),
        metadata: task.metadata.copyWith(
          isComplete: true,
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 0,
          netPoints: 0,
          rating: 0.0,
        ),
        timeline: task.timeline.copyWith(completionTime: now, overdue: false),
        updatedAt: now,
      );

      final updated = await _repository.updateTask(cancelledTask);
      if (updated != null) {
        final idx = _tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          _tasks[idx] = updated;
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (e, stack) {
      _error = e.toString();
      logE('❌ Error cancelling task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE PROGRESS
  // -------------------------------------------------------------------------

  Future<bool> updateProgress(String taskId, int progress) async {
    try {
      final success = await _repository.updateProgress(taskId, progress);
      if (success) {
        final updatedTask = await _repository.getTaskById(taskId);
        if (updatedTask != null) {
          final idx = _tasks.indexWhere((t) => t.id == taskId);
          if (idx != -1) {
            _tasks[idx] = updatedTask;
            notifyListeners();
          }
        }
      }
      return success;
    } catch (e, stack) {
      _error = e.toString();
      logE('❌ Error updating progress', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE TASK
  // -------------------------------------------------------------------------

  Future<bool> updateTask(DayTaskModel task) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final existingTask = await getDayTask(task.id);
      if (existingTask != null) {
        final oldMediaUrl = existingTask.aboutTask.mediaUrl;
        final newMediaUrl = task.aboutTask.mediaUrl;
        if (oldMediaUrl != null && oldMediaUrl != newMediaUrl) {
          try {
            await UniversalMediaService().deleteSingle(
              mediaUrl: oldMediaUrl,
              bucket: MediaBucket.dailyTaskMedia,
            );
            logI(
              '🗑️ Automatically deleted old media for day task: ${task.id}',
            );
          } catch (_) {}
        }
      }

      // Optimistic update
      final index = _tasks.indexWhere((t) => t.id == task.id);
      DayTaskModel? previousTask;
      if (index != -1) {
        previousTask = _tasks[index];
        _tasks[index] = task;
        _tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        notifyListeners();
      }

      final updated = await _repository.updateTask(task);
      if (updated != null) {
        if (index != -1) {
          final newIndex = _tasks.indexWhere((t) => t.id == task.id);
          if (newIndex != -1) {
            _tasks[newIndex] = updated;
            _tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
            notifyListeners();
          }
        }
        return true;
      }

      // Rollback
      if (previousTask != null) {
        final newIndex = _tasks.indexWhere((t) => t.id == task.id);
        if (newIndex != -1) {
          _tasks[newIndex] = previousTask;
          _tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          notifyListeners();
        }
      }
      _error = 'Failed to update task';
      return false;
    } catch (e, stack) {
      _error = e.toString();
      logE('Error updating task', error: e, stackTrace: stack);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // -------------------------------------------------------------------------
  // POST TASK
  // -------------------------------------------------------------------------

  Future<bool> postTask({
    required String taskId,
    String? caption,
    String? visibility,
  }) async {
    try {
      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      if (taskIndex == -1) return false;
      final task = _tasks[taskIndex];

      final finalCaption =
          caption ??
          (_currentUserId != null
              ? await _aiService.generateCaption(task, _currentUserId!)
              : null);

      final postRepo = PostRepository();
      final post = await postRepo.createPostFromSource(
        postType: 'day_task',
        sourceId: taskId,
        caption: finalCaption,
        visibility: visibility ?? 'public',
      );

      if (post != null) {
        final updatedTask = task.copyWith(
          socialInfo: task.socialInfo.copyWith(
            isPosted: true,
            postId: post.id,
            postedAt: DateTime.now(),
            visibility: visibility ?? 'public',
          ),
        );
        return await updateTask(updatedTask);
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error posting task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // REMOVE POST
  // -------------------------------------------------------------------------

  Future<bool> removePost(String taskId) async {
    try {
      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      if (taskIndex == -1) return false;
      final task = _tasks[taskIndex];
      if (!task.socialInfo.isPosted || task.socialInfo.postId == null) {
        return false;
      }

      final success = await PostRepository().deletePost(
        task.socialInfo.postId!,
      );
      if (success) {
        return await updateTask(
          task.copyWith(
            socialInfo: DayTaskSocialInfo(
              isPosted: false,
              visibility: task.socialInfo.visibility,
              postId: null,
              likesCount: 0,
              commentsCount: 0,
              sharesCount: 0,
              postedAt: null,
              postInsights: null,
            ),
          ),
        );
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error removing post', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // SHARE TASK VIA CHAT
  // -------------------------------------------------------------------------

  Future<bool> shareTaskViaChat({
    required String taskId,
    required String chatId,
    required String messageText,
  }) async {
    try {
      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      final task = taskIndex != -1 ? _tasks[taskIndex] : null;

      final chatRepo = ChatRepository();
      await chatRepo.sendSharedContent(
        chatId: chatId,
        contentType: SharedContentType.dayTask,
        contentId: taskId,
        caption: messageText,
        metadata: task?.toShareSnapshot(),
      );

      if (task == null) return true;

      final currentSharedUsers = List<SharedWithUser>.from(
        task.shareInfo.shareAnalytics?.sharedWithUsers ?? [],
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

      final updatedTask = task.copyWith(
        shareInfo: task.shareInfo.copyWith(
          isShared: true,
          shareType: 'private',
          shareCount: task.shareInfo.shareCount + 1,
          lastSharedAt: DateTime.now(),
          shareAnalytics:
              (task.shareInfo.shareAnalytics ?? const ShareAnalytics())
                  .copyWith(sharedWithUsers: currentSharedUsers),
        ),
      );

      final result = await _repository.updateTask(updatedTask);
      if (result != null) {
        _tasks[taskIndex] = result;
        notifyListeners();
      }
      return true;
    } catch (e, stack) {
      logE('❌ Error sharing task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // HELPERS
  // -------------------------------------------------------------------------

  String _colorToHex(Color color) =>
      '#${(color.r * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(color.g * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(color.b * 255).round().toRadixString(16).padLeft(2, '0')}';

  // -------------------------------------------------------------------------
  // FILTERED GETTERS
  // -------------------------------------------------------------------------

  List<DayTaskModel> get pendingTasks =>
      _tasks.where((t) => t.indicators.status == 'pending').toList();
  List<DayTaskModel> get upcomingTasks =>
      _tasks.where((t) => t.indicators.status == 'upcoming').toList();
  List<DayTaskModel> get inProgressTasks =>
      _tasks.where((t) => t.indicators.status == 'inProgress').toList();
  List<DayTaskModel> get missedTasks =>
      _tasks.where((t) => t.indicators.status == 'missed').toList();
  List<DayTaskModel> get failedTasks =>
      _tasks.where((t) => t.indicators.status == 'failed').toList();
  List<DayTaskModel> get cancelledTasks =>
      _tasks.where((t) => t.indicators.status == 'cancelled').toList();
  List<DayTaskModel> get skippedTasks =>
      _tasks.where((t) => t.indicators.status == 'skipped').toList();

  // -------------------------------------------------------------------------
  // REWARD GETTERS
  // -------------------------------------------------------------------------

  List<DayTaskModel> get tasksWithRewards =>
      _tasks.where((t) => t.metadata.hasReward).toList();

  int get bestTierLevelToday {
    final today = DateTime.now().toIso8601String().split('T')[0];
    return _tasks
        .where((t) => t.timeline.taskDate == today && t.metadata.hasReward)
        .fold(
          0,
          (best, t) =>
              t.metadata.tierLevel > best ? t.metadata.tierLevel : best,
        );
  }

  int get totalRewardsEarned => tasksWithRewards.length;

  // -------------------------------------------------------------------------
  // STATISTICS
  // -------------------------------------------------------------------------

  double get averageRating {
    if (_tasks.isEmpty) return 0.0;
    return _tasks.fold(0.0, (sum, t) => sum + t.metadata.rating) /
        _tasks.length;
  }

  int get completionRate {
    if (_tasks.isEmpty) return 0;
    return ((_tasks.where((t) => t.metadata.isComplete).length /
                _tasks.length) *
            100)
        .round();
  }

  Map<String, int> get tasksByStatus => {
    'pending': pendingTasks.length,
    'upcoming': upcomingTasks.length,
    'inProgress': inProgressTasks.length,
    'completed': completedTasks.length,
    'missed': missedTasks.length,
    'failed': failedTasks.length,
    'cancelled': cancelledTasks.length,
    'skipped': skippedTasks.length,
  };

  Map<String, int> get rewardsByTier {
    final map = <String, int>{};
    for (final task in _tasks) {
      if (task.metadata.hasReward) {
        final name = task.rewardTier.name;
        map[name] = (map[name] ?? 0) + 1;
      }
    }
    return map;
  }

  // -------------------------------------------------------------------------
  // DELETE TASK
  // -------------------------------------------------------------------------

  Future<bool> deleteDayTask(String taskId) async {
    try {
      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      final task = taskIndex != -1
          ? _tasks[taskIndex]
          : await _repository.getTaskById(taskId);

      // Delete associated media files if found
      if (task != null) {
        final mediaService = UniversalMediaService();

        // Main goal media
        if (task.aboutTask.mediaUrl != null &&
            task.aboutTask.mediaUrl!.isNotEmpty) {
          await mediaService.deleteSingle(
            mediaUrl: task.aboutTask.mediaUrl!,
            bucket: MediaBucket.dailyTaskMedia,
          );
        }

        // Feedback media
        if (task.feedback.comments.items.isNotEmpty) {
          for (final item in task.feedback.comments.items) {
            for (final media in item.mediaUrls) {
              if (media.isNotEmpty) {
                await mediaService.deleteSingle(
                  mediaUrl: media,
                  bucket: MediaBucket.dailyTaskMedia,
                );
              }
            }
          }
        }
      }

      // Delete from local/remote DB with full cascade
      final success = await _repository.deleteTask(taskId);
      if (success) {
        if (taskIndex != -1) {
          _tasks.removeAt(taskIndex);
        }
        notifyListeners();
        return true;
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error deleting task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // DIFFICULTY / VISIBILITY GETTERS
  // -------------------------------------------------------------------------

  List<DayTaskModel> getTasksByDifficulty(String difficulty) =>
      _tasks.where((t) => t.indicators.difficulty == difficulty).toList();

  List<DayTaskModel> getPublicTasks() =>
      _tasks.where((t) => t.indicators.visibility == 'public').toList();
}
