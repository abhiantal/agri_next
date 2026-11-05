// ============================================================
// FILE: lib/features/chats/widgets/conversation/components/message_actions_sheet.dart
// PURPOSE: WhatsApp-style bottom sheet for chat message actions with glassmorphic reaction bar
// ============================================================

import 'dart:ui';
import 'package:time_chart/features/chats/bottom_sheets/emoji_reaction_picker_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../model/chat_message_model.dart';
import '../providers/chat_message_provider.dart';
import '../../../widgets/app_snackbar.dart';
import 'chat_picker_bottom_sheet.dart';
import '../screens/moderation/report_user_screen.dart';
import 'poll_creation_bottom_sheet.dart';
import 'task_creation_bottom_sheet.dart';
import '../../../widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/chats/bottom_sheets/ai_summary_bottom_sheet.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart';

class MessageActionsSheet extends StatelessWidget {
  final ChatMessageModel message;

  const MessageActionsSheet({super.key, required this.message});

  static const List<String> _quickEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final provider = context.read<ChatMessageProvider>();
    final activeChat = provider.activeChat;
    final currentUid =
        provider.currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    final otherUid = activeChat?.resolvedOtherUserId;
    final bool isMe;
    if (activeChat?.isOneOnOne == true &&
        otherUid != null &&
        otherUid.isNotEmpty) {
      isMe = message.senderId != otherUid;
    } else if (currentUid != null &&
        currentUid.isNotEmpty &&
        message.senderId.isNotEmpty) {
      isMe = message.senderId == currentUid;
    } else {
      isMe = message.isMine;
    }
    final isAdmin = provider.myMembership?.role.isAdmin == true;
    final isCommunity = activeChat?.isCommunity == true;

    final userReactions = currentUid != null
        ? message.reactions.userIds.entries
              .where((e) => e.value.contains(currentUid))
              .map((e) => e.key)
              .toList()
        : <String>[];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── TOP GLASS REACTION BAR ──
            if (!message.isDeleted) ...[
              _buildGlassReactionBar(
                context,
                isDark: isDark,
                colorScheme: colorScheme,
                userReactions: userReactions,
                provider: provider,
              ),
              const SizedBox(height: 12),
            ],

            // ── MAIN ACTIONS SHEET ──
            Material(
              color: isDark ? const Color(0xFF1E1E1E) : colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              elevation: 8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StandardBottomSheetHeader(
                    title: 'Message Options',
                    icon: Icons.chat_bubble_outline_rounded,
                    showDragHandle: true,
                    showCloseButton: true,
                    onClose: () => Navigator.pop(context),
                  ),

                  // Message Preview
                  if (message.textContent != null &&
                      message.textContent!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : colorScheme.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? Colors.white10
                                : colorScheme.outlineVariant.withValues(
                                    alpha: 0.4,
                                  ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.format_quote_rounded,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                message.textContent!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? Colors.white70
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),

                  // Actions List
                  if (!message.isDeleted) ...[
                    // ── AI CYBER SUMMARY (Community Only) ──
                    if (isCommunity &&
                        message.sharedContentType == null &&
                        message.textContent != null &&
                        message.textContent!.length > 10)
                      _buildSpecialActionItem(
                        context,
                        icon: Icons.auto_awesome_rounded,
                        title: 'AI Cyber Summary',
                        subtitle: 'Get key insights and action points',
                        gradient: LinearGradient(
                          colors: [colorScheme.primary, colorScheme.tertiary],
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _showAiSummaryModal(context, message, provider);
                        },
                      ),

                    // ── COMMUNITY RESONATE & BOOST ──
                    if (isCommunity)
                      _buildActionItem(
                        context,
                        icon: Icons.bolt_rounded,
                        iconColor: Colors.amber,
                        title: 'Resonate & Boost',
                        onTap: () async {
                          HapticFeedback.heavyImpact();
                          Navigator.pop(context);
                          await provider.toggleReaction(message.id, '⚡');
                          AppSnackbar.success(
                            'Resonance Boost Sent!',
                            description:
                                'You gave this community message a +1 Karma boost.',
                          );
                        },
                      ),

                    _buildActionItem(
                      context,
                      icon: Icons.reply_rounded,
                      title: 'Reply',
                      onTap: () {
                        provider.setReply(message);
                        Navigator.pop(context);
                      },
                    ),

                    if (message.textContent != null &&
                        message.textContent!.isNotEmpty)
                      _buildActionItem(
                        context,
                        icon: Icons.copy_rounded,
                        title: 'Copy Text',
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: message.textContent ?? ''),
                          );
                          Navigator.pop(context);
                          AppSnackbar.info(title: 'Copied to clipboard');
                        },
                      ),

