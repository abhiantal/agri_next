// ============================================================
// FILE: lib/Authentication/auth_provider.dart
// Authentication Provider for State Management
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../core/providers/base_provider.dart';
import '../../widgets/logger.dart';
import '../../services/supabase_service.dart';
import '../../config/env_config.dart';
import '../../core/routes/app_routes.dart' as import_app_routes;
import '../../notifications/core/firebase_notification_core.dart';
import '../../notifiations_alarm/alarm_controller.dart';
import '../widgets/auth_navigation_helper.dart';
import '../../core/constants/app_links.dart';
import '../../services/powersync_service.dart';
import '../../media_utility/universal_media_service.dart';

class AuthProvider extends BaseProvider {
  User? _currentUser;
  bool _isAuthenticating = false;
  bool _googleSignInInitialized = false;
  StreamSubscription<AuthState>? _authSubscription;

  User? get currentUser => _currentUser ?? SupabaseService().currentUser;
  bool get isAuthenticating => _isAuthenticating;
  bool get isAuthenticated =>
      currentUser != null || AuthNavigationHelper.cachedUserId != null;

  AuthProvider() {
    try {
      _currentUser = Supabase.instance.client.auth.currentUser;
    } catch (_) {}
    _initWhenReady();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _authSubscription = null;
    super.dispose();
  }

  Future<void> _ensureSupabaseInitialized() async {
    if (!SupabaseService().isInitialized) {
      await EnvConfig.load();
      await SupabaseService().initialize();
    }
  }

  Future<void> _initWhenReady() async {
    try {
      await _ensureSupabaseInitialized();
      _initializeAuth();
    } catch (e) {
      logW('AuthProvider init deferred: $e');
    }
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (!_googleSignInInitialized) {
      await GoogleSignIn.instance.initialize(
        serverClientId:
            '648047579890-gvmmo38jkanhkisrs7fq07n25kdi4g8t.apps.googleusercontent.com',
      );
      _googleSignInInitialized = true;
    }
  }

