// ============================================================
// FILE: lib/core/deep_link_service.dart
// Handles all deep links including password reset
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import '../../widgets/logger.dart';
import '../../widgets/app_snackbar.dart';

class DeepLinkService {
  static final DeepLinkService _instance = DeepLinkService._internal();
  factory DeepLinkService() => _instance;
  DeepLinkService._internal();

  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;

  static String? pendingRoute;

  /// Consumes and clears any pending deep link route (used after splash transition)
  static String? consumePendingRoute() {
    final route = pendingRoute;
    pendingRoute = null;
    return route;
  }

  Uri? _lastHandledUri;
  DateTime? _lastHandledTime;

  /// Call this once in main.dart after runApp
  Future<void> initialize() async {
    // Handle link that launched the app (cold start)
    try {
      final initialLink = await _appLinks.getInitialLink();
      if (initialLink != null) {
        logI('Deep link on cold start: $initialLink');
        _handleLink(initialLink);
      }
    } catch (e) {
      logE('Error reading initial deep link', error: e);
    }

    // Handle links while app is already running (warm start)
    await _sub?.cancel();
    _sub = _appLinks.uriLinkStream.listen((uri) async {
      logI('Deep link received: ${uri.scheme}://${uri.host}${uri.path}');
      await _handleLink(uri);
    }, onError: (e) => logE('Deep link stream error', error: e));
  }

