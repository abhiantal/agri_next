import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/chats/repositories/chat_member_repository.dart';
import 'package:time_chart/features/chats/repositories/chat_message_repository.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/features/chats/repositories/chat_attachment_repository.dart';
import 'package:time_chart/config/env_config.dart';

class ChatProvider extends ChangeNotifier {
  final ChatMessageRepository _messageRepo;
  final ChatRepository _chatRepo;
  final ChatMemberRepository _memberRepo;
  final ChatAttachmentRepository _attachmentRepo;

  bool _isDisposed = false;
  List<ChatModel> _chats = [];
  List<ChatModel> _archivedChats = [];
  List<ChatSearchResult> _universalResults = [];
  int _totalUnreadCount = 0;
  bool _isLoading = false;
  bool _isSearching = false;
  String? _error;
  String? _currentUserId;
  bool _isConnected = true;
  List<SearchHistoryEntry> _searchHistory = [];
  Map<String, List<String>> _typingMap = {};
  int _currentResultIndex = 0;
  String? _activeSearchChatId;
  Map<String, String> _drafts = {};

  StreamSubscription? _chatListSub;
  StreamSubscription? _unreadSub;
  StreamSubscription? _typingSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  ChatProvider({
    ChatMessageRepository? messageRepo,
    ChatRepository? chatRepo,
    ChatMemberRepository? memberRepo,
    ChatAttachmentRepository? attachmentRepo,
  }) : _messageRepo = messageRepo ?? ChatMessageRepository(),
       _chatRepo = chatRepo ?? ChatRepository(),
       _memberRepo = memberRepo ?? ChatMemberRepository(),
       _attachmentRepo = attachmentRepo ?? ChatAttachmentRepository() {
    _initConnectivity();
  }

