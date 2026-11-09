// ============================================================
// FILE: lib/ai_services/features/ai_chat/ai_chat_history_service.dart
// PURPOSE: Local SQLite persistence for unlimited AI conversations via PowerSync localOnly tables
// MODULE: AI Services & Nova Chat
// ============================================================

import 'dart:async';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:uuid/uuid.dart';

class AiChatHistoryService {
  static final AiChatHistoryService _instance =
      AiChatHistoryService._internal();
  factory AiChatHistoryService() => _instance;
  AiChatHistoryService._internal();

  final PowerSyncService _powerSync = PowerSyncService();
  Set<String>? _availableColumns;

  /// Inspects available columns in the active SQLite view/table to prevent crashes
  Future<Set<String>> _getAvailableColumns() async {
    if (_availableColumns != null && _availableColumns!.isNotEmpty) {
      return _availableColumns!;
    }
    try {
      final columns = await _powerSync.db.getAll(
        "PRAGMA table_info('ai_chat_messages')",
      );
      _availableColumns = columns.map((c) => c['name'] as String).toSet();
    } catch (e) {
      logW('AiChatHistoryService: Error reading table columns: $e');
      _availableColumns = {
        'id',
        'session_id',
        'text',
        'is_user',
        'timestamp',
        'provider',
        'from_mempalace',
        'is_error',
        'created_at',
      };
    }
    return _availableColumns!;
  }

  /// Delete any empty sessions that have no messages (prunes orphaned "New Conversation" entries)
  Future<void> pruneEmptySessions({String? keepSessionId}) async {
    try {
      if (keepSessionId != null) {
        await _powerSync.execute(
          '''
          DELETE FROM ai_chat_sessions 
          WHERE id != ? 
            AND id NOT IN (SELECT DISTINCT session_id FROM ai_chat_messages)
          ''',
          [keepSessionId],
        );
      } else {
        await _powerSync.execute('''
          DELETE FROM ai_chat_sessions 
          WHERE id NOT IN (SELECT DISTINCT session_id FROM ai_chat_messages)
          ''');
      }
    } catch (e) {
      logW('AiChatHistoryService: Error pruning empty sessions: $e');
    }
  }

