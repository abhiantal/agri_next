// ============================================================
// FILE: lib/notifications/presentation/providers/notification_provider.dart
// COMPLETE REWRITE
//
// FIX 2: Badge updateBadgeCount() called HERE after repo operations,
//         NOT inside the repository. Provider owns badge lifecycle.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../widgets/logger.dart';
import '../../../Authentication/provider/auth_provider.dart';
import '../models/notification_model.dart';
import '../repository/notification_repository.dart';
import '../../core/notification_types.dart';
import '../../core/notification_content_builder.dart';
import '../../notification_setup.dart';
import '../../core/firebase_notification_core.dart';

class NotificationProvider extends ChangeNotifier {
  final NotificationRepository _repository;

  List<NotificationModel> _notifications = [];
  bool _isLoading = true;
  String? _error;
  StreamSubscription<List<NotificationModel>>? _subscription;
  String? _currentUserId;
  bool _isDisposed = false;

  NotificationProvider({NotificationRepository? repository})
    : _repository = repository ?? NotificationRepository() {
    _init();
  }

  // ── Getters ───────────────────────────────────────────────────
  List<NotificationModel> get notifications => _notifications;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasNotifications => _notifications.isNotEmpty;

  // In-app notifications support read vs unread status
  int get unreadCount => _notifications.where((n) => !n.isRead).length;
  bool get hasUnread => unreadCount > 0;

  // ── Init ──────────────────────────────────────────────────────
  List<NotificationModel> _deduplicate(List<NotificationModel> items) {
    if (items.isEmpty) return items;
    final List<NotificationModel> result = [];
    final Set<String> seenIds = {};
    final Set<String> seenSemantics = {};

    for (final notif in items) {
      if (seenIds.contains(notif.id)) continue;
      seenIds.add(notif.id);

      final rawTitle = notif.title.trim();
      final resolvedTitle = (rawTitle.isNotEmpty && rawTitle.contains('·'))
          ? rawTitle
          : NotificationContentBuilder.build(
              typeValue: notif.type,
              itemName:
                  rawTitle.isNotEmpty &&
                      rawTitle.toLowerCase() != 'notification'
                  ? rawTitle
                  : '',
              extra: notif.payload,
            ).title;

      // Group near-simultaneous duplicate broadcasts within 30 minutes of each other
      final timeBucket =
          notif.createdAt.millisecondsSinceEpoch ~/ (1000 * 60 * 30);
      final target = notif.targetId ?? notif.payload['id'] ?? '';
      final semanticKey =
          '${notif.type}_${resolvedTitle.toLowerCase()}_${target}_$timeBucket';

      if (!seenSemantics.contains(semanticKey)) {
        seenSemantics.add(semanticKey);
        result.add(notif);
      }
    }
    return result;
  }

