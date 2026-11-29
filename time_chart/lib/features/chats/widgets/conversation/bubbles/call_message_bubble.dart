// ============================================================
// FILE: lib/features/chats/widgets/conversation/bubbles/call_message_bubble.dart
// PURPOSE: Dedicated futuristic call log bubble for conversation screen
// FEATURES: Shows Voice/Video call type, status, duration, and 1-tap call-back
// THEME: Adaptive contrast for both Ultra-Dark and Light themes
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';

class CallMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final void Function(bool isVideo)? onCallBack;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const CallMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onLongPress,
    this.onDoubleTap,
    this.onCallBack,
    this.senderName,
    this.senderAvatar,
    this.showName = false,
    this.showAvatar = false,
  });

  @override
  Widget build(BuildContext context) {
    final uiProvider = context.watch<ChatUIProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final meta = message.metadata;
    final bool isVideo = meta['is_video'] == true || meta['is_video'] == 1;
    final String status =
        meta['call_status']?.toString() ??
        meta['status']?.toString() ??
        'ended';
    final int durationSeconds =
        (meta['duration_seconds'] as num?)?.toInt() ?? 0;

    final isMissed = status == 'missed';
    final isRejected = status == 'rejected';
    final isConnected = status == 'connected' || status == 'ended';

    // Accent colors based on call outcome and theme mode
    final Color accentColor = isMissed
        ? (isDark ? const Color(0xFFFF5252) : const Color(0xFFD32F2F))
        : (isRejected
              ? (isDark ? const Color(0xFFFF9100) : const Color(0xFFF57C00))
              : (isVideo
                    ? (isDark
                          ? const Color(0xFF00E5FF)
                          : const Color(0xFF0097A7))
                    : (isDark
                          ? const Color(0xFF00E676)
                          : const Color(0xFF2E7D32))));

    final baseTextColor = isMe
        ? uiProvider.getOutgoingTextColor(isDark, chatId: message.chatId)
        : uiProvider.getIncomingTextColor(isDark, chatId: message.chatId);

    final titleColor = isMissed
        ? (isDark ? const Color(0xFFFF5252) : const Color(0xFFD32F2F))
        : (isRejected
              ? (isDark ? const Color(0xFFFFB74D) : const Color(0xFFE65100))
              : baseTextColor);

    final subtitleColor = isMissed
        ? (isDark ? const Color(0xFFFF8A80) : const Color(0xFFE57373))
        : baseTextColor.withValues(alpha: 0.75);

    final String title = isVideo
        ? (isMissed
              ? 'Missed Video Call'
              : (isRejected ? 'Declined Video Call' : 'Video Call'))
        : (isMissed
              ? 'Missed Voice Call'
              : (isRejected ? 'Declined Voice Call' : 'Voice Call'));

    final String subtitle;
    if (isConnected && durationSeconds > 0) {
      final m = durationSeconds ~/ 60;
      final s = durationSeconds % 60;
      subtitle = m > 0 ? '$m min $s sec' : '$s sec';
    } else if (isMissed) {
      subtitle = 'Missed';
    } else if (isRejected) {
      subtitle = 'Declined';
    } else {
      subtitle = 'Ended';
    }

    final IconData callIcon = isVideo
        ? (isMissed
              ? Icons.missed_video_call_rounded
              : (isRejected
                    ? Icons.videocam_off_rounded
                    : Icons.videocam_rounded))
        : (isMissed
              ? Icons.call_missed_rounded
              : (isRejected
                    ? Icons.phone_disabled_rounded
                    : (isMe
                          ? Icons.call_made_rounded
                          : Icons.call_received_rounded)));

    return MessageBubbleBase(
      message: message,
      isMe: isMe,
      onLongPress: onLongPress,
      onDoubleTap: onDoubleTap,
      showName: showName,
      showAvatar: showAvatar,
      senderName: senderName,
      senderAvatar: senderAvatar,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: InkWell(
        onTap: () => onCallBack?.call(isVideo),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minWidth: 210, maxWidth: 290),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon Badge with Glowing Border
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: isDark ? 0.5 : 0.4),
                    width: 1.5,
                  ),
                ),
                child: Icon(callIcon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 12),

              // Title and Duration / Status
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: titleColor,
                        letterSpacing: 0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (isConnected && durationSeconds > 0)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.timer_outlined,
                              size: 12,
                              color: subtitleColor,
                            ),
                          ),
                        Flexible(
                          child: Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: subtitleColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // 1-Tap Call Back Action Button
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onCallBack?.call(isVideo),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(
                        alpha: isDark ? 0.15 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: accentColor.withValues(
                          alpha: isDark ? 0.4 : 0.35,
                        ),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                          size: 14,
                          color: accentColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Call',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
