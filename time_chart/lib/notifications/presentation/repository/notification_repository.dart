// ============================================================
// FILE: lib/notifications/presentation/repository/notification_repository.dart
// COMPLETE REWRITE — circular dependency removed
//
// FIX 2: markAsRead() no longer calls FirebaseNotificationCore.
//         Badge updates are the provider's responsibility.
// ============================================================

import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../widgets/logger.dart';
import '../models/notification_model.dart';

class NotificationRepository {
  final _powerSync = PowerSyncService();
  SupabaseClient get _supabase => Supabase.instance.client;

  static const String _tableInbox = 'notifications';
  static const String _tokenTable = 'fcm_tokens';

  // Cache to prevent redundant platform channel calls
  static String? _cachedDeviceInfo;
  static String? _cachedAppVersion;

  /// Ensures Supabase session has not expired so all RPC and table queries succeed without 401s
  Future<void> _ensureFreshSession() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session != null &&
          (session.isExpired ||
              SupabaseService.isSessionExpiringSoon(session) ||
              (session.expiresAt != null &&
                  session.expiresAt! <
                      (DateTime.now().millisecondsSinceEpoch / 1000) + 60))) {
        final result = await SupabaseService.refreshSessionLocked(
          _supabase,
          forceRefresh: true,
        );
        if (result.session != null) {
          logI('🔑 NotificationRepository: Refreshed Supabase session');
        } else if (result.error != null) {
          logW(
            '⚠️ NotificationRepository session refresh warning: ${result.error}',
          );
        }
      }
    } catch (e) {
      logW('⚠️ NotificationRepository session refresh warning: $e');
    }
  }

  // ============================================================
  // FCM TOKEN MANAGEMENT
  // ============================================================

  Future<bool> saveFCMToken({
    required String userId,
    required String token,
    String? deviceInfo,
    String? appVersion,
  }) async {
    try {
      final now = DateTime.now().toIso8601String();
      final deviceInfoData = deviceInfo ?? await _getDeviceInfo();
      final appVersionData = appVersion ?? await _getAppVersion();
      final platform = _getPlatform();

      // 1. Deactivate this token if it belonged to another user previously (via SECURITY DEFINER RPC to bypass RLS)
      try {
        await _supabase.rpc('claim_fcm_token', params: {'p_token': token});
      } catch (e) {
        logW('⚠️ Non-critical claim_fcm_token RPC: $e');
      }
      try {
        await _supabase
            .from(_tokenTable)
            .update({'is_active': false, 'updated_at': now})
            .eq('token', token)
            .neq('user_id', userId);
      } catch (e) {
        logW('⚠️ Non-critical deactivation of old device token: $e');
      }

      // 2. Deactivate any PREVIOUS tokens for THIS user on the same platform
      // to guarantee only 1 active token exists per user/device and prevent duplicate pushes
      try {
        await _supabase
            .from(_tokenTable)
            .update({'is_active': false, 'updated_at': now})
            .eq('user_id', userId)
            .eq('platform', platform)
            .neq('token', token);
      } catch (e) {
        logW('⚠️ Non-critical deactivation of previous user tokens: $e');
      }

      final existing = await _supabase
          .from(_tokenTable)
          .select('id, token')
          .eq('user_id', userId)
          .eq('token', token)
          .maybeSingle();

      if (existing != null) {
        await _supabase
            .from(_tokenTable)
            .update({
              'platform': platform,
              'device_info': deviceInfoData,
              'app_version': appVersionData,
              'is_active': true,
              'updated_at': now,
            })
            .eq('id', existing['id'] as String);
        logI('✓ FCM token updated');
      } else {
        try {
          await _supabase.from(_tokenTable).insert({
            'id': const Uuid().v4(),
            'user_id': userId,
            'token': token,
            'platform': platform,
            'device_info': deviceInfoData,
            'app_version': appVersionData,
            'is_active': true,
            'created_at': now,
            'updated_at': now,
          });
          logI('✓ FCM token saved');
        } on PostgrestException catch (e) {
          if (e.code == '23505') {
            await _supabase
                .from(_tokenTable)
                .update({
                  'platform': platform,
                  'device_info': deviceInfoData,
                  'app_version': appVersionData,
                  'is_active': true,
                  'updated_at': now,
                })
                .eq('user_id', userId)
                .eq('token', token);
            logI('✓ FCM token updated (conflict handled)');
          } else {
            rethrow;
          }
        }
      }
      return true;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('SocketException') ||
          msg.contains('Failed host lookup') ||
          msg.contains('HandshakeException')) {
        logI('📡 Save FCM token: network unavailable (deferred)');
        return false;
      }
      logE('❌ Save FCM token error', error: e);
      return false;
    }
  }

  Future<bool> removeFCMToken(String userId) async {
    try {
      await _supabase
          .from(_tokenTable)
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', userId);
      try {
        await _supabase.rpc('remove_fcm_token', params: {'p_user_id': userId});
      } catch (_) {}
      logI('✓ FCM token deactivated for $userId');
      return true;
    } catch (e) {
      logE('❌ Remove FCM token error', error: e);
      return false;
    }
  }

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String _ensureUuid(String? rawId) {
    if (rawId == null || rawId.trim().isEmpty) return const Uuid().v4();
    final clean = rawId.trim();
    if (_uuidRegex.hasMatch(clean)) return clean;
    return const Uuid().v5(Namespace.url.value, clean);
  }

  // ============================================================
  // INBOX — WRITE
  // ============================================================

  Future<void> saveToInbox({
    required String userId,
    required String type,
    required String title,
    required String body,
    required Map<String, dynamic> data,
    DateTime? createdAt,
    String? id,
  }) async {
    try {
      // 🛡️ Do NOT save any call notifications into inbox
      final t = type.toLowerCase();
      if (t == 'incoming_call' ||
          t == 'call_cancelled' ||
          t == 'call_ended' ||
          t == 'missed_call') {
        logI('ℹ️ Suppressed call notification from inbox: type=$type');
        return;
      }

      final notificationId = _ensureUuid(id);

      // Deduplication check 1: already exists by ID in local inbox
      final existingById = await _powerSync.querySingle(
        'SELECT id FROM $_tableInbox WHERE id = ?',
        parameters: [notificationId],
      );
      if (existingById != null) {
        logI(
          'ℹ️ Notification $notificationId already exists in inbox (deduplicated)',
        );
        return;
      }

      final resolvedTargetId =
          (data['target_id'] ??
                  data['targetId'] ??
                  data['task_id'] ??
                  data['taskId'] ??
                  data['bucket_id'] ??
                  data['goal_id'] ??
                  data['diary_id'] ??
                  '')
              .toString();

      // Deduplication check 2: identical notification (user_id, type, target) inserted within recent window
      final recentRows = await _powerSync.executeQuery(
        'SELECT id, created_at, notification_info FROM $_tableInbox WHERE user_id = ? AND (type = ? OR notification_info LIKE ?) ORDER BY created_at DESC LIMIT 5',
        parameters: [userId, type, '%"type":"$type"%'],
      );
      for (final row in recentRows) {
        final rawCreatedAt = row['created_at']?.toString();
        if (rawCreatedAt != null) {
          final parsed = DateTime.tryParse(rawCreatedAt);
          if (parsed != null &&
              DateTime.now()
                      .toUtc()
                      .difference(parsed.toUtc())
                      .abs()
                      .inMinutes <
                  10) {
            final rowInfo = row['notification_info']?.toString() ?? '';
            final isTargetMatch =
                resolvedTargetId.isNotEmpty &&
                rowInfo.contains(resolvedTargetId);
            final isContentMatch =
                resolvedTargetId.isEmpty &&
                (rowInfo.contains(title) || rowInfo.contains(body));
            if (isTargetMatch || isContentMatch) {
              logI(
                'ℹ️ Recent duplicate notification found in inbox: type=$type target=$resolvedTargetId (suppressed duplicate)',
              );
              return;
            }
          }
        }
      }

      final nowUtc = DateTime.now().toUtc();
      final candidateUtc = (createdAt ?? nowUtc).toUtc();
      final effectiveUtc =
          candidateUtc.isAfter(nowUtc.add(const Duration(minutes: 2)))
          ? nowUtc
          : candidateUtc;
      final createdTime = effectiveUtc.toIso8601String();

      final enrichedData = Map<String, dynamic>.from(data);
      enrichedData['id'] = notificationId;
      enrichedData['notification_id'] = notificationId;
      enrichedData['user_id'] = userId;
      enrichedData['userId'] = userId;
      enrichedData['type'] = type;
      if (resolvedTargetId.toString().isNotEmpty) {
        enrichedData['target_id'] = resolvedTargetId.toString();
        enrichedData['targetId'] = resolvedTargetId.toString();
      }

      final info = {
        'title': title,
        'body': body,
        'type': type,
        'data': enrichedData,
      };

      final payload = {
        'id': notificationId,
        'user_id': userId,
        'type': type,
        'notification_info': info,
        'is_read': 0,
        'read_at': null,
        'created_at': createdTime,
        'updated_at': createdTime,
        'metadata': {'source': 'fcm', 'platform': _getPlatform()},
      };

      await _powerSync.put(_tableInbox, payload);

      // Best effort remote sync
      try {
        final remotePayload = Map<String, dynamic>.from(payload);
        remotePayload['is_read'] = false;
        await _supabase.from(_tableInbox).upsert(remotePayload);
      } catch (e) {
        logW('Remote notification inbox upsert skipped: $e');
      }

      logI('✓ Notification saved to inbox: $notificationId');
    } catch (e, st) {
      logE('❌ saveToInbox error', error: e, stackTrace: st);
    }
  }

  Future<void> queueNotification({
    required String userId,
    required String type,
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    try {
      await _supabase.from('notification_queue').insert({
        'id': const Uuid().v4(),
        'user_id': userId,
        'type': type,
        'title': title,
        'body': body,
        'data': data ?? {},
        'status': 'pending',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      logI('✓ Notification queued for $userId');
    } catch (e, st) {
      logE('❌ queueNotification error', error: e, stackTrace: st);
    }
  }

  /// Purges transient VoIP calling signals (incoming_call, call_cancelled) from local database
  Future<void> purgeTransientCallNotifications() async {
    try {
      if (_powerSync.isInitialized) {
        await _powerSync.execute(
          "DELETE FROM $_tableInbox WHERE type IN ('incoming_call', 'call_cancelled', 'call_ended', 'missed_call')",
        );
      }
    } catch (_) {}
  }

  // ============================================================
  // INBOX — READ
  // ============================================================

  Stream<List<NotificationModel>> watchNotifications(
    String userId, {
    DateTime? before,
  }) {
    try {
      String query =
          "SELECT * FROM $_tableInbox WHERE user_id = ? AND type NOT IN ('incoming_call', 'call_cancelled', 'call_ended', 'missed_call')";
      final List<dynamic> params = [userId];

      if (before != null) {
        query += ' AND created_at < ?';
        params.add(before.toUtc().toIso8601String());
      }
      query += ' ORDER BY created_at DESC LIMIT 100';

      return _powerSync.watchQuery(query, parameters: params).map((results) {
        final items = results
            .map(
              (row) => NotificationModel.fromSyncedTable(
                Map<String, dynamic>.from(row),
              ),
            )
            .toList();
        items.sort(
          (a, b) => b.createdAt.toUtc().compareTo(a.createdAt.toUtc()),
        );
        return items;
      });
    } catch (e, st) {
      logE('❌ watchNotifications error', error: e, stackTrace: st);
      return Stream.value([]);
    }
  }

  Future<List<NotificationModel>> getNotifications(
    String userId, {
    DateTime? before,
    bool forceRemote = false,
  }) async {
    try {
      if (forceRemote) {
        try {
          await _ensureFreshSession();
          final remoteData = await _supabase
              .from(_tableInbox)
              .select('*')
              .eq('user_id', userId)
              .not(
                'type',
                'in',
                '("incoming_call","call_cancelled","call_ended","missed_call")',
              )
              .order('created_at', ascending: false)
              .limit(50);
          if (remoteData.isNotEmpty) {
            for (final item in remoteData) {
              final map = Map<String, dynamic>.from(item);
              map['is_read'] = (map['is_read'] == true || map['is_read'] == 1)
                  ? 1
                  : 0;
              await _powerSync.put(_tableInbox, map).catchError((_) {});
            }
            final items = remoteData
                .map(
                  (row) => NotificationModel.fromSyncedTable(
                    Map<String, dynamic>.from(row),
                  ),
                )
                .toList();
            items.sort(
              (a, b) => b.createdAt.toUtc().compareTo(a.createdAt.toUtc()),
            );
            return items;
          }
        } catch (e) {
          logW('Direct Supabase fetch fallback: $e');
        }
      }

      String query =
          "SELECT * FROM $_tableInbox WHERE user_id = ? AND type NOT IN ('incoming_call', 'call_cancelled', 'call_ended', 'missed_call')";
      final List<dynamic> params = [userId];

      if (before != null) {
        query += ' AND created_at < ?';
        params.add(before.toUtc().toIso8601String());
      }
      query += ' ORDER BY created_at DESC LIMIT 100';

      final results = await _powerSync.executeQuery(query, parameters: params);

      if (results.isNotEmpty) {
        final items = results
            .map(
              (row) => NotificationModel.fromSyncedTable(
                Map<String, dynamic>.from(row),
              ),
            )
            .toList();
        items.sort(
          (a, b) => b.createdAt.toUtc().compareTo(a.createdAt.toUtc()),
        );
        return items;
      }

      // If local database had no records, fetch from Supabase
      try {
        await _ensureFreshSession();
        final remoteData = await _supabase
            .from(_tableInbox)
            .select('*')
            .eq('user_id', userId)
            .not(
              'type',
              'in',
              '("incoming_call","call_cancelled","call_ended","missed_call")',
            )
            .order('created_at', ascending: false)
            .limit(50);
        if (remoteData.isNotEmpty) {
          for (final item in remoteData) {
            final map = Map<String, dynamic>.from(item);
            map['is_read'] = (map['is_read'] == true || map['is_read'] == 1)
                ? 1
                : 0;
            await _powerSync.put(_tableInbox, map).catchError((_) {});
          }
          final items = remoteData
              .map(
                (row) => NotificationModel.fromSyncedTable(
                  Map<String, dynamic>.from(row),
                ),
              )
              .toList();
          items.sort(
            (a, b) => b.createdAt.toUtc().compareTo(a.createdAt.toUtc()),
          );
          return items;
        }
      } catch (_) {}

      return [];
    } catch (e, st) {
      logE('❌ getNotifications error', error: e, stackTrace: st);
      return [];
    }
  }

  Future<int> getUnreadCount(String userId) async {
    try {
      final result = await _powerSync.querySingle(
        "SELECT COUNT(*) as count FROM $_tableInbox WHERE user_id = ? AND type NOT IN ('incoming_call', 'call_cancelled', 'call_ended', 'missed_call') AND (is_read = 0 OR is_read = false OR is_read IS NULL)",
        parameters: [userId],
      );
      return (result?['count'] as int?) ?? 0;
    } catch (e) {
      logE('❌ getUnreadCount error', error: e);
      return 0;
    }
  }

  // ============================================================
  // INBOX — DELETE / MARK READ (SEEN-AND-PURGE)
  // ============================================================

  Future<void> markAsRead(
    String notificationId, {
    bool silentIfNotFound = false,
  }) async {
    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId == null) return;
      await _ensureFreshSession();

      final nowIso = DateTime.now().toUtc().toIso8601String();

      // 1. Update locally in SQLite
      try {
        await _powerSync.updateWhere(
          _tableInbox,
          {'is_read': 1, 'read_at': nowIso},
          'id = ?',
          [notificationId],
        );
      } catch (_) {}

      // 2. Direct Cloud update in Supabase
      try {
        await _supabase
            .from(_tableInbox)
            .update({'is_read': true, 'read_at': nowIso, 'updated_at': nowIso})
            .eq('id', notificationId.trim())
            .eq('user_id', currentUserId);
      } catch (e) {
        logW('Direct markAsRead error: $e');
      }

      // 3. RPC call for clean server-side trigger resolution
      if (_uuidRegex.hasMatch(notificationId.trim())) {
        try {
          await _supabase.rpc(
            'mark_notification_read',
            params: {
              'p_notification_id': notificationId.trim(),
              'p_user_id': currentUserId,
            },
          );
        } catch (_) {
          try {
            await _supabase.rpc(
              'mark_notification_read',
              params: {'p_notification_id': notificationId.trim()},
            );
          } catch (_) {}
        }
      }

      _powerSync.clearCache();
      logI('✓ Notification marked as read: $notificationId');
    } catch (e, st) {
      logE('❌ markAsRead error', error: e, stackTrace: st);
    }
  }

  /// Permanently deletes notification from both local and cloud stores
  Future<void> deleteNotification(
    String notificationId, {
    bool silentIfNotFound = true,
  }) async {
    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId == null) return;
      await _ensureFreshSession();

      if (silentIfNotFound) {
        final existingRows = await _powerSync.executeQuery(
          'SELECT id FROM $_tableInbox WHERE id = ? AND user_id = ?',
          parameters: [notificationId, currentUserId],
        );
        if (existingRows.isEmpty) {
          return;
        }
      }

      // 1. Delete locally from SQLite
      try {
        await _powerSync.delete(_tableInbox, notificationId);
      } catch (_) {}

      // 2. Direct Cloud delete in Supabase
      try {
        await _supabase
            .from(_tableInbox)
            .delete()
            .eq('id', notificationId.trim())
            .eq('user_id', currentUserId);
      } catch (e) {
        logW('Direct notifications delete error: $e');
      }

      try {
        await _supabase
            .from('notification_queue')
            .delete()
            .eq('id', notificationId.trim())
            .eq('user_id', currentUserId);
      } catch (_) {}

      // 3. Cloud delete via RPC
      if (_uuidRegex.hasMatch(notificationId.trim())) {
        try {
          await _supabase.rpc(
            'fn_delete_user_notification',
            params: {
              'p_user_id': currentUserId,
              'p_notification_id': notificationId.trim(),
            },
          );
        } catch (rpcErr) {
          logW('RPC fn_delete_user_notification error: $rpcErr');
        }
      }

      _powerSync.clearCache();
      logI('✓ Notification deleted completely: $notificationId');
    } catch (e, st) {
      logE('❌ deleteNotification error', error: e, stackTrace: st);
    }
  }

  /// Cleans up any duplicate notifications with identical type within 15 minutes
  Future<void> deleteDuplicateNotifications(
    String userId,
    String type,
    DateTime createdAt,
  ) async {
    try {
      final rows = await _powerSync.executeQuery(
        'SELECT id, created_at FROM $_tableInbox WHERE user_id = ? AND (type = ? OR notification_info LIKE ?)',
        parameters: [userId, type, '%"type":"$type"%'],
      );
      final List<String> toDelete = [];
      for (final r in rows) {
        final raw = r['created_at']?.toString();
        if (raw != null) {
          final dt = DateTime.tryParse(raw);
          if (dt != null && (dt.difference(createdAt).inMinutes.abs() <= 15)) {
            toDelete.add(r['id'].toString());
          }
        }
      }
      if (toDelete.isNotEmpty) {
        await deleteNotifications(userId, toDelete);
      }
    } catch (_) {}
  }

  /// Permanently deletes all notifications for the given user from both local and cloud stores.
  Future<void> deleteAllNotifications(String userId) async {
    try {
      final currentUserId =
          Supabase.instance.client.auth.currentUser?.id ?? userId;
      if (currentUserId.isEmpty) return;
      await _ensureFreshSession();

      // 1. Fetch existing notification IDs to notify PowerSync engine and ensure chunked delete
      List<String> idsToDelete = [];
      try {
        final existingRows = await _powerSync.executeQuery(
          'SELECT id FROM $_tableInbox WHERE user_id = ?',
          parameters: [currentUserId],
        );
        idsToDelete = existingRows.map((r) => r['id'].toString()).toList();
      } catch (_) {}

      // 3. Delete all local records from SQLite
      try {
        await _powerSync.execute('DELETE FROM $_tableInbox WHERE user_id = ?', [
          currentUserId,
        ]);
      } catch (_) {}
      _powerSync.clearCache();

      // 4. Direct Supabase DELETE queries
      try {
        await _supabase.from(_tableInbox).delete().eq('user_id', currentUserId);
        await _supabase
            .from('notification_queue')
            .delete()
            .eq('user_id', currentUserId);
        logI('✓ Direct cloud notifications deletion succeeded');
      } catch (directErr) {
        logW('⚠️ Direct cloud deletion by user_id failed: $directErr');
      }

      // 5. Cloud Purge via RPC
      try {
        final res = await _supabase.rpc(
          'fn_delete_all_user_notifications',
          params: {'p_user_id': currentUserId},
        );
        logI('✓ RPC fn_delete_all_user_notifications succeeded: $res');
      } catch (rpcErr) {
        try {
          await _supabase.rpc('fn_delete_all_user_notifications', params: {});
        } catch (_) {}
        logW('⚠️ RPC fn_delete_all_user_notifications fallback: $rpcErr');
      }

      // 6. Explicit ID deletion fallback in batches of 50
      if (idsToDelete.isNotEmpty) {
        for (var i = 0; i < idsToDelete.length; i += 50) {
          final chunk = idsToDelete.sublist(
            i,
            (i + 50 > idsToDelete.length) ? idsToDelete.length : i + 50,
          );
          try {
            await _supabase
                .from(_tableInbox)
                .delete()
                .inFilter('id', chunk)
                .eq('user_id', currentUserId);
            await _supabase
                .from('notification_queue')
                .delete()
                .inFilter('id', chunk)
                .eq('user_id', currentUserId);
          } catch (_) {}
        }
      }

      logI('✓ All notifications deleted completely for user: $currentUserId');
    } catch (e, st) {
      logE('❌ deleteAllNotifications error', error: e, stackTrace: st);
    }
  }

  /// Permanently deletes specific notifications by IDs from local and cloud stores.
  Future<void> deleteNotifications(
    String userId,
    List<String> notificationIds,
  ) async {
    if (notificationIds.isEmpty) return;
    final currentUserId =
        Supabase.instance.client.auth.currentUser?.id ?? userId;
    if (currentUserId.isEmpty) return;
    await _ensureFreshSession();

    try {
      // 1. Delete from SQLite
      final placeholders = List.generate(
        notificationIds.length,
        (_) => '?',
      ).join(', ');
      await _powerSync.execute(
        'DELETE FROM $_tableInbox WHERE user_id = ? AND id IN ($placeholders)',
        [currentUserId, ...notificationIds],
      );
      _powerSync.clearCache();

      // 2. Direct batch delete from Supabase in batches of 50
      for (var i = 0; i < notificationIds.length; i += 50) {
        final chunk = notificationIds.sublist(
          i,
          (i + 50 > notificationIds.length) ? notificationIds.length : i + 50,
        );
        try {
          await _supabase
              .from(_tableInbox)
              .delete()
              .inFilter('id', chunk)
              .eq('user_id', currentUserId);
          await _supabase
              .from('notification_queue')
              .delete()
              .inFilter('id', chunk)
              .eq('user_id', currentUserId);
        } catch (e) {
          logW('Supabase batch delete error: $e');
        }
      }

      // 3. Call RPC fn_delete_user_notification for each valid UUID
      for (final id in notificationIds) {
        if (_uuidRegex.hasMatch(id.trim())) {
          try {
            await _supabase.rpc(
              'fn_delete_user_notification',
              params: {
                'p_user_id': currentUserId,
                'p_notification_id': id.trim(),
              },
            );
          } catch (_) {}
        }
      }

      logI('✓ Deleted ${notificationIds.length} notifications');
    } catch (e, st) {
      logE('❌ deleteNotifications error', error: e, stackTrace: st);
    }
  }

  /// Marks ALL unread notifications as read atomically in local SQLite and Supabase cloud.
  Future<void> markAllAsRead(String userId) async {
    final currentUserId =
        Supabase.instance.client.auth.currentUser?.id ?? userId;
    if (currentUserId.isEmpty) return;
    await _ensureFreshSession();

    final nowIso = DateTime.now().toUtc().toIso8601String();

    try {
      // 1. Fetch unread IDs to support chunked cloud fallback
      List<String> unreadIds = [];
      try {
        final rows = await _powerSync.executeQuery(
          "SELECT id FROM $_tableInbox WHERE user_id = ? AND (is_read = 0 OR is_read IS NULL)",
          parameters: [currentUserId],
        );
        unreadIds = rows.map((r) => r['id'].toString()).toList();
      } catch (_) {}

      // 2. Atomic SQLite update (single query, triggers one clean stream emission)
      await _powerSync.execute(
        "UPDATE $_tableInbox SET is_read = 1, read_at = ?, updated_at = ? WHERE user_id = ?",
        [nowIso, nowIso, currentUserId],
      );
      _powerSync.clearCache();

      // 3. Direct Cloud update in Supabase
      try {
        await _supabase
            .from(_tableInbox)
            .update({'is_read': true, 'read_at': nowIso, 'updated_at': nowIso})
            .eq('user_id', currentUserId);
        logI('✓ Direct cloud markAllAsRead succeeded');
      } catch (e) {
        logW('Direct Supabase bulk mark read failed: $e');
      }

      // 4. Primary Cloud update via RPC
      try {
        await _supabase.rpc(
          'mark_all_notifications_read',
          params: {'p_user_id': currentUserId},
        );
        logI('✓ RPC mark_all_notifications_read succeeded');
      } catch (rpcErr) {
        try {
          await _supabase.rpc('mark_all_notifications_read', params: {});
        } catch (_) {}
        logW('RPC mark_all_notifications_read fallback: $rpcErr');
      }

      // 5. Chunked cloud fallback if direct bulk update didn't cover everything
      if (unreadIds.isNotEmpty) {
        for (var i = 0; i < unreadIds.length; i += 50) {
          final chunk = unreadIds.sublist(
            i,
            (i + 50 > unreadIds.length) ? unreadIds.length : i + 50,
          );
          try {
            await _supabase
                .from(_tableInbox)
                .update({
                  'is_read': true,
                  'read_at': nowIso,
                  'updated_at': nowIso,
                })
                .inFilter('id', chunk)
                .eq('user_id', currentUserId);
          } catch (_) {}
        }
      }
    } catch (e, st) {
      logE('❌ markAllAsRead error', error: e, stackTrace: st);
    }
  }

  /// Marks specific notifications by ID as read atomically.
  Future<void> markIdsAsRead(
    String userId,
    List<String> notificationIds,
  ) async {
    if (notificationIds.isEmpty) return;
    final currentUserId =
        Supabase.instance.client.auth.currentUser?.id ?? userId;
    if (currentUserId.isEmpty) return;
    await _ensureFreshSession();

    final nowIso = DateTime.now().toUtc().toIso8601String();

    try {
      // 1. Atomic SQLite update
      final placeholders = List.generate(
        notificationIds.length,
        (_) => '?',
      ).join(', ');
      await _powerSync.execute(
        'UPDATE $_tableInbox SET is_read = 1, read_at = ?, updated_at = ? WHERE user_id = ? AND id IN ($placeholders)',
        [nowIso, nowIso, currentUserId, ...notificationIds],
      );
      _powerSync.clearCache();

      // 2. Direct cloud update in Supabase in batches of 50
      for (var i = 0; i < notificationIds.length; i += 50) {
        final chunk = notificationIds.sublist(
          i,
          (i + 50 > notificationIds.length) ? notificationIds.length : i + 50,
        );
        try {
          await _supabase
              .from(_tableInbox)
              .update({
                'is_read': true,
                'read_at': nowIso,
                'updated_at': nowIso,
              })
              .inFilter('id', chunk)
              .eq('user_id', currentUserId);
        } catch (e) {
          logW('Supabase direct markIdsAsRead error: $e');
        }
      }

      // 3. Individual RPC calls for each UUID
      for (final id in notificationIds) {
        if (_uuidRegex.hasMatch(id.trim())) {
          try {
            await _supabase.rpc(
              'mark_notification_read',
              params: {
                'p_notification_id': id.trim(),
                'p_user_id': currentUserId,
              },
            );
          } catch (_) {
            try {
              await _supabase.rpc(
                'mark_notification_read',
                params: {'p_notification_id': id.trim()},
              );
            } catch (_) {}
          }
        }
      }
      logI('✓ Marked ${notificationIds.length} notifications as read');
    } catch (e, st) {
      logE('❌ markIdsAsRead error', error: e, stackTrace: st);
    }
  }

  // ============================================================
  // PLATFORM HELPERS
  // ============================================================

  String _getPlatform() {
    if (kIsWeb) return 'web';
    try {
      if (Platform.isAndroid) return 'android';
      if (Platform.isIOS) return 'ios';
      if (Platform.isMacOS) return 'macos';
      return 'unknown';
    } catch (_) {
      return 'unknown';
    }
  }

  Future<String> _getDeviceInfo() async {
    if (_cachedDeviceInfo != null) return _cachedDeviceInfo!;
    try {
      final plugin = DeviceInfoPlugin();
      Map<String, dynamic> info = {};

      if (kIsWeb) {
        final w = await plugin.webBrowserInfo;
        info = {
          'browser': w.browserName.name,
          'platform': w.platform,
          'userAgent': w.userAgent,
        };
      } else if (Platform.isAndroid) {
        final a = await plugin.androidInfo;
        info = {
          'brand': a.brand,
          'model': a.model,
          'androidVersion': a.version.release,
          'sdkInt': a.version.sdkInt,
          'isPhysicalDevice': a.isPhysicalDevice,
        };
      } else if (Platform.isIOS) {
        final i = await plugin.iosInfo;
        info = {
          'name': i.name,
          'model': i.model,
          'systemVersion': i.systemVersion,
          'isPhysicalDevice': i.isPhysicalDevice,
        };
      }

      _cachedDeviceInfo = jsonEncode(info);
      return _cachedDeviceInfo!;
    } catch (e) {
      logW('⚠️ Could not get device info: $e');
      return jsonEncode({'error': 'unavailable'});
    }
  }

  Future<String> _getAppVersion() async {
    if (_cachedAppVersion != null) return _cachedAppVersion!;
    try {
      final pkg = await PackageInfo.fromPlatform();
      _cachedAppVersion = '${pkg.version}+${pkg.buildNumber}';
      return _cachedAppVersion!;
    } catch (e) {
      logW('⚠️ Could not get app version: $e');
      return 'unknown';
    }
  }
}
