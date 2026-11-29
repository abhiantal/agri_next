// ============================================================
// FILE: lib/config/app_initializer.dart
// OPTIMIZED - Parallel Initialization
// ============================================================

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/routes/app_routes.dart' as import_app_routes;
import 'package:time_chart/user_settings/providers/settings_provider.dart';

import 'notifications/notification_setup.dart';
import 'Authentication/widgets/auth_navigation_helper.dart';
import 'services/powersync_service.dart';
import 'services/supabase_service.dart';
import 'widgets/logger.dart';
import 'media_utility/universal_media_service.dart';
import 'notifications/presentation/widgets/firebase_options.dart';
import 'core/providers/app_setup.dart';

import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';

import 'package:time_chart/notifications/services/weekly_task_notification_service.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';
import 'package:time_chart/notifications/services/day_task_notification_service.dart';
import 'package:time_chart/notifications/services/long_goal_notification_service.dart';
import 'package:time_chart/notifications/services/dashboard_notification_service.dart';
import 'package:time_chart/notifications/services/diary_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import 'package:time_chart/config/env_config.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';

class AppInitializer {
  static final AppInitializer _instance = AppInitializer._internal();
  factory AppInitializer() => _instance;
  AppInitializer._internal();

  bool _isInitialized = false;
  String _currentStep = '';
  double _progress = 0.0;
  bool _hasPreloadedData = false;

  bool get isInitialized => _isInitialized;
  String get currentStep => _currentStep;
  double get progress => _progress;

  /// Main initialization flow - NON-BLOCKING for UI
  Future<void> initialize({
    Function(String step, double progress)? onProgress,
  }) async {
    if (_isInitialized) {
      logI('✅ Already initialized');
      _currentStep = 'Ready!';
      _progress = 1.0;
      onProgress?.call(_currentStep, _progress);
      return;
    }

    try {
      logI('⚡ Starting lightning-fast initialization...');
      final sw = Stopwatch()..start();

      _currentStep = 'Starting...';
      _progress = 0.2;
      onProgress?.call(_currentStep, _progress);

      // 1. Load env vars first (fast <5ms asset load)
      await EnvConfig.load()
          .timeout(
            const Duration(seconds: 2),
            onTimeout: () {
              logW('⚠️ EnvConfig load timeout - continuing with defaults');
            },
          )
          .catchError((e) {
            logW('⚠️ EnvConfig non-fatal: $e');
          });

      // 2. Initialize Supabase with loaded env config
      await SupabaseService()
          .initialize()
          .timeout(
            const Duration(seconds: 4),
            onTimeout: () {
              logW('⚠️ Supabase init timeout - continuing offline');
            },
          )
          .catchError((e) {
            logW('⚠️ Supabase init non-fatal error: $e');
          });

      logI('⚡ Env+Supabase ready in ${sw.elapsedMilliseconds}ms');

      // 3. Initialize AppSetup (PowerSync local db & AI structure)
      // 25s max: provides sufficient headroom for cold boot SQLite migrations on physical devices
      try {
        await AppSetup().initializeServices().timeout(
          const Duration(seconds: 25),
          onTimeout: () {
            logW('⚠️ AppSetup init timeout - continuing with local services');
          },
        );
      } catch (e) {
        logW('⚠️ AppSetup init non-fatal error: $e');
      }

      logI('⚡ Core init done in ${sw.elapsedMilliseconds}ms');
      _currentStep = 'Ready!';
      _progress = 1.0;
      onProgress?.call(_currentStep, _progress);
      _isInitialized = true;

      // ── Asynchronous Background Services (DO NOT BLOCK UI) ──
      Future.microtask(() async {
        // 1. AlarmManager & Firebase in background
        AlarmManagerService.init().catchError(
          (e) => logW('Alarm init warning: $e'),
        );
        _initializeFirebase()
            .then((_) {
              notificationSetup.initialize().ignore();
              // ignore: invalid_return_type_for_catch_error
            })
            // ignore: invalid_return_type_for_catch_error
            .catchError((e) => logW('Firebase init warning: $e'));

        // 2. Media & Settings background init
        UniversalMediaService().init().ignore();
        SettingsProvider().initialize().ignore();

        // 3. Auth Listener & Sync
        _setupAuthListener();

        if (SupabaseService().isAuthenticated) {
          PowerSyncService().connectSync().catchError((e) {
            logW('⚠️ PowerSync connectSync background error: $e');
          });
          _preloadEssentialData().ignore();
          final userId = SupabaseService().currentUserId;
          if (userId != null) {
            _setupOfflineNotifications(userId);
          }
        }
      });

      logI('⚡ Core startup completed in record time');
    } catch (error, stackTrace) {
      logE('❌ Init warning/fallback', error: error, stackTrace: stackTrace);
      // Mark as initialized anyway so user is NEVER stuck on a blank/splash screen
      _isInitialized = true;
    }
  }

