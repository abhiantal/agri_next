import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/timekeeper_alarm_model.dart';
import '../screens/timekeeper_ring_screen.dart';
import 'custom_audio_storage.dart';
import 'timekeeper_audio_service.dart';
import 'timekeeper_storage_service.dart';

/// Callback signature when a Timekeeper alarm rings
typedef TimekeeperAlarmCallback =
    void Function(TimekeeperAlarmModel alarm, bool isSnoozed);

class TimekeeperAlarmService {
  static TimekeeperAlarmService? _instance;
  TimekeeperAlarmService._();

  static TimekeeperAlarmService get instance =>
      _instance ??= TimekeeperAlarmService._();

  static const int _baseHardwareIdOffset = 500000;
  static const String _moduleTag = 'timekeeper';

  static const MethodChannel _permissionChannel = MethodChannel(
    'com.timechart.app/alarm_permissions',
  );
  static const Duration _dismissCooldown = Duration(seconds: 15);

  StreamSubscription<AlarmSettings>? _ringSubscription;
  StreamSubscription<AlarmSet>? _ringingSetSubscription;
  StreamSubscription<AlarmEvent>? _alarmEventSubscription;
  final _ringingController = StreamController<TimekeeperAlarmModel>.broadcast();
  final _alarmsChangedController = StreamController<void>.broadcast();

  /// Notifier observable by AppLockWrapper and SplashScreen so Timekeeper ring UI
  /// is never covered by PIN lock or interrupted by splash navigation.
  final ValueNotifier<bool> isAlarmActiveNotifier = ValueNotifier<bool>(false);

  Stream<TimekeeperAlarmModel> get ringingStream => _ringingController.stream;
  Stream<void> get alarmsChangedStream => _alarmsChangedController.stream;

  Future<void>? _initFuture;
  bool _isShowingRingScreen = false;
  bool _isPushingRingScreen = false;
  int? _activeRingingHardwareId;
  bool _activeRingSeenInAlarmSet = false;
  PageRoute<void>? _activeRingRoute;
  final Set<int> _inFlightHardwareIds = <int>{};
  final Map<int, DateTime> _recentlyDismissedAtById = <int, DateTime>{};
  TimekeeperAlarmModel? _currentlyRingingAlarm;

  bool get isShowingRingScreen => _isShowingRingScreen;
  bool get isPushingRingScreen => _isPushingRingScreen;
  bool get isAlarmBusy =>
      isAlarmActiveNotifier.value ||
      _isShowingRingScreen ||
      _isPushingRingScreen ||
      _currentlyRingingAlarm != null ||
      _inFlightHardwareIds.isNotEmpty;
  TimekeeperAlarmModel? get currentlyRingingAlarm => _currentlyRingingAlarm;

  bool _isRecentlyDismissed(int hardwareId) {
    final dismissedAt = _recentlyDismissedAtById[hardwareId];
    if (dismissedAt == null) return false;
    if (DateTime.now().difference(dismissedAt) < _dismissCooldown) {
      return true;
    }
    _recentlyDismissedAtById.remove(hardwareId);
    return false;
  }

  /// Map an alarm model ID to an isolated hardware alarm ID (500000 - 899999)
  int getHardwareId(int alarmId) {
    return _baseHardwareIdOffset + (alarmId.abs() % 399999);
  }

  bool _isTimekeeperSettings(AlarmSettings settings) {
    return (settings.id >= _baseHardwareIdOffset && settings.id < 900000) ||
        (settings.payload?.contains('"module":"$_moduleTag"') ?? false) ||
        (settings.payload?.contains('"module": "$_moduleTag"') ?? false);
  }

