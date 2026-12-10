// ============================================================
// FILE: lib/core/app_setup.dart
// Central setup file - Add new services/providers here
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';


import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';

import '../../Authentication/provider/auth_provider.dart';
import '../../ai_services/services/token_manager_service.dart';
import '../../ai_services/services/universal_ai_service.dart';
import '../../ai_services/services/offline_ai_upgrade_manager.dart';

import '../../features/chats/providers/chat_provider.dart';
import '../../features/chats/providers/chat_member_provider.dart';
import '../../features/chats/providers/chat_message_provider.dart';
import '../../features/chats/providers/chat_attachment_provider.dart';
import '../../features/chats/providers/chat_invite_provider.dart';
import '../../features/chats/providers/chat_ui_provider.dart';
import '../../features/chats/repositories/chat_repository.dart';
import '../../features/chats/repositories/chat_member_repository.dart';
import '../../features/chats/repositories/chat_message_repository.dart';
import '../../features/chats/repositories/chat_attachment_repository.dart';
import '../../features/chats/repositories/chat_invite_repository.dart';
import '../../features/calling/providers/call_provider.dart';
import '../../features/calling/services/incoming_call_coordinator.dart';

import '../../features/analytics/competition/providers/competition_provider.dart';
import '../../features/analytics/dashboard/providers/user_dashboard_provider.dart';
import '../../features/analytics/leaderboard/providers/user_stats_provider.dart';
import '../../features/analytics/mentoring/providers/mentorship_provider.dart';

import '../../features/personal/diary_model/providers/diary_provider.dart';
import '../../features/personal/category_model/providers/category_provider.dart';
import '../../features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import '../../features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import '../../features/personal/task_model/week_task/providers/week_task_provider.dart';
import '../../features/personal/bucket_model/providers/bucket_provider.dart';

import '../../features/social/saves/providers/save_provider.dart';
import '../../features/social/views/providers/post_view_provider.dart';
import '../../features/social/comments/providers/comment_provider.dart';
import '../../features/social/follow/providers/follow_provider.dart';
import '../../features/social/reactions/providers/reaction_provider.dart';
import '../../features/social/post/providers/post_provider.dart';
import '../../features/social/post/providers/post_ui_provider.dart';

import '../../notifications/notification_setup.dart';
import '../../notifications/presentation/providers/notification_provider.dart';
import '../../features/study_notes/notebook/providers/note_provider.dart';
import '../../features/time_promo/pomodoro/providers/pomodoro_provider.dart';
import '../../services/powersync_service.dart';
import '../../services/supabase_service.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../user_settings/providers/settings_provider.dart';
import '../../widgets/logger.dart';

/// Central app setup - manages all services and providers
/// THIS IS YOUR MAIN CONTROL CENTER - ADD ALL NEW PROVIDERS HERE
class AppSetup {
  // Singleton pattern - ensures only one instance exists
  static final AppSetup _instance = AppSetup._internal();
  factory AppSetup() => _instance;
  AppSetup._internal();

  // ============================================================
  // SERVICE INSTANCES (Lazy Initialization)
  // ============================================================
  SupabaseService? _supabase;
  PowerSyncService? _powerSync;
  NotificationSetup? _notificationSetup;
  UniversalAIService? _aiService;
  TokenManagerService? _tokenManager;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  // ============================================================
  // SERVICE GETTERS WITH VALIDATION
  // ============================================================

  SupabaseService get supabase {
    final instance = SupabaseService.instance;
    if (!instance.isInitialized) {
      throw Exception(
        'Supabase not initialized. Call initializeServices() first.',
      );
    }
    return instance;
  }

  PowerSyncService get powerSync {
    final instance = PowerSyncService();
    if (!instance.isInitialized) {
      throw Exception(
        'PowerSync not initialized. Call initializeServices() first.',
      );
    }
    return instance;
  }

  NotificationSetup get notificationSetup {
    if (_notificationSetup == null || !_notificationSetup!.isInitialized) {
      throw Exception('Notification system not initialized.');
    }
    return _notificationSetup!;
  }

  UniversalAIService get aiService {
    _aiService ??= UniversalAIService();
    return _aiService!;
  }

  TokenManagerService get tokenManager {
    _tokenManager ??= TokenManagerService();
    return _tokenManager!;
  }

  // ============================================================
  // INITIALIZATION (Called by AppInitializer)
  // ============================================================

