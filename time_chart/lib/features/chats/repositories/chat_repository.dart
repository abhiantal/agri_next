import 'dart:async';
import 'dart:convert';
import 'package:time_chart/widgets/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_repository.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';

class ChatRepository {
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

  void setCurrentUserId(String userId) {
    _currentUserId = userId;
  }

  ChatRepository({SupabaseClient? supabase, PowerSyncService? powerSync})
    : _injectedSupabase = supabase,
      _powerSync = powerSync ?? PowerSyncService();

  PowerSyncService? getCurrentPowerSync() => _powerSync;

  Future<void> deleteChat(String chatId) async {
    try {
      final userId = currentUserId;
      if (userId != null) {
        await _powerSync.execute(
          'UPDATE chat_members SET is_active = 0 WHERE chat_id = ? AND user_id = ?',
          [chatId, userId],
        );
      }

      await (await _supaClient).rpc(
        'delete_chat',
        params: {'p_chat_id': chatId},
      );
    } catch (e) {
      logE('Error deleting chat: $chatId', error: e);
      rethrow;
    }
  }

  /// Completely dissolves and permanently deletes a group/community and its messages/members
  Future<void> dissolveOrDeleteChat(String chatId) async {
    try {
      // 1. Local SQLite PowerSync cleanup for instant UI updates
      if (_powerSync.isReady) {
        try {
          await _powerSync.db.execute(
            'DELETE FROM chat_messages WHERE chat_id = ?',
            [chatId],
          );
          await _powerSync.db.execute(
            'DELETE FROM chat_members WHERE chat_id = ?',
            [chatId],
          );
          await _powerSync.db.execute(
            'DELETE FROM chats WHERE id = ? OR community_id = ?',
            [chatId, chatId],
          );
        } catch (e) {
          logW('Local dissolveOrDeleteChat error: $e');
        }
      }

      // 2. Remote Supabase cleanup
      final supa = await _supaClient;
      try {
        // Delete sub-channels if community
        await supa.from('chats').delete().eq('community_id', chatId);
      } catch (_) {}

      try {
        await supa.from('chat_messages').delete().eq('chat_id', chatId);
      } catch (_) {}

      try {
        await supa.from('chat_members').delete().eq('chat_id', chatId);
      } catch (_) {}

      try {
        await supa.from('community_reports').delete().eq('chat_id', chatId);
      } catch (_) {}

      await supa.from('chats').delete().eq('id', chatId);
    } catch (e) {
      logE('Error dissolving/deleting chat: $chatId', error: e);
      rethrow;
    }
  }

