// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/text_message_bubble.dart
// PURPOSE: Text message bubble with links, mentions, and reactions
// STYLE: WhatsApp style with tail and reactions
// DEPENDENCIES: message_bubble_base.dart, chat_text_utils.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../model/chat_message_model.dart';
import '../../../utils/chat_text_utils.dart';
import '../../../providers/chat_ui_provider.dart';
import '../components/message_forward_label.dart';
import 'message_bubble_base.dart';
import '../components/message_reply_preview.dart';

class TextMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const TextMessageBubble({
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
    final uiProvider = context.watch<ChatUIProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Reply preview (if replying to another message)
          if (message.replyToId != null)
            MessageReplyPreview(replyToId: message.replyToId!, isMe: isMe),

          // Forward label (if forwarded)
          if (message.isForwarded)
            MessageForwardLabel(isMe: isMe, forwardCount: message.forwardCount),

          // Message text with links and mentions
          ChatTextUtils.buildRichText(
            context,
            message.textContent ?? '',
            isMe: isMe,
            baseStyle: TextStyle(
              color: textColor,
              fontSize: uiProvider.getFontSizeValue(chatId: message.chatId),
            ),
            onMentionTap: (userId) {
              HapticFeedback.lightImpact();
              if (userId.isNotEmpty) {
                context.push('/otherUserProfileScreen/$userId');
              }
            },
            onLinkTap: (url) async {
              HapticFeedback.lightImpact();
              final uri = Uri.tryParse(url);
              if (uri != null &&
                  (uri.scheme == 'http' || uri.scheme == 'https') &&
                  await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),

          // Embedded Link Preview Card if message contains a URL
          if (_extractFirstUrl(message.textContent) case final firstUrl?) ...[
            const SizedBox(height: 6),
            _buildLinkPreviewCard(
              context,
              firstUrl,
              isMe: isMe,
              textColor: textColor,
              colorScheme: colorScheme,
            ),
          ],
        ],
      ),
    );
  }

  String? _extractFirstUrl(String? text) {
    if (text == null || text.isEmpty) return null;
    final match = RegExp(r'https?://[^\s]+').firstMatch(text);
    if (match == null) return null;
    var url = match.group(0);
    while (url != null &&
        (url.endsWith(')') ||
            url.endsWith('}') ||
            url.endsWith(']') ||
            url.endsWith(',') ||
            url.endsWith('"') ||
            url.endsWith("'") ||
            url.endsWith('.'))) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  Widget _buildLinkPreviewCard(
    BuildContext context,
    String url, {
    required bool isMe,
    required Color textColor,
    required ColorScheme colorScheme,
  }) {
    final uri = Uri.tryParse(url);
    final host = (uri?.host ?? 'link').toLowerCase();

    // Determine platform icon & brand color
    IconData icon = Icons.language_rounded;
    Color brandColor = const Color(0xFF00A884);
    String platformName = host;

    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      icon = Icons.play_circle_filled_rounded;
      brandColor = const Color(0xFFFF0000);
      platformName = 'YouTube';
    } else if (host.contains('instagram.com')) {
      icon = Icons.camera_alt_rounded;
      brandColor = const Color(0xFFE1306C);
      platformName = 'Instagram';
    } else if (host.contains('twitter.com') || host.contains('x.com')) {
      icon = Icons.alternate_email_rounded;
      brandColor = const Color(0xFF1DA1F2);
      platformName = 'X / Twitter';
    } else if (host.contains('github.com')) {
      icon = Icons.code_rounded;
      brandColor = const Color(0xFF333333);
      platformName = 'GitHub';
    } else if (host.contains('tiktok.com')) {
      icon = Icons.music_note_rounded;
      brandColor = Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF00F2FE)
          : const Color(0xFF00838F);
      platformName = 'TikTok';
    } else if (host.contains('spotify.com')) {
      icon = Icons.headphones_rounded;
      brandColor = const Color(0xFF1DB954);
      platformName = 'Spotify';
    } else if (host.contains('linkedin.com')) {
      icon = Icons.work_rounded;
      brandColor = const Color(0xFF0A66C2);
      platformName = 'LinkedIn';
    }

    final subColor = textColor.withValues(alpha: 0.7);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () async {
          HapticFeedback.lightImpact();
          final parsedUri = Uri.tryParse(url);
          if (parsedUri != null &&
              (parsedUri.scheme == 'http' || parsedUri.scheme == 'https') &&
              await canLaunchUrl(parsedUri)) {
            await launchUrl(parsedUri, mode: LaunchMode.externalApplication);
          }
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isMe
                ? Colors.black.withValues(alpha: 0.15)
                : Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isMe
                  ? textColor.withValues(alpha: 0.2)
                  : brandColor.withValues(alpha: 0.3),
              width: 0.9,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: brandColor.withValues(alpha: isMe ? 0.25 : 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: isMe ? textColor : brandColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      platformName,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      url,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: subColor,
                        decoration: TextDecoration.underline,
                        decorationColor: subColor.withValues(alpha: 0.5),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.open_in_new_rounded, size: 13, color: subColor),
            ],
          ),
        ),
      ),
    );
  }
}