  /// Initialize core services only
  /// Other services are initialized by AppInitializer
  Future<void> initializeServices() async {
    if (_isInitialized) {
      logI('✓ AppSetup already initialized');
      return;
    }

    try {
      logI('🚀 Initializing AppSetup...');

      // Supabase should already be initialized in main.dart
      _supabase = SupabaseService.instance;
      if (!_supabase!.isInitialized) {
        throw Exception('Supabase must be initialized before AppSetup');
      }
      logI('✓ Supabase service linked');

      // Initialize PowerSync (but don't connect sync yet)
      _powerSync = PowerSyncService();
      await _powerSync!.initialize();
      logI('✓ PowerSync service initialized');

      // Initialize AI Services (no external dependencies)
      _aiService = UniversalAIService();
      _tokenManager = TokenManagerService();
      await OfflineAiUpgradeManager().initialize();
      logI('✓ AI services prepared and offline upgrade manager active');

      _isInitialized = true;
      logI('✅ AppSetup initialization completed');
    } catch (e, stackTrace) {
      logE(
        '❌ AppSetup initialization failed',
        error: e,
        stackTrace: stackTrace,
      );
      _isInitialized = false;
      rethrow;
    }
  }

  /// Initialize Notification System
  /// Called separately by AppInitializer
  Future<void> initializeNotificationSystem({BuildContext? context}) async {
    try {
      _notificationSetup = NotificationSetup();
      await _notificationSetup!.initialize(context: context);
      logI('✓ Notification system initialized');
    } catch (e, stackTrace) {
      logE(
        '⚠️ Notification system initialization failed',
        error: e,
        stackTrace: stackTrace,
      );
      // Don't throw - app can work without notifications
      logI('⚠️ Continuing without notifications');
    }
  }

  /// Update notification context (call from main widget)
  void updateNotificationContext(BuildContext context) {
    if (_notificationSetup != null && _notificationSetup!.isInitialized) {
      _notificationSetup!.updateContext(context);
      logI('✓ Notification context updated');
    }
  }

  // ============================================================
  // PROVIDER SETUP
  // ============================================================

