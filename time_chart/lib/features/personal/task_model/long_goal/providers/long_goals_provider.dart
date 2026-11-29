// FILE: lib/features/personal/task_model/long_goal/providers/long_goals_provider.dart
// v3.0 – FULLY ALIGNED WITH BUSINESS RULES R1-R11
//
// CHANGELOG from v2.0:
// - R1: All write operations now enforce end-date lock (throws exception after end_date)
// - R3: Fixed insight storage (no longer wraps single objects in arrays)
// - R5: Added manual reconcileMissedDays() call capability
// - R10: Removed duplicate AI generation triggers (insights now generated once)
// - Better error propagation for locked goals

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/long_goal_model.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../repositories/long_goals_repository.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';

/// Provider for managing Long Goals state.
/// Handles loading, creating, updating, deleting, posting to feed, and sharing via chat.
class LongGoalsProvider extends ChangeNotifier {
  final LongGoalsRepository _repository;
  final ChatRepository? _chatRepository;
  final UniversalMediaService? _mediaService;
  final SupabaseClient? _supabaseClient;
  bool _isDisposed = false;

  LongGoalsProvider({
    LongGoalsRepository? repository,
    ChatRepository? chatRepository,
    UniversalMediaService? mediaService,
    SupabaseClient? supabaseClient,
  }) : _repository = repository ?? LongGoalsRepository(),
       _chatRepository = chatRepository,
       _mediaService = mediaService,
       _supabaseClient = supabaseClient;

  ChatRepository get _chats => _chatRepository ?? ChatRepository();
  UniversalMediaService get _media => _mediaService ?? UniversalMediaService();

