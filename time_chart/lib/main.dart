// ============================================================
// FILE: lib/main.dart
// OPTIMIZED - Fastest possible startup with proper initialization
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'core/providers/app_setup.dart';
import 'core/routes/app_routes.dart';
import 'notifications/notification_setup.dart';
import 'notifications/core/firebase_notification_core.dart';
import 'notifications/presentation/widgets/firebase_options.dart';
import 'package:timezone/timezone.dart' as tz;
import 'core/utils/location_timezone_service.dart';
import 'user_settings/providers/settings_provider.dart';
import 'core/utils/deep_link_service.dart';
import 'config/pin_entry_screen.dart';
import 'core/utils/security_service.dart';
import 'dart:ui';
import 'widgets/error_handler.dart';
import 'config/env_config.dart';
import 'widgets/global_sync_status_banner.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';
import 'features/calling/widgets/incoming_call_dialog.dart';

void main() {
  // Ensure Flutter is initialized and preserve native splash screen
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Register Global Uncaught Error Handlers
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    ErrorHandler.handleError(details.exception, details.stack, 'FlutterError');
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    ErrorHandler.handleError(error, stack, 'PlatformDispatcher');
    return true;
  };

  // Set system UI immediately
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  try {
    // Fast start loading .env file, local preferences, and alarm engine concurrently
    EnvConfig.load().ignore();
    SettingsProvider().loadLocalPreferences().ignore();
    AlarmManagerService.init().ignore();
    TimekeeperAlarmService.instance.initialize().ignore();

    // Run the app IMMEDIATELY — frame 1 renders without any platform delay!
    runApp(const MyApp());

    // Non-blocking background initializations dispatched after frame 1 is painted
    Future.microtask(() async {
      // 1. Initialize Global Timezone asynchronously
      try {
        LocationTimezoneService.ensureTimeZonesInitialized();
        final currentTimeZone =
            await LocationTimezoneService.getDeviceTimezone();
        final resolved = LocationTimezoneService.resolveTzLocation(
          currentTimeZone,
        );
        tz.setLocalLocation(resolved);
        logI('✅ Global timezone set to ${resolved.name} on startup');
      } catch (e) {
        logW('⚠️ Timezone background init: $e');
      }

      // 2. Initialize Firebase & FCM handler
      Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
          .then((_) {
            FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
          })
          .catchError((e) {
            logW("Firebase init error in main: $e");
          });

      // 4. Initialize deep link handler in background
      DeepLinkService().initialize().catchError((e) {
        logW("Deep link init error in main: $e");
      });
    });
  } catch (e, stackTrace) {
    logE("Fatal initialization error: $e", error: e, stackTrace: stackTrace);
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                'An unexpected error occurred during startup. Please restart the app.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// APP RESTART WRAPPER
// ============================================================

class RestartWidget extends StatefulWidget {
  final Widget child;

  const RestartWidget({super.key, required this.child});

  static void restartApp(BuildContext context) {
    context.findAncestorStateOfType<_RestartWidgetState>()?.restartApp();
  }

  @override
  State<RestartWidget> createState() => _RestartWidgetState();
}

class _RestartWidgetState extends State<RestartWidget> {
  Key key = UniqueKey();

  void restartApp() {
    setState(() {
      key = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(key: key, child: widget.child);
  }
}

// ============================================================
// APP WIDGET
// ============================================================

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return RestartWidget(
      child: MultiProvider(
        providers: [...AppSetup.getProviders()],
        child: Consumer<SettingsProvider>(
          builder: (context, settings, _) {
            final themeData = settings.getThemeData(context);

            return MaterialApp.router(
              title: 'Time Chart',
              debugShowCheckedModeBanner: false,
              theme: themeData,
              darkTheme: themeData,
              themeMode: settings.flutterThemeMode,
              locale: settings.getLocale(),
              supportedLocales: settings.supportedLocales,
              localizationsDelegates: settings.localizationsDelegates,
              routerConfig: AppRoutes.router,
              builder: (context, child) {
                // Notification context update if initialized
                if (notificationSetup.isInitialized) {
                  notificationSetup.updateContext(context);
                }

                final mq = MediaQuery.of(context);
                final clampedScaler = mq.textScaler.clamp(
                  minScaleFactor: 0.85,
                  maxScaleFactor: 1.18,
                );

                return MediaQuery(
                  data: mq.copyWith(textScaler: clampedScaler),
                  child: AppLockWrapper(
                    child: Stack(
                      children: [
                        child!,
                        const GlobalSyncStatusBanner(),
                        AppSnackbar(key: snackbarService.snackbarKey),
                        const IncomingCallOverlay(),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// ============================================================
// APP LOCK WRAPPER
// ============================================================

class AppLockWrapper extends StatefulWidget {
  final Widget child;

  const AppLockWrapper({super.key, required this.child});

  @override
  State<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends State<AppLockWrapper>
    with WidgetsBindingObserver {
  bool _isLocked = false;
  bool _isChecking = true;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AlarmManagerService.isAlarmActiveNotifier.addListener(
      _onAlarmActiveChanged,
    );
    TimekeeperAlarmService.instance.isAlarmActiveNotifier.addListener(
      _onAlarmActiveChanged,
    );
    _checkInitialLockState();
  }

  void _onAlarmActiveChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _checkInitialLockState() async {
    try {
      // ⭐ Fix: Read directly from SecurityService (SharedPreferences) which is fast
      // and doesn't depend on the SQLite database finishing its boot.
      final hasPin = await SecurityService().hasPinSet();
      final isAppLockDirect = await SecurityService().isAppLockEnabled();
      final shouldIgnore = await SecurityService().shouldIgnoreLifecycle();

      if (!mounted) return;

      if (hasPin && isAppLockDirect && !shouldIgnore) {
        setState(() {
          _isLocked = true;
          _isChecking = false;
        });
      } else {
        setState(() {
          _isLocked = false;
          _isChecking = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLocked = false;
          _isChecking = false;
        });
      }
    }
  }

  @override
  void dispose() {
    AlarmManagerService.isAlarmActiveNotifier.removeListener(
      _onAlarmActiveChanged,
    );
    TimekeeperAlarmService.instance.isAlarmActiveNotifier.removeListener(
      _onAlarmActiveChanged,
    );
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;

    try {
      if (state == AppLifecycleState.paused) {
        _pausedAt = DateTime.now();
      } else if (state == AppLifecycleState.resumed) {
        AlarmManagerService.checkAndPresentActiveAlarm().ignore();
        TimekeeperAlarmService.instance.checkAndPresentActiveAlarm().ignore();
        if (_pausedAt == null) return;

        final pausedAtCopy = _pausedAt!;

        SecurityService().shouldIgnoreLifecycle().then((shouldIgnore) {
          if (!mounted) return;
          if (shouldIgnore) {
            logI('AppLock bypassed due to external intent (e.g. file picker)');
            return;
          }

          final elapsed = DateTime.now().difference(pausedAtCopy);

          // Fast check on resume
          SecurityService().isAppLockEnabled().then((isAppLockEnabled) {
            if (!mounted) return;
            if (!isAppLockEnabled) return;

            final settingsProvider = context.read<SettingsProvider>();
            final security = settingsProvider.settings?.security;

            final timeout = security?.appLockTimeout ?? 0;
            if (timeout == 0 || elapsed.inSeconds >= timeout) {
              setState(() {
                _isLocked = true;
              });
            }
          });
        });
      }
    } catch (_) {
      // Ignore errors during lifecycle transitions
    }
  }

  void _unlock() {
    setState(() {
      _isLocked = false;
      _pausedAt = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    // ⭐ Fast boot: Don't show black loading screen during initial check.
    // Allow widget.child (SplashScreen) to render instantly matching native splash.
    if (_isChecking && !_isLocked) {
      return widget.child;
    }

    // ⭐ Fix: Render PinEntryScreen inline wrapped in a Directionality/Material.
    // We DO NOT swap the entire MaterialApp because that breaks GoRouter's internal state.
    // By layering this inside the existing router, the router still manages the routes
    // in the background, but the lock screen completely covers the UI.
    final bool isAlarmActive =
        AlarmManagerService.isAlarmActiveNotifier.value ||
        AlarmManagerService.isShowingAlarm ||
        AlarmManagerService.pendingAlarmSettings != null ||
        TimekeeperAlarmService.instance.isAlarmBusy;

    if (_isLocked && !isAlarmActive) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: PinEntryScreen(
            title: 'App Locked',
            message: 'Enter 4-digit PIN to unlock Time Chart',
            isSettingPin: false,
            onSuccess: _unlock,
          ),
        ),
      );
    }

    return widget.child;
  }
}
