import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'dart:convert';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';

class ChatMessageRepository {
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

  RealtimeChannel? _activeChannel;
  ManagedRealtimeSubscription? _realtimeManager;
  final _typingController =
      StreamController<Map<String, List<String>>>.broadcast();

  String? _currentUserId;

  ChatMessageRepository({SupabaseClient? supabase, PowerSyncService? powerSync})
    : _injectedSupabase = supabase,
      _powerSync = powerSync ?? PowerSyncService();

  void setCurrentUserId(String userId) {
    _currentUserId = userId;
  }

  String? get currentUserId =>
      _currentUserId ??
      (_injectedSupabase ?? SupabaseService().tryClient)?.auth.currentUser?.id;

  Stream<Map<String, List<String>>> get typingStream =>
      _typingController.stream;

  final Map<String, List<String>> _typingMap = {};
  final Map<String, Timer> _userTypingTimers = {};
  String? _activeChatId;

  void subscribeToChatRealtime(String chatId) {
    if (_activeChatId == chatId &&
        (_activeChannel != null || _realtimeManager != null)) {
      return;
    }
    unsubscribeFromChatRealtime();

    _activeChatId = chatId;
    try {
      _realtimeManager = ManagedRealtimeSubscription(
        tag: 'ChatMessageRepo',
        clientResolver: () => _supabase,
        buildChannel: (client) {
          final channel = client.channel('chat_realtime_$chatId');
          setChannel(channel);
          return channel;
        },
      )..start();
    } catch (e) {
      logW('Failed to subscribe to chat realtime: $e');
    }
  }

  void unsubscribeFromChatRealtime([String? chatId]) {
    final targetId = chatId ?? _activeChatId;
    if (targetId != null) {
      if (currentUserId != null && _activeChannel != null) {
        try {
          _activeChannel?.sendBroadcastMessage(
            event: 'typing',
            payload: {
              'user_id': currentUserId,
              'chat_id': targetId,
              'is_typing': false,
            },
          );
        } catch (_) {}
      }
      _userTypingTimers.forEach((key, timer) {
        if (key.startsWith('$targetId:')) timer.cancel();
      });
      _userTypingTimers.removeWhere((key, _) => key.startsWith('$targetId:'));
      _typingMap.remove(targetId);
      _typingController.add(Map<String, List<String>>.from(_typingMap));
    }

    _realtimeManager?.disposeSync();
    _realtimeManager = null;

    if (_activeChannel != null) {
      try {
        _supabase.removeChannel(_activeChannel!);
      } catch (_) {}
      _activeChannel = null;
    }
    if (chatId == null || _activeChatId == chatId) {
      _activeChatId = null;
    }
  }

  void sendTyping(String chatId, bool isTyping) {
    final uid = currentUserId;
    if (uid == null) return;

    if (_activeChannel == null || _activeChatId != chatId) {
      subscribeToChatRealtime(chatId);
    }

    try {
      _activeChannel?.sendBroadcastMessage(
        event: 'typing',
        payload: {'user_id': uid, 'chat_id': chatId, 'is_typing': isTyping},
      );
    } catch (e) {
      logW('Error sending typing event: $e');
    }
  }

  Stream<Map<String, List<String>>> watchTyping(String chatId) {
    return _typingController.stream;
  }

