// ============================================================
// FILE: lib/features/chat/widgets/search/search_result_tile.dart
// PURPOSE: High-grade search result tile for chats, messages, media, files, links
// STYLE: Sleek modern design with keyword highlighting and cached avatars
// ============================================================

import 'package:flutter/material.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';
import 'package:time_chart/features/chats/utils/chat_file_utils.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';

import '../../utils/chat_date_utils.dart';

class SearchResultTile extends StatelessWidget {
  final ChatSearchResult result;
  final bool isHighlighted;
  final String? searchQuery;
  final VoidCallback? onTap;

  const SearchResultTile({
    super.key,
    required this.result,
    this.isHighlighted = false,
    this.searchQuery,
    this.onTap,
  });

  factory SearchResultTile.chat({
    required ChatSearchResult result,
    bool isHighlighted = false,
    String? searchQuery,
    VoidCallback? onTap,
  }) {
    return SearchResultTile(
      result: result,
      isHighlighted: isHighlighted,
      searchQuery: searchQuery,
      onTap: onTap,
    );
  }

  factory SearchResultTile.message({
    required MessageSearchResult result,
    bool isHighlighted = false,
    String? searchQuery,
    VoidCallback? onTap,
  }) {
    // Convert to ChatSearchResult
    final chatResult = ChatSearchResult(
      type: SearchResultType.message,
      id: result.message?.id ?? '',
      title: result.senderName ?? 'Message',
      subtitle: result.message?.textContent,
      imageUrl: result.message?.senderAvatar,
      timestamp: result.message?.sentAt ?? DateTime.now(),
      metadata: {
        'chat_id': result.message?.chatId,
        'sender_id': result.message?.senderId,
        'match_snippet': result.subtitle,
      },
      message: result.message,
    );

    return SearchResultTile(
      result: chatResult,
      isHighlighted: isHighlighted,
      searchQuery: searchQuery,
      onTap: onTap,
    );
  }

  factory SearchResultTile.document({
    required ChatMessageAttachmentModel attachment,
    String? searchQuery,
    VoidCallback? onTap,
  }) {
    final result = ChatSearchResult(
      type: SearchResultType.file,
      id: attachment.id,
      title: attachment.fileName ?? 'Document',
      subtitle:
          '${attachment.fileSize != null ? ChatFileUtils.formatFileSize(attachment.fileSize!) : ''} • ${ChatDateUtils.formatRelativeShort(attachment.createdAt)}',
      timestamp: attachment.createdAt,
      metadata: {'chat_id': attachment.chatId},
    );

    return SearchResultTile(
      result: result,
      searchQuery: searchQuery,
      onTap: onTap,
    );
  }

