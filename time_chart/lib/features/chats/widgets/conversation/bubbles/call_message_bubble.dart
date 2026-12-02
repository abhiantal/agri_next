// ============================================================
// FILE: lib/features/chats/widgets/conversation/bubbles/call_message_bubble.dart
// PURPOSE: Dedicated futuristic call log bubble for conversation screen
// FEATURES: Shows Voice/Video call type, status, duration, and Call Details sheet on tap
//           (NEVER auto-dials when tapped to prevent accidental calls)
// THEME: Adaptive contrast for both Ultra-Dark and Light themes
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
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
    final bool isVideo =
        meta['is_video'] == true ||
        meta['is_video'] == 1 ||
        meta['is_video'] == 'true' ||
        meta['isVideo'] == true;
    final String status =
        meta['call_status']?.toString() ??
        meta['status']?.toString() ??
        'ended';
    final int durationSeconds =
        (meta['duration_seconds'] as num?)?.toInt() ?? 0;

    final isMissed = status == 'missed';
    final isRejected = status == 'rejected';
    final isCancelled = status == 'cancelled';
    final isBusy = status == 'busy';
    final isFailed = status == 'failed';
    final isConnected = status == 'connected' || status == 'ended';
    final isNegative = isMissed || isRejected || isFailed;

    // Accent colors based on call outcome and theme mode
    final Color accentColor = (isMissed || isFailed)
        ? (isDark ? const Color(0xFFFF5252) : const Color(0xFFD32F2F))
        : (isRejected || isBusy
              ? (isDark ? const Color(0xFFFF9100) : const Color(0xFFF57C00))
              : (isCancelled
                    ? (isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B))
                    : (isVideo
                          ? (isDark
                                ? const Color(0xFF00E5FF)
                                : const Color(0xFF0097A7))
                          : (isDark
                                ? const Color(0xFF00E676)
                                : const Color(0xFF2E7D32)))));

    final baseTextColor = isMe
        ? uiProvider.getOutgoingTextColor(isDark, chatId: message.chatId)
        : uiProvider.getIncomingTextColor(isDark, chatId: message.chatId);

    final titleColor = (isMissed || isFailed)
        ? (isDark ? const Color(0xFFFF6B6B) : const Color(0xFFD32F2F))
        : (isRejected || isBusy
              ? (isDark ? const Color(0xFFFFB74D) : const Color(0xFFE65100))
              : baseTextColor);

    final subtitleColor = (isMissed || isFailed)
        ? (isDark ? const Color(0xFFFF8A80) : const Color(0xFFE57373))
        : baseTextColor.withValues(alpha: 0.75);

    final String title = _resolveTitle(
      isVideo: isVideo,
      isMissed: isMissed,
      isRejected: isRejected,
      isCancelled: isCancelled,
      isBusy: isBusy,
      isFailed: isFailed,
    );

    final String subtitle = _resolveSubtitle(
      isConnected: isConnected,
      durationSeconds: durationSeconds,
      isMissed: isMissed,
      isRejected: isRejected,
      isCancelled: isCancelled,
      isBusy: isBusy,
      isFailed: isFailed,
    );

    final IconData callIcon = isVideo
        ? (isMissed
              ? Icons.missed_video_call_rounded
              : (isNegative || isCancelled
                    ? Icons.videocam_off_rounded
                    : Icons.videocam_rounded))
        : (isMissed
              ? Icons.call_missed_rounded
              : (isRejected || isCancelled || isBusy || isFailed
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
        // Tapping a call log bubble opens call details — NEVER auto-dials!
        onTap: () {
          HapticFeedback.selectionClick();
          _showCallDetailsSheet(
            context: context,
            isVideo: isVideo,
            title: title,
            subtitle: subtitle,
            accentColor: accentColor,
            callIcon: callIcon,
            status: status,
            durationSeconds: durationSeconds,
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon Badge with Subtle Glowing Ring
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: isDark ? 0.5 : 0.4),
                    width: 1.5,
                  ),
                ),
                child: Icon(callIcon, color: accentColor, size: 21),
              ),
              const SizedBox(width: 12),

              // Title and Duration / Status
              Flexible(
                fit: FlexFit.loose,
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
                        letterSpacing: 0.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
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

              // Non-dialing Info Affordance Pill (tapping bubble shows Call Details)
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: isDark ? 0.14 : 0.10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: isDark ? 0.35 : 0.25),
                    width: 1,
                  ),
                ),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _resolveTitle({
    required bool isVideo,
    required bool isMissed,
    required bool isRejected,
    required bool isCancelled,
    required bool isBusy,
    required bool isFailed,
  }) {
    final kind = isVideo ? 'Video Call' : 'Voice Call';
    if (isMissed) return 'Missed $kind';
    if (isRejected) return 'Declined $kind';
    if (isCancelled) return 'Cancelled $kind';
    if (isBusy) return '$kind (Busy)';
    if (isFailed) return 'Failed $kind';
    return kind;
  }

  String _resolveSubtitle({
    required bool isConnected,
    required int durationSeconds,
    required bool isMissed,
    required bool isRejected,
    required bool isCancelled,
    required bool isBusy,
    required bool isFailed,
  }) {
    if (isConnected && durationSeconds > 0) {
      final m = durationSeconds ~/ 60;
      final s = durationSeconds % 60;
      return m > 0 ? '$m min $s sec' : '$s sec';
    }
    if (isMissed) return 'Missed';
    if (isRejected) return 'Declined';
    if (isCancelled) return 'Cancelled';
    if (isBusy) return 'User busy';
    if (isFailed) return 'Call failed';
    return 'Ended';
  }

  void _showCallDetailsSheet({
    required BuildContext context,
    required bool isVideo,
    required String title,
    required String subtitle,
    required Color accentColor,
    required IconData callIcon,
    required String status,
    required int durationSeconds,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final formattedDate = DateFormat(
      'MMM d, yyyy • h:mm a',
    ).format(message.sentAt.toLocal());
    final directionLabel = isMe ? 'Outgoing' : 'Incoming';

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor.withValues(alpha: 0.14),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                      ),
                      child: Icon(callIcon, color: accentColor, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$directionLabel • $subtitle',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      _detailRow(
                        context,
                        icon: Icons.schedule_rounded,
                        label: 'Time',
                        value: formattedDate,
                      ),
                      const SizedBox(height: 8),
                      _detailRow(
                        context,
                        icon: isVideo
                            ? Icons.videocam_outlined
                            : Icons.call_outlined,
                        label: 'Type',
                        value: isVideo ? 'Video Call' : 'Voice Call',
                      ),
                      const SizedBox(height: 8),
                      _detailRow(
                        context,
                        icon: Icons.info_outline_rounded,
                        label: 'Status',
                        value: durationSeconds > 0
                            ? '$subtitle (${status.toUpperCase()})'
                            : subtitle,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Close'),
                      ),
                    ),
                    if (onCallBack != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop();
                            onCallBack?.call(isVideo);
                          },
                          icon: Icon(
                            isVideo
                                ? Icons.videocam_rounded
                                : Icons.call_rounded,
                            size: 18,
                          ),
                          label: Text(isVideo ? 'Video Call' : 'Voice Call'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Text(
          '$label:',
          style: TextStyle(
            fontSize: 12.5,
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