                    _buildActionItem(
                      context,
                      icon: Icons.forward_rounded,
                      title: 'Forward',
                      onTap: () async {
                        final chatIds = await showChatPicker(
                          context,
                          title: 'Forward to...',
                          multiSelect: true,
                        );
                        if (chatIds != null && chatIds.isNotEmpty) {
                          for (var chatId in chatIds) {
                            await provider.forwardMessage(
                              messageId: message.id,
                              toChatId: chatId,
                            );
                          }
                          if (context.mounted) {
                            AppSnackbar.success(
                              'Forwarded successfully',
                              description:
                                  'Forwarded to ${chatIds.length} chats',
                            );
                          }
                        }
                        if (context.mounted) Navigator.pop(context);
                      },
                    ),

                    // ── ADD TO DAY TASKS (For Chat Tasks) ──
                    if (message.sharedContentType == SharedContentType.chatTask)
                      _buildActionItem(
                        context,
                        icon: Icons.add_task_rounded,
                        iconColor: const Color(0xFF00A884),
                        title: 'Add to Day Tasks',
                        onTap: () {
                          Navigator.pop(context);
                          final snapshot = message.metadata;
                          final title =
                              (snapshot['title'] as String?)?.isNotEmpty == true
                              ? snapshot['title'] as String
                              : (message.textContent ?? 'Task');
                          final description =
                              snapshot['description'] as String? ?? '';
                          final dueDateStr = snapshot['due_date'] as String?;
                          DateTime? dueDate;
                          if (dueDateStr != null) {
                            dueDate = DateTime.tryParse(dueDateStr)?.toLocal();
                          }
                          final categoryId = snapshot['category_id'] as String?;
                          final categoryName =
                              snapshot['category_name'] as String?;
                          final subType = snapshot['sub_type'] as String?;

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
                      ),

                    // ── EDIT ACTION (For Own Messages) ──
                    if (isMe) ...[
                      if (message.sharedContentType ==
                          SharedContentType.chatPoll)
                        _buildActionItem(
                          context,
                          icon: Icons.edit_rounded,
                          title: 'Edit Poll',
                          onTap: () {
                            Navigator.pop(context);
                            PollCreationSheet.show(
                              context: context,
                              chatId: message.chatId,
                              editMessage: message,
                            );
                          },
                        )
                      else if (message.sharedContentType ==
                          SharedContentType.chatTask)
                        _buildActionItem(
                          context,
                          icon: Icons.edit_rounded,
                          title: 'Edit Task',
                          onTap: () {
                            Navigator.pop(context);
                            TaskCreationSheet.show(
                              context: context,
                              chatId: message.chatId,
                              editMessage: message,
                            );
                          },
                        )
                      else if (message.type == ChatMessageType.text ||
                          (message.hasText &&
                              message.sharedContentType == null))
                        _buildActionItem(
                          context,
                          icon: Icons.edit_rounded,
                          title: 'Edit',
                          onTap: () {
                            provider.setEdit(message);
                            Navigator.pop(context);
                          },
                        ),
                    ],

                    // ── STAR / UNSTAR ACTION ──
                    _buildActionItem(
                      context,
                      icon: message.isStarred
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      iconColor: message.isStarred ? Colors.amber : null,
                      title: message.isStarred
                          ? 'Unstar Message'
                          : 'Star Message',
                      onTap: () async {
                        final willStar = !message.isStarred;
                        Navigator.pop(context);
                        await provider.toggleStarMessage(message.id, willStar);
                        AppSnackbar.info(
                          title: willStar
                              ? 'Message Starred'
                              : 'Message Unstarred',
                        );
                      },
                    ),

                    // ── PIN ACTION ──
                    _buildActionItem(
                      context,
                      icon: message.isPinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      title: message.isPinned
                          ? 'Unpin'
                          : (isAdmin ? 'Pin & Broadcast' : 'Pin'),
                      onTap: () async {
                        final willPin = !message.isPinned;
                        Navigator.pop(context);
                        await provider.togglePinMessage(message.id, willPin);
                        AppSnackbar.info(
                          title: willPin
                              ? 'Message Pinned'
                              : 'Message Unpinned',
                        );
                      },
                    ),

                    if (!isMe) ...[
                      _buildActionItem(
                        context,
                        icon: Icons.flag_outlined,
                        iconColor: colorScheme.error,
                        title: 'Report Message',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReportUserScreen(
                                userId: message.senderId,
                                userName:
                                    message.metadata['sender_name']
                                        ?.toString() ??
                                    message.metadata['sender_display_name']
                                        ?.toString(),
                                userAvatar:
                                    message.metadata['sender_avatar']
                                        ?.toString() ??
                                    message.metadata['sender_profile_url']
                                        ?.toString(),
                                chatId: provider.activeChat?.id,
                                reportedContent: message.textContent,
                                messageId: message.id,
                                reportType: 'message',
                              ),
                            ),
                          );
                        },
                      ),
                      _buildActionItem(
                        context,
                        icon: Icons.person_off_outlined,
                        iconColor: colorScheme.error,
                        title: 'Report User',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReportUserScreen(
                                userId: message.senderId,
                                userName:
                                    message.metadata['sender_name']
                                        ?.toString() ??
                                    message.metadata['sender_display_name']
                                        ?.toString(),
                                userAvatar:
                                    message.metadata['sender_avatar']
                                        ?.toString() ??
                                    message.metadata['sender_profile_url']
                                        ?.toString(),
                                chatId: provider.activeChat?.id,
                                reportType: 'user',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],

                  const Divider(indent: 20, endIndent: 20, height: 16),

                  _buildActionItem(
                    context,
                    icon: Icons.delete_sweep_rounded,
                    title: 'Delete for Me',
                    iconColor: colorScheme.error,
                    onTap: () async {
                      final confirmed = await _showDeleteConfirm(
                        context,
                        'Delete for Me',
                        'This message will be hidden from your chat history.',
                      );
                      if (confirmed == true) {
                        provider.deleteMessageForMe(message.id);
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                  ),

                  if (isMe && !message.isDeleted)
                    _buildActionItem(
                      context,
                      icon: Icons.delete_forever_rounded,
                      title: 'Delete for Everyone',
                      iconColor: colorScheme.error,
                      onTap: () async {
                        final confirmed = await _showDeleteConfirm(
                          context,
                          'Delete for Everyone',
                          'This message will be permanently deleted for all participants.',
                        );
                        if (confirmed == true) {
                          provider.deleteMessageForEveryone(message.id);
                          if (context.mounted) Navigator.pop(context);
                        }
                      },
                    ),

                  const SizedBox(height: 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassReactionBar(
    BuildContext context, {
    required bool isDark,
    required ColorScheme colorScheme,
    required List<String> userReactions,
    required ChatMessageProvider provider,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xE6242B33) : const Color(0xE6FFFFFF),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.08),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ..._quickEmojis.map((emoji) {
                final isReacted = userReactions.contains(emoji);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                      provider.toggleReaction(message.id, emoji);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: isReacted
                            ? colorScheme.primary.withValues(alpha: 0.2)
                            : Colors.transparent,
                        shape: BoxShape.circle,
                        border: isReacted
                            ? Border.all(color: colorScheme.primary, width: 1.5)
                            : null,
                      ),
                      child: Text(
                        emoji,
                        style: TextStyle(fontSize: isReacted ? 26 : 24),
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(width: 4),
              // Plus Button for more emojis
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _showFullEmojiPicker(context, provider);
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFullEmojiPicker(
    BuildContext context,
    ChatMessageProvider provider,
  ) {
    Navigator.pop(context); // Close actions sheet
    EmojiReactionPickerBottomSheet.show(
      context: context,
      onEmojiSelected: (emoji) {
        provider.toggleReaction(message.id, emoji);
      },
    );
  }

  Widget _buildSpecialActionItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Gradient gradient,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.mediumImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colorScheme.primaryContainer.withValues(alpha: 0.3),
                  colorScheme.tertiaryContainer.withValues(alpha: 0.2),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => gradient.createShader(bounds),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark
                              ? Colors.white60
                              : colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: colorScheme.primary.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final defaultColor = isDark ? Colors.white : theme.colorScheme.onSurface;

    return ListTile(
      leading: Icon(icon, color: iconColor ?? defaultColor, size: 22),
      title: Text(
        title,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: iconColor ?? defaultColor,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
      visualDensity: VisualDensity.compact,
    );
  }

  Future<bool?> _showDeleteConfirm(
    BuildContext context,
    String title,
    String content,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showAiSummaryModal(
    BuildContext context,
    ChatMessageModel message,
    ChatMessageProvider provider,
  ) {
    AiSummaryBottomSheet.show(
      context,
      message: message,
      communityName: provider.activeChat?.name,
    );
  }

  static void show(BuildContext context, ChatMessageModel message) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => MessageActionsSheet(message: message),
    );
  }
}
