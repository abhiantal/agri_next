// ============================================================
// FILE: lib/features/chats/widgets/conversation/components/message_reactions_row.dart
// PURPOSE: WhatsApp-style single reaction pill with detailed reactions sheet
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../model/chat_message_model.dart';
import '../../../bottom_sheets/message_reactions_bottom_sheet.dart';

class MessageReactionsRow extends StatelessWidget {
  final MessageReactions reactions;
  final String messageId;
  final bool isMe;

  const MessageReactionsRow({
    super.key,
    required this.reactions,
    required this.messageId,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final reactionsList = reactions.userIds.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    int totalCount = 0;
    for (var entry in reactionsList) {
      totalCount += entry.value.length;
    }

    final topEmojis = reactionsList.take(3).map((e) => e.key).toList();

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        _showReactionDetailsSheet(context, reactions, messageId);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F2C34) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.08),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Emojis grouped together seamlessly without double boxes
            for (var emoji in topEmojis)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Text(
                  emoji,
                  style: const TextStyle(fontSize: 13, height: 1.1),
                ),
              ),
            if (totalCount > 1) ...[
              const SizedBox(width: 3),
              Text(
                '$totalCount',
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black87,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showReactionDetailsSheet(
    BuildContext context,
    MessageReactions reactions,
    String messageId,
  ) {
    MessageReactionsBottomSheet.show(
      context,
      reactions: reactions,
      messageId: messageId,
    );
  }
}