  void _init() {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        _currentUserId = user.id;
        _subscribeToNotifications(user.id);
      } else {
        _isLoading = false;
        _safeNotifyListeners();
      }
    } catch (_) {
      _isLoading = false;
      _safeNotifyListeners();
    }
  }

  /// Called by ChangeNotifierProxyProvider when AuthProvider changes
  void updateAuth(AuthProvider auth) {
    updateUserId(Supabase.instance.client.auth.currentUser?.id);
  }

  void updateUserId(String? userId) {
    if (userId == _currentUserId) return;
    _currentUserId = userId;
    _subscription?.cancel();
    _subscription = null;

    if (userId != null) {
      _notifications = [];
      _safeNotifyListeners();
      _subscribeToNotifications(userId);
    } else {
      _notifications = [];
      _isLoading = false;
      _error = null;
      _safeNotifyListeners();
    }
  }

  void _subscribeToNotifications(String userId) {
    // Purge transient VoIP calling signals from local inbox
    _repository.purgeTransientCallNotifications();

    if (_notifications.isEmpty) {
      _isLoading = true;
      _error = null;
      _safeNotifyListeners();
    }

    // Immediate snapshot load for fast initial render
    _repository
        .getNotifications(userId)
        .then((items) {
          if (!_isDisposed && _currentUserId == userId) {
            _notifications = _deduplicate(items);
            _isLoading = false;
            _error = null;
            _safeNotifyListeners();
          }
        })
        .catchError((_) {});

    _subscription?.cancel();
    _subscription = _repository
        .watchNotifications(userId)
        .listen(
          (data) {
            if (!_isDisposed && _currentUserId == userId) {
              _notifications = _deduplicate(data);
              _isLoading = false;
              _error = null;
              _safeNotifyListeners();
              logI('✅ Notifications: ${_notifications.length} items');
            }
          },
          onError: (e, st) {
            _error = e.toString();
            _isLoading = false;
            logE('❌ Notification stream error', error: e, stackTrace: st);
            _safeNotifyListeners();
          },
        );
  }

  Future<void> loadNotifications() => refresh();

  // ── Mark as read ──────────────────────────────────────────────
  Future<void> markAsRead(String notificationId) async {
    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index == -1) return;

    final item = _notifications[index];
    if (item.isRead) return;

    _notifications[index] = item.copyWith(isRead: true, readAt: DateTime.now());
    _safeNotifyListeners();

    try {
      await _repository.markAsRead(notificationId);
      logI('✓ Notification read: $notificationId');
      FirebaseNotificationCore().updateBadgeCount();
    } catch (e) {
      logE('❌ markAsRead failed', error: e);
    }
  }

  // ── Clear / Delete All ────────────────────────────────────────
  Future<void> clearAllNotifications() async {
    final uid = _currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    _notifications = [];
    _safeNotifyListeners();

    try {
      await _repository.deleteAllNotifications(uid);
      logI('✓ All notifications cleared');
      FirebaseNotificationCore().clearBadge();
    } catch (e) {
      logE('❌ clearAllNotifications failed', error: e);
    }
  }

  Future<void> deleteAllNotifications() => clearAllNotifications();

  /// Atomically marks notifications as read (either all or a filtered subset)
  Future<void> markAllAsRead({List<String>? specificIds}) async {
    final uid = _currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    final targetIds =
        specificIds ??
        _notifications.where((n) => !n.isRead).map((n) => n.id).toList();

    final targetSet = targetIds.toSet();

    // 1. Instant optimistic UI update
    if (specificIds == null) {
      for (int i = 0; i < _notifications.length; i++) {
        _notifications[i] = _notifications[i].copyWith(
          isRead: true,
          readAt: DateTime.now(),
        );
      }
    } else {
      for (int i = 0; i < _notifications.length; i++) {
        if (targetSet.contains(_notifications[i].id)) {
          _notifications[i] = _notifications[i].copyWith(
            isRead: true,
            readAt: DateTime.now(),
          );
        }
      }
    }
    _safeNotifyListeners();

    // 2. Atomic repository call
    try {
      if (specificIds == null) {
        await _repository.markAllAsRead(uid);
      } else if (targetIds.isNotEmpty) {
        await _repository.markIdsAsRead(uid, targetIds);
      }
      FirebaseNotificationCore().updateBadgeCount();
    } catch (e) {
      logE('❌ markAllAsRead failed', error: e);
    }
  }

  Future<void> deleteNotification(String notificationId) async {
    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index == -1) return;

    final targetNotif = _notifications[index];
    _notifications.removeAt(index);
    _safeNotifyListeners();

    try {
      await _repository.deleteNotification(notificationId);
      final uid =
          _currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        _repository
            .deleteDuplicateNotifications(
              uid,
              targetNotif.type,
              targetNotif.createdAt,
            )
            .catchError((e) {
              logW('⚠️ Failed to clean duplicate notifications: $e');
            });
      }
      FirebaseNotificationCore().updateBadgeCount();
    } catch (e) {
      logE('❌ deleteNotification error: $e');
    }
  }

  /// Deletes a specific list of notifications (e.g. all in a category filter)
  Future<void> deleteFilteredNotifications(List<String> notificationIds) async {
    if (notificationIds.isEmpty) return;
    final uid = _currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    final idSet = notificationIds.toSet();
    _notifications.removeWhere((n) => idSet.contains(n.id));
    _safeNotifyListeners();

    try {
      await _repository.deleteNotifications(uid, notificationIds);
      FirebaseNotificationCore().updateBadgeCount();
    } catch (e) {
      logE('❌ deleteFilteredNotifications error', error: e);
    }
  }

  // ── Tap handler ───────────────────────────────────────────────
  Future<void> handleTap(
    BuildContext context,
    NotificationModel notification,
  ) async {
    try {
      // Auto-delete notification on click/navigation as requested
      deleteNotification(notification.id);

      if (!context.mounted) return;

      final data = NotificationData(
        type: notification.type,
        title: notification.title,
        body: notification.body,
        data: notification.payload,
        userId: notification.userId,
        targetId: notification.targetId,
      );

      final handled = await notificationSetup.router.routeTap(context, data);
      if (!handled) {
        logW('⚠️ Unhandled tap for type: ${notification.type}');
      }
    } catch (e, st) {
      logE('❌ handleTap error', error: e, stackTrace: st);
    }
  }

  // ── Grouping helpers ──────────────────────────────────────────
  /// Groups [items] strictly chronologically into `Today`, `Yesterday`,
  /// `Earlier`, and (only if future-dated rows >5m ahead exist) `Upcoming`
  /// placed after past items so anomalous future timestamps never appear above `now`.
  static Map<String, List<NotificationModel>> groupChronologically(
    List<NotificationModel> items, {
    DateTime? now,
  }) {
    if (items.isEmpty) return {};

    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final skewCutoff = refNow.add(const Duration(minutes: 5));

    final todayList = <NotificationModel>[];
    final yesterdayList = <NotificationModel>[];
    final earlierList = <NotificationModel>[];
    final upcomingList = <NotificationModel>[];

    for (final notif in items) {
      final local = notif.createdAt.toLocal();
      final d = DateTime(local.year, local.month, local.day);
      if (local.isAfter(skewCutoff) && d.isAfter(today)) {
        upcomingList.add(notif);
      } else if (d.isAtSameMomentAs(today) || d.isAfter(today)) {
        todayList.add(notif);
      } else if (d.isAtSameMomentAs(yesterday)) {
        yesterdayList.add(notif);
      } else {
        earlierList.add(notif);
      }
    }

    int newestFirst(NotificationModel a, NotificationModel b) =>
        b.createdAt.toUtc().compareTo(a.createdAt.toUtc());
    int soonestFirst(NotificationModel a, NotificationModel b) =>
        a.createdAt.toUtc().compareTo(b.createdAt.toUtc());

    todayList.sort(newestFirst);
    yesterdayList.sort(newestFirst);
    earlierList.sort(newestFirst);
    upcomingList.sort(soonestFirst);

    return {
      if (todayList.isNotEmpty) 'Today': todayList,
      if (yesterdayList.isNotEmpty) 'Yesterday': yesterdayList,
      if (earlierList.isNotEmpty) 'Earlier': earlierList,
      if (upcomingList.isNotEmpty) 'Upcoming': upcomingList,
    };
  }

  Map<String, List<NotificationModel>> get groupedNotifications =>
      groupChronologically(_notifications);

  List<NotificationModel> getByType(String type) =>
      _notifications.where((n) => n.type == type).toList();

  List<NotificationModel> get todayNotifications {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _notifications.where((n) {
      final d = DateTime(n.createdAt.year, n.createdAt.month, n.createdAt.day);
      return d.isAtSameMomentAs(today);
    }).toList();
  }

  // ── Refresh ───────────────────────────────────────────────────
  Future<void> refresh() async {
    final uid = _currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      _currentUserId = uid;
      await _repository.purgeTransientCallNotifications();
      if (_notifications.isEmpty) {
        _isLoading = true;
        _safeNotifyListeners();
      }

      try {
        final remoteItems = await _repository.getNotifications(
          uid,
          forceRemote: true,
        );
        if (!_isDisposed && _currentUserId == uid) {
          _notifications = _deduplicate(remoteItems);
          _isLoading = false;
          _error = null;
          _safeNotifyListeners();
        }
      } catch (e) {
        logW('Refresh notifications error: $e');
      } finally {
        if (!_isDisposed) {
          _isLoading = false;
          _safeNotifyListeners();
        }
      }

      if (_subscription == null) {
        _subscribeToNotifications(uid);
      }
    }
  }

  void clear() {
    _notifications = [];
    _isLoading = false;
    _error = null;
    _safeNotifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  void _safeNotifyListeners() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