  void _initConnectivity() {
    Connectivity()
        .checkConnectivity()
        .then((results) {
          final online = results.any((r) => r != ConnectivityResult.none);
          if (_isConnected != online) {
            _isConnected = online;
            notifyListeners();
          }
        })
        .catchError((_) {});

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (_isConnected != online) {
        _isConnected = online;
        notifyListeners();
      }
    });
  }

  List<ChatModel> get chats => UnmodifiableListView(_chats);
  List<ChatModel> get archivedChats => UnmodifiableListView(_archivedChats);
  List<ChatSearchResult> get universalResults =>
      UnmodifiableListView(_universalResults);

  /// Count of communities created/owned by current user
  int get myCreatedCommunitiesCount {
    final uid = _currentUserId;
    if (uid == null) return 0;
    return _chats
        .where(
          (c) =>
              c.type == ChatType.community &&
              (c.createdBy == uid || c.metadata['creator_id'] == uid),
        )
        .length;
  }

  /// Count of group chats created/owned by current user
  int get myCreatedGroupsCount {
    final uid = _currentUserId;
    if (uid == null) return 0;
    return _chats
        .where(
          (c) =>
              c.type == ChatType.group &&
              (c.createdBy == uid ||
                  c.metadata['creator_id'] == uid ||
                  c.amIOwner),
        )
        .length;
  }

  // Search Helpers for UI
  bool get hasResults => _universalResults.isNotEmpty;

  List<ChatSearchResult> get chatResults =>
      _universalResults.where((r) => r.type == SearchResultType.chat).toList();

  List<ChatSearchResult> get messageSearchResults => _universalResults
      .where((r) => r.type == SearchResultType.message)
      .toList();

  List<ChatSearchResult> get messageResults => messageSearchResults;

  List<ChatSearchResult> get contactResults => _universalResults
      .where((r) => r.type == SearchResultType.contact)
      .toList();

  List<ChatSearchResult> get mediaResults => _universalResults
      .where(
        (r) =>
            r.type == SearchResultType.media ||
            (r.type == SearchResultType.message &&
                r.message?.isMediaMessage == true),
      )
      .toList();

  List<ChatMessageAttachmentModel> get allMediaResults => mediaResults
      .expand((r) => r.message?.attachments ?? <ChatMessageAttachmentModel>[])
      .toList();

  Map<SearchResultType, List<ChatSearchResult>> get groupedUniversalResults {
    final Map<SearchResultType, List<ChatSearchResult>> grouped = {};
    for (final res in _universalResults) {
      grouped.putIfAbsent(res.type, () => []).add(res);
    }
    return grouped;
  }

  List<SearchHistoryEntry> get searchHistory =>
      UnmodifiableListView(_searchHistory);
  int get totalUnreadCount => _totalUnreadCount;
  bool get isLoading => _isLoading;
  bool get isSearching => _isSearching;
  int get currentResultIndex => _currentResultIndex;
  int get totalSearchResults => _universalResults.length;
  String? get error => _error;
  String? get currentUserId => _currentUserId;
  bool get initialized => _currentUserId != null;
  bool get isConnected => _isConnected;

  bool isUserOnline(String userId) {
    return _typingMap.values.any((list) => list.contains(userId));
  }

  bool isTypingInChat(String chatId) {
    return _typingMap[chatId]?.isNotEmpty ?? false;
  }

  List<String> getTypingUsers(String chatId) {
    return _typingMap[chatId] ?? [];
  }

  Future<void> initialize({required String userId, bool force = false}) async {
    if (userId.isEmpty) return;
    if (!force &&
        _currentUserId == userId &&
        _chatListSub != null &&
        (_chats.isNotEmpty || _archivedChats.isNotEmpty || _isLoading)) {
      return;
    }
    _currentUserId = userId;
    _chatRepo.setCurrentUserId(userId);
    _messageRepo.setCurrentUserId(userId);
    _startSubscriptions();

    _typingSub?.cancel();
    _typingSub = _messageRepo.typingStream.listen((map) {
      _typingMap = map;
      notifyListeners();
    });

    _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('chat_draft_'));
    final Map<String, String> drafts = {};
    for (final key in keys) {
      final chatId = key.replaceFirst('chat_draft_', '');
      final text = prefs.getString(key);
      if (text != null && text.isNotEmpty) {
        drafts[chatId] = text;
      }
    }
    _drafts = drafts;
    notifyListeners();
  }

  bool hasDraft(String chatId) => _drafts.containsKey(chatId);
  String? getDraft(String chatId) => _drafts[chatId];

  void updateDraft(String chatId, String? text) {
    if (text == null || text.isEmpty) {
      _drafts.remove(chatId);
    } else {
      _drafts[chatId] = text;
    }
    notifyListeners();
  }

  void _startSubscriptions() {
    if (_currentUserId == null || _currentUserId!.isEmpty) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    _chatListSub?.cancel();
    _unreadSub?.cancel();

    _isLoading = _chats.isEmpty && _archivedChats.isEmpty;
    notifyListeners();

    _chatListSub = _chatRepo.watchChatList().listen(
      (list) {
        _error = null;
        _chats = list.where((c) => !c.isArchived).toList();
        _archivedChats = list.where((c) => c.isArchived).toList();
        _isLoading = false;
        notifyListeners();
      },
      onError: (e, st) {
        logE('watchChatList stream error', error: e, stackTrace: st);
        _error = e.toString();
        _isLoading = false;
        notifyListeners();
      },
    );

    _unreadSub = _chatRepo.watchTotalUnreadCount().listen((count) {
      _totalUnreadCount = count;
      notifyListeners();
    });

    // Proactively bridge remote chats and memberships into SQLite
    _chatRepo.syncRemoteChats();
  }

  Future<void> refresh() async {
    await _chatRepo.syncRemoteChats();
    _startSubscriptions();
  }

  Future<void> archiveChat(String chatId, bool archived) async {
    await _memberRepo.toggleArchive(chatId, archived);
  }

  Future<void> toggleArchive(String chatId, bool archived) =>
      archiveChat(chatId, archived);

  Future<void> deleteChat(String chatId) async {
    await _chatRepo.deleteChat(chatId);
  }

  Future<void> dissolveOrDeleteChat(String chatId) async {
    await _chatRepo.dissolveOrDeleteChat(chatId);
    _chats.removeWhere((c) => c.id == chatId);
    _archivedChats.removeWhere((c) => c.id == chatId);
    notifyListeners();
  }

  Future<void> transferOwnership({
    required String chatId,
    required String newOwnerUserId,
  }) async {
    await _chatRepo.transferOwnership(
      chatId: chatId,
      newOwnerUserId: newOwnerUserId,
    );
    notifyListeners();
  }

  Future<void> blockChat(ChatModel chat) async {
    await _chatRepo.blockChat(chat.id, otherUserId: chat.otherUserId);
    _chats.removeWhere((c) => c.id == chat.id);
    _archivedChats.removeWhere((c) => c.id == chat.id);
    notifyListeners();
  }

  Future<void> blockChatById(String chatId, {String? otherUserId}) async {
    await _chatRepo.blockChat(chatId, otherUserId: otherUserId);
    _chats.removeWhere((c) => c.id == chatId);
    _archivedChats.removeWhere((c) => c.id == chatId);
    notifyListeners();
  }

  Future<void> unblockChat(String chatId, {String? otherUserId}) async {
    await _chatRepo.unblockChat(chatId, otherUserId: otherUserId);
    await refresh();
  }

  Future<List<ChatModel>> getBlockedChats() async {
    return await _chatRepo.getBlockedChats();
  }

  // --- Community Moderation & Reports ---
  Future<void> submitCommunityReport({
    required String? chatId,
    required String targetUserId,
    String? targetUserName,
    String? reportedContent,
    required String reason,
    String? details,
    bool alsoBlock = false,
  }) async {
    await _chatRepo.submitCommunityReport(
      chatId: chatId,
      targetUserId: targetUserId,
      targetUserName: targetUserName,
      reportedContent: reportedContent,
      reason: reason,
      details: details,
      alsoBlock: alsoBlock,
    );
    notifyListeners();
  }

  Future<List<ReportedItem>> getCommunityReports({String? chatId}) async {
    return await _chatRepo.getCommunityReports(chatId: chatId);
  }

  Future<void> resolveCommunityReport(
    String reportId,
    String action, {
    String? adminId,
  }) async {
    await _chatRepo.resolveCommunityReport(reportId, action, adminId: adminId);
    notifyListeners();
  }

  Future<void> dismissCommunityReport(
    String reportId, {
    String? adminId,
  }) async {
    await _chatRepo.dismissCommunityReport(reportId, adminId: adminId);
    notifyListeners();
  }

  Future<void> pinChat(String chatId, bool pinned) async {
    await _memberRepo.togglePin(chatId, pinned);
  }

  Future<void> togglePin(String chatId, bool pinned) => pinChat(chatId, pinned);

  Future<void> muteChat(
    String chatId,
    bool muted, {
    Duration? muteDuration,
  }) async {
    await _memberRepo.toggleMute(chatId, muted, muteDuration: muteDuration);
  }

  Future<void> toggleMute(
    String chatId,
    bool muted, {
    Duration? muteDuration,
  }) => muteChat(chatId, muted, muteDuration: muteDuration);

  Future<void> markChatAsRead(String chatId) async {
    bool changed = false;
    final idx = _chats.indexWhere((c) => c.id == chatId);
    if (idx != -1 && _chats[idx].unreadCount > 0) {
      _totalUnreadCount = (_totalUnreadCount - _chats[idx].unreadCount).clamp(
        0,
        999999,
      );
      _chats[idx] = _chats[idx].copyWith(unreadCount: 0, unreadMentions: 0);
      changed = true;
    }
    final aIdx = _archivedChats.indexWhere((c) => c.id == chatId);
    if (aIdx != -1 && _archivedChats[aIdx].unreadCount > 0) {
      _totalUnreadCount = (_totalUnreadCount - _archivedChats[aIdx].unreadCount)
          .clamp(0, 999999);
      _archivedChats[aIdx] = _archivedChats[aIdx].copyWith(
        unreadCount: 0,
        unreadMentions: 0,
      );
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
    await _chatRepo.markAsRead(chatId);
  }

  Future<ChatResult<String>> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatar,
    String? description,
  }) async {
    return await _chatRepo.createGroupChat(
      name: name,
      memberUserIds: memberUserIds,
      avatar: avatar,
      description: description,
    );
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
    return await _chatRepo.createCommunityChat(
      id: id,
      name: name,
      categoryId: categoryId,
      avatar: avatar,
      banner: banner,
      description: description,
      requireApproval: requireApproval,
      rules: rules,
      visibility: visibility,
      membersCanInvite: membersCanInvite,
      adminsOnlyPost: adminsOnlyPost,
      memberLimit: memberLimit,
    );
  }

  Future<ChatResult<String>> createBroadcastChannel({
    String? id,
    required String name,
    required String handle,
    String? description,
    String? avatar,
    String? category,
    ChatVisibility visibility = ChatVisibility.public,
  }) async {
    return await _chatRepo.createBroadcastChannel(
      id: id,
      name: name,
      handle: handle,
      description: description,
      avatar: avatar,
      category: category,
      visibility: visibility,
    );
  }

  Future<void> updateChatMetadata(
    String chatId,
    Map<String, dynamic> metadata,
  ) async {
    await _chatRepo.updateChatMetadata(chatId, metadata);
  }

  Future<void> updateChatInfo({
    required String chatId,
    String? name,
    String? description,
    String? avatar,
    String? banner,
    ChatVisibility? visibility,
  }) async {
    await _chatRepo.updateChatInfo(
      chatId: chatId,
      name: name,
      description: description,
      avatar: avatar,
      banner: banner,
      visibility: visibility,
    );
  }

  Future<ChatModel?> getChatById(String chatId) async {
    return _chatRepo.getChatById(chatId);
  }

  // ---------------------------------------------------------------------------
  // COMMUNITY DISCOVERY
  // ---------------------------------------------------------------------------

  Future<List<ChatModel>> getFeaturedCommunities({int limit = 5}) async {
    return _chatRepo.getFeaturedCommunities(limit: limit);
  }

  Future<List<ChatModel>> getTrendingCommunities({int limit = 10}) async {
    return _chatRepo.getTrendingCommunities(limit: limit);
  }

  Future<List<ChatModel>> getNewCommunities({int limit = 10}) async {
    return _chatRepo.getNewCommunities(limit: limit);
  }

  Future<List<ChatModel>> getPublicCommunities({
    String? categoryId,
    String? query,
    int limit = 20,
    String? sortBy,
  }) async {
    return _chatRepo.getPublicCommunities(
      categoryId: categoryId,
      query: query,
      limit: limit,
      sortBy: sortBy,
    );
  }

  Future<ChatResult<void>> joinCommunity(String chatId) async {
    final result = await _chatRepo.joinCommunity(chatId);
    if (result.success) {
      // Potentially refresh chat list or handle UI state
      refresh();
    }
    return result;
  }

  Future<ChatResult<void>> addMembers(
    String chatId,
    List<String> userIds,
  ) async {
    return await _memberRepo.addMembers(chatId, userIds);
  }

  void setActiveChatId(String? chatId) {
    _activeSearchChatId = chatId;
    notifyListeners();
  }

  Future<ChatResult<String>> getOrCreateDirectChat(String otherUserId) async {
    return await _chatRepo.getOrCreateDirectChat(otherUserId);
  }

  Timer? _searchDebounce;

  void searchNow(String query) {
    if (_searchDebounce?.isActive ?? false) _searchDebounce!.cancel();

    if (query.isEmpty) {
      _universalResults = [];
      _isSearching = false;
      _currentResultIndex = 0;
      notifyListeners();
      return;
    }

    _isSearching = true;
    notifyListeners();

    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _performSearch(query);
    });
  }

  Future<void> _performSearch(String query) async {
    _currentResultIndex = 0;

    try {
      final List<ChatSearchResult> results = [];

      // 1. Search local chats
      final localChats = _chats.where(
        (c) =>
            (c.name?.toLowerCase().contains(query.toLowerCase()) ?? false) ||
            (c.description?.toLowerCase().contains(query.toLowerCase()) ??
                false),
      );

      if (_activeSearchChatId == null) {
        for (final chat in localChats) {
          results.add(
            ChatSearchResult(
              id: chat.id,
              type: SearchResultType.chat,
              title: chat.name ?? 'Group',
              subtitle: chat.description,
              imageUrl: chat.avatar,
              chat: chat,
            ),
          );
        }
      }

      // 2. Search PowerSync for messages
      final syncService = _chatRepo.getCurrentPowerSync();
      if (syncService != null) {
        try {
          final db = syncService.db;
          final myId = _chatRepo.currentUserId;
          List<Map<String, dynamic>> messageRows = [];

          try {
            String sql = '''
              SELECT cm.*, up.display_name AS sender_name, up.profile_url AS sender_avatar 
              FROM chat_messages cm 
              LEFT JOIN user_profiles up ON cm.sender_id = up.user_id 
              WHERE cm.text_content LIKE ?
            ''';
            List<dynamic> params = ['%$query%'];

            if (_activeSearchChatId != null) {
              sql += ' AND cm.chat_id = ?';
              params.add(_activeSearchChatId!);
            }

            sql += ' ORDER BY cm.created_at DESC LIMIT 50';
            messageRows = await db.getAll(sql, params);
          } catch (_) {
            // Fallback query if user_profiles join is unavailable in current context
            String fallbackSql =
                'SELECT * FROM chat_messages WHERE text_content LIKE ?';
            List<dynamic> fallbackParams = ['%$query%'];
            if (_activeSearchChatId != null) {
              fallbackSql += ' AND chat_id = ?';
              fallbackParams.add(_activeSearchChatId!);
            }
            fallbackSql += ' ORDER BY created_at DESC LIMIT 50';
            messageRows = await db.getAll(fallbackSql, fallbackParams);
          }

          for (final row in messageRows) {
            try {
              final msg = ChatMessageModel.fromJson(row, currentUserId: myId);

              String title = 'User';
              if (myId != null && msg.senderId == myId) {
                title = 'You';
              } else if (msg.senderName != null &&
                  msg.senderName!.trim().isNotEmpty) {
                title = msg.senderName!.trim();
              } else if (_activeSearchChatId != null) {
                final chat = _chats
                    .where((c) => c.id == _activeSearchChatId)
                    .firstOrNull;
                if (chat != null &&
                    (chat.type == ChatType.oneOnOne || chat.isOneOnOne)) {
                  title = chat.displayName;
                } else if (chat != null &&
                    chat.name != null &&
                    chat.name!.isNotEmpty) {
                  title = chat.name!;
                }
              }

              final avatarUrl =
                  msg.senderAvatar ??
                  (_activeSearchChatId != null
                      ? _chats
                            .where((c) => c.id == _activeSearchChatId)
                            .firstOrNull
                            ?.displayAvatar
                      : null);

              results.add(
                ChatSearchResult(
                  id: msg.id,
                  type: msg.type == ChatMessageType.system
                      ? SearchResultType.mention
                      : (msg.isMediaMessage
                            ? SearchResultType.media
                            : SearchResultType.message),
                  title: title,
                  subtitle: msg.textContent ?? '',
                  imageUrl: avatarUrl,
                  timestamp: msg.sentAt,
                  message: msg,
                  metadata: {'chat_id': msg.chatId, 'sender_id': msg.senderId},
                ),
              );
            } catch (e) {
              logE('Error parsing message in search: $row', error: e);
            }
          }
        } catch (e) {
          logE('Global message search error', error: e);
        }
      }

      _universalResults = results;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSearching = false;
      _isLoading = false;
      notifyListeners();
    }
  }

  void searchChats(String query) {
    searchNow(query); // Delegate to unified search
  }

  void searchInChat(String query) {
    searchNow(query);
  }

  Future<List<ChatSearchResult>> searchContacts(String query) async {
    if (query.isEmpty) return [];

    final results = <ChatSearchResult>[];
    final syncService = _chatRepo.getCurrentPowerSync();
    if (syncService != null) {
      try {
        final db = syncService.db;
        final rows = await db.getAll(
          'SELECT * FROM user_profiles WHERE display_name LIKE ? OR username LIKE ? LIMIT 20',
          ['%$query%', '%$query%'],
        );

        for (final row in rows) {
          results.add(
            ChatSearchResult(
              id: row['user_id'] as String,
              type: SearchResultType.contact,
              title:
                  row['display_name'] as String? ??
                  row['username'] as String? ??
                  'User',
              subtitle: row['username'] as String?,
              imageUrl: row['profile_url'] as String?,
              metadata: {
                'bio': row['bio'],
                'open_to_chat':
                    row['open_to_chat'] == 1 ||
                    row['open_to_chat'] == true ||
                    row['open_to_chat'] == 'true',
              },
            ),
          );
        }
      } catch (e) {
        logE('Contact search error', error: e);
      }
    }
    return results;
  }

  Future<List<ChatMessageAttachmentModel>> getAllMedia([String? chatId]) async {
    final targetChatId = chatId ?? _activeSearchChatId;
    if (targetChatId == null) return [];
    final images = await _attachmentRepo.getChatImages(targetChatId);
    final videos = await _attachmentRepo.getChatVideos(targetChatId);
    return [...images, ...videos];
  }

  Future<List<ChatMessageAttachmentModel>> getAllDocuments([
    String? chatId,
  ]) async {
    final targetChatId = chatId ?? _activeSearchChatId;
    if (targetChatId == null) return [];
    final docs = await _attachmentRepo.getChatDocuments(targetChatId);
    final voice = await _attachmentRepo.getChatVoiceNotes(targetChatId);
    return [...docs, ...voice];
  }

  Future<List<ChatMessageAttachmentModel>> getAllVoiceNotes([
    String? chatId,
  ]) async {
    final targetChatId = chatId ?? _activeSearchChatId;
    if (targetChatId == null) return [];
    return await _attachmentRepo.getChatVoiceNotes(targetChatId);
  }

  Future<List<ExtractedLink>> getAllLinks([String? chatId]) async {
    final targetChatId = chatId ?? _activeSearchChatId;
    if (targetChatId == null) return [];
    final syncService = _chatRepo.getCurrentPowerSync();
    if (syncService == null) return [];

    // Query messages with text links; exclude shared content and deleted messages
    final rows = await syncService.db.getAll(
      "SELECT id, chat_id, text_content, created_at FROM chat_messages WHERE chat_id = ? AND text_content LIKE '%http%' AND (type IS NULL OR type != 'shared_content') AND (is_deleted IS NULL OR is_deleted = 0)",
      [targetChatId],
    );

    final links = <ExtractedLink>[];
    final urlRegExp = RegExp(r'https?://[^\s]+');
    for (final row in rows) {
      final text = row['text_content'] as String? ?? '';
      // Only extract genuine user-typed web links from text_content, never dump metadata JSON
      final matches = urlRegExp.allMatches(text);
      for (final match in matches) {
        var urlStr = match.group(0)!;
        while (urlStr.endsWith(')') ||
            urlStr.endsWith('}') ||
            urlStr.endsWith(']') ||
            urlStr.endsWith(',') ||
            urlStr.endsWith('"') ||
            urlStr.endsWith("'") ||
            urlStr.endsWith('.')) {
          urlStr = urlStr.substring(0, urlStr.length - 1);
        }
        // Filter out internal backend/storage URLs (Supabase storage, APIs, avatars, media buckets)
        if (_isInternalOrStorageUrl(urlStr)) {
          continue;
        }
        // avoid duplicate links from same message
        if (urlStr.isNotEmpty &&
            !links.any((l) => l.messageId == row['id'] && l.url == urlStr)) {
          links.add(
            ExtractedLink(
              url: urlStr,
              messageId: row['id'] as String,
              chatId: row['chat_id'] as String,
              timestamp:
                  DateTime.tryParse(row['created_at']?.toString() ?? '') ??
                  DateTime.now(),
            ),
          );
        }
      }
    }
    return links;
  }

  static bool _isInternalOrStorageUrl(String url) {
    final lower = url.toLowerCase();
    final supabaseHost =
        Uri.tryParse(EnvConfig.supabaseUrl)?.host.toLowerCase() ?? '';
    return (supabaseHost.isNotEmpty && lower.contains(supabaseHost)) ||
        lower.contains('.supabase.co') ||
        lower.contains('.supabase.in') ||
        lower.contains('.supabase.net') ||
        lower.contains('/storage/v1/object') ||
        lower.contains('/storage/v1/upload');
  }

  Future<List<ChatMessageModel>> getSharedContent({
    String? chatId,
    required SharedContentType type,
  }) async {
    final targetChatId = chatId ?? _activeSearchChatId;
    if (targetChatId == null) return [];
    final syncService = _chatRepo.getCurrentPowerSync();
    if (syncService == null) return [];

    final rows = await syncService.db.getAll(
      "SELECT * FROM chat_messages WHERE chat_id = ? AND shared_content_type = ? ORDER BY created_at DESC",
      [targetChatId, type.toJson()],
    );

    return rows.map((r) => ChatMessageModel.fromJson(r)).toList();
  }

  Future<List<ChatMessageModel>> getAllSharedContent({
    String? chatId,
    SharedContentType? type,
  }) async {
    final targetChatId = chatId ?? _activeSearchChatId;
    if (targetChatId == null) return [];
    final syncService = _chatRepo.getCurrentPowerSync();
    if (syncService == null) return [];

    if (type != null) {
      final rows = await syncService.db.getAll(
        "SELECT * FROM chat_messages WHERE chat_id = ? AND shared_content_type = ? ORDER BY created_at DESC",
        [targetChatId, type.toJson()],
      );
      return rows.map((r) => ChatMessageModel.fromJson(r)).toList();
    } else {
      final rows = await syncService.db.getAll(
        "SELECT * FROM chat_messages WHERE chat_id = ? AND (type = 'shared_content' OR shared_content_type IS NOT NULL) ORDER BY created_at DESC",
        [targetChatId],
      );
      return rows.map((r) => ChatMessageModel.fromJson(r)).toList();
    }
  }

  void setCurrentResultIndex(int index) {
    if (index >= 0 && index < totalSearchResults) {
      _currentResultIndex = index;
      notifyListeners();
    }
  }

  void nextResult() {
    if (_currentResultIndex < totalSearchResults - 1) {
      _currentResultIndex++;
      notifyListeners();
    }
  }

  void previousResult() {
    if (_currentResultIndex > 0) {
      _currentResultIndex--;
      notifyListeners();
    }
  }

  // History Methods
  void clearHistory() {
    _searchHistory = [];
    notifyListeners();
  }

  void deleteHistoryEntry(String id) {
    _searchHistory.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  void searchFromHistory(SearchHistoryEntry entry) {
    searchNow(entry.query);
  }

  void clearAll() {
    searchNow('');
  }

  Future<String> sendSharedContent({
    required String chatId,
    required String type,
    String? contentId,
    String? textContent,
    Map<String, dynamic>? snapshot,
  }) async {
    final messageId = await _messageRepo.sendSharedContent(
      chatId: chatId,
      type: type,
      contentId: contentId,
      textContent: textContent,
      snapshot: snapshot,
    );
    return messageId;
  }

  void clear() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _chatListSub?.cancel();
    _unreadSub?.cancel();
    _typingSub?.cancel();
    _chatListSub = null;
    _unreadSub = null;
    _typingSub = null;
    _chats = [];
    _archivedChats = [];
    _universalResults = [];
    _searchHistory = [];
    _typingMap = {};
    _drafts = {};
    _totalUnreadCount = 0;
    _currentUserId = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _searchDebounce?.cancel();
    _chatListSub?.cancel();
    _unreadSub?.cancel();
    _typingSub?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }
}
