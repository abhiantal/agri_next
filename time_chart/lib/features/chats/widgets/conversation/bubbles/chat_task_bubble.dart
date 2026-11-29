// ============================================================
// FILE: lib/features/chats/widgets/shared_content/bubbles/chat_task_bubble.dart
// PURPOSE: Message bubble for tasks created directly in chat
// STYLE: Premium task day_feedback_card with status and due date
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart';
import '../components/message_status_ticks.dart' as ticks;
import 'message_bubble_base.dart';
import '../../../utils/chat_text_utils.dart';
import '../../../providers/chat_ui_provider.dart';

class ChatTaskBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const ChatTaskBubble({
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
    final snapshot = message.metadata;
    final title = snapshot['title'] ?? 'Task';
    final description = snapshot['description'] ?? '';
    final dueDateStr = snapshot['due_date'] as String?;
    final status = snapshot['status'] ?? 'pending';

    final categoryId = snapshot['category_id'] as String?;
    final categoryName = snapshot['category_name'] as String?;
    final categoryIcon = snapshot['category_icon'] as String?;
    final subType = snapshot['sub_type'] as String?;

    DateTime? dueDate;
    if (dueDateStr != null) {
      dueDate = DateTime.tryParse(dueDateStr)?.toLocal();
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final uiProvider = context.watch<ChatUIProvider>();
    final chatId = message.chatId;
    final outgoingColor = uiProvider.getOutgoingColor(isDark, chatId: chatId);
    final incomingColor = uiProvider.getIncomingColor(isDark, chatId: chatId);
    final outgoingTextColor = uiProvider.getOutgoingTextColor(
      isDark,
      chatId: chatId,
    );
    final incomingTextColor = uiProvider.getIncomingTextColor(
      isDark,
      chatId: chatId,
    );
    final metaColor = isMe
        ? uiProvider.getOutgoingMetaColor(isDark, chatId: chatId)
        : uiProvider.getIncomingMetaColor(isDark, chatId: chatId);
    final themeData = uiProvider.getThemeData(chatId: chatId);
    final themeAccent =
        (themeData['accentColor'] as Color?) ??
        (isDark
            ? themeData['color'] as Color
            : themeData['lightColor'] as Color);

    final baseBg = isMe ? outgoingColor : incomingColor;
    final bgGradient = LinearGradient(
      colors: [
        baseBg.withValues(alpha: isDark ? 0.88 : 0.93),
        (Color.lerp(
                  baseBg,
                  isDark ? Colors.black : Colors.white,
                  isMe ? 0.12 : 0.08,
                ) ??
                baseBg)
            .withValues(alpha: isDark ? 0.80 : 0.88),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final primaryTextColor = isMe ? outgoingTextColor : incomingTextColor;
    final secondaryTextColor = primaryTextColor.withValues(alpha: 0.75);
    final cardBorderColor = isMe
        ? primaryTextColor.withValues(alpha: 0.16)
        : (isDark
              ? themeAccent.withValues(alpha: 0.28)
              : themeAccent.withValues(alpha: 0.2));

    return MessageBubbleBase(
      message: message,
      isMe: isMe,
      onLongPress: onLongPress,
      onDoubleTap: onDoubleTap,
      showName: false,
      showAvatar: showAvatar,
      showTime: false,
      showStatus: false,
      senderName: senderName,
      senderAvatar: senderAvatar,
      padding: EdgeInsets.zero,
      sentColor: Colors.transparent,
      receivedColor: Colors.transparent,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cardBorderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: themeAccent.withValues(alpha: isDark ? 0.12 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── SENDER NAME (Inside Card for Groups/Communities) ──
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
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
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

              // Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: themeAccent.withValues(alpha: isMe ? 0.15 : 0.08),
                  border: Border(
                    bottom: BorderSide(
                      color: themeAccent.withValues(alpha: isMe ? 0.2 : 0.12),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: themeAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.assignment_rounded,
                        color: isMe ? primaryTextColor : themeAccent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NEW TASK',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: isMe ? primaryTextColor : themeAccent,
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            status.toString().toUpperCase(),
                            style: TextStyle(
                              color: secondaryTextColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Body
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ChatTextUtils.cleanMentions(title),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: primaryTextColor,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        ChatTextUtils.cleanMentions(description),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondaryTextColor,
                          height: 1.3,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (categoryName != null && categoryName.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: themeAccent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: themeAccent.withValues(alpha: 0.28),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              categoryIcon ?? '📁',
                              style: const TextStyle(fontSize: 12),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                subType != null && subType.isNotEmpty
                                    ? '$categoryName • $subType'
                                    : categoryName,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isMe ? primaryTextColor : themeAccent,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Opacity(
                  opacity: 0.15,
                  child: Divider(
                    height: 1,
                    color: isMe ? primaryTextColor : themeAccent,
                  ),
                ),
              ),

              // Footer
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.event_rounded,
                            size: 14,
                            color: secondaryTextColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              dueDate != null
                                  ? DateFormat(
                                      'MMM dd, hh:mm a',
                                    ).format(dueDate)
                                  : 'No due date',
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: secondaryTextColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          AddEditDayTaskScreen.showCreateTask(
                            context,
                            initialTitle: title,
                            initialDescription: description,
                            initialDate: dueDate,
                            initialStartTime: dueDate != null
                                ? TimeOfDay(
                                    hour: (dueDate.hour - 1).clamp(0, 23),
                                    minute: dueDate.minute,
                                  )
                                : null,
                            initialEndTime: dueDate != null
                                ? TimeOfDay(
                                    hour: dueDate.hour,
                                    minute: dueDate.minute,
                                  )
                                : null,
                            initialCategoryId: categoryId,
                            initialCategoryName: categoryName,
                            initialSubType: subType,
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: themeAccent.withValues(
                              alpha: isMe ? 0.25 : 0.9,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: themeAccent.withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_task_rounded,
                                size: 13,
                                color: isMe
                                    ? primaryTextColor
                                    : theme.colorScheme.onPrimary,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Add to Tasks',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isMe
                                        ? primaryTextColor
                                        : theme.colorScheme.onPrimary,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Embedded Message Timestamp & Status Ticks inside bubble
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (message.isPinned)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.push_pin_rounded,
                          size: 11,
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
                            color: metaColor.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    Text(
                      DateFormat('hh:mm a').format(message.sentAt.toLocal()),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: metaColor,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 3),
                      ticks.MessageStatusTicks(
                        status: _mapMessageStatus(message.status),
                        size: 12,
                        color: metaColor,
                        readColor: themeAccent,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ticks.MessageStatus _mapMessageStatus(dynamic chatMessageStatus) {
    if (chatMessageStatus == null) return ticks.MessageStatus.sent;
    final name = chatMessageStatus.toString().split('.').last.toLowerCase();
    switch (name) {
      case 'sending':
        return ticks.MessageStatus.sending;
      case 'sent':
        return ticks.MessageStatus.sent;
      case 'delivered':
        return ticks.MessageStatus.delivered;
      case 'read':
        return ticks.MessageStatus.read;
      case 'failed':
        return ticks.MessageStatus.failed;
      default:
        return ticks.MessageStatus.sent;
    }
  }

  Color _getSenderColor(String name) {
    final colors = [
      const Color(0xFF1F6FEB),
      const Color(0xFFD97706),
      const Color(0xFF7C3AED),
      const Color(0xFF0D9488),
      const Color(0xFFDB2777),
      const Color(0xFF4F46E5),
      const Color(0xFF0891B2),
      const Color(0xFF16A34A),
    ];
    return colors[name.hashCode.abs() % colors.length];
  }
}
