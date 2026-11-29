// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/deleted_message_bubble.dart
// PURPOSE: Deleted message placeholder bubble
// STYLE: WhatsApp deleted message style
// DEPENDENCIES: message_bubble_base.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';

class DeletedMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final String? senderName;
  final String? senderAvatar;

  const DeletedMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.senderName,
    this.senderAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final uiProvider = context.watch<ChatUIProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isMe
        ? uiProvider.getOutgoingTextColor(isDark, chatId: message.chatId)
        : uiProvider.getIncomingTextColor(isDark, chatId: message.chatId);
    final mutedTextColor = textColor.withValues(alpha: 0.65);

    return MessageBubbleBase(
      message: message,
      isMe: isMe,
      showReactions: false,
      showStatus: false,
      showName: !isMe && senderName != null,
      showAvatar: !isMe && senderName != null,
      senderName: senderName,
      senderAvatar: senderAvatar,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, size: 16, color: mutedTextColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              isMe ? 'You deleted this message' : 'This message was deleted',
              style: TextStyle(
                color: mutedTextColor,
                fontSize: uiProvider.getFontSizeValue(chatId: message.chatId),
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