  /// Get all providers for the app
  /// ⭐ ADD NEW PROVIDERS HERE AS YOU CREATE THEM ⭐
  static List<SingleChildWidget> getProviders() {
    return [
      // Provide PowerSyncService instance WITHOUT triggering initialization here
      Provider<PowerSyncService>.value(value: PowerSyncService()),
      // ⭐ Auth Provider - MUST BE FIRST
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        lazy: true, // Lazy load to ensure Supabase is ready
      ),

      // ⭐ User Profile Provider
      ChangeNotifierProxyProvider<AuthProvider, ProfileProvider>(
        create: (_) => ProfileProvider(),
        update: (_, auth, provider) =>
            (provider ?? ProfileProvider())..updateAuth(auth),
        lazy: true, // Lazy load
      ),

      // ⭐ Day Task Provider
      ChangeNotifierProxyProvider<AuthProvider, DayTaskProvider>(
        create: (_) => DayTaskProvider(),
        update: (_, auth, provider) =>
            (provider ?? DayTaskProvider())..updateAuth(auth),
        lazy: true,
      ),
      // ⭐ Long Goals Provider
      ChangeNotifierProxyProvider<AuthProvider, LongGoalsProvider>(
        create: (_) => LongGoalsProvider(),
        update: (_, auth, provider) =>
            (provider ?? LongGoalsProvider())..updateAuth(auth),
        lazy: true,
      ),
      // ⭐ Week Task Provider
      ChangeNotifierProxyProvider<AuthProvider, WeekTaskProvider>(
        create: (_) => WeekTaskProvider(),
        update: (_, auth, provider) =>
            (provider ?? WeekTaskProvider())..updateAuth(auth),
        lazy: true,
      ),
      // ⭐ Category Provider
      ChangeNotifierProxyProvider<AuthProvider, CategoryProvider>(
        create: (_) => CategoryProvider(),
        update: (_, auth, provider) =>
            (provider ?? CategoryProvider())..updateAuth(auth),
        lazy: true,
      ),
      // ⭐ Bucket Provider
      ChangeNotifierProxyProvider<AuthProvider, BucketProvider>(
        create: (_) => BucketProvider(),
        update: (_, auth, provider) =>
            (provider ?? BucketProvider())..updateAuth(auth),
        lazy: true,
      ),

      // ⭐ Repositories
      Provider<ChatRepository>(create: (_) => ChatRepository()),

      // ⭐ Chats Provider (Chat 1/5)
      ChangeNotifierProxyProvider<AuthProvider, ChatProvider>(
        create: (_) => ChatProvider(
          chatRepo: ChatRepository(),
          memberRepo: ChatMemberRepository(),
        ),
        update: (_, auth, chatProvider) {
          final p = chatProvider!;
          final uid =
              auth.currentUser?.id ?? SupabaseService.instance.currentUserId;
          if (uid != null && uid.isNotEmpty) {
            p.initialize(userId: uid);
          } else if (!auth.isAuthenticated) {
            p.clear();
          }
          return p;
        },
        lazy: true,
      ),

      // ⭐ Chat Member Provider (Chat 2/5)
      ChangeNotifierProvider<ChatMemberProvider>(
        create: (_) => ChatMemberProvider(repository: ChatMemberRepository()),
        lazy: true,
      ),

      // ⭐ Chat Message Provider (Chat 3/5)
      ChangeNotifierProxyProvider<AuthProvider, ChatMessageProvider>(
        create: (_) => ChatMessageProvider(
          messageRepo: ChatMessageRepository(),
          chatRepo: ChatRepository(),
          memberRepo: ChatMemberRepository(),
        ),
        update: (_, auth, provider) {
          final p = provider!;
          final uid =
              auth.currentUser?.id ?? SupabaseService.instance.currentUserId;
          if (uid != null && uid.isNotEmpty) {
            p.initialize(userId: uid);
          } else if (!auth.isAuthenticated) {
            p.clear();
          }
          return p;
        },
        lazy: true,
      ),

      // ⭐ Chat Attachment Provider (Chat 4/5)
      ChangeNotifierProxyProvider<AuthProvider, ChatAttachmentProvider>(
        create: (_) => ChatAttachmentProvider(
          attachmentRepo: ChatAttachmentRepository(),
          chatRepo: ChatRepository(),
        ),
        update: (_, auth, provider) {
          if (auth.currentUser?.id != null && !provider!.initialized) {
            provider.initialize();
          }
          return provider!;
        },
        lazy: true,
      ),

      // ⭐ Chat Invite Provider (Chat 5/5)
      ChangeNotifierProvider<ChatInviteProvider>(
        create: (_) => ChatInviteProvider(repository: ChatInviteRepository()),
        lazy: true,
      ),

      // ⭐ Chat UI Provider
      ChangeNotifierProvider<ChatUIProvider>(
        create: (_) {
          final p = ChatUIProvider();
          // Defer initialization past frame 1 so it doesn't stall startup
          WidgetsBinding.instance.addPostFrameCallback((_) => p.initialize());
          return p;
        },
        lazy: true,
      ),

      // ⭐ Calling Provider (WebRTC Real-Time Calling)
      ChangeNotifierProxyProvider<AuthProvider, CallProvider>(
        create: (_) => CallProvider(),
        update: (_, auth, provider) {
          final p = provider ?? CallProvider();
          final uid = auth.currentUser?.id;
          if (uid != null) {
            p.initialize(userId: uid);
            IncomingCallCoordinator().initialize(p);
          } else {
            p.clear();
          }
          return p;
        },
        lazy: false,
      ),
      // ---------------------------------------------------------------------------

      // ⭐ Post Provider
      ChangeNotifierProvider<PostProvider>(
        create: (_) => PostProvider(),
        lazy: true,
      ),
      // ⭐ Comment Provider (links onCommentCountChanged to PostProvider)
      ChangeNotifierProxyProvider<PostProvider, CommentProvider>(
        create: (_) => CommentProvider(),
        update: (_, postProvider, commentProvider) {
          final cp = commentProvider ?? CommentProvider();
          cp.onCommentCountChanged = (postId, count) {
            postProvider.syncPostCommentCount(
              postId: postId,
              commentsCount: count,
            );
          };
          return cp;
        },
        lazy: true,
      ),
      // ⭐ Follow Provider
      ChangeNotifierProvider<FollowProvider>(
        create: (_) => FollowProvider(),
        lazy: true,
      ),
      // ⭐ Like Provider (links onPostReactionChanged to PostProvider)
      ChangeNotifierProxyProvider<PostProvider, ReactionProvider>(
        create: (_) => ReactionProvider(),
        update: (_, postProvider, reactionProvider) {
          final rp = reactionProvider ?? ReactionProvider();
          rp.onPostReactionChanged = (postId, userReaction, counts) {
            postProvider.syncPostReaction(
              postId: postId,
              userReaction: userReaction,
              reactionsCount: counts,
            );
          };
          return rp;
        },
        lazy: true,
      ),
      // ⭐ Post UI Provider
      ChangeNotifierProvider<PostUIProvider>(
        create: (_) => PostUIProvider(),
        lazy: true,
      ),
      // Save Provider (links onSaveStateChanged to PostProvider)
      ChangeNotifierProxyProvider<PostProvider, SaveProvider>(
        create: (_) => SaveProvider(),
        update: (_, postProvider, saveProvider) {
          final sp = saveProvider ?? SaveProvider();
          sp.onSaveStateChanged = (postId, isSaved) {
            postProvider.syncPostSave(postId: postId, hasSaved: isSaved);
          };
          return sp;
        },
        lazy: true,
      ),
      // ⭐ View Provider
      ChangeNotifierProvider<PostViewProvider>(
        create: (_) => PostViewProvider(),
        lazy: true,
      ),
      // ⭐ Diary Provider
      ChangeNotifierProxyProvider<AuthProvider, DiaryProvider>(
        create: (_) => DiaryProvider(),
        update: (_, auth, provider) {
          final diaryProvider = provider ?? DiaryProvider();
          if (auth.currentUser?.id != null) {
            diaryProvider.initialize(auth.currentUser!.id);
          } else {
            diaryProvider.clear();
          }
          return diaryProvider;
        },
        lazy: true,
      ),

      // ---------------------------------------------------------------------------
      // ⭐ Dashboard Providers
      ChangeNotifierProxyProvider<AuthProvider, UserDashboardProvider>(
        create: (_) => UserDashboardProvider(),
        update: (_, auth, provider) => provider!..updateAuth(auth),
        lazy: true,
      ),
      ChangeNotifierProxyProvider<AuthProvider, LeaderboardProvider>(
        create: (_) => LeaderboardProvider(),
        update: (_, auth, provider) {
          final p = provider ?? LeaderboardProvider();
          final uid = auth.currentUser?.id;
          // Defer: initialize only after the frame is rendered so it
          // never blocks startup or the splash-screen navigation path.
          if (uid != null && uid.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) => p.initialize());
          } else {
            p.reset();
          }
          return p;
        },
        // lazy: true — do NOT eagerly build before splash screen exits
        lazy: true,
      ),
      ChangeNotifierProxyProvider<AuthProvider, BattleChallengeProvider>(
        create: (_) => BattleChallengeProvider(),
        update: (_, auth, provider) {
          final p = provider ?? BattleChallengeProvider();
          final uid = auth.currentUser?.id;
          if (uid != null && uid.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => p.initialize(uid),
            );
          } else {
            p.reset();
          }
          return p;
        },
        // lazy: true — defer until the screen that needs it is pushed
        lazy: true,
      ),

      ChangeNotifierProxyProvider<AuthProvider, MentorshipProvider>(
        create: (_) => MentorshipProvider(),
        update: (_, auth, provider) {
          final p = provider ?? MentorshipProvider();
          final uid = auth.currentUser?.id;
          if (uid != null && uid.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => p.initialize(uid),
            );
          } else {
            p.clear();
          }
          return p;
        },
        // lazy: true — defer until the mentorship screen is shown
        lazy: true,
      ),
      // ---------------------------------------------------------------------------

      // ⭐ Notification Provider
      ChangeNotifierProxyProvider<AuthProvider, NotificationProvider>(
        create: (_) => NotificationProvider(),
        update: (_, auth, provider) => provider!..updateAuth(auth),
        lazy: true,
      ),
      // ⭐ Settings Provider
      ChangeNotifierProvider<SettingsProvider>(
        create: (_) => SettingsProvider(),
        lazy: true,
      ),
      // ⭐ Cyber Notes Provider
      ChangeNotifierProvider<NoteProvider>(
        create: (_) => NoteProvider(),
        lazy: true,
      ),
      // ⭐ Cyber Pomodoro Provider
      ChangeNotifierProvider<PomodoroProvider>(
        create: (_) => PomodoroProvider(),
        lazy: true,
      ),
      // 🎓 StudyBook Academic Providers
      ChangeNotifierProvider<StudyLibraryProvider>(
        create: (_) => StudyLibraryProvider(),
        lazy: true,
      ),
    ];
  }

  // ============================================================
  // SERVICE STATUS
  // ============================================================

  /// Get status of all services
  Map<String, bool> getServicesStatus() {
    return {
      'Supabase': _supabase?.isInitialized ?? false,
      'PowerSync': _powerSync?.isInitialized ?? false,
      'PowerSync Sync': _powerSync?.isSyncConnected ?? false,
      'Notification System': _notificationSetup?.isInitialized ?? false,
      'AI Service': _aiService != null,
      'Token Manager': _tokenManager != null,
    };
  }

  /// Print service status to console
  void printStatus() {
    logI('📊 Service Status:');
    final status = getServicesStatus();
    status.forEach((service, isActive) {
      final icon = isActive ? '✅' : '❌';
      logI('  $icon $service: ${isActive ? 'Active' : 'Inactive'}');
    });

    // Print notification handlers if available
    if (_notificationSetup != null && _notificationSetup!.isInitialized) {
      logI('\n📋 Notification Handlers:');
      for (final handler in _notificationSetup!.handlers) {
        logI('  • ${handler.handlerId}');
      }
    }
  }

  /// Get detailed service info
  Map<String, dynamic> getDetailedStatus() {
    return {
      'services': getServicesStatus(),
      'notification_handlers': _notificationSetup?.handlers.length ?? 0,
      'fcm_token': _notificationSetup?.fcmToken != null,
      'ai_provider': _aiService?.currentProvider.name,
    };
  }

  // ============================================================
  // CLEANUP & RESET
  // ============================================================

  /// Reset all services (useful for logout or testing)
  Future<void> reset() async {
    try {
      logI('🔄 Resetting AppSetup...');

      // Disconnect PowerSync
      final powerSync = PowerSyncService();
      if (powerSync.isSyncConnected) {
        await powerSync.disconnectSync();
      }

      // Delete FCM token
      if (_notificationSetup != null && _notificationSetup!.isInitialized) {
        await _notificationSetup!.deleteFCMToken();
      }

      // Clear AI caches
      if (_aiService != null) {
        _aiService!.clearCache();
      }

      // Don't dispose singleton services, just mark as not initialized
      _isInitialized = false;

      logI('✅ AppSetup reset completed');
    } catch (e, stackTrace) {
      logE('❌ AppSetup reset failed', error: e, stackTrace: stackTrace);
    }
  }

  /// Dispose all services (only call when app is closing)
  Future<void> dispose() async {
    try {
      logI('🗑️ Disposing AppSetup services...');

      await reset();

      // Dispose notification system
      if (_notificationSetup != null) {
        await _notificationSetup!.dispose();
      }

      // Dispose AI services
      if (_tokenManager != null) {
        _tokenManager!.dispose();
      }

      // Clear service references
      _supabase = null;
      _powerSync = null;
      _notificationSetup = null;
      _aiService = null;
      _tokenManager = null;

      _isInitialized = false;

      logI('✅ AppSetup disposed');
    } catch (e, stackTrace) {
      logE('❌ AppSetup disposal failed', error: e, stackTrace: stackTrace);
    }
  }

  // ============================================================
  // NOTIFICATION HELPERS
  // ============================================================

  /// Subscribe to notification topic
  Future<void> subscribeToNotificationTopic(String topic) async {
    if (_notificationSetup != null && _notificationSetup!.isInitialized) {
      await _notificationSetup!.subscribeToTopic(topic);
      logI('✓ Subscribed to topic: $topic');
    } else {
      logW('⚠️ Cannot subscribe - notification system not initialized');
    }
  }

  /// Unsubscribe from notification topic
  Future<void> unsubscribeFromNotificationTopic(String topic) async {
    if (_notificationSetup != null && _notificationSetup!.isInitialized) {
      await _notificationSetup!.unsubscribeFromTopic(topic);
      logI('✓ Unsubscribed from topic: $topic');
    } else {
      logW('⚠️ Cannot unsubscribe - notification system not initialized');
    }
  }

  /// Get FCM token
  String? get fcmToken {
    if (_notificationSetup != null && _notificationSetup!.isInitialized) {
      return _notificationSetup!.fcmToken;
    }
    return null;
  }

  // ============================================================
  // DEBUGGING
  // ============================================================

  /// Print complete debug info
  void printDebugInfo() {
    logI('\n═══════════════════════════════════════════');
    logI('🔍 AppSetup Debug Information');
    logI('═══════════════════════════════════════════');

    printStatus();

    logI('\n📦 Service Details:');
    final details = getDetailedStatus();
    details.forEach((key, value) {
      logI('  • $key: $value');
    });

    final token = fcmToken;
    logI(
      '\n🔔 FCM Token: ${token != null && token.isNotEmpty ? 'registered (len=${token.length})' : 'none'}',
    );

    logI('═══════════════════════════════════════════\n');
  }
}