  /// Transfers ownership of a group/community to a new user
  Future<void> transferOwnership({
    required String chatId,
    required String newOwnerUserId,
  }) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        try {
          await _powerSync.db.execute(
            'UPDATE chat_members SET role = ?, updated_at = ? WHERE chat_id = ? AND user_id = ?',
            ['owner', now, chatId, newOwnerUserId],
          );
          await _powerSync.db.execute(
            'UPDATE chats SET created_by = ?, updated_at = ? WHERE id = ?',
            [newOwnerUserId, now, chatId],
          );
        } catch (e) {
          logW('Local transferOwnership error: $e');
        }
      }

      final supa = await _supaClient;
      await supa
          .from('chat_members')
          .update({'role': 'owner', 'updated_at': now})
          .match({'chat_id': chatId, 'user_id': newOwnerUserId});

      await supa
          .from('chats')
          .update({'created_by': newOwnerUserId, 'updated_at': now})
          .eq('id', chatId);
    } catch (e) {
      logE('Error transferring ownership for $chatId', error: e);
      rethrow;
    }
  }

  Future<bool> _repairDirectMembershipIfNeeded(
    String chatId,
    String userId,
  ) async {
    try {
      String? chatType;
      String? otherUserId;

      if (_powerSync.isReady) {
        final memberRow = await _powerSync.db.getOptional(
          'SELECT is_blocked FROM chat_members WHERE chat_id = ? AND user_id = ? LIMIT 1',
          [chatId, userId],
        );
        final blockedVal = memberRow?['is_blocked'];
        if (blockedVal == 1 ||
            blockedVal == true ||
            blockedVal == '1' ||
            blockedVal == 'true') {
          return false;
        }

        final chatRow = await _powerSync.db.getOptional(
          'SELECT type, created_by, metadata FROM chats WHERE id = ? LIMIT 1',
          [chatId],
        );
        if (chatRow != null) {
          chatType = chatRow['type']?.toString();
          final createdBy = chatRow['created_by']?.toString();
          if (createdBy != null &&
              createdBy.isNotEmpty &&
              createdBy != userId) {
            otherUserId = createdBy;
          }

          final rawMeta = chatRow['metadata'];
          Map<String, dynamic> meta = {};
          if (rawMeta is Map) {
            meta = Map<String, dynamic>.from(rawMeta);
          } else if (rawMeta is String && rawMeta.isNotEmpty) {
            try {
              final decoded = jsonDecode(rawMeta);
              if (decoded is Map) meta = Map<String, dynamic>.from(decoded);
            } catch (_) {}
          }
          for (final key in const ['user1_id', 'user2_id', 'other_user_id']) {
            final candidate = meta[key]?.toString();
            if (candidate != null &&
                candidate.isNotEmpty &&
                candidate != userId) {
              otherUserId = candidate;
              break;
            }
          }
        }

        if (otherUserId == null || otherUserId.isEmpty) {
          final otherMember = await _powerSync.db.getOptional(
            'SELECT user_id FROM chat_members WHERE chat_id = ? AND user_id != ? LIMIT 1',
            [chatId, userId],
          );
          otherUserId = otherMember?['user_id']?.toString();
        }

        if (otherUserId == null || otherUserId.isEmpty) {
          final msgSender = await _powerSync.db.getOptional(
            'SELECT sender_id FROM chat_messages WHERE chat_id = ? AND sender_id != ? LIMIT 1',
            [chatId, userId],
          );
          otherUserId = msgSender?['sender_id']?.toString();
        }
      }

      if (chatType != null && chatType != 'one_on_one') {
        return false;
      }

      final supa = await _supaClient;
      if (otherUserId == null || otherUserId.isEmpty) {
        final remoteChat = await supa
            .from('chats')
            .select('type, created_by, metadata')
            .eq('id', chatId)
            .maybeSingle();
        if (remoteChat == null || remoteChat['type'] != 'one_on_one') {
          return false;
        }
        final createdBy = remoteChat['created_by']?.toString();
        if (createdBy != null && createdBy.isNotEmpty && createdBy != userId) {
          otherUserId = createdBy;
        } else if (remoteChat['metadata'] is Map) {
          final meta = remoteChat['metadata'] as Map;
          for (final key in const ['user1_id', 'user2_id', 'other_user_id']) {
            final candidate = meta[key]?.toString();
            if (candidate != null &&
                candidate.isNotEmpty &&
                candidate != userId) {
              otherUserId = candidate;
              break;
            }
          }
        }
      }

      if (otherUserId == null || otherUserId.isEmpty) return false;

      await supa.rpc(
        'get_or_create_direct_chat',
        params: {
          'p_user1_id': userId,
          'p_user2_id': otherUserId,
          'p_metadata': <String, dynamic>{'other_user_id': otherUserId},
        },
      );

      if (_powerSync.isReady) {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final existing = await _powerSync.db.getOptional(
          'SELECT id FROM chat_members WHERE chat_id = ? AND user_id = ? LIMIT 1',
          [chatId, userId],
        );
        if (existing != null) {
          await _powerSync.db.execute(
            r'UPDATE chat_members SET is_active = 1, is_archived = 0, unread_count = 0, unread_mentions = 0, last_read_at = ?, updated_at = ? WHERE id = ?',
            [nowIso, nowIso, existing['id']],
          );
        } else {
          await _powerSync.db.execute(
            r'''
            INSERT OR IGNORE INTO chat_members (
              id, chat_id, user_id, role, unread_count, unread_mentions,
              is_pinned, is_muted, is_archived, is_active, is_blocked,
              last_read_at, joined_at, updated_at
            ) VALUES (?, ?, ?, 'member', 0, 0, 0, 0, 0, 1, 0, ?, ?, ?)
            ''',
            [const Uuid().v4(), chatId, userId, nowIso, nowIso, nowIso],
          );
        }
      }
      logI('🛠️ Self-healed 1:1 chat_members membership for $chatId');
      return true;
    } catch (e) {
      logW('⚠️ _repairDirectMembershipIfNeeded note for $chatId: $e');
      return false;
    }
  }

  Future<void> markAsRead(String chatId) async {
    final userId = currentUserId;
    if (userId == null) return;

    try {
      await _powerSync.execute(
        r'UPDATE chat_members SET unread_count = 0, unread_mentions = 0, last_read_at = ? WHERE chat_id = ? AND user_id = ?',
        [DateTime.now().toUtc().toIso8601String(), chatId, userId],
      );
    } catch (e) {
      logW('Local markAsRead error: $e');
    }

    try {
      await (await _supaClient).rpc(
        'mark_chat_as_read',
        params: {'p_chat_id': chatId, 'p_user_id': userId},
      );
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('not an active member') || errStr.contains('p0001')) {
        final healed = await _repairDirectMembershipIfNeeded(chatId, userId);
        if (healed) {
          try {
            await (await _supaClient).rpc(
              'mark_chat_as_read',
              params: {'p_chat_id': chatId, 'p_user_id': userId},
            );
            return;
          } catch (_) {}
        }
        logW('Remote markAsRead skipped (user not active member of $chatId)');
      } else if (errStr.contains('socketexception') ||
          errStr.contains('clientexception') ||
          errStr.contains('connection abort') ||
          errStr.contains('connection closed') ||
          errStr.contains('failed host lookup') ||
          errStr.contains('network is unreachable') ||
          errStr.contains('software caused connection abort')) {
        logW(
          'Remote markAsRead deferred (network disconnected / backgrounded)',
        );
      } else {
        logE('Remote markAsRead error', error: e);
      }
    }
  }

  String? get currentUserId =>
      _currentUserId ??
      (_injectedSupabase ?? SupabaseService().tryClient)?.auth.currentUser?.id;

  // ---------------------------------------------------------------------------
  // CHAT LIST
  // ---------------------------------------------------------------------------

  Stream<List<ChatModel>> watchChatList() {
    final userId = currentUserId;
    if (userId == null || userId.isEmpty) {
      return Stream.value(const <ChatModel>[]);
    }

    return _powerSync
        .watchQuery(r'''
      SELECT 
        c.*, 
        cm.role as member_role,
        COALESCE(cm.unread_count, 0) as unread_count,
        COALESCE(cm.unread_mentions, 0) as unread_mentions,
        COALESCE(cm.is_pinned, 0) as is_pinned,
        COALESCE(cm.is_muted, 0) as is_muted,
        COALESCE(cm.is_archived, 0) as is_archived,
        COALESCE(cm.is_active, 1) as is_active,
        COALESCE(
          cm2.user_id,
          CASE 
            WHEN c.created_by != ? THEN c.created_by
            WHEN json_extract(c.metadata, '$.user1_id') != ? THEN json_extract(c.metadata, '$.user1_id')
            WHEN json_extract(c.metadata, '$.user2_id') != ? THEN json_extract(c.metadata, '$.user2_id')
            ELSE json_extract(c.metadata, '$.other_user_id')
          END
        ) as other_user_id,
        COALESCE(p.display_name, json_extract(c.metadata, '$.other_user_full_name')) as other_full_name,
        COALESCE(p.username, json_extract(c.metadata, '$.other_username')) as other_username,
        COALESCE(p.profile_url, json_extract(c.metadata, '$.other_avatar_url')) as other_avatar_url,
        m.id as lm_id,
        m.type as lm_type,
        m.text_content as lm_text_content,
        m.sender_id as lm_sender_id,
        m.created_at as lm_created_at,
        m.sent_at as lm_sent_at,
        m.is_deleted as lm_is_deleted,
        m.metadata as lm_metadata,
        m.shared_content_type as lm_shared_content_type,
        m.shared_content_id as lm_shared_content_id
      FROM chats c
      LEFT JOIN chat_members cm ON cm.chat_id = c.id AND cm.user_id = ?
      -- Join to find the 'other' participant in 1:1 chats
      LEFT JOIN chat_members cm2 ON c.id = cm2.chat_id AND cm2.user_id != ? AND c.type = 'one_on_one'
      -- Robust join to user_profiles with fallback to metadata or created_by
      LEFT JOIN user_profiles p ON (
        p.user_id = COALESCE(
          cm2.user_id,
          CASE 
            WHEN c.created_by != ? THEN c.created_by
            WHEN json_extract(c.metadata, '$.user1_id') != ? THEN json_extract(c.metadata, '$.user1_id')
            WHEN json_extract(c.metadata, '$.user2_id') != ? THEN json_extract(c.metadata, '$.user2_id')
            ELSE json_extract(c.metadata, '$.other_user_id')
          END
        )
        OR p.id = COALESCE(
          cm2.user_id,
          CASE 
            WHEN c.created_by != ? THEN c.created_by
            WHEN json_extract(c.metadata, '$.user1_id') != ? THEN json_extract(c.metadata, '$.user1_id')
            WHEN json_extract(c.metadata, '$.user2_id') != ? THEN json_extract(c.metadata, '$.user2_id')
            ELSE json_extract(c.metadata, '$.other_user_id')
          END
        )
      )
      -- Join to get the last message data directly with window function
      LEFT JOIN (
        SELECT id, chat_id, type, text_content, sender_id, created_at, sent_at, is_deleted, metadata, shared_content_type, shared_content_id
        FROM (
          SELECT *, ROW_NUMBER() OVER (PARTITION BY chat_id ORDER BY COALESCE(sent_at, created_at) DESC) as rn
          FROM chat_messages
          WHERE is_deleted IS NULL OR is_deleted = 0
        )
        WHERE rn = 1
      ) m ON c.id = m.chat_id
      WHERE (
        (cm.user_id IS NOT NULL AND (cm.is_active IS NULL OR cm.is_active = 1 OR cm.is_active = '1' OR cm.is_active = 'true'))
        OR (
          c.type = 'one_on_one' AND (
            c.created_by = ? 
            OR json_extract(c.metadata, '$.user1_id') = ?
            OR json_extract(c.metadata, '$.user2_id') = ?
            OR json_extract(c.metadata, '$.other_user_id') = ?
          )
        )
      )
      ORDER BY COALESCE(cm.is_pinned, 0) DESC, COALESCE(m.created_at, m.sent_at, c.last_message_at, c.created_at) DESC
    ''', parameters: List.filled(15, userId))
        .map((rows) {
          logI('watchChatList returned ${rows.length} rows');
          for (var r in rows) {
            logI(
              '   -> Chat ID: ${r['id']} | is_active: ${r['is_active']} | role: ${r['member_role']} | type: ${r['type']}',
            );
          }
          if (rows.isEmpty && _powerSync.isReady) {
            _powerSync.db.getAll('SELECT count(*) as count FROM chats').then((
              res,
            ) {
              logI('🔔 Debug: Total global chats: ${res.first['count']}');
            });
            _powerSync.db
                .getAll(
                  'SELECT count(*) as count FROM chat_members WHERE user_id = ?',
                  [userId],
                )
                .then((res) {
                  logI(
                    '🔔 Debug: Total memberships for user: ${res.first['count']}',
                  );
                });
          }
          final chats = <ChatModel>[];
          for (final row in rows) {
            try {
              final map = Map<String, dynamic>.from(row);

              // Map the flattened last message fields back into an object
              if (map['lm_id'] != null) {
                map['last_message_data'] = {
                  'id': map['lm_id'],
                  'chat_id': map['id'], // chat ID
                  'type': map['lm_type'],
                  'text_content': map['lm_text_content'],
                  'sender_id': map['lm_sender_id'],
                  'created_at': map['lm_created_at'],
                  'sent_at': map['lm_sent_at'],
                  'is_deleted': map['lm_is_deleted'] == 1,
                  'metadata': map['lm_metadata'],
                  'shared_content_type': map['lm_shared_content_type'],
                  'shared_content_id': map['lm_shared_content_id'],
                };
              }

              // For 1:1 chats, use the other user's name and avatar
              if (map['type'] == 'one_on_one') {
                final otherName =
                    map['other_full_name'] ?? map['other_username'];
                if (otherName != null) {
                  map['name'] = otherName;
                }
                if (map['other_avatar_url'] != null) {
                  map['avatar'] = map['other_avatar_url'];
                }
                // crucial: other_user_id for online status and hydration
                if (map['other_user_id'] != null) {
                  Map<String, dynamic> meta = {};
                  final rawMeta = map['metadata'];
                  if (rawMeta is Map) {
                    meta = Map<String, dynamic>.from(rawMeta);
                  } else if (rawMeta is String) {
                    final trimmed = rawMeta.trim();
                    if (trimmed.isNotEmpty && trimmed != 'null') {
                      try {
                        final decoded = jsonDecode(trimmed);
                        if (decoded is Map) {
                          meta = Map<String, dynamic>.from(decoded);
                        }
                      } catch (_) {}
                    }
                  }
                  meta['other_user_id'] = map['other_user_id'];
                  map['metadata'] = meta;
                }
              }
              chats.add(ChatModel.fromJson(map));
            } catch (rowErr, rowSt) {
              logE(
                '⚠️ Failed to parse chat row ${row['id']}; skipping malformed row',
                error: rowErr,
                stackTrace: rowSt,
              );
            }
          }

          // Background hydration for missing profiles
          _hydrateProfiles(chats);

          return chats;
        });
  }

  /// Direct cloud synchronization bridge to ensure chats, memberships, and metadata
  /// are instantly synchronized into local SQLite even on cold starts or delayed sync streams.
  Future<void> syncRemoteChats() async {
    final uid = currentUserId;
    if (uid == null || uid.isEmpty) return;
    if (!_powerSync.isReady) {
      try {
        await _powerSync.waitForReady().timeout(const Duration(seconds: 15));
      } catch (_) {
        return;
      }
    }
    if (!_powerSync.isReady || !_powerSync.isOnline) return;

    try {
      final supa = await _supaClient;

      // 1. Fetch chat IDs where user is member, creator, or 1:1 participant
      final memberRows = await supa
          .from('chat_members')
          .select('chat_id')
          .eq('user_id', uid)
          .eq('is_active', true)
          .limit(300);

      final List<String> memberChatIds = (memberRows as List)
          .map((m) => m['chat_id']?.toString())
          .whereType<String>()
          .toList();

      final createdRows = await supa
          .from('chats')
          .select('id')
          .eq('created_by', uid)
          .limit(200);

      final List<String> createdChatIds = (createdRows as List)
          .map((c) => c['id']?.toString())
          .whereType<String>()
          .toList();

      // Include any 1:1 chats visible via chats_member_select (creator or metadata)
      // even if chat_members row is temporarily inactive/missing.
      final directRows = await supa
          .from('chats')
          .select('id')
          .eq('type', 'one_on_one')
          .limit(200);

      final List<String> directChatIds = (directRows as List)
          .map((c) => c['id']?.toString())
          .whereType<String>()
          .toList();

      final Set<String> targetChatIds = {
        ...memberChatIds,
        ...createdChatIds,
        ...directChatIds,
      };

      final Map<String, Map<String, dynamic>> chatMap = {};
      final List<Map<String, dynamic>> allMembers = [];

      void processChat(Map<String, dynamic> c) {
        final id = c['id']?.toString();
        if (id == null) return;
        chatMap[id] = c;
        if (c['chat_members'] is List) {
          for (final m in (c['chat_members'] as List)) {
            if (m is Map) allMembers.add(Map<String, dynamic>.from(m));
          }
        }
      }

      if (targetChatIds.isNotEmpty) {
        try {
          final remoteChats = await supa
              .from('chats')
              .select('*, chat_members(*)')
              .inFilter('id', targetChatIds.toList());
          for (final raw in (remoteChats as List)) {
            if (raw is Map) processChat(Map<String, dynamic>.from(raw));
          }
        } catch (fetchErr) {
          logW('Targeted chats fetch fallback: $fetchErr');
          // Fallback: fetch separately
          final plainChats = await supa
              .from('chats')
              .select('*')
              .inFilter('id', targetChatIds.toList());
          for (final raw in (plainChats as List)) {
            if (raw is Map) {
              chatMap[raw['id'].toString()] = Map<String, dynamic>.from(raw);
            }
          }
          final plainMembers = await supa
              .from('chat_members')
              .select('*')
              .inFilter('chat_id', targetChatIds.toList());
          for (final m in (plainMembers as List)) {
            if (m is Map) allMembers.add(Map<String, dynamic>.from(m));
          }
        }
      }

      if (chatMap.isNotEmpty) {
        final existingChatRows = await _powerSync.db.getAll(
          'SELECT id, updated_at FROM chats',
        );
        final existingChats = <String, String?>{
          for (final r in existingChatRows)
            if (r['id'] != null)
              r['id'].toString(): r['updated_at']?.toString(),
        };
        final existingMemberRows = await _powerSync.db.getAll(
          'SELECT id, updated_at FROM chat_members',
        );
        final existingMembers = <String, String?>{
          for (final r in existingMemberRows)
            if (r['id'] != null)
              r['id'].toString(): r['updated_at']?.toString(),
        };

        await _powerSync.db.writeTransaction((tx) async {
          for (final c in chatMap.values) {
            final cid = c['id']?.toString();
            final remoteUpdated = (c['updated_at'] ?? c['created_at'])
                ?.toString();
            if (cid != null &&
                existingChats.containsKey(cid) &&
                existingChats[cid] == remoteUpdated) {
              continue;
            }
            await tx.execute(
              r'''
              INSERT OR REPLACE INTO chats (
                id, type, name, avatar, description, visibility,
                who_can_send, who_can_add_members, disappearing_messages,
                disappearing_duration, total_members, last_message_at,
                metadata, created_by, created_at, updated_at
              ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
              ''',
              [
                c['id'],
                c['type'] ?? 'one_on_one',
                c['name'],
                c['avatar'],
                c['description'],
                c['visibility'] ?? 'private',
                c['who_can_send'] ?? 'all',
                c['who_can_add_members'] ?? 'admins',
                c['disappearing_messages'] == true ? 1 : 0,
                c['disappearing_duration'],
                c['total_members'] ?? 2,
                c['last_message_at'] ?? c['created_at'],
                c['metadata'] is Map
                    ? jsonEncode(c['metadata'])
                    : c['metadata'],
                c['created_by'],
                c['created_at'],
                c['updated_at'] ?? c['created_at'],
              ],
            );
          }

          for (final m in allMembers) {
            final mid = (m['id'] ?? '${m['chat_id']}_${m['user_id']}')
                .toString();
            final remoteUpdated = (m['updated_at'] ?? m['created_at'])
                ?.toString();
            if (existingMembers.containsKey(mid) &&
                existingMembers[mid] == remoteUpdated) {
              continue;
            }
            await tx.execute(
              r'''
              INSERT OR REPLACE INTO chat_members (
                id, chat_id, user_id, role, unread_count, unread_mentions,
                is_pinned, is_muted, mute_until, is_archived, is_active, is_blocked,
                last_read_at, joined_at, updated_at
              ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
              ''',
              [
                mid,
                m['chat_id'],
                m['user_id'],
                m['role'] ?? 'member',
                m['unread_count'] ?? 0,
                m['unread_mentions'] ?? 0,
                m['is_pinned'] == true ? 1 : 0,
                m['is_muted'] == true ? 1 : 0,
                m['mute_until'] ?? m['muted_until'],
                m['is_archived'] == true ? 1 : 0,
                (m['is_active'] == null ||
                        m['is_active'] == true ||
                        m['is_active'] == 1 ||
                        m['is_active'] == '1')
                    ? 1
                    : 0,
                m['is_blocked'] == true ? 1 : 0,
                m['last_read_at'],
                m['joined_at'] ?? m['created_at'],
                m['updated_at'] ?? m['created_at'],
              ],
            );
          }
        });

        // 3. Hydrate missing participant profiles into local SQLite
        final otherUserIds = <String>{};
        for (final c in chatMap.values) {
          if (c['type'] == 'one_on_one') {
            final dynamic meta = c['metadata'];
            Map<String, dynamic> metaMap = {};
            if (meta is Map) {
              metaMap = Map<String, dynamic>.from(meta);
            } else if (meta is String) {
              try {
                metaMap = jsonDecode(meta);
              } catch (_) {}
            }
            final u1 = metaMap['user1_id']?.toString();
            final u2 = metaMap['user2_id']?.toString();
            final ou = metaMap['other_user_id']?.toString();
            final target = (u1 != null && u1 != uid)
                ? u1
                : ((u2 != null && u2 != uid) ? u2 : ou);
            if (target != null && target.isNotEmpty) otherUserIds.add(target);
          }
        }
        for (final m in allMembers) {
          final mu = m['user_id']?.toString();
          if (mu != null && mu != uid) otherUserIds.add(mu);
        }

        if (otherUserIds.isNotEmpty) {
          try {
            final profiles = await supa
                .from('user_profiles')
                .select('id, user_id, username, display_name, profile_url')
                .inFilter('user_id', otherUserIds.toList());
            for (final p in (profiles as List)) {
              if (p is Map) {
                await _powerSync.db.execute(
                  r'''
                  INSERT OR REPLACE INTO user_profiles (
                    id, user_id, username, display_name, profile_url
                  ) VALUES (?, ?, ?, ?, ?)
                  ''',
                  [
                    p['id'] ?? p['user_id'],
                    p['user_id'],
                    p['username'],
                    p['display_name'],
                    p['profile_url'],
                  ],
                );
              }
            }
          } catch (profileErr) {
            logW('Participant profile hydration notice: $profileErr');
          }
        }

        logI(
          '⚡ Direct sync hydrated ${chatMap.length} chats & ${allMembers.length} memberships into SQLite',
        );
      }
    } catch (e) {
      logW('⚠️ syncRemoteChats non-fatal note: $e');
    }
  }

  /// Fetch chat rules from metadata
  Future<List<String>> getChatRules(String chatId) async {
    try {
      if (_powerSync.isReady) {
        final row = await _powerSync.db.getOptional(
          'SELECT metadata FROM chats WHERE id = ?',
          [chatId],
        );
        if (row != null && row['metadata'] != null) {
          final meta = row['metadata'] is String
              ? jsonDecode(row['metadata'] as String) as Map<String, dynamic>
              : row['metadata'] as Map<String, dynamic>;
          if (meta['rules'] != null) {
            return List<String>.from(meta['rules'] as List);
          }
        }
      }

      final data = await _supabase
          .from('chats')
          .select('metadata')
          .eq('id', chatId)
          .maybeSingle();
      if (data != null && data['metadata'] != null) {
        final meta = data['metadata'] as Map<String, dynamic>;
        if (meta['rules'] != null) {
          return List<String>.from(meta['rules'] as List);
        }
      }
    } catch (e) {
      logE('Error fetching chat rules: $chatId', error: e);
    }
    return [];
  }

  /// Update chat rules in metadata
  Future<void> setChatRules(String chatId, List<String> rules) async {
    try {
      final data = await _supabase
          .from('chats')
          .select('metadata')
          .eq('id', chatId)
          .single();
      final meta = Map<String, dynamic>.from(data['metadata'] as Map? ?? {});
      meta['rules'] = rules;

      await (await _supaClient)
          .from('chats')
          .update({'metadata': meta})
          .eq('id', chatId);

      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chats SET metadata = ? WHERE id = ?',
          [jsonEncode(meta), chatId],
        );
      }
    } catch (e) {
      logE('Error setting chat rules: $chatId', error: e);
      rethrow;
    }
  }

  /// Check if current user is admin
  Future<bool> isCurrentUserAdmin(String chatId) async {
    final userId = currentUserId;
    if (userId == null) return false;

    try {
      if (_powerSync.isReady) {
        final row = await _powerSync.db.getOptional(
          'SELECT role FROM chat_members WHERE chat_id = ? AND user_id = ?',
          [chatId, userId],
        );
        if (row != null) {
          final role = ChatMemberRole.fromString(row['role'] as String);
          return role.isAdmin;
        }
      }

      final data = await _supabase
          .from('chat_members')
          .select('role')
          .eq('chat_id', chatId)
          .eq('user_id', userId)
          .maybeSingle();

      if (data != null) {
        final role = ChatMemberRole.fromString(data['role'] as String);
        return role.isAdmin;
      }
    } catch (e) {
      logE('Error checking admin status: $chatId', error: e);
    }
    return false;
  }

  /// Trigger background profile fetch for chats with missing participant info
  void _hydrateProfiles(List<ChatModel> chats) {
    for (final chat in chats) {
      if (chat.type == ChatType.oneOnOne) {
        final otherId = chat.otherUserId;
        if (otherId != null &&
            (chat.otherUserFullName == null ||
                chat.otherUserFullName == 'Unknown' ||
                chat.otherUserFullName?.isEmpty == true)) {
          // Trigger profile fetch in background
          ProfileRepository().getProfileById(otherId).then((profile) async {
            if (profile != null) {
              logI(
                '💧 Successfully fetched profile for hydration: ${profile.displayName} ($otherId)',
              );
              try {
                // Use PowerSyncService.insert/update to ensure watchers are triggered and cache invalidated
                final exists = await _powerSync.exists(
                  'user_profiles',
                  otherId,
                );
                final profileData = profile.toLocalJson();

                if (exists) {
                  await _powerSync.update(
                    'user_profiles',
                    profileData,
                    otherId,
                  );
                } else {
                  await _powerSync.insert('user_profiles', profileData);
                }

                // Also update the chat metadata locally to cache the name/avatar
                // This ensures that even if the join on user_profiles is slow or fails,
                // the ChatModel will have the info in its metadata.
                final chatUpdateSql = '''
                  UPDATE chats 
                  SET metadata = json_patch(COALESCE(NULLIF(TRIM(metadata), ''), '{}'), ?) 
                  WHERE id = ?
                ''';
                final metaPatch = jsonEncode({
                  'other_user_full_name': profile.displayName,
                  'other_username': profile.username,
                  'other_avatar_url': profile.profileUrl,
                });
                await _powerSync.execute(chatUpdateSql, [metaPatch, chat.id]);

                logI('✅ Hydration successful for: ${profile.displayName}');
              } catch (e) {
                logE('❌ Hydration error', error: e);
              }
            } else {
              logW('⚠️ Hydration failed: Profile not found for $otherId');
            }
          });
        }
      }
    }
  }

  Stream<int> watchTotalUnreadCount() {
    if (currentUserId == null || !_powerSync.isReady) return Stream.value(0);
    return _powerSync.db
        .watch(
          r'SELECT SUM(unread_count) as total FROM chat_members WHERE user_id = ? AND is_active = 1',
          parameters: [currentUserId],
        )
        .map((rows) {
          if (rows.isEmpty) return 0;
          return (rows.first['total'] as num?)?.toInt() ?? 0;
        });
  }

  Future<int> getTotalUnreadCount(String userId) async {
    if (!_powerSync.isReady) return 0;
    try {
      final res = await _powerSync.db.getOptional(
        r'SELECT SUM(unread_count) as total FROM chat_members WHERE user_id = ? AND is_active = 1',
        [userId],
      );
      if (res == null) return 0;
      return (res['total'] as num?)?.toInt() ?? 0;
    } catch (e) {
      logW('Error getting total unread count: $e');
      return 0;
    }
  }

  // ---------------------------------------------------------------------------
  // CHAT CREATION
  // ---------------------------------------------------------------------------

  Future<ChatResult<String>> getOrCreateDirectChat(String otherUserId) async {
    if (currentUserId == null) return ChatResult.fail('Not authenticated');

    try {
      final chatId = await (await _supaClient).rpc<String>(
        'get_or_create_direct_chat',
        params: {
          'p_user1_id': currentUserId,
          'p_user2_id': otherUserId,
          'p_metadata': <String, dynamic>{'other_user_id': otherUserId},
        },
      );
      return ChatResult.success(chatId);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  Future<ChatResult<String>> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatar,
    String? description,
  }) async {
    if (currentUserId == null) return ChatResult.fail('Not authenticated');

    try {
      final chatId = await (await _supaClient).rpc<String>(
        'create_group_chat',
        params: {
          'p_creator_id': currentUserId,
          'p_name': name,
          'p_member_ids': memberUserIds,
          'p_avatar': avatar,
          'p_description': description,
        },
      );

      return ChatResult.success(chatId);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  Future<ChatResult<String>> createCommunityChat({
    String? id,
    required String name,
    required String categoryId,
    String? avatar,
    String? banner,
    String? description,
    bool requireApproval = false,
    List<String>? rules,
    ChatVisibility visibility = ChatVisibility.public,
    bool membersCanInvite = true,
    bool adminsOnlyPost = false,
    int? memberLimit,
  }) async {
    if (currentUserId == null) return ChatResult.fail('Not authenticated');

    try {
      final chatId = id ?? const Uuid().v4();
      // 1. Create the chat record
      final chatData = {
        'id': chatId,
        'type': 'community_channel',
        'name': name,
        'description': description,
        'avatar': avatar,
        'visibility': visibility.toJson(),
        'created_by': currentUserId,
        'who_can_send': adminsOnlyPost ? 'admins' : 'all',
        'who_can_add_members': requireApproval
            ? 'admins'
            : (membersCanInvite ? 'all' : 'admins'),
        'metadata': {
          'category_id': categoryId,
          'require_approval': requireApproval,
          'rules': rules ?? [],
          'banner': banner,
          'members_can_invite': membersCanInvite,
          'admins_only_post': adminsOnlyPost,
          'member_limit': memberLimit,
        },
        'total_members': 0,
        'last_message_at': DateTime.now().toUtc().toIso8601String(),
      };

      final chat = await _supabase
          .from('chats')
          .insert(chatData)
          .select()
          .single();

      final createdChatId = chat['id'] as String;

      // 2. Add the creator as an admin/owner
      await (await _supaClient).from('chat_members').insert({
        'chat_id': createdChatId,
        'user_id': currentUserId,
        'role': 'owner',
        'is_active': true,
        'unread_count': 0,
        'joined_at': DateTime.now().toUtc().toIso8601String(),
      });

      return ChatResult.success(createdChatId);
    } catch (e) {
      logE('Error creating community', error: e);
      return ChatResult.fail(e.toString());
    }
  }

  /// Create a 1-to-many Broadcast Channel for announcements, podcasts, and squad leadership
  Future<ChatResult<String>> createBroadcastChannel({
    String? id,
    required String name,
    required String handle,
    String? description,
    String? avatar,
    String? category,
    ChatVisibility visibility = ChatVisibility.public,
  }) async {
    if (currentUserId == null) return ChatResult.fail('Not authenticated');

    try {
      final chatId = id ?? const Uuid().v4();
      final chatData = {
        'id': chatId,
        'type': 'broadcast',
        'name': name,
        'description': description,
        'avatar': avatar,
        'visibility': visibility.toJson(),
        'created_by': currentUserId,
        'who_can_send': 'admins',
        'who_can_add_members': 'admins',
        'metadata': {
          'handle': handle.startsWith('@') ? handle : '@$handle',
          'category': category ?? 'General',
          'broadcast_type': 'announcement_hub',
        },
        'total_members': 1,
        'last_message_at': DateTime.now().toUtc().toIso8601String(),
      };

      final chat = await _supabase
          .from('chats')
          .insert(chatData)
          .select()
          .single();

      final createdChatId = chat['id'] as String;

      // Add the creator as the broadcasting owner
      await (await _supaClient).from('chat_members').insert({
        'chat_id': createdChatId,
        'user_id': currentUserId,
        'role': 'owner',
        'is_active': true,
        'unread_count': 0,
        'joined_at': DateTime.now().toUtc().toIso8601String(),
      });

      return ChatResult.success(createdChatId);
    } catch (e) {
      logE('Error creating broadcast channel', error: e);
      return ChatResult.fail(e.toString());
    }
  }

  Future<ChatResult<String>> sendSharedContent({
    required String chatId,
    required SharedContentType contentType,
    required String contentId,
    String? caption,
    String mode = 'live',
    Map<String, dynamic>? metadata,
  }) async {
    final userId = currentUserId;
    if (userId == null) return ChatResult.fail('Not authenticated');

    try {
      final messageId = const Uuid().v4();
      final now = DateTime.now().toUtc().toIso8601String();
      final metadataMap = metadata ?? {};
      final metadataJson = jsonEncode(metadataMap);

      if (_powerSync.isReady) {
        await _powerSync.db.writeTransaction((tx) async {
          await tx.execute(
            '''
            INSERT INTO chat_messages (
              id, chat_id, sender_id, type, text_content, metadata,
              shared_content_type, shared_content_id,
              sent_at, created_at, updated_at, status
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'sent')
            ''',
            [
              messageId,
              chatId,
              userId,
              ChatMessageType.sharedContent.toJson(),
              caption,
              metadataJson,
              contentType.toJson(),
              contentId,
              now,
              now,
              now,
            ],
          );
          await tx.execute(
            'UPDATE chats SET last_message_at = ?, updated_at = ? WHERE id = ?',
            [now, now, chatId],
          );
        });
      }

      // Remote insert via Supabase for immediate sync
      if (_powerSync.isOnline) {
        try {
          final supa = await _supaClient;
          await supa.from('chat_messages').insert({
            'id': messageId,
            'chat_id': chatId,
            'sender_id': userId,
            'type': ChatMessageType.sharedContent.toJson(),
            'text_content': caption,
            'metadata': metadataMap,
            'shared_content_type': contentType.toJson(),
            'shared_content_id': contentId,
            'sent_at': now,
            'created_at': now,
            'updated_at': now,
            'status': 'sent',
          });
          await supa
              .from('chats')
              .update({'last_message_at': now, 'updated_at': now})
              .eq('id', chatId);
        } catch (e) {
          logW('Direct Supabase insert failed: $e');
        }
      }

      return ChatResult.success(messageId);
    } catch (e) {
      logE('sendSharedContent error', error: e);
      return ChatResult.fail(e.toString());
    }
  }

  Future<ChatResult<void>> addMembers(
    String chatId,
    List<String> userIds,
  ) async {
    if (currentUserId == null) return ChatResult.fail('Not authenticated');

    try {
      final rows = userIds
          .map(
            (uid) => {
              'chat_id': chatId,
              'user_id': uid,
              'role': 'member', // Default role
              // 'is_active': true, // Default should be true in DB
            },
          )
          .toList();

      await (await _supaClient).from('chat_members').insert(rows);
      return ChatResult.success(null);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // CHAT DETAILS
  // ---------------------------------------------------------------------------

  Future<ChatModel?> getChatById(String chatId) async {
    try {
      final uid = currentUserId ?? '';
      final result = await _powerSync.querySingle(
        r'''
      SELECT 
        c.id, 
        c.type, 
        c.name, 
        c.avatar, 
        c.description,
        c.visibility,
        c.who_can_send,
        c.who_can_add_members,
        c.disappearing_messages,
        c.disappearing_duration,
        c.metadata,
        c.total_members,
        c.last_message_at,
        c.created_by,
        c.created_at,
        c.updated_at,
        -- Join with chat_members for user-specific fields
        cm.role as member_role,
        cm.is_pinned,
        cm.is_muted,
        cm.is_archived,
        cm.unread_count,
        cm.unread_mentions,
        COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')) as other_user_id,
        COALESCE(p.display_name, json_extract(c.metadata, '$.other_user_full_name')) as other_full_name,
        COALESCE(p.username, json_extract(c.metadata, '$.other_username')) as other_username,
        COALESCE(p.profile_url, json_extract(c.metadata, '$.other_avatar_url')) as other_avatar_url
      FROM chats c
      LEFT JOIN chat_members cm ON cm.chat_id = c.id AND cm.user_id = ?
      -- Join to find the 'other' participant in 1:1 chats
      LEFT JOIN chat_members cm2 ON c.id = cm2.chat_id AND cm2.user_id != ? AND c.type = 'one_on_one'
      -- Robust join to user_profiles with fallback to metadata
      LEFT JOIN user_profiles p ON (p.user_id = COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')) OR p.id = COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')))
      WHERE c.id = ?
    ''',
        parameters: [uid, uid, chatId],
      );

      if (result != null) {
        final map = _convertBooleans(result);
        if (map['type'] == 'one_on_one') {
          final otherName = map['other_full_name'] ?? map['other_username'];
          if (otherName != null) {
            map['name'] = otherName;
          }
          if (map['other_avatar_url'] != null) {
            map['avatar'] = map['other_avatar_url'];
          }
          // Crucial: other_user_id
          if (map['other_user_id'] != null) {
            final meta = map['metadata'] is String
                ? (jsonDecode(map['metadata']) as Map<String, dynamic>)
                : (map['metadata'] as Map<String, dynamic>? ?? {});
            meta['other_user_id'] = map['other_user_id'];
            map['metadata'] = meta;
          }
        }
        return ChatModel.fromJson(map);
      }

      final remote = await _supabase
          .from('chats')
          .select('''
            *,
            chat_members(*)
          ''')
          .eq('id', chatId)
          .maybeSingle();

      if (remote == null) return null;

      final map = Map<String, dynamic>.from(remote);
      final members = map['chat_members'] as List?;
      if (members != null && members.isNotEmpty && currentUserId != null) {
        final myMember = members
            .whereType<Map>()
            .where((m) => m['user_id'] == currentUserId)
            .firstOrNull;
        if (myMember != null) {
          final m = Map<String, dynamic>.from(myMember);
          map['member_role'] = m['role'];
          map['is_pinned'] = m['is_pinned'];
          map['is_muted'] = m['is_muted'];
          map['is_archived'] = m['is_archived'];
          map['unread_count'] = m['unread_count'];
          map['unread_mentions'] = m['unread_mentions'];
        }
      }
      map.remove('chat_members');

      // Manual fallback fetch for 1:1 chat other user
      if (map['type'] == 'one_on_one') {
        try {
          final otherMember = await _supabase
              .from('chat_members')
              .select('user_id')
              .eq('chat_id', chatId)
              .neq('user_id', currentUserId!)
              .limit(1)
              .maybeSingle();

          if (otherMember != null) {
            final otherUserId = otherMember['user_id'] as String;

            // Fetch profile
            final profile = await _supabase
                .from('user_profiles')
                .select('username, profile_url')
                .eq('user_id', otherUserId)
                .maybeSingle();

            if (profile != null) {
              map['name'] = profile['username'];
              map['avatar'] = profile['profile_url'];

              // Also ensure metadata has other_user_id
              final metadata = map['metadata'] as Map<String, dynamic>? ?? {};
              metadata['other_user_id'] = otherUserId;
              map['metadata'] = metadata;
            }
          }
        } catch (e) {
          logE('Error fetching other user profile (fallback)', error: e);
        }
      }

      return ChatModel.fromJson(_convertBooleans(map));
    } catch (e) {
      logE('Error fetching chat $chatId', error: e);
      return null;
    }
  }

  Stream<ChatModel?> watchChat(String chatId) {
    final uid = currentUserId ?? '';
    if (uid.isEmpty) return Stream.value(null);
    return _powerSync
        .watchQuery(
          r'''
      SELECT 
        c.id, 
        c.type, 
        c.name, 
        c.avatar, 
        c.description,
        c.visibility,
        c.who_can_send,
        c.who_can_add_members,
        c.disappearing_messages,
        c.disappearing_duration,
        c.metadata,
        c.total_members,
        c.last_message_at,
        c.created_by,
        c.created_at,
        c.updated_at,
        -- Join with chat_members for user-specific fields
        cm.role as member_role,
        cm.is_pinned,
        cm.is_muted,
        cm.is_archived,
        cm.unread_count,
        cm.unread_mentions,
        COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')) as other_user_id,
        COALESCE(p.display_name, json_extract(c.metadata, '$.other_user_full_name')) as other_full_name,
        COALESCE(p.username, json_extract(c.metadata, '$.other_username')) as other_username,
        COALESCE(p.profile_url, json_extract(c.metadata, '$.other_avatar_url')) as other_avatar_url
      FROM chats c
      LEFT JOIN chat_members cm ON cm.chat_id = c.id AND cm.user_id = ?
      -- Join to find the 'other' participant in 1:1 chats
      LEFT JOIN chat_members cm2 ON c.id = cm2.chat_id AND cm2.user_id != ? AND c.type = 'one_on_one'
      -- Robust join to user_profiles with fallback to metadata
      LEFT JOIN user_profiles p ON (p.user_id = COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')) OR p.id = COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')))
      WHERE c.id = ?
    ''',
          parameters: [uid, uid, chatId],
        )
        .map((rows) {
          if (rows.isEmpty) return null;
          final map = _convertBooleans(Map<String, dynamic>.from(rows.first));
          if (map['type'] == 'one_on_one') {
            final otherName = map['other_full_name'] ?? map['other_username'];
            if (otherName != null) {
              map['name'] = otherName;
            }
            if (map['other_avatar_url'] != null) {
              map['avatar'] = map['other_avatar_url'];
            }
            if (map['other_user_id'] != null) {
              final meta = map['metadata'] is String
                  ? (jsonDecode(map['metadata']) as Map<String, dynamic>)
                  : (map['metadata'] as Map<String, dynamic>? ?? {});
              meta['other_user_id'] = map['other_user_id'];
              map['metadata'] = meta;
            }
          }
          return ChatModel.fromJson(map);
        });
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _convertBooleans(Map<String, dynamic> data) {
    final converted = Map<String, dynamic>.from(data);
    const boolFields = [
      'disappearing_messages',
      'is_pinned',
      'is_muted',
      'is_archived',
      'is_edited',
      'is_deleted',
    ];
    for (final field in boolFields) {
      if (converted.containsKey(field) && converted[field] is int) {
        converted[field] = converted[field] == 1;
      }
    }
    return converted;
  }

  // ---------------------------------------------------------------------------
  // COMMUNITY DISCOVERY
  // ---------------------------------------------------------------------------

  /// Fetch public communities with optional category and search filtering (Online First)
  Future<List<ChatModel>> getPublicCommunities({
    String? categoryId,
    String? query,
    int limit = 20,
    String? sortBy = 'total_members', // 'total_members' or 'created_at'
  }) async {
    // 1. Online First: Query directly from Supabase Cloud on demand without polluting local SQLite
    try {
      final supa = await _supaClient;
      dynamic supabaseQuery = supa
          .from('chats')
          .select()
          .inFilter('type', ['community', 'community_channel'])
          .isFilter('community_id', null)
          .eq('visibility', 'public');

      if (categoryId != null) {
        supabaseQuery = supabaseQuery.eq('metadata->>category_id', categoryId);
      }

      if (query != null && query.isNotEmpty) {
        supabaseQuery = supabaseQuery.or(
          'name.ilike.%$query%,description.ilike.%$query%',
        );
      }

      if (sortBy == 'total_members') {
        supabaseQuery = supabaseQuery.order('total_members', ascending: false);
      } else {
        supabaseQuery = supabaseQuery.order('created_at', ascending: false);
      }

      final data = await supabaseQuery.limit(limit);
      if (data is List && data.isNotEmpty) {
        return data
            .map(
              (json) => ChatModel.fromJson(
                _convertBooleans(Map<String, dynamic>.from(json)),
              ),
            )
            .toList();
      }
    } catch (e) {
      logW('Online getPublicCommunities fallback to local: $e');
    }

    // 2. Offline / Local fallback if available
    try {
      if (_powerSync.isReady) {
        String sql =
            "SELECT * FROM chats WHERE (type = 'community' OR type = 'community_channel') AND community_id IS NULL AND (visibility = 'public' OR visibility IS NULL)";
        List<dynamic> params = [];

        if (categoryId != null) {
          sql += " AND json_extract(metadata, '\$.category_id') = ?";
          params.add(categoryId);
        }

        if (query != null && query.isNotEmpty) {
          sql += " AND (name LIKE ? OR description LIKE ?)";
          params.add('%$query%');
          params.add('%$query%');
        }

        if (sortBy == 'total_members') {
          sql += " ORDER BY total_members DESC";
        } else {
          sql += " ORDER BY created_at DESC";
        }

        sql += " LIMIT ?";
        params.add(limit);

        final rows = await _powerSync.db.getAll(sql, params);
        if (rows.isNotEmpty) {
          return rows
              .map(
                (row) => ChatModel.fromJson(
                  _convertBooleans(Map<String, dynamic>.from(row)),
                ),
              )
              .toList();
        }
      }
      return [];
    } catch (e) {
      logE('Error fetching public communities', error: e);
      return [];
    }
  }

  /// Fetch trending communities (most members) - Online on demand
  Future<List<ChatModel>> getTrendingCommunities({int limit = 10}) async {
    return getPublicCommunities(limit: limit, sortBy: 'total_members');
  }

  /// Fetch featured communities - Online on demand
  Future<List<ChatModel>> getFeaturedCommunities({int limit = 5}) async {
    try {
      final supa = await _supaClient;
      final data = await supa
          .from('chats')
          .select()
          .inFilter('type', ['community', 'community_channel'])
          .isFilter('community_id', null)
          .eq('visibility', 'public')
          .not('metadata->>banner', 'is', null)
          .order('total_members', ascending: false)
          .limit(limit);

      if (data.isNotEmpty) {
        return data
            .map(
              (json) => ChatModel.fromJson(
                _convertBooleans(Map<String, dynamic>.from(json)),
              ),
            )
            .toList();
      }
    } catch (_) {}

    return getTrendingCommunities(limit: limit);
  }

  /// Fetch new and upcoming communities - Online on demand
  Future<List<ChatModel>> getNewCommunities({int limit = 10}) async {
    return getPublicCommunities(limit: limit, sortBy: 'created_at');
  }

  /// Join a public community
  Future<ChatResult<void>> joinCommunity(String chatId) async {
    final userId = currentUserId;
    if (userId == null) return ChatResult.fail('Not authenticated');

    try {
      await (await _supaClient).from('chat_members').insert({
        'chat_id': chatId,
        'user_id': userId,
        'role': 'member',
        'is_active': true,
        'joined_at': DateTime.now().toUtc().toIso8601String(),
      });
      return ChatResult.success(null);
    } catch (e) {
      logE('Error joining community', error: e);
      return ChatResult.fail(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // CHAT UPDATES & MODERATION
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getBannedUsers(String chatId) async {
    try {
      if (_powerSync.isReady) {
        final rows = await _powerSync.db.getAll(
          r'''
          SELECT 
            cm.user_id, 
            cm.is_blocked,
            cm.updated_at,
            p.username as username,
            p.profile_url as profile_url,
            COALESCE(p.display_name, p.username, 'User') as display_name
          FROM chat_members cm
          LEFT JOIN user_profiles p ON cm.user_id = p.user_id
          WHERE cm.chat_id = ? AND cm.is_blocked = 1
          ''',
          [chatId],
        );
        if (rows.isNotEmpty) {
          return rows
              .map(
                (r) => {
                  'user_id': r['user_id'],
                  'is_blocked': true,
                  'updated_at': r['updated_at'],
                  'user_profiles': {
                    'username': r['username'] ?? 'unknown',
                    'display_name': r['display_name'] ?? 'Unknown User',
                    'profile_url': r['profile_url'],
                  },
                },
              )
              .toList();
        }
      }

      final membersResponse = await _supabase
          .from('chat_members')
          .select('user_id, is_blocked, updated_at')
          .eq('chat_id', chatId)
          .eq('is_blocked', true);

      final members = List<Map<String, dynamic>>.from(membersResponse);
      if (members.isEmpty) return [];

      final userIds = members.map((m) => m['user_id'] as String).toList();
      final profilesResponse = await _supabase
          .from('user_profiles')
          .select('user_id, username, display_name, profile_url')
          .inFilter('user_id', userIds);

      final profilesMap = {
        for (final p in List<Map<String, dynamic>>.from(profilesResponse))
          p['user_id'] as String: p,
      };

      return members.map((m) {
        final profile = profilesMap[m['user_id']] ?? {};
        return {
          ...m,
          'user_profiles': {
            'username': profile['username'] ?? 'unknown',
            'display_name': profile['display_name'] ?? 'Unknown User',
            'profile_url': profile['profile_url'],
          },
        };
      }).toList();
    } catch (e) {
      logE('Error getting banned users', error: e);
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getChatMembers(String chatId) async {
    try {
      // 1. Try local PowerSync first for instant offline-first speed
      if (_powerSync.isReady) {
        try {
          final localRows = await _powerSync.db.getAll(
            '''
            SELECT cm.user_id, cm.role, cm.is_active, cm.joined_at,
                   up.username, up.display_name, up.profile_url
            FROM chat_members cm
            LEFT JOIN user_profiles up ON (cm.user_id = up.user_id OR cm.user_id = up.id)
            WHERE cm.chat_id = ? AND (cm.is_active = 1 OR cm.is_active IS NULL)
            ORDER BY cm.joined_at ASC
            ''',
            [chatId],
          );
          if (localRows.isNotEmpty) {
            return localRows.map((r) {
              return {
                'user_id': r['user_id'],
                'role': r['role'] ?? 'member',
                'is_active': r['is_active'],
                'joined_at': r['joined_at'],
                'user_profiles': {
                  'username': r['username'],
                  'display_name': r['display_name'],
                  'profile_url': r['profile_url'],
                },
              };
            }).toList();
          }
        } catch (e) {
          logW('PowerSync getChatMembers fallback to Supabase: $e');
        }
      }

      // 2. Supabase Cloud Fallback
      final membersResponse = await _supabase
          .from('chat_members')
          .select('user_id, role, is_active, joined_at')
          .eq('chat_id', chatId)
          .eq('is_active', true);

      final members = List<Map<String, dynamic>>.from(membersResponse);
      if (members.isEmpty) return [];

      // Fetch user profiles separately
      final userIds = members.map((m) => m['user_id'] as String).toList();
      final profilesResponse = await _supabase
          .from('user_profiles')
          .select('user_id, username, display_name, profile_url')
          .inFilter('user_id', userIds);

      final profilesMap = {
        for (final p in List<Map<String, dynamic>>.from(profilesResponse))
          p['user_id'] as String: p,
      };

      return members.map((m) {
        final profile = profilesMap[m['user_id']] ?? {};
        return {
          ...m,
          'user_profiles': {
            'username': profile['username'],
            'display_name': profile['display_name'],
            'profile_url': profile['profile_url'],
          },
        };
      }).toList();
    } catch (e) {
      logE('Error getting chat members', error: e);
      return [];
    }
  }

  Future<void> unbanUser(String chatId, String userId) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chat_members SET is_blocked = 0, is_active = 1, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [now, chatId, userId],
        );
      }

      await _supabase
          .from('chat_members')
          .update({'is_blocked': false, 'is_active': true, 'updated_at': now})
          .eq('chat_id', chatId)
          .eq('user_id', userId);
    } catch (e) {
      logE('Error unbanning user', error: e);
      rethrow;
    }
  }

  Future<void> banUser(String chatId, String userId) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chat_members SET is_blocked = 1, is_active = 0, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [now, chatId, userId],
        );
      }

      await _supabase
          .from('chat_members')
          .update({'is_blocked': true, 'is_active': false, 'updated_at': now})
          .eq('chat_id', chatId)
          .eq('user_id', userId);
    } catch (e) {
      logE('Error banning user', error: e);
      rethrow;
    }
  }

  Future<void> blockChat(String chatId, {String? otherUserId}) async {
    final userId = currentUserId;
    if (userId == null) return;

    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chat_members SET is_blocked = 1, is_active = 0, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [now, chatId, userId],
        );
      }

      await _supabase
          .from('chat_members')
          .update({'is_blocked': true, 'is_active': false, 'updated_at': now})
          .eq('chat_id', chatId)
          .eq('user_id', userId);

      if (otherUserId != null && otherUserId.isNotEmpty) {
        try {
          await _supabase.from('follows').upsert({
            'follower_id': userId,
            'following_id': otherUserId,
            'is_blocked': true,
            'updated_at': now,
          });
        } catch (_) {}
      }
    } catch (e) {
      logE('Error blocking chat $chatId', error: e);
      rethrow;
    }
  }

  Future<void> unblockChat(String chatId, {String? otherUserId}) async {
    final userId = currentUserId;
    if (userId == null) return;

    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chat_members SET is_blocked = 0, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [now, chatId, userId],
        );
      }

      await _supabase
          .from('chat_members')
          .update({'is_blocked': false, 'updated_at': now})
          .eq('chat_id', chatId)
          .eq('user_id', userId);

      if (otherUserId != null && otherUserId.isNotEmpty) {
        try {
          await _supabase
              .from('follows')
              .update({'is_blocked': false, 'updated_at': now})
              .eq('follower_id', userId)
              .eq('following_id', otherUserId);
        } catch (_) {}
      }
    } catch (e) {
      logE('Error unblocking chat $chatId', error: e);
      rethrow;
    }
  }

  Future<List<ChatModel>> getBlockedChats() async {
    final userId = currentUserId;
    if (userId == null) return [];

    try {
      if (_powerSync.isReady) {
        final rows = await _powerSync.db.getAll(
          r'''
          SELECT 
            c.*, 
            cm.role as member_role,
            cm.unread_count,
            cm.unread_mentions,
            cm.is_pinned,
            cm.is_muted,
            cm.is_archived,
            cm.is_blocked,
            COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id')) as other_user_id,
            COALESCE(p.display_name, json_extract(c.metadata, '$.other_user_full_name')) as other_full_name,
            COALESCE(p.username, json_extract(c.metadata, '$.other_username')) as other_username,
            COALESCE(p.profile_url, json_extract(c.metadata, '$.other_avatar_url')) as other_avatar_url
          FROM chats c
          INNER JOIN chat_members cm ON cm.chat_id = c.id AND cm.user_id = ? AND cm.is_blocked = 1
          LEFT JOIN chat_members cm2 ON c.id = cm2.chat_id AND cm2.user_id != ? AND c.type = 'one_on_one'
          LEFT JOIN user_profiles p ON p.user_id = COALESCE(cm2.user_id, json_extract(c.metadata, '$.other_user_id'))
          ORDER BY cm.updated_at DESC
          ''',
          [userId, userId],
        );
        if (rows.isNotEmpty) {
          return rows.map((row) {
            final map = _convertBooleans(Map<String, dynamic>.from(row));
            if (map['type'] == 'one_on_one') {
              final otherName = map['other_full_name'] ?? map['other_username'];
              if (otherName != null) map['name'] = otherName;
              if (map['other_avatar_url'] != null) {
                map['avatar'] = map['other_avatar_url'];
              }
            }
            return ChatModel.fromJson(map);
          }).toList();
        }
      }

      final response = await _supabase
          .from('chat_members')
          .select('chat_id, chats(*)')
          .eq('user_id', userId)
          .eq('is_blocked', true)
          .limit(200);

      final list = <ChatModel>[];
      for (final item in (response as List)) {
        if (item['chats'] != null) {
          final chatMap = _convertBooleans(
            Map<String, dynamic>.from(item['chats']),
          );
          list.add(ChatModel.fromJson(chatMap));
        }
      }
      return list;
    } catch (e) {
      logE('Error getting blocked chats', error: e);
      return [];
    }
  }

  Future<void> updateChatInfo({
    required String chatId,
    String? name,
    String? description,
    String? avatar,
    String? banner,
    ChatVisibility? visibility,
  }) async {
    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (name != null) updates['name'] = name;
    if (description != null) updates['description'] = description;
    if (avatar != null) updates['avatar'] = avatar;
    if (visibility != null) updates['visibility'] = visibility.toJson();

    if (banner != null) {
      final currentChatData = await _supabase
          .from('chats')
          .select('metadata')
          .eq('id', chatId)
          .single();
      final meta = Map<String, dynamic>.from(
        currentChatData['metadata'] as Map? ?? {},
      );
      meta['banner'] = banner;
      updates['metadata'] = meta;
    }

    await (await _supaClient).from('chats').update(updates).eq('id', chatId);

    // Local update for immediate UI feedback
    if (_powerSync.isReady) {
      try {
        final sets = <String>[];
        final args = <dynamic>[];
        if (name != null) {
          sets.add('name = ?');
          args.add(name);
        }
        if (description != null) {
          sets.add('description = ?');
          args.add(description);
        }
        if (avatar != null) {
          sets.add('avatar = ?');
          args.add(avatar);
        }
        if (visibility != null) {
          sets.add('visibility = ?');
          args.add(visibility.toJson());
        }
        if (updates.containsKey('metadata')) {
          sets.add('metadata = ?');
          args.add(jsonEncode(updates['metadata']));
        }
        if (sets.isNotEmpty) {
          args.add(chatId);
          await _powerSync.db.execute(
            'UPDATE chats SET ${sets.join(', ')} WHERE id = ?',
            args,
          );
        }
      } catch (e) {
        logW('Error updating local PowerSync chat info: $e');
      }
    }
  }

  Future<void> updateChatMetadata(
    String chatId,
    Map<String, dynamic> metadata,
  ) async {
    try {
      // 1. Remote update
      await _supabase
          .from('chats')
          .update({'metadata': metadata})
          .eq('id', chatId);

      // 2. Local update for immediate UI feedback
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          'UPDATE chats SET metadata = ? WHERE id = ?',
          [jsonEncode(metadata), chatId],
        );
      }
    } catch (e) {
      logE('Error updating chat metadata: $chatId', error: e);
      rethrow;
    }
  }

  // ============================================================
  // COMMUNITY REPORTS & MODERATION SYSTEM
  // ============================================================
  static final Map<String, List<ReportedItem>> _communityReportsByUser = {};

  List<ReportedItem> get _userReportsStore {
    final uid = currentUserId;
    if (uid == null || uid.isEmpty) return <ReportedItem>[];
    return _communityReportsByUser.putIfAbsent(uid, () => <ReportedItem>[]);
  }

  /// Clears locally cached moderation reports on logout / user switch.
  static void clearCachedCommunityReports([String? userId]) {
    if (userId != null) {
      _communityReportsByUser.remove(userId);
    } else {
      _communityReportsByUser.clear();
    }
  }

  Future<void> submitCommunityReport({
    required String? chatId,
    required String targetUserId,
    String? targetUserName,
    String? reportedContent,
    required String reason,
    String? details,
    bool alsoBlock = false,
  }) async {
    try {
      final uid = currentUserId;
      if (uid == null || uid.isEmpty) {
        throw StateError('Authentication required to submit reports');
      }
      final reportId = DateTime.now().millisecondsSinceEpoch.toString();
      final severity = (reason == 'harassment' || reason == 'hate_speech')
          ? 'high'
          : 'medium';

      final report = ReportedItem(
        id: reportId,
        type: reportedContent != null ? 'message' : 'user',
        chatId: chatId,
        content: details ?? 'Reported for $reason',
        reporterId: uid,
        reporterName: 'Community Member',
        reportedId: targetUserId,
        reportedName:
            targetUserName ??
            'User ${targetUserId.length >= 6 ? targetUserId.substring(0, 6) : targetUserId}',
        reportedContent: reportedContent,
        reason: reason,
        timestamp: DateTime.now(),
        status: 'pending',
        severity: severity,
      );

      _userReportsStore.insert(0, report);

      // Attempt remote Supabase insert if table exists
      try {
        await _supabase.from('community_reports').insert(report.toMap());
      } catch (e) {
        logW('Community report local fallback: $e');
      }

      if (alsoBlock && chatId != null) {
        await blockChat(chatId);
      }
    } catch (e) {
      logE('Error submitting community report', error: e);
      rethrow;
    }
  }

  Future<List<ReportedItem>> getCommunityReports({String? chatId}) async {
    final store = _userReportsStore;
    try {
      // 1. Try remote Supabase
      try {
        var query = _supabase.from('community_reports').select();
        if (chatId != null) {
          query = query.eq('chat_id', chatId);
        }
        final res = await query.order('timestamp', ascending: false).limit(100);
        final remoteReports = (res as List)
            .map((m) => ReportedItem.fromMap(m))
            .toList();
        if (remoteReports.isNotEmpty) {
          for (final r in remoteReports) {
            if (!store.any((local) => local.id == r.id)) {
              store.add(r);
            }
          }
        }
      } catch (e) {
        logW('Supabase community_reports fetch fallback: $e');
      }

      if (chatId != null) {
        return store
            .where((r) => r.chatId == null || r.chatId == chatId)
            .toList();
      }
      return List.from(store);
    } catch (e) {
      logE('Error fetching community reports', error: e);
      return List.from(store);
    }
  }

  Future<void> resolveCommunityReport(
    String reportId,
    String action, {
    String? adminId,
  }) async {
    try {
      final store = _userReportsStore;
      final index = store.indexWhere((r) => r.id == reportId);
      if (index != -1) {
        final r = store[index];
        r.status = 'resolved';
        r.resolvedAt = DateTime.now();
        r.resolvedBy = adminId ?? 'Community Admin';
        r.action = action;
      }

      try {
        await _supabase
            .from('community_reports')
            .update({
              'status': 'resolved',
              'resolved_at': DateTime.now().toIso8601String(),
              'resolved_by': adminId ?? 'Community Admin',
              'action': action,
            })
            .eq('id', reportId);
      } catch (e) {
        logW('Supabase update community report fallback: $e');
      }
    } catch (e) {
      logE('Error resolving community report', error: e);
    }
  }

  Future<void> dismissCommunityReport(
    String reportId, {
    String? adminId,
  }) async {
    try {
      final store = _userReportsStore;
      final index = store.indexWhere((r) => r.id == reportId);
      if (index != -1) {
        final r = store[index];
        r.status = 'dismissed';
        r.resolvedAt = DateTime.now();
        r.resolvedBy = adminId ?? 'Community Admin';
        r.action = 'Dismissed / No Violation';
      }

      try {
        await _supabase
            .from('community_reports')
            .update({
              'status': 'dismissed',
              'resolved_at': DateTime.now().toIso8601String(),
              'resolved_by': adminId ?? 'Community Admin',
              'action': 'Dismissed / No Violation',
            })
            .eq('id', reportId);
      } catch (e) {
        logW('Supabase dismiss community report fallback: $e');
      }
    } catch (e) {
      logE('Error dismissing community report', error: e);
    }
  }

  Future<void> removeMember(String chatId, String targetUserId) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          r'UPDATE chat_members SET is_active = 0, is_blocked = 1, updated_at = ? WHERE chat_id = ? AND user_id = ?',
          [now, chatId, targetUserId],
        );
      }
      await _supabase
          .from('chat_members')
          .update({'is_active': false, 'is_blocked': true, 'updated_at': now})
          .match({'chat_id': chatId, 'user_id': targetUserId});
    } catch (e) {
      logE('Error removing member $targetUserId from $chatId', error: e);
    }
  }

  Future<void> deleteMessage(String messageId) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      if (_powerSync.isReady) {
        await _powerSync.db.execute(
          r'UPDATE chat_messages SET is_deleted = 1, text_content = NULL, updated_at = ? WHERE id = ?',
          [now, messageId],
        );
      }
      await _supabase
          .from('chat_messages')
          .update({'is_deleted': true, 'text_content': null, 'updated_at': now})
          .eq('id', messageId);
    } catch (e) {
      logE('Error deleting message $messageId', error: e);
    }
  }

  Future<void> updateChatPermissions({
    required String chatId,
    String? whoCanSend,
    String? whoCanAddMembers,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final updates = <String, dynamic>{
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (whoCanSend != null) updates['who_can_send'] = whoCanSend;
      if (whoCanAddMembers != null) {
        updates['who_can_add_members'] = whoCanAddMembers;
      }
      if (metadata != null) updates['metadata'] = metadata;

      if (_powerSync.isReady) {
        final metaStr = metadata != null ? jsonEncode(metadata) : null;
        await _powerSync.db.execute(
          r'''
          UPDATE chats SET 
            who_can_send = COALESCE(?, who_can_send),
            who_can_add_members = COALESCE(?, who_can_add_members),
            metadata = COALESCE(?, metadata),
            updated_at = ?
          WHERE id = ?
          ''',
          [
            whoCanSend,
            whoCanAddMembers,
            metaStr,
            DateTime.now().toUtc().toIso8601String(),
            chatId,
          ],
        );
      }

      await _supabase.from('chats').update(updates).eq('id', chatId);
    } catch (e) {
      logE('Error updating chat permissions for $chatId', error: e);
    }
  }
}
