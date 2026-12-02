import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:alarm/alarm.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/timekeeper_alarm_model.dart';
import '../screens/timekeeper_ring_screen.dart';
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

  StreamSubscription<AlarmSettings>? _ringSubscription;
  final _ringingController = StreamController<TimekeeperAlarmModel>.broadcast();

  Stream<TimekeeperAlarmModel> get ringingStream => _ringingController.stream;

  bool _isInitialized = false;
  bool _isShowingRingScreen = false;
  bool _isPushingRingScreen = false;
  int? _activeRingingHardwareId;
  final Set<int> _inFlightHardwareIds = <int>{};
  final Set<int> _recentlyDismissedHardwareIds = <int>{};
  TimekeeperAlarmModel? _currentlyRingingAlarm;

  bool get isShowingRingScreen => _isShowingRingScreen;
  TimekeeperAlarmModel? get currentlyRingingAlarm => _currentlyRingingAlarm;

  /// Map an alarm model ID to an isolated hardware alarm ID (500000 - 899999)
  int getHardwareId(int alarmId) {
    return _baseHardwareIdOffset + (alarmId.abs() % 399999);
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

  /// Initialize hardware alarm listener for Timekeeper
  Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    try {
      await Alarm.init();
    } catch (_) {}

    _ringSubscription?.cancel();
    // ignore: deprecated_member_use
    _ringSubscription = Alarm.ringStream.stream.listen((alarmSettings) async {
      await presentRingingAlarmFromSettings(alarmSettings);
    });

    // Check if any Timekeeper alarm is already ringing on cold launch
    try {
      final activeAlarms = await Alarm.getAlarms();
      for (final a in activeAlarms) {
        if (await Alarm.isRinging(a.id)) {
          final isTimekeeper =
              (a.id >= _baseHardwareIdOffset && a.id < 900000) ||
              (a.payload?.contains('"module":"$_moduleTag"') ?? false) ||
              (a.payload?.contains('"module": "$_moduleTag"') ?? false);

          if (isTimekeeper) {
            logI(
              '⏰ TimekeeperAlarmService: Found active ringing alarm ${a.id} on startup',
            );
            await presentRingingAlarmFromSettings(a);
            break;
          }
        }
      }
    } catch (_) {}
  }

  /// Present ringing alarm screen globally across the entire app
  Future<void> presentRingingAlarmFromSettings(
    AlarmSettings alarmSettings,
  ) async {
    // STRICT FILTER: Only handle alarms created by Timekeeper
    final bool isTimekeeper =
        (alarmSettings.id >= _baseHardwareIdOffset &&
            alarmSettings.id < 900000) ||
        (alarmSettings.payload?.contains('"module":"$_moduleTag"') ?? false) ||
        (alarmSettings.payload?.contains('"module": "$_moduleTag"') ?? false);

    if (!isTimekeeper) return;

    final hardwareId = alarmSettings.id;
    if (_recentlyDismissedHardwareIds.contains(hardwareId)) {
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
      if (_recentlyDismissedHardwareIds.contains(hardwareId) ||
          _isShowingRingScreen ||
          _isPushingRingScreen) {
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
      _currentlyRingingAlarm = alarm;
      _ringingController.add(alarm);

      // Aggressively request native Android layer to wake the screen and pop over lockscreen once
      bringAppToForeground().ignore();

      // Push full screen route
      _pushRingScreen(alarm, hardwareId);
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
      if (_currentlyRingingAlarm == null ||
          _recentlyDismissedHardwareIds.contains(hardwareId)) {
        _isPushingRingScreen = false;
        if (_activeRingingHardwareId == hardwareId) {
          _activeRingingHardwareId = null;
        }
        return;
      }

      final context =
          AppRoutes.router.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        _isPushingRingScreen = false;
        _isShowingRingScreen = true;

        logI('⏰ Pushing TimekeeperRingScreen full screen over root navigator');
        Navigator.of(context, rootNavigator: true)
            .push(
              PageRouteBuilder(
                pageBuilder: (ctx, anim, secAnim) => TimekeeperRingScreen(
                  alarm: alarm,
                  onDismiss: () => dismissRingingAlarm(alarm),
                  onSnooze: () => snoozeAlarm(alarm),
                ),
                transitionDuration: Duration.zero,
                reverseTransitionDuration: const Duration(milliseconds: 150),
              ),
            )
            .then((_) {
              _isShowingRingScreen = false;
              _isPushingRingScreen = false;
              if (_activeRingingHardwareId == hardwareId) {
                _activeRingingHardwareId = null;
              }
            });
      } else if (attemptsLeft > 0) {
        Future.delayed(const Duration(milliseconds: 25), () {
          tryPush(attemptsLeft - 1);
        });
      } else {
        _isPushingRingScreen = false;
        if (_activeRingingHardwareId == hardwareId) {
          _activeRingingHardwareId = null;
        }
      }
    }

    tryPush(300);
  }

  /// Schedule a Timekeeper alarm with the system
  Future<bool> scheduleAlarm(TimekeeperAlarmModel alarm) async {
    if (!alarm.isEnabled) {
      await cancelAlarm(alarm.id);
      return true;
    }

    final targetDateTime = alarm.getNextTriggerDateTime();
    final hardwareId = getHardwareId(alarm.id);
    _recentlyDismissedHardwareIds.remove(hardwareId);

    final payload = jsonEncode({
      'module': _moduleTag,
      'alarm_id': alarm.id,
      'challenge': alarm.challengeType.key,
      'is_snoozed': false,
    });

    final soundPath = alarm.soundPath.trim().isNotEmpty
        ? alarm.soundPath.trim()
        : 'assets/sounds/alarm_default.mp3';

    final volumeSettings = alarm.gradualRampSeconds > 0
        ? VolumeSettings.fade(
            volume: alarm.volume.clamp(0.1, 1.0),
            fadeDuration: Duration(seconds: alarm.gradualRampSeconds),
          )
        : VolumeSettings.fixed(volume: alarm.volume.clamp(0.1, 1.0));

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
    _recentlyDismissedHardwareIds.add(hardwareId);
    _activeRingingHardwareId = null;
    _isPushingRingScreen = false;
    _inFlightHardwareIds.remove(hardwareId);
    try {
      await Alarm.stop(hardwareId);
    } catch (_) {}

    await TimekeeperAudioService.instance.stopAlarmFallback();
    _currentlyRingingAlarm = null;

    final navState = AppRoutes.router.routerDelegate.navigatorKey.currentState;
    if (navState != null && navState.canPop()) {
      navState.pop();
    }
    _isShowingRingScreen = false;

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
    _recentlyDismissedHardwareIds.add(hardwareId);
    _activeRingingHardwareId = null;
    _isPushingRingScreen = false;
    _inFlightHardwareIds.remove(hardwareId);
    try {
      await Alarm.stop(hardwareId);
    } catch (_) {}

    await TimekeeperAudioService.instance.stopAlarmFallback();
    _currentlyRingingAlarm = null;

    final navState = AppRoutes.router.routerDelegate.navigatorKey.currentState;
    if (navState != null && navState.canPop()) {
      navState.pop();
    }
    _isShowingRingScreen = false;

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

    final soundPath = alarm.soundPath.trim().isNotEmpty
        ? alarm.soundPath.trim()
        : 'assets/sounds/alarm_default.mp3';

    final volumeSettings = alarm.gradualRampSeconds > 0
        ? VolumeSettings.fade(
            volume: alarm.volume.clamp(0.1, 1.0),
            fadeDuration: Duration(seconds: alarm.gradualRampSeconds),
          )
        : VolumeSettings.fixed(volume: alarm.volume.clamp(0.1, 1.0));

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

    try {
      return await Alarm.set(alarmSettings: settings);
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _ringSubscription?.cancel();
    _ringingController.close();
  }
}
