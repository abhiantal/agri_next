// ============================================================
// FILE: lib/notifications/notification_setup.dart
// Main notification setup - Register all handlers here
//
// FIX in this version: WeeklyTaskNotificationService and
// BucketNotificationService both now schedule a rolling ~7-day window
// (see their file headers) rather than trying to pre-schedule an entire
// task/bucket's lifetime up front. That means something needs to call
// scheduleNotificationsForTask()/scheduleNotificationsForBucket() again
// periodically — e.g. once a day — for every currently-active weekly
// task and bucket, or their reminders silently stop after the first
// week/7 days.
//
// This file already has a WidgetsBindingObserver hook
// (didChangeAppLifecycleState) that fires on every app resume — that's
// the natural place to trigger a reschedule sweep, but this file has no
// visibility into your actual task/bucket repositories/providers to know
// which ones are currently active. Rather than guessing at that, this
// adds a simple pluggable callback: register a `onRescheduleNeeded`
// callback once (e.g. in your app's main initialization, right after you
// wire up your task/bucket providers), and NotificationSetup will invoke
// it on every resume. Your callback is responsible for fetching the
// active weekly tasks / buckets and calling their respective
// rescheduleNotificationsForTask()/scheduleNotificationsForBucket().
//
// Example wiring (put this wherever you already have access to your
// repositories, e.g. after Supabase/PowerSync init):
//
//   notificationSetup.onRescheduleNeeded = () async {
//     final tasks = await weekTaskRepository.getActiveTasks(userId);
//     for (final t in tasks) {
//       await WeeklyTaskNotificationService().rescheduleNotificationsForTask(t);
//     }
//     final buckets = await bucketRepository.getActiveBuckets(userId);
//     for (final b in buckets) {
//       await BucketNotificationService().scheduleNotificationsForBucket(b);
//     }
//   };
//
// If you never set this callback, nothing changes from before — this is
// purely additive.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:time_chart/notifications/handlers/generic_notification_handler.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../core/utils/location_timezone_service.dart';
import '../widgets/logger.dart';
import 'core/firebase_notification_core.dart';
import 'core/notification_handler_interface.dart';

/// Main notification setup class
class NotificationSetup with WidgetsBindingObserver {
  static final NotificationSetup _instance = NotificationSetup._internal();
  factory NotificationSetup() => _instance;
  NotificationSetup._internal() {
    WidgetsBinding.instance.addObserver(this);
  }

  FirebaseNotificationCore? _coreInstance;
  FirebaseNotificationCore get _core =>
      _coreInstance ??= FirebaseNotificationCore();
  final NotificationRouter _router = NotificationRouter();

  bool _isInitialized = false;
  Future<void>? _initFuture;
  bool get isInitialized => _isInitialized;

  FirebaseNotificationCore get core => _core;
  NotificationRouter get router => _router;

  /// NEW: optional callback invoked on every app resume. Wire this up once
  /// from your app's own initialization code so the rolling-window local
  /// schedulers (Weekly Task, Bucket) keep advancing. See file header for
  /// an example. Throwing inside this callback is caught and logged, it
  /// will never crash app resume.
  Future<void> Function()? onRescheduleNeeded;

  DateTime? _lastRescheduleAt;
  Future<void>? _rescheduleInFlight;
  bool _pendingForcedReschedule = false;

