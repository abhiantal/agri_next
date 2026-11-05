// ============================================================
// FILE: lib/config/splash_screen.dart
// STABLE 2-SECOND BRANDED SPLASH SCREEN FOR AGRINEXT
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_initializer.dart';
import '../core/routes/app_routes.dart';
import '../core/utils/deep_link_service.dart';
import '../core/utils/security_service.dart';
import '../widgets/logger.dart';
import 'env_config.dart';
import 'pin_entry_screen.dart';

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

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );

    _scaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutCubic,
      ),
    );

    _animController.forward();

    // Start initialization sequence
    _runSplashSequence();

    // Safety failsafe at 2200ms to guarantee navigation if warmup hangs
    _failsafeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && !_hasNavigated) {
        logI('Splash failsafe fired at 2200ms - transitioning immediately');
        _navigate();
      }
    });
  }

  @override
  void dispose() {
    _failsafeTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _runSplashSequence() async {
    final stopwatch = Stopwatch()..start();

    // 1. Kick off background initialization
    AppInitializer.initialize().ignore();

    // 2. Concurrently check auth state and allow smooth visual frame
    await Future.wait([
      _warmupAndCheckAuth(),
      Future.delayed(_targetSplashDuration),
    ]);

    logI('Splash completed in ${stopwatch.elapsedMilliseconds}ms - transitioning to app');

    if (mounted && !_hasNavigated) {
      await _navigate();
    }
  }

  Future<void> _warmupAndCheckAuth() async {
    try {
      await EnvConfig.load().catchError((_) {});
    } catch (e) {
      logW('Splash warmup non-fatal error: $e');
    }
  }

  Future<void> _navigate() async {
    if (_hasNavigated) return;
    _hasNavigated = true;
    _failsafeTimer?.cancel();

    if (!mounted) return;

    // Check if there is a pending deep link to route to
    final pendingRoute = DeepLinkService.consumePendingRoute();
    if (pendingRoute != null && pendingRoute.isNotEmpty) {
      logI('Navigating to pending deep link route: $pendingRoute');
      context.go(pendingRoute);
      return;
    }

    // Check App Security Lock
    final isAppLocked = await SecurityService().isAppLockEnabled();
    if (isAppLocked && mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => PinEntryScreen(
            title: 'AgriNext',
            message: 'Enter PIN to unlock app',
            onSuccess: () {
              _proceedAfterSecurity();
            },
          ),
        ),
      );
      return;
    }

    _proceedAfterSecurity();
  }

  void _proceedAfterSecurity() {
    if (!mounted) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session != null) {
      logI('Active session found, routing to Home');
      context.go(RoutePaths.home);
    } else {
      logI('No active session, routing to Signin');
      context.go(RoutePaths.signin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF101913) : const Color(0xFFF7FAF7),
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.eco_rounded,
                      size: 52,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'AgriNext',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: isDark ? Colors.white : const Color(0xFF1B3820),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Smart Agriculture Ecosystem',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 36),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Color(0xFF2E7D32),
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
