// ============================================================
// FILE: lib/notifications/core/firebase_notification_core.dart
// Core Firebase notification service
//
// FIX: removed the "[Category] " bracket prefix that was being prepended to
// every notification title. This is what produced the squared-off
// "[Leaderboard] 🌟 Leaderboard Update" look. Android already groups
// notifications by channel (which has its own visible name in system
// settings), and the in-app NotificationsScreen already renders a proper
// category chip from the raw `type` — the bracket text added nothing and
// was also computed independently (and inconsistently — see the Chat vs
// Social mismatch) on the server side in send-notification/index.ts, which
// has been fixed to match: neither side injects a bracket anymore.
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/supabase_service.dart';
import '../../config/env_config.dart';
import '../../widgets/logger.dart';
import '../../user_settings/providers/settings_provider.dart';
import '../presentation/widgets/firebase_options.dart';
import '../presentation/repository/notification_repository.dart';
import 'notification_avatar_helper.dart';
import 'notification_handler_interface.dart';
import 'notification_types.dart';
import '../handlers/generic_notification_handler.dart';
import '../../features/chats/repositories/chat_repository.dart';
import 'package:flutter_app_badger/flutter_app_badger.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../notifiations_alarm/alarm_controller.dart';
import '../../notifiations_alarm/alarm_manager_service.dart';
import 'notification_content_builder.dart';
import '../../Authentication/widgets/auth_navigation_helper.dart';
import '../../features/calling/providers/call_provider.dart';
import '../../features/calling/models/call_model.dart';
import '../../features/calling/repositories/call_session_repository.dart';

class FirebaseNotificationCore {
  static final FirebaseNotificationCore _instance =
      FirebaseNotificationCore._internal();

  late FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final NotificationRepository _repository = NotificationRepository();
  final NotificationRouter _router = NotificationRouter();

  bool _isInitialized = false;
  Future<void>? _initFuture;
  Future<NotificationSettings>? _permissionRequestFuture;
  String? _fcmToken;
  BuildContext? _context;

  factory FirebaseNotificationCore() => _instance;
  FirebaseNotificationCore._internal() {
    _chatRepo = ChatRepository();
  }

  late final ChatRepository _chatRepo;
  int _lastTotalUnread = 0;

  bool get isInitialized => _isInitialized;
  String? get fcmToken => _fcmToken;
  NotificationRouter get router => _router;

  // ============================================================
  // INITIALIZATION
  // ============================================================

  Future<void> initialize({BuildContext? context}) async {
    if (_isInitialized) {
      logI('✓ Firebase Notification Core already initialized');
      return;
    }

    if (_initFuture != null) {
      logI('⏳ Firebase Notification Core initialization already running, awaiting existing task...');
      return await _initFuture!;
    }

    final completer = Completer<void>();
    _initFuture = completer.future;

    try {
      _context = context;

      if (Firebase.apps.isEmpty) {
        logW('⚠️ Firebase not initialized. Initializing now (fallback)...');
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      _messaging = FirebaseMessaging.instance;

      NotificationSettings? settings;
      try {
        settings = await _requestPermissions();
        logI('📱 Notification permission: ${settings.authorizationStatus}');
      } catch (e) {
        logW('⚠️ Failed to request notification permission: $e, retrieving current settings...');
        try {
          settings = await _messaging.getNotificationSettings();
        } catch (_) {
          settings = null;
        }
      }

      if (settings != null &&
          settings.authorizationStatus == AuthorizationStatus.denied) {
        logW('⚠️ User denied notification permissions');
        _isInitialized = true;
        if (!completer.isCompleted) completer.complete();
        return;
      }

      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      await _initializeLocalNotifications();

      try {
        _fcmToken = await _messaging.getToken().timeout(
          const Duration(seconds: 10),
        );
        if (_fcmToken != null) {
          logI('✅ FCM Token obtained: ${_fcmToken!.substring(0, 20)}...');

          final user = SupabaseService.instance.client.auth.currentUser;
          if (user != null) {
            _saveFCMToken(_fcmToken!);
          }
        } else {
          logW('⚠️ FCM token is null - this may happen on simulator');
        }
      } catch (e) {
        logE('❌ Error getting FCM token (offline or timeout)', error: e);
      }

      _messaging.onTokenRefresh.listen((newToken) {
        _fcmToken = newToken;
        logI('🔄 FCM Token refreshed');
        _saveFCMToken(newToken);
      });

      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        logI('📬 App opened from terminated state via notification');
        Future.delayed(const Duration(milliseconds: 500), () {
          _handleNotificationTap(initialMessage);
        });
      }

      _isInitialized = true;
      logI('✅ Firebase Notification Core initialized successfully');

      _setupAuthListener();
      if (!completer.isCompleted) completer.complete();
    } catch (error, stackTrace) {
      logE(
        '❌ Firebase Notification Core init error',
        error: error,
        stackTrace: stackTrace,
      );
      _isInitialized = true;
      if (!completer.isCompleted) completer.complete();
    } finally {
      _initFuture = null;
    }
  }

