import '../../../calling/screens/group_call_screen.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';

import '../../model/chat_model.dart';
import '../../model/chat_message_model.dart';
import '../../providers/chat_provider.dart';
import '../../providers/chat_message_provider.dart';
import '../../providers/chat_ui_provider.dart';
import '../../providers/chat_attachment_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../utils/chat_scroll_controller.dart';
import '../../utils/chat_date_utils.dart';
import '../../utils/mention_text_controller.dart';
import '../../widgets/conversation/components/pinned_message_banner.dart';
import '../../widgets/input/chat_input_container.dart';
import '../../widgets/common/user_avatar_cached.dart';
import '../create/community/community_detail_screen.dart';
import '../create/group/group_detail_screen.dart';
import '../../widgets/common/connection_banner.dart';
import '../../widgets/conversation/bubbles/text_message_bubble.dart';
import '../../widgets/conversation/bubbles/image_message_bubble.dart';
import '../../widgets/conversation/bubbles/video_message_bubble.dart';
import '../../widgets/conversation/bubbles/voice_message_bubble.dart';
import '../../widgets/conversation/bubbles/document_message_bubble.dart';
import '../../widgets/conversation/bubbles/shared_content_bubble.dart';
import '../../widgets/conversation/bubbles/system_message_bubble.dart';
import '../../widgets/conversation/bubbles/deleted_message_bubble.dart';
import '../../widgets/conversation/bubbles/call_message_bubble.dart';
import '../../widgets/conversation/components/message_date_header.dart';
import '../../bottom_sheets/message_actions_bottom_sheet.dart';
import '../../widgets/conversation/components/chat_typing_indicator.dart';
import '../../bottom_sheets/chat_info_bottom_sheet.dart';
import '../../../calling/models/call_model.dart';
import '../../../calling/providers/call_provider.dart';
import '../../../calling/services/call_permission_service.dart';
import '../../../../user_profile/create_edit_profile/profile_provider.dart';

class ChatConversationScreen extends StatefulWidget {
  final String chatId;
  final VoidCallback? onTapSharedDayTasks;
  final String? initialTargetMessageId;

  const ChatConversationScreen({
    super.key,
    required this.chatId,
    this.onTapSharedDayTasks,
    this.initialTargetMessageId,
  });

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late ChatScrollController _scrollController;
  late MentionTextController _textController;
  late FocusNode _focusNode;

  Timer? _typingDebounceTimer;
  ChatMessageProvider? _chatMessageProvider;
  bool _isInitiatingCall = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ChatScrollController();
    _textController = MentionTextController();
    _focusNode = FocusNode();