  // ============================================================
  // LIFECYCLE
  // ============================================================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isInitialized) {
      logI('🔄 App resumed: Refreshing badges...');
      _core.updateBadgeCount();
      _maybeRunRescheduleSweep();
    }
  }

  /// Only actually runs the reschedule sweep once per hour at most, and
  /// serializes execution so concurrent triggers never stampede.
  void _maybeRunRescheduleSweep() {
    final callback = onRescheduleNeeded;
    if (callback == null || _rescheduleInFlight != null) return;

    final now = DateTime.now();
    if (_lastRescheduleAt != null &&
        now.difference(_lastRescheduleAt!) < const Duration(hours: 1)) {
      return;
    }
    _lastRescheduleAt = now;
    _runSerializedRescheduleSweep(forced: false);
  }

  Future<void> _runSerializedRescheduleSweep({required bool forced}) {
    if (_rescheduleInFlight != null) {
      if (forced) {
        _pendingForcedReschedule = true;
      }
      return _rescheduleInFlight!;
    }

    final completer = Completer<void>();
    _rescheduleInFlight = completer.future;

    () async {
      try {
        do {
          _pendingForcedReschedule = false;
          final callback = onRescheduleNeeded;
          if (callback == null) break;
          _lastRescheduleAt = DateTime.now();
          try {
            logI(
              forced
                  ? '🔄 Running forced notification reschedule sweep...'
                  : '🔄 Running notification reschedule sweep...',
            );
            await callback();
            logI('✅ Reschedule sweep complete');
          } catch (e, stack) {
            logE('❌ Reschedule sweep failed', error: e, stackTrace: stack);
          }
          forced = true;
        } while (_pendingForcedReschedule);
      } finally {
        _rescheduleInFlight = null;
        if (!completer.isCompleted) completer.complete();
      }
    }();

    return _rescheduleInFlight!;
  }

  /// Forces an immediate reschedule sweep for all active offline modules
  /// (bypassing the 1-hour throttle), serialized cleanly to prevent concurrent sweeps.
  Future<void> forceRescheduleSweep() async {
    _lastRescheduleAt = null;
    if (onRescheduleNeeded == null) return;
    await _runSerializedRescheduleSweep(forced: true);
  }

  // ============================================================
  // INITIALIZATION
  // ============================================================

  /// Initialize notification system
  Future<void> initialize({BuildContext? context}) async {
    if (_isInitialized) {
      logI('✓ Notifications already initialized');
      return;
    }

    if (_initFuture != null) {
      logI('⏳ Notification initialization already running, awaiting existing task...');
      return await _initFuture!;
    }

    final completer = Completer<void>();
    _initFuture = completer.future;

    try {
      logI('🔔 Initializing notification system...');

      await _core.initialize(context: context);

      try {
        tz.initializeTimeZones();
        final String currentTimeZone =
            await LocationTimezoneService.getDeviceTimezone();
        try {
          tz.setLocalLocation(tz.getLocation(currentTimeZone));
          logI('✅ Global timezone set to $currentTimeZone for notifications');
        } catch (tzError) {
          tz.setLocalLocation(tz.getLocation('UTC'));
          logW(
            '⚠️ Location $currentTimeZone not found in tz database, fell back to UTC: $tzError',
          );
        }
      } catch (e) {
        logW('⚠️ Failed to set global timezone for notifications: $e');
      }

      _registerHandlers();

      _isInitialized = true;
      logI('✅ Notification system initialized');

      _router.printHandlers();

      // Run an initial reschedule sweep right after startup too, not just
      // on subsequent resumes — otherwise a fresh cold start never
      // triggers it until the user backgrounds and reopens the app.
      _maybeRunRescheduleSweep();
      if (!completer.isCompleted) completer.complete();
    } catch (error, stackTrace) {
      logE('Notification setup error', error: error, stackTrace: stackTrace);
      if (!completer.isCompleted) completer.completeError(error, stackTrace);
      rethrow;
    } finally {
      _initFuture = null;
    }
  }

  /// Register all notification handlers
  void _registerHandlers() {
    logI('📋 Registering notification handlers...');

    final handlers = [GenericNotificationHandler()];

    for (var handler in handlers) {
      _router.registerHandler(handler);
    }

    logI('✓ ${_router.handlers.length} handlers registered');
  }

  // ============================================================
  // CONTEXT UPDATE
  // ============================================================

  void updateContext(BuildContext context) {
    _core.updateContext(context);
  }

  // ============================================================
  // FCM TOKEN MANAGEMENT
  // ============================================================

  String? get fcmToken => _core.fcmToken;

  Future<void> deleteFCMToken() async {
    await _core.deleteFCMToken();
  }

  // ============================================================
  // TOPIC SUBSCRIPTION
  // ============================================================

  Future<void> subscribeToTopic(String topic) async {
    await _core.subscribeToTopic(topic);
  }

  Future<void> unsubscribeFromTopic(String topic) async {
    await _core.unsubscribeFromTopic(topic);
  }

  // ============================================================
  // HANDLER MANAGEMENT
  // ============================================================

  void registerHandler(NotificationHandler handler) {
    _router.registerHandler(handler);
  }

  void unregisterHandler(String handlerId) {
    _router.unregisterHandler(handlerId);
  }

  List<NotificationHandler> get handlers => _router.handlers;

  // ============================================================
  // CLEANUP
  // ============================================================

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    await _coreInstance?.dispose();
    _router.clearHandlers();
    _isInitialized = false;
    logI('✓ Notification system disposed');
  }

  Future<void> reset() async {
    _router.clearHandlers();
    _registerHandlers();
    logI('✓ Notification system reset');
  }
}

/// Global notification setup instance
final notificationSetup = NotificationSetup();