  /// Create a new chat session or get existing
  Future<AiChatSession> createSession({
    String? title,
    String persona = 'Balanced Motivator',
    bool isMemPalaceActive = true,
  }) async {
    // Prune any existing empty sessions first so they never accumulate
    await pruneEmptySessions();

    final id =
        'chat_${DateTime.now().millisecondsSinceEpoch}_${const Uuid().v4().substring(0, 6)}';
    final now = DateTime.now();
    final session = AiChatSession(
      id: id,
      title: title ?? 'New Conversation',
      preview: 'Started new conversation',
      persona: persona,
      isMemPalaceActive: isMemPalaceActive,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _powerSync.execute(
        '''
        INSERT OR REPLACE INTO ai_chat_sessions 
        (id, title, preview, persona, is_mempalace_active, created_at, updated_at) 
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          session.id,
          session.title,
          session.preview,
          session.persona,
          session.isMemPalaceActive ? 1 : 0,
          session.createdAt.toIso8601String(),
          session.updatedAt.toIso8601String(),
        ],
      );
    } catch (e) {
      logW('AiChatHistoryService: Error creating session: $e');
    }

    return session;
  }

  /// Save a chat message to local SQLite and update session metadata
  Future<void> saveMessage({
    required String sessionId,
    required AiChatMessage message,
  }) async {
    try {
      // 0. Query existing columns in the active SQLite table/view
      final cols = await _getAvailableColumns();

      // 1. Dynamically build INSERT fields to support running views without throws
      final fields = <String>[
        'id',
        'session_id',
        'text',
        'is_user',
        'timestamp',
      ];
      final values = <dynamic>[
        message.id,
        sessionId,
        message.text,
        message.isUser ? 1 : 0,
        message.timestamp.toIso8601String(),
      ];

      if (cols.contains('provider')) {
        fields.add('provider');
        values.add(message.provider ?? '');
      }
      if (cols.contains('from_mempalace')) {
        fields.add('from_mempalace');
        values.add(message.fromMemPalace ? 1 : 0);
      }
      if (cols.contains('is_error')) {
        fields.add('is_error');
        values.add(message.isError ? 1 : 0);
      }
      if (cols.contains('media_path')) {
        fields.add('media_path');
        values.add(message.mediaPath ?? '');
      }
      if (cols.contains('media_type')) {
        fields.add('media_type');
        values.add(message.mediaType ?? '');
      }
      if (cols.contains('is_liked')) {
        fields.add('is_liked');
        values.add(message.isLiked == null ? null : (message.isLiked! ? 1 : 0));
      }
      if (cols.contains('reply_to_text')) {
        fields.add('reply_to_text');
        values.add(message.replyToText ?? '');
      }
      if (cols.contains('created_at')) {
        fields.add('created_at');
        values.add(DateTime.now().toIso8601String());
      }

      final placeholders = List.filled(fields.length, '?').join(', ');
      await _powerSync.execute(
        'INSERT OR REPLACE INTO ai_chat_messages (${fields.join(', ')}) VALUES ($placeholders)',
        values,
      );

      // 2. Update session preview and updated_at
      final previewSnippet = message.text.length > 80
          ? '${message.text.substring(0, 80).replaceAll('\n', ' ')}...'
          : message.text.replaceAll('\n', ' ');

      // If user message, generate smart title if session has default title
      if (message.isUser) {
        String cleanTitle = message.text.trim();
        cleanTitle = cleanTitle.replaceFirst(RegExp(r'^#+\s*'), '');
        cleanTitle = cleanTitle.replaceAll(RegExp(r'\*\*|__'), '');
        cleanTitle = cleanTitle.replaceAll('\n', ' ').trim();
        final generatedTitle = cleanTitle.length > 38
            ? '${cleanTitle.substring(0, 38).trim()}...'
            : cleanTitle;

        await _powerSync.execute(
          '''
          UPDATE ai_chat_sessions 
          SET title = CASE 
                WHEN title IS NULL OR TRIM(title) = '' OR TRIM(title) = 'New Conversation' 
                THEN ? 
                ELSE title 
              END,
              preview = ?,
              updated_at = ?
          WHERE id = ?
          ''',
          [
            generatedTitle.isNotEmpty ? generatedTitle : 'Conversation',
            previewSnippet,
            DateTime.now().toIso8601String(),
            sessionId,
          ],
        );
      } else {
        await _powerSync.execute(
          '''
          UPDATE ai_chat_sessions 
          SET preview = ?, updated_at = ? 
          WHERE id = ?
          ''',
          [previewSnippet, DateTime.now().toIso8601String(), sessionId],
        );
      }
    } catch (e) {
      logW('AiChatHistoryService: Error saving message: $e');
    }
  }

  /// Load all past chat sessions with messages, ordered by most recently updated.
  /// Automatically prunes orphaned empty sessions and backfills titles.
  Future<List<AiChatSession>> getSessions({String? currentSessionId}) async {
    try {
      // 1. Prune all abandoned empty sessions that have zero messages
      await pruneEmptySessions(keepSessionId: currentSessionId);

      // 2. Backfill titles for existing sessions whose title is still 'New Conversation'
      try {
        await _powerSync.execute('''
          UPDATE ai_chat_sessions
          SET title = (
            SELECT CASE 
              WHEN LENGTH(text) > 38 THEN SUBSTR(text, 1, 38) || '...' 
              ELSE text 
            END 
            FROM ai_chat_messages 
            WHERE session_id = ai_chat_sessions.id AND is_user = 1 
            ORDER BY timestamp ASC 
            LIMIT 1
          )
          WHERE TRIM(title) = 'New Conversation' 
            AND EXISTS (SELECT 1 FROM ai_chat_messages WHERE session_id = ai_chat_sessions.id AND is_user = 1)
          ''');
      } catch (_) {}

      // 3. Return only sessions that actually contain messages
      final rows = await _powerSync.db.getAll('''
        SELECT s.* FROM ai_chat_sessions s
        WHERE EXISTS (SELECT 1 FROM ai_chat_messages m WHERE m.session_id = s.id)
        ORDER BY s.updated_at DESC
        ''');
      return rows
          .map((r) => AiChatSession.fromMap(Map<String, dynamic>.from(r)))
          .toList();
    } catch (e) {
      logW('AiChatHistoryService: Error fetching sessions: $e');
      return [];
    }
  }

  /// Load all messages for a specific session ordered chronologically
  Future<List<AiChatMessage>> getMessages(String sessionId) async {
    try {
      final rows = await _powerSync.db.getAll(
        'SELECT * FROM ai_chat_messages WHERE session_id = ? ORDER BY timestamp ASC',
        [sessionId],
      );
      return rows
          .map((r) => AiChatMessage.fromMap(Map<String, dynamic>.from(r)))
          .toList();
    } catch (e) {
      logW('AiChatHistoryService: Error fetching messages for $sessionId: $e');
      return [];
    }
  }

  /// Update reaction (like/dislike/unrated) for a message
  Future<void> updateMessageReaction(String messageId, bool? isLiked) async {
    try {
      final cols = await _getAvailableColumns();
      if (!cols.contains('is_liked')) {
        return;
      }

      await _powerSync.execute(
        'UPDATE ai_chat_messages SET is_liked = ? WHERE id = ?',
        [isLiked == null ? null : (isLiked ? 1 : 0), messageId],
      );
    } catch (e) {
      logW('AiChatHistoryService: Error updating reaction for $messageId: $e');
    }
  }

  /// Delete all messages in a session that occurred after a given timestamp (for ChatGPT-style edit)
  Future<void> deleteMessagesAfter(String sessionId, DateTime timestamp) async {
    try {
      await _powerSync.execute(
        'DELETE FROM ai_chat_messages WHERE session_id = ? AND timestamp > ?',
        [sessionId, timestamp.toIso8601String()],
      );
    } catch (e) {
      logW(
        'AiChatHistoryService: Error deleting messages after $timestamp: $e',
      );
    }
  }

  /// Delete a single chat session and its corresponding messages
  Future<void> deleteSession(String sessionId) async {
    try {
      await _powerSync.execute(
        'DELETE FROM ai_chat_messages WHERE session_id = ?',
        [sessionId],
      );
      await _powerSync.execute('DELETE FROM ai_chat_sessions WHERE id = ?', [
        sessionId,
      ]);
    } catch (e) {
      logW('AiChatHistoryService: Error deleting session $sessionId: $e');
    }
  }

  /// Clear all sessions and all chat history
  Future<void> clearAllSessions() async {
    try {
      await _powerSync.execute('DELETE FROM ai_chat_messages');
      await _powerSync.execute('DELETE FROM ai_chat_sessions');
    } catch (e) {
      logW('AiChatHistoryService: Error clearing all chat sessions: $e');
    }
  }
}

