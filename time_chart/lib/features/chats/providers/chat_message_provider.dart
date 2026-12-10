import 'dart:async';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/chats/repositories/chat_message_repository.dart';
import 'package:time_chart/features/chats/repositories/chat_member_repository.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/chats/utils/chat_text_utils.dart';

enum ConversationState { initial, loading, loaded, error }

class ChatMessageProvider extends ChangeNotifier {
  final ChatMessageRepository _messageRepo;
  final ChatRepository _chatRepo;
  final ChatMemberRepository _memberRepo;
  SharedPreferences? _prefs;

  // -- State --
  ConversationState _state = ConversationState.initial;
  ChatModel? _activeChat;
  ChatMemberModel? _myMembership;
  List<ChatMessageModel> _messages = [];
  bool _isLoading = false;
  String? _error;
  String? _currentUserId;

  // Pagination
  int _messageLimit = 50;
  bool _hasMore = true;

  List<ChatMemberModel> _members = [];

  // Realtime
  List<String> _typingUserIds = [];

  // Inputs
  String? _replyToId;
  ChatMessageModel? _replyToMessage;
  ChatMessageModel? _editMessage;
  bool _isEditing = false;

  // Subscriptions
  StreamSubscription? _chatWatchSub;
  StreamSubscription? _msgSub;
  StreamSubscription? _pinnedSub;
  StreamSubscription? _typingSub;
  StreamSubscription? _memberSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  bool _initialized = false;
  bool _isConnected = true;