  // ============================================================
  // FIREBASE INITIALIZATION
  // ============================================================

  Future<void> _initializeFirebase() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
        logI('✓ Firebase initialized');
      }
    } catch (e) {
      logW('Firebase init warning (non-critical): $e');
    }
  }

  // ============================================================
  // DATA PRELOADING
  // ============================================================

  Future<void> _preloadEssentialData() async {
    if (_hasPreloadedData) return;

    try {
      final powerSync = PowerSyncService();
      final userId = powerSync.currentUserId;

      if (userId == null) return;

      // Parallelize queries
      final futures = <Future>[];

      // Profile
      futures.add(
        powerSync.executeQuery(
          'SELECT * FROM user_profiles WHERE user_id = ? LIMIT 1',
          parameters: [userId],
        ),
      );

      // Settings
      futures.add(
        powerSync.executeQuery(
          'SELECT * FROM user_settings WHERE user_id = ? LIMIT 1',
          parameters: [userId],
        ),
      );

      // Categories (Global + User)
      futures.add(
        powerSync.executeQuery(
          'SELECT * FROM categories WHERE user_id = ? OR is_global = 1 LIMIT 30',
          parameters: [userId],
        ),
      );

      await Future.wait(futures);
      _hasPreloadedData = true;

      // Load secondary data in background
      _preloadSecondaryData(userId);
    } catch (e) {
      logW('Preload failed (non-critical): $e');
    }
  }

  void _preloadSecondaryData(String userId) {
    // Run in microtask to not block UI
    Future.microtask(() {
      final powerSync = PowerSyncService();

      // Posts
      powerSync
          .executeQuery(
            '''
        SELECT p.* FROM posts p
        WHERE p.user_id IN (
          SELECT following_id FROM follows WHERE follower_id = ?
          UNION SELECT ?
        )
        ORDER BY p.created_at DESC LIMIT 10
        ''',
            parameters: [userId, userId],
          )
          .ignore();

      // Buckets
      powerSync
          .executeQuery(
            'SELECT * FROM bucket_models WHERE user_id = ? ORDER BY created_at DESC LIMIT 10',
            parameters: [userId],
          )
          .ignore();

      // Tasks
      powerSync
          .executeQuery(
            'SELECT * FROM day_tasks WHERE user_id = ? ORDER BY created_at DESC LIMIT 10',
            parameters: [userId],
          )
          .ignore();
    });
  }

  // ============================================================
  // AUTH LISTENER
  // ============================================================

  void _setupAuthListener() {
    SupabaseService.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      final session = data.session;

      if (session != null) {
        AuthNavigationHelper.saveLoginSession(
          session.user.id,
          email: session.user.email,
        ).ignore();
        // Run in an async block so we can await initialization if needed
        Future.microtask(() async {
          try {
            if (!PowerSyncService().isInitialized) {
              logI(
                'PowerSync not initialized. Initializing before connecting sync...',
              );
              await PowerSyncService().initialize();
            }
            await PowerSyncService().connectSync();
            _preloadEssentialData();
            // ⭐ NEW: Trigger settings initialization when user logs in
            SettingsProvider().initialize(force: true);

            // Setup offline/local alarms and wiring
            _setupOfflineNotifications(session.user.id);
          } catch (e) {
            logE('Failed to setup services after login', error: e);
          }
        });
      } else if (event == AuthChangeEvent.signedOut ||
          // ignore: deprecated_member_use
          event == AuthChangeEvent.userDeleted) {
        AuthNavigationHelper.clearCachedLoginState().ignore();
        PowerSyncService().disconnectSync();
        PowerSyncService().clearCache();
        SettingsProvider().clearCache();
        _hasPreloadedData = false;

        // 🧹 Securely wipe local database files to prevent data mixing across logins
        PowerSyncService().clearLocalData(reinitialize: false).catchError((e) {
          logW('Background database wipe on sign out failed: $e');
        });

        // 🚀 FORCE ROUTE TO SIGN IN
        import_app_routes.AppRoutes.router.go('/signIn');
      }
    });
  }

  // ============================================================
  // NOTIFICATIONS WIRING
  // ============================================================

  String? _offlineConfiguredUserId;
  DateTime? _lastOfflineSetupTime;

  void _setupOfflineNotifications(String userId) {
    final now = DateTime.now();
    if (_offlineConfiguredUserId == userId &&
        _lastOfflineSetupTime != null &&
        now.difference(_lastOfflineSetupTime!) < const Duration(minutes: 5)) {
      logI(
        '⏭️ Offline notifications already configured for $userId recently, skipping duplicate setup',
      );
      return;
    }
    _offlineConfiguredUserId = userId;
    _lastOfflineSetupTime = now;

    // 1. Dashboard specific local alarms
    Future.microtask(() async {
      try {
        final powerSync = PowerSyncService();
        final hasScheduledItems = await checkHasScheduledItemsToday(
          powerSync,
          userId,
        );
        DashboardNotificationService().scheduleNoActivityCheck(
          userId,
          hasScheduledItems,
        );

        // For streak, checking if current streak > 0 in performance_analytics
        final pa = await powerSync.executeQuery(
          'SELECT json_extract(streaks, \'\$.current.days\') as days FROM performance_analytics WHERE user_id = ? LIMIT 1',
          parameters: [userId],
        );
        final streakDays = ((pa.firstOrNull?['days'] as int?) ?? 0);
        DashboardNotificationService().scheduleStreakWarning(
          userId,
          streakDays > 0,
        );
      } catch (e) {
        logW('Failed to schedule dashboard alarms: $e');
      }
    });

    // 2. Wiring rolling window updates for active tasks/goals/buckets
    notificationSetup.onRescheduleNeeded = () async {
      try {
        final powerSync = PowerSyncService();

        // Weekly Tasks
        final weeklyTasksData = await powerSync.executeQuery(
          'SELECT * FROM weekly_tasks WHERE user_id = ?',
          parameters: [userId],
        );
        for (final row in weeklyTasksData) {
          final t = WeekTaskModel.fromJson(row);
          await WeeklyTaskNotificationService().rescheduleNotificationsForTask(
            t,
          );
        }

        // Buckets
        final bucketsData = await powerSync.executeQuery(
          'SELECT * FROM bucket_models WHERE user_id = ?',
          parameters: [userId],
        );
        for (final row in bucketsData) {
          final b = BucketModel.fromJson(row);
          await BucketNotificationService().scheduleNotificationsForBucket(b);
        }

        // Day Tasks (active for today or future only)
        final dayTasksData = await powerSync.executeQuery(
          'SELECT * FROM day_tasks WHERE user_id = ?',
          parameters: [userId],
        );
        final now = DateTime.now();
        final startOfToday = DateTime(now.year, now.month, now.day);
        for (final row in dayTasksData) {
          final d = DayTaskModel.fromJson(row);

          // Skip completed, cancelled, skipped, or failed tasks
          if (d.metadata.isComplete ||
              d.indicators.status == 'completed' ||
              d.timeline.completionTime != null ||
              d.indicators.status == 'cancelled' ||
              d.indicators.status == 'skipped' ||
              d.indicators.status == 'failed' ||
              d.indicators.status == 'missed') {
            await DayTaskNotificationService().cancelNotificationsForTask(d.id);
            continue;
          }

          // Skip tasks scheduled on past calendar days
          final taskDate = d.scheduledDate;
          final taskDay = DateTime(taskDate.year, taskDate.month, taskDate.day);
          if (taskDay.isBefore(startOfToday)) {
            await DayTaskNotificationService().cancelNotificationsForTask(d.id);
            continue;
          }

          await DayTaskNotificationService().rescheduleNotificationsForTask(d);
        }

        // Long Goals
        final longGoalsData = await powerSync.executeQuery(
          'SELECT * FROM long_goals WHERE user_id = ?',
          parameters: [userId],
        );
        for (final row in longGoalsData) {
          final lg = LongGoalModel.fromJson(row);
          await LongGoalNotificationService().rescheduleNotificationsForGoal(
            lg,
          );
        }

        // Diary
        await DiaryNotificationService().scheduleReminders(userId);

        // Dashboard
        final hasScheduledItems = await checkHasScheduledItemsToday(
          powerSync,
          userId,
        );
        await DashboardNotificationService().scheduleNoActivityCheck(
          userId,
          hasScheduledItems,
        );

        // Subscription Offline
        await SubscriptionNotificationService().checkSubscriptionExpiryOffline(
          userId,
        );
        await SubscriptionNotificationService().checkStreakNudgeOffline(userId);
      } catch (e) {
        logW('Failed in onRescheduleNeeded hook: $e');
      }
    };
  }

  /// Verifies across day tasks and buckets targeted for today whether user has any items today
  static Future<bool> checkHasScheduledItemsToday(
    PowerSyncService powerSync,
    String userId,
  ) async {
    try {
      final now = DateTime.now();
      final todayStr =
          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

      // 1. Day tasks scheduled today (excluding cancelled, deleted, archived)
      final todayTasks = await powerSync.executeQuery(
        '''
        SELECT count(*) as cnt FROM day_tasks 
        WHERE user_id = ? 
          AND date(json_extract(timeline, '\$.task_date')) = ?
          AND COALESCE(json_extract(indicators, '\$.status'), '') NOT IN ('cancelled', 'deleted', 'archived')
        ''',
        parameters: [userId, todayStr],
      );
      if (((todayTasks.firstOrNull?['cnt'] as int?) ?? 0) > 0) return true;

      // 2. Buckets targeted for today (excluding cancelled, deleted, archived)
      final buckets = await powerSync.executeQuery(
        '''
        SELECT count(*) as cnt FROM bucket_models 
        WHERE user_id = ? 
          AND date(COALESCE(json_extract(timeline, '\$.due_date'), json_extract(timeline, '\$.target_date'), json_extract(timeline, '\$.start_date'))) = ?
          AND COALESCE(json_extract(metadata, '\$.status'), '') NOT IN ('cancelled', 'deleted', 'archived')
        ''',
        parameters: [userId, todayStr],
      );
      if (((buckets.firstOrNull?['cnt'] as int?) ?? 0) > 0) return true;
    } catch (e) {
      logW('checkHasScheduledItemsToday fallback error: $e');
    }
    return false;
  }

  // ============================================================
  // STATUS & DEBUGGING
  // ============================================================

  Map<String, bool> getServicesStatus() {
    return {
      'AppInitialized': _isInitialized,
      'Firebase': Firebase.apps.isNotEmpty,
      'Supabase': true,
      'PowerSync': PowerSyncService().isInitialized,
      'Notifications': notificationSetup.isInitialized,
      'PreloadedData': _hasPreloadedData,
    };
  }
}