  void setChannel(RealtimeChannel channel) {
    _activeChannel = channel;
    _activeChannel!.onBroadcast(
      event: 'typing',
      callback: (payload) {
        final data = Map<String, dynamic>.from(payload);
        final chatId = data['chat_id'] as String?;
        final userId = data['user_id'] as String?;
        final isTyping = data['is_typing'] as bool? ?? false;

        if (chatId == null || userId == null) return;
        // Do not show typing indicator for oneself
        if (userId == currentUserId) return;

        final timerKey = '$chatId:$userId';
        _userTypingTimers[timerKey]?.cancel();
        _userTypingTimers.remove(timerKey);

        final chatTyping = List<String>.from(_typingMap[chatId] ?? []);

        if (isTyping) {
          if (!chatTyping.contains(userId)) chatTyping.add(userId);
          // Auto-expire after 4s if user stops typing without sending stop event
          _userTypingTimers[timerKey] = Timer(const Duration(seconds: 4), () {
            _typingMap[chatId]?.remove(userId);
            _userTypingTimers.remove(timerKey);
            _typingController.add(Map<String, List<String>>.from(_typingMap));
          });
        } else {
          chatTyping.remove(userId);
        }

        _typingMap[chatId] = chatTyping;
        _typingController.add(Map<String, List<String>>.from(_typingMap));
      },
    );

    // ⚡ Ultra-fast Realtime: Instant message arrival on partner device (sub-50ms)
    _activeChannel!.onBroadcast(
      event: 'new_message',
      callback: (payload) async {
        try {
          final data = Map<String, dynamic>.from(payload);
          final senderId = data['sender_id'] as String?;
          if (senderId == currentUserId) return; // Ignore own echo

          final msgId = data['id'] as String?;
          final msgChatId = data['chat_id'] as String?;
          if (msgId == null || msgChatId == null) return;

          final now = DateTime.now().toUtc().toIso8601String();
          final meta = data['metadata'];
          final metaJson = meta is Map ? jsonEncode(meta) : (meta as String?);

          await _powerSync.db.execute(
            r'''
            INSERT OR REPLACE INTO chat_messages (
              id, chat_id, sender_id, type, text_content, metadata, reply_to_id,
              mentioned_user_ids, status, created_at, sent_at, updated_at,
              is_deleted, is_pinned, is_edited,
              shared_content_type, shared_content_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 0, 0, ?, ?)
            ''',
            [
              msgId,
              msgChatId,
              senderId,
              data['type'] ?? 'text',
              data['text_content'],
              metaJson,
              data['reply_to_id'],
              data['mentioned_user_ids'] != null
                  ? (data['mentioned_user_ids'] is String
                        ? data['mentioned_user_ids']
                        : jsonEncode(data['mentioned_user_ids']))
                  : null,
              'sent',
              data['created_at'] ?? now,
              data['sent_at'] ?? now,
              data['updated_at'] ?? now,
              data['shared_content_type'],
              data['shared_content_id'],
            ],
          );

          await _powerSync.db.execute(
            'UPDATE chats SET last_message_at = ?, updated_at = ? WHERE id = ?',
            [now, now, msgChatId],
          );
        } catch (e) {
          logW('Error processing realtime new_message: $e');
        }
      },
    );

    // ⚡ Ultra-fast Realtime: Instant message edit
    _activeChannel!.onBroadcast(
      event: 'message_edited',
      callback: (payload) async {
        try {
          final data = Map<String, dynamic>.from(payload);
          final msgId = data['message_id'] as String?;
          final newText = data['new_text'] as String?;
          if (msgId == null || newText == null) return;

          final now = DateTime.now().toUtc().toIso8601String();
          await _powerSync.db.execute(
            'UPDATE chat_messages SET text_content = ?, is_edited = 1, edited_at = ?, updated_at = ? WHERE id = ?',
            [newText, now, now, msgId],
          );
        } catch (e) {
          logW('Error processing realtime message_edited: $e');
        }
      },
    );

    // ⚡ Ultra-fast Realtime: Instant message delete
    _activeChannel!.onBroadcast(
      event: 'message_deleted',
      callback: (payload) async {
        try {
          final data = Map<String, dynamic>.from(payload);
          final msgId = data['message_id'] as String?;
          if (msgId == null) return;

          final now = DateTime.now().toUtc().toIso8601String();
          await _powerSync.db.execute(
            'UPDATE chat_messages SET is_deleted = 1, text_content = null, updated_at = ? WHERE id = ?',
            [now, msgId],
          );
        } catch (e) {
          logW('Error processing realtime message_deleted: $e');
        }
      },
    );

    // ⚡ Ultra-fast Realtime: Instant reaction update
    _activeChannel!.onBroadcast(
      event: 'reaction_updated',
      callback: (payload) async {
        try {
          final data = Map<String, dynamic>.from(payload);
          final msgId = data['message_id'] as String?;
          final reactions = data['reactions'];
          if (msgId == null || reactions == null) return;

          final now = DateTime.now().toUtc().toIso8601String();
          final reactionsJson = reactions is String
              ? reactions
              : jsonEncode(reactions);
          await _powerSync.db.execute(
            'UPDATE chat_messages SET reactions = ?, updated_at = ? WHERE id = ?',
            [reactionsJson, now, msgId],
          );
        } catch (e) {
          logW('Error processing realtime reaction_updated: $e');
        }
      },
    );
  }