  ChatMessageProvider({
    ChatMessageRepository? messageRepo,
    ChatRepository? chatRepo,
    ChatMemberRepository? memberRepo,
  }) : _messageRepo = messageRepo ?? ChatMessageRepository(),
       _chatRepo = chatRepo ?? ChatRepository(),
       _memberRepo = memberRepo ?? ChatMemberRepository() {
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

  // -- Getters --
  bool get initialized => _initialized;
  ConversationState get state => _state;
  ChatModel? get activeChat => _activeChat;
  String? get activeChatId => _activeChat?.id;
  ChatMemberModel? get myMembership => _myMembership;
  List<ChatMessageModel> get messages => _messages;
  List<ChatMemberModel> get members => _members;
  List<ChatMessageModel> _pinned = [];
  List<ChatMessageModel> get pinnedMessages => _pinned;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get currentUserId => _currentUserId;

  List<String> get typingUserIds => _typingUserIds;

  /// Full member info for all users currently typing (excluding self)
  List<ChatMemberModel> get typingMembers {
    if (_typingUserIds.isEmpty) return const [];
    return _typingUserIds.map((uid) {
      return _members.firstWhere(
        (m) => m.userId == uid,
        orElse: () => ChatMemberModel(
          id: uid,
          chatId: _activeChat?.id ?? '',
          userId: uid,
          joinedAt: DateTime.now(),
          fullName: _activeChat?.isOneOnOne == true
              ? _activeChat?.displayName
              : 'Someone',
        ),
      );
    }).toList();
  }

  /// Formatted text for typing indicator (e.g. "Alex is typing...", "Alex and Sarah are typing...")
  String get typingStatusText {
    final users = typingMembers;
    if (users.isEmpty) return '';

    final names = users
        .map((u) => u.fullName ?? u.username ?? 'Someone')
        .toList();
    if (names.length == 1) {
      return '${names[0]} is typing...';
    } else if (names.length == 2) {
      return '${names[0]} and ${names[1]} are typing...';
    } else {
      return '${names[0]} and ${names.length - 1} others are typing...';
    }
  }

  bool get isReplyMode => _replyToId != null;
  ChatMessageModel? get replyToMessage => _replyToMessage;
  bool get isEditing => _isEditing;
  ChatMessageModel? get editMessage => _editMessage;

  // Unified getter for whichever is active
  ChatMessageModel? get actionMessage => _editMessage ?? _replyToMessage;

  bool get canSendMessage {
    if (_activeChat == null) return true;

    // 1:1 chats: Any participant can always send messages unless blocked
    if (_activeChat!.isOneOnOne || _activeChat!.type == ChatType.oneOnOne) {
      if (_myMembership != null && _myMembership!.isBlocked) {
        return false;
      }
      return true;
    }

    if (_myMembership == null) return false;

    // Broadcast channels are strictly 1-to-many: only admins/owners can post
    if (_activeChat!.isBroadcast || _activeChat!.type == ChatType.broadcast) {
      if (!_myMembership!.role.isAdmin && !_myMembership!.role.isOwner) {
        return false;
      }
    }
    // Group permissions
    if (_activeChat!.type == ChatType.group ||
        _activeChat!.type == ChatType.community) {
      if (_activeChat!.whoCanSend == ChatPermission.admins &&
          !_myMembership!.role.isAdmin) {
        return false;
      }
    }
    return _myMembership!.isActive;
  }

  bool get isConnected => _isConnected;

  String? getDraft(String chatId) {
    return _prefs?.getString('chat_draft_$chatId');
  }

  void saveDraft(String chatId, String text) {
    if (text.isEmpty) {
      _prefs?.remove('chat_draft_$chatId');
    } else {
      _prefs?.setString('chat_draft_$chatId', text);
    }
  }

  String getPresenceText(String userId) {
    if (isUserOnline(userId)) return 'Online';
    return 'Offline';
  }

  // -- Lifecycle --
  Future<void> initialize({required String userId}) async {
    if (_initialized && _currentUserId == userId) return;
    _currentUserId = userId;
    _messageRepo.setCurrentUserId(userId);
    _chatRepo.setCurrentUserId(userId);
    _memberRepo.setCurrentUserId(userId);
    _prefs = await SharedPreferences.getInstance();
    _initialized = true;
    notifyListeners();
  }

  void prepareForChat(
    String chatId, {
    ChatModel? initialChat,
    bool notify = true,
  }) {
    if (_activeChat?.id == chatId && _state == ConversationState.loaded) {
      return;
    }
    if (_activeChat != null && _activeChat!.id != chatId) {
      _messageRepo.unsubscribeFromChatRealtime(_activeChat!.id);
    }
    _chatWatchSub?.cancel();
    _msgSub?.cancel();
    _pinnedSub?.cancel();
    _memberSub?.cancel();
    _typingSub?.cancel();

    _activeChat = initialChat;
    _myMembership = null;
    _messages = [];
    _pinned = [];
    _members = [];
    _typingUserIds = [];
    _replyToId = null;
    _replyToMessage = null;
    _editMessage = null;
    _isEditing = false;
    _isLoading = true;
    _state = ConversationState.loading;
    _error = null;
    if (notify) {
      notifyListeners();
    }
  }

  Future<void> openChat(String chatId, {ChatModel? initialChat}) async {
    final effectiveUserId =
        _currentUserId ??
        _messageRepo.currentUserId ??
        Supabase.instance.client.auth.currentUser?.id;
    if (effectiveUserId != null && effectiveUserId.isNotEmpty) {
      _currentUserId = effectiveUserId;
      _messageRepo.setCurrentUserId(effectiveUserId);
      _chatRepo.setCurrentUserId(effectiveUserId);
      _memberRepo.setCurrentUserId(effectiveUserId);
    }

    // Always trigger mark as read so unread badge clears immediately
    try {
      unawaited(_messageRepo.markAsRead(chatId));
      unawaited(_chatRepo.markAsRead(chatId));
    } catch (_) {}

    // If chat is changing or not loaded, purge stale state immediately
    if (_activeChat?.id != chatId || _state != ConversationState.loaded) {
      prepareForChat(chatId, initialChat: initialChat);
    }

    try {
      // 1. Fast local hydration: query SQLite immediately for cached chat & messages
      final chat = initialChat ?? await _chatRepo.getChatById(chatId);
      if (chat != null) {
        _activeChat = chat;
      }

      // Fast 1ms load of local messages from PowerSync SQLite
      final localMsgs = await _messageRepo.getRecentMessages(
        chatId,
        limit: _messageLimit,
      );
      if (localMsgs.isNotEmpty) {
        final sorted = List<ChatMessageModel>.from(localMsgs);
        sorted.sort((a, b) {
          final cmp = b.sentAt.compareTo(a.sentAt);
          if (cmp != 0) return cmp;
          return b.id.compareTo(a.id);
        });
        _messages = sorted;
        _state = ConversationState.loaded;
        _isLoading = false;
        notifyListeners();
      }

      final membership = await _memberRepo.getMember(
        chatId,
        effectiveUserId ?? '',
      );
      _myMembership = membership;

      // 2. Start live streams which keep messages, chat, pins, and members updated in real-time
      _watchChatData(chatId);
      _subscribeToMessages(chatId);
      _subscribeToPinned(chatId);
      _subscribeToMembers(chatId);

      _typingSub?.cancel();
      _typingSub = _messageRepo.typingStream.listen((data) {
        _typingUserIds = data[chatId] ?? [];
        notifyListeners();
      });
      _messageRepo.subscribeToChatRealtime(chatId);

      _state = ConversationState.loaded;

      // 3. Proactively sync remote messages (including call logs and media) in background
      unawaited(_messageRepo.syncRemoteMessages(chatId));
    } catch (e) {
      _error = e.toString();
      _state = ConversationState.error;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _watchChatData(String chatId) {
    _chatWatchSub?.cancel();
    _chatWatchSub = _chatRepo.watchChat(chatId).listen((chat) {
      if (chat != null && (_activeChat == null || _activeChat!.id == chatId)) {
        _activeChat = chat;
        notifyListeners();
      }
    });
  }

  void _subscribeToMessages(String chatId) {
    _msgSub?.cancel();
    _msgSub = _messageRepo.watchMessages(chatId, limit: _messageLimit).listen((
      msgs,
    ) {
      if (_activeChat != null && _activeChat!.id != chatId) return;

      final sorted = List<ChatMessageModel>.from(msgs);
      sorted.sort((a, b) {
        final cmp = b.sentAt.compareTo(a.sentAt);
        if (cmp != 0) return cmp;
        return b.id.compareTo(a.id);
      });
      _messages = sorted;
      if (msgs.length < _messageLimit) {
        _hasMore = false;
      }
      notifyListeners();
    });
  }

  void _subscribeToPinned(String chatId) {
    _pinnedSub?.cancel();
    _pinnedSub = _messageRepo.watchPinnedMessages(chatId).listen((pins) {
      if (_activeChat != null && _activeChat!.id != chatId) return;
      _pinned = pins;
      notifyListeners();
    });
  }

  void _subscribeToMembers(String chatId) {
    _memberSub?.cancel();
    _memberSub = _memberRepo.watchChatMembers(chatId).listen((members) {
      if (_activeChat != null && _activeChat!.id != chatId) return;
      _members = members;
      final uid =
          _currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
      _myMembership =
          members.where((m) => m.userId == uid).firstOrNull ?? _myMembership;
      notifyListeners();
    });
  }

  Future<void> loadMore() async {
    if (_activeChat == null || !_hasMore || _isLoading) return;
    _messageLimit += 30;
    _subscribeToMessages(_activeChat!.id);
  }

  void closeChat() {
    _chatWatchSub?.cancel();
    _msgSub?.cancel();
    _pinnedSub?.cancel();
    _memberSub?.cancel();
    _typingSub?.cancel();

    _activeChat = null;
    _myMembership = null;
    _messages = [];
    _pinned = [];
    _members = [];
    _typingUserIds = [];
    _replyToId = null;
    _replyToMessage = null;
    _editMessage = null;
    _isEditing = false;
    _state = ConversationState.initial;
    _error = null;
    notifyListeners();
  }

  // -- Actions --

  void setReply(ChatMessageModel message) {
    _replyToId = message.id;
    _replyToMessage = message;
    notifyListeners();
  }

  void clearReply() {
    _replyToId = null;
    _replyToMessage = null;
    notifyListeners();
  }

  void setEdit(ChatMessageModel message) {
    _editMessage = message;
    _isEditing = true;
    _replyToId = null;
    _replyToMessage = null;
    notifyListeners();
  }

  void clearEdit() {
    _editMessage = null;
    _isEditing = false;
    notifyListeners();
  }

  void clearAction() {
    clearReply();
    clearEdit();
  }

  void onTyping() {
    if (_activeChat != null) {
      _messageRepo.sendTyping(_activeChat!.id, true);
    }
  }

  void onStopTyping() {
    if (_activeChat != null) {
      _messageRepo.sendTyping(_activeChat!.id, false);
    }
  }

  Future<void> sendMessage(String text) async {
    if (_activeChat == null || text.trim().isEmpty) return;
    onStopTyping();

    final chatId = _activeChat!.id;
    final replyId = _replyToId;

    // Extract mentioned user IDs from the markdown-like syntax @[Name](userId)
    final mentionedUserIds = ChatTextUtils.extractMentions(text);

    clearReply();
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.sendMessage(
        chatId: chatId,
        text: text,
        replyToId: replyId,
        mentionedUserIds: mentionedUserIds.isNotEmpty ? mentionedUserIds : null,
      );
      // Clear draft after sending
      saveDraft(chatId, '');
    } catch (e) {
      logE('Failed to send text message', error: e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateEditedMessage(String messageId, String newText) async {
    if (newText.trim().isEmpty) return;
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.editMessage(
        messageId: messageId,
        newText: newText.trim(),
      );
      clearEdit();
    } catch (e) {
      logE('Failed to edit message', error: e);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> sendSharedContent({
    required SharedContentType contentType,
    String? contentId,
    String? text,
    Map<String, dynamic>? snapshot,
  }) async {
    if (_activeChat == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.sendSharedContent(
        chatId: _activeChat!.id,
        type: contentType.toJson()!,
        contentId: contentId,
        textContent: text,
        snapshot: snapshot,
        replyToId: _replyToId,
      );
      clearReply();
    } catch (e) {
      logE('Failed to send shared content', error: e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> sendSharedPollMessage({
    required String question,
    required List<String> options,
    required int durationMinutes,
    bool allowMultiple = false,
  }) async {
    await sendSharedContent(
      contentType: SharedContentType.chatPoll,
      text: question,
      snapshot: {
        'question': question,
        'options': options
            .map((text) => {'id': const Uuid().v4(), 'text': text, 'votes': 0})
            .toList(),
        'duration_minutes': durationMinutes,
        'allow_multiple': allowMultiple,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'total_votes': 0,
      },
    );
  }

  Future<void> updateSharedPollMessage({
    required String messageId,
    required String question,
    required List<String> options,
    required int durationMinutes,
    bool allowMultiple = false,
    List<Map<String, dynamic>>? existingOptions,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.updateSharedPollMessage(
        messageId: messageId,
        question: question,
        options: options,
        durationMinutes: durationMinutes,
        allowMultiple: allowMultiple,
        existingOptions: existingOptions,
      );
    } catch (e) {
      logE('Failed to edit poll message', error: e);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> voteInPoll({
    required String messageId,
    required String optionId,
  }) async {
    try {
      await _messageRepo.voteInPoll(messageId: messageId, optionId: optionId);
    } catch (e) {
      logE('Failed to vote in poll', error: e);
      rethrow;
    }
  }

  Future<void> sendSharedTaskMessage({
    required String title,
    String? description,
    required DateTime dueDate,
    String? categoryId,
    String? categoryName,
    String? categoryIcon,
    String? categoryColor,
    String? subType,
  }) async {
    await sendSharedContent(
      contentType: SharedContentType.chatTask,
      text: title,
      snapshot: {
        'title': title,
        'description': description,
        'due_date': dueDate.toUtc().toIso8601String(),
        'status': 'pending',
        'category_id': categoryId,
        'category_name': categoryName,
        'category_icon': categoryIcon,
        'category_color': categoryColor,
        'sub_type': subType,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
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
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.updateSharedTaskMessage(
        messageId: messageId,
        title: title,
        description: description,
        dueDate: dueDate,
        status: status,
        categoryId: categoryId,
        categoryName: categoryName,
        categoryIcon: categoryIcon,
        categoryColor: categoryColor,
        subType: subType,
      );
    } catch (e) {
      logE('Failed to edit task message', error: e);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteMessageForEveryone(String messageId) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.deleteMessageForEveryone(messageId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteMessageForMe(String messageId) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _messageRepo.deleteMessageForMe(messageId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteChat() async {
    if (_activeChat == null) return;
    await _chatRepo.deleteChat(_activeChat!.id);
  }

  Future<void> dissolveOrDeleteChat() async {
    if (_activeChat == null) return;
    final id = _activeChat!.id;
    await _chatRepo.dissolveOrDeleteChat(id);
    _activeChat = null;
    notifyListeners();
  }

  Future<void> transferOwnership(String newOwnerUserId) async {
    if (_activeChat == null) return;
    await _chatRepo.transferOwnership(
      chatId: _activeChat!.id,
      newOwnerUserId: newOwnerUserId,
    );
    notifyListeners();
  }

  Future<void> leaveGroup() async {
    if (_activeChat == null || _currentUserId == null) return;
    await _memberRepo.removeMember(_activeChat!.id, _currentUserId!);
  }

  bool isUserOnline(String userId) {
    return _typingUserIds.contains(userId);
  }

  Future<void> togglePinMessage(String messageId, bool pinned) async {
    await _messageRepo.pinMessage(messageId, pinned);
  }

  Future<ChatResult<String>> toggleReaction(
    String messageId,
    String emoji,
  ) async {
    return await _messageRepo.toggleReaction(messageId, emoji);
  }

  // -- Member Management --
  bool get canPromote => _myMembership?.role.isAdmin ?? false;
  bool get canDemote => _myMembership?.role.isOwner ?? false;
  bool get canRemove => _myMembership?.role.isAdmin ?? false;

  Future<void> promoteMember(String userId) async {
    if (_activeChat == null) return;
    await _memberRepo.updateRole(_activeChat!.id, userId, 'admin');
    final idx = _members.indexWhere((m) => m.userId == userId);
    if (idx != -1) {
      _members[idx] = _members[idx].copyWith(role: ChatMemberRole.admin);
      notifyListeners();
    }
  }

  Future<void> demoteMember(String userId) async {
    if (_activeChat == null) return;
    await _memberRepo.updateRole(_activeChat!.id, userId, 'member');
    final idx = _members.indexWhere((m) => m.userId == userId);
    if (idx != -1) {
      _members[idx] = _members[idx].copyWith(role: ChatMemberRole.member);
      notifyListeners();
    }
  }

  Future<void> assignMemberRole(String userId, String roleName) async {
    if (_activeChat == null) return;
    await _memberRepo.updateRole(_activeChat!.id, userId, roleName);
    final idx = _members.indexWhere((m) => m.userId == userId);
    if (idx != -1) {
      _members[idx] = _members[idx].copyWith(
        role: ChatMemberRole.fromString(roleName),
      );
      notifyListeners();
    }
  }

  Future<void> setMemberCustomTitle(String userId, String customTitle) async {
    if (_activeChat == null) return;
    await _memberRepo.updateMemberCustomTitle(
      _activeChat!.id,
      userId,
      customTitle,
    );
    final idx = _members.indexWhere((m) => m.userId == userId);
    if (idx != -1) {
      _members[idx] = _members[idx].copyWith(
        settings: ChatMemberSettings({
          ..._members[idx].settings.toJson(),
          'custom_title': customTitle,
        }),
      );
      notifyListeners();
    }
  }

  Future<void> removeMember(String userId) async {
    if (_activeChat == null) return;
    await _memberRepo.removeMember(_activeChat!.id, userId);
    _members.removeWhere((m) => m.userId == userId);
    if (_activeChat != null && _activeChat!.totalMembers > 0) {
      _activeChat = _activeChat!.copyWith(
        totalMembers: _activeChat!.totalMembers - 1,
      );
    }
    notifyListeners();
  }

  Future<void> toggleBlock(bool blocked) async {
    if (_activeChat == null) return;
    await _memberRepo.toggleBlock(_activeChat!.id, blocked);
    _myMembership = _myMembership?.copyWith(isBlocked: blocked);
    notifyListeners();
  }

  Future<void> toggleMute(bool muted, {Duration? muteDuration}) async {
    if (_activeChat == null) return;
    await _memberRepo.toggleMute(
      _activeChat!.id,
      muted,
      muteDuration: muteDuration,
    );
    _myMembership = _myMembership?.copyWith(isMuted: muted);
    notifyListeners();
  }

  Future<void> togglePin(bool pinned) async {
    if (_activeChat == null) return;
    await _memberRepo.togglePin(_activeChat!.id, pinned);
    _myMembership = _myMembership?.copyWith(isPinned: pinned);
    notifyListeners();
  }

  Future<void> toggleArchive(bool archived) async {
    if (_activeChat == null) return;
    await _memberRepo.toggleArchive(_activeChat!.id, archived);
    _myMembership = _myMembership?.copyWith(isArchived: archived);
    notifyListeners();
  }

  Future<void> blockUser(String userId) async {
    if (_activeChat == null) return;
    await _chatRepo.banUser(_activeChat!.id, userId);
    _members.removeWhere((m) => m.userId == userId);
    if (_activeChat != null && _activeChat!.totalMembers > 0) {
      _activeChat = _activeChat!.copyWith(
        totalMembers: _activeChat!.totalMembers - 1,
      );
    }
    notifyListeners();
  }

  Future<void> banMember(String userId) async {
    if (_activeChat == null) return;
    await _chatRepo.banUser(_activeChat!.id, userId);
    _members.removeWhere((m) => m.userId == userId);
    if (_activeChat != null && _activeChat!.totalMembers > 0) {
      _activeChat = _activeChat!.copyWith(
        totalMembers: _activeChat!.totalMembers - 1,
      );
    }
    notifyListeners();
  }

  Future<ChatResult<String>> forwardMessage({
    required String messageId,
    required String toChatId,
  }) async {
    return await _messageRepo.forwardMessage(
      messageId: messageId,
      toChatId: toChatId,
    );
  }

  Future<void> clearChatHistory() async {
    if (_activeChat == null) return;
    try {
      await _messageRepo.clearChatHistory(_activeChat!.id);
    } catch (e) {
      logE('Error clearing chat history', error: e);
      rethrow;
    }
  }

  Future<int> getShareCountForSharedContent(String contentId) async {
    return await _messageRepo.getShareCountForSharedContent(contentId);
  }

  bool _isDisposed = false;

  void clear() {
    _messageRepo.unsubscribeFromChatRealtime();
    _chatWatchSub?.cancel();
    _msgSub?.cancel();
    _pinnedSub?.cancel();
    _memberSub?.cancel();
    _typingSub?.cancel();
    _chatWatchSub = null;
    _msgSub = null;
    _pinnedSub = null;
    _memberSub = null;
    _typingSub = null;
    _activeChat = null;
    _messages = [];
    _pinned = [];
    _typingUserIds = [];
    _replyToId = null;
    _replyToMessage = null;
    _editMessage = null;
    _isEditing = false;
    _currentUserId = null;
    _initialized = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _messageRepo.unsubscribeFromChatRealtime();
    _chatWatchSub?.cancel();
    _msgSub?.cancel();
    _pinnedSub?.cancel();
    _memberSub?.cancel();
    _typingSub?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    final binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (!_isDisposed) {
          super.notifyListeners();
        }
      });
    } else {
      super.notifyListeners();
    }
  }
}
