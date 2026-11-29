// ============================================================
// FILE: lib/Authentication/auth_navigation_helper.dart
// Centralized post-authentication navigation logic.
//
// Navigation rules:
//  • No session              → signIn
//  • onboardingCompleted=false → profileCreate (onboarding screen)
//  • onboardingCompleted=true  → main nav (personalNav / socialNav)
//
// Fast-path order (no wasted round-trips):
//  1. In-memory profile    (instant, 0ms)
//  2. SharedPreferences    (~1ms, no network)
//  3. DB fetch w/ timeout  (up to 3s)
//  4. Pref fallback        (if DB times out)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';

import '../../services/powersync_service.dart';
import '../../services/supabase_service.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../user_settings/providers/settings_provider.dart';
import '../../core/Mode/navigation_bar_type.dart';
import '../../core/routes/app_routes.dart' as import_app_routes;
import '../../core/utils/deep_link_service.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/logger.dart';

class AuthNavigationHelper {
  AuthNavigationHelper._();

  static final _snackbar = SnackbarService();

  // ---------------------------------------------------------------------------
  // SharedPreferences helpers & cached session
  // ---------------------------------------------------------------------------

  static const String _keyIsLoggedIn = 'is_logged_in';
  static const String _keyLastUserId = 'last_user_id';
  static const String _keyLastUserEmail = 'last_user_email';

  static String? _cachedUserId;
  static String? get cachedUserId => _cachedUserId;

  /// Returns active Supabase user ID if available, otherwise synchronous cached user ID
  static String? get activeUserIdOrCached {
    try {
      final supaUid = SupabaseService().currentUserId;
      if (supaUid != null && supaUid.isNotEmpty) return supaUid;
    } catch (_) {}
    return _cachedUserId;
  }

  static String _prefKey(String uid) => 'onboarding_completed_$uid';

