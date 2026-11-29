import 'dart:async';
import 'dart:convert';
import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/notifiations_alarm/alarm_screen.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/notifications/presentation/repository/notification_repository.dart';
import 'package:time_chart/Authentication/widgets/auth_navigation_helper.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';

class AlarmManagerService {
  static bool _isShowingAlarm = false;
  static AlarmSettings? _pendingAlarmSettings;
  static StreamSubscription<AlarmSettings>? _ringSubscription;
  static final Set<int> _dismissedAlarmIds = <int>{};
  static final ValueNotifier<bool> isAlarmActiveNotifier = ValueNotifier<bool>(
    false,
  );

  static bool get isShowingAlarm => _isShowingAlarm;
  static AlarmSettings? get pendingAlarmSettings => _pendingAlarmSettings;

  static void markAlarmDismissed(int id) {
    _dismissedAlarmIds.add(id);
    if (_pendingAlarmSettings?.id == id) {
      _pendingAlarmSettings = null;
    }
    if (_pendingAlarmSettings == null && !_isShowingAlarm) {
      isAlarmActiveNotifier.value = false;
    }
  }

  static const MethodChannel _permissionChannel = MethodChannel(
    'com.timechart.app/alarm_permissions',
  );

  /// Checks if full-screen intent permission is granted on Android 14+ (API 34+)
  static Future<bool> canUseFullScreenIntent() async {
    try {
      final bool? allowed = await _permissionChannel.invokeMethod<bool>(
        'canUseFullScreenIntent',
      );
      return allowed ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the system settings screen for USE_FULL_SCREEN_INTENT on Android 14+
  static Future<bool> openFullScreenIntentSettings() async {
    try {
      final bool? opened = await _permissionChannel.invokeMethod<bool>(
        'openFullScreenIntentSettings',
      );
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Checks if overlay permission ("Display over other apps") is granted
  static Future<bool> canDrawOverlays() async {
    try {
      final bool? allowed = await _permissionChannel.invokeMethod<bool>(
        'canDrawOverlays',
      );
      return allowed ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system settings screen for "Display over other apps"
  static Future<bool> openOverlaySettings() async {
    try {
      final bool? opened = await _permissionChannel.invokeMethod<bool>(
        'openOverlaySettings',
      );
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Requests the native Android layer to bring MainActivity to the foreground over lockscreen/other apps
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

  static Future<void> init() async {
    await Alarm.init();

    await _ringSubscription?.cancel();
    // ignore: deprecated_member_use
    _ringSubscription = Alarm.ringStream.stream.listen((alarmSettings) {
      _presentAlarmScreen(alarmSettings);
    });

    try {
      final canFullScreen = await canUseFullScreenIntent();
      if (!canFullScreen) {
        logW(
          '⚠️ Full screen intent permission is not granted on this device (Android 14+). '
          'Full-screen alarm screens may be suppressed to heads-up notifications unless granted.',
        );
      }
    } catch (_) {}

    // Check if any alarm is already ringing on startup/cold launch
    checkAndPresentActiveAlarm();
  }

  static Future<void> _presentAlarmScreen(AlarmSettings alarmSettings) async {
    // 0. TIMEKEEPER ALARMS DELEGATION:
    // If this alarm was created by the Timekeeper module, immediately delegate to TimekeeperAlarmService
    // and do NOT stop, dismiss, or suppress it here!
    final bool isTimekeeper =
        (alarmSettings.id >= 500000 && alarmSettings.id < 900000) ||
        (alarmSettings.payload?.contains('"module":"timekeeper"') ?? false) ||
        (alarmSettings.payload?.contains('"module": "timekeeper"') ?? false);

    if (isTimekeeper) {
      logI(
        '⏰ AlarmManagerService: Timekeeper alarm ${alarmSettings.id} detected; delegating to TimekeeperAlarmService.',
      );
      TimekeeperAlarmService.instance.presentRingingAlarmFromSettings(
        alarmSettings,
      );
      return;
    }

    if (_dismissedAlarmIds.contains(alarmSettings.id)) {
      logI(
        '🛑 AlarmScreen suppressed: alarm ${alarmSettings.id} was already dismissed.',
      );
      try {
        Alarm.stop(alarmSettings.id);
      } catch (_) {}
      return;
    }

    // Check in-memory active or offline cached session
    var currentUserId =
        AuthNavigationHelper.activeUserIdOrCached ??
        Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId == null || currentUserId.isEmpty) {
      final cached = await AuthNavigationHelper.getCachedLoginState();
      currentUserId = cached?['uid'];
      if (currentUserId == null || currentUserId.isEmpty) {
        logI('🛑 AlarmScreen presentation suppressed: user is logged out.');
        try {
          Alarm.stop(alarmSettings.id);
        } catch (_) {}
        return;
      }
    }

    String typeValue = '';
    String? alarmUserId;
    if (alarmSettings.payload != null && alarmSettings.payload!.isNotEmpty) {
      try {
        final decoded = jsonDecode(alarmSettings.payload!);
        if (decoded is Map<String, dynamic>) {
          typeValue = (decoded['type'] ?? '').toString();
          alarmUserId = (decoded['userId'] ?? decoded['user_id'])?.toString();
        }
      } catch (_) {}
    }

    if (alarmUserId != null &&
        alarmUserId.isNotEmpty &&
        alarmUserId != currentUserId) {
      logI(
        '🛑 AlarmScreen presentation suppressed: alarm belongs to user $alarmUserId, active user is $currentUserId.',
      );
      try {
        Alarm.stop(alarmSettings.id);
      } catch (_) {}
      return;
    }

    final bool isPomodoro =
        typeValue == 'pomodoro' ||
        (alarmSettings.payload?.contains('"type":"pomodoro"') ?? false);

    // ────────────────────────────────────────────────────────────
    // 1. ISOLATED PATH FOR POMODORO ALARMS
    // Pomodoro is a standalone user-initiated focus timer alarm.
    // It is 100% separate from notification alarms:
    // - Does NOT check or depend on notification settings/modules
    // - Does NOT save to notification inbox
    // - Does NOT alter notification fallback behaviors
    // ────────────────────────────────────────────────────────────
    if (isPomodoro) {
      _pendingAlarmSettings = alarmSettings;
      isAlarmActiveNotifier.value = true;
      bringAppToForeground().catchError((e) {
        logW('⚠️ bringAppToForeground failed for pomodoro alarm: $e');
        return false;
      });
      if (!_isShowingAlarm) {
        _pushAlarmScreen(isPomodoro: true, typeValue: typeValue);
      }
      return;
    }

    // ────────────────────────────────────────────────────────────
    // 2. ISOLATED PATH FOR NOTIFICATION ALARMS (Day Tasks, Goals, etc.)
    // ────────────────────────────────────────────────────────────
    // ⭐ CRITICAL: Always ensure SettingsProvider is initialized before checking useAlarm!
    // Otherwise it defaults to useAlarm=false on background launch and falsely kills the alarm.
    if (!SettingsProvider().isInitialized) {
      await SettingsProvider().initialize();
    }
    final settings = SettingsProvider().notifications;
    final isEnabled = settings.enabled;
    final useAlarmGlobal = settings.useAlarm;

    final module = AlarmController.getModuleForType(typeValue);
    final isCoreModule = AlarmController.coreOfflineModules.contains(module);
    final isModuleEnabled = settings.alarmModules.contains(module);

    final bool inQuietHours = SettingsProvider().isInQuietHours;
    final bool shouldShowAlarm =
        isEnabled &&
        !inQuietHours &&
        useAlarmGlobal &&
        isCoreModule &&
        isModuleEnabled;

    if (!shouldShowAlarm) {
      logI(
        '🛑 AlarmScreen presentation suppressed: '
        'useAlarm is false, quiet hours active, or module not enabled '
        '(module: $module, globalAlarm: $useAlarmGlobal, moduleEnabled: $isModuleEnabled, quietHours: $inQuietHours).',
      );
      try {
        Alarm.stop(alarmSettings.id);
      } catch (_) {}

      if (isEnabled && !inQuietHours) {
        _showFallbackStandardNotification(alarmSettings, typeValue);
      }
      return;
    }

    _saveTriggeredAlarmToInbox(alarmSettings, typeValue);
    _pendingAlarmSettings = alarmSettings;
    isAlarmActiveNotifier.value = true;

    // Aggressively request native Android to bring MainActivity to foreground over lockscreen/other apps
    bringAppToForeground().catchError((e) {
      logW('⚠️ bringAppToForeground failed: $e');
      return false;
    });

    if (_isShowingAlarm) return;
    _pushAlarmScreen(isPomodoro: false, typeValue: typeValue);
  }

  static void _pushAlarmScreen({
    required bool isPomodoro,
    required String typeValue,
  }) {
    void tryPush(int attemptsLeft) {
      if (_pendingAlarmSettings == null) {
        if (!_isShowingAlarm) {
          isAlarmActiveNotifier.value = false;
        }
        return;
      }
      final context =
          AppRoutes.router.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        _isShowingAlarm = true;
        isAlarmActiveNotifier.value = true;
        bringAppToForeground().catchError((e) {
          logW('⚠️ bringAppToForeground failed during push: $e');
          return false;
        });
        final targetAlarm = _pendingAlarmSettings!;
        _pendingAlarmSettings = null;

        final Widget destinationScreen = AlarmScreen(
          alarmSettings: targetAlarm,
        );

        Navigator.of(context, rootNavigator: true)
            .push(
              PageRouteBuilder(
                pageBuilder: (context, animation, secondaryAnimation) =>
                    destinationScreen,
                transitionDuration: Duration.zero,
                reverseTransitionDuration: const Duration(milliseconds: 150),
              ),
            )
            .then((_) {
              _isShowingAlarm = false;
              if (_pendingAlarmSettings != null &&
                  !_dismissedAlarmIds.contains(_pendingAlarmSettings!.id)) {
                _presentAlarmScreen(_pendingAlarmSettings!);
              } else {
                isAlarmActiveNotifier.value = false;
              }
            });
      } else if (attemptsLeft > 0) {
        // High-frequency polling (25ms) so AlarmScreen shows up instantaneously as soon as UI is mounted
        Future.delayed(const Duration(milliseconds: 25), () {
          tryPush(attemptsLeft - 1);
        });
      } else {
        if (!_isShowingAlarm && _pendingAlarmSettings == null) {
          isAlarmActiveNotifier.value = false;
        }
      }
    }

    // Extended polling window (300 * 25ms = 7.5s) to allow cold-start / unlock lifecycle to mount route
    tryPush(300);
  }

  static Future<void> checkAndPresentActiveAlarm() async {
    try {
      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      var currentUserId =
          AuthNavigationHelper.activeUserIdOrCached ??
          Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) {
        final cached = await AuthNavigationHelper.getCachedLoginState();
        currentUserId = cached?['uid'];
      }
      final alarms = await Alarm.getAlarms();
      if (currentUserId == null || currentUserId.isEmpty) {
        for (final alarm in alarms) {
          final bool isTimekeeper =
              (alarm.id >= 500000 && alarm.id < 900000) ||
              (alarm.payload?.contains('"module":"timekeeper"') ?? false) ||
              (alarm.payload?.contains('"module": "timekeeper"') ?? false);
          if (isTimekeeper) continue;
          try {
            await Alarm.stop(alarm.id);
          } catch (_) {}
        }
        return;
      }

      for (final alarm in alarms) {
        if (_dismissedAlarmIds.contains(alarm.id)) continue;
        if (await Alarm.isRinging(alarm.id)) {
          final bool isTimekeeper =
              (alarm.id >= 500000 && alarm.id < 900000) ||
              (alarm.payload?.contains('"module":"timekeeper"') ?? false) ||
              (alarm.payload?.contains('"module": "timekeeper"') ?? false);

          if (isTimekeeper) {
            TimekeeperAlarmService.instance.presentRingingAlarmFromSettings(
              alarm,
            );
            break;
          }

          final settings = SettingsProvider().notifications;
          String typeValue = '';
          String? alarmUserId;
          if (alarm.payload != null && alarm.payload!.isNotEmpty) {
            try {
              final decoded = jsonDecode(alarm.payload!);
              if (decoded is Map<String, dynamic>) {
                typeValue = (decoded['type'] ?? '').toString();
                alarmUserId = (decoded['userId'] ?? decoded['user_id'])
                    ?.toString();
              }
            } catch (_) {}
          }

          if (alarmUserId != null &&
              alarmUserId.isNotEmpty &&
              alarmUserId != currentUserId) {
            logI(
              '🛑 Active ringing alarm suppressed: belongs to user $alarmUserId, active user is $currentUserId',
            );
            await Alarm.stop(alarm.id);
            continue;
          }

          final bool isPomodoro =
              typeValue == 'pomodoro' ||
              (alarm.payload?.contains('"type":"pomodoro"') ?? false);

          if (isPomodoro) {
            _presentAlarmScreen(alarm);
            break;
          }

          final module = AlarmController.getModuleForType(typeValue);
          final isCoreModule = AlarmController.coreOfflineModules.contains(
            module,
          );
          final isModuleEnabled = settings.alarmModules.contains(module);

          final bool inQuietHours = SettingsProvider().isInQuietHours;
          final bool shouldShowAlarm =
              settings.enabled &&
              !inQuietHours &&
              settings.useAlarm &&
              isCoreModule &&
              isModuleEnabled;

          if (!shouldShowAlarm) {
            await Alarm.stop(alarm.id);
            if (settings.enabled && !inQuietHours) {
              await _showFallbackStandardNotification(alarm, typeValue);
            }
          } else {
            _presentAlarmScreen(alarm);
          }
          break;
        }
      }
    } catch (_) {}
  }

  static Future<void> _showFallbackStandardNotification(
    AlarmSettings alarmSettings,
    String typeValue,
  ) async {
    // Timekeeper alarms are dedicated full-screen clock alarms, never send to notification fallback or inbox
    final bool isTimekeeper =
        (alarmSettings.id >= 500000 && alarmSettings.id < 900000) ||
        (alarmSettings.payload?.contains('"module":"timekeeper"') ?? false) ||
        (alarmSettings.payload?.contains('"module": "timekeeper"') ?? false);
    if (isTimekeeper) return;

    try {
      if (!SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      if (!SettingsProvider().notificationsEnabled ||
          SettingsProvider().isInQuietHours) {
        return;
      }
      var currentUserId =
          AuthNavigationHelper.activeUserIdOrCached ??
          Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) {
        final cached = await AuthNavigationHelper.getCachedLoginState();
        currentUserId = cached?['uid'];
      }
      if (currentUserId == null || currentUserId.isEmpty) return;

      if (alarmSettings.payload != null && alarmSettings.payload!.isNotEmpty) {
        try {
          final decoded = jsonDecode(alarmSettings.payload!);
          if (decoded is Map<String, dynamic>) {
            final alarmUserId = (decoded['userId'] ?? decoded['user_id'])
                ?.toString();
            if (alarmUserId != null &&
                alarmUserId.isNotEmpty &&
                alarmUserId != currentUserId) {
              return;
            }
          }
        } catch (_) {}
      }

      final localNotifications = FlutterLocalNotificationsPlugin();
      final title = alarmSettings.notificationSettings.title;
      final body = alarmSettings.notificationSettings.body;

      final settings = SettingsProvider().notifications;
      final playSound = settings.sound;
      final enableVibration = settings.vibration;

      final androidDetails = AndroidNotificationDetails(
        'tasks',
        'Task Reminders',
        channelDescription: 'Standard notifications and task reminders',
        importance: playSound ? Importance.high : Importance.low,
        priority: playSound ? Priority.high : Priority.low,
        playSound: playSound,
        enableVibration: enableVibration,
        tag: typeValue.isNotEmpty ? typeValue : null,
        icon: '@drawable/ic_notification',
      );

      final details = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(presentSound: playSound),
      );

      await localNotifications.show(
        id: alarmSettings.id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: alarmSettings.payload,
      );

      _saveTriggeredAlarmToInbox(alarmSettings, typeValue);
      logI(
        'Fallback standard notification delivered for alarm ${alarmSettings.id}',
      );
    } catch (e) {
      logE('Error showing fallback standard notification: $e');
    }
  }

  /// Stops all registered alarms in the native alarm plugin
  static Future<void> stopAllAlarms() async {
    try {
      await Alarm.stopAll();
      logI('🛑 All alarms stopped in AlarmManagerService');
    } catch (e, stack) {
      logE('❌ Error stopping all alarms', error: e, stackTrace: stack);
    }
  }

  static Future<void> _saveTriggeredAlarmToInbox(
    AlarmSettings alarmSettings,
    String typeValue,
  ) async {
    // Timekeeper alarms should never be stored in the social/notification inbox
    final bool isTimekeeper =
        (alarmSettings.id >= 500000 && alarmSettings.id < 900000) ||
        (alarmSettings.payload?.contains('"module":"timekeeper"') ?? false) ||
        (alarmSettings.payload?.contains('"module": "timekeeper"') ?? false);
    if (isTimekeeper) return;

    try {
      var userId =
          AuthNavigationHelper.activeUserIdOrCached ??
          Supabase.instance.client.auth.currentUser?.id;
      if (userId == null || userId.isEmpty) {
        final cached = await AuthNavigationHelper.getCachedLoginState();
        userId = cached?['uid'];
      }
      if (userId == null || userId.isEmpty) return;

      Map<String, dynamic> payloadMap = {};
      if (alarmSettings.payload != null && alarmSettings.payload!.isNotEmpty) {
        try {
          final decoded = jsonDecode(alarmSettings.payload!);
          if (decoded is Map<String, dynamic>) {
            payloadMap = decoded;
          }
        } catch (_) {}
      }

      final notifTarget = (payloadMap['target_id'] ??
              payloadMap['targetId'] ??
              payloadMap['taskId'] ??
              payloadMap['goal_id'] ??
              payloadMap['bucket_id'] ??
              payloadMap['diary_id'] ??
              '')
          .toString();
      final deterministicInboxId = notifTarget.isNotEmpty
          ? '${typeValue}_$notifTarget'
          : '${typeValue}_${alarmSettings.id}';

      NotificationRepository()
          .saveToInbox(
            userId: userId,
            type: typeValue.isNotEmpty ? typeValue : 'reminder',
            title: alarmSettings.notificationSettings.title,
            body: alarmSettings.notificationSettings.body,
            data: payloadMap,
            id: deterministicInboxId,
          )
          .catchError((e) {
            logW('⚠️ Failed to save alarm notification to inbox: $e');
          });
    } catch (e) {
      logW('⚠️ Error preparing alarm notification inbox write: $e');
    }
  }

  /// Triggers an immediate alarm for online FCM interception of core modules
  static Future<void> triggerImmediateAlarm({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final settings = SettingsProvider().notifications;
    final isTtsMode = (settings.alarmSoundType == 'tts') || settings.useTTS;

    Map<String, dynamic> payloadMap = {};
    if (payload != null && payload.isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map<String, dynamic>) payloadMap = decoded;
      } catch (_) {}
    }
    payloadMap['isTts'] = isTtsMode;
    final finalPayload = jsonEncode(payloadMap);

    String assetAudioPath;
    double volume;

    if (isTtsMode) {
      assetAudioPath = 'assets/sounds/silence.mp3';
      volume = 0.0;
    } else {
      final customPath = settings.customAlarmSound;
      assetAudioPath = customPath.isNotEmpty
          ? customPath
          : 'assets/sounds/gentle_chime.mp3';
      volume = settings.alarmVolume;
    }

    final fireTime = DateTime.now().add(const Duration(seconds: 1));
    _dismissedAlarmIds.remove(id);
    await setAlarm(
      id: id,
      dateTime: fireTime,
      assetAudioPath: assetAudioPath,
      title: title,
      body: body,
      volume: volume,
      payload: finalPayload,
    );

    final immediateAlarm = AlarmSettings(
      id: id,
      dateTime: fireTime,
      assetAudioPath: assetAudioPath,
      loopAudio: true,
      vibrate: true,
      payload: finalPayload,
      androidFullScreenIntent: true,
      volumeSettings: volume == 0.0
          ? VolumeSettings.fixed(volume: 0.0)
          : VolumeSettings.fade(
              volume: volume.clamp(0.0, 1.0),
              fadeDuration: const Duration(seconds: 3),
            ),
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
        icon: 'ic_notification',
      ),
    );

    _presentAlarmScreen(immediateAlarm);
  }

  static Future<bool> setAlarm({
    required int id,
    required DateTime dateTime,
    required String assetAudioPath,
    required String title,
    required String body,
    double volume = 0.8,
    // ⭐ NEW: carries the notification's type/targetId (JSON string) through to
    // the ringing AlarmScreen, so its "Open Screen" button can navigate to the
    // *actual* related screen instead of a hardcoded route.
    String? payload,
  }) async {
    _dismissedAlarmIds.remove(id);
    final alarmSettings = AlarmSettings(
      id: id,
      dateTime: dateTime,
      assetAudioPath: assetAudioPath,
      loopAudio: true,
      vibrate: true,
      payload: payload,
      androidFullScreenIntent: true,
      volumeSettings: volume == 0.0
          ? VolumeSettings.fixed(volume: 0.0)
          : VolumeSettings.fade(
              volume: volume.clamp(0.0, 1.0),
              fadeDuration: const Duration(seconds: 3),
            ),
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
        icon: 'ic_notification',
      ),
    );

    return await Alarm.set(alarmSettings: alarmSettings);
  }

  /// Stops the native alarm ringtone audio without marking the alarm dismissed (e.g. for TTS playback)
  static Future<bool> stopAlarmAudio(int id) async {
    try {
      final activeAlarms = await Alarm.getAlarms();
      if (!activeAlarms.any((a) => a.id == id)) return true;
      return await Alarm.stop(id);
    } catch (_) {
      return true;
    }
  }

  static Future<bool> stopAlarm(int id) async {
    markAlarmDismissed(id);
    try {
      final activeAlarms = await Alarm.getAlarms();
      if (!activeAlarms.any((a) => a.id == id)) return true;
      return await Alarm.stop(id);
    } catch (_) {
      return true;
    }
  }

  static Future<bool> isRinging(int id) async {
    return await Alarm.isRinging(id);
  }

  static Future<bool> hasAlarm() async {
    return await Alarm.hasAlarm();
  }

  static Future<AlarmSettings?> getAlarm(int id) async {
    return await Alarm.getAlarm(id);
  }
}
