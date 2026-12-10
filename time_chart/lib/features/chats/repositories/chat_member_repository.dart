import 'dart:async';
import 'dart:convert';
import 'package:time_chart/widgets/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';

class ChatMemberRepository {
  final SupabaseClient? _injectedSupabase;
  SupabaseClient get _supabase => _injectedSupabase ?? Supabase.instance.client;
  Future<SupabaseClient> get _supaClient async {
    final connectivity = await Connectivity().checkConnectivity();
    if (!connectivity.any((r) => r != ConnectivityResult.none)) {
      throw Exception('Offline');
    }
    return _supabase;
  }

  final PowerSyncService _powerSync;

  String? _currentUserId;

  ChatMemberRepository({SupabaseClient? supabase, PowerSyncService? powerSync})
    : _injectedSupabase = supabase,
      _powerSync = powerSync ?? PowerSyncService();

  void setCurrentUserId(String userId) {
    _currentUserId = userId;
  }

  String? get currentUserId =>
      _currentUserId ??
      (_injectedSupabase ?? SupabaseService().tryClient)?.auth.currentUser?.id;

  static const Set<String> _allowedSettingColumns = {
    'mute_until',
    'is_muted',
    'is_pinned',
    'is_archived',
    'is_blocked',
    'notification_level',
  };

  // ---------------------------------------------------------------------------
  // QUERIES
  // ---------------------------------------------------------------------------

  Future<ChatMemberModel?> getMyMembership(String chatId) async {
    final userId = currentUserId;
    if (userId == null) return null;

    try {
      if (_powerSync.isReady) {
        final row = await _powerSync.db.getOptional(
          r'SELECT * FROM chat_members WHERE chat_id = ? AND user_id = ?',
          [chatId, userId],
        );
        if (row != null) {
          return ChatMemberModel.fromJson(Map<String, dynamic>.from(row));
        }
      }

      final data = await _supabase
          .from('chat_members')
          .select()
          .eq('chat_id', chatId)
          .eq('user_id', userId)
          .maybeSingle();

      if (data != null) {
        return ChatMemberModel.fromJson(data);
      }
    } catch (e) {
      logE('Error fetching membership for $chatId', error: e);
    }
    return null;
  }

  Future<ChatMemberModel?> getMember(String chatId, String userId) async {
    if (!_powerSync.isReady) return null;
    final row = await _powerSync.db.getOptional(
      r'''
      SELECT 
        cm.*,
        p.username as username,
        p.profile_url as avatar_url,
        COALESCE(p.display_name, p.username, 'User ' || SUBSTR(cm.user_id, 1, 6)) as full_name
      FROM chat_members cm
      LEFT JOIN user_profiles p ON (cm.user_id = p.user_id OR cm.user_id = p.id)
      WHERE cm.chat_id = ? AND cm.user_id = ?
      ''',
      [chatId, userId],
    );
    if (row == null) return null;
    return ChatMemberModel.fromJson(Map<String, dynamic>.from(row));
  }

  Stream<List<ChatMemberModel>> watchChatMembers(String chatId) {
    if (!_powerSync.isReady) return Stream.value([]);
    return _powerSync.db
        .watch(
          r'''
      SELECT 
        cm.*,
        p.username as username,
        p.profile_url as avatar_url,
        COALESCE(p.display_name, p.username, 'User ' || SUBSTR(cm.user_id, 1, 6)) as full_name
      FROM chat_members cm
      LEFT JOIN user_profiles p ON (cm.user_id = p.user_id OR cm.user_id = p.id)
      WHERE cm.chat_id = ? AND cm.is_active = 1
      ORDER BY 
        CASE cm.role 
          WHEN 'owner' THEN 1 
          WHEN 'admin' THEN 2 
          ELSE 3 
        END,
        COALESCE(p.display_name, p.username) ASC
      ''',
          parameters: [chatId],
        )
        .map((rows) {
          return rows
              .map(
                (row) =>
                    ChatMemberModel.fromJson(Map<String, dynamic>.from(row)),
              )
              .toList();
        });
  }

  // ---------------------------------------------------------------------------
  // SETTINGS & ACTIONS
  // ---------------------------------------------------------------------------