  Future<void> _handleLink(Uri uri) async {
    final now = DateTime.now();
    if (_lastHandledUri == uri &&
        _lastHandledTime != null &&
        now.difference(_lastHandledTime!).inMilliseconds < 1500) {
      logI('Ignoring duplicate deep link within 1.5s');
      return;
    }
    _lastHandledUri = uri;
    _lastHandledTime = now;

    logI(
      'Handling URI: scheme=${uri.scheme} host=${uri.host} path=${uri.path} hasQuery=${uri.hasQuery} hasFragment=${uri.hasFragment}',
    );

    // Supabase sends the reset link as:
    // com.timechart.app://reset-password#access_token=...&type=recovery
    // OR as a redirect from verify:
    // https://project.supabase.co/auth/v1/verify?token=...&redirect_to=com.timechart.app://reset-password

    final fragment =
        uri.fragment; // access_token=xxx&refresh_token=yyy&type=recovery
    final queryParams = uri.queryParameters;

    // Parse fragment as query params if present
    Map<String, String> params = {};
    if (fragment.isNotEmpty) {
      try {
        params = Uri.splitQueryString(fragment);
      } catch (e) {
        logW('Malformed deep link fragment ignored: $e');
      }
    }
    params.addAll(queryParams);

    final error = params['error'] ?? uri.queryParameters['error'];
    final errorDescription =
        params['error_description'] ?? uri.queryParameters['error_description'];

    if (error != null) {
      logW('Deep link error: $error ($errorDescription)');
      AppSnackbar.error(
        errorDescription ?? 'The link is invalid or has expired.',
      );
      return;
    }

    final type = params['type'];
    final accessToken = params['access_token'];

    logI('Link type=$type  hasAccessToken=${accessToken != null}');

    // ─────────────────────────────────────────────────────────────────────────
    // Helper to safely navigate to any route (or defer if on splash)
    // ─────────────────────────────────────────────────────────────────────────
    void safeNavigate(String route) {
      try {
        final currentLoc = AppRoutes
            .router
            .routerDelegate
            .currentConfiguration
            .uri
            .toString();
        logI('Deep link target: $route, current location: $currentLoc');
        if (currentLoc == '/splash' || currentLoc == '/') {
          pendingRoute = route;
          logI('Stored pending deep link route: $route (awaiting main nav)');
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            try {
              logI('Navigating to $route via deep link');
              AppRoutes.router.push(route);
            } catch (e) {
              logE('Failed to push route $route', error: e);
            }
          });
        }
      } catch (e) {
        pendingRoute = route;
      }
    }

    // 1. Password Reset / Recovery deep links:
    // Handles:
    // - timechart://reset-password#access_token=...&type=recovery
    // - com.timechart.app://reset-password
    // - https://timechart.com/reset-password
    final isResetAction =
        uri.host.toLowerCase().contains('reset-password') ||
        uri.path.toLowerCase().contains('reset-password') ||
        type == 'recovery';

    if (isResetAction) {
      if (accessToken != null) {
        try {
          final refreshToken = params['refresh_token'];
          if (refreshToken != null) {
            await Supabase.instance.client.auth
                .setSession(refreshToken)
                .timeout(const Duration(seconds: 10));
          } else {
            await Supabase.instance.client.auth
                .setSession(accessToken)
                .timeout(const Duration(seconds: 10));
          }
          logI('Recovery session set successfully via deep link');
        } catch (e) {
          logE('Failed to set recovery session from deep link', error: e);
        }
      }
      safeNavigate('/reset-password-new');
      return;
    }

    // 2. Auth confirmation / Login callback
    // timechart://login-callback
    // com.timechart.app://login-callback
    if (uri.host.toLowerCase().contains('login-callback') ||
        uri.path.toLowerCase().contains('login-callback')) {
      safeNavigate('/login-callback');
      return;
    }

    // 3. Task deep links:
    // https://timechart.com/task/<id>
    // timechart://task/<id>
    final taskId =
        extractActionIdentifier(uri, 'task') ??
        extractActionIdentifier(uri, 'day_task') ??
        extractActionIdentifier(uri, 'weekly_task');
    if (taskId != null && taskId.isNotEmpty) {
      safeNavigate('/task/$taskId');
      return;
    }

    // 4. Goal deep links:
    // https://timechart.com/goal/<id>
    // timechart://goal/<id>
    final goalId =
        extractActionIdentifier(uri, 'goal') ??
        extractActionIdentifier(uri, 'long_goal');
    if (goalId != null && goalId.isNotEmpty) {
      safeNavigate('/goal/$goalId');
      return;
    }

    // 5. Bucket deep links:
    // https://timechart.com/bucket/<id>
    // timechart://bucket/<id>
    final bucketId =
        extractActionIdentifier(uri, 'bucket') ??
        extractActionIdentifier(uri, 'bucket_model');
    if (bucketId != null && bucketId.isNotEmpty) {
      safeNavigate('/bucket/$bucketId');
      return;
    }

    // 6. Diary deep links:
    // https://timechart.com/diary/<id>
    // timechart://diary/<id>
    final diaryId =
        extractActionIdentifier(uri, 'diary') ??
        extractActionIdentifier(uri, 'diary_entry');
    if (diaryId != null && diaryId.isNotEmpty) {
      safeNavigate('/diary/$diaryId');
      return;
    }

    // 7. Shared items generic deep links:
    // https://timechart.com/shared/<postType>/<itemId>
    // timechart://shared/<postType>/<itemId>
    if (uri.host.toLowerCase() == 'shared' ||
        uri.pathSegments.contains('shared')) {
      final segments = uri.pathSegments.map((s) => s.toLowerCase()).toList();
      final idx = segments.indexOf('shared');
      if (idx != -1 && idx + 2 < uri.pathSegments.length) {
        final pType = uri.pathSegments[idx + 1];
        final itemId = uri.pathSegments[idx + 2];
        safeNavigate('/shared/$pType/$itemId');
        return;
      } else if (uri.host.toLowerCase() == 'shared' &&
          uri.pathSegments.length >= 2) {
        final pType = uri.pathSegments[0];
        final itemId = uri.pathSegments[1];
        safeNavigate('/shared/$pType/$itemId');
        return;
      }
    }

    // 8. Profile deep links:
    // https://timechart.com/profile/<userId>
    // timechart://profile/<userId>
    final profileId = extractActionIdentifier(uri, 'profile');
    if (profileId != null && profileId.isNotEmpty) {
      safeNavigate('/profile/$profileId');
      return;
    }

    // 9. Post deep links:
    // https://timechart.com/post/<postId>
    // timechart://post/<postId>
    final postId = extractActionIdentifier(uri, 'post');
    if (postId != null && postId.isNotEmpty) {
      safeNavigate('/post/$postId');
      return;
    }

    // 10. Community / Chat invite deep links:
    // https://timechart.com/join?c=<chatId>
    // https://timechart.com/join/<chatId>
    // timechart://join?c=<chatId>
    // timechart://join/<chatId>
    final joinId =
        extractActionIdentifier(uri, 'join') ??
        extractActionIdentifier(uri, 'chat');
    if (joinId != null && joinId.isNotEmpty) {
      safeNavigate('/join/$joinId');
      return;
    }

    // 11. Squad invite deep links:
    // https://timechart.com/squad?code=...
    // timechart://squad?code=...
    if (uri.host.toLowerCase() == 'squad' ||
        uri.pathSegments.contains('squad')) {
      safeNavigate('/squad');
      return;
    }

    // 12. Certificate / Profile Verification deep links:
    // https://timechart.com/verify/<userId>
    // timechart://verify/<userId>
    final verifyId = extractActionIdentifier(uri, 'verify');
    if (verifyId != null && verifyId.isNotEmpty) {
      safeNavigate('/verify/$verifyId');
      return;
    }
  }

  /// Strips trailing punctuation (e.g. commas, dots, quotes, brackets) often attached by chat messengers.
  static String? cleanIdentifier(String? raw) {
    if (raw == null) return null;
    var cleaned = raw.trim();
    while (cleaned.isNotEmpty &&
        (cleaned.endsWith(',') ||
            cleaned.endsWith('.') ||
            cleaned.endsWith(';') ||
            cleaned.endsWith(':') ||
            cleaned.endsWith('?') ||
            cleaned.endsWith('!') ||
            cleaned.endsWith("'") ||
            cleaned.endsWith('"') ||
            cleaned.endsWith('>') ||
            cleaned.endsWith(')'))) {
      cleaned = cleaned.substring(0, cleaned.length - 1).trim();
    }
    return cleaned.isEmpty ? null : cleaned;
  }

  /// Extracts target resource ID for an action (e.g. task, goal, bucket, diary, profile, post, join, verify)
  /// Handles:
  /// - Custom scheme: timechart://profile/123 -> host is 'profile', path is '123'
  /// - Custom scheme with query: timechart://join?c=ABC
  /// - Web URL: https://timechart.com/profile/123 -> host is 'timechart.com', path is 'profile/123'
  /// - Web URL with query: https://timechart.com/join?c=ABC
  static String? extractActionIdentifier(Uri uri, String action) {
    final act = action.toLowerCase();

    // 1. timechart://action/123 or timechart://action?c=123
    if (uri.host.toLowerCase() == act) {
      if (uri.pathSegments.isNotEmpty && uri.pathSegments.first.isNotEmpty) {
        return cleanIdentifier(uri.pathSegments.first);
      }
      final rawParam =
          uri.queryParameters['c'] ??
          uri.queryParameters['code'] ??
          uri.queryParameters['id'] ??
          uri.queryParameters['taskId'] ??
          uri.queryParameters['goalId'] ??
          uri.queryParameters['bucketId'] ??
          uri.queryParameters['diaryId'] ??
          uri.queryParameters['postId'] ??
          uri.queryParameters['userId'];
      return cleanIdentifier(rawParam);
    }

    // 2. https://timechart.com/action/123 or https://timechart.com/action?c=123
    final lowerSegments = uri.pathSegments.map((s) => s.toLowerCase()).toList();
    if (lowerSegments.contains(act)) {
      final idx = lowerSegments.indexOf(act);
      if (idx + 1 < uri.pathSegments.length &&
          uri.pathSegments[idx + 1].isNotEmpty) {
        return cleanIdentifier(uri.pathSegments[idx + 1]);
      }
      final rawParam =
          uri.queryParameters['c'] ??
          uri.queryParameters['code'] ??
          uri.queryParameters['id'] ??
          uri.queryParameters['taskId'] ??
          uri.queryParameters['goalId'] ??
          uri.queryParameters['bucketId'] ??
          uri.queryParameters['diaryId'] ??
          uri.queryParameters['postId'] ??
          uri.queryParameters['userId'];
      return cleanIdentifier(rawParam);
    }

    return null;
  }

  /// Resolves any external URI (timechart://..., https://timechart.com/..., etc.)
  /// into an internal app route path (e.g. '/post/123', '/profile/456').
  static String? resolveUriToAppPath(Uri uri) {
    try {
      final fragment = uri.fragment;
      Map<String, String> params = {};
      if (fragment.isNotEmpty) {
        try {
          params = Uri.splitQueryString(fragment);
        } catch (_) {}
      }
      params.addAll(uri.queryParameters);

      final type = params['type'];
      final isResetAction =
          uri.host.toLowerCase().contains('reset-password') ||
          uri.path.toLowerCase().contains('reset-password') ||
          type == 'recovery';
      if (isResetAction) return '/reset-password-new';

      if (uri.host.toLowerCase().contains('login-callback') ||
          uri.path.toLowerCase().contains('login-callback')) {
        return '/login-callback';
      }

      // 1. Post
      final postId =
          extractActionIdentifier(uri, 'post') ??
          extractActionIdentifier(uri, 'postdetail');
      if (postId != null && postId.isNotEmpty) {
        return '/post/$postId';
      }

      // 2. Task (Day Task / Weekly Task)
      final taskId =
          extractActionIdentifier(uri, 'task') ??
          extractActionIdentifier(uri, 'day_task') ??
          extractActionIdentifier(uri, 'weekly_task');
      if (taskId != null && taskId.isNotEmpty) {
        return '/task/$taskId';
      }

      // 3. Goal
      final goalId =
          extractActionIdentifier(uri, 'goal') ??
          extractActionIdentifier(uri, 'long_goal');
      if (goalId != null && goalId.isNotEmpty) {
        return '/goal/$goalId';
      }

      // 4. Bucket
      final bucketId =
          extractActionIdentifier(uri, 'bucket') ??
          extractActionIdentifier(uri, 'bucket_model');
      if (bucketId != null && bucketId.isNotEmpty) {
        return '/bucket/$bucketId';
      }

      // 5. Diary
      final diaryId =
          extractActionIdentifier(uri, 'diary') ??
          extractActionIdentifier(uri, 'diary_entry');
      if (diaryId != null && diaryId.isNotEmpty) {
        return '/diary/$diaryId';
      }

      // 6. Shared
      if (uri.host.toLowerCase() == 'shared' ||
          uri.pathSegments.contains('shared')) {
        final segments = uri.pathSegments.map((s) => s.toLowerCase()).toList();
        final idx = segments.indexOf('shared');
        if (idx != -1 && idx + 2 < uri.pathSegments.length) {
          final pType = cleanIdentifier(uri.pathSegments[idx + 1]);
          final itemId = cleanIdentifier(uri.pathSegments[idx + 2]);
          if (pType != null && itemId != null) return '/shared/$pType/$itemId';
        } else if (uri.host.toLowerCase() == 'shared' &&
            uri.pathSegments.length >= 2) {
          final pType = cleanIdentifier(uri.pathSegments[0]);
          final itemId = cleanIdentifier(uri.pathSegments[1]);
          if (pType != null && itemId != null) return '/shared/$pType/$itemId';
        }
      }

      // 7. Profile
      final profileId = extractActionIdentifier(uri, 'profile');
      if (profileId != null && profileId.isNotEmpty) {
        return '/profile/$profileId';
      }

      // 8. Join / Community
      final joinId =
          extractActionIdentifier(uri, 'join') ??
          extractActionIdentifier(uri, 'chat');
      if (joinId != null && joinId.isNotEmpty) {
        return '/join/$joinId';
      }

      // 9. Squad
      if (uri.host.toLowerCase() == 'squad' ||
          uri.pathSegments.contains('squad')) {
        return '/squad';
      }

      // 10. Verify
      final verifyId = extractActionIdentifier(uri, 'verify');
      if (verifyId != null && verifyId.isNotEmpty) {
        return '/verify/$verifyId';
      }
    } catch (e) {
      logE('Error resolving URI to app path: $uri', error: e);
    }
    return null;
  }

  /// Resolves any external URI into the corresponding Widget, if valid.
  static Widget? resolveUriToWidget(Uri uri) {
    final path = resolveUriToAppPath(uri);
    if (path == null) return null;
    return AppRoutes.resolveAppPathToWidget(path);
  }

  void dispose() {
    _sub?.cancel();
  }
}