  /// Request the native Android layer to bring the app to foreground over lockscreen
  static Future<bool> bringAppToForeground() async {
    try {
      final bool? success = await _permissionChannel.invokeMethod<bool>(
        'bringAppToForeground',
      );
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Toggle Android show-over-lockscreen flags cleanly on MainActivity
  static Future<void> setLockscreenVisibility(
    bool enabled, {
    bool unlock = false,
  }) async {
    try {
      await _permissionChannel.invokeMethod<bool>('setLockscreenVisibility', {
        'enabled': enabled,
        'unlock': unlock,
      });
    } catch (_) {}
  }

  /// Checks whether Android exact alarm scheduling is allowed.
  static Future<bool> canScheduleExactAlarms() async {
    try {
      final bool? allowed = await _permissionChannel.invokeMethod<bool>(
        'canScheduleExactAlarms',
      );
      return allowed ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens Android system settings to grant Exact Alarm permission.
  static Future<bool> openExactAlarmSettings() async {
    try {
      final bool? opened = await _permissionChannel.invokeMethod<bool>(
        'openExactAlarmSettings',
      );
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Checks whether OS notifications are enabled for Time Chart.
  static Future<bool> areNotificationsEnabled() async {
    try {
      final bool? enabled = await _permissionChannel.invokeMethod<bool>(
        'areNotificationsEnabled',
      );
      return enabled ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Initialize hardware alarm listener for Timekeeper
  Future<void> initialize() => _initFuture ??= _performInitialize();

  Future<void> _performInitialize() async {
    try {
      await Alarm.init();
    } catch (_) {}

    await _ringSubscription?.cancel();
    // ignore: deprecated_member_use
    _ringSubscription = Alarm.ringStream.stream.listen((alarmSettings) async {
      await presentRingingAlarmFromSettings(alarmSettings);
    });

    await _ringingSetSubscription?.cancel();
    _ringingSetSubscription = Alarm.ringing.listen((ringingSet) async {
      await _syncWithRingingSet(ringingSet);
    });

    await _alarmEventSubscription?.cancel();
    _alarmEventSubscription = Alarm.events.listen((event) async {
      if (event.id == _activeRingingHardwareId &&
          event is AlarmMoved &&
          event.cause == AlarmEventCause.snooze) {
        await _handleExternalResolution(isSnoozed: true);
      }
    });

    // Check if any Timekeeper alarm is already ringing on cold launch
    await checkAndPresentActiveAlarm();
  }

  /// Checks native alarms on cold boot or app resume and presents [TimekeeperRingScreen]
  /// if a Timekeeper alarm is actively ringing.
  Future<void> checkAndPresentActiveAlarm() async {
    if (_isShowingRingScreen || _isPushingRingScreen) return;
    try {
      final activeAlarms = await Alarm.getAlarms();
      for (final a in activeAlarms) {
        if (_isTimekeeperSettings(a) && await Alarm.isRinging(a.id)) {
          logI(
            '⏰ TimekeeperAlarmService: Found active ringing alarm ${a.id}',
          );
          await presentRingingAlarmFromSettings(a);
          break;
        }
      }
    } catch (_) {}
  }

  Future<void> _syncWithRingingSet(AlarmSet ringingSet) async {
    final activeHwId = _activeRingingHardwareId;
    if (activeHwId == null) {
      for (final a in ringingSet.alarms) {
        if (_isTimekeeperSettings(a)) {
          await presentRingingAlarmFromSettings(a);
          break;
        }
      }
      return;
    }

    if (ringingSet.containsId(activeHwId)) {
      _activeRingSeenInAlarmSet = true;
      return;
    }

    // If it was actively ringing and disappeared from Alarm.ringing (e.g. notification Dismiss),
    // verify native status and close the TimekeeperRingScreen cleanly.
    if (_activeRingSeenInAlarmSet &&
        _currentlyRingingAlarm != null &&
        !_isPushingRingScreen) {
      final stillRinging = await Alarm.isRinging(activeHwId).catchError((_) => false);
      if (!stillRinging && _activeRingingHardwareId == activeHwId) {
        await _handleExternalResolution(isSnoozed: false);
      }
    }
  }

  Future<void> _handleExternalResolution({required bool isSnoozed}) async {
    final alarm = _currentlyRingingAlarm;
    if (alarm == null) return;
    final hardwareId = getHardwareId(alarm.id);
    _recentlyDismissedAtById[hardwareId] = DateTime.now();
    _activeRingingHardwareId = null;
    _activeRingSeenInAlarmSet = false;
    _isPushingRingScreen = false;
    _inFlightHardwareIds.remove(hardwareId);
    _currentlyRingingAlarm = null;
    isAlarmActiveNotifier.value = false;

    await TimekeeperAudioService.instance.stopAlarmFallback();
    await setLockscreenVisibility(false);
    _removeRingRoute();

    if (!isSnoozed) {
      await _updateStorageAfterDismiss(alarm);
    }
    _alarmsChangedController.add(null);
  }

  void _removeRingRoute() {
    final navState = AppRoutes.router.routerDelegate.navigatorKey.currentState;
    final route = _activeRingRoute;
    _activeRingRoute = null;
    if (navState != null && route != null && route.isActive) {
      navState.removeRoute(route);
    } else if (navState != null && _isShowingRingScreen && navState.canPop()) {
      navState.pop();
    }
    _isShowingRingScreen = false;
  }

  /// Present ringing alarm screen globally across the entire app
  Future<void> presentRingingAlarmFromSettings(
    AlarmSettings alarmSettings,
  ) async {
    // STRICT FILTER: Only handle alarms created by Timekeeper
    if (!_isTimekeeperSettings(alarmSettings)) return;

    final hardwareId = alarmSettings.id;
    if (_isRecentlyDismissed(hardwareId)) {
      try {
        await Alarm.stop(hardwareId);
      } catch (_) {}
      return;
    }
    if (_isShowingRingScreen ||
        _isPushingRingScreen ||
        _activeRingingHardwareId == hardwareId ||
        _inFlightHardwareIds.contains(hardwareId)) {
      logI(
        '⏰ TimekeeperRingScreen already active or loading ($hardwareId); skipping duplicate presentation',
      );
      return;
    }

    _inFlightHardwareIds.add(hardwareId);
    isAlarmActiveNotifier.value = true;
    try {
      int? alarmId;
      if (alarmSettings.payload != null && alarmSettings.payload!.isNotEmpty) {
        try {
          final data =
              jsonDecode(alarmSettings.payload!) as Map<String, dynamic>;
          if (data['alarm_id'] != null) {
            alarmId = (data['alarm_id'] as num).toInt();
          }
        } catch (_) {}
      }
      alarmId ??= alarmSettings.id - _baseHardwareIdOffset;

      // Retrieve the full model from storage or construct fallback
      final allAlarms = await TimekeeperStorageService.instance.loadAlarms();
      if (_isRecentlyDismissed(hardwareId) ||
          _isShowingRingScreen ||
          _isPushingRingScreen) {
        if (_currentlyRingingAlarm == null) {
          isAlarmActiveNotifier.value = false;
        }
        return;
      }

      final alarm = allAlarms.firstWhere(
        (a) => a.id == alarmId,
        orElse: () => TimekeeperAlarmModel(
          id: alarmId ?? 0,
          hour: alarmSettings.dateTime.hour,
          minute: alarmSettings.dateTime.minute,
          label: alarmSettings.notificationSettings.body,
          soundPath:
              alarmSettings.assetAudioPath ?? 'assets/sounds/alarm_default.mp3',
          vibrate: alarmSettings.vibrate,
          createdAt: DateTime.now(),
        ),
      );

      _activeRingingHardwareId = hardwareId;
      _activeRingSeenInAlarmSet = Alarm.ringing.value.containsId(hardwareId);
      _currentlyRingingAlarm = alarm;
      _ringingController.add(alarm);

      // Request native Android layer to wake the screen and show over lockscreen
      setLockscreenVisibility(true).ignore();
      bringAppToForeground().ignore();

      // Push full screen route
      _pushRingScreen(alarm, hardwareId);
    } catch (e) {
      if (_currentlyRingingAlarm == null) {
        isAlarmActiveNotifier.value = false;
      }
      rethrow;
    } finally {
      _inFlightHardwareIds.remove(hardwareId);
    }
  }

  /// Push full-screen TimekeeperRingScreen globally over rootNavigator
  void _pushRingScreen(TimekeeperAlarmModel alarm, int hardwareId) {
    if (_isShowingRingScreen || _isPushingRingScreen) {
      logI('⏰ TimekeeperRingScreen already active; skipping redundant push');
      return;
    }
    _isPushingRingScreen = true;

    void tryPush(int attemptsLeft) {
      if (_currentlyRingingAlarm == null || _isRecentlyDismissed(hardwareId)) {
        _isPushingRingScreen = false;
        if (_activeRingingHardwareId == hardwareId) {
          _activeRingingHardwareId = null;
        }
        if (_currentlyRingingAlarm == null) {
          isAlarmActiveNotifier.value = false;
        }
        return;
      }

      final context =
          AppRoutes.router.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        _isPushingRingScreen = false;
        _isShowingRingScreen = true;

        logI('⏰ Pushing TimekeeperRingScreen full screen over root navigator');
        final route = PageRouteBuilder<void>(
          pageBuilder: (ctx, anim, secAnim) => TimekeeperRingScreen(
            alarm: alarm,
            onDismiss: () => dismissRingingAlarm(alarm),
            onSnooze: () => snoozeAlarm(alarm),
          ),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: const Duration(milliseconds: 150),
        );
        _activeRingRoute = route;
        Navigator.of(context, rootNavigator: true)
            .push(route)
            .then((_) {
              if (identical(_activeRingRoute, route)) {
                _activeRingRoute = null;
              }
              _isShowingRingScreen = false;
              _isPushingRingScreen = false;
              _activeRingSeenInAlarmSet = false;
              if (_activeRingingHardwareId == hardwareId) {
                _activeRingingHardwareId = null;
              }
              if (_currentlyRingingAlarm == null) {
                isAlarmActiveNotifier.value = false;
              }
            });
      } else if (attemptsLeft > 0) {
        Future.delayed(const Duration(milliseconds: 25), () {
          tryPush(attemptsLeft - 1);
        });
      } else {
        _isPushingRingScreen = false;
        _currentlyRingingAlarm = null;
        isAlarmActiveNotifier.value = false;
        if (_activeRingingHardwareId == hardwareId) {
          _activeRingingHardwareId = null;
        }
      }
    }

    tryPush(300);
  }

  /// Schedule a Timekeeper alarm with the system
  Future<bool> scheduleAlarm(
    TimekeeperAlarmModel alarm, {
    bool preservePendingSnooze = false,
  }) async {
    if (!alarm.isEnabled) {
      await cancelAlarm(alarm.id);
      return true;
    }

    final hardwareId = getHardwareId(alarm.id);
    if (preservePendingSnooze) {
      try {
        final existing = await Alarm.getAlarm(hardwareId);
        if (existing != null &&
            existing.dateTime.isAfter(DateTime.now()) &&
            (existing.payload?.contains('"is_snoozed":true') ?? false)) {
          return true;
        }
      } catch (_) {}
    }

    final targetDateTime = alarm.getNextTriggerDateTime();
    _recentlyDismissedAtById.remove(hardwareId);

    final payload = jsonEncode({
      'module': _moduleTag,
      'alarm_id': alarm.id,
      'challenge': alarm.challengeType.key,
      'is_snoozed': false,
    });

    final soundPath = CustomAudioStorage.resolvePlayablePath(alarm.soundPath);

    final volumeSettings = alarm.gradualRampSeconds > 0
        ? VolumeSettings.fade(
            volume: alarm.volume.clamp(0.05, 1.0),
            fadeDuration: Duration(seconds: alarm.gradualRampSeconds),
          )
        : VolumeSettings.fixed(volume: alarm.volume.clamp(0.05, 1.0));

    final settings = AlarmSettings(
      id: hardwareId,
      dateTime: targetDateTime,
      assetAudioPath: soundPath,
      loopAudio: true,
      vibrate: alarm.vibrate,
      androidFullScreenIntent: true,
      volumeSettings: volumeSettings,
      notificationSettings: NotificationSettings(
        title: 'Alarm • ${alarm.formattedTime}',
        body: alarm.label.isNotEmpty ? alarm.label : 'Time to wake up!',
        stopButton: 'Dismiss',
        icon: 'ic_notification',
      ),
      payload: payload,
    );

    try {
      return await Alarm.set(alarmSettings: settings);
    } catch (_) {
      return false;
    }
  }

  /// Cancel an alarm
  Future<bool> cancelAlarm(int alarmId) async {
    final hardwareId = getHardwareId(alarmId);
    try {
      return await Alarm.stop(hardwareId);
    } catch (_) {
      return false;
    }
  }

  /// Dismiss an active ringing alarm
  Future<void> dismissRingingAlarm(TimekeeperAlarmModel alarm) async {
    final hardwareId = getHardwareId(alarm.id);
    _recentlyDismissedAtById[hardwareId] = DateTime.now();
    _activeRingingHardwareId = null;
    _activeRingSeenInAlarmSet = false;
    _isPushingRingScreen = false;
    _inFlightHardwareIds.remove(hardwareId);
    try {
      await Alarm.stop(hardwareId);
    } catch (_) {}

    await TimekeeperAudioService.instance.stopAlarmFallback();
    _currentlyRingingAlarm = null;
    isAlarmActiveNotifier.value = false;
    await setLockscreenVisibility(false);

    _removeRingRoute();

    await _updateStorageAfterDismiss(alarm);
    _alarmsChangedController.add(null);
  }

  Future<void> _updateStorageAfterDismiss(TimekeeperAlarmModel alarm) async {
    final allAlarms = await TimekeeperStorageService.instance.loadAlarms();
    final index = allAlarms.indexWhere((a) => a.id == alarm.id);
    if (index != -1) {
      if (alarm.repeatDays.isNotEmpty) {
        // Recurring alarm: Reset snooze count and schedule next recurrence
        final updated = allAlarms[index].copyWith(snoozeCount: 0);
        allAlarms[index] = updated;
        await TimekeeperStorageService.instance.saveAlarms(allAlarms);
        await scheduleAlarm(updated);
      } else {
        // One-time alarm: Turn off toggle
        final updated = allAlarms[index].copyWith(
          isEnabled: false,
          snoozeCount: 0,
        );
        allAlarms[index] = updated;
        await TimekeeperStorageService.instance.saveAlarms(allAlarms);
      }
    }
  }

  /// Snooze an active ringing alarm
  Future<bool> snoozeAlarm(TimekeeperAlarmModel alarm) async {
    final hardwareId = getHardwareId(alarm.id);
    _recentlyDismissedAtById[hardwareId] = DateTime.now();
    _activeRingingHardwareId = null;
    _activeRingSeenInAlarmSet = false;
    _isPushingRingScreen = false;
    _inFlightHardwareIds.remove(hardwareId);
    try {
      await Alarm.stop(hardwareId);
    } catch (_) {}

    await TimekeeperAudioService.instance.stopAlarmFallback();
    _currentlyRingingAlarm = null;
    isAlarmActiveNotifier.value = false;
    await setLockscreenVisibility(false);

    _removeRingRoute();

    final nextSnoozeCount = alarm.snoozeCount + 1;
    final snoozeDateTime = DateTime.now().add(
      Duration(minutes: alarm.snoozeDurationMinutes),
    );

    final payload = jsonEncode({
      'module': _moduleTag,
      'alarm_id': alarm.id,
      'challenge': alarm.challengeType.key,
      'is_snoozed': true,
      'snooze_count': nextSnoozeCount,
    });

    final soundPath = CustomAudioStorage.resolvePlayablePath(alarm.soundPath);

    final volumeSettings = alarm.gradualRampSeconds > 0
        ? VolumeSettings.fade(
            volume: alarm.volume.clamp(0.05, 1.0),
            fadeDuration: Duration(seconds: alarm.gradualRampSeconds),
          )
        : VolumeSettings.fixed(volume: alarm.volume.clamp(0.05, 1.0));

    final settings = AlarmSettings(
      id: hardwareId,
      dateTime: snoozeDateTime,
      assetAudioPath: soundPath,
      loopAudio: true,
      vibrate: alarm.vibrate,
      androidFullScreenIntent: true,
      volumeSettings: volumeSettings,
      notificationSettings: NotificationSettings(
        title: 'Snoozed Alarm ($nextSnoozeCount)',
        body: alarm.label.isNotEmpty ? alarm.label : 'Wake up soon!',
        stopButton: 'Dismiss',
        icon: 'ic_notification',
      ),
      payload: payload,
    );

    // Update snooze count in storage
    final allAlarms = await TimekeeperStorageService.instance.loadAlarms();
    final index = allAlarms.indexWhere((a) => a.id == alarm.id);
    if (index != -1) {
      allAlarms[index] = allAlarms[index].copyWith(
        snoozeCount: nextSnoozeCount,
      );
      await TimekeeperStorageService.instance.saveAlarms(allAlarms);
    }

    // Remove dismiss cooldown before scheduling the new snooze trigger so
    // it is guaranteed to ring even on rapid 1-minute snoozes or tests.
    _recentlyDismissedAtById.remove(hardwareId);
    _alarmsChangedController.add(null);

    try {
      return await Alarm.set(alarmSettings: settings);
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _ringSubscription?.cancel();
    _ringingSetSubscription?.cancel();
    _alarmEventSubscription?.cancel();
    _ringingController.close();
    _alarmsChangedController.close();
    isAlarmActiveNotifier.dispose();
  }
}