  // ============================================================
  // AUTH LISTENER
  // ============================================================

  void _setupAuthListener() {
    SupabaseService.instance.client.auth.onAuthStateChange.listen(
      (data) {
        final session = data.session;
        if (session != null) {
          if (_fcmToken != null) {
            _saveFCMToken(_fcmToken!);
          }
        } else if (data.event == AuthChangeEvent.signedOut) {
          if (_fcmToken != null) {
            deleteFCMToken();
          }
        }
      },
      onError: (error) {
        if (error.toString().contains('Failed host lookup') ||
            error.toString().contains('SocketException') ||
            error is SocketException) {
          logW('⚠️ Network error in notification auth listener');
        } else {
          logE('❌ Notification auth listener error', error: error);
        }
      },
    );
  }

  // ============================================================
  // PERMISSIONS
  // ============================================================

  Future<NotificationSettings> _requestPermissions() async {
    if (_permissionRequestFuture != null) {
      logI('⏳ Notification permission request already running, awaiting existing request...');
      return await _permissionRequestFuture!;
    }

    final completer = Completer<NotificationSettings>();
    _permissionRequestFuture = completer.future;

    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        announcement: true,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );
      if (!completer.isCompleted) {
        completer.complete(settings);
      }
      return settings;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('already running') || errStr.contains('unknown')) {
        logW('⚠️ Notification permission request was already running on device. Getting current settings...');
        try {
          final currentSettings = await _messaging.getNotificationSettings();
          if (!completer.isCompleted) {
            completer.complete(currentSettings);
          }
          return currentSettings;
        } catch (settingsError) {
          logW('⚠️ Could not get current notification settings: $settingsError');
        }
      }
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
      rethrow;
    } finally {
      _permissionRequestFuture = null;
    }
  }

  // ============================================================
  // LOCAL NOTIFICATIONS
  // ============================================================

  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      // FIX: was '@drawable/ic_launcher_foreground' — that's the raw
      // foreground layer of an adaptive launcher icon (usually full
      // color, no proper alpha-only silhouette), which Android's status
      // bar can render as blank/garbled since status bar icons must be a
      // pure white-on-transparent shape. Every other notification call
      // site in this codebase already correctly uses '@drawable/ic_notification'
      // — this was the one place the plugin's own default init settings
      // pointed at the wrong resource, which is why the app icon was
      // reported missing/blank in the tray.
      '@drawable/ic_notification',
    );

    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      defaultPresentAlert: true,
      defaultPresentSound: true,
      defaultPresentBadge: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _onLocalNotificationTap,
    );

    await _createNotificationChannels();

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      try {
        final bool? notificationsGranted = await androidPlugin
            .requestNotificationsPermission();
        logI(
          '📱 Android Notifications permission granted: $notificationsGranted',
        );

        final bool? exactAlarmsGranted = await androidPlugin
            .requestExactAlarmsPermission();
        logI('📱 Android Exact Alarms permission granted: $exactAlarmsGranted');
        if (exactAlarmsGranted == false) {
          logW(
            '⚠️ Exact alarm permission was denied — scheduled alarms/notifications '
            'via zonedSchedule(AndroidScheduleMode.exactAllowWhileIdle) will silently '
            'fail to fire at the correct time on Android 12+. Surface this to the user '
            'in Settings so they know to grant it manually.',
          );
        }
      } catch (e) {
        logW(
          '⚠️ Error requesting Android notifications/exact alarm permissions: $e',
        );
      }
    }

    logI('✓ Local notifications initialized');
  }

  Future<void> _createNotificationChannels() async {
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidPlugin == null) return;

    for (final channel in NotificationChannels.channels) {
      await androidPlugin.createNotificationChannel(channel);
    }

    logI(
      '✓ ${NotificationChannels.channels.length} notification channels created',
    );
  }

  // ============================================================
  // MESSAGE HANDLERS
  // ============================================================

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    logI('📩 Foreground message received');
    logI('   Title: ${message.notification?.title}');
    logI('   Body: ${message.notification?.body}');
    logI('   Data: ${message.data}');

    final currentUserId = SupabaseService.instance.currentUserId;
    final msgUserId = (message.data['user_id'] ?? message.data['userId'])
        ?.toString();

    // Multi-account guard: if device has no logged-in user, or notification belongs to another account, drop it!
    if (currentUserId == null || currentUserId.isEmpty) {
      logI(
        '📵 Foreground notification dropped: device has no active logged-in user',
      );
      return;
    }
    if (msgUserId != null &&
        msgUserId.isNotEmpty &&
        msgUserId != currentUserId) {
      logI(
        '📵 Foreground notification dropped: message is for user $msgUserId, active user is $currentUserId',
      );
      return;
    }

    // Cancel any overlapping local alerts to prevent duplicate notifications
    try {
      await AlarmController.cancelOverlappingLocalAlerts(message.data);
    } catch (e) {
      logE(
        'Failed to cancel overlapping local alerts in foreground handler',
        error: e,
      );
    }

    // Fast path: incoming call in foreground
    final msgType = message.data['type']?.toString();
    if (msgType == 'incoming_call') {
      try {
        final call = CallModel.fromJson(message.data);
        if (_context != null) {
          final cp = _context!.read<CallProvider>();
          cp.handleIncomingCallFromNotification(call);
        }
      } catch (e) {
        logW('⚠️ Failed to parse incoming call in foreground: $e');
      }
      await _showIncomingCallNotification(message);
      return;
    } else if (msgType == 'call_cancelled' || msgType == 'call_ended') {
      final callId = (message.data['callId'] ?? message.data['id'])?.toString();
      if (callId != null && callId.isNotEmpty) {
        await _localNotifications.cancel(id: callId.hashCode & 0x7FFFFFFF);
      }
      if (_context != null) {
        try {
          final cp = _context!.read<CallProvider>();
          cp.endCall();
        } catch (_) {}
      }
      return;
    }

    final notificationData = NotificationData.fromRemoteMessage(message.data);

    try {
      final channelForSettings = _mapChannelForSettings(
        notificationData.notificationType,
      );
      final shouldSend = await settingsProvider.shouldSendNotification(
        channelForSettings,
      );

      if (!shouldSend) {
        logI(
          '📵 Notification suppressed by user settings: $channelForSettings',
        );
        return;
      }
    } catch (e) {
      logW('⚠️ Could not check notification settings: $e');
    }

    await _router.routeForeground(notificationData);

    updateBadgeCount();

    await _showLocalNotification(message);
  }

  Future<void> _handleNotificationTap(RemoteMessage message) async {
    logI('👆 Notification tapped');
    logI('   Data: ${message.data}');

    // Fast path: incoming call tap from background/terminated system tray
    final msgType = message.data['type']?.toString();
    if (msgType == 'incoming_call') {
      final callId = (message.data['callId'] ?? message.data['id'] ?? '').toString();
      if (callId.isNotEmpty) {
        await _localNotifications.cancel(id: callId.hashCode & 0x7FFFFFFF);
      }
      if (_context != null) {
        try {
          final cp = _context!.read<CallProvider>();
          final call = CallModel.fromJson(message.data);
          cp.handleIncomingCallFromNotification(call);
          _context!.pushNamed('callScreen');
        } catch (e) {
          logE('Failed to open incoming call on tap', error: e);
        }
      }
      return;
    } else if (msgType == 'call_cancelled' || msgType == 'call_ended') {
      final callId = (message.data['callId'] ?? message.data['id'])?.toString();
      if (callId != null && callId.isNotEmpty) {
        await _localNotifications.cancel(id: callId.hashCode & 0x7FFFFFFF);
      }
      return;
    }

    final notificationData = NotificationData.fromRemoteMessage(message.data);

    if (_context != null) {
      await _router.routeTap(_context!, notificationData);
    } else {
      logW('⚠️ No context available for notification tap navigation');
    }

    final id = message.data['id'] ?? message.data['notification_id'];
    if (id != null) {
      await _repository.deleteNotification(id.toString());
    }
  }

  void _onLocalNotificationTap(NotificationResponse response) {
    logI('👆 Local notification tapped: actionId=${response.actionId}');
    final actionId = response.actionId;

    if (actionId == 'decline_call') {
      if (response.payload != null) {
        try {
          final decoded = jsonDecode(response.payload!);
          final callId = (decoded['callId'] ?? decoded['id'])?.toString();
          if (callId != null && callId.isNotEmpty) {
            CallSessionRepository().updateCallStatus(callId, CallStatus.rejected);
          }
        } catch (e) {
          logW('Could not reject call from notification action: $e');
        }
      }
      return;
    } else if (actionId == 'accept_call') {
      if (response.payload != null && _context != null) {
        try {
          final decoded = jsonDecode(response.payload!);
          final cp = _context!.read<CallProvider>();
          final call = CallModel.fromJson(decoded);
          cp.handleIncomingCallFromNotification(call);
          cp.acceptIncomingCall();
          _context!.pushNamed('callScreen');
        } catch (e) {
          logE('Could not answer call from notification action: $e');
        }
      }
      return;
    }

    if (response.payload == null || _context == null) return;

    try {
      final decoded = jsonDecode(response.payload!);
      if (decoded is! Map<String, dynamic>) return;

      final msgType = decoded['type']?.toString();
      if (msgType == 'incoming_call') {
        final cp = _context!.read<CallProvider>();
        final call = CallModel.fromJson(decoded);
        cp.handleIncomingCallFromNotification(call);
        _context!.pushNamed('callScreen');
        return;
      }

      final notificationData = NotificationData.fromRemoteMessage(decoded);
      _router.routeTap(_context!, notificationData);

      final id = decoded['id'] ?? decoded['notification_id'];
      if (id != null) {
        _repository.deleteNotification(id.toString());
      }
    } catch (e) {
      logE('❌ Error parsing local notification payload', error: e);
    }
  }

  // ============================================================
  // SHOW LOCAL NOTIFICATION
  // ============================================================

  Future<void> _showIncomingCallNotification(RemoteMessage message) async {
    final callId = (message.data['callId'] ?? message.data['id'] ?? '').toString();
    final callerName = (message.data['caller_name'] ?? message.data['callerName'] ?? 'Someone').toString();
    final callType = (message.data['call_type'] ?? message.data['callType'] ?? 'audio').toString();
    final isVideo = callType.toLowerCase() == 'video' || message.data['is_video'] == true || message.data['is_video'] == 'true';
    final title = isVideo ? '📹 Incoming Video Call' : '📞 Incoming Voice Call';
    final body = '$callerName is calling you...';

    final avatarUrl = (message.data['caller_avatar'] ??
            message.data['callerAvatar'] ??
            message.data['avatar_url'] ??
            message.data['image'])
        ?.toString();
    AndroidBitmap<Object>? largeIcon;
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      largeIcon = await NotificationAvatarHelper.getCircularLargeIcon(avatarUrl);
    }

    final androidDetails = AndroidNotificationDetails(
      'calls',
      'Phone & Video Calls',
      channelDescription: 'Incoming voice and video call alerts and banners',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.call,
      fullScreenIntent: true,
      ongoing: true,
      autoCancel: false,
      timeoutAfter: 45000,
      playSound: true,
      enableVibration: true,
      icon: '@drawable/ic_notification',
      largeIcon: largeIcon ?? const DrawableResourceAndroidBitmap('@drawable/brand_logo'),
      actions: const [
        AndroidNotificationAction(
          'decline_call',
          'Decline',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          'accept_call',
          'Accept',
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final notifId = callId.isNotEmpty ? (callId.hashCode & 0x7FFFFFFF) : (message.messageId.hashCode & 0x7FFFFFFF);
    await _localNotifications.show(
      id: notifId,
      title: title,
      body: body,
      notificationDetails: details,
      payload: jsonEncode(message.data),
    );
  }

  /// ⭐ WhatsApp/Instagram-style avatar support:
  /// These are the notification types that are fundamentally "a person did
  /// something" rather than "the system is telling you something" — chat
  /// messages, mentions, follows, comments, competition invites, mentorship
  /// messages. For these, we replace the generic app-icon large icon with
  /// the sender's own circular profile photo, exactly like a real messaging
  /// app tray notification.
  bool _usesPersonAvatar(NotificationType type) {
    switch (type) {
      case NotificationType.chatNewMessage:
      case NotificationType.chatMention:
      case NotificationType.chatInviteReceived:
      case NotificationType.socialNewReaction:
      case NotificationType.socialNewComment:
      case NotificationType.socialNewReply:
      case NotificationType.socialNewFollower:
      case NotificationType.socialNewUnfollower:
      case NotificationType.mention:
      case NotificationType.competitionNewFollower:
      case NotificationType.competitionNewUnfollower:
      case NotificationType.competitionAddedAsMember:
      case NotificationType.mentorshipRequest:
      case NotificationType.mentorshipResponse:
      case NotificationType.mentorshipEncouragement:
      case NotificationType.menteeMilestone:
        return true;
      default:
        return false;
    }
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    final data = message.data;
    final notificationData = NotificationData.fromRemoteMessage(data);

    final customDisplay = await _router.getCustomDisplay(notificationData);

    final channelId =
        notificationData.channelId ??
        notificationData.notificationType.channelId;

    final String typeValue = notificationData.type;
    final String rawTitle =
        notification?.title ?? data['title']?.toString() ?? '';
    final String rawBody = notification?.body ?? data['body']?.toString() ?? '';

    // Resolve true item name (e.g. "📝 IA-1 Examination"), avoiding generated headlines like "🗓️ Day Task · Reminder"
    String itemName =
        (data['item_name'] ??
                data['task_name'] ??
                data['goal_name'] ??
                data['bucket_name'] ??
                '')
            .toString()
            .trim();
    if (itemName.isEmpty) {
      final candidate = (data['title'] ?? rawTitle).toString().trim();
      final bool isHeadline =
          candidate.contains('·') ||
          candidate.startsWith('Day Task') ||
          candidate.startsWith('Weekly Task') ||
          candidate.startsWith('Long Goal');
      if (!isHeadline && candidate.isNotEmpty) {
        itemName = candidate;
      }
    }

    final copy = NotificationContentBuilder.build(
      typeValue: typeValue,
      itemName: itemName,
      content: rawBody,
      extra: data,
    );

    final finalTitle = customDisplay?['title'] ?? copy.title;
    final finalBody = customDisplay?['body'] ?? copy.body;

    // Resolve avatar (if this notification type is people-driven and the
    // backend included a photo URL under any of these common key names —
    // kept in sync with what the SQL triggers + edge function actually
    // send: sender_avatar is the canonical key, the rest are fallbacks).
    AndroidBitmap<Object>? largeIcon;
    if (_usesPersonAvatar(notificationData.notificationType)) {
      final avatarUrl =
          (data['sender_avatar'] ??
                  data['avatar_url'] ??
                  data['image'] ??
                  data['photo_url'])
              ?.toString();
      largeIcon = await NotificationAvatarHelper.getCircularLargeIcon(
        avatarUrl,
      );
    }

    final androidDetails = AndroidNotificationDetails(
      channelId,
      NotificationChannels.getChannelName(channelId),
      channelDescription: NotificationChannels.getChannelDescription(channelId),
      importance: Importance.max,
      priority: Priority.max,
      icon:
          (customDisplay?['icon'] == '@mipmap/ic_notification' ||
              customDisplay?['icon'] == '@mipmap/launcher_icon' ||
              customDisplay?['icon'] == null)
          ? '@drawable/ic_notification'
          : customDisplay!['icon'] as String,
      largeIcon:
          largeIcon ??
          const DrawableResourceAndroidBitmap('@drawable/brand_logo'),
      when:
          message.sentTime?.millisecondsSinceEpoch ??
          DateTime.now().millisecondsSinceEpoch,
      showWhen: true,
      playSound: customDisplay?['playSound'] ?? true,
      enableVibration: customDisplay?['vibrate'] ?? true,
      tag: typeValue.isNotEmpty ? typeValue : null,
      styleInformation:
          customDisplay?['styleInformation'] ??
          BigTextStyleInformation(
            finalBody,
            htmlFormatBigText: true,
            contentTitle: finalTitle,
            htmlFormatContentTitle: true,
          ),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final notifTarget =
        (data['target_id'] ??
                data['targetId'] ??
                data['taskId'] ??
                data['goal_id'] ??
                data['bucket_id'] ??
                data['diary_id'] ??
                data['userId'])
            ?.toString();
    final notifId = notifTarget != null && notifTarget.isNotEmpty
        ? AlarmController.getDeterministicNotificationId(
            typeValue,
            notifTarget,
            data,
          )
        : ((message.messageId ?? typeValue).hashCode & 0x7FFFFFFF);

    // ⭐ Intercept online events for the 6 core offline modules if full-screen alarm is enabled
    if (!SettingsProvider().isInitialized) {
      await SettingsProvider().initialize();
    }
    final settings = SettingsProvider().notifications;
    final module = AlarmController.getModuleForType(typeValue);
    final isCoreModule = AlarmController.coreOfflineModules.contains(module);
    final bool useAlarm =
        settings.enabled &&
        settings.useAlarm &&
        isCoreModule &&
        settings.alarmModules.contains(module);

    if (useAlarm) {
      logI(
        '🚨 Intercepting online push as full-screen alarm for module: $module',
      );
      await AlarmManagerService.triggerImmediateAlarm(
        id: notifId,
        title: finalTitle,
        body: finalBody,
        payload: jsonEncode(data),
      );

      final userId =
          data['user_id'] ??
          data['userId'] ??
          Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        await _repository.saveToInbox(
          userId: userId.toString(),
          type: typeValue,
          title: finalTitle,
          body: finalBody,
          data: data,
          createdAt: message.sentTime ?? DateTime.now(),
          id: message.messageId,
        );
      }
      return;
    }

    await _localNotifications.show(
      id: notifId,
      title: finalTitle,
      body: finalBody,
      notificationDetails: details,
      payload: jsonEncode(data),
    );

    logI('✓ Local notification shown');

    final notifInboxId =
        (data['id'] ?? data['notification_id'] ?? message.messageId)
            ?.toString();
    final userId =
        data['user_id'] ??
        data['userId'] ??
        Supabase.instance.client.auth.currentUser?.id;
    if (userId != null) {
      await _repository.saveToInbox(
        userId: userId.toString(),
        type: typeValue,
        title: finalTitle,
        body: finalBody,
        data: data,
        createdAt: message.sentTime ?? DateTime.now(),
        id: notifInboxId,
      );
    }
  }

  String _mapChannelForSettings(NotificationType type) {
    switch (type.channelId) {
      case 'tasks':
        return 'tasks';
      case 'long_goals':
        return 'goals';
      case 'bucket_list':
        return 'goals';
      case 'diary':
        return 'diary';
      case 'chats':
        return 'chat';
      case 'calls':
        return 'calls';
      case 'likes':
      case 'comments':
      case 'follows':
      case 'mentions':
        return 'social';
      case 'analytics':
        return 'analytics';
      case 'competition':
        return 'competition';
      case 'mentoring':
        return 'mentoring';
      case 'system':
        return 'system';
      default:
        return 'system';
    }
  }

  // ============================================================
  // FCM TOKEN MANAGEMENT
  // ============================================================

  Future<void> _saveFCMToken(String token) async {
    try {
      final supabase = SupabaseService.instance;

      if (!supabase.isAuthenticated) {
        logI('⚠️ User not authenticated, skipping token save');
        return;
      }

      final userId = supabase.currentUserId!;

      final success = await _repository.saveFCMToken(
        userId: userId,
        token: token,
      );

      if (success) {
        logI('✓ FCM token saved to database with device info');
      } else {
        logI('ℹ️ Could not save FCM token (likely offline, will retry later)');
      }
    } catch (error) {
      if (error.toString().contains('Failed host lookup') ||
          error.toString().contains('SocketException') ||
          error.toString().contains('AuthRetryableFetchException') ||
          error.toString().contains('network unavailable')) {
        logI('ℹ️ Network offline, FCM token save deferred');
      } else {
        logE('❌ Save FCM token error', error: error);
      }
    }
  }

  Future<void> deleteFCMToken([String? explicitUserId]) async {
    try {
      final userId = explicitUserId ?? SupabaseService.instance.currentUserId;
      if (userId != null && userId.isNotEmpty) {
        await _repository.removeFCMToken(userId);
      }
      try {
        await _messaging.deleteToken();
      } catch (e) {
        logW('⚠️ Firebase deleteToken error: $e');
      }
      _fcmToken = null;

      logI('✓ FCM token deleted and deactivated');
    } catch (error) {
      logE('❌ Delete FCM token error', error: error);
    }
  }

  // ============================================================
  // BADGE MANAGEMENT (INTERNAL)
  // ============================================================

  Future<void> updateBadgeCount() async {
    try {
      final userId = SupabaseService.instance.currentUserId;
      if (userId == null) {
        FlutterAppBadger.removeBadge();
        return;
      }

      final chatUnread = await _chatRepo.getTotalUnreadCount(userId);
      final notifUnread = await _repository.getUnreadCount(userId);

      final total = chatUnread.toInt() + notifUnread;

      if (total != _lastTotalUnread) {
        _lastTotalUnread = total;
        if (total > 0) {
          FlutterAppBadger.updateBadgeCount(total);
          logD('🔢 App icon badge set to: $total');
        } else {
          FlutterAppBadger.removeBadge();
          logD('🔢 App icon badge removed');
        }
      }
    } catch (e) {
      logW('⚠️ Badge update failed: $e');
    }
  }

  void clearBadge() {
    _lastTotalUnread = 0;
    FlutterAppBadger.removeBadge();
  }

  // ============================================================
  // TOPIC SUBSCRIPTION
  // ============================================================

  Future<void> subscribeToTopic(String topic) async {
    try {
      await _messaging.subscribeToTopic(topic);
      logI('✓ Subscribed to topic: $topic');
    } catch (error) {
      logE('❌ Subscribe to topic error', error: error);
    }
  }

  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await _messaging.unsubscribeFromTopic(topic);
      logI('✓ Unsubscribed from topic: $topic');
    } catch (error) {
      logE('❌ Unsubscribe from topic error', error: error);
    }
  }

  // ============================================================
  // CONTEXT UPDATE
  // ============================================================

  void updateContext(BuildContext context) {
    _context = context;
  }

  // ============================================================
  // CLEANUP
  // ============================================================

  Future<void> dispose() async {
    await deleteFCMToken();
    _isInitialized = false;
    _context = null;
    logI('✓ Firebase Notification Core disposed');
  }
}