  void _initializeAuth() {
    _currentUser = Supabase.instance.client.auth.currentUser;
    notifyListeners();

    // Listen to auth state changes (cancel prior subscription on re-init)
    _authSubscription?.cancel();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (authState) {
        final event = authState.event;
        final session = authState.session;

        logI('Auth state changed event: $event');

        if (event == AuthChangeEvent.signedOut) {
          _currentUser = null;
          AuthNavigationHelper.clearCachedLoginState().ignore();
          logI('User explicitly signed out or deleted');
          notifyListeners();
        } else if (event == AuthChangeEvent.passwordRecovery) {
          logI(
            'Password recovery event received - routing to new password screen',
          );
          _currentUser = session?.user;
          notifyListeners();

          Future.microtask(() {
            import_app_routes.AppRoutes.router.go('/reset-password-new');
          });
        } else if (session != null) {
          _currentUser = session.user;
          AuthNavigationHelper.saveLoginSession(
            session.user.id,
            email: session.user.email,
          ).ignore();
          logI('User authenticated: ${_currentUser?.id}');
          notifyListeners();
        } else {
          // If session is null but it's NOT a signedOut or userDeleted event (e.g. initialSession during startup/offline),
          // do NOT clear our cached user or trigger a logout.
          // Only explicit signedOut or userDeleted events should sign the user out.
          logI(
            'Received $event with null session. Preserving local user state.',
          );
        }
      },
      onError: (error) {
        final errorStr = error.toString();
        if (errorStr.contains('Failed host lookup') ||
            errorStr.contains('SocketException') ||
            errorStr.contains('AuthRetryableFetchException') ||
            errorStr.contains('ClientException') ||
            error is SocketException) {
          logW('Network error in auth provider - waiting for connection...');
        } else {
          logE('Auth provider listener error', error: error);
        }
      },
    );
  }

  /// Sign up with email and password
  Future<User?> signUp({
    required String email,
    required String password,
    required String username,
  }) async {
    _isAuthenticating = true;
    notifyListeners();

    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) {
        setError(
          'No internet connection. Please connect to the internet to continue.',
        );
        return null;
      }

      await _ensureSupabaseInitialized();

      // 1. Pre-check username availability
      if (await _isUsernameTaken(username)) {
        setError('Username already taken. Please choose another.');
        return null;
      }

      logI('Attempting signup');

      final response = await Supabase.instance.client.auth
          .signUp(
            email: email,
            password: password,
            emailRedirectTo: AppLinks.authEmailConfirmationRedirectUrl,
            data: {
              'username': username,
              'full_name': username,
              'display_name': username,
            },
          )
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              throw const AuthException(
                'Connection timed out. Please check your internet connection and try again.',
                statusCode: '408',
              );
            },
          );

      final user = response.user;

      if (user != null) {
        _currentUser = user;
        return user;
      } else {
        return null;
      }
    } on AuthException catch (error) {
      String errorMessage = error.message;
      final status = error.statusCode;

      final isDatabaseError =
          status == '500' ||
          error.message.contains('Database error saving new user');

      if (isDatabaseError) {
        logI(
          'Signup caught expected concurrency/duplicate error (500): ${error.message}',
        );
        errorMessage =
            'Username or email might already be taken, or there is a temporary server issue.';
      } else {
        logW('Signup AuthException: $status - ${error.message}');

        if (status == '422') {
          if (error.message.contains('already registered')) {
            errorMessage = 'This email is already registered. Please sign in.';
          }
        } else {
          try {
            if (errorMessage.startsWith('{') &&
                errorMessage.contains('"message":')) {
              final match = RegExp(
                r'"message":"([^"]+)"',
              ).firstMatch(errorMessage);
              if (match != null) {
                errorMessage = match.group(1) ?? errorMessage;
              }
            }
          } catch (_) {}
        }
      }

      setError(errorMessage);
      return null;
    } catch (error, stackTrace) {
      if (error.runtimeType.toString().contains(
            'AuthRetryableFetchException',
          ) ||
          error.toString().contains('Database error saving new user')) {
        logW('Supabase 500 error caught. Check if trigger failed: $error');
        setError('Service temporarily unavailable. Please try again.');
      } else {
        setError('An unexpected error occurred. Please try again.');
        logE('Unexpected signup error', error: error, stackTrace: stackTrace);
      }
      return null;
    } finally {
      _isAuthenticating = false;
      notifyListeners();
    }
  }

  // ============================================================
  // VALIDATION HELPERS
  // ============================================================

  /// Validates an email address
  static bool isValidEmail(String email) {
    return RegExp(
      r"^[a-zA-Z0-9.+_-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]+",
    ).hasMatch(email);
  }

  /// Validates a password
  static bool validatePassword(String password) {
    return password.length >= 6;
  }

  /// Sign in with email and password
  Future<User?> signIn({
    required String email,
    required String password,
  }) async {
    _isAuthenticating = true;
    notifyListeners();

    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) {
        setError(
          'No internet connection. Please connect to the internet to continue.',
        );
        return null;
      }

      await _ensureSupabaseInitialized();

      logI('Attempting signin');

      final response = await Supabase.instance.client.auth
          .signInWithPassword(email: email, password: password)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              throw const AuthException(
                'Connection timed out. Please check your internet connection and try again.',
                statusCode: '408',
              );
            },
          );

      if (response.user != null) {
        logI('✓ Signin successful: ${response.user!.id}');
      }

      _currentUser = response.user;
      return response.user;
    } on AuthException catch (error) {
      setError(_handleAuthException(error));
      logE('Signin error', error: error);
      return null;
    } catch (error, stackTrace) {
      final errorStr = error.toString();
      if (errorStr.contains('SocketException') ||
          errorStr.contains('Connection timed out') ||
          errorStr.contains('Failed host lookup')) {
        setError(
          'Connection timed out. Please check your internet connection and try again.',
        );
      } else {
        setError('An unexpected error occurred. Please try again.');
      }
      logE('Unexpected signin error', error: error, stackTrace: stackTrace);
      return null;
    } finally {
      _isAuthenticating = false;
      notifyListeners();
    }
  }

  /// Sign in with Google
  Future<User?> signInWithGoogle() async {
    _isAuthenticating = true;
    notifyListeners();

    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) {
        setError(
          'No internet connection. Please connect to the internet to continue.',
        );
        return null;
      }

      await _ensureSupabaseInitialized();

      logI('Attempting Google Signin');

      await _ensureGoogleSignInInitialized();
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}

      // Trigger Google Sign-In flow
      final GoogleSignInAccount googleUser = await GoogleSignIn.instance
          .authenticate();

      logI('Google user obtained');

      // Get authentication details
      final GoogleSignInAuthentication googleAuth = googleUser.authentication;

      final String? idToken = googleAuth.idToken;

      if (idToken == null) {
        throw 'Failed to get Google ID token';
      }

      logI('Google tokens obtained, signing in to Supabase...');

      // Sign in to Supabase with Google credentials
      final response = await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );

      if (response.user != null) {
        logI('✓ Google signin successful: ${response.user!.id}');
      }

      _currentUser = response.user;
      return response.user;
    } on AuthException catch (error) {
      setError(_handleAuthException(error));
      logE('Supabase auth error during Google sign-in', error: error);
      return null;
    } catch (error, stackTrace) {
      String errorMsg = 'Failed to sign in with Google. Please try again.';
      if (error.toString().contains('cancelled') ||
          error.toString().contains('CANCELED') ||
          error.toString().contains('cancel')) {
        errorMsg = 'Google sign-in was cancelled';
      } else if (error.toString().contains('network')) {
        errorMsg = 'Network error. Please check your connection and try again.';
      }

      setError(errorMsg);
      logE('Google signin error', error: error, stackTrace: stackTrace);
      return null;
    } finally {
      _isAuthenticating = false;
      notifyListeners();
    }
  }

  /// Send password reset email
  Future<void> resetPassword({required String email}) async {
    setLoading(true);
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) {
        throw 'No internet connection. Please connect to the internet to continue.';
      }

      await _ensureSupabaseInitialized();

      logI('Sending password reset email');
      await Supabase.instance.client.auth
          .resetPasswordForEmail(
            email,
            redirectTo: AppLinks.authPasswordResetRedirectUrl,
          )
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              throw const AuthException(
                'Connection timed out. Please check your internet connection and try again.',
                statusCode: '408',
              );
            },
          );
      logI('✓ Password reset email sent');
    } on AuthException catch (error) {
      logE('Reset password error', error: error);
      throw _handleAuthException(error);
    } catch (error, stackTrace) {
      logE(
        'Unexpected reset password error',
        error: error,
        stackTrace: stackTrace,
      );
      throw 'Failed to send reset email. Please try again.';
    } finally {
      setLoading(false);
    }
  }

  /// Sign out cleanly with complete multi-account isolation
  Future<void> signOut() async {
    try {
      logI('Signing out user session');

      await _ensureSupabaseInitialized();

      final currentUserId =
          _currentUser?.id ?? Supabase.instance.client.auth.currentUser?.id;

      // 1. Proactively deactivate FCM token while user is still authenticated (satisfies RLS)
      if (currentUserId != null && currentUserId.isNotEmpty) {
        try {
          await FirebaseNotificationCore().deleteFCMToken(currentUserId);
        } catch (e) {
          logW('⚠️ Failed to deactivate FCM token during sign out: $e');
        }
      }

      // 2. Cancel all scheduled alarms, native notifications, and app badges for this user on this device
      try {
        await AlarmController.cancelAllUserAlerts();
        FirebaseNotificationCore().clearBadge();
      } catch (e) {
        logW('⚠️ Failed to cancel alarms during sign out: $e');
      }

      // 3. Clear PowerSync database and caches completely
      try {
        await PowerSyncService().clearLocalData(reinitialize: false);
      } catch (e) {
        logW('⚠️ Failed to clear PowerSync local data during sign out: $e');
      }

      // 4. Clear UniversalMediaService cache
      try {
        await UniversalMediaService().clearCache();
      } catch (e) {
        logW('⚠️ Failed to clear media cache during sign out: $e');
      }

      // 5. Sign out from Google first if signed in
      try {
        await GoogleSignIn.instance.disconnect();
      } catch (_) {}

      // 6. Terminate Supabase session
      await Supabase.instance.client.auth.signOut();
      await AuthNavigationHelper.clearCachedLoginState();
      _currentUser = null;
      logI(
        '✓ User signed out cleanly with complete device alarm/token/db isolation',
      );
      notifyListeners();
    } catch (error, stackTrace) {
      logE('Signout error', error: error, stackTrace: stackTrace);
      throw 'Failed to sign out. Please try again.';
    }
  }

  // ============================================================
  // HELPER METHODS
  // ============================================================

  /// Checks if a username is already taken via the security-definer availability RPC.
  Future<bool> _isUsernameTaken(String username) async {
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) return false;

      await _ensureSupabaseInitialized();

      final isAvailable = await Supabase.instance.client
          .rpc(
            'check_username_available',
            params: {'p_username': username.trim().toLowerCase()},
          )
          .timeout(const Duration(seconds: 4));

      if (isAvailable is bool) {
        return !isAvailable;
      }
      return false;
    } catch (e) {
      logW('Username availability check failed: $e');
      // If check fails (e.g. network), allow signup to proceed and let backend validations enforce uniqueness.
      return false;
    }
  }

  /// Handle Supabase auth exceptions
  String _handleAuthException(AuthException error) {
    final msg = error.message.toLowerCase();
    if (error is AuthRetryableFetchException ||
        msg.contains('socketexception') ||
        msg.contains('connection timed out') ||
        msg.contains('errno = 110') ||
        msg.contains('failed host lookup') ||
        msg.contains('network is unreachable') ||
        error.statusCode == '408') {
      return 'Connection timed out. Please check your internet connection and try again.';
    }

    switch (error.statusCode) {
      case '400':
        if (error.message.contains('already registered')) {
          return 'This email is already registered. Please sign in instead.';
        }
        return 'Invalid request. Please check your input.';
      case '401':
        return 'Invalid email or password. Please try again.';
      case '422':
        if (error.message.contains('email')) {
          return 'Invalid email format.';
        }
        if (error.message.contains('password')) {
          return 'Password must be at least 6 characters.';
        }
        return 'Please check your input and try again.';
      case '429':
        return 'Too many attempts. Please try again later.';
      case '500':
        if (error.message.contains('Database error saving new user')) {
          return 'Failed to create your profile. Please try signing in again.';
        }
        return 'Internal server error. Please try again later.';
      default:
        // Try to parse JSON from the message
        try {
          if (error.message.startsWith('{') &&
              error.message.contains('"message":')) {
            final Map<String, dynamic> jsonError = jsonDecode(error.message);
            return jsonError['message'] ?? error.message;
          }
        } catch (_) {}
        if (msg.contains('socketexception') ||
            msg.contains('clientexception')) {
          return 'Unable to connect to server. Please check your internet connection.';
        }
        return error.message;
    }
  }
}
