// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/message_bubble_base.dart
// PURPOSE: Base widget for all message bubbles with tail, reactions, status
// STYLE: Premium WhatsApp style with doodle background support
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../providers/chat_ui_provider.dart';
import '../../common/user_avatar_cached.dart';
import '../../../model/chat_message_model.dart';
import '../components/message_status_ticks.dart' as ticks;
import '../components/message_reactions_row.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';

enum BubbleStyle {
  whatsapp, // Classic rounded with tail
  modern, // Smooth corners, no tail
  ios, // iOS style with smooth tail
}

class MessageBubbleBase extends StatelessWidget {
  final Widget child;
  final ChatMessageModel message;
  final bool isMe;
  final BubbleStyle style;
  final bool showTail;
  final bool showReactions;
  final bool showStatus;
  final bool showTime;
  final bool showName;
  final bool showAvatar;
  final String? senderName;
  final String? senderAvatar;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final EdgeInsetsGeometry? padding;
  final Color? sentColor;
  final Color? receivedColor;
  final double borderRadius;
  final double tailSize;
  final bool isMedia;

  const MessageBubbleBase({
    super.key,
    required this.child,
    required this.message,
    required this.isMe,
    this.style = BubbleStyle.whatsapp,
    this.showTail = true,
    this.showReactions = true,
    this.showStatus = true,
    this.showTime = true,
    this.showName = false,
    this.showAvatar = false,
    this.senderName,
    this.senderAvatar,
    this.onLongPress,
    this.onDoubleTap,
    this.padding,
    this.sentColor,
    this.receivedColor,
    this.borderRadius = 16,
    this.tailSize = 6,
    this.isMedia = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Read from ChatUIProvider for live settings
    final uiProvider = context.watch<ChatUIProvider>();

    final currentStyle = uiProvider.getBubbleStyle(chatId: message.chatId);
    final resolvedSentColor =
        sentColor ??
        uiProvider.getOutgoingColor(isDark, chatId: message.chatId);
    final resolvedReceivedColor =
        receivedColor ??
        uiProvider.getIncomingColor(isDark, chatId: message.chatId);

    final metaSentColor = ChatUIProvider.getMetaColorForBackground(
      resolvedSentColor,
    );
    final metaReceivedColor = ChatUIProvider.getMetaColorForBackground(
      resolvedReceivedColor,
    );
    final themeData = uiProvider.getThemeData(chatId: message.chatId);
    final themeAccent =
        (themeData['accentColor'] as Color?) ??
        (isDark
            ? themeData['color'] as Color
            : themeData['lightColor'] as Color);

    BorderRadius currentRadius = _getBorderRadius(currentStyle);
    if (padding == EdgeInsets.zero && isMedia) {
      currentRadius = BorderRadius.circular(16);
    }

    final screenWidth = MediaQuery.sizeOf(context).width;

    double minBubbleWidth = 0;
    if ((showTime || (showStatus && isMe)) && !isMedia) {
      minBubbleWidth = isMe ? 84 : 70;
      if (message.isEdited) minBubbleWidth += 35;
      if (message.isPinned) minBubbleWidth += 18;
      if (message.isStarred) minBubbleWidth += 18;
    }

    // Bubble content wrapper
    Widget bubble = Container(
      constraints: BoxConstraints(
        minWidth: minBubbleWidth,
        maxWidth: screenWidth * (isMedia ? 0.77 : 0.74),
      ),
      decoration: BoxDecoration(
        color: isMe ? resolvedSentColor : resolvedReceivedColor,
        borderRadius: currentRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 1.5,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding:
            padding ??
            (isMedia
                ? const EdgeInsets.all(3)
                : const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(
                bottom: (showTime || (showStatus && isMe)) && !isMedia ? 13 : 0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Sender Name (for Groups/Communities)
                  if (showName && senderName != null && !isMe)
                    GestureDetector(
                      onTap: () {
                        if (message.senderId.isNotEmpty) {
                          HapticFeedback.lightImpact();
                          context.pushNamed(
                            'otherUserProfileScreen',
                            pathParameters: {'userId': message.senderId},
                          );
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(
                          top: 2,
                          left: 2,
                          bottom: 3,
                          right: 6,
                        ),
                        child: Text(
                          senderName!,
                          style: TextStyle(
                            color: _getSenderColor(senderName!),
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            letterSpacing: 0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),

                  // Main content
                  child,
                ],
              ),
            ),

            // Time and Status aligned to bottom right of the bubble
            if (showTime || (showStatus && isMe))
              Positioned(
                bottom: isMedia ? 6 : 0,
                right: isMedia ? 6 : 0,
                child: Container(
                  padding: isMedia
                      ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5)
                      : EdgeInsets.zero,
                  decoration: isMedia
                      ? BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        )
                      : null,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (message.isPinned)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.push_pin_rounded,
                            size: 11,
                            color: isMedia
                                ? Colors.amber
                                : (isMe ? metaSentColor : Colors.amber),
                          ),
                        ),
                      if (message.isStarred)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.star_rounded,
                            size: 12,
                            color: Colors.amber.withValues(alpha: 0.9),
                          ),
                        ),
                      if (message.isEdited)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: Text(
                            'edited',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontStyle: FontStyle.italic,
                              color: isMedia
                                  ? Colors.white70
                                  : (isMe ? metaSentColor : metaReceivedColor),
                            ),
                          ),
                        ),
                      if (showTime)
                        Text(
                          _formatTime(message.sentAt),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: isMedia
                                ? Colors.white.withValues(alpha: 0.95)
                                : (isMe ? metaSentColor : metaReceivedColor),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      if (showStatus && isMe) ...[
                        const SizedBox(width: 3),
                        ticks.MessageStatusTicks(
                          status: _mapMessageStatus(message.status),
                          size: 13,
                          color: isMedia ? Colors.white : metaSentColor,
                          readColor: isMedia
                              ? const Color(0xFF00E5FF)
                              : themeAccent,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    // Wrap with Reactions
    if (showReactions && message.hasReactions) {
      bubble = Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          bubble,
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
            child: MessageReactionsRow(
              reactions: message.reactions,
              messageId: message.id,
              isMe: isMe,
            ),
          ),
        ],
      );
    }

    // Full Row Content (Avatar + Bubble)
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            if (showAvatar)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: GestureDetector(
                  onTap: () {
                    if (message.senderId.isNotEmpty) {
                      HapticFeedback.lightImpact();
                      context.pushNamed(
                        'otherUserProfileScreen',
                        pathParameters: {'userId': message.senderId},
                      );
                    }
                  },
                  child: UserAvatarCached(
                    imageUrl: senderAvatar,
                    name: senderName ?? '?',
                    size: 30,
                    isGroup: false,
                  ),
                ),
              )
            else if (showName && senderName != null)
              const SizedBox(width: 36),