    _scrollController.scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);

    // Fast synchronous isolation:
    // If ChatMessageProvider holds a different chat, prepare & clear immediately without notifying
    // so the initial frame never renders old chat messages or throws markNeedsBuild during build.
    final msgProvider = context.read<ChatMessageProvider>();
    final chatProvider = context.read<ChatProvider>();
    final cachedChat = chatProvider.chats
        .where((c) => c.id == widget.chatId)
        .firstOrNull;

    if (msgProvider.activeChatId != widget.chatId) {
      msgProvider.prepareForChat(
        widget.chatId,
        initialChat: cachedChat,
        notify: false,
      );
    }
    context.read<ChatUIProvider>().setActiveChatId(widget.chatId);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeChat();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _activeChatId != null &&
        mounted) {
      context.read<ChatMessageProvider>().openChat(_activeChatId!);
      context.read<ChatProvider>().markChatAsRead(_activeChatId!);
    }
  }

  @override
  void dispose() {
    _saveDraft();
    _scrollController.dispose();
    _textController.dispose();
    _focusNode.dispose();
    _typingDebounceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (_chatMessageProvider?.activeChatId == widget.chatId) {
      _chatMessageProvider?.closeChat();
    }
    super.dispose();
  }

  void _saveDraft() {
    if (_activeChatId != null && _chatMessageProvider != null) {
      _chatMessageProvider!.saveDraft(_activeChatId!, _textController.text);
    }
  }

  String? get _activeChatId => widget.chatId;

  Future<void> _initializeChat() async {
    if (!mounted) return;
    _chatMessageProvider = context.read<ChatMessageProvider>();
    final provider = _chatMessageProvider!;
    final chatProvider = context.read<ChatProvider>();
    final effectiveUserId =
        chatProvider.currentUserId ??
        Supabase.instance.client.auth.currentUser?.id;

    if (!provider.initialized && effectiveUserId != null) {
      await provider.initialize(userId: effectiveUserId);
    }

    final cachedChat = chatProvider.chats
        .where((c) => c.id == widget.chatId)
        .firstOrNull;
    await provider.openChat(widget.chatId, initialChat: cachedChat);
    if (!mounted) return;

    // Mark as read in ChatProvider so the list badge clears immediately
    chatProvider.markChatAsRead(widget.chatId);
    if (!mounted) return;

    // Load draft
    final draft = provider.getDraft(widget.chatId);
    if (draft != null && draft.isNotEmpty) {
      _textController.text = draft;
    }

    // Initialize attachment & UI providers
    final attachmentProvider = context.read<ChatAttachmentProvider>();
    attachmentProvider.setActiveChatId(widget.chatId);

    final uiProvider = context.read<ChatUIProvider>();
    uiProvider.setActiveChatId(widget.chatId);

    if (widget.initialTargetMessageId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollController.scrollToMessage(
          widget.initialTargetMessageId!,
          highlight: true,
        );
      });
    }
  }

  void _onScroll() {
    // Logic for FAB visibility could go here
  }

  void _onTyping() {
    context.read<ChatMessageProvider>().onTyping();
    _typingDebounceTimer?.cancel();
    _typingDebounceTimer = Timer(const Duration(seconds: 2), () {
      context.read<ChatMessageProvider>().onStopTyping();
    });
  }

  Future<void> _toggleInfoPanel() async {
    HapticFeedback.lightImpact();
    final result = await ChatInfoPanel.show(
      context,
      widget.chatId,
      onSelectReply: (reply) {
        _textController.text = reply;
        _focusNode.requestFocus();
      },
    );
    if (result is String && mounted) {
      _scrollController.scrollToMessage(result, highlight: true);
    }
  }

  Future<void> _navigateToDetail() async {
    HapticFeedback.lightImpact();
    final provider = context.read<ChatMessageProvider>();
    final chat = provider.activeChat;
    if (chat == null) return;
    if (chat.type == ChatType.community) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CommunityDetailScreen(communityId: chat.id),
        ),
      );
    } else if (chat.type == ChatType.group) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => GroupDetailScreen(groupId: chat.id)),
      );
    } else if (chat.isOneOnOne) {
      final currentUid = provider.currentUserId;
      final otherId = (chat.otherUserId != null && chat.otherUserId!.isNotEmpty)
          ? chat.otherUserId!
          : (chat.metadata['other_user_id'] as String? ??
                (chat.members.where((m) => m.userId != currentUid).isNotEmpty
                    ? chat.members
                          .firstWhere((m) => m.userId != currentUid)
                          .userId
                    : ''));
      if (otherId.isNotEmpty) {
        context.pushNamed(
          'otherUserProfileScreen',
          pathParameters: {'userId': otherId},
        );
      } else {
        final result = await ChatInfoPanel.show(context, widget.chatId);
        if (result is String && mounted) {
          _scrollController.scrollToMessage(result, highlight: true);
        }
      }
    } else {
      final result = await ChatInfoPanel.show(context, widget.chatId);
      if (result is String && mounted) {
        _scrollController.scrollToMessage(result, highlight: true);
      }
    }
  }

  void _showActions(ChatMessageModel message) {
    MessageActionsSheet.show(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusBarHeight = MediaQuery.of(context).padding.top;

    return Consumer<ChatMessageProvider>(
      builder: (context, provider, _) {
        final cachedChat = context
            .read<ChatProvider>()
            .chats
            .where((c) => c.id == widget.chatId)
            .firstOrNull;

        final chat = (provider.activeChat?.id == widget.chatId)
            ? provider.activeChat
            : cachedChat;

        if (provider.state == ConversationState.error && chat == null) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Center(child: Text('Error: ${provider.error}')),
          );
        }

        if (chat == null) {
          return Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: const Center(child: FuturisticLoadingIndicator()),
          );
        }

        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          body: Consumer<ChatUIProvider>(
            builder: (context, uiProvider, _) {
              return Container(
                decoration: uiProvider.getWallpaperDecoration(
                  context,
                  chatId: widget.chatId,
                ),
                child: Column(
                  children: [
                    // --- AppBar Block ---
                    Container(
                      color: Theme.of(context).colorScheme.surface,
                      child: Column(
                        children: [
                          SizedBox(height: statusBarHeight),
                          _buildAppBar(context, chat, provider),
                          if (provider.pinnedMessages.isNotEmpty)
                            PinnedMessageBanner(
                              message: provider.pinnedMessages.first,
                              scrollController: _scrollController,
                            ),
                          if (!provider.isConnected) const ConnectionBanner(),
                        ],
                      ),
                    ),

                    // --- Messages List ---
                    Expanded(child: _buildMessagesList(provider)),

                    // --- Typing Bubble ---
                    ChatTypingBubble(
                      typingMembers: provider.typingMembers,
                      statusText: provider.typingStatusText,
                      isOneOnOne: chat.isOneOnOne,
                    ),

                    // --- Input or Broadcast Banner (Guaranteed strictly above bottom navigation bar) ---
                    if (chat.isBroadcast && !provider.canSendMessage)
                      _buildBroadcastReadOnlyBanner(context, chat)
                    else
                      SafeArea(
                        top: false,
                        bottom: true,
                        child: ChatInputContainer(
                          chatId: widget.chatId,
                          textController: _textController,
                          focusNode: _focusNode,
                          onTyping: _onTyping,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildAppBar(
    BuildContext context,
    ChatModel chat,
    ChatMessageProvider provider,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final otherUserId = chat.otherUserId;
    final isOnline = otherUserId != null && provider.isUserOnline(otherUserId);
    final typingUsers = provider.typingUserIds;

    return Container(
      constraints: const BoxConstraints(minHeight: 56, maxHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _navigateToDetail,
              child: Row(
                children: [
                  UserAvatarCached(
                    imageUrl: chat.isOneOnOne
                        ? (chat.otherUserAvatarUrl ?? chat.otherUserAvatar)
                        : chat.avatar,
                    name: chat.displayName,
                    size: 40,
                    isGroup: !chat.isOneOnOne,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chat.displayName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            height: 1.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        _buildSubtitle(
                          chat,
                          isOnline,
                          typingUsers,
                          provider.members.length,
                          provider,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () => _initiateCall(chat, isVideo: false),
            icon: const Icon(Icons.call_rounded),
            tooltip: 'Voice Call',
          ),
          IconButton(
            onPressed: () => _initiateCall(chat, isVideo: true),
            icon: const Icon(Icons.videocam_rounded),
            tooltip: 'Video Call',
          ),
          IconButton(
            onPressed: _toggleInfoPanel,
            icon: const Icon(Icons.person_search_rounded),
            tooltip: 'Chat Info',
          ),
        ],
      ),
    );
  }

  Future<void> _initiateCall(ChatModel chat, {required bool isVideo}) async {
    if (_isInitiatingCall) return;
    _isInitiatingCall = true;
    try {
      final currentUserId =
          Supabase.instance.client.auth.currentUser?.id ?? '';
      if (currentUserId.isEmpty) {
        AppSnackbar.warning('Please sign in to place a call.');
        return;
      }

      final callProvider = context.read<CallProvider>();
      final existingCall = callProvider.activeCall;
      if (existingCall != null && !existingCall.isTerminated) {
        if (!callProvider.isCallScreenVisible && mounted) {
          context.pushNamed('callScreen');
        } else {
          AppSnackbar.info(title: 'A call is already in progress');
        }
        return;
      }

      final profileProvider = context.read<ProfileProvider>();
      final currentProfile = profileProvider.currentProfile;
      final currentUserName =
          (currentProfile != null &&
              currentProfile.displayName.trim().isNotEmpty)
          ? currentProfile.displayName.trim()
          : ((currentProfile != null &&
                    currentProfile.username.trim().isNotEmpty)
                ? currentProfile.username.trim()
                : (Supabase
                              .instance
                              .client
                              .auth
                              .currentUser
                              ?.userMetadata?['full_name']
                          as String? ??
                      Supabase
                              .instance
                              .client
                              .auth
                              .currentUser
                              ?.userMetadata?['name']
                          as String? ??
                      'User'));
      final currentUserAvatar =
          currentProfile?.profileUrl ??
          (Supabase
                  .instance
                  .client
                  .auth
                  .currentUser
                  ?.userMetadata?['avatar_url']
              as String?);

      // 🚀 Group / Community call check (Feature Flag: P7)
      if (chat.isGroup) {
        const bool enableGroupCalls = bool.fromEnvironment(
          'ENABLE_GROUP_CALLS',
          defaultValue: false,
        );
        if (enableGroupCalls) {
          final provider = context.read<ChatMessageProvider>();
          final membersSource = provider.members.isNotEmpty
              ? provider.members
              : chat.members;

          final List<GroupCallParticipant> participants = [];

          // 1. Current user (Host)
          participants.add(
            GroupCallParticipant(
              id: currentUserId,
              name: '$currentUserName (Host)',
              avatar: currentUserAvatar,
              isSpeaking: false,
              isMuted: false,
              isVideoOn: isVideo,
              spatialPan: 0.0,
            ),
          );

          // 2. Real Group Members
          final otherMembers = membersSource
              .where((m) => m.userId != currentUserId)
              .toList();
          for (int i = 0; i < otherMembers.length; i++) {
            final m = otherMembers[i];
            final memberName = (m.fullName != null && m.fullName!.isNotEmpty)
                ? m.fullName!
                : ((m.username != null && m.username!.isNotEmpty)
                      ? m.username!
                      : 'Member ${i + 1}');
            final pan = otherMembers.length > 1
                ? (i / (otherMembers.length - 1)) * 1.8 - 0.9
                : 0.0;
            participants.add(
              GroupCallParticipant(
                id: m.userId,
                name: memberName,
                avatar: m.avatarUrl,
                isSpeaking: false,
                isMuted: true,
                isVideoOn: isVideo,
                spatialPan: pan,
              ),
            );
          }

          context.pushNamed(
            'groupCallScreen',
            extra: {
              'callTitle': chat.displayName,
              'channelId': chat.id,
              'isHost': true,
              'isVideo': isVideo,
              'initialParticipants': participants,
              'currentUserId': currentUserId,
              'currentUserName': currentUserName,
              'currentUserAvatar': currentUserAvatar,
            },
          );
        } else {
          AppSnackbar.info(
            title: 'Group Calling Coming Soon',
            message:
                'Group calling is being upgraded for multi-party video conferencing. 1-on-1 voice & video calls are fully active.',
          );
        }
        return;
      }

      // Standard 1-on-1 private call
      final receiverId =
          chat.resolvedOtherUserId ??
          (chat.isOneOnOne ? (chat.otherUserId ?? '') : '');
      if (receiverId.isEmpty) {
        AppSnackbar.warning(
          'Unable to identify call recipient. Please check contact profile.',
        );
        return;
      }

      // Enforce microphone & camera permissions BEFORE entering CallScreen
      final hasPermissions = await CallPermissionService().checkPermissions(
        context: context,
        isVideo: isVideo,
        onProceedAsVoice: () {
          if (mounted) {
            unawaited(_initiateCall(chat, isVideo: false));
          }
        },
      );
      if (!hasPermissions || !mounted) return;

      final receiverName = chat.displayName;
      final receiverAvatar = chat.isOneOnOne
          ? (chat.otherUserAvatarUrl ?? chat.avatar)
          : chat.avatar;

      unawaited(
        callProvider.startCall(
          callerId: currentUserId,
          callerName: currentUserName,
          callerAvatar: currentUserAvatar,
          receiverId: receiverId,
          receiverName: receiverName,
          receiverAvatar: receiverAvatar,
          chatId: chat.id,
          type: isVideo ? CallType.video : CallType.voice,
        ),
      );

      if (!callProvider.isCallScreenVisible) {
        context.pushNamed('callScreen');
      }
    } finally {
      _isInitiatingCall = false;
    }
  }

  Widget _buildSubtitle(
    ChatModel chat,
    bool isOnline,
    List<String> typingUsers,
    int memberCount,
    ChatMessageProvider provider,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    if (typingUsers.isNotEmpty) {
      return CompactTypingHeader(
        text: provider.typingStatusText.isNotEmpty
            ? provider.typingStatusText
            : 'Typing...',
      );
    }

    if (chat.isOneOnOne) {
      return Text(
        isOnline ? 'Online' : 'Last seen recently',
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          color: isOnline ? Colors.green : colorScheme.onSurfaceVariant,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Text(
      '$memberCount members',
      style: TextStyle(
        fontSize: 12,
        height: 1.2,
        color: colorScheme.onSurfaceVariant,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildMessagesList(ChatMessageProvider provider) {
    // Strict conversation scoping: NEVER show messages belonging to another chat!
    if (provider.activeChatId != widget.chatId && provider.isLoading) {
      return const Center(child: FuturisticLoadingIndicator());
    }

    final messages = (provider.activeChatId == widget.chatId)
        ? provider.messages
        : const <ChatMessageModel>[];

    final chat = (provider.activeChat?.id == widget.chatId)
        ? provider.activeChat
        : context
              .read<ChatProvider>()
              .chats
              .where((c) => c.id == widget.chatId)
              .firstOrNull;

    if (messages.isEmpty) {
      if (provider.isLoading) {
        return const Center(child: FuturisticLoadingIndicator());
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 36,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'No messages yet',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Send a message to start the conversation! 👋',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController.scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      itemCount: messages.length,
      reverse: true,
      itemBuilder: (context, index) {
        final message = messages[index];

        bool showHeader = false;
        if (index == messages.length - 1) {
          showHeader = true;
        } else if (index < messages.length - 1) {
          final nextMessage = messages[index + 1];
          showHeader = ChatDateUtils.needsDateHeader(
            nextMessage.sentAt,
            message.sentAt,
          );
        }

        return Column(
          children: [
            if (showHeader) MessageDateHeader(dateTime: message.sentAt),
            if (chat != null) _buildMessageWithGrouping(messages, index, chat),
          ],
        );
      },
    );
  }

  Widget _buildMessageWithGrouping(
    List<ChatMessageModel> messages,
    int index,
    ChatModel chat,
  ) {
    final message = messages[index];

    final myUserId =
        context.read<ChatMessageProvider>().currentUserId ??
        context.read<ChatProvider>().currentUserId ??
        Supabase.instance.client.auth.currentUser?.id;

    final otherId =
        chat.resolvedOtherUserId ??
        (chat.members.where((m) => m.userId != myUserId).isNotEmpty
            ? chat.members.firstWhere((m) => m.userId != myUserId).userId
            : null);

    final bool isMe;
    if (chat.isOneOnOne) {
      if (otherId != null && otherId.isNotEmpty) {
        if (message.senderId.isNotEmpty && message.senderId == otherId) {
          isMe = false;
        } else if (myUserId != null &&
            myUserId.isNotEmpty &&
            message.senderId == myUserId) {
          isMe = true;
        } else if (message.senderId.isNotEmpty) {
          isMe = message.senderId != otherId;
        } else {
          isMe = message.isMine;
        }
      } else if (myUserId != null &&
          myUserId.isNotEmpty &&
          message.senderId.isNotEmpty) {
        isMe = message.senderId == myUserId;
      } else {
        isMe = message.isMine;
      }
    } else {
      if (myUserId != null &&
          myUserId.isNotEmpty &&
          message.senderId.isNotEmpty) {
        isMe = message.senderId == myUserId;
      } else {
        isMe = message.isMine;
      }
    }

    final bool isGroupChat = chat.isGroup || chat.isCommunity;

    return _buildMessageBubble(
      message: message,
      isMe: isMe,
      chat: chat,
      showName: !isMe && isGroupChat,
      showAvatar: !isMe && isGroupChat,
    );
  }

  Widget _buildMessageBubble({
    required ChatMessageModel message,
    required bool isMe,
    required ChatModel chat,
    required bool showName,
    required bool showAvatar,
  }) {
    if (message.isDeleted) {
      return DeletedMessageBubble(message: message, isMe: isMe);
    }
    if (message.isSystem) return SystemMessageBubble(message: message);

    final attachments = message.attachments;
    final firstAttachment = attachments.isNotEmpty
        ? attachments.first
        : message.placeholderAttachment;

    // Sender details from message (only needed for group / community chats)
    final bool isGroupOrComm = chat.isGroup || chat.isCommunity;
    final String? senderName = isGroupOrComm ? message.senderName : null;
    final String? senderAvatar = isGroupOrComm ? message.senderAvatar : null;

    // Fallback for missing media
    if (firstAttachment == null && message.isMediaMessage) {
      return TextMessageBubble(
        message: message.copyWith(
          textContent: 'Media attachment missing or still loading...',
        ),
        isMe: isMe,
        senderName: senderName,
        senderAvatar: senderAvatar,
        showName: showName,
        showAvatar: showAvatar,
        onLongPress: () => _showActions(message),
      );
    }

    // Prepare resolved attachments list for multi-image support
    final List<ChatMessageAttachmentModel> resolvedAttachments =
        attachments.isNotEmpty
        ? attachments
        : (firstAttachment != null ? [firstAttachment] : []);

    switch (message.type) {
      case ChatMessageType.text:
        return TextMessageBubble(
          message: message,
          isMe: isMe,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
      case ChatMessageType.image:
        return ImageMessageBubble(
          message: message,
          isMe: isMe,
          attachments: resolvedAttachments,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
      case ChatMessageType.video:
        return VideoMessageBubble(
          message: message,
          isMe: isMe,
          attachment: firstAttachment!,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
      case ChatMessageType.voice:
        return VoiceMessageBubble(
          message: message,
          isMe: isMe,
          attachment: firstAttachment!,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
      case ChatMessageType.document:
        return DocumentMessageBubble(
          message: message,
          isMe: isMe,
          attachment: firstAttachment!,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
      case ChatMessageType.sharedContent:
        return SharedContentMessageBubble(
          message: message,
          isMe: isMe,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
      case ChatMessageType.call:
        return CallMessageBubble(
          message: message,
          isMe: isMe,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onCallBack: (isVideo) {
            _initiateCall(chat, isVideo: isVideo);
          },
          onLongPress: () => _showActions(message),
        );
      default:
        return TextMessageBubble(
          message: message,
          isMe: isMe,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
          onLongPress: () => _showActions(message),
        );
    }
  }

  Widget _buildBroadcastReadOnlyBanner(BuildContext context, ChatModel chat) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.95),
        border: Border(
          top: BorderSide(color: colorScheme.outline.withValues(alpha: 0.15)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.campaign_rounded,
                color: colorScheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Broadcast Channel',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Only channel admins can post updates. You are tuned in to official announcements.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