  SupabaseClient? _trySupabase() {
    if (_supabaseClient != null) return _supabaseClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  // ──────────────────────────────────────────────────────────────────────────
  // State
  // ──────────────────────────────────────────────────────────────────────────

  bool _isLoading = false;
  String? _error;
  String? _userId;
  List<LongGoalModel> _goals = [];
  LongGoalModel? _currentGoal;
  StreamSubscription<List<LongGoalModel>>? _goalsSubscription;

  // ──────────────────────────────────────────────────────────────────────────
  // Public Getters
  // ──────────────────────────────────────────────────────────────────────────

  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get userId => _userId;
  List<LongGoalModel> get goals => _goals;
  LongGoalModel? get currentGoal => _currentGoal;

  List<LongGoalModel> get activeGoals =>
      _goals.where((g) => g.isActive).toList();
  List<LongGoalModel> get completedGoals =>
      _goals.where((g) => g.isCompleted).toList();
  List<LongGoalModel> get onHoldGoals =>
      _goals.where((g) => g.isOnHold).toList();
  List<LongGoalModel> get pendingGoals =>
      _goals.where((g) => g.isPending).toList();

  int get totalGoalsCount => _goals.length;
  int get activeGoalsCount => activeGoals.length;
  int get completedGoalsCount => completedGoals.length;

  double get overallProgress {
    if (_goals.isEmpty) return 0.0;
    final total = _goals.fold<double>(0.0, (sum, g) => sum + g.overallProgress);
    return total / _goals.length;
  }

  double get overallRating {
    if (_goals.isEmpty) return 0.0;
    final total = _goals.fold<double>(0.0, (sum, g) => sum + g.overallRating);
    return total / _goals.length;
  }

  int get totalPointsEarned {
    return _goals.fold<int>(0, (sum, g) => sum + g.totalPointsEarned);
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Initialization & Loading
  // ──────────────────────────────────────────────────────────────────────────

  void clear() {
    _goalsSubscription?.cancel();
    _goalsSubscription = null;
    _goals = [];
    _userId = null;
    _currentGoal = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  void updateAuth(AuthProvider auth) {
    final isAuthenticated = auth.isAuthenticated;
    final newUserId =
        auth.currentUser?.id ?? _trySupabase()?.auth.currentUser?.id;

    if (!isAuthenticated || newUserId == null || newUserId.trim().isEmpty) {
      if (_userId != null) {
        clear();
      }
      return;
    }

    if (_userId != null && _userId != newUserId) {
      clear();
      initialize(newUserId);
    } else if (_userId == null || _goalsSubscription == null) {
      initialize(newUserId);
    }
  }

  Future<void> initialize(String userId, {bool forceRefresh = false}) async {
    final normalized = userId.trim();
    if (normalized.isEmpty) return;
    if (!forceRefresh &&
        _userId == normalized &&
        _goalsSubscription != null &&
        _error == null) {
      return;
    }
    _userId = normalized;
    await _subscribeToGoals();
  }

  Future<void> _subscribeToGoals() async {
    if (_userId == null) return;
    await _goalsSubscription?.cancel();
    _setLoading(true);
    _clearError();
    _goalsSubscription = _repository
        .watchUserGoals(userId: _userId!)
        .listen(
          (goals) {
            if (_isDisposed) return;
            _goals = List<LongGoalModel>.from(goals);
            logI('📡 Goals stream updated: ${goals.length} goals');
            _setLoading(false);
            notifyListeners();
          },
          onError: (e, stack) {
            if (_isDisposed) return;
            ErrorHandler.handleError(e, stack, 'Goals stream error');
            _setError('Failed to load goals');
            _setLoading(false);
            notifyListeners();
          },
        );
  }

  /// Legacy one-shot fetch — used for pagination or forced refresh.
  Future<void> loadUserGoals() async {
    if (_userId == null) return;
    try {
      _setLoading(true);
      _clearError();
      _goals = List<LongGoalModel>.from(
        await _repository.getUserGoals(userId: _userId!),
      );
      logI('✅ Loaded ${_goals.length} goals');
      notifyListeners();
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error loading goals');
      _setError('Failed to load goals');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> refresh() async => loadUserGoals();

  // ──────────────────────────────────────────────────────────────────────────
  // Single Goal Fetch
  // ──────────────────────────────────────────────────────────────────────────

  Future<LongGoalModel?> getLongGoal(String goalId) async {
    for (final g in _goals) {
      if (g.id == goalId) return g;
    }
    try {
      final goal = await _repository.getGoalById(id: goalId);
      if (goal != null) {
        final index = _goals.indexWhere((g) => g.id == goal.id);
        if (index != -1) {
          _goals[index] = goal;
        } else {
          _goals.add(goal);
        }
        notifyListeners();
      }
      return goal;
    } catch (e) {
      logE('Error fetching long goal by ID', error: e);
      return null;
    }
  }

  void setCurrentGoal(LongGoalModel? goal) {
    _currentGoal = goal;
    notifyListeners();
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Create Goal
  // ──────────────────────────────────────────────────────────────────────────

  Future<LongGoalModel?> createGoal({
    String? goalId,
    String? mediaUrl,
    TaskLocationModel? location,
    required String title,
    required String need,
    required String motivation,
    required String outcome,
    required DateTime startDate,
    required DateTime endDate,
    required List<String> workingDays,
    required int hoursPerDay,
    String? dailyStartTime,
    String? dailyEndTime,
    String? categoryId,
    String? categoryType,
    String? subTypes,
    String priority = 'normal',
    String? timezone,
    List<Weeks>? weeks,
  }) async {
    if (_userId == null) {
      logE('❌ ERROR: userId is null! Provider not initialized.');
      return null;
    }
    try {
      _setLoading(true);
      _clearError();

      final newGoalId = goalId ?? const Uuid().v4();
      final description = Description(
        need: need,
        motivation: motivation,
        outcome: outcome,
        mediaUrl: mediaUrl,
        location: location,
      );
      final timeline = Timeline(
        startDate: startDate.toIso8601String(),
        endDate: endDate.toIso8601String(),
        workingDays: workingDays,
        hoursPerDay: hoursPerDay,
        dailyTimeSlot: DailyTimeSlot(
          startTime: dailyStartTime,
          endTime: dailyEndTime,
        ),
        totalWeeks: _calculateTotalWeeks(startDate, endDate),
        totalDays: endDate.difference(startDate).inDays,
        timezone: timezone,
      );
      final indicators = Indicators(status: 'pending', priority: priority);
      final weeklyInfo = WeeklyInfo(
        currentWeek: weeks?.isNotEmpty == true ? weeks!.first.weekId : null,
        totalWeeks: weeks?.length,
        weeks: weeks,
      );

      final newGoal = LongGoalModel(
        id: newGoalId,
        userId: _userId!,
        title: title,
        categoryId: categoryId,
        categoryType: categoryType,
        subTypes: subTypes,
        description: description,
        timeline: timeline,
        indicators: indicators,
        weeklyInfo: weeklyInfo,
        metadata: const Metadata(),
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      // Optimistic update
      _goals.add(newGoal);
      _currentGoal = newGoal;
      notifyListeners();

      // R10: Initial insights are generated inside repository.createGoal()
      final created = await _repository.createGoal(
        userId: _userId!,
        goal: newGoal,
      );

      if (created != null) {
        final idx = _goals.indexWhere((g) => g.id == newGoalId);
        if (idx != -1) _goals[idx] = created;
        if (_currentGoal?.id == created.id) _currentGoal = created;
        notifyListeners();
      } else {
        // Rollback
        _goals.removeWhere((g) => g.id == newGoalId);
        if (_currentGoal?.id == newGoalId) _currentGoal = null;
        _setError(_repository.lastErrorMessage ?? 'Failed to create goal');
      }
      return created;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error creating goal');
      _setError('Failed to create goal');
      return null;
    } finally {
      _setLoading(false);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Update Goal
  // ──────────────────────────────────────────────────────────────────────────

  Future<LongGoalModel?> updateGoalDetails({
    required String goalId,
    String? title,
    Description? description,
    Timeline? timeline,
    Indicators? indicators,
    WeeklyInfo? weeklyInfo,
    Metadata? metadata,
    Feedback? feedback,
    LongGoalSocialInfo? socialInfo,
    LongGoalShareInfo? shareInfo,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final existing = getGoalById(goalId);
      if (existing == null) {
        _setError('Goal not found');
        return null;
      }

      final updatedGoal = existing.copyWith(
        title: title,
        description: description,
        timeline: timeline,
        indicators: indicators,
        weeklyInfo: weeklyInfo,
        metadata: metadata,
        feedback: feedback,
        socialInfo: socialInfo,
        shareInfo: shareInfo,
        updatedAt: DateTime.now().toIso8601String(),
      );

      // Check write lock only if timeline is not explicitly updated and goal has ended
      final isStillActive = timeline != null
          ? updatedGoal.isWithinActivePeriod
          : existing.isWithinActivePeriod;
      if (!isStillActive) {
        _setError('Goal period has ended. Updates not allowed.');
        throw Exception('Goal period has ended. No further updates allowed.');
      }

      // Optimistic update
      final previousGoal = existing;
      _updateGoalInLists(updatedGoal);
      notifyListeners();

      final saved = await _repository.updateGoal(goal: updatedGoal);
      if (saved != null) {
        // Only remove old media after the DB update succeeds
        final oldMediaUrl = existing.description?.mediaUrl;
        final newMediaUrl = saved.description?.mediaUrl;
        if (oldMediaUrl != null &&
            oldMediaUrl.isNotEmpty &&
            oldMediaUrl != newMediaUrl) {
          try {
            await _media.deleteSingle(
              mediaUrl: oldMediaUrl,
              bucket: MediaBucket.longGoalsMedia,
            );
            logI('🗑️ Deleted superseded media for goal: $goalId');
          } catch (_) {}
        }
        _updateGoalInLists(saved);
        notifyListeners();
      } else {
        // Rollback
        _updateGoalInLists(previousGoal);
        notifyListeners();
        _setError(_repository.lastErrorMessage ?? 'Failed to update goal');
      }
      return saved;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error updating goal');
      // Surface the lock error to UI
      if (e.toString().contains('period has ended')) {
        _setError('Goal period has ended. Updates not allowed.');
      } else {
        _setError('Failed to update goal');
      }
      return null;
    } finally {
      _setLoading(false);
    }
  }

  Future<LongGoalModel?> updateGoal(LongGoalModel goal) async {
    try {
      _clearError();

      // Instant optimistic update (0ms latency)
      final existing = goal.id != null ? getGoalById(goal.id!) : null;
      if (existing != null) {
        _updateGoalInLists(goal);
        notifyListeners();
      } else {
        _goals.add(goal);
        if (_currentGoal?.id == goal.id) _currentGoal = goal;
        notifyListeners();
      }

      final saved = await _repository.updateGoal(goal: goal);
      if (saved != null) {
        _updateGoalInLists(saved);
        notifyListeners();
      } else if (existing != null) {
        // Rollback
        _updateGoalInLists(existing);
        notifyListeners();
        _setError('Failed to update goal');
      }
      return saved;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error updating goal');
      _setError('Failed to update goal');
      return null;
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Daily Feedback & Week Completion
  // ──────────────────────────────────────────────────────────────────────────

  Future<void> updateDailyFeedbackMediaUrl({
    required String goalId,
    required String weekId,
    required String feedbackId,
    required String mediaUrl,
  }) async {
    try {
      final goal = getGoalById(goalId);
      if (goal == null || goal.feedback == null) return;

      // R1: Enforce write lock
      if (!goal.isWithinActivePeriod) {
        throw Exception('Goal period has ended. No further updates allowed.');
      }

      final updatedWeeklyLogs = goal.feedback!.weeklyLogs?.map((week) {
        if (week.weekId == weekId) {
          final updatedDaily = week.dailyFeedbacks?.map((fb) {
            if (fb.dayId == feedbackId) {
              return fb.copyWith(
                content: fb.content?.copyWith(
                  mediaUrls: [MediaUrl(type: 'image', url: mediaUrl)],
                ),
              );
            }
            return fb;
          }).toList();
          return week.copyWith(dailyFeedbacks: updatedDaily);
        }
        return week;
      }).toList();

      final updatedGoal = goal.copyWith(
        feedback: goal.feedback!.copyWith(weeklyLogs: updatedWeeklyLogs),
      );

      final updated = await _repository.updateGoal(goal: updatedGoal);
      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Update daily feedback media');
      if (e.toString().contains('period has ended')) {
        _setError('Goal period has ended. Updates not allowed.');
      }
    }
  }

  Future<LongGoalModel?> addDailyFeedback({
    required String goalId,
    required String weekId,
    required DailyFeedbackEntry feedbackEntry,
    bool markDayCompleted = false,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      // R1: Lock is enforced inside repository.addDailyFeedback
      // R2: Metrics are populated by AI verification inside repository
      // R10: Day insights are generated once inside repository (guarded)
      final updated = await _repository.addDailyFeedback(
        id: goalId,
        weekId: weekId,
        feedbackEntry: feedbackEntry,
        markDayCompleted: markDayCompleted,
      );

      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
      } else {
        _setError('Failed to add daily feedback');
      }
      return updated;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error adding daily feedback');
      // R1: Surface lock errors
      if (e.toString().contains('period has ended')) {
        _setError('Goal period has ended. Feedback not allowed.');
      } else if (e.toString().contains('future dates')) {
        _setError('Cannot add feedback for future dates.');
      } else {
        _setError(e.toString());
      }
      return null;
    } finally {
      _setLoading(false);
    }
  }

  Future<LongGoalModel?> completeDaySession({
    required String goalId,
    required String weekId,
    required String dayId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      final updated = await _repository.completeDaySession(
        goalId: goalId,
        weekId: weekId,
        dayId: dayId,
      );

      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
      } else {
        _setError('Failed to complete day session');
      }
      return updated;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error completing day session');
      _setError(e.toString());
      return null;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> markWeekComplete({
    required String goalId,
    required String weekId,
  }) async {
    try {
      _setLoading(true);
      _clearError();

      // R1: Lock is enforced inside repository.markWeekComplete
      // R10: Weekly insights are generated once inside repository (guarded)
      // R10: Goal insights are refreshed inside repository
      final updated = await _repository.markWeekComplete(
        id: goalId,
        weekId: weekId,
      );

      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
        return true;
      } else {
        _setError('Failed to mark week complete');
        return false;
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error marking week complete');
      if (e.toString().contains('period has ended')) {
        _setError('Goal period has ended. Updates not allowed.');
      } else {
        _setError('Failed to mark week complete');
      }
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // R5: Manual Reconciliation Trigger
  // ──────────────────────────────────────────────────────────────────────────

  /// R5: Manually trigger reconciliation of missed days for a goal
  /// This is also called lazily during fetch operations
  Future<bool> reconcileMissedDays({required String goalId}) async {
    try {
      _setLoading(true);
      _clearError();

      final updated = await _repository.reconcileMissedDays(goalId: goalId);
      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
        return true;
      }
      return false;
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error reconciling missed days');
      _setError('Failed to reconcile missed days');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Social Info (Post to Feed)
  // ──────────────────────────────────────────────────────────────────────────

  Future<void> updateTaskMediaUrl({
    required String taskId,
    required String mediaUrl,
  }) async {
    try {
      final existingGoal = getGoalById(taskId);
      if (existingGoal != null) {
        // R1: Media updates to description require write lock
        if (!existingGoal.isWithinActivePeriod) {
          throw Exception('Goal period has ended. Updates not allowed.');
        }

        final updatedGoal = existingGoal.copyWith(
          description: existingGoal.description?.copyWith(mediaUrl: mediaUrl),
        );
        final updated = await _repository.updateGoal(goal: updatedGoal);
        if (updated != null) {
          _updateGoalInLists(updated);
          notifyListeners();
        }
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Update task media URL');
      if (e.toString().contains('period has ended')) {
        _setError('Goal period has ended. Updates not allowed.');
      }
    }
  }

  /// Post the goal to the public feed (creates a Post and updates socialInfo).
  /// R1: Social updates are allowed even after end_date (read-only metadata)
  Future<bool> postLongGoal({
    required String goalId,
    String? caption,
    String visibility = 'public',
  }) async {
    try {
      _setLoading(true);
      _clearError();
      final updated = await _repository.postLongGoal(
        id: goalId,
        caption: caption,
        visibility: visibility,
      );
      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
        return true;
      } else {
        _setError('Failed to post long goal');
        return false;
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error posting long goal');
      _setError('Failed to post long goal');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Delete the post associated with a goal (removes from feed and clears socialInfo).
  Future<bool> deletePost(String goalId) async {
    try {
      _setLoading(true);
      _clearError();
      final success = await _repository.deletePost(id: goalId);
      if (success) {
        final refreshed = await _repository.getGoalById(id: goalId);
        if (refreshed != null) {
          _updateGoalInLists(refreshed);
          notifyListeners();
        } else {
          await loadUserGoals();
        }
        return true;
      } else {
        _setError('Failed to delete post');
        return false;
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error deleting post');
      _setError('Failed to delete post');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Share the goal via a chat message. Updates shareInfo after sending.
  Future<bool> shareGoalViaChat({
    required String goalId,
    required String chatId,
    String? messageText,
  }) async {
    if (_userId == null) return false;

    try {
      _setLoading(true);
      _clearError();

      final goal = getGoalById(goalId);
      if (goal == null) {
        _setError('Goal not found');
        return false;
      }

      final result = await _chats.sendSharedContent(
        chatId: chatId,
        contentType: SharedContentType.longGoal,
        contentId: goalId,
        caption: messageText,
        metadata: goal.toShareSnapshot(),
      );
      if (!result.isSuccess) {
        _setError(result.error ?? 'Failed to share goal via chat');
        return false;
      }

      final currentShareInfo = goal.shareInfo ?? const LongGoalShareInfo();
      final currentSharedUsers = List<SharedWithUser>.from(
        currentShareInfo.shareAnalytics?.sharedWithUsers ?? [],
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

      final updatedShareInfo = LongGoalShareInfo(
        isShared: true,
        shareType: 'chat',
        shareLink: currentShareInfo.shareLink,
        shareCount: (currentShareInfo.shareCount ?? 0) + 1,
        lastSharedAt: DateTime.now().toIso8601String(),
        shareAnalytics:
            (currentShareInfo.shareAnalytics ?? const ShareAnalytics())
                .copyWith(sharedWithUsers: currentSharedUsers),
      );

      final updatedGoal = await _repository.updateShareInfo(
        id: goalId,
        shareInfo: updatedShareInfo,
      );
      if (updatedGoal != null) {
        _updateGoalInLists(updatedGoal);
        notifyListeners();
        logI('✅ Goal shared via chat: $chatId');
        return true;
      } else {
        _setError('Failed to update share info');
        return false;
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error sharing goal via chat');
      _setError('Failed to share goal');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Recalculate
  // ──────────────────────────────────────────────────────────────────────────

  Future<bool> recalculateGoal(String goalId) async {
    try {
      _setLoading(true);
      _clearError();
      final updated = await _repository.recalculateGoal(id: goalId);
      if (updated != null) {
        _updateGoalInLists(updated);
        notifyListeners();
        return true;
      } else {
        _setError('Failed to recalculate goal');
        return false;
      }
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error recalculating goal');
      _setError('Failed to recalculate goal');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Search & Filter
  // ──────────────────────────────────────────────────────────────────────────

  Future<List<LongGoalModel>> searchGoals(String query) async {
    if (_userId == null) return [];
    try {
      _clearError();
      return await _repository.searchGoals(userId: _userId!, query: query);
    } catch (e, stack) {
      ErrorHandler.handleError(e, stack, 'Error searching goals');
      _setError('Failed to search goals');
      return [];
    }
  }

  List<LongGoalModel> filterGoals({
    String? status,
    String? priority,
    String? categoryType,
  }) {
    var filtered = _goals;
    if (status != null) {
      filtered = filtered.where((g) => g.indicators?.status == status).toList();
    }
    if (priority != null) {
      filtered = filtered
          .where((g) => g.indicators?.priority == priority)
          .toList();
    }
    if (categoryType != null) {
      filtered = filtered.where((g) => g.categoryType == categoryType).toList();
    }
    return filtered;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // DELETE
  // ──────────────────────────────────────────────────────────────────────────

  Future<bool> deleteLongGoal(String goalId) async {
    try {
      final index = _goals.indexWhere((g) => g.id == goalId);
      final goal = index != -1
          ? _goals[index]
          : await _repository.getGoalById(id: goalId);

      // Instant optimistic UI removal (0ms latency)
      LongGoalModel? removedGoal;
      final previousCurrentGoal = _currentGoal;
      if (index != -1) {
        removedGoal = _goals.removeAt(index);
      }
      if (_currentGoal?.id == goalId) {
        _currentGoal = null;
      }
      if (index != -1 || previousCurrentGoal?.id == goalId) {
        notifyListeners();
      }

      // Delete from local/remote DB first so failed deletes do not orphan or purge media
      final success = await _repository.deleteGoal(goalId);
      if (success) {
        if (goal != null) {
          unawaited(() async {
            try {
              if (goal.description?.mediaUrl != null &&
                  goal.description!.mediaUrl!.isNotEmpty) {
                await _media
                    .deleteSingle(
                      mediaUrl: goal.description!.mediaUrl!,
                      bucket: MediaBucket.longGoalsMedia,
                    )
                    .catchError((_) => false);
              }
              if (goal.feedback?.weeklyLogs != null) {
                for (final weekLog in goal.feedback!.weeklyLogs!) {
                  for (final daily
                      in weekLog.dailyFeedbacks ??
                          const <DailyFeedbackEntry>[]) {
                    for (final media
                        in daily.content?.mediaUrls ?? const <MediaUrl>[]) {
                      if (media.url != null && media.url!.isNotEmpty) {
                        await _media
                            .deleteSingle(
                              mediaUrl: media.url!,
                              bucket: MediaBucket.longGoalsMedia,
                            )
                            .catchError((_) => false);
                      }
                    }
                  }
                }
              }
            } catch (_) {}
          }());
        }
        return true;
      }

      // Rollback on genuine failure
      if (removedGoal != null) {
        _goals.insert(index.clamp(0, _goals.length), removedGoal);
      }
      if (previousCurrentGoal?.id == goalId) {
        _currentGoal = previousCurrentGoal;
      }
      if (removedGoal != null || previousCurrentGoal?.id == goalId) {
        notifyListeners();
      }
      return false;
    } catch (e, stack) {
      logE('❌ Error deleting long goal', error: e, stackTrace: stack);
      return false;
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Helpers
  // ──────────────────────────────────────────────────────────────────────────

  LongGoalModel? getGoalById(String goalId) {
    try {
      return _goals.firstWhere((g) => g.id == goalId);
    } catch (_) {
      return null;
    }
  }

  void _updateGoalInLists(LongGoalModel updatedGoal) {
    final index = _goals.indexWhere((g) => g.id == updatedGoal.id);
    if (index != -1) _goals[index] = updatedGoal;
    if (_currentGoal?.id == updatedGoal.id) _currentGoal = updatedGoal;
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? error) {
    _error = error;
    if (error != null) ErrorHandler.logError('Provider error: $error', null);
    notifyListeners();
  }

  void _clearError() {
    _error = null;
  }

  int _calculateTotalWeeks(DateTime start, DateTime end) {
    return (end.difference(start).inDays / 7).ceil().clamp(1, 520);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _goalsSubscription?.cancel();
    logI('🛑 LongGoalsProvider disposed');
    super.dispose();
  }
}