// ============================================================
// BACKGROUND MESSAGE HANDLER (Must be top-level function)
// ============================================================

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await EnvConfig.load();

  // 1. ALWAYS cancel any overlapping local alerts immediately!
  // This must execute first so local reminders are dismissed/cancelled right away,
  // before any network operations or multi-account checks.
  try {
    await AlarmController.cancelOverlappingLocalAlerts(message.data);
  } catch (e) {
    logE(
      'Failed to cancel overlapping local alerts in background handler',
      error: e,
    );
  }

  await SupabaseService().initialize();

  String? currentUserId = SupabaseService.instance.currentUserId;
  if (currentUserId == null || currentUserId.isEmpty) {
    try {
      final cached = await AuthNavigationHelper.getCachedLoginState();
      currentUserId = cached?['uid'];
    } catch (_) {}
  }
  final msgUserId = (message.data['user_id'] ?? message.data['userId'])
      ?.toString();

  // Multi-account guard: if device has no logged-in user, or notification belongs to another account, drop it!
  if (currentUserId == null || currentUserId.isEmpty) {
    logI(
      '📵 Background notification dropped: device has no active logged-in user',
    );
    return;
  }
  if (msgUserId != null && msgUserId.isNotEmpty && msgUserId != currentUserId) {
    logI(
      '📵 Background notification dropped: message is for user $msgUserId, active user is $currentUserId',
    );
    return;
  }

  logI('📨 Background message received: ${message.messageId}');

  // Fast path for incoming call banner and cancellation when app is in background or closed
  final msgType = message.data['type']?.toString();
  if (msgType == 'incoming_call') {
    logI('📞 Background incoming call received: ${message.data}');
    final localNotifications = FlutterLocalNotificationsPlugin();
    try {
      const androidSettings = AndroidInitializationSettings('@drawable/ic_notification');
      const initSettings = InitializationSettings(android: androidSettings);
      await localNotifications.initialize(settings: initSettings);
    } catch (_) {}

    final callId = (message.data['callId'] ?? message.data['id'] ?? '').toString();
    final callerName = (message.data['caller_name'] ?? message.data['callerName'] ?? 'Someone').toString();
    final callType = (message.data['call_type'] ?? message.data['callType'] ?? 'audio').toString();
    final isVideo = callType.toLowerCase() == 'video' || message.data['is_video'] == true || message.data['is_video'] == 'true';
    final title = isVideo ? '📹 Incoming Video Call' : '📞 Incoming Voice Call';
    final body = '$callerName is calling you...';

    final avatarUrl = (message.data['caller_avatar'] ??
            message.data['callerAvatar'] ??
            message.data['avatar_url'] ??
            message.data['image'])
        ?.toString();
    AndroidBitmap<Object>? largeIcon;
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      largeIcon = await NotificationAvatarHelper.getCircularLargeIcon(avatarUrl);
    }

    final androidDetails = AndroidNotificationDetails(
      'calls',
      'Phone & Video Calls',
      channelDescription: 'Incoming voice and video call alerts and banners',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.call,
      fullScreenIntent: true,
      ongoing: true,
      autoCancel: false,
      timeoutAfter: 45000,
      playSound: true,
      enableVibration: true,
      icon: '@drawable/ic_notification',
      largeIcon: largeIcon ?? const DrawableResourceAndroidBitmap('@drawable/brand_logo'),
      actions: const [
        AndroidNotificationAction(
          'decline_call',
          'Decline',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          'accept_call',
          'Accept',
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );

    final notifId = callId.isNotEmpty ? (callId.hashCode & 0x7FFFFFFF) : (message.messageId.hashCode & 0x7FFFFFFF);
    await localNotifications.show(
      id: notifId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(android: androidDetails),
      payload: jsonEncode(message.data),
    );
    return;
  } else if (msgType == 'call_cancelled' || msgType == 'call_ended') {
    final callId = (message.data['callId'] ?? message.data['id'])?.toString();
    if (callId != null && callId.isNotEmpty) {
      final localNotifications = FlutterLocalNotificationsPlugin();
      try {
        await localNotifications.cancel(id: callId.hashCode & 0x7FFFFFFF);
      } catch (_) {}
    }
    return;
  }

  // Ensure background isolate has notification handlers registered
  if (NotificationRouter().handlers.isEmpty) {
    NotificationRouter().registerHandler(GenericNotificationHandler());
  }

  final notificationData = NotificationData.fromRemoteMessage(message.data);

  await NotificationRouter().routeBackground(notificationData);

  try {
    final repo = NotificationRepository();
    final userId =
        message.data['user_id'] ??
        message.data['userId'] ??
        Supabase.instance.client.auth.currentUser?.id;
    if (userId != null) {
      final typeValue = notificationData.type;
      final rawTitle =
          message.notification?.title ?? message.data['title'] ?? '';
      final rawBody = message.notification?.body ?? message.data['body'] ?? '';
      final itemName =
          (message.data['item_name'] ?? message.data['title'] ?? rawTitle)
              .toString();
      final copy = NotificationContentBuilder.build(
        typeValue: typeValue,
        itemName: itemName,
        content: rawBody,
        extra: message.data,
      );

      final notifInboxId =
          (message.data['id'] ??
                  message.data['notification_id'] ??
                  message.messageId)
              ?.toString();
      await repo.saveToInbox(
        userId: userId.toString(),
        type: typeValue,
        title: copy.title,
        body: copy.body,
        data: message.data,
        createdAt: message.sentTime ?? DateTime.now(),
        id: notifInboxId,
      );

      final chatRepo = ChatRepository();
      final chatUnread = await chatRepo.getTotalUnreadCount(userId.toString());
      final notifUnread = await repo.getUnreadCount(userId.toString());
      final total = chatUnread.toInt() + notifUnread;

      try {
        if (total > 0) {
          FlutterAppBadger.updateBadgeCount(total);
        } else {
          FlutterAppBadger.removeBadge();
        }
        logI('✓ Background badge updated to: $total');
      } catch (badgeError) {
        logW(
          '⚠️ Badge update not available in background isolate (expected): $badgeError',
        );
      }

      // Check if user has full-screen alarm mode enabled for this module, or if this was a data-only push
      try {
        if (!SettingsProvider().isInitialized) {
          await SettingsProvider().initialize();
        }
        final settings = SettingsProvider().notifications;
        final module = AlarmController.getModuleForType(typeValue);
        final isCoreModule = AlarmController.coreOfflineModules.contains(
          module,
        );
        final bool useAlarm =
            settings.enabled &&
            settings.useAlarm &&
            isCoreModule &&
            settings.alarmModules.contains(module);

        final notifTarget =
            (message.data['target_id'] ??
                    message.data['targetId'] ??
                    message.data['taskId'] ??
                    message.data['goal_id'] ??
                    message.data['bucket_id'] ??
                    message.data['diary_id'] ??
                    message.data['userId'])
                ?.toString();
        final notifId = notifTarget != null && notifTarget.isNotEmpty
            ? AlarmController.getDeterministicNotificationId(
                typeValue,
                notifTarget,
                message.data,
              )
            : (message.messageId.hashCode & 0x7FFFFFFF);

        if (useAlarm) {
          logI(
            '🚨 Background: Intercepting push as full-screen alarm for module: $module',
          );
          final localNotifications = FlutterLocalNotificationsPlugin();
          try {
            await localNotifications.cancel(id: notifId, tag: typeValue);
          } catch (_) {}

          await AlarmManagerService.triggerImmediateAlarm(
            id: notifId,
            title: copy.title,
            body: copy.body,
            payload: jsonEncode(message.data),
          );
        } else if (message.notification == null) {
          final localNotifications = FlutterLocalNotificationsPlugin();
          try {
            const androidSettings = AndroidInitializationSettings(
              '@drawable/ic_notification',
            );
            const initSettings = InitializationSettings(
              android: androidSettings,
            );
            await localNotifications.initialize(settings: initSettings);
          } catch (_) {}
          final channelId =
              notificationData.channelId ??
              notificationData.notificationType.channelId;
          final androidDetails = AndroidNotificationDetails(
            channelId,
            NotificationChannels.getChannelName(channelId),
            channelDescription: NotificationChannels.getChannelDescription(
              channelId,
            ),
            importance: Importance.max,
            priority: Priority.max,
            icon: '@drawable/ic_notification',
            tag: typeValue.isNotEmpty ? typeValue : null,
            styleInformation: BigTextStyleInformation(
              copy.body,
              contentTitle: copy.title,
            ),
          );
          await localNotifications.show(
            id: notifId,
            title: copy.title,
            body: copy.body,
            notificationDetails: NotificationDetails(android: androidDetails),
            payload: jsonEncode(message.data),
          );
        }
      } catch (alarmPushErr) {
        logW(
          '⚠️ Background isolate alarm/notification check error: $alarmPushErr',
        );
      }
    }
  } catch (e) {
    logW('⚠️ Could not process background notification inbox & badge: $e');
  }
}
