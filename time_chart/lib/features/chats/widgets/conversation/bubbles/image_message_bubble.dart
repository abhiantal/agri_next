// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/image_message_bubble.dart
// PURPOSE: Image message bubble with thumbnail, grid layout, full-screen viewer
// STYLE: WhatsApp style with image grid
// DEPENDENCIES: message_bubble_base.dart, media_display.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

import '../../../../../media_utility/media_display.dart';
import '../../../model/chat_attachment_model.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';
import '../components/message_forward_label.dart';
import '../components/message_reply_preview.dart';

class ImageMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;
  final List<ChatMessageAttachmentModel> attachments;

  const ImageMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.attachments,
    this.onLongPress,
    this.onDoubleTap,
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

    // Convert attachments to EnhancedMediaFile
    final mediaFiles = attachments
        .map((att) => att.toEnhancedMediaFile())
        .toList();

    return MessageBubbleBase(
      message: message,
      isMe: isMe,
      onLongPress: onLongPress,
      onDoubleTap: onDoubleTap,
      showName: showName,
      showAvatar: showAvatar,
      senderName: senderName,
      senderAvatar: senderAvatar,
      isMedia: !hasCaption,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Reply preview
          if (message.replyToId != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: MessageReplyPreview(
                replyToId: message.replyToId!,
                isMe: isMe,
              ),
            ),

          // Forward label
          if (message.isForwarded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: MessageForwardLabel(
                isMe: isMe,
                forwardCount: message.forwardCount,
              ),
            ),

          // Media Display
          ClipRRect(
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(12),
              topRight: const Radius.circular(12),
              bottomLeft: Radius.circular(!isMe ? 2 : 12),
              bottomRight: Radius.circular(isMe ? 2 : 12),
            ),
            child: EnhancedMediaDisplay(
              mediaFiles: mediaFiles,
              config: MediaDisplayConfig(
                layoutMode: mediaFiles.length == 1
                    ? MediaLayoutMode.single
                    : MediaLayoutMode.grid,
                gridColumns: mediaFiles.length >= 4
                    ? 2
                    : (mediaFiles.length > 1 ? 2 : 1),
                mediaBucket: MediaBucket.chatMedia,
                borderRadius: 0,
                allowDelete: false,
                allowFullScreen: true,
                imageFit: BoxFit.cover,
                showDate: false,
                enableAnimations: false,
              ),
            ),
          ),

          // Snap view-once or disappearing message countdown badge
          if (message.expiresAt != null)
            Container(
              margin: const EdgeInsets.only(
                top: 4,
                left: 8,
                right: 8,
                bottom: 4,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 13,
                    color: theme.brightness == Brightness.dark
                        ? const Color(0xFFFBBF24)
                        : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      message.expiresAt!.isBefore(DateTime.now())
                          ? 'Expired Snap'
                          : 'Disappearing in ${_formatRemaining(message.expiresAt!)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: theme.brightness == Brightness.dark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Caption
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

  String _formatRemaining(DateTime expiresAt) {
    final diff = expiresAt.difference(DateTime.now());
    if (diff.isNegative) return '0s';
    if (diff.inHours > 0) return '${diff.inHours}h ${diff.inMinutes % 60}m';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ${diff.inSeconds % 60}s';
    return '${diff.inSeconds}s';
  }
}
