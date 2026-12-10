import 'dart:async';
import 'dart:convert';
import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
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
import 'package:time_chart/features/time_promo/Timekeeper/services/custom_audio_storage.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';

class AlarmManagerService {
  static bool _isInitialized = false;
  static Future<void>? _initFuture;
  static Future<void>? _checkActiveAlarmFuture;
  static bool _isShowingAlarm = false;
  static bool _isPushingAlarmScreen = false;
  static int? _activeAlarmId;
  static bool _activeRingSeenInAlarmSet = false;
  static PageRoute<void>? _activeAlarmRoute;
  static int? _audioStoppedForTtsId;
  static AlarmSettings? _pendingAlarmSettings;
  static StreamSubscription<AlarmSettings>? _ringSubscription;
  static StreamSubscription<AlarmSet>? _ringingSetSubscription;
  static final Set<int> _inFlightPresentationIds = <int>{};
  static final Set<int> _dismissedAlarmIds = <int>{};
  static final Map<int, DateTime> _userDismissedAtById = <int, DateTime>{};
  static const Duration _recentUserDismissCooldown = Duration(seconds: 15);
  static const Duration defaultSnoozeDuration = Duration(minutes: 10);
  static final ValueNotifier<bool> isAlarmActiveNotifier = ValueNotifier<bool>(
    false,
  );

  // Overridable seams for deterministic widget/unit testing.
  @visibleForTesting
  static BuildContext? Function()? navigatorContextResolver;
  @visibleForTesting
  static Widget Function(AlarmSettings)? alarmScreenBuilder;
  @visibleForTesting
  static Future<bool> Function(int id)? alarmStopHandler;
  @visibleForTesting
  static Future<List<AlarmSettings>> Function()? getAlarmsHandler;
  @visibleForTesting
  static Future<bool> Function(int id)? isRingingHandler;
  @visibleForTesting
  static Future<bool> Function(AlarmSettings settings)? setAlarmHandler;
  @visibleForTesting
  static Future<bool> Function()? bringToForegroundHandler;
  @visibleForTesting
  static Future<String?> Function()? currentUserIdResolver;
  @visibleForTesting
  static Future<bool> Function(String typeValue)? shouldShowAlarmOverride;
  @visibleForTesting
  static Future<void> Function(AlarmSettings settings, String typeValue)?
  inboxRecorderForTesting;

  static bool get isShowingAlarm => _isShowingAlarm;
  static bool get isPushingAlarmScreen => _isPushingAlarmScreen;
  static int? get activeAlarmId => _activeAlarmId;
  static AlarmSettings? get pendingAlarmSettings => _pendingAlarmSettings;

  static BuildContext? _resolveNavigatorContext() {
    if (navigatorContextResolver != null) {
      return navigatorContextResolver!();
    }
    return AppRoutes.router.routerDelegate.navigatorKey.currentContext;
  }

  static bool get hasCustomStopHandler => alarmStopHandler != null;

  static Future<bool> _stopNativeAlarm(int id) async {
    if (alarmStopHandler != null) {
      return await alarmStopHandler!(id);
    }
    return await Alarm.stop(id);
  }

  static Future<List<AlarmSettings>> _getSavedAlarms() async {
    if (getAlarmsHandler != null) {
      return await getAlarmsHandler!();
    }
    return await Alarm.getAlarms();
  }

  static Future<bool> _checkAlarmRinging(int id) async {
    if (isRingingHandler != null) {
      return await isRingingHandler!(id);
    }
    return await Alarm.isRinging(id);
  }

  static bool _isWithinRecentUserDismissCooldown(int id) {
    final dismissedAt = _userDismissedAtById[id];
    if (dismissedAt == null) return false;
    final age = DateTime.now().difference(dismissedAt);
    if (age < Duration.zero || age > _recentUserDismissCooldown) {
      _userDismissedAtById.remove(id);
      return false;
    }
    return true;
  }