  Future<void> updateMemberSetting({
    required String chatId,
    required String column,
    required dynamic value,
  }) async {
    if (!_allowedSettingColumns.contains(column)) {
      throw ArgumentError.value(column, 'column', 'Unsupported member setting');
    }
    final userId = currentUserId;
    if (userId == null) throw Exception("User not authenticated");

    final sqliteValue = value is bool ? (value ? 1 : 0) : value;

    // 1. Optimistic UI update in PowerSync
    try {
      await _powerSync.db.execute(
        'UPDATE chat_members SET $column = ?, updated_at = ? WHERE chat_id = ? AND user_id = ?',
        [sqliteValue, DateTime.now().toUtc().toIso8601String(), chatId, userId],
      );
    } catch (e) {
      logE('Error updating $column locally', error: e);
    }

    // 2. Sync to Supabase (native bools for Postgres boolean columns)
    try {
      await _supabase
          .from('chat_members')
          .update({
            column: value,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .match({'chat_id': chatId, 'user_id': userId});
    } catch (e) {
      logE('Error updating $column in Supabase', error: e);
      throw Exception("Failed to sync $column to server. Error: $e");
    }
  }

  Future<void> toggleMute(
    String chatId,
    bool isMuted, {
    Duration? muteDuration,
  }) async {
    if (isMuted && muteDuration != null) {
      final until = DateTime.now().add(muteDuration).toUtc().toIso8601String();
      await updateMemberSetting(
        chatId: chatId,
        column: 'mute_until',
        value: until,
      );
    } else {
      await updateMemberSetting(
        chatId: chatId,
        column: 'mute_until',
        value: null,
      );
    }
    await updateMemberSetting(
      chatId: chatId,
      column: 'is_muted',
      value: isMuted,
    );
  }

  Future<void> togglePin(String chatId, bool isPinned) async {
    await updateMemberSetting(
      chatId: chatId,
      column: 'is_pinned',
      value: isPinned,
    );
  }

  Future<void> toggleArchive(String chatId, bool isArchived) async {
    await updateMemberSetting(
      chatId: chatId,
      column: 'is_archived',
      value: isArchived,
    );
  }

  Future<void> toggleBlock(String chatId, bool isBlocked) async {
    await updateMemberSetting(
      chatId: chatId,
      column: 'is_blocked',
      value: isBlocked,
    );
  }

  Future<void> updateRole(
    String chatId,
    String targetUserId,
    String newRole,
  ) async {
    try {
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          r'UPDATE chat_members SET role = ?, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [
            newRole,
            DateTime.now().toUtc().toIso8601String(),
            chatId,
            targetUserId,
          ],
        );
      }
      await (await _supaClient)
          .from('chat_members')
          .update({'role': newRole})
          .match({'chat_id': chatId, 'user_id': targetUserId});
    } catch (e) {
      throw Exception("Failed to update member role. Error: $e");
    }
  }

  Future<void> updateMemberCustomTitle(
    String chatId,
    String targetUserId,
    String customTitle,
  ) async {
    try {
      if (_powerSync.isReady) {
        final row = await _powerSync.db.getOptional(
          'SELECT settings FROM chat_members WHERE chat_id = ? AND user_id = ?',
          [chatId, targetUserId],
        );
        Map<String, dynamic> settingsMap = {};
        if (row != null && row['settings'] != null) {
          try {
            settingsMap = row['settings'] is String
                ? jsonDecode(row['settings'] as String)
                : Map<String, dynamic>.from(row['settings'] as Map);
          } catch (_) {}
        }
        settingsMap['custom_title'] = customTitle;
        await _powerSync.db.execute(
          r'UPDATE chat_members SET settings = ?, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [
            jsonEncode(settingsMap),
            DateTime.now().toUtc().toIso8601String(),
            chatId,
            targetUserId,
          ],
        );
      }
    } catch (e) {
      logW('Local updateMemberCustomTitle error: $e');
    }

    try {
      final supa = await _supaClient;
      final existing = await supa.from('chat_members').select('settings').match(
        {'chat_id': chatId, 'user_id': targetUserId},
      ).maybeSingle();
      Map<String, dynamic> s = {};
      if (existing != null && existing['settings'] != null) {
        if (existing['settings'] is Map) {
          s = Map<String, dynamic>.from(existing['settings'] as Map);
        } else if (existing['settings'] is String) {
          try {
            s = jsonDecode(existing['settings'] as String);
          } catch (_) {}
        }
      }
      s['custom_title'] = customTitle;
      await supa
          .from('chat_members')
          .update({
            'settings': s,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .match({'chat_id': chatId, 'user_id': targetUserId});
    } catch (e) {
      logE('Supabase updateMemberCustomTitle error', error: e);
    }
  }

  Future<void> markAsRead(String chatId) async {
    final userId = currentUserId;
    if (userId == null) return;

    try {
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          r'UPDATE chat_members SET unread_count = 0, unread_mentions = 0, last_read_at = ? WHERE chat_id = ? AND user_id = ?',
          [DateTime.now().toUtc().toIso8601String(), chatId, userId],
        );
      }
    } catch (e) {
      logW('Local markAsRead error: $e');
    }

    try {
      await (await _supaClient).rpc(
        'mark_chat_as_read',
        params: {'p_chat_id': chatId, 'p_user_id': userId},
      );
    } catch (e) {
      logW('Remote mark_chat_as_read RPC error in ChatMemberRepository: $e');
      try {
        await (await _supaClient)
            .from('chat_members')
            .update({
              'unread_count': 0,
              'unread_mentions': 0,
              'last_read_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('chat_id', chatId)
            .eq('user_id', userId);
      } catch (err) {
        logE(
          'Remote markAsRead fallback error in ChatMemberRepository',
          error: err,
        );
      }
    }
  }

  Future<ChatResult<void>> addMembers(
    String chatId,
    List<String> userIds,
  ) async {
    try {
      final List<Map<String, dynamic>> membersToInsert = userIds
          .map(
            (userId) => {
              'chat_id': chatId,
              'user_id': userId,
              'role': 'member',
              'joined_at': DateTime.now().toUtc().toIso8601String(),
              'is_active': true,
            },
          )
          .toList();

      await (await _supaClient).from('chat_members').insert(membersToInsert);
      return ChatResult.success(null);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  Future<void> removeMember(String chatId, String targetUserId) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    try {
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chat_members SET is_active = 0, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [nowIso, chatId, targetUserId],
        );
      }
      try {
        await (await _supaClient)
            .from('chat_members')
            .update({'is_active': false, 'updated_at': nowIso})
            .match({'chat_id': chatId, 'user_id': targetUserId});
      } catch (supaErr) {
        logW('Supabase removeMember error: $supaErr');
      }
    } catch (e) {
      logE('Failed to remove member $targetUserId from $chatId', error: e);
      throw Exception("Failed to remove member. Error: $e");
    }
  }
}
