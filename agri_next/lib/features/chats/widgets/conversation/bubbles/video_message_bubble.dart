// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/video_message_bubble.dart
// PURPOSE: Video message bubble with thumbnail and player
// STYLE: WhatsApp style
// ============================================================

import 'package:flutter/material.dart';
import 'package:agri_next/core/services/media_service_extensions.dart';
import 'package:provider/provider.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart';
import '../../../model/chat_attachment_model.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';
import '../components/message_forward_label.dart';
import '../components/message_reply_preview.dart';


class VideoMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;
  final ChatMessageAttachmentModel attachment;

  const VideoMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.attachment,
    this.onLongPress,
    this.senderName,
    this.senderAvatar,
    this.showName = false,
    this.showAvatar = false,
  });

  @override
  Widget build(BuildContext context) {
    final uiProvider = context.watch<ChatUIProvider>();
    final theme = Theme.of(context);
    final hasCaption = message.textContent?.isNotEmpty ?? false;

    return MessageBubbleBase(
      message: message,
      isMe: isMe,
      onLongPress: onLongPress,
      showName: showName,
      showAvatar: showAvatar,
      senderName: senderName,
      senderAvatar: senderAvatar,
      isMedia: !hasCaption,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.replyToId != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: MessageReplyPreview(
                replyToId: message.replyToId!,
                isMe: isMe,
              ),
            ),

          if (message.isForwarded)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: MessageForwardLabel(
                isMe: isMe,
                forwardCount: message.forwardCount,
              ),
            ),

          ClipRRect(
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(12),
              topRight: const Radius.circular(12),
              bottomLeft: Radius.circular(!isMe ? 2 : 12),
              bottomRight: Radius.circular(isMe ? 2 : 12),
            ),
            child: EnhancedMediaDisplay(
              mediaFiles: [attachment.toEnhancedMediaFile()],
              config: const MediaDisplayConfig(
                layoutMode: MediaLayoutMode.single,
                mediaBucket: AppMediaBuckets.bucketMedia,
                borderRadius: 0,
                allowDelete: false,
                allowFullScreen: true,
                imageFit: BoxFit.cover,
                autoPlay: false,
                showDate: false,
                enableAnimations: false,
              ),
            ),
          ),

          if (hasCaption)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                message.textContent!,
                style: TextStyle(
                  color: isMe
                      ? uiProvider.getOutgoingTextColor(
                          theme.brightness == Brightness.dark,
                          chatId: message.chatId,
                        )
                      : uiProvider.getIncomingTextColor(
                          theme.brightness == Brightness.dark,
                          chatId: message.chatId,
                        ),
                  fontSize: uiProvider.getFontSizeValue(chatId: message.chatId),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