  factory SearchResultTile.link({
    required ExtractedLink link,
    String? searchQuery,
    VoidCallback? onTap,
  }) {
    final domain = Uri.tryParse(link.url)?.host ?? link.url;
    final result = ChatSearchResult(
      type: SearchResultType.link,
      id: link.messageId,
      title: link.url,
      subtitle: domain,
      timestamp: link.timestamp,
      metadata: {'chat_id': link.chatId},
    );

    return SearchResultTile(
      result: result,
      searchQuery: searchQuery,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isHighlighted
            ? colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.12)
            : colorScheme.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.35 : 0.5,
              ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighlighted
              ? colorScheme.primary.withValues(alpha: 0.6)
              : colorScheme.outlineVariant.withValues(
                  alpha: isDark ? 0.2 : 0.35,
                ),
          width: isHighlighted ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                _buildLeading(context, colorScheme, isDark),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTitle(theme, colorScheme, isDark),
                      const SizedBox(height: 3),
                      _buildSubtitle(theme, colorScheme, isDark),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildTrailing(theme, colorScheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeading(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    switch (result.type) {
      case SearchResultType.chat:
      case SearchResultType.message:
      case SearchResultType.contact:
        return UserAvatarCached(
          imageUrl: result.imageUrl,
          name: result.title,
          size: 44,
          isGroup: result.chat?.isGroup == true,
          isCommunity: result.chat?.isCommunity == true,
        );

      case SearchResultType.file:
        return Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF6366F1).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.insert_drive_file_rounded,
            color: Color(0xFF6366F1),
            size: 22,
          ),
        );

      case SearchResultType.link:
        return Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF06B6D4).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.link_rounded,
            color: Color(0xFF06B6D4),
            size: 22,
          ),
        );

      case SearchResultType.media:
        return Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFEC4899).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.photo_library_rounded,
            color: Color(0xFFEC4899),
            size: 22,
          ),
        );

      default:
        return UserAvatarCached(
          imageUrl: result.imageUrl,
          name: result.title,
          size: 44,
        );
    }
  }

  Widget _buildTitle(ThemeData theme, ColorScheme colorScheme, bool isDark) {
    final baseStyle =
        theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ) ??
        const TextStyle(fontWeight: FontWeight.w600);

    final highlightStyle = baseStyle.copyWith(
      backgroundColor: const Color(
        0xFFF59E0B,
      ).withValues(alpha: isDark ? 0.4 : 0.3),
      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
      fontWeight: FontWeight.w700,
    );

    return _buildHighlightedText(
      text: result.title,
      query: searchQuery,
      baseStyle: baseStyle,
      highlightStyle: highlightStyle,
      maxLines: 1,
    );
  }

  Widget _buildSubtitle(ThemeData theme, ColorScheme colorScheme, bool isDark) {
    if (result.subtitle == null || result.subtitle!.isEmpty) {
      return const SizedBox.shrink();
    }

    final baseStyle =
        theme.textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontSize: 12.5,
          height: 1.25,
        ) ??
        const TextStyle(fontSize: 12.5);

    final highlightStyle = baseStyle.copyWith(
      backgroundColor: const Color(
        0xFFF59E0B,
      ).withValues(alpha: isDark ? 0.4 : 0.3),
      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
      fontWeight: FontWeight.w700,
    );

    return _buildHighlightedText(
      text: result.subtitle!,
      query: searchQuery,
      baseStyle: baseStyle,
      highlightStyle: highlightStyle,
      maxLines: result.type == SearchResultType.message ? 2 : 1,
    );
  }

  Widget _buildHighlightedText({
    required String text,
    required String? query,
    required TextStyle baseStyle,
    required TextStyle highlightStyle,
    int? maxLines,
  }) {
    if (query == null || query.trim().isEmpty) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    final trimmedQuery = query.trim().toLowerCase();
    final lowerText = text.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;

    while (true) {
      final index = lowerText.indexOf(trimmedQuery, start);
      if (index == -1) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start), style: baseStyle));
        }
        break;
      }

      if (index > start) {
        spans.add(
          TextSpan(text: text.substring(start, index), style: baseStyle),
        );
      }

      spans.add(
        TextSpan(
          text: text.substring(index, index + trimmedQuery.length),
          style: highlightStyle,
        ),
      );

      start = index + trimmedQuery.length;
    }

    return RichText(
      text: TextSpan(children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildTrailing(ThemeData theme, ColorScheme colorScheme) {
    String badgeLabel;
    Color badgeColor;

    switch (result.type) {
      case SearchResultType.message:
        badgeLabel = 'Message';
        badgeColor = colorScheme.primary;
        break;
      case SearchResultType.media:
        badgeLabel = 'Media';
        badgeColor = const Color(0xFFEC4899);
        break;
      case SearchResultType.file:
        badgeLabel = 'File';
        badgeColor = const Color(0xFF6366F1);
        break;
      case SearchResultType.link:
        badgeLabel = 'Link';
        badgeColor = const Color(0xFF06B6D4);
        break;
      case SearchResultType.contact:
        badgeLabel = 'Contact';
        badgeColor = const Color(0xFF10B981);
        break;
      default:
        badgeLabel = 'Chat';
        badgeColor = colorScheme.secondary;
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          ChatDateUtils.formatChatListTimeCompact(result.timestamp),
          style: theme.textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: badgeColor.withValues(alpha: 0.3),
              width: 0.8,
            ),
          ),
          child: Text(
            badgeLabel,
            style: TextStyle(
              color: badgeColor,
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
