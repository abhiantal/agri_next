// ============================================================
// FILE: lib/features/chats/widgets/conversation/components/message_actions_sheet.dart
// PURPOSE: WhatsApp-style bottom sheet for chat message actions with glassmorphic reaction bar
// ============================================================

import 'dart:ui';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/features/chats/services/chat_ai_service.dart';
import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_message_provider.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../shared_content/chat_picker_sheet.dart';
import '../../../screens/moderation/report_user_screen.dart';
import '../../input/poll_creation_sheet.dart';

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
    final currentUid = provider.currentUserId ?? Supabase.instance.client.auth.currentUser?.id;
    final otherUid = activeChat?.resolvedOtherUserId;
    final bool isMe;
    if (activeChat?.isOneOnOne == true && otherUid != null && otherUid.isNotEmpty) {
      isMe = message.senderId != otherUid;
    } else if (currentUid != null && currentUid.isNotEmpty && message.senderId.isNotEmpty) {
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
                  // Handle
                  const SizedBox(height: 12),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),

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
                              : colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? Colors.white10
                                : colorScheme.outlineVariant
                                    .withValues(alpha: 0.4),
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
                          colors: [
                            colorScheme.primary,
                            colorScheme.tertiary,
                          ],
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
                            showModalBottomSheet(
                              context: context,
                              backgroundColor: Colors.transparent,
                              isScrollControlled: true,
                              builder: (ctx) => PollCreationSheet(
                                chatId: message.chatId,
                                editMessage: message,
                              ),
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
                      title: message.isStarred ? 'Unstar Message' : 'Star Message',
                      onTap: () async {
                        final willStar = !message.isStarred;
                        Navigator.pop(context);
                        await provider.toggleStarMessage(message.id, willStar);
                        AppSnackbar.info(
                          title: willStar ? 'Message Starred' : 'Message Unstarred',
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
                          title: willPin ? 'Message Pinned' : 'Message Unpinned',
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
                                userName: message.metadata['sender_name']?.toString() ??
                                    message.metadata['sender_display_name']?.toString(),
                                userAvatar: message.metadata['sender_avatar']?.toString() ??
                                    message.metadata['sender_profile_url']?.toString(),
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
                                userName: message.metadata['sender_name']?.toString() ??
                                    message.metadata['sender_display_name']?.toString(),
                                userAvatar: message.metadata['sender_avatar']?.toString() ??
                                    message.metadata['sender_profile_url']?.toString(),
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
            color: isDark
                ? const Color(0xE6242B33)
                : const Color(0xE6FFFFFF),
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
                        style: TextStyle(
                          fontSize: isReacted ? 26 : 24,
                        ),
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final bottomPadding = MediaQuery.of(ctx).padding.bottom;
        return Container(
          height: 340 + bottomPadding,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            bottom: true,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(16)),
                    child: EmojiPicker(
                      onEmojiSelected: (_, emoji) {
                        HapticFeedback.lightImpact();
                        Navigator.pop(ctx);
                        provider.toggleReaction(message.id, emoji.emoji);
                      },
                      config: Config(
                        height: 280,
                        checkPlatformCompatibility: true,
                        emojiViewConfig: EmojiViewConfig(
                          backgroundColor: isDark
                              ? const Color(0xFF1E1E1E)
                              : colorScheme.surface,
                          columns: 7,
                          emojiSizeMax: 28,
                          noRecents: Text(
                            'No recent emojis',
                            style: TextStyle(
                              fontSize: 14,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                        ),
                        categoryViewConfig: CategoryViewConfig(
                          initCategory: Category.SMILEYS,
                          backgroundColor: isDark
                              ? const Color(0xFF252525)
                              : colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                          iconColor: isDark ? Colors.white54 : Colors.black45,
                          iconColorSelected: colorScheme.primary,
                          indicatorColor: colorScheme.primary,
                        ),
                        bottomActionBarConfig: const BottomActionBarConfig(
                          enabled: false,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AiSummarySheet(
        message: message,
        communityName: provider.activeChat?.name,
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

// ============================================================
// FUTURISTIC AI SUMMARY SHEET
// ============================================================

class _AiSummarySheet extends StatefulWidget {
  final ChatMessageModel message;
  final String? communityName;

  const _AiSummarySheet({required this.message, this.communityName});

  @override
  State<_AiSummarySheet> createState() => _AiSummarySheetState();
}

class _AiSummarySheetState extends State<_AiSummarySheet> {
  bool _isLoading = true;
  Map<String, dynamic>? _summaryData;

  @override
  void initState() {
    super.initState();
    _fetchSummary();
  }

  Future<void> _fetchSummary() async {
    final text = widget.message.textContent ?? '';
    final result = await ChatAIService().summarizeThread(
      messageTexts: [text],
      communityName: widget.communityName,
    );
    if (mounted) {
      setState(() {
        _summaryData = result;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: isDark ? Colors.black : theme.scaffoldBackgroundColor,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    // Drag Handle
                    SliverToBoxAdapter(
                      child: Center(
                        child: Container(
                          margin: const EdgeInsets.only(top: 12, bottom: 4),
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),

                    // App Bar - Matching Task & Poll Sheets
                    const SliverAppBar(
                      title: Text('AI Cyber Synthesis'),
                      centerTitle: true,
                      pinned: true,
                      automaticallyImplyLeading: false,
                    ),

                    if (_isLoading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: FuturisticLoadingIndicator(),
                        ),
                      )
                    else if (_summaryData == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'Failed to generate synthesis.',
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            // Executive Summary Section
                            _buildSectionTitle(
                              'Executive Summary',
                              isDark: isDark,
                              theme: theme,
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white10
                                      : Colors.black12,
                                ),
                              ),
                              child: Text(
                                _summaryData!['summary'] ??
                                    'No summary available.',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.45,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),

                            // Key Takeaways Section
                            if (_summaryData!['keyPoints'] != null &&
                                (_summaryData!['keyPoints'] as List).isNotEmpty) ...[
                              const SizedBox(height: 20),
                              _buildSectionTitle(
                                'Key Takeaways',
                                isDark: isDark,
                                theme: theme,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.black12,
                                  ),
                                ),
                                child: Column(
                                  children: (_summaryData!['keyPoints'] as List)
                                      .map<Widget>((point) => Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Icon(
                                                  Icons.auto_awesome_rounded,
                                                  size: 16,
                                                  color: colorScheme.primary,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    point.toString(),
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      height: 1.35,
                                                      color: isDark
                                                          ? Colors.white70
                                                          : Colors.black87,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ),
                            ],

                            // Action Points Section
                            if (_summaryData!['actionItems'] != null &&
                                (_summaryData!['actionItems'] as List).isNotEmpty) ...[
                              const SizedBox(height: 20),
                              _buildSectionTitle(
                                'Action Points',
                                isDark: isDark,
                                theme: theme,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.black12,
                                  ),
                                ),
                                child: Column(
                                  children: (_summaryData!['actionItems'] as List)
                                      .map<Widget>((point) => Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Icon(
                                                  Icons.check_circle_outline_rounded,
                                                  size: 16,
                                                  color: Colors.greenAccent,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    point.toString(),
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      height: 1.35,
                                                      color: isDark
                                                          ? Colors.white70
                                                          : Colors.black87,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ),
                            ],

                            const SizedBox(height: 28),

                            // Footer Buttons
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        Clipboard.setData(
                                          ClipboardData(
                                            text: _summaryData!['summary'] ?? '',
                                          ),
                                        );
                                        AppSnackbar.info(
                                          title: 'Brief copied to clipboard',
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Copy Brief',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: isDark
                                            ? Colors.white
                                            : colorScheme.primary,
                                        side: BorderSide(
                                          color: isDark
                                              ? Colors.white24
                                              : Colors.black12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context),
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            colorScheme.primary,
                                        foregroundColor:
                                            colorScheme.onPrimary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: const Text(
                                        'Close',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                          ]),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionTitle(
    String title, {
    required bool isDark,
    required ThemeData theme,
  }) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.bold,
        color: isDark ? Colors.white70 : theme.colorScheme.primary,
        letterSpacing: 0.2,
      ),
    );
  }
}
