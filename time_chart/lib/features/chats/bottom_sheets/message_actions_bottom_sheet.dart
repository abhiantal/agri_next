import 'package:intl/intl.dart';
import '../screens/conversation/secret_vault_screen.dart';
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

    final String? messagePreview = (message.textContent != null &&
            message.textContent!.trim().isNotEmpty)
        ? message.textContent!.trim()
        : (message.type == ChatMessageType.image
            ? '📷 Photo message'
            : (message.type == ChatMessageType.audio
                ? '🎵 Audio message'
                : (message.type == ChatMessageType.video
                    ? '🎥 Video message'
                    : null)));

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
                    subtitle: messagePreview,
                    icon: Icons.chat_bubble_outline_rounded,
                    showDragHandle: true,
                    showCloseButton: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),
                  const SizedBox(height: 4),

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

                    // ── SAVE TO SECRET VAULT ACTION ──
                    _buildActionItem(
                      context,
                      icon: Icons.security_rounded,
                      iconColor: const Color(0xFF10B981),
                      title: 'Save to Secret Vault',
                      onTap: () {
                        Navigator.pop(context);
                        _showSaveToVaultModal(context, message, provider);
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

  void _showSaveToVaultModal(
    BuildContext context,
    ChatMessageModel message,
    ChatMessageProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => _SaveToVaultBottomSheet(
        message: message,
        provider: provider,
      ),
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

/// Bottom Sheet modal allowing user to choose 1h, 1d, 7d, 15d, 30d, 6m, 1y, or Never
/// self-destruct presets and save the message with full conversational metadata.
class _SaveToVaultBottomSheet extends StatefulWidget {
  final ChatMessageModel message;
  final ChatMessageProvider provider;

  const _SaveToVaultBottomSheet({
    required this.message,
    required this.provider,
  });

  @override
  State<_SaveToVaultBottomSheet> createState() => _SaveToVaultBottomSheetState();
}

class _SaveToVaultBottomSheetState extends State<_SaveToVaultBottomSheet> {
  VaultTimerPreset _selectedPreset = kSecretVaultTimerPresets[1]; // 1d default
  bool _isSaving = false;

  @override
  Widget build(BuildContext context) {
    final activeChat = widget.provider.activeChat;

    final senderName = widget.message.senderName ??
        widget.message.metadata['sender_name']?.toString() ??
        widget.message.metadata['sender_display_name']?.toString() ??
        (widget.message.isMine ? 'You' : 'Sender');

    final senderAvatar = widget.message.senderAvatar ??
        widget.message.metadata['sender_avatar']?.toString() ??
        widget.message.metadata['sender_profile_url']?.toString();

    final chatType = activeChat?.isCommunity == true
        ? 'Community'
        : (activeChat?.isGroup == true ? 'Group Squad' : 'Direct Chat');

    final chatTitle = activeChat?.name ?? 'Conversation';

    final date = widget.message.createdAt.toLocal();
    final timeStr = DateFormat('hh:mm a').format(date);
    final dateStr = DateFormat('dd MMM yyyy').format(date);
    final dayStr = DateFormat('EEEE').format(date);

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF101317),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: Color(0xFF1E262F), width: 1.2),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.security_rounded,
                  color: Color(0xFF10B981),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Save to Secret Vault',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Biometric protection & self-destruct timer',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Message Preview Box
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sender info & chat badge
                Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.2),
                      backgroundImage: (senderAvatar != null && senderAvatar.isNotEmpty)
                          ? NetworkImage(senderAvatar)
                          : null,
                      child: (senderAvatar == null || senderAvatar.isEmpty)
                          ? Text(
                              senderName.isNotEmpty ? senderName[0].toUpperCase() : '?',
                              style: const TextStyle(
                                color: Color(0xFF10B981),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$senderName • $chatTitle',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        chatType,
                        style: const TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Message Text
                Text(
                  widget.message.textContent ??
                      (widget.message.type == ChatMessageType.image
                          ? '📷 Image Attachment'
                          : widget.message.type == ChatMessageType.audio
                              ? '🎵 Audio Message'
                              : 'Encrypted Message'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 6),

                // Date & Time
                Text(
                  '$timeStr • $dayStr, $dateStr',
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Self-Destruct Timer Presets
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'SELF-DESTRUCT TIMER',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              Text(
                _selectedPreset.fullLabel,
                style: const TextStyle(
                  color: Color(0xFF10B981),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Timer Options Grid
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: kSecretVaultTimerPresets.map((preset) {
              final isSelected = _selectedPreset.label == preset.label;
              return GestureDetector(
                onTap: () {
                  setState(() => _selectedPreset = preset);
                  HapticFeedback.selectionClick();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF10B981).withValues(alpha: 0.18)
                        : const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFF10B981)
                          : const Color(0xFF30363D),
                      width: isSelected ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        preset.isNever
                            ? Icons.all_inclusive_rounded
                            : Icons.timer_outlined,
                        size: 14,
                        color: isSelected
                            ? const Color(0xFF10B981)
                            : Colors.white54,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        preset.label,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.white70,
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 24),

          // Action Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isSaving
                  ? null
                  : () async {
                      setState(() => _isSaving = true);
                      HapticFeedback.mediumImpact();

                      final text = widget.message.textContent ??
                          (widget.message.type == ChatMessageType.image
                              ? '[Photo / Image Attachment]'
                              : widget.message.type == ChatMessageType.audio
                                  ? '[Audio / Voice Note]'
                                  : '[Encrypted Attachment]');

                      final ok = await SecretVaultScreen.saveMessageToVault(
                        text: text,
                        duration: _selectedPreset.duration,
                        isNeverExpire: _selectedPreset.isNever,
                        senderName: senderName,
                        senderAvatar: senderAvatar,
                        chatType: chatType,
                        chatTitle: chatTitle,
                        timeString: timeStr,
                        dateString: dateStr,
                        dayString: dayStr,
                      );

                      if (context.mounted) {
                        Navigator.pop(context);
                        if (ok) {
                          AppSnackbar.success(
                            'Secured in Secret Vault (${_selectedPreset.label} timer)',
                          );
                        } else {
                          AppSnackbar.error(
                            'Failed to save to Secret Vault',
                          );
                        }
                      }
                    },
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.lock_rounded, size: 20),
              label: Text(
                _isSaving
                    ? 'Encrypting...'
                    : 'Lock & Save (${_selectedPreset.label})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

