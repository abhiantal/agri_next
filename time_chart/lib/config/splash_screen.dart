// ============================================================
// FILE: lib/config/splash_screen.dart
// STABLE 2-SECOND BRANDED SPLASH SCREEN
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/services/supabase_service.dart';

import '../Authentication/widgets/auth_navigation_helper.dart';
import '../notifiations_alarm/alarm_manager_service.dart';
import '../features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';
import '../app_initializer.dart';
import '../core/routes/app_routes.dart';
import '../widgets/logger.dart';
import 'env_config.dart';
import '../user_settings/providers/settings_provider.dart';
import '../core/Mode/navigation_bar_type.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  bool _hasNavigated = false;
  Timer? _failsafeTimer;
  late final AnimationController _animController;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  // Branded duration for smooth transition from native splash screen
  static const Duration _targetSplashDuration = Duration(milliseconds: 1100);

  @override
  void initState() {
    super.initState();

    // Remove the native splash screen as soon as Flutter renders its first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FlutterNativeSplash.remove();
    });

    final disableAnimations = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;

    _animController = AnimationController(
      vsync: this,
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 500),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );

    _scaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    if (disableAnimations) {
      _animController.value = 1.0;
    } else {
      _animController.forward();
    }

    // Start initialization sequence
    _runSplashSequence();

    // Safety failsafe at 2200ms to guarantee navigation if warmup hangs (yields if alarm ringing)
    _failsafeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && !_hasNavigated && !_isAnyAlarmActive()) {
        logI('⚡ Splash failsafe fired at 2200ms - transitioning immediately');
        _navigate();
      }
    });
  }

  bool _isAnyAlarmActive() {
    return AlarmManagerService.isAlarmActiveNotifier.value ||
        AlarmManagerService.isShowingAlarm ||
        AlarmManagerService.pendingAlarmSettings != null ||
        TimekeeperAlarmService.instance.isAlarmBusy;
  }

  @override
  void dispose() {
    _failsafeTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _runSplashSequence() async {
    final stopwatch = Stopwatch()..start();

    // 1. Kick off background initialization in parallel
    AppInitializer().initialize().ignore();

    // 2. Concurrently check auth state and allow smooth visual frame
    await Future.wait([
      _warmupAndCheckAuth(),
      Future.delayed(_targetSplashDuration),
    ]);

    logI(
      '⚡ Splash completed in ${stopwatch.elapsedMilliseconds}ms - transitioning to app',
    );

    if (mounted && !_hasNavigated) {
      await _navigate();
    }
  }

  Future<void> _warmupAndCheckAuth() async {
    try {
      await EnvConfig.load().catchError((_) {});
      await Future.wait([
        SettingsProvider().loadLocalPreferences().catchError((e) {
          logW('⚠️ Splash: Failed to load local preferences: $e');
        }),
        AlarmManagerService.init()
            .timeout(const Duration(milliseconds: 1200), onTimeout: () {})
            .catchError((_) {}),
        TimekeeperAlarmService.instance
            .initialize()
            .timeout(const Duration(milliseconds: 1200), onTimeout: () {})
            .catchError((_) {}),
        AuthNavigationHelper.getCachedLoginState().catchError((_) => null),
        SupabaseService()
            .initialize()
            .timeout(
              const Duration(milliseconds: 1500),
              onTimeout: () =>
                  logW('⚡ Supabase fast-check reached 1500ms limit'),
            )
            .catchError((e) {
              logW('⚠️ Supabase fast-check non-fatal error: $e');
            }),
      ]);
    } catch (e) {
      logW('⚠️ Splash warmup non-fatal error: $e');
    }
  }

  Future<void> _navigate() async {
    if (_hasNavigated) return;

    // ⭐ Hot reload & Active Navigation Guard:
    // If the app is already on a destination screen (e.g., during hot reload / hot restart),
    // NEVER force reset back to /signIn!
    try {
      final currentLoc = AppRoutes
          .router
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();
      if (currentLoc.isNotEmpty &&
          currentLoc != '/splash' &&
          currentLoc != '/' &&
          currentLoc != '/signIn') {
        logI(
          '⚡ Splash: Active destination screen already rendered ($currentLoc), yielding splash nav',
        );
        _hasNavigated = true;
        _failsafeTimer?.cancel();
        return;
      }
    } catch (_) {}

    // ⭐ If an alarm is ringing or pending, defer splash navigation until the alarm is handled!
    if (_isAnyAlarmActive()) {
      logI(
        '⚡ Splash: Active alarm detected, awaiting alarm resolution before routing...',
      );
      _failsafeTimer?.cancel();
      while (mounted && _isAnyAlarmActive()) {
        await Future.delayed(const Duration(milliseconds: 150));
      }
      if (!mounted) return;
      logI('⚡ Splash: Alarm resolved, verifying route');
      // If the alarm action already routed to a destination screen, do NOT overwrite it!
      try {
        final currentLoc = AppRoutes
            .router
            .routerDelegate
            .currentConfiguration
            .uri
            .toString();
        if (currentLoc != '/splash' && currentLoc != '/') {
          logI(
            '⚡ Splash: Destination route already active ($currentLoc), yielding nav',
          );
          _hasNavigated = true;
          return;
        }
      } catch (_) {}
    }

    _hasNavigated = true;
    _failsafeTimer?.cancel();

    try {
      // Check for deep link (e.g., reset-password)
      try {
        if (!mounted) return;
        final currentUri = GoRouterState.of(context).uri.toString();
        if (currentUri.contains('reset-password')) {
          logI('⚡ Splash: Deep link detected, yielding navigation');
          return;
        }
      } catch (_) {}

      // 1. Check in-memory Supabase user
      final user = SupabaseService().currentUser;
      if (user != null) {
        logI('⚡ Splash: Active Supabase session found (${user.id})');
        if (mounted) {
          await AuthNavigationHelper.checkProfileAndNavigate(
            context,
            showFeedback: false,
          );
        } else {
          final isSocial =
              SettingsProvider().navigationBarType == NavigationBarType.social;
          AppRoutes.router.go(isSocial ? '/socialNav' : '/personalNav');
        }
        return;
      }

      // 2. Check local SharedPreferences cached session
      final cached = await AuthNavigationHelper.getCachedLoginState();
      if (cached != null &&
          cached['uid'] != null &&
          cached['uid']!.isNotEmpty) {
        logI('⚡ Splash: Cached session found for user: ${cached['uid']}');
        if (mounted) {
          await AuthNavigationHelper.checkProfileAndNavigate(
            context,
            showFeedback: false,
          );
        } else {
          final isSocial =
              SettingsProvider().navigationBarType == NavigationBarType.social;
          AppRoutes.router.go(isSocial ? '/socialNav' : '/personalNav');
        }
        return;
      }

      // 3. No cached user: safely route to signIn
      logI('⚡ Splash: No active session - navigating to signIn');
      if (mounted) {
        context.goNamed('signIn');
      } else {
        AppRoutes.router.go('/signIn');
      }
    } catch (e) {
      logE('❌ Splash navigation error: $e');
      if (mounted) {
        try {
          context.goNamed('signIn');
        } catch (_) {
          AppRoutes.router.go('/signIn');
        }
      } else {
        AppRoutes.router.go('/signIn');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/splash_logo.png',
                  width: 108,
                  height: 108,
                  cacheWidth: 216,
                  cacheHeight: 216,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 16),
                Text(
                  'Time Chart',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
