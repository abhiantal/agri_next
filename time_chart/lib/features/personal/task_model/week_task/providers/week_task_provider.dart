// lib/features/personal/task_model/week_task/providers/week_task_provider.dart
import 'dart:async';
import 'package:flutter/material.dart' hide Feedback;
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/ai_services/features/personal/weekly_task_ai_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import '../models/week_task_model.dart';
import '../repositories/week_task_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class WeekTaskProvider extends ChangeNotifier {
  WeekTaskProvider({
    WeekTaskRepository? repository,
    UniversalMediaService? mediaService,
  }) : _repository = repository ?? WeekTaskRepository(currentUserId: null),
       _mediaService = mediaService,
       _hasCustomRepository = repository != null;

  WeekTaskRepository _repository;
  final UniversalMediaService? _mediaService;
  final bool _hasCustomRepository;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  void _notifySafely() {
    notifyListeners();
  }

  void updateAuth(AuthProvider auth) {
    final isAuthenticated = auth.isAuthenticated;
    String? supabaseUserId;
    try {
      supabaseUserId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      supabaseUserId = null;
    }
    final newUserId = auth.currentUser?.id ?? supabaseUserId;
    if (!_hasCustomRepository) {
      _repository = WeekTaskRepository(currentUserId: newUserId);
    }

    if (!isAuthenticated || newUserId == null) {
      if (_currentUserId != null) {
        clear();
      }
      return;
    }

    if (_currentUserId != null && _currentUserId != newUserId) {
      clear();
      setUserId(newUserId);
    } else if (_currentUserId == null || _tasksSubscription == null) {
      setUserId(newUserId);
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // STATE MANAGEMENT
  // ─────────────────────────────────────────────────────────────────────

  List<WeekTaskModel> _tasks = [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  bool _isAiGenerating = false;
  String? _error;
  String? _currentUserId;
  StreamSubscription<List<WeekTaskModel>>? _tasksSubscription;
  Timer? _cooldownTimer;

  // GETTERS
  List<WeekTaskModel> get tasks => _tasks;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  bool get isAiGenerating => _isAiGenerating;
  String? get error => _error;
  String? get userId => _currentUserId;

  // FILTERED GETTERS
  List<WeekTaskModel> get todayTasks => _tasks
      .where((t) => t.isDateScheduled(DateTime.now()) && t.isActive)
      .toList();

  List<WeekTaskModel> get activeTasks => _tasks
      .where(
        (t) =>
            t.indicators?.status != 'completed' &&
            t.indicators?.status != 'cancelled' &&
            !t.isTaskLocked(),
      )
      .toList();

  List<WeekTaskModel> get completedTasks =>
      _tasks.where((t) => t.indicators?.status == 'completed').toList();

  List<WeekTaskModel> get inProgressTasks => _tasks
      .where(
        (t) =>
            t.indicators?.status == 'inProgress' ||
            t.indicators?.status == 'active',
      )
      .toList();

  List<WeekTaskModel> get pendingTasks =>
      _tasks.where((t) => t.indicators?.status == 'pending').toList();

  List<WeekTaskModel> get tasksNeedingAttention =>
      _tasks.where((t) => t.indicators?.status == 'missed').toList();

  int get totalPoints =>
      _tasks.fold(0, (sum, t) => sum + (t.metadata?.netTotalPoints ?? 0));

  // ─────────────────────────────────────────────────────────────────────
  // INITIALIZATION & LIFECYCLE
  // ─────────────────────────────────────────────────────────────────────

  void setUserId(String userId) {
    if (_currentUserId == userId && _tasksSubscription != null) return;
    _currentUserId = userId;
    _initStream();
    refresh();
  }

  void _initStream() {
    _tasksSubscription?.cancel();
    if (_currentUserId != null) {
      _tasksSubscription = _repository
          .watchUserTasks(_currentUserId!, limit: 200)
          .listen(
            (tasks) {
              _tasks = tasks;
              _isLoading = false;
              _hasLoadedOnce = true;
              _notifySafely();
            },
            onError: (e) {
              logE('❌ Stream error in WeekTaskProvider', error: e);
            },
          );
    }
  }

  Future<void> refresh() async {
    if (_currentUserId != null && !_disposed) {
      // Load tasks immediately
      await loadTasks();

      final uid = _currentUserId;
      if (uid == null || _disposed) return;

      // Process missed days in background
      _repository
          .autoMarkMissedDays(uid)
          .then((_) {
            if (!_disposed && _currentUserId == uid) {
              loadTasks();
            }
          })
          .catchError((e) {
            logE('Error in autoMarkMissedDays: $e');
          });
    }
  }

  void clear() {
    _tasksSubscription?.cancel();
    _tasksSubscription = null;
    _tasks = [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _isAiGenerating = false;
    _error = null;
    _currentUserId = null;
    _cooldownTimer?.cancel();

    _notifySafely();
  }

  void markLoading() {
    _isLoading = true;
    _notifySafely();
  }

  @override
  void dispose() {
    _disposed = true;
    _tasksSubscription?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────
  // LOAD & CRUD OPERATIONS
  // ─────────────────────────────────────────────────────────────────────

  Future<WeekTaskModel?> getWeekTask(String taskId) async {
    try {
      return _tasks.firstWhere((t) => t.id == taskId);
    } catch (_) {
      final task = await _repository.getTaskById(taskId);
      if (task != null && !_disposed) {
        final newList = List<WeekTaskModel>.from(_tasks);
        final index = newList.indexWhere((t) => t.id == task.id);
        if (index != -1) {
          newList[index] = task;
        } else {
          newList.add(task);
        }
        _tasks = newList;
        _notifySafely();
      }
      return task;
    }
  }

  Future<void> loadTasks({String? status}) async {
    if (_currentUserId == null) {
      _hasLoadedOnce = true;
      _notifySafely();
      return;
    }

    _isLoading = true;
    _error = null;
    _notifySafely();

    try {
      _tasks = await _repository.getUserTasks(_currentUserId!);
      logI('✅ Loaded ${_tasks.length} tasks');
    } catch (e) {
      _error = e.toString();
      logE('❌ Error loading tasks', error: e);
    } finally {
      _isLoading = false;
      _hasLoadedOnce = true;
      _notifySafely();
    }
  }

  Future<bool> createTask(WeekTaskModel task) async {
    _isLoading = true;
    _error = null;
    _notifySafely();

    try {
      // Optimistic update
      _tasks = List.from(_tasks)..add(task);
      _notifySafely();

      final created = await _repository.createTask(task);
      if (created != null) {
        final idx = _tasks.indexWhere((t) => t.id == task.id);
        if (idx != -1) {
          final newList = List<WeekTaskModel>.from(_tasks);
          newList[idx] = created;
          _tasks = newList;
        }
        return true;
      }
      // Rollback on failure
      final newList = List<WeekTaskModel>.from(_tasks);
      newList.removeWhere((t) => t.id == task.id);
      _tasks = newList;
      return false;
    } catch (e) {
      _error = e.toString();
      final newList = List<WeekTaskModel>.from(_tasks);
      newList.removeWhere((t) => t.id == task.id);
      _tasks = newList;
      return false;
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  Future<void> updateTaskMediaUrl({
    required String taskId,
    required String mediaUrl,
  }) async {
    try {
      final existingTask = getTaskById(taskId);
      if (existingTask != null) {
        final updatedTask = existingTask.copyWith(
          aboutTask: existingTask.aboutTask?.copyWith(mediaUrl: mediaUrl),
        );
        final success = await _repository.updateTask(updatedTask);
        if (success) {
          final index = _tasks.indexWhere((t) => t.id == taskId);
          if (index != -1) {
            _tasks[index] = updatedTask;
            notifyListeners();
          }
        }
      }
    } catch (e) {
      logE('❌ Silent media URL update failed', error: e);
    }
  }

  Future<bool> updateTask(
    WeekTaskModel task, {
    bool triggerAiInsights = false,
  }) async {
    WeekTaskModel? previousTask;
    try {
      // Instant optimistic update (0ms UI reaction)
      final index = _tasks.indexWhere((t) => t.id == task.id);
      if (index != -1) {
        previousTask = _tasks[index];
        final newList = List<WeekTaskModel>.from(_tasks);
        newList[index] = task;
        _tasks = newList;
        _notifySafely();
      }

      final success = await _repository.updateTask(task);

      if (!success) {
        // Roll back only on failure
        if (previousTask != null) {
          final newIndex = _tasks.indexWhere((t) => t.id == task.id);
          if (newIndex != -1) {
            final newList = List<WeekTaskModel>.from(_tasks);
            newList[newIndex] = previousTask;
            _tasks = newList;
            _notifySafely();
          }
        }
        return false;
      }

      // Garbage-collect replaced media only after persistence succeeds
      final oldMediaUrl = previousTask?.aboutTask?.mediaUrl;
      final newMediaUrl = task.aboutTask?.mediaUrl;
      if (oldMediaUrl != null &&
          oldMediaUrl != newMediaUrl &&
          oldMediaUrl.isNotEmpty) {
        unawaited(
          (_mediaService ?? UniversalMediaService())
              .deleteSingle(
                mediaUrl: oldMediaUrl,
                bucket: MediaBucket.weeklyTaskMedia,
              )
              .catchError((_) => false),
        );
      }

      if (triggerAiInsights) {
        // Background AI trigger for completed weeks only when explicitly requested
        Future.microtask(() async {
          if (_disposed || _currentUserId == null) return;

          final now = DateTime.now();
          final weeks = task.weeklyInfo?.weeks ?? [];
          final newlyCompletedWeeks = weeks.where((w) {
            if (w.weeklyInsights != null) return false;
            final wEnd = w.endDate != null
                ? DateTime.tryParse(w.endDate!)
                : null;
            final isWeekEnded =
                wEnd != null &&
                now.isAfter(
                  DateTime(wEnd.year, wEnd.month, wEnd.day, 23, 59, 59),
                );
            return isWeekEnded ||
                (w.isCompleted == true && task.isEndDatePassed());
          }).toList();

          if (newlyCompletedWeeks.isNotEmpty) {
            _isAiGenerating = true;
            _notifySafely();

            try {
              final aiService = WeeklyTaskAIService();
              WeekTaskModel updatedTask = task;

              for (final week in newlyCompletedWeeks) {
                final weekInsights = await aiService.generateWeeklyInsights(
                  userId: _currentUserId!,
                  task: updatedTask,
                  week: week,
                );

                final newWeek = week.copyWith(
                  weeklyInsights: WeeklyInsights.fromJson(weekInsights),
                );
                final currentWeeks = updatedTask.weeklyInfo?.weeks ?? [];
                final updatedWeeks = currentWeeks
                    .map((w) => w.weekId == week.weekId ? newWeek : w)
                    .toList();

                updatedTask = updatedTask.copyWith(
                  weeklyInfo: (updatedTask.weeklyInfo ?? const WeeklyInfo())
                      .copyWith(weeks: updatedWeeks),
                );
              }

              // Refresh task insights
              final taskInsights = await aiService.generateTaskInsights(
                userId: _currentUserId!,
                task: updatedTask,
              );

              updatedTask = updatedTask.copyWith(
                metadata: (updatedTask.metadata ?? const Metadata()).copyWith(
                  taskInsights: TaskInsights.fromJson(taskInsights),
                ),
              );

              if (updatedTask != task && !_disposed) {
                await _repository.updateTask(updatedTask);
                final idx = _tasks.indexWhere((t) => t.id == updatedTask.id);
                if (idx != -1) {
                  _tasks[idx] = updatedTask;
                  _notifySafely();
                }
              }
            } catch (e) {
              logE('Error generating weekly insights: $e');
            } finally {
              _isAiGenerating = false;
              _notifySafely();
            }
          }
        });
      }

      return true;
    } catch (e) {
      _error = e.toString();
      if (previousTask != null) {
        final newIndex = _tasks.indexWhere((t) => t.id == task.id);
        if (newIndex != -1) {
          final newList = List<WeekTaskModel>.from(_tasks);
          newList[newIndex] = previousTask;
          _tasks = newList;
          _notifySafely();
        }
      }
      return false;
    }
  }

  WeekTaskModel? getTaskById(String taskId) {
    try {
      return _tasks.firstWhere((t) => t.id == taskId);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // DAILY FEEDBACK OPERATIONS
  // ─────────────────────────────────────────────────────────────────────

  Future<void> updateDailyFeedbackMediaUrl({
    required String taskId,
    required DateTime date,
    required String mediaUrl,
  }) async {
    try {
      final updated = await _repository.updateDailyFeedbackMediaUrl(
        taskId: taskId,
        date: date,
        mediaUrl: mediaUrl,
      );
      if (updated != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = updated;
          notifyListeners();
        }
      }
    } catch (e) {
      logE('❌ Silent feedback media update failed', error: e);
    }
  }

  Future<bool> addMediaFeedback({
    required String taskId,
    required String filePath,
    required String text,
    DateTime? date,
    bool markDayCompleted = false,
  }) async {
    final target = date ?? DateTime.now();
    final task = getTaskById(taskId);
    if (task == null) return false;

    if (!(await _repository.canAddFeedback(taskId, date: target))) {
      _error = 'Cannot add feedback at this time.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final updated = await _repository.addMediaFeedback(
        taskId: taskId,
        date: target,
        filePath: filePath,
        text: text,
        markDayCompleted: markDayCompleted,
      );

      if (updated != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = updated;
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addFinalText({
    required String taskId,
    required String text,
    DateTime? date,
    bool markDayCompleted = false,
  }) async {
    final target = date ?? DateTime.now();

    if (!(await _repository.canAddFeedback(taskId, date: target))) {
      _error = 'Cannot add feedback at this time.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final updated = await _repository.addFinalText(
        taskId: taskId,
        date: target,
        text: text,
        markDayCompleted: markDayCompleted,
      );

      if (updated != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = updated;
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Explicitly completes today's scheduled session early or on time,
  /// marking the day complete and triggering single-run AI evaluation & day insights.
  Future<bool> completeDaySession({
    required String taskId,
    required DateTime date,
    String? text,
    List<String>? mediaPaths,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final updated = await _repository.completeDaySession(
        taskId: taskId,
        date: date,
        feedbackText: text,
        mediaPaths: mediaPaths,
      );

      if (updated != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = updated;
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> canAddFeedback(String taskId, {DateTime? date}) async {
    return _repository.canAddFeedback(taskId, date: date);
  }

  Future<Duration> getTimeUntilNextFeedback(
    String taskId, {
    DateTime? date,
  }) async {
    return _repository.getTimeUntilNextFeedback(taskId, date: date);
  }

  void startCooldownTimer({
    required String taskId,
    required VoidCallback onTick,
    required VoidCallback onComplete,
  }) {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final remaining = await getTimeUntilNextFeedback(taskId);
      if (remaining <= Duration.zero) {
        timer.cancel();
        onComplete();
      } else {
        onTick();
      }
    });
  }

  Future<bool> skipDay(
    String taskId,
    DateTime date, {
    String reason = 'Holiday / Skip',
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final updated = await _repository.skipDay(
        taskId: taskId,
        date: date,
        reason: reason,
      );

      if (updated != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = updated;
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // RECALCULATION & STATISTICS
  // ─────────────────────────────────────────────────────────────────────

  Future<WeekTaskModel?> recalculateTask(String taskId) async {
    final updated = await _repository.recalculateTask(taskId);
    if (updated != null) {
      final index = _tasks.indexWhere((t) => t.id == taskId);
      if (index != -1) {
        _tasks[index] = updated;
        notifyListeners();
      }
    }
    return updated;
  }

  Future<Map<String, dynamic>> getTaskStats() async {
    if (_currentUserId == null) return {};
    return _repository.getTaskStats(_currentUserId!);
  }

  Future<Map<String, dynamic>> getStreakStats() async {
    if (_currentUserId == null) return {};
    return _repository.getStreakStats(_currentUserId!);
  }

  // ─────────────────────────────────────────────────────────────────────
  // POST & SHARE OPERATIONS
  // ─────────────────────────────────────────────────────────────────────

  Future<String?> postTask({
    required String taskId,
    String? caption,
    String visibility = 'public',
  }) async {
    final task = getTaskById(taskId);
    if (task == null) return null;

    _isLoading = true;
    notifyListeners();

    try {
      final postId = await _repository.createPostFromTask(
        task,
        caption: caption,
        visibility: visibility,
      );

      if (postId != null) {
        final updated = task.copyWith(
          socialInfo: (task.socialInfo ?? const WeeklyTaskSocialInfo())
              .copyWith(
                isPosted: true,
                postId: postId,
                postedAt: DateTime.now().toIso8601String(),
              ),
        );
        await _repository.updateTask(updated);
        await refresh();
      }
      return postId;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> deletePost(String postId, String taskId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final success = await _repository.deletePost(postId, _currentUserId!);
      if (success) {
        final task = getTaskById(taskId);
        if (task != null) {
          final prev = task.socialInfo;
          final updated = task.copyWith(
            socialInfo: WeeklyTaskSocialInfo(
              isPosted: false,
              postId: null,
              visibility: prev?.visibility,
              visibilitySettings: prev?.visibilitySettings,
            ),
          );
          await _repository.updateTask(updated);
          await refresh();
        }
      }
      return success;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> shareTaskViaChat({
    required String taskId,
    required String chatId,
  }) async {
    final task = getTaskById(taskId);
    if (task == null) return false;

    try {
      final chatRepo = ChatRepository();
      final result = await chatRepo.sendSharedContent(
        chatId: chatId,
        contentType: SharedContentType.weeklyTask,
        contentId: taskId,
        caption: 'Weekly Task: ${task.aboutTask?.taskName}',
        metadata: task.toShareSnapshot(),
      );

      if (!result.success) return false;

      // Update shared list
      final currentSharedUsers = List<SharedWithUser>.from(
        task.shareInfo?.shareAnalytics?.sharedWithUsers ?? [],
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

      final updated = task.copyWith(
        shareInfo: WeeklyTaskShareInfo(
          isShared: true,
          shareLink: task.shareInfo?.shareLink,
          shareType: 'chat',
          shareCount: (task.shareInfo?.shareCount ?? 0) + 1,
          shareAnalytics:
              (task.shareInfo?.shareAnalytics ?? const ShareAnalytics())
                  .copyWith(sharedWithUsers: currentSharedUsers),
        ),
      );

      await _repository.updateTask(updated);
      await refresh();
      return true;
    } catch (e) {
      logE('Error sharing task via chat', error: e);
      return false;
    }
  }

  Future<bool> unshareTaskFromChat({required String taskId}) async {
    final task = getTaskById(taskId);
    if (task == null) return false;

    final updated = task.copyWith(
      shareInfo: const WeeklyTaskShareInfo(isShared: false, shareCount: 0),
    );

    await _repository.updateTask(updated);
    await refresh();
    return true;
  }

  Future<bool> deleteWeekTask(String taskId) async {
    WeekTaskModel? removedTask;
    int taskIndex = -1;
    try {
      taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      final task = taskIndex != -1
          ? _tasks[taskIndex]
          : await _repository.getTaskById(taskId);

      // Instant optimistic UI removal (0ms latency)
      if (taskIndex != -1) {
        removedTask = _tasks[taskIndex];
        final newList = List<WeekTaskModel>.from(_tasks)..removeAt(taskIndex);
        _tasks = newList;
        _notifySafely();
      }

      // Delete from local/remote DB with full cascade FIRST
      final success = await _repository.deleteTask(taskId);
      if (success) {
        // Non-blocking background media garbage collection only after DB delete succeeds
        if (task != null) {
          unawaited(
            Future(() async {
              final mediaService = _mediaService ?? UniversalMediaService();

              if (task.aboutTask?.mediaUrl != null &&
                  task.aboutTask!.mediaUrl!.isNotEmpty) {
                await mediaService
                    .deleteSingle(
                      mediaUrl: task.aboutTask!.mediaUrl!,
                      bucket: MediaBucket.weeklyTaskMedia,
                    )
                    .catchError((_) => false);
              }

              if (task.feedback?.dailyProgressList?.dailyFeedbacks != null) {
                for (final daily
                    in task.feedback!.dailyProgressList!.dailyFeedbacks!) {
                  if (daily.content?.mediaUrls != null) {
                    for (final media in daily.content!.mediaUrls!) {
                      if (media.url != null && media.url!.isNotEmpty) {
                        await mediaService
                            .deleteSingle(
                              mediaUrl: media.url!,
                              bucket: MediaBucket.weeklyTaskMedia,
                            )
                            .catchError((_) => false);
                      }
                    }
                  }
                }
              }
            }),
          );
        }
        return true;
      }

      // Rollback on genuine DB error
      if (removedTask != null && !_disposed) {
        final newList = List<WeekTaskModel>.from(_tasks)
          ..insert(taskIndex.clamp(0, _tasks.length), removedTask);
        _tasks = newList;
        _notifySafely();
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error deleting task', error: e, stackTrace: stack);
      if (removedTask != null && !_disposed) {
        final newList = List<WeekTaskModel>.from(_tasks)
          ..insert(taskIndex.clamp(0, _tasks.length), removedTask);
        _tasks = newList;
        _notifySafely();
      }
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // UTILITY METHODS
  // ─────────────────────────────────────────────────────────────────────

  /// Get all tasks for a specific date
  Future<List<WeekTaskModel>> getTasksForDate(DateTime date) async {
    if (_currentUserId == null) return [];
    return _repository.getTasksForDate(_currentUserId!, date);
  }

  /// Get task by ID (async version with fallback)
  Future<WeekTaskModel?> getTaskByIdAsync(String taskId) async {
    // Try local cache first
    try {
      return _tasks.firstWhere((t) => t.id == taskId);
    } catch (_) {
      // Fetch from repository
      return _repository.getTaskById(taskId);
    }
  }

  /// Get all tasks with a specific status
  List<WeekTaskModel> getTasksByStatus(String status) {
    return _tasks.where((t) => t.indicators?.status == status).toList();
  }

  /// Get tasks by category
  List<WeekTaskModel> getTasksByCategory(String categoryId) {
    return _tasks.where((t) => t.categoryId == categoryId).toList();
  }

  /// Get high-priority tasks
  List<WeekTaskModel> getHighPriorityTasks() {
    return _tasks
        .where(
          (t) =>
              t.indicators?.priority == 'high' ||
              t.indicators?.priority == 'High',
        )
        .toList();
  }

  /// Search tasks by name
  List<WeekTaskModel> searchTasks(String query) {
    final lowerQuery = query.toLowerCase();
    return _tasks
        .where(
          (t) =>
              (t.aboutTask?.taskName ?? '').toLowerCase().contains(
                lowerQuery,
              ) ||
              (t.aboutTask?.taskDescription ?? '').toLowerCase().contains(
                lowerQuery,
              ),
        )
        .toList();
  }

  /// Get tasks due soon (within next 3 days)
  List<WeekTaskModel> getTasksDueSoon() {
    final now = DateTime.now();
    final threeDaysFromNow = now.add(const Duration(days: 3));

    return _tasks.where((t) {
      final endStr = t.timeline?.endDate;
      if (endStr == null) return false;

      final end = DateTime.tryParse(endStr);
      if (end == null) return false;

      return end.isAfter(now) && end.isBefore(threeDaysFromNow);
    }).toList();
  }

  /// Get task progress summary
  Map<String, int> getProgressSummary() {
    return {
      'total': _tasks.length,
      'completed': completedTasks.length,
      'active': inProgressTasks.length,
      'pending': pendingTasks.length,
      'needsAttention': tasksNeedingAttention.length,
    };
  }

  /// Calculate total points for a date range
  int getTotalPointsInRange(DateTime start, DateTime end) {
    int total = 0;
    for (final task in _tasks) {
      final dailies = task.feedback?.dailyProgressList?.dailyFeedbacks ?? [];
      for (final day in dailies) {
        final dayDate = DateTime.tryParse(day.scheduledDate ?? '');
        if (dayDate != null &&
            dayDate.isAfter(start) &&
            dayDate.isBefore(end)) {
          total += day.metrics?.netPoints ?? 0;
        }
      }
    }
    return total;
  }

  /// Get completion rate across all tasks
  double getOverallCompletionRate() {
    if (_tasks.isEmpty) return 0.0;

    int totalScheduled = 0;
    int totalCompleted = 0;

    for (final task in _tasks) {
      totalScheduled += task.metadata?.totalScheduledDays ?? 0;
      totalCompleted += task.metadata?.completedDays ?? 0;
    }

    if (totalScheduled == 0) return 0.0;
    return (totalCompleted / totalScheduled) * 100;
  }

  /// Get average consistency across all tasks
  double getAverageConsistency() {
    if (_tasks.isEmpty) return 0.0;

    double totalConsistency = 0.0;
    for (final task in _tasks) {
      totalConsistency += task.metadata?.consistencyScore ?? 0.0;
    }

    return totalConsistency / _tasks.length;
  }

  /// Get best performing task
  WeekTaskModel? getBestPerformingTask() {
    if (_tasks.isEmpty) return null;

    WeekTaskModel best = _tasks.first;
    for (final task in _tasks) {
      if ((task.metadata?.progress ?? 0) > (best.metadata?.progress ?? 0)) {
        best = task;
      }
    }

    return best;
  }

  /// Export task data (for analytics/backup)
  Map<String, dynamic> exportTaskData(String taskId) {
    final task = getTaskById(taskId);
    if (task == null) return {};

    return {
      'id': task.id,
      'name': task.aboutTask?.taskName,
      'description': task.aboutTask?.taskDescription,
      'status': task.indicators?.status,
      'priority': task.indicators?.priority,
      'progress': task.metadata?.progress,
      'rating': task.metadata?.rating,
      'consistency': task.metadata?.consistencyScore,
      'completedDays': task.metadata?.completedDays,
      'missedDays': task.metadata?.missedDays,
      'startDate': task.timeline?.startDate,
      'endDate': task.timeline?.endDate,
      'createdAt': task.createdAt,
      'updatedAt': task.updatedAt,
    };
  }

  /// Delete task (delegates to full cascade delete in repository)
  Future<bool> deleteTask(String taskId) {
    return deleteWeekTask(taskId);
  }
}