  static void markAlarmDismissed(int id, {bool fromUser = false}) {
    _dismissedAlarmIds.add(id);
    if (fromUser) {
      _userDismissedAtById[id] = DateTime.now();
    }
    _inFlightPresentationIds.remove(id);
    if (_pendingAlarmSettings?.id == id) {
      _pendingAlarmSettings = null;
    }
    if (_activeAlarmId == id) {
      _activeAlarmId = null;
      _activeRingSeenInAlarmSet = false;
      _isPushingAlarmScreen = false;
    }
    if (_pendingAlarmSettings == null &&
        !_isShowingAlarm &&
        !_isPushingAlarmScreen) {
      isAlarmActiveNotifier.value = false;
      if (!TimekeeperAlarmService.instance.isAlarmBusy) {
        setLockscreenVisibility(false).ignore();
      }
    }
  }

  @visibleForTesting
  static Future<void> presentAlarmForTesting(AlarmSettings alarmSettings) =>
      _presentAlarmScreen(alarmSettings);

  @visibleForTesting
  static void resetForTesting() {
    _isInitialized = false;
    _initFuture = null;
    _checkActiveAlarmFuture = null;
    _isShowingAlarm = false;
    _isPushingAlarmScreen = false;
    _activeAlarmId = null;
    _activeRingSeenInAlarmSet = false;
    _activeAlarmRoute = null;
    _audioStoppedForTtsId = null;
    _pendingAlarmSettings = null;
    _inFlightPresentationIds.clear();
    _dismissedAlarmIds.clear();
    _userDismissedAtById.clear();
    _ringSubscription?.cancel();
    _ringSubscription = null;
    _ringingSetSubscription?.cancel();
    _ringingSetSubscription = null;
    isAlarmActiveNotifier.value = false;
    navigatorContextResolver = null;
    alarmScreenBuilder = null;
    alarmStopHandler = null;
    getAlarmsHandler = null;
    isRingingHandler = null;
    setAlarmHandler = null;
    bringToForegroundHandler = null;
    currentUserIdResolver = null;
    shouldShowAlarmOverride = null;
    inboxRecorderForTesting = null;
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

  /// Toggles show-over-lockscreen flags cleanly on Android MainActivity.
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

  /// Requests the native Android layer to bring MainActivity to the foreground over lockscreen/other apps
  static Future<bool> bringAppToForeground() async {
    try {
      if (bringToForegroundHandler != null) {
        return await bringToForegroundHandler!();
      }
      final bool? success = await _permissionChannel.invokeMethod<bool>(
        'bringAppToForeground',
      );
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> init({bool forceReinit = false}) async {
    if (_isInitialized && !forceReinit && _ringSubscription != null) {
      return;
    }
    if (_initFuture != null) {
      return await _initFuture!;
    }

    final completer = Completer<void>();
    _initFuture = completer.future;

    try {
      await Alarm.init();

      await _ringSubscription?.cancel();
      // ignore: deprecated_member_use
      _ringSubscription = Alarm.ringStream.stream.listen((alarmSettings) {
        _presentAlarmScreen(alarmSettings);
      });

      await _ringingSetSubscription?.cancel();
      _ringingSetSubscription = Alarm.ringing.listen((ringingSet) {
        _syncWithRingingSet(ringingSet);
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

      _isInitialized = true;

      // Check if any alarm is already ringing on startup/cold launch
      await checkAndPresentActiveAlarm();
      if (!completer.isCompleted) completer.complete();
    } catch (e, s) {
      if (!completer.isCompleted) completer.completeError(e, s);
      rethrow;
    } finally {
      _initFuture = null;
    }
  }

  static Future<String?> _resolveCurrentUserId() async {
    if (currentUserIdResolver != null) {
      return await currentUserIdResolver!();
    }
    var currentUserId =
        AuthNavigationHelper.activeUserIdOrCached ??
        Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId == null || currentUserId.isEmpty) {
      final cached = await AuthNavigationHelper.getCachedLoginState();
      currentUserId = cached?['uid'];
    }
    return currentUserId;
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

    // Check auth only after routing Timekeeper and parsing payload so
    // standalone user-initiated Pomodoro alarms are never dropped if cached auth
    // is still hydrating during cold start.
    final int alarmId = alarmSettings.id;

    if (_dismissedAlarmIds.contains(alarmId)) {
      logI(
        '🛑 AlarmScreen suppressed: alarm $alarmId was already dismissed.',
      );
      try {
        _stopNativeAlarm(alarmId).ignore();
      } catch (_) {}
      return;
    }

    if (_activeAlarmId == alarmId ||
        _inFlightPresentationIds.contains(alarmId) ||
        _pendingAlarmSettings?.id == alarmId) {
      logI(
        '🛑 AlarmScreen suppressed: alarm $alarmId is already active, queued, or being presented.',
      );
      return;
    }

    _inFlightPresentationIds.add(alarmId);

    try {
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

      final bool isPomodoro =
          typeValue == 'pomodoro' ||
          (alarmSettings.payload?.contains('"type":"pomodoro"') ?? false);

      // Check in-memory active or offline cached session
      final currentUserId = await _resolveCurrentUserId();
      if (_dismissedAlarmIds.contains(alarmId)) {
        try {
          _stopNativeAlarm(alarmId).ignore();
        } catch (_) {}
        return;
      }
      if (!isPomodoro && (currentUserId == null || currentUserId.isEmpty)) {
        logI('🛑 AlarmScreen presentation suppressed: user is logged out.');
        try {
          _stopNativeAlarm(alarmId).ignore();
        } catch (_) {}
        return;
      }

      if (alarmUserId != null &&
          alarmUserId.isNotEmpty &&
          currentUserId != null &&
          currentUserId.isNotEmpty &&
          alarmUserId != currentUserId) {
        logI(
          '🛑 AlarmScreen presentation suppressed: alarm belongs to user $alarmUserId, active user is $currentUserId.',
        );
        try {
          _stopNativeAlarm(alarmId).ignore();
        } catch (_) {}
        return;
      }

      // ────────────────────────────────────────────────────────────
      // 1. ISOLATED PATH FOR POMODORO ALARMS
      // Pomodoro is a standalone user-initiated focus timer alarm.
      // It is 100% separate from notification alarms:
      // - Does NOT check or depend on notification settings/modules
      // - Does NOT save to notification inbox
      // - Does NOT alter notification fallback behaviors
      // ────────────────────────────────────────────────────────────
      if (isPomodoro) {
        if (_dismissedAlarmIds.contains(alarmId) ||
            _activeAlarmId == alarmId ||
            _pendingAlarmSettings?.id == alarmId) {
          return;
        }
        if (_isShowingAlarm || _isPushingAlarmScreen || _activeAlarmId != null) {
          _pendingAlarmSettings = alarmSettings;
          isAlarmActiveNotifier.value = true;
          return;
        }
        _activeAlarmId = alarmId;
        _isPushingAlarmScreen = true;
        try {
          _activeRingSeenInAlarmSet = Alarm.ringing.value.containsId(alarmId);
        } catch (_) {
          _activeRingSeenInAlarmSet = false;
        }
        isAlarmActiveNotifier.value = true;
        setLockscreenVisibility(true).ignore();
        bringAppToForeground().catchError((e) {
          logW('⚠️ bringAppToForeground failed for pomodoro alarm: $e');
          return false;
        });
        _pushAlarmScreen(alarmSettings);
        return;
      }

      // ────────────────────────────────────────────────────────────
      // 2. ISOLATED PATH FOR NOTIFICATION ALARMS (Day Tasks, Goals, etc.)
      // ────────────────────────────────────────────────────────────
      bool shouldShowAlarm;
      if (shouldShowAlarmOverride != null) {
        shouldShowAlarm = await shouldShowAlarmOverride!(typeValue);
      } else {
        // ⭐ CRITICAL: Always ensure SettingsProvider is initialized before checking useAlarm!
        // Otherwise it defaults to useAlarm=false on background launch and falsely kills the alarm.
        if (!SettingsProvider().isInitialized) {
          await SettingsProvider().initialize();
        }
        final settings = SettingsProvider().notifications;
        final isEnabled = settings.enabled;
        final useAlarmGlobal = settings.useAlarm;

        final module = AlarmController.getModuleForType(typeValue);
        final isCoreModule = AlarmController.coreOfflineModules.contains(
          module,
        );
        final isModuleEnabled = settings.alarmModules.contains(module);

        final bool inQuietHours = SettingsProvider().isInQuietHours;
        shouldShowAlarm =
            isEnabled &&
            !inQuietHours &&
            useAlarmGlobal &&
            isCoreModule &&
            isModuleEnabled;
      }

      // Re-check after async awaits in case user dismissed/opened this alarm while awaiting.
      if (_dismissedAlarmIds.contains(alarmId)) {
        logI(
          '🛑 AlarmScreen suppressed after await: alarm $alarmId was already dismissed.',
        );
        try {
          _stopNativeAlarm(alarmId).ignore();
        } catch (_) {}
        return;
      }
      if (_activeAlarmId == alarmId || _pendingAlarmSettings?.id == alarmId) {
        return;
      }

      if (!shouldShowAlarm) {
        logI(
          '🛑 AlarmScreen presentation suppressed: alarm mode disabled, quiet hours active, or module not enabled ($typeValue).',
        );
        try {
          _stopNativeAlarm(alarmId).ignore();
        } catch (_) {}

        if (shouldShowAlarmOverride == null) {
          final settings = SettingsProvider().notifications;
          final inQuietHours = SettingsProvider().isInQuietHours;
          if (settings.enabled && !inQuietHours) {
            _showFallbackStandardNotification(alarmSettings, typeValue);
          }
        }
        return;
      }

      _saveTriggeredAlarmToInbox(alarmSettings, typeValue);

      if (_isShowingAlarm || _isPushingAlarmScreen || _activeAlarmId != null) {
        if (_activeAlarmId != alarmId) {
          _pendingAlarmSettings = alarmSettings;
          isAlarmActiveNotifier.value = true;
        }
        return;
      }

      _activeAlarmId = alarmId;
      _isPushingAlarmScreen = true;
      try {
        _activeRingSeenInAlarmSet = Alarm.ringing.value.containsId(alarmId);
      } catch (_) {
        _activeRingSeenInAlarmSet = false;
      }
      isAlarmActiveNotifier.value = true;

      // Request native Android to bring MainActivity to foreground over lockscreen/other apps once
      setLockscreenVisibility(true).ignore();
      bringAppToForeground().catchError((e) {
        logW('⚠️ bringAppToForeground failed: $e');
        return false;
      });

      _pushAlarmScreen(alarmSettings);
    } finally {
      _inFlightPresentationIds.remove(alarmId);
    }
  }

  static void _pushAlarmScreen(AlarmSettings targetAlarm) {
    final int targetId = targetAlarm.id;

    void abortPush() {
      _isPushingAlarmScreen = false;
      if (_activeAlarmId == targetId) {
        _activeAlarmId = null;
      }
      if (!_isShowingAlarm) {
        final nextAlarm = _pendingAlarmSettings;
        _pendingAlarmSettings = null;
        if (nextAlarm != null &&
            nextAlarm.id != targetId &&
            !_dismissedAlarmIds.contains(nextAlarm.id) &&
            !_inFlightPresentationIds.contains(nextAlarm.id)) {
          _presentAlarmScreen(nextAlarm);
        } else if (_activeAlarmId == null) {
          isAlarmActiveNotifier.value = false;
          if (!TimekeeperAlarmService.instance.isAlarmBusy) {
            setLockscreenVisibility(false).ignore();
          }
        }
      }
    }

    void tryPush(int attemptsLeft) {
      if (_dismissedAlarmIds.contains(targetId) || _activeAlarmId != targetId) {
        abortPush();
        return;
      }

      final context = _resolveNavigatorContext();
      if (context != null && context.mounted) {
        if (_isShowingAlarm) {
          _isPushingAlarmScreen = false;
          return;
        }
        _isPushingAlarmScreen = false;
        _isShowingAlarm = true;
        _activeAlarmId = targetId;
        try {
          _activeRingSeenInAlarmSet =
              _activeRingSeenInAlarmSet || Alarm.ringing.value.containsId(targetId);
        } catch (_) {}
        isAlarmActiveNotifier.value = true;

        final Widget destinationScreen = alarmScreenBuilder != null
            ? alarmScreenBuilder!(targetAlarm)
            : AlarmScreen(alarmSettings: targetAlarm);

        final PageRoute<void> route = PageRouteBuilder<void>(
          pageBuilder: (context, animation, secondaryAnimation) =>
              destinationScreen,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: const Duration(milliseconds: 150),
        );
        _activeAlarmRoute = route;

        Navigator.of(context, rootNavigator: true)
            .push<void>(route)
            .then((_) {
              if (identical(_activeAlarmRoute, route)) {
                _activeAlarmRoute = null;
              }
              _isShowingAlarm = false;
              _isPushingAlarmScreen = false;
              if (_activeAlarmId == targetId) {
                _activeAlarmId = null;
                _activeRingSeenInAlarmSet = false;
              }
              final nextAlarm = _pendingAlarmSettings;
              _pendingAlarmSettings = null;
              if (nextAlarm != null &&
                  nextAlarm.id != targetId &&
                  !_dismissedAlarmIds.contains(nextAlarm.id) &&
                  !_inFlightPresentationIds.contains(nextAlarm.id)) {
                _presentAlarmScreen(nextAlarm);
              } else {
                isAlarmActiveNotifier.value = false;
                if (!TimekeeperAlarmService.instance.isAlarmBusy) {
                  setLockscreenVisibility(false).ignore();
                }
              }
            });
      } else if (attemptsLeft > 0) {
        // High-frequency polling (25ms) so AlarmScreen shows up instantaneously as soon as UI is mounted
        Future.delayed(const Duration(milliseconds: 25), () {
          tryPush(attemptsLeft - 1);
        });
      } else {
        abortPush();
      }
    }

    // Extended polling window (300 * 25ms = 7.5s) to allow cold-start / unlock lifecycle to mount route
    tryPush(300);
  }

  static Future<void> checkAndPresentActiveAlarm() async {
    if (_checkActiveAlarmFuture != null) {
      return await _checkActiveAlarmFuture!;
    }
    final completer = Completer<void>();
    _checkActiveAlarmFuture = completer.future;
    try {
      await _checkAndPresentActiveAlarmInternal();
    } finally {
      _checkActiveAlarmFuture = null;
      if (!completer.isCompleted) completer.complete();
    }
  }

  static Future<void> _checkAndPresentActiveAlarmInternal() async {
    try {
      if (_isShowingAlarm || _isPushingAlarmScreen) {
        return;
      }

      if (shouldShowAlarmOverride == null && !SettingsProvider().isInitialized) {
        await SettingsProvider().initialize();
      }
      final currentUserId = await _resolveCurrentUserId();
      final alarms = await _getSavedAlarms();
      if (currentUserId == null || currentUserId.isEmpty) {
        for (final alarm in alarms) {
          final bool isTimekeeper =
              (alarm.id >= 500000 && alarm.id < 900000) ||
              (alarm.payload?.contains('"module":"timekeeper"') ?? false) ||
              (alarm.payload?.contains('"module": "timekeeper"') ?? false);
          final bool isPomodoro =
              (alarm.payload?.contains('"type":"pomodoro"') ?? false) ||
              (alarm.payload?.contains('"type": "pomodoro"') ?? false);
          if (isTimekeeper || isPomodoro) continue;
          try {
            await _stopNativeAlarm(alarm.id);
          } catch (_) {}
        }
        if (alarms.every((a) {
          final isTk =
              (a.id >= 500000 && a.id < 900000) ||
              (a.payload?.contains('"module":"timekeeper"') ?? false);
          final isPomo =
              (a.payload?.contains('"type":"pomodoro"') ?? false) ||
              (a.payload?.contains('"type": "pomodoro"') ?? false);
          return !isTk && !isPomo;
        })) {
          return;
        }
      }

      for (final alarm in alarms) {
        if (_dismissedAlarmIds.contains(alarm.id) ||
            _activeAlarmId == alarm.id ||
            _inFlightPresentationIds.contains(alarm.id)) {
          continue;
        }
        if (await _checkAlarmRinging(alarm.id)) {
          if (_dismissedAlarmIds.contains(alarm.id) ||
              _activeAlarmId == alarm.id ||
              _isShowingAlarm ||
              _isPushingAlarmScreen) {
            continue;
          }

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
              currentUserId != null &&
              currentUserId.isNotEmpty &&
              alarmUserId != currentUserId) {
            logI(
              '🛑 Active ringing alarm suppressed: belongs to user $alarmUserId, active user is $currentUserId',
            );
            await _stopNativeAlarm(alarm.id);
            continue;
          }

          final bool isPomodoro =
              typeValue == 'pomodoro' ||
              (alarm.payload?.contains('"type":"pomodoro"') ?? false);

          if (isPomodoro) {
            await _presentAlarmScreen(alarm);
            break;
          }

          if (currentUserId == null || currentUserId.isEmpty) {
            continue;
          }

          final bool shouldShowAlarm;
          if (shouldShowAlarmOverride != null) {
            shouldShowAlarm = await shouldShowAlarmOverride!(typeValue);
          } else {
            final settings = SettingsProvider().notifications;
            final module = AlarmController.getModuleForType(typeValue);
            final isCoreModule = AlarmController.coreOfflineModules.contains(
              module,
            );
            final isModuleEnabled = settings.alarmModules.contains(module);
            final bool inQuietHours = SettingsProvider().isInQuietHours;
            shouldShowAlarm =
                settings.enabled &&
                !inQuietHours &&
                settings.useAlarm &&
                isCoreModule &&
                isModuleEnabled;
          }

          if (!shouldShowAlarm) {
            await _stopNativeAlarm(alarm.id);
            if (shouldShowAlarmOverride == null) {
              final settings = SettingsProvider().notifications;
              final inQuietHours = SettingsProvider().isInQuietHours;
              if (settings.enabled && !inQuietHours) {
                await _showFallbackStandardNotification(alarm, typeValue);
              }
            }
          } else {
            await _presentAlarmScreen(alarm);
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
        color: const Color(0xFF2196F3),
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
    _pendingAlarmSettings = null;
    _activeAlarmId = null;
    _isPushingAlarmScreen = false;
    _inFlightPresentationIds.clear();
    if (!_isShowingAlarm) {
      isAlarmActiveNotifier.value = false;
    }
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

    if (inboxRecorderForTesting != null) {
      await inboxRecorderForTesting!(alarmSettings, typeValue);
      return;
    }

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
    if (_isWithinRecentUserDismissCooldown(id)) {
      logI(
        '🛑 Immediate alarm $id suppressed: user recently dismissed/opened it.',
      );
      return;
    }
    if (_activeAlarmId == id ||
        _inFlightPresentationIds.contains(id) ||
        _pendingAlarmSettings?.id == id) {
      logI(
        '🛑 Immediate alarm $id suppressed: already active or pending.',
      );
      return;
    }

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
      assetAudioPath = CustomAudioStorage.resolvePlayablePath(
        customPath,
        fallback: 'assets/sounds/gentle_chime.mp3',
      );
      volume = settings.alarmVolume;
    }

    // Arm immediately (delay <= 0) rather than +1s so native AlarmService starts now
    // instead of firing a delayed ghost broadcast 1s after presentation/dismissal.
    final fireTime = DateTime.now();
    _dismissedAlarmIds.remove(id);
    _userDismissedAtById.remove(id);
    await setAlarm(
      id: id,
      dateTime: fireTime,
      assetAudioPath: assetAudioPath,
      title: title,
      body: body,
      volume: volume,
      payload: finalPayload,
    );

    // If user dismissed while setAlarm was awaiting, stop immediately and do not present.
    if (_dismissedAlarmIds.contains(id)) {
      await stopAlarm(id);
      return;
    }

    final immediateAlarm = AlarmSettings(
      id: id,
      dateTime: fireTime,
      assetAudioPath: assetAudioPath,
      loopAudio: true,
      vibrate: true,
      payload: finalPayload,
      androidFullScreenIntent: true,
      volumeSettings: volume <= 0.0
          ? const VolumeSettings.fixed(volume: null, showSystemUI: false)
          : VolumeSettings.fade(
              volume: volume.clamp(0.05, 1.0),
              fadeDuration: const Duration(seconds: 3),
            ),
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
        icon: 'ic_notification',
      ),
    );

    if (_isInitialized || _resolveNavigatorContext() != null) {
      await _presentAlarmScreen(immediateAlarm);
    }
  }

  /// Returns whether [id] is already active in-app or actively ringing natively.
  static Future<bool> isAlarmActiveOrRinging(int id) async {
    if (_activeAlarmId == id ||
        _pendingAlarmSettings?.id == id ||
        _inFlightPresentationIds.contains(id) ||
        (_isShowingAlarm && _activeAlarmId == id)) {
      return true;
    }
    try {
      return await _checkAlarmRinging(id);
    } catch (_) {
      return false;
    }
  }

  /// Rings and immediately presents [AlarmScreen] for a completed Pomodoro
  /// session with the user's selected tone/song and TTS payload intact.
  /// Returns `true` if a live AlarmScreen presentation was started.
  static Future<bool> triggerPomodoroAlarm({
    required int id,
    required String assetAudioPath,
    required String title,
    required String body,
    double volume = 0.85,
    String? payload,
  }) async {
    final String resolvedAudio = volume <= 0.0
        ? 'assets/sounds/silence.mp3'
        : CustomAudioStorage.resolvePlayablePath(
            assetAudioPath,
            fallback: 'assets/sounds/gentle_chime.mp3',
          );
    final fireTime = DateTime.now();
    _dismissedAlarmIds.remove(id);
    _userDismissedAtById.remove(id);

    try {
      await setAlarm(
        id: id,
        dateTime: fireTime,
        assetAudioPath: resolvedAudio,
        title: title,
        body: body,
        volume: volume,
        fadeVolume: false,
        payload: payload,
      );
    } catch (_) {}

    if (_dismissedAlarmIds.contains(id)) {
      return false;
    }

    final immediateAlarm = AlarmSettings(
      id: id,
      dateTime: fireTime,
      assetAudioPath: resolvedAudio,
      loopAudio: true,
      vibrate: true,
      payload: payload,
      androidFullScreenIntent: true,
      volumeSettings: volume <= 0.0
          ? const VolumeSettings.fixed(volume: null, showSystemUI: false)
          : VolumeSettings.fixed(volume: volume.clamp(0.05, 1.0)),
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
        icon: 'ic_notification',
      ),
    );

    if (_isInitialized || _resolveNavigatorContext() != null) {
      await _presentAlarmScreen(immediateAlarm);
      return true;
    }
    return false;
  }

  static Future<bool> setAlarm({
    required int id,
    required DateTime dateTime,
    required String assetAudioPath,
    required String title,
    required String body,
    double volume = 0.8,
    bool fadeVolume = true,
    // ⭐ NEW: carries the notification's type/targetId (JSON string) through to
    // the ringing AlarmScreen, so its "Open Screen" button can navigate to the
    // *actual* related screen instead of a hardcoded route.
    String? payload,
  }) async {
    _dismissedAlarmIds.remove(id);
    _userDismissedAtById.remove(id);
    final VolumeSettings resolvedVolumeSettings;
    if (volume <= 0.0) {
      resolvedVolumeSettings = const VolumeSettings.fixed(
        volume: null,
        showSystemUI: false,
      );
    } else if (!fadeVolume) {
      resolvedVolumeSettings = VolumeSettings.fixed(
        volume: volume.clamp(0.05, 1.0),
      );
    } else {
      resolvedVolumeSettings = VolumeSettings.fade(
        volume: volume.clamp(0.05, 1.0),
        fadeDuration: const Duration(seconds: 3),
      );
    }
    final alarmSettings = AlarmSettings(
      id: id,
      dateTime: dateTime,
      assetAudioPath: assetAudioPath,
      loopAudio: true,
      vibrate: true,
      payload: payload,
      androidFullScreenIntent: true,
      volumeSettings: resolvedVolumeSettings,
      notificationSettings: NotificationSettings(
        title: title,
        body: body,
        stopButton: 'Stop',
        icon: 'ic_notification',
      ),
    );

    if (setAlarmHandler != null) {
      return await setAlarmHandler!(alarmSettings);
    }
    return await Alarm.set(alarmSettings: alarmSettings);
  }

  static Future<void> _syncWithRingingSet(AlarmSet ringingSet) async {
    final activeId = _activeAlarmId;
    if (activeId == null) return;

    if (ringingSet.containsId(activeId)) {
      _activeRingSeenInAlarmSet = true;
      if (_audioStoppedForTtsId == activeId) {
        _audioStoppedForTtsId = null;
      }
      return;
    }

    if (_audioStoppedForTtsId == activeId) {
      // AlarmScreen intentionally stopped native loop audio to speak TTS aloud.
      return;
    }

    if (_activeRingSeenInAlarmSet &&
        _isShowingAlarm &&
        !_isPushingAlarmScreen) {
      final stillRinging =
          await _checkAlarmRinging(activeId).catchError((_) => false);
      if (!stillRinging &&
          _activeAlarmId == activeId &&
          _audioStoppedForTtsId != activeId) {
        markAlarmDismissed(activeId, fromUser: true);
        _dismissVisibleAlarmRoute();
      }
    }
  }

  static void _dismissVisibleAlarmRoute() {
    final route = _activeAlarmRoute;
    _activeAlarmRoute = null;
    if (route != null && route.isActive) {
      final navigator = route.navigator;
      if (navigator != null) {
        navigator.removeRoute(route);
        return;
      }
    }
    final context = _resolveNavigatorContext();
    if (context != null && context.mounted) {
      final nav = Navigator.maybeOf(context, rootNavigator: true);
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
    }
  }

  /// Snoozes an active notification alarm for [duration] (default 10 minutes),
  /// preserving its destination payload and audio/TTS preferences.
  static Future<bool> snoozeAlarm(
    AlarmSettings currentSettings, {
    Duration duration = defaultSnoozeDuration,
  }) async {
    final int id = currentSettings.id;
    markAlarmDismissed(id, fromUser: true);
    if (_audioStoppedForTtsId == id) {
      _audioStoppedForTtsId = null;
    }
    try {
      await _stopNativeAlarm(id);
    } catch (_) {}

    final DateTime nextFireTime = DateTime.now().add(duration);
    final Map<String, dynamic> payloadMap = <String, dynamic>{};
    if (currentSettings.payload != null &&
        currentSettings.payload!.isNotEmpty) {
      try {
        final decoded = jsonDecode(currentSettings.payload!);
        if (decoded is Map<String, dynamic>) {
          payloadMap.addAll(decoded);
        }
      } catch (_) {}
    }
    payloadMap['is_snoozed'] = true;
    payloadMap['snooze_minutes'] = duration.inMinutes;

    final bool isPomodoro =
        (payloadMap['type'] ?? '').toString() == 'pomodoro';
    final bool isTtsMode = payloadMap['isTts'] == true;
    final bool isMutedPomodoro = payloadMap['isMuted'] == true;
    final String rawAudio = currentSettings.assetAudioPath ?? '';
    final String resolvedAudio;
    final double resolvedVolume;

    if (isPomodoro) {
      if (isMutedPomodoro) {
        resolvedAudio = 'assets/sounds/silence.mp3';
        resolvedVolume = 0.0;
      } else {
        resolvedAudio = CustomAudioStorage.resolvePlayablePath(
          rawAudio,
          fallback: 'assets/sounds/gentle_chime.mp3',
        );
        resolvedVolume = currentSettings.volumeSettings.volume ?? 0.85;
      }
    } else if (isTtsMode) {
      resolvedAudio = 'assets/sounds/silence.mp3';
      resolvedVolume = 0.0;
    } else {
      resolvedAudio = CustomAudioStorage.resolvePlayablePath(
        rawAudio,
        fallback: 'assets/sounds/gentle_chime.mp3',
      );
      resolvedVolume = currentSettings.volumeSettings.volume ?? 0.8;
    }

    return await setAlarm(
      id: id,
      dateTime: nextFireTime,
      assetAudioPath: resolvedAudio,
      title: currentSettings.notificationSettings.title,
      body: currentSettings.notificationSettings.body,
      volume: resolvedVolume,
      payload: jsonEncode(payloadMap),
    );
  }

  /// Stops the native alarm ringtone audio without marking the alarm dismissed (e.g. for TTS playback)
  static Future<bool> stopAlarmAudio(int id) async {
    _audioStoppedForTtsId = id;
    try {
      return await _stopNativeAlarm(id);
    } catch (_) {
      return true;
    }
  }

  static Future<bool> stopAlarm(int id) async {
    if (_audioStoppedForTtsId == id) {
      _audioStoppedForTtsId = null;
    }
    markAlarmDismissed(id);
    try {
      return await _stopNativeAlarm(id);
    } catch (_) {
      return true;
    }
  }

  static Future<bool> isRinging(int id) async {
    return await _checkAlarmRinging(id);
  }

  static Future<bool> hasAlarm() async {
    return await Alarm.hasAlarm();
  }

  static Future<AlarmSettings?> getAlarm(int id) async {
    return await Alarm.getAlarm(id);
  }

  static Future<List<AlarmSettings>> getAlarms() async {
    return await _getSavedAlarms();
  }
}