  static Future<void> saveLoginSession(
    String uid, {
    String? email,
    bool? onboardingCompleted,
  }) async {
    _cachedUserId = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyIsLoggedIn, true);
      await prefs.setString(_keyLastUserId, uid);
      if (email != null && email.isNotEmpty) {
        await prefs.setString(_keyLastUserEmail, email);
      }
      if (onboardingCompleted != null) {
        await prefs.setBool(_prefKey(uid), onboardingCompleted);
      }
    } catch (_) {}
  }

  static Future<void> clearCachedLoginState() async {
    _cachedUserId = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyIsLoggedIn, false);
      await prefs.remove(_keyLastUserId);
      await prefs.remove(_keyLastUserEmail);
    } catch (_) {}
  }

  static Future<Map<String, String?>?> getCachedLoginState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isLoggedIn = prefs.getBool(_keyIsLoggedIn) ?? false;
      final uid = prefs.getString(_keyLastUserId);
      if (isLoggedIn && uid != null && uid.isNotEmpty) {
        _cachedUserId = uid;
        return {'uid': uid, 'email': prefs.getString(_keyLastUserEmail)};
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _writePref(String uid, {required bool value}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey(uid), value);
    } catch (_) {}
  }

  static Future<bool?> _readPref(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_prefKey(uid));
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Called after sign-in, Google login, and app launch (splash).
  ///
  /// [showFeedback]    – show welcome snackbar when routing to main nav.
  /// [forceOnboarding] – bypass all checks and go directly to onboarding.
  ///                     Use this right after a fresh sign-up.
  static Future<void> checkProfileAndNavigate(
    BuildContext context, {
    bool showFeedback = true,
    bool forceOnboarding = false,
  }) async {
    if (!context.mounted) return;

    final profileProvider = context.read<ProfileProvider>();
    final settingsProvider = context.read<SettingsProvider>();
    final router = import_app_routes.AppRoutes.router;

    // Ensure local preferences (such as navigation mode) are loaded from disk
    await settingsProvider.loadLocalPreferences();

    String mainRoute() =>
        settingsProvider.navigationBarType == NavigationBarType.social
        ? 'socialNav'
        : 'personalNav';

    // ── Guard: check active session or offline cached session ────────────────
    final currentUser = SupabaseService().currentUser;
    String? uid = currentUser?.id;
    String email = currentUser?.email ?? '';

    if (uid == null) {
      // Check cached login session for offline startup
      final cached = await getCachedLoginState();
      if (cached != null && cached['uid'] != null) {
        uid = cached['uid'];
        email = cached['email'] ?? '';
        logI('AuthNavHelper: Recovered offline cached session for user: $uid');
      }
    }

    if (uid == null) {
      logI('AuthNavHelper: No session → signIn');
      router.goNamed('signIn');
      return;
    }

    // Persist active session for offline launches
    saveLoginSession(uid, email: email).ignore();

    // ── forceOnboarding: called right after fresh sign-up ────────────────────
    if (forceOnboarding) {
      logI('AuthNavHelper: forceOnboarding=true → profileCreate step 0');
      router.goNamed(
        'profileCreate',
        extra: {'userId': uid, 'email': email, 'initialStep': 0},
      );
      return;
    }

    // Helpers to keep call-sites tidy and ensure safe context/router navigation without unnecessary frame lag
    void navigateTo(String name, {Map<String, dynamic>? extra}) {
      void doGo() {
        try {
          if (context.mounted) {
            if (extra != null) {
              context.goNamed(name, extra: extra);
            } else {
              context.goNamed(name);
            }
          } else {
            if (extra != null) {
              router.goNamed(name, extra: extra);
            } else {
              router.goNamed(name);
            }
          }
        } catch (e) {
          logE('AuthNavHelper: Navigation failed: $e');
          try {
            if (extra != null) {
              router.goNamed(name, extra: extra);
            } else {
              router.goNamed(name);
            }
          } catch (_) {
            // Direct path fallback guaranteed to work
            try {
              if (name == 'signIn') {
                router.go('/signIn');
              } else if (name == 'personalNav') {
                router.go('/personalNav');
              } else if (name == 'socialNav') {
                router.go('/socialNav');
              } else if (name == 'profileCreate') {
                router.go('/profile/create');
              }
            } catch (err) {
              logE('AuthNavHelper: Absolute fallback navigation error: $err');
            }
          }
        }
      }

      if (WidgetsBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
        WidgetsBinding.instance.addPostFrameCallback((_) => doGo());
      } else {
        doGo();
      }
    }

    void goToOnboarding({int step = 0}) {
      logI(
        'AuthNavHelper: onboardingCompleted=false → profileCreate step $step',
      );
      navigateTo(
        'profileCreate',
        extra: {'userId': uid, 'email': email, 'initialStep': step},
      );
    }

    void goToMain({String? displayName}) {
      if (showFeedback && displayName != null && displayName.isNotEmpty) {
        _snackbar.showSuccess('Welcome back, $displayName! 👋');
      }
      final route = mainRoute();
      logI('AuthNavHelper: onboardingCompleted=true → $route');
      navigateTo(route);

      // Check if there is a pending deep link waiting to be pushed on top of main navigation
      final pending = DeepLinkService.consumePendingRoute();
      if (pending != null && pending.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 200), () {
          try {
            logI(
              'Pushed pending deep link route after main navigation: $pending',
            );
            router.push(pending);
          } catch (e) {
            logE('Failed to push pending deep link: $pending', error: e);
          }
        });
      }
    }

    // ── Step 1: Fast local SharedPreferences check (~1ms, zero network lag) ─
    // If the onboarding status is already verified and cached on this device:
    final prefValue = await _readPref(uid);
    if (prefValue == true) {
      logI('AuthNavHelper [1-pref] onboardingCompleted=true → main nav');
      goToMain();
      profileProvider.loadMyProfile(silent: true).ignore();
      return;
    } else if (prefValue == false) {
      logI('AuthNavHelper [1-pref] onboardingCompleted=false → profileCreate');
      goToOnboarding();
      profileProvider.loadMyProfile(silent: true).ignore();
      return;
    }

    // ── Step 2: In-memory profile check (0ms) ────────────────────────────────
    final cached = profileProvider.myProfile;
    if (cached != null && (cached.id == uid || cached.userId == uid)) {
      logI(
        'AuthNavHelper [2-memory] onboardingCompleted=${cached.onboardingCompleted}',
      );
      await _writePref(uid, value: cached.onboardingCompleted);
      if (cached.onboardingCompleted) {
        goToMain(displayName: cached.displayName);
      } else {
        goToOnboarding(step: cached.getOnboardingStepIndex());
      }
      return;
    }

    // ── Step 3: Check local SQLite (PowerSync) if initialized (< 2ms) ────────
    if (PowerSyncService().isInitialized) {
      try {
        final row = await PowerSyncService().querySingle(
          'SELECT onboarding_completed, display_name FROM user_profiles WHERE user_id = ? OR id = ? LIMIT 1',
          parameters: [uid, uid],
        );
        if (row != null) {
          final isCompleted =
              row['onboarding_completed'] == 1 ||
              row['onboarding_completed'] == true;
          await _writePref(uid, value: isCompleted);
          if (isCompleted) {
            logI(
              'AuthNavHelper [3-local] SQLite: onboardingCompleted=true → main nav',
            );
            goToMain(displayName: row['display_name'] as String?);
          } else {
            logI(
              'AuthNavHelper [3-local] SQLite: onboardingCompleted=false → profileCreate',
            );
            goToOnboarding();
          }
          profileProvider.loadMyProfile(silent: true).ignore();
          return;
        }
      } catch (e) {
        logW('AuthNavHelper [3-local] SQLite check error: $e');
      }
    }

    // ── Step 4: Check remote Supabase directly (for fresh sign-in / Google auth) ──
    // Resilient poll (up to 3 tries) to accommodate asynchronous DB trigger creation
    Map<String, dynamic>? remoteRow;
    final supaClient = SupabaseService().client;
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        final row = await supaClient
            .from('user_profiles')
            .select('onboarding_completed, display_name')
            .or('user_id.eq.$uid,id.eq.$uid')
            .maybeSingle()
            .timeout(const Duration(seconds: 2));

        if (row != null) {
          remoteRow = row;
          break;
        }
      } catch (e) {
        logW('AuthNavHelper [4-remote] attempt $attempt error: $e');
      }
      if (attempt < 3) {
        await Future.delayed(const Duration(milliseconds: 250));
      }
    }

    if (remoteRow != null) {
      final isCompleted =
          remoteRow['onboarding_completed'] == true ||
          remoteRow['onboarding_completed'] == 1;
      await _writePref(uid, value: isCompleted);

      if (isCompleted) {
        logI(
          'AuthNavHelper [4-remote] Supabase: onboardingCompleted=true → main nav',
        );
        goToMain(displayName: remoteRow['display_name'] as String?);
      } else {
        logI(
          'AuthNavHelper [4-remote] Supabase: onboardingCompleted=false → profileCreate',
        );
        goToOnboarding();
      }
      profileProvider.loadMyProfile(silent: true).ignore();
      return;
    }

    // ── Step 5: Industry-grade safe fallback for new/unconfirmed accounts ────
    // If onboarding completion cannot be proven as true, ALWAYS route to onboarding!
    logI('AuthNavHelper [5-fallback] onboarding not confirmed → profileCreate');
    await _writePref(uid, value: false);
    goToOnboarding();
  }
}
