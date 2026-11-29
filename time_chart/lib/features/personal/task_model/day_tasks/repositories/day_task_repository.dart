// ============================================================
// FILE: lib/features/day_task/repositories/day_task_repository.dart
// v3 — Single feedback evaluation
// ============================================================

import 'dart:async';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/notifications/services/day_task_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:uuid/uuid.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/ai_services/features/personal/day_task_ai_service.dart';

import '../models/day_task_model.dart';

class DayTaskRepository {
  final PowerSyncService? _injectedPowerSync;
  final SupabaseClient? _injectedSupabase;
  final UniversalMediaService? _injectedMediaService;
  final DayTaskNotificationService? _injectedNotificationService;
  final PostRepository? _injectedPostRepository;

  PowerSyncService get _powerSync => _injectedPowerSync ?? PowerSyncService();
  UniversalMediaService get _mediaService =>
      _injectedMediaService ?? UniversalMediaService();
  DayTaskNotificationService get _notificationService =>
      _injectedNotificationService ?? DayTaskNotificationService();
  PostRepository get _postRepository =>
      _injectedPostRepository ?? PostRepository();

  SupabaseClient? get _supabase {
    if (_injectedSupabase != null) return _injectedSupabase;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static const String _tableName = 'day_tasks';

  static final DayTaskRepository _instance = DayTaskRepository._internal();

  factory DayTaskRepository({
    PowerSyncService? powerSync,
    SupabaseClient? supabaseClient,
    UniversalMediaService? mediaService,
    DayTaskNotificationService? notificationService,
    PostRepository? postRepository,
  }) {
    if (powerSync == null &&
        supabaseClient == null &&
        mediaService == null &&
        notificationService == null &&
        postRepository == null) {
      return _instance;
    }
    return DayTaskRepository._internal(
      powerSync: powerSync,
      supabaseClient: supabaseClient,
      mediaService: mediaService,
      notificationService: notificationService,
      postRepository: postRepository,
    );
  }

  DayTaskRepository._internal({
    PowerSyncService? powerSync,
    SupabaseClient? supabaseClient,
    UniversalMediaService? mediaService,
    DayTaskNotificationService? notificationService,
    PostRepository? postRepository,
  }) : _injectedPowerSync = powerSync,
       _injectedSupabase = supabaseClient,
       _injectedMediaService = mediaService,
       _injectedNotificationService = notificationService,
       _injectedPostRepository = postRepository;

  String get currentUserId => _powerSync.currentUserId ?? '';

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool _isValidUuid(String? value) {
    if (value == null) return false;
    return _uuidRegex.hasMatch(value.trim());
  }

  final _jsonbColumns = [
    'about_task',
    'indicators',
    'timeline',
    'feedback',
    'metadata',
    'social_info',
    'share_info',
  ];

  // -------------------------------------------------------------------------
  // CREATE TASK
  // -------------------------------------------------------------------------

  Future<DayTaskModel?> createTask(DayTaskModel task) async {
    try {
      logI('📝 Creating task: ${task.aboutTask.taskName}');

      final taskData = task.toJson();

      if ((taskData['task_id'] ?? '').toString().isEmpty) {
        taskData['task_id'] = const Uuid().v4();
      }

      final generatedId = taskData['task_id'];
      taskData['id'] = generatedId;
      taskData.remove('task_id');
      final rawCatId = taskData['category_id']?.toString().trim();
      if (rawCatId == null || rawCatId.isEmpty || !_isValidUuid(rawCatId)) {
        taskData['category_id'] = null;
      }

      if ((taskData['user_id'] ?? '').toString().trim().isEmpty) {
        final cid = currentUserId;
        if (cid.isNotEmpty) {
          taskData['user_id'] = cid;
        } else {
          logE('❌ Cannot create task: no active user session');
          AppSnackbar.error(
            'Session Error',
            description: 'You must be logged in to create a task',
          );
          return null;
        }
      }

      await _powerSync.insert(_tableName, taskData);

      final finalTask = task.id.isEmpty ? task.copyWith(id: generatedId) : task;

      // Schedule notifications for the task (unawaited so it doesn't block)
      unawaited(_notificationService.scheduleNotificationsForTask(finalTask));
      SubscriptionNotificationService()
          .checkDayTaskLimitsOffline(finalTask.userId)
          .ignore();

      return finalTask;
    } catch (e, stack) {
      logE('❌ Error creating task', error: e, stackTrace: stack);
      AppSnackbar.error('Error', description: 'Could not create task');
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // UPDATE TASK
  // -------------------------------------------------------------------------

  Future<DayTaskModel?> updateTask(DayTaskModel task) async {
    try {
      if (task.id.isEmpty) {
        logE('❌ Cannot update task: id is empty');
        return null;
      }

      final taskData = task.toJson();
      taskData.remove('created_at');
      taskData.remove('task_id');
      final rawCatId = taskData['category_id']?.toString().trim();
      if (rawCatId == null || rawCatId.isEmpty || !_isValidUuid(rawCatId)) {
        taskData['category_id'] = null;
      }
      taskData['updated_at'] = DateTime.now().toIso8601String();

      await _powerSync.update(_tableName, taskData, task.id);

      final finalTask = task.copyWith(
        updatedAt: DateTime.parse(taskData['updated_at']),
      );

      // Reschedule notifications if needed (unawaited)
      unawaited(_notificationService.rescheduleNotificationsForTask(finalTask));

      return finalTask;
    } catch (e, stack) {
      logE('❌ Error updating task', error: e, stackTrace: stack);
      AppSnackbar.error('Error', description: 'Could not update task');
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // GET TASK BY ID
  // -------------------------------------------------------------------------

  Future<DayTaskModel?> getTaskById(String taskId) async {
    try {
      if (taskId.isEmpty) return null;

      final excluded = await _powerSync.executeQuery(
        'SELECT 1 FROM local_sync_exclusions WHERE excluded_id = ? AND table_name = ?',
        parameters: [taskId, _tableName],
      );
      if (excluded.isNotEmpty) return null;

      final result = await _powerSync.getById(_tableName, taskId);
      if (result != null) {
        return _mapRow(result);
      }

      logI('⚠️ Task not found locally: $taskId. Trying Supabase...');
      bool hasInternet = false;
      try {
        final connectivity = await Connectivity().checkConnectivity();
        hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      } catch (_) {
        hasInternet = false;
      }
      final client = _supabase;
      if (hasInternet && client != null) {
        try {
          final response = await client
              .from(_tableName)
              .select()
              .eq('id', taskId)
              .maybeSingle();
          if (response != null) {
            return _mapRow(response);
          }
        } catch (e) {
          logI('Supabase fallback error: $e');
        }
      }
      return null;
    } catch (e, stack) {
      logE('❌ Error fetching task', error: e, stackTrace: stack);
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // GET USER TASKS
  // -------------------------------------------------------------------------

  Future<List<DayTaskModel>> getUserTasks(
    String userId, {
    DateTime? date,
    String? status,
    int limit = 50,
  }) async {
    try {
      if (userId.isEmpty) return [];

      var query =
          '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions
          WHERE table_name = ?
        )
      ''';
      final List<Object?> args = [userId, _tableName];

      if (date != null) {
        final ds = date.toIso8601String().split('T')[0];
        query +=
            " AND (json_extract(timeline, '\$.task_date') = ? OR json_extract(timeline, '\$.starting_time') LIKE ?)";
        args.add(ds);
        args.add('$ds%');
      }
      if (status != null) {
        query += " AND json_extract(indicators, '\$.status') = ?";
        args.add(status);
      }

      query += ' ORDER BY created_at DESC LIMIT ?';
      args.add(limit);

      final results = await _powerSync.executeQuery(query, parameters: args);
      return results.map(_mapRow).whereType<DayTaskModel>().toList();
    } catch (e, stack) {
      logE('❌ Error fetching user tasks', error: e, stackTrace: stack);
      return [];
    }
  }

  // -------------------------------------------------------------------------
  // WATCH USER TASKS
  // -------------------------------------------------------------------------

  Stream<List<DayTaskModel>> watchUserTasks(
    String userId, {
    DateTime? date,
    DateTime? startDate,
    DateTime? endDate,
    String? status,
    int limit = 1000,
  }) {
    var query =
        '''
      SELECT * FROM $_tableName
      WHERE user_id = ?
      AND id NOT IN (
        SELECT excluded_id FROM local_sync_exclusions
        WHERE table_name = ?
      )
    ''';
    final List<Object?> args = [userId, _tableName];

    if (date != null) {
      final ds = date.toIso8601String().split('T')[0];
      query +=
          " AND (json_extract(timeline, '\$.task_date') = ? OR json_extract(timeline, '\$.starting_time') LIKE ?)";
      args.add(ds);
      args.add('$ds%');
    } else {
      if (startDate != null) {
        final startStr = startDate.toIso8601String().split('T')[0];
        query +=
            " AND (json_extract(timeline, '\$.task_date') >= ? OR json_extract(timeline, '\$.starting_time') >= ?)";
        args.add(startStr);
        args.add(startStr);
      }
      if (endDate != null) {
        final endStr = endDate.toIso8601String().split('T')[0];
        query +=
            " AND (json_extract(timeline, '\$.task_date') <= ? OR json_extract(timeline, '\$.starting_time') <= ?)";
        args.add(endStr);
        args.add('${endStr}T23:59:59.999Z');
      }
    }

    if (status != null) {
      query += " AND json_extract(indicators, '\$.status') = ?";
      args.add(status);
    }

    query += ' ORDER BY created_at DESC LIMIT ?';
    args.add(limit.toString());

    return _powerSync
        .watchQuery(query, parameters: args)
        .map(
          (results) => results.map(_mapRow).whereType<DayTaskModel>().toList(),
        );
  }

  // -------------------------------------------------------------------------
  // UPDATE PROGRESS
  // -------------------------------------------------------------------------

  Future<bool> updateProgress(String taskId, int progress) async {
    try {
      if (taskId.isEmpty || progress < 0 || progress > 100) return false;

      final task = await getTaskById(taskId);
      if (task == null) return false;

      final updatedTask = task.copyWith(
        metadata: task.metadata.copyWith(progress: progress),
      );

      return await updateTask(updatedTask) != null;
    } catch (e, stack) {
      logE('❌ Error updating progress', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // POST TASK
  // -------------------------------------------------------------------------

  Future<bool> postTask({
    required String taskId,
    String? snapshotUrl,
    String? caption,
    String visibility = 'public',
  }) async {
    try {
      if (taskId.isEmpty) return false;

      final post = await _postRepository.createPostFromSource(
        postType: 'day_task',
        sourceId: taskId,
        caption: caption,
        visibility: visibility,
      );
      return post != null;
    } catch (e, stack) {
      logE('❌ Error posting task', error: e, stackTrace: stack);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // GET OVERDUE TASKS
  // -------------------------------------------------------------------------

  Future<List<DayTaskModel>> getOverdueTasks(String userId) async {
    try {
      if (userId.isEmpty) return [];
      final now = DateTime.now().toIso8601String();

      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions
          WHERE table_name = ?
        )
        AND (
          json_extract(metadata, '\$.is_complete') = 0
          OR json_extract(metadata, '\$.is_complete') = 'false'
        )
        AND json_extract(timeline, '\$.ending_time') < ?
        ORDER BY json_extract(timeline, '\$.ending_time') ASC
        ''',
        parameters: [userId, _tableName, now],
      );
      return results.map(_mapRow).whereType<DayTaskModel>().toList();
    } catch (e, stack) {
      logE('❌ Error fetching overdue tasks', error: e, stackTrace: stack);
      return [];
    }
  }

  // -------------------------------------------------------------------------
  // GET TASKS BY DATE RANGE
  // -------------------------------------------------------------------------

  Future<List<DayTaskModel>> getTasksByDateRange(
    String userId,
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      if (userId.isEmpty) return [];

      final startStr = startDate.toIso8601String().split('T')[0];
      final endStr = endDate.toIso8601String().split('T')[0];

      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions
          WHERE table_name = ?
        )
        AND (json_extract(timeline, '\$.task_date') >= ? OR json_extract(timeline, '\$.starting_time') >= ?)
        AND (json_extract(timeline, '\$.task_date') <= ? OR json_extract(timeline, '\$.starting_time') <= ?)
        ORDER BY json_extract(timeline, '\$.starting_time') ASC
        ''',
        parameters: [
          userId,
          _tableName,
          startStr,
          startStr,
          endStr,
          '${endStr}T23:59:59.999Z',
        ],
      );
      return results.map(_mapRow).whereType<DayTaskModel>().toList();
    } catch (e, stack) {
      logE('❌ Error fetching tasks by date range', error: e, stackTrace: stack);
      return [];
    }
  }

  // -------------------------------------------------------------------------
  // SEARCH TASKS
  // -------------------------------------------------------------------------

  Future<List<DayTaskModel>> searchTasks(
    String userId,
    String searchTerm,
  ) async {
    try {
      if (userId.isEmpty) return [];
      if (searchTerm.trim().isEmpty) return await getUserTasks(userId);

      final pattern = '%$searchTerm%';
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions
          WHERE table_name = ?
        )
        AND (
          json_extract(about_task, '\$.task_name') LIKE ?
          OR json_extract(about_task, '\$.task_description') LIKE ?
        )
        ORDER BY created_at DESC
        ''',
        parameters: [userId, _tableName, pattern, pattern],
      );
      return results.map(_mapRow).whereType<DayTaskModel>().toList();
    } catch (e, stack) {
      logE('❌ Error searching tasks', error: e, stackTrace: stack);
      return [];
    }
  }

  // -------------------------------------------------------------------------
  // GET TASKS NEEDING EVALUATION
  // -------------------------------------------------------------------------

  Future<List<DayTaskModel>> getTasksNeedingEvaluation(String userId) async {
    try {
      if (userId.isEmpty) return [];
      final now = DateTime.now().toIso8601String();

      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_tableName
        WHERE user_id = ?
        AND id NOT IN (
          SELECT excluded_id FROM local_sync_exclusions
          WHERE table_name = ?
        )
        AND json_array_length(COALESCE(json_extract(feedback, '\$.comments.items'), '[]')) > 0
        AND (
          json_extract(metadata, '\$.is_complete') = 0
          OR json_extract(metadata, '\$.is_complete') = 'false'
        )
        AND json_extract(timeline, '\$.ending_time') < ?
        ORDER BY json_extract(timeline, '\$.ending_time') ASC
        ''',
        parameters: [userId, _tableName, now],
      );
      return results.map(_mapRow).whereType<DayTaskModel>().toList();
    } catch (e, stack) {
      logE(
        '❌ Error fetching tasks needing evaluation',
        error: e,
        stackTrace: stack,
      );
      return [];
    }
  }

  // -------------------------------------------------------------------------
  // DELETE TASK
  // -------------------------------------------------------------------------

  Future<bool> deleteTask(String taskId) async {
    try {
      logI('🗑️ Cascade deleting day task: $taskId');
      final task = await getTaskById(taskId);

      // 1. Prevent resurrection from stale cloud records
      try {
        await _powerSync.execute(
          'INSERT OR REPLACE INTO local_sync_exclusions (excluded_id, table_name, created_at) VALUES (?, ?, ?)',
          [taskId, _tableName, DateTime.now().toIso8601String()],
        );
      } catch (e) {
        logW('Could not write to local_sync_exclusions: $e');
      }

      // 2. Attached Storage Media deletion (daily-task-media)
      if (task != null) {
        try {
          if (task.aboutTask.mediaUrl != null &&
              task.aboutTask.mediaUrl!.isNotEmpty) {
            await _mediaService.deleteSingle(
              mediaUrl: task.aboutTask.mediaUrl!,
              bucket: MediaBucket.dailyTaskMedia,
            );
          }
          if (task.feedback.comments.items.isNotEmpty) {
            for (final item in task.feedback.comments.items) {
              for (final media in item.mediaUrls) {
                if (media.isNotEmpty) {
                  await _mediaService.deleteSingle(
                    mediaUrl: media,
                    bucket: MediaBucket.dailyTaskMedia,
                  );
                }
              }
            }
          }
        } catch (e) {
          logW('Error removing storage media for day task $taskId: $e');
        }
      }

      // 3. Supabase Cloud cascade deletion (posts, chat_messages, day_tasks)
      final client = _supabase;
      if (client != null) {
        try {
          await client.from('posts').delete().eq('source_id', taskId);
          await client
              .from('chat_messages')
              .delete()
              .eq('shared_content_id', taskId);
          await client.from(_tableName).delete().eq('id', taskId);
        } catch (e) {
          logW('Supabase cloud delete failed (might be offline): $e');
        }
      }

      // 4. Local PowerSync cascade deletion
      await _powerSync.deleteWhere('posts', 'source_id = ?', [taskId]);
      await _powerSync.deleteWhere('chat_messages', 'shared_content_id = ?', [
        taskId,
      ]);
      await _powerSync.delete(_tableName, taskId);

      // 5. Cancel all local notifications for this task
      try {
        await _notificationService.cancelNotificationsForTask(taskId);
      } catch (e) {
        logW('Error cancelling notifications for day task $taskId: $e');
      }

      logI('✅ Successfully cascade deleted day task: $taskId');
      return true;
    } catch (e, stack) {
      logE('❌ Error deleting day task', error: e, stackTrace: stack);
      return false;
    }
  }

  /// Refreshes insights for a day task using online AI (invoked by OfflineAiUpgradeManager)
  Future<void> refreshTaskInsights({
    required String userId,
    required String taskId,
  }) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) return;
      final ai = DayTaskAIService();
      final freshInsights = await ai.generateTaskInsights(task, userId);
      if (freshInsights != null) {
        final updated = task.copyWith(
          metadata: task.metadata.copyWith(taskInsights: freshInsights),
        );
        await updateTask(updated);
        logI('✨ Refreshed DayTask insights with online AI: $taskId');
      }
    } catch (e) {
      logW('Failed refreshing DayTask insights: $e');
    }
  }

  // -------------------------------------------------------------------------
  // ROW MAPPER
  // -------------------------------------------------------------------------

  DayTaskModel? _mapRow(Map<String, dynamic> row) {
    try {
      final map = _powerSync.parseJsonbFields(row, _jsonbColumns);
      if (map['task_id'] == null && map['id'] != null) {
        map['task_id'] = map['id'];
      }
      return DayTaskModel.fromJson(map);
    } catch (e, stack) {
      logE(
        '❌ Error mapping day task row: ${row['id']}',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }
}