            if (showAvatar || (showName && senderName != null))
              const SizedBox(width: 6),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              onDoubleTap: onDoubleTap,
              child: bubble,
            ),
          ),
        ],
      ),
    );
  }

  BorderRadius _getBorderRadius(BubbleStyle currentStyle) {
    if (currentStyle == BubbleStyle.modern) {
      return BorderRadius.circular(borderRadius);
    }

    return BorderRadius.only(
      topLeft: Radius.circular(isMe ? 16 : 4),
      topRight: Radius.circular(isMe ? 4 : 16),
      bottomLeft: const Radius.circular(16),
      bottomRight: const Radius.circular(16),
    );
  }

  String _formatTime(DateTime date) =>
      TimePickerHelper.formatTimeString(date, lowercaseAmPm: true);

  Color _getSenderColor(String name) {
    final colors = [
      const Color(0xFF1F6FEB), // Blue
      const Color(0xFFD97706), // Amber/Orange
      const Color(0xFF7C3AED), // Purple
      const Color(0xFF0D9488), // Teal
      const Color(0xFFDB2777), // Pink
      const Color(0xFF4F46E5), // Indigo
      const Color(0xFF0891B2), // Cyan
      const Color(0xFF16A34A), // Green
    ];
    return colors[name.hashCode.abs() % colors.length];
  }

  ticks.MessageStatus _mapMessageStatus(dynamic chatMessageStatus) {
    // If it's already the right type, return it
    if (chatMessageStatus is ticks.MessageStatus) return chatMessageStatus;

    // If it's the model's MessageStatus, map it by name string to avoid enum collision
    final statusStr = chatMessageStatus.toString().split('.').last;
    return ticks.MessageStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => ticks.MessageStatus.sent,
    );
  }
}