  Future<void> _broadcastToRecipient(
    String chatId,
    Map<String, dynamic> payload,
  ) async {
    try {
      final rows = await _powerSync.db.getAll(
        'SELECT user_id FROM chat_members WHERE chat_id = ? AND user_id != ? LIMIT 1',
        [chatId, currentUserId],
      );
      if (rows.isNotEmpty) {
        final recipientId = rows.first['user_id'] as String?;
        if (recipientId != null && recipientId.isNotEmpty) {
          final ch = _supabase.channel('call_user_$recipientId');
          await ch.sendBroadcastMessage(
            event: 'chat_message',
            payload: payload,
          );
        }
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // MESSAGES
  // ---------------------------------------------------------------------------

  Future<List<ChatMessageModel>> getRecentMessages(
    String chatId, {
    int limit = 50,
  }) async {
    if (!_powerSync.isReady) return [];
    try {
      final rows = await _powerSync.db.getAll(
        r'''
      SELECT 
        m.*,
        COALESCE(p.display_name, p.username, 'user_' || SUBSTR(m.sender_id, 1, 4)) as sender_name,
        p.profile_url as sender_avatar,
        (
          SELECT json_group_array(
            json_object(
              'id', a.id,
              'message_id', a.message_id,
              'chat_id', a.chat_id,
              'type', a.type,
              'url', a.url,
              'thumbnail_url', a.thumbnail_url,
              'file_name', a.file_name,
              'file_size', a.file_size,
              'mime_type', a.mime_type,
              'width', a.width,
              'height', a.height,
              'duration', a.duration,
              'sort_order', a.sort_order,
              'created_at', a.created_at
            )
          )
          FROM chat_message_attachments a
          WHERE a.message_id = m.id
        ) as attachments_data
      FROM chat_messages m
      LEFT JOIN user_profiles p ON m.sender_id = p.user_id
      WHERE m.chat_id = ?
      ORDER BY COALESCE(m.sent_at, m.created_at) DESC LIMIT ?
      ''',
        [chatId, limit],
      );

      return rows
          .map(
            (row) => ChatMessageModel.fromJson(
              Map<String, dynamic>.from(row),
              currentUserId: currentUserId,
            ),
          )
          .where((m) => !m.isDeletedForUser(currentUserId))
          .toList();
    } catch (e) {
      logW('getRecentMessages error: $e');
      return [];
    }
  }

  Stream<List<ChatMessageModel>> watchMessages(
    String chatId, {
    int limit = 50,
  }) async* {
    if (!_powerSync.isReady) {
      try {
        await _powerSync.waitForReady(timeout: const Duration(seconds: 5));
      } catch (_) {}
    }
    if (!_powerSync.isReady) {
      yield [];
      return;
    }
    yield* _powerSync.db
        .watch(
          r'''
      SELECT 
        m.*,
        COALESCE(p.display_name, p.username, 'user_' || SUBSTR(m.sender_id, 1, 4)) as sender_name,
        p.profile_url as sender_avatar,
        (
          SELECT json_group_array(
            json_object(
              'id', a.id,
              'message_id', a.message_id,
              'chat_id', a.chat_id,
              'type', a.type,
              'url', a.url,
              'thumbnail_url', a.thumbnail_url,
              'file_name', a.file_name,
              'file_size', a.file_size,
              'mime_type', a.mime_type,
              'width', a.width,
              'height', a.height,
              'duration', a.duration,
              'sort_order', a.sort_order,
              'created_at', a.created_at
            )
          )
          FROM chat_message_attachments a
          WHERE a.message_id = m.id
        ) as attachments_data
      FROM chat_messages m
      LEFT JOIN user_profiles p ON m.sender_id = p.user_id
      WHERE m.chat_id = ?
      ORDER BY COALESCE(m.sent_at, m.created_at) DESC LIMIT ?
      ''',
          parameters: [chatId, limit],
        )
        .map((rows) {
          return rows
              .map(
                (row) => ChatMessageModel.fromJson(
                  Map<String, dynamic>.from(row),
                  currentUserId: currentUserId,
                ),
              )
              .where((m) => !m.isDeletedForUser(currentUserId))
              .toList();
        });
  }

  Future<void> syncRemoteMessagesIfEmpty(String chatId) =>
      syncRemoteMessages(chatId);

  Future<void> syncRemoteMessages(String chatId) async {
    try {
      if (!_powerSync.isReady || !_powerSync.isOnline) return;
      final supa = await _supaClient;
      final remoteMsgs = await supa
          .from('chat_messages')
          .select()
          .eq('chat_id', chatId)
          .order('created_at', ascending: false)
          .limit(100);
      if (remoteMsgs.isNotEmpty) {
        await _powerSync.db.writeTransaction((tx) async {
          for (final raw in remoteMsgs) {
            final m = Map<String, dynamic>.from(raw);
            await tx.execute(
              r'''
              INSERT OR REPLACE INTO chat_messages (
                id, chat_id, sender_id, type, text_content, metadata,
                reply_to_id, forwarded_from_message_id, forward_count,
                shared_content_type, shared_content_id, system_event_type,
                system_event_data, reactions, mentioned_user_ids,
                is_edited, is_deleted, is_pinned, pinned_at, pinned_by,
                status, sent_at, edited_at, expires_at, created_at, updated_at
              ) VALUES (
                ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
              )
              ''',
              [
                m['id'],
                m['chat_id'],
                m['sender_id'],
                m['type'] ?? 'text',
                m['text_content'],
                m['metadata'] is Map
                    ? jsonEncode(m['metadata'])
                    : m['metadata'],
                m['reply_to_id'],
                m['forwarded_from_message_id'],
                m['forward_count'] ?? 0,
                m['shared_content_type'],
                m['shared_content_id'],
                m['system_event_type'],
                m['system_event_data'] is Map
                    ? jsonEncode(m['system_event_data'])
                    : m['system_event_data'],
                m['reactions'] is Map
                    ? jsonEncode(m['reactions'])
                    : m['reactions'],
                m['mentioned_user_ids'] is List ||
                        m['mentioned_user_ids'] is Map
                    ? jsonEncode(m['mentioned_user_ids'])
                    : m['mentioned_user_ids'],
                m['is_edited'] == true ? 1 : 0,
                m['is_deleted'] == true ? 1 : 0,
                m['is_pinned'] == true ? 1 : 0,
                m['pinned_at'],
                m['pinned_by'],
                m['status'] ?? 'sent',
                m['sent_at'] ?? m['created_at'],
                m['edited_at'],
                m['expires_at'],
                m['created_at'],
                m['updated_at'] ?? m['created_at'],
              ],
            );
          }
        });
      }
    } catch (e) {
      logW('syncRemoteMessages warning: $e');
    }
  }

  Stream<List<ChatMessageModel>> watchPinnedMessages(String chatId) {
    if (!_powerSync.isReady) return Stream.value([]);
    return _powerSync.db
        .watch(
          r'''
      SELECT 
        m.*,
        COALESCE(p.display_name, p.username, 'user_' || SUBSTR(m.sender_id, 1, 4)) as sender_name,
        p.profile_url as sender_avatar,
        (
          SELECT json_group_array(
            json_object(
              'id', a.id,
              'message_id', a.message_id,
              'chat_id', a.chat_id,
              'type', a.type,
              'url', a.url,
              'thumbnail_url', a.thumbnail_url,
              'file_name', a.file_name,
              'file_size', a.file_size,
              'mime_type', a.mime_type,
              'width', a.width,
              'height', a.height,
              'duration', a.duration,
              'sort_order', a.sort_order,
              'created_at', a.created_at
            )
          )
          FROM chat_message_attachments a
          WHERE a.message_id = m.id
        ) as attachments_data
      FROM chat_messages m 
      LEFT JOIN user_profiles p ON m.sender_id = p.user_id
      WHERE m.chat_id = ? AND m.is_pinned = 1 AND m.is_deleted = 0
      ORDER BY m.pinned_at DESC
      ''',
          parameters: [chatId],
        )
        .map((rows) {
          return rows
              .map(
                (row) => ChatMessageModel.fromJson(
                  Map<String, dynamic>.from(row),
                  currentUserId: currentUserId,
                ),
              )
              .toList();
        });
  }

  // ---------------------------------------------------------------------------
  // WRITES
  // ---------------------------------------------------------------------------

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
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('not an active member') ||
          errStr.contains('p0001')) {
        logW(
          'Remote mark_chat_as_read unauthorized for $chatId ($e) — checking 1:1 membership recovery',
        );
        try {
          String? otherUid;
          if (_powerSync.isReady) {
            final memberRow = await _powerSync.db.getOptional(
              'SELECT is_blocked FROM chat_members WHERE chat_id = ? AND user_id = ? LIMIT 1',
              [chatId, userId],
            );
            final blockedVal = memberRow?['is_blocked'];
            final isBlocked =
                blockedVal == 1 ||
                blockedVal == true ||
                blockedVal == '1' ||
                blockedVal == 'true';
            if (!isBlocked) {
              final chatRow = await _powerSync.db.getOptional(
                'SELECT type, created_by, metadata FROM chats WHERE id = ? LIMIT 1',
                [chatId],
              );
              if (chatRow != null && chatRow['type'] == 'one_on_one') {
                final createdBy = chatRow['created_by']?.toString();
                if (createdBy != null &&
                    createdBy.isNotEmpty &&
                    createdBy != userId) {
                  otherUid = createdBy;
                } else if (chatRow['metadata'] != null) {
                  final rawMeta = chatRow['metadata'];
                  dynamic meta;
                  if (rawMeta is Map) {
                    meta = rawMeta;
                  } else if (rawMeta is String) {
                    final trimmed = rawMeta.trim();
                    if (trimmed.isNotEmpty && trimmed != 'null') {
                      try {
                        meta = jsonDecode(trimmed);
                      } catch (_) {}
                    }
                  }
                  if (meta is Map) {
                    for (final key in const [
                      'user1_id',
                      'user2_id',
                      'other_user_id',
                    ]) {
                      final candidate = meta[key]?.toString();
                      if (candidate != null &&
                          candidate.isNotEmpty &&
                          candidate != userId) {
                        otherUid = candidate;
                        break;
                      }
                    }
                  }
                }
              }
            }
          }
          if (otherUid != null && otherUid.isNotEmpty) {
            final supa = await _supaClient;
            await supa.rpc(
              'get_or_create_direct_chat',
              params: {
                'p_user1_id': userId,
                'p_user2_id': otherUid,
                'p_metadata': <String, dynamic>{'other_user_id': otherUid},
              },
            );
            await supa.rpc(
              'mark_chat_as_read',
              params: {'p_chat_id': chatId, 'p_user_id': userId},
            );
            return;
          }
        } catch (healErr) {
          logW('Remote markAsRead self-heal note: $healErr');
        }
        return;
      }

      logW(
        'Remote mark_chat_as_read RPC error, falling back to direct update: $e',
      );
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
        logE('Remote markAsRead fallback error', error: err);
      }
    }
  }

  Future<String> sendMessage({
    required String chatId,
    required String text,
    String? replyToId,
    List<String>? mentionedUserIds,
  }) async {
    if (currentUserId == null) throw 'Not authenticated';

    final messageId = const Uuid().v4();
    final now = DateTime.now().toUtc().toIso8601String();

    try {
      await _powerSync.db.writeTransaction((tx) async {
        await tx.execute(
          r'''
          INSERT INTO chat_messages (
            id, chat_id, sender_id, type, text_content, reply_to_id, 
            mentioned_user_ids, status, created_at, sent_at, updated_at,
            is_deleted, is_pinned, is_edited,
            shared_content_type, shared_content_id
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
          [
            messageId,
            chatId,
            currentUserId,
            'text',
            text,
            replyToId,
            mentionedUserIds != null && mentionedUserIds.isNotEmpty
                ? jsonEncode({'items': mentionedUserIds})
                : null,
            'sending',
            now,
            now,
            now,
            0,
            0,
            0,
            null, // type
            null, // id
          ],
        );
        // ...

        await tx.execute(
          'UPDATE chats SET last_message_at = ?, updated_at = ? WHERE id = ?',
          [now, now, chatId],
        );
      });

      final mentionsMap =
          mentionedUserIds != null && mentionedUserIds.isNotEmpty
          ? {'items': mentionedUserIds}
          : null;

      // ⚡ Sub-50ms Ultra Realtime: Broadcast message immediately to partner device
      final messagePayload = {
        'id': messageId,
        'chat_id': chatId,
        'sender_id': currentUserId,
        'type': 'text',
        'text_content': text,
        'reply_to_id': replyToId,
        'mentioned_user_ids': mentionsMap,
        'status': 'sent',
        'created_at': now,
        'sent_at': now,
        'updated_at': now,
      };

      try {
        _activeChannel?.sendBroadcastMessage(
          event: 'new_message',
          payload: messagePayload,
        );
      } catch (_) {}

      // Broadcast to recipient user channel (e.g. for chat list / background updates)
      unawaited(_broadcastToRecipient(chatId, messagePayload));

      // Parallel direct insert into Supabase for zero-delay remote availability
      unawaited(
        _supaClient
            .then((client) {
              return client.from('chat_messages').insert({
                'id': messageId,
                'chat_id': chatId,
                'sender_id': currentUserId,
                'type': 'text',
                'text_content': text,
                'reply_to_id': replyToId,
                'mentioned_user_ids': mentionsMap,
                'status': 'sent',
                'created_at': now,
                'sent_at': now,
                'updated_at': now,
              });
            })
            .then((_) {}, onError: (_) {}),
      );

      return messageId;
    } catch (e) {
      logE('Error sending message', error: e);
      rethrow;
    }
  }

  Future<void> deleteMessageForEveryone(String messageId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await _powerSync.db.execute(
        'UPDATE chat_messages SET is_deleted = 1, text_content = null, updated_at = ? WHERE id = ?',
        [now, messageId],
      );
    } catch (e) {
      logE('Error deleting message locally for everyone', error: e);
    }

    try {
      _activeChannel?.sendBroadcastMessage(
        event: 'message_deleted',
        payload: {'message_id': messageId},
      );
    } catch (_) {}

    try {
      await (await _supaClient)
          .from('chat_messages')
          .update({'is_deleted': true, 'text_content': null, 'updated_at': now})
          .eq('id', messageId);
    } catch (e) {
      logE('Backend message deletion for everyone error', error: e);
    }
  }

  Future<void> deleteMessageForMe(String messageId) async {
    try {
      await _powerSync.db.execute('DELETE FROM chat_messages WHERE id = ?', [
        messageId,
      ]);
    } catch (e) {
      logE('Local message deletion for me error', error: e);
    }

    try {
      final supa = await _supaClient;
      await supa.rpc(
        'delete_message_for_me',
        params: {'p_message_id': messageId},
      );
    } catch (e) {
      logE('Backend delete_message_for_me RPC error', error: e);
    }
  }

  Future<void> pinMessage(String messageId, bool pinned) async {
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await _powerSync.db.execute(
        'UPDATE chat_messages SET is_pinned = ?, pinned_at = ?, pinned_by = ?, updated_at = ? WHERE id = ?',
        [
          pinned ? 1 : 0,
          pinned ? now : null,
          pinned ? currentUserId : null,
          now,
          messageId,
        ],
      );
    } catch (e) {
      logE('Error pinning message local', error: e);
    }

    try {
      await (await _supaClient)
          .from('chat_messages')
          .update({
            'is_pinned': pinned,
            'pinned_at': pinned ? now : null,
            'pinned_by': pinned ? currentUserId : null,
            'updated_at': now,
          })
          .eq('id', messageId);
    } catch (e) {
      logE('Error pinning message remote', error: e);
    }
  }

  Future<void> editMessage({
    required String messageId,
    required String newText,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await _powerSync.db.execute(
        'UPDATE chat_messages SET text_content = ?, is_edited = 1, edited_at = ?, updated_at = ? WHERE id = ?',
        [newText, now, now, messageId],
      );
    } catch (e) {
      logE('Error editing message local', error: e);
    }

    try {
      _activeChannel?.sendBroadcastMessage(
        event: 'message_edited',
        payload: {'message_id': messageId, 'new_text': newText},
      );
    } catch (_) {}

    try {
      await (await _supaClient)
          .from('chat_messages')
          .update({
            'text_content': newText,
            'is_edited': true,
            'edited_at': now,
            'updated_at': now,
          })
          .eq('id', messageId);
    } catch (e) {
      logE('Error editing message remote', error: e);
    }
  }

  Future<void> updateSharedPollMessage({
    required String messageId,
    required String question,
    required List<String> options,
    required int durationMinutes,
    required bool allowMultiple,
    List<Map<String, dynamic>>? existingOptions,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();

    final List<Map<String, dynamic>> updatedOptions = [];
    int totalVotes = 0;

    for (var i = 0; i < options.length; i++) {
      final text = options[i];
      if (existingOptions != null && i < existingOptions.length) {
        final prev = existingOptions[i];
        final voters = List<String>.from(prev['voter_ids'] ?? []);
        final votes = prev['votes'] ?? voters.length;
        totalVotes += (votes is int ? votes : 0);
        updatedOptions.add({
          'id': prev['id'] ?? const Uuid().v4(),
          'text': text,
          'votes': votes,
          'voter_ids': voters,
        });
      } else {
        updatedOptions.add({
          'id': const Uuid().v4(),
          'text': text,
          'votes': 0,
          'voter_ids': <String>[],
        });
      }
    }

    final metadataMap = {
      'question': question,
      'options': updatedOptions,
      'duration_minutes': durationMinutes,
      'allow_multiple': allowMultiple,
      'total_votes': totalVotes,
      'updated_at': now,
    };
    final metadataJson = jsonEncode(metadataMap);

    try {
      await _powerSync.db.execute(
        'UPDATE chat_messages SET text_content = ?, metadata = ?, is_edited = 1, edited_at = ?, updated_at = ? WHERE id = ?',
        [question, metadataJson, now, now, messageId],
      );
    } catch (e) {
      logE('Error updating poll local', error: e);
    }

    try {
      await (await _supaClient)
          .from('chat_messages')
          .update({
            'text_content': question,
            'metadata': metadataMap,
            'is_edited': true,
            'edited_at': now,
            'updated_at': now,
          })
          .eq('id', messageId);
    } catch (e) {
      logE('Error updating poll remote', error: e);
    }
  }

  Future<void> updateSharedTaskMessage({
    required String messageId,
    required String title,
    String? description,
    required DateTime dueDate,
    String? status,
    String? categoryId,
    String? categoryName,
    String? categoryIcon,
    String? categoryColor,
    String? subType,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();

    final metadataMap = {
      'title': title,
      'description': description,
      'due_date': dueDate.toUtc().toIso8601String(),
      'status': status ?? 'pending',
      'category_id': categoryId,
      'category_name': categoryName,
      'category_icon': categoryIcon,
      'category_color': categoryColor,
      'sub_type': subType,
      'updated_at': now,
    };
    final metadataJson = jsonEncode(metadataMap);

    try {
      await _powerSync.db.execute(
        'UPDATE chat_messages SET text_content = ?, metadata = ?, is_edited = 1, edited_at = ?, updated_at = ? WHERE id = ?',
        [title, metadataJson, now, now, messageId],
      );
    } catch (e) {
      logE('Error updating task local', error: e);
    }

    try {
      await (await _supaClient)
          .from('chat_messages')
          .update({
            'text_content': title,
            'metadata': metadataMap,
            'is_edited': true,
            'edited_at': now,
            'updated_at': now,
          })
          .eq('id', messageId);
    } catch (e) {
      logE('Error updating task remote', error: e);
    }
  }

  Future<String> sendSharedContent({
    required String chatId,
    required String type,
    String? contentId,
    String? textContent,
    Map<String, dynamic>? snapshot,
    String? replyToId,
  }) async {
    if (currentUserId == null) throw 'Not authenticated';

    final messageId = const Uuid().v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final metadataJson = jsonEncode(snapshot ?? {});

    try {
      await _powerSync.db.writeTransaction((tx) async {
        await tx.execute(
          r'''
          INSERT INTO chat_messages (
            id, chat_id, sender_id, type, text_content, metadata, reply_to_id, 
            status, created_at, sent_at, updated_at,
            is_deleted, is_pinned, is_edited,
            shared_content_type, shared_content_id
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
          [
            messageId,
            chatId,
            currentUserId,
            'shared_content',
            textContent,
            metadataJson,
            replyToId,
            'sending',
            now,
            now,
            now,
            0,
            0,
            0,
            type,
            contentId,
          ],
        );

        await tx.execute(
          'UPDATE chats SET last_message_at = ?, updated_at = ? WHERE id = ?',
          [now, now, chatId],
        );
      });

      if (_powerSync.isOnline) {
        try {
          final client = await _supaClient;
          await client.from('chat_messages').insert({
            'id': messageId,
            'chat_id': chatId,
            'sender_id': currentUserId,
            'type': 'shared_content',
            'text_content': textContent,
            'metadata': snapshot ?? {},
            'reply_to_id': replyToId,
            'status': 'sent',
            'created_at': now,
            'sent_at': now,
            'updated_at': now,
            'is_deleted': false,
            'is_pinned': false,
            'is_edited': false,
            'shared_content_type': type,
            'shared_content_id': contentId,
          });
          await client
              .from('chats')
              .update({'last_message_at': now, 'updated_at': now})
              .eq('id', chatId);
        } catch (e) {
          logW('Direct Supabase insert warning: $e');
        }
      }

      return messageId;
    } catch (e) {
      logE('Error sending shared content', error: e);
      rethrow;
    }
  }

  Future<void> voteInPoll({
    required String messageId,
    required String optionId,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw 'Not authenticated';

    // 1. Fetch current message snapshot
    final rows = await _powerSync.db.getAll(
      'SELECT metadata FROM chat_messages WHERE id = ?',
      [messageId],
    );
    if (rows.isEmpty) throw 'Message not found';

    final rawSnapshot = rows.first['metadata'];
    if (rawSnapshot == null) throw 'Poll snapshot not found';

    Map<String, dynamic> snapshot;
    if (rawSnapshot is Map) {
      snapshot = Map<String, dynamic>.from(rawSnapshot);
    } else if (rawSnapshot is String) {
      if (rawSnapshot.isEmpty || rawSnapshot == '{}') {
        throw 'Poll snapshot is empty';
      }
      try {
        final decoded = jsonDecode(rawSnapshot);
        if (decoded is Map) {
          snapshot = Map<String, dynamic>.from(decoded);
        } else if (decoded is String) {
          // Handle potential double-encoding
          final doubleDecoded = jsonDecode(decoded);
          if (doubleDecoded is Map) {
            snapshot = Map<String, dynamic>.from(doubleDecoded);
          } else {
            throw 'Invalid poll snapshot format (not a map after double-decode)';
          }
        } else {
          throw 'Invalid poll snapshot format (not a map)';
        }
      } catch (e) {
        throw 'Failed to parse poll snapshot: $e';
      }
    } else {
      throw 'Unexpected poll snapshot type: ${rawSnapshot.runtimeType}';
    }

    final optionsList = snapshot['options'];
    if (optionsList == null || optionsList is! List) {
      throw 'Options not found in snapshot';
    }

    final List<Map<String, dynamic>> options = [];
    final List list = optionsList;
    for (var i = 0; i < list.length; i++) {
      final e = list[i];
      if (e is Map) {
        options.add(Map<String, dynamic>.from(e));
      } else if (e is String) {
        options.add({'id': 'legacy_$i', 'text': e, 'votes': 0});
      }
    }

    final allowMultiple = snapshot['allow_multiple'] == true;

    // Normalize voter_ids for each option
    for (var opt in options) {
      final rawVoters = opt['voter_ids'];
      final List<String> voters = [];
      if (rawVoters is List) {
        voters.addAll(rawVoters.map((e) => e.toString()));
      }
      opt['voter_ids'] = voters;
    }

    if (allowMultiple) {
      // Toggle for the specific option
      for (var opt in options) {
        if (opt['id'] == optionId) {
          final List<String> voters = List<String>.from(opt['voter_ids']);
          if (voters.contains(userId)) {
            voters.remove(userId);
          } else {
            voters.add(userId);
          }
          opt['voter_ids'] = voters;
          opt['votes'] = voters.length;
          break;
        }
      }
    } else {
      // Single choice: toggle current option or switch vote
      for (var opt in options) {
        final List<String> voters = List<String>.from(opt['voter_ids']);
        if (opt['id'] == optionId) {
          if (voters.contains(userId)) {
            voters.remove(userId);
          } else {
            voters.add(userId);
          }
        } else {
          voters.remove(userId);
        }
        opt['voter_ids'] = voters;
        opt['votes'] = voters.length;
      }
    }

    // Recalculate total votes
    int totalVotes = 0;
    for (var opt in options) {
      totalVotes += (opt['votes'] as int? ?? 0);
    }

    snapshot['options'] = options;
    snapshot['total_votes'] = totalVotes;

    // 3. Persist local update
    await _powerSync.db.execute(
      'UPDATE chat_messages SET metadata = ? WHERE id = ?',
      [jsonEncode(snapshot), messageId],
    );

    // 4. Remote update
    try {
      await _supabase
          .from('chat_messages')
          .update({'metadata': snapshot})
          .eq('id', messageId);
    } catch (e) {
      logE('Remote poll vote error', error: e);
    }
  }

  Future<ChatResult<String>> toggleReaction(
    String messageId,
    String emoji,
  ) async {
    final userId = currentUserId;
    if (userId == null) return ChatResult.fail('Not authenticated');

    final now = DateTime.now().toUtc().toIso8601String();
    Map<String, dynamic> optimisticReactions = {};

    // 1. Instant local optimistic update via PowerSync (0ms UI latency)
    try {
      final rows = await _powerSync.db.getAll(
        'SELECT reactions FROM chat_messages WHERE id = ?',
        [messageId],
      );
      if (rows.isNotEmpty) {
        final rawReactions = rows.first['reactions'];
        if (rawReactions is Map) {
          optimisticReactions = Map<String, dynamic>.from(rawReactions);
        } else if (rawReactions is String &&
            rawReactions.isNotEmpty &&
            rawReactions != '{}') {
          try {
            final decoded = jsonDecode(rawReactions);
            if (decoded is Map) {
              optimisticReactions = Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
        }

        List<String> emojiUsers = [];
        if (optimisticReactions[emoji] is List) {
          emojiUsers = List<String>.from(optimisticReactions[emoji]);
        }
        if (emojiUsers.contains(userId)) {
          emojiUsers.remove(userId);
          if (emojiUsers.isEmpty) {
            optimisticReactions.remove(emoji);
          } else {
            optimisticReactions[emoji] = emojiUsers;
          }
        } else {
          emojiUsers.add(userId);
          optimisticReactions[emoji] = emojiUsers;
        }

        await _powerSync.db.execute(
          'UPDATE chat_messages SET reactions = ?, updated_at = ? WHERE id = ?',
          [jsonEncode(optimisticReactions), now, messageId],
        );

        // ⚡ Sub-50ms Ultra Realtime: Broadcast reaction immediately to partner device
        try {
          _activeChannel?.sendBroadcastMessage(
            event: 'reaction_updated',
            payload: {
              'message_id': messageId,
              'reactions': optimisticReactions,
            },
          );
        } catch (_) {}
      }
    } catch (localErr) {
      logW('Local reaction update error: $localErr');
    }

    // 2. Authoritative Remote Sync (RPC first, direct update fallback)
    try {
      final client = await _supaClient;
      final result = await client.rpc(
        'toggle_message_reaction',
        params: {
          'p_message_id': messageId,
          'p_user_id': userId,
          'p_emoji': emoji,
        },
      );

      if (result is Map && result['reactions'] != null) {
        final serverReactions = result['reactions'];
        await _powerSync.db.execute(
          'UPDATE chat_messages SET reactions = ?, updated_at = ? WHERE id = ?',
          [jsonEncode(serverReactions), now, messageId],
        );
      }
      return ChatResult.success(emoji);
    } catch (e) {
      // If RPC fails (e.g. 42501 permission denied), fall back to direct Supabase update
      try {
        final client = await _supaClient;
        await client
            .from('chat_messages')
            .update({'reactions': optimisticReactions, 'updated_at': now})
            .eq('id', messageId);
      } catch (directErr) {
        logD('PowerSync will background-sync local reaction: $directErr');
      }
      return ChatResult.success(emoji);
    }
  }

  Future<ChatResult<String>> forwardMessage({
    required String messageId,
    required String toChatId,
  }) async {
    try {
      if (currentUserId == null) return ChatResult.fail('Not authenticated');

      // Fetch the original message to forward
      final original = await _powerSync.db.getOptional(
        'SELECT text_content, shared_content_type, shared_content_id FROM chat_messages WHERE id = ?',
        [messageId],
      );

      if (original == null) {
        return ChatResult.fail('Original message not found');
      }

      final msgId = const Uuid().v4();
      final now = DateTime.now().toUtc().toIso8601String();

      await _powerSync.db.execute(
        '''
        INSERT INTO chat_messages (
          id, chat_id, sender_id, type, text_content, 
          status, created_at, sent_at, updated_at,
          is_deleted, is_pinned, is_edited,
          forwarded_from_message_id,
          shared_content_type, shared_content_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          msgId,
          toChatId,
          currentUserId,
          original['shared_content_type'] != null ? 'shared_content' : 'text',
          original['text_content'],
          'sending',
          now,
          now,
          now,
          0,
          0,
          0,
          messageId,
          original['shared_content_type'],
          original['shared_content_id'],
        ],
      );

      return ChatResult.success(msgId);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  Future<void> clearChatHistory(String chatId) async {
    if (currentUserId == null) return;
    try {
      await _powerSync.db.execute(
        'DELETE FROM chat_messages WHERE chat_id = ?',
        [chatId],
      );
    } catch (e) {
      logE('Error clearing local history', error: e);
    }

    try {
      await (await _supaClient)
          .from('chat_messages')
          .delete()
          .eq('chat_id', chatId)
          .eq('sender_id', currentUserId!);
    } catch (e) {
      logW('Remote clear history for sender error: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // SEARCH
  // ---------------------------------------------------------------------------

  Future<List<ChatMessageModel>> searchInChat(
    String chatId,
    String query,
  ) async {
    if (!_powerSync.isReady) return [];

    // Using simple ILIKE for search in local DB
    final rows = await _powerSync.db.getAll(
      'SELECT * FROM chat_messages WHERE chat_id = ? AND text_content LIKE ? ORDER BY sent_at DESC',
      [chatId, '%$query%'],
    );

    return rows
        .map(
          (e) => ChatMessageModel.fromJson(
            Map<String, dynamic>.from(e),
            currentUserId: currentUserId,
          ),
        )
        .toList();
  }

  // ---------------------------------------------------------------------------
  // SHARED CONTENT
  // ---------------------------------------------------------------------------

  Future<int> getShareCountForSharedContent(String contentId) async {
    if (!_powerSync.isReady) return 0;
    try {
      final rows = await _powerSync.db.getAll(
        'SELECT COUNT(*) as count FROM chat_messages WHERE shared_content_id = ?',
        [contentId],
      );
      if (rows.isNotEmpty) {
        return rows.first['count'] as int? ?? 0;
      }
    } catch (e) {
      logE('Error getting share count', error: e);
    }
    return 0;
  }

  /// Releases active realtime subscriptions, timers, and broadcast streams.
  void dispose() {
    unsubscribeFromChatRealtime();
    for (final timer in _userTypingTimers.values) {
      timer.cancel();
    }
    _userTypingTimers.clear();
    _typingMap.clear();
    if (!_typingController.isClosed) {
      _typingController.close();
    }
  }
}
