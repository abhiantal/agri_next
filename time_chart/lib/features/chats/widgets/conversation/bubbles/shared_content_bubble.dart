// ============================================================
// FILE: lib/features/chats/widgets/conversation/bubbles/shared_content_bubble.dart
// PURPOSE: Unified router/dispatcher for all shared content types in chat
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
import 'chat_task_bubble.dart';
import 'chat_poll_bubble.dart';
import 'chat_post_bubble.dart';
import 'chat_profile_bubble.dart';
import 'chat_shared_bubble.dart';
import 'message_bubble_base.dart';

class SharedContentMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const SharedContentMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onLongPress,
    this.onDoubleTap,
    this.senderName,
    this.senderAvatar,
    this.showName = false,
    this.showAvatar = false,
  });

  @override
  Widget build(BuildContext context) {
    switch (message.sharedContentType) {
      case SharedContentType.chatTask:
        return ChatTaskBubble(
          message: message,
          isMe: isMe,
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
        );

      case SharedContentType.chatPoll:
        return ChatPollBubble(
          message: message,
          isMe: isMe,
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
        );

      case SharedContentType.post:
        return ChatPostBubble(
          message: message,
          isMe: isMe,
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
        );

      case SharedContentType.profile:
        return ChatProfileBubble(
          message: message,
          isMe: isMe,
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
        );

      case SharedContentType.dayTask:
      case SharedContentType.weeklyTask:
      case SharedContentType.longGoal:
      case SharedContentType.bucketModel:
      case SharedContentType.diaryEntry:
        return ChatSharedBubble(
          message: message,
          isMe: isMe,
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          senderName: senderName,
          senderAvatar: senderAvatar,
          showName: showName,
          showAvatar: showAvatar,
        );

      default:
        final uiProvider = context.watch<ChatUIProvider>();
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final textColor = isMe
            ? uiProvider.getOutgoingTextColor(isDark, chatId: message.chatId)
            : uiProvider.getIncomingTextColor(isDark, chatId: message.chatId);

        return MessageBubbleBase(
          message: message,
          isMe: isMe,
          onLongPress: onLongPress,
          onDoubleTap: onDoubleTap,
          showName: showName,
          showAvatar: showAvatar,
          senderName: senderName,
          senderAvatar: senderAvatar,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.share_rounded,
                size: 16,
                color: textColor.withValues(alpha: 0.75),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message.textContent?.isNotEmpty == true
                      ? message.textContent!
                      : 'Shared Content',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }
}
