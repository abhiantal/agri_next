// ============================================================
// MORE OPTIONS BOTTOM SHEET
// Colors sourced entirely from theme.colorScheme — no hard-coded values.
// Standardized separated header container theme.
// ============================================================

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

import '../../../../widgets/feature_info_widgets.dart';
import '../model/chat_model.dart';
import '../screens/moderation/blocked_chats_screen.dart';

// ============================================================
// MORE OPTIONS BOTTOM SHEET — Hub 3-Dots Menu
// ============================================================
class MoreOptionsSheet extends StatelessWidget {
  const MoreOptionsSheet({super.key, required this.colorScheme, required this.theme});
  final ColorScheme colorScheme;
  final ThemeData theme;

  static Future<void> show(
    BuildContext context, {
    required ColorScheme colorScheme,
    required ThemeData theme,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => MoreOptionsSheet(colorScheme: colorScheme, theme: theme),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = <_OptionData>[
      _OptionData(
        icon: Icons.security_rounded,
        iconColor: colorScheme.error,
        title: 'Secret Chat Vault',
        subtitle: 'Biometric lock, anti-screenshot & self-destruct',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('secretVaultScreen');
        },
      ),
      _OptionData(
        icon: Icons.campaign_rounded,
        iconColor: colorScheme.primary,
        title: 'New Broadcast Channel',
        subtitle: '1-to-many announcement hubs for squads & creators',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('createBroadcastChannelScreen');
        },
      ),
      _OptionData(
        icon: Icons.surround_sound_rounded,
        iconColor: colorScheme.secondary,
        title: 'Spatial Mesh Group Call',
        subtitle: '3D audio mesh up to 32 participants with co-tasking',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('groupCallScreen');
        },
      ),
      _OptionData(
        icon: Icons.auto_awesome_rounded,
        iconColor: colorScheme.primary,
        title: 'NOVA AI Chat (Unlimited)',
        subtitle: 'Zero-API local intelligence & MemPalace memory',
        onTap: () {
          Navigator.pop(context);
          context.push('/aiChat');
        },
      ),
      _OptionData(
        icon: Icons.help_outline_rounded,
        iconColor: colorScheme.primary,
        title: 'About Communities',
        subtitle: 'Learn about elite community features',
        onTap: () {
          Navigator.pop(context);
          FeatureInfoCard.showEliteDialog(context, EliteFeatures.community);
        },
      ),
      _OptionData(
        icon: Icons.mark_chat_read_rounded,
        iconColor: colorScheme.tertiary,
        title: 'Mark all as read',
        subtitle: 'Clear all unread messages',
        onTap: () => Navigator.pop(context),
      ),
      _OptionData(
        icon: Icons.archive_rounded,
        iconColor: colorScheme.secondary,
        title: 'Archived Chats',
        subtitle: 'View archived conversations',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('archivedChatsScreen');
        },
      ),
      _OptionData(
        icon: Icons.star_rounded,
        iconColor: colorScheme.tertiary,
        title: 'Starred Messages',
        subtitle: 'View important saved messages',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('starredMessagesScreen');
        },
      ),
      _OptionData(
        icon: Icons.qr_code_scanner_rounded,
        iconColor: colorScheme.secondary,
        title: 'Scan QR Code',
        subtitle: 'Join a group or community via QR',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('qrScannerScreen');
        },
      ),
      _OptionData(
        icon: Icons.explore_rounded,
        iconColor: colorScheme.primary,
        title: 'Discover Communities',
        subtitle: 'Connect with like-minded people',
        onTap: () {
          Navigator.pop(context);
          context.pushNamed('discoverCommunitiesScreen');
        },
      ),
      _OptionData(
        icon: Icons.block_rounded,
        iconColor: colorScheme.error,
        title: 'Blocked List',
        subtitle: 'Manage blocked users, groups & communities',
        onTap: () {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const BlockedChatsScreen()),
          );
        },
      ),
    ];

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.4,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: CustomScrollView(
                controller: scrollController,
                slivers: [
                  // ── Standard Header ──
                  StandardBottomSheetHeader.sliver(
                    title: 'Chat Hub Options',
                    subtitle: 'Settings, features & navigation',
                    icon: Icons.tune_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // ── Item cards ──
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final item = items[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _OptionCard(
                              data: item,
                              colorScheme: colorScheme,
                              theme: theme,
                            ),
                          );
                        },
                        childCount: items.length,
                      ),
                    ),
                  ),

                  // ── Bottom safe area ──
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: MediaQuery.of(context).padding.bottom + 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Data model for an option ──
class _OptionData {
  const _OptionData({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

// ── Option card — all colors from colorScheme ──
class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.data,
    required this.colorScheme,
    required this.theme,
  });
  final _OptionData data;
  final ColorScheme colorScheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: data.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            // Icon box
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: data.iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(data.icon, color: data.iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            // Text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            // Chevron
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// CHAT CONTEXT OPTIONS BOTTOM SHEET (Long-press on Chat)
// ============================================================
class ChatOptionsSheet extends StatelessWidget {
  const ChatOptionsSheet({
    super.key,
    required this.chat,
    required this.deleteLabel,
    required this.onPin,
    required this.onArchive,
    required this.onDelete,
    this.onMarkRead,
    this.onBlock,
  });

  final ChatModel chat;
  final String deleteLabel;
  final VoidCallback onPin;
  final VoidCallback onArchive;
  final VoidCallback onDelete;
  final VoidCallback? onMarkRead;
  final VoidCallback? onBlock;

  static Future<void> show(
    BuildContext context, {
    required ChatModel chat,
    required String deleteLabel,
    required VoidCallback onPin,
    required VoidCallback onArchive,
    required VoidCallback onDelete,
    VoidCallback? onMarkRead,
    VoidCallback? onBlock,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChatOptionsSheet(
        chat: chat,
        deleteLabel: deleteLabel,
        onPin: onPin,
        onArchive: onArchive,
        onDelete: onDelete,
        onMarkRead: onMarkRead,
        onBlock: onBlock,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final items = <_OptionData>[
      _OptionData(
        icon: chat.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
        iconColor: chat.isPinned ? Colors.amber : colorScheme.primary,
        title: chat.isPinned ? 'Unpin Chat' : 'Pin Chat',
        subtitle: chat.isPinned
            ? 'Remove this conversation from top'
            : 'Keep this conversation pinned at top',
        onTap: () {
          Navigator.pop(context);
          onPin();
        },
      ),
      if (onMarkRead != null)
        _OptionData(
          icon: chat.unreadCount > 0
              ? Icons.mark_chat_read_rounded
              : Icons.mark_chat_unread_rounded,
          iconColor: colorScheme.tertiary,
          title: chat.unreadCount > 0 ? 'Mark as Read' : 'Mark as Unread',
          subtitle: chat.unreadCount > 0
              ? 'Clear unread message badge'
              : 'Mark conversation as unread',
          onTap: () {
            Navigator.pop(context);
            onMarkRead!();
          },
        ),
      _OptionData(
        icon: chat.isArchived ? Icons.unarchive_rounded : Icons.archive_rounded,
        iconColor: colorScheme.secondary,
        title: chat.isArchived ? 'Unarchive Chat' : 'Archive Chat',
        subtitle: chat.isArchived
            ? 'Restore conversation to main list'
            : 'Move conversation to archived list',
        onTap: () {
          Navigator.pop(context);
          onArchive();
        },
      ),
      if (onBlock != null)
        _OptionData(
          icon: Icons.block_rounded,
          iconColor: colorScheme.error,
          title:
              'Block ${chat.isCommunity ? 'Community' : (chat.isGroup ? 'Group' : 'User')}',
          subtitle:
              'Block and leave this ${chat.isCommunity ? 'community' : (chat.isGroup ? 'group' : 'conversation')}',
          onTap: () {
            Navigator.pop(context);
            onBlock!();
          },
        ),
      _OptionData(
        icon: Icons.delete_outline_rounded,
        iconColor: colorScheme.error,
        title: deleteLabel,
        subtitle: deleteLabel.toLowerCase().contains('delete')
            ? 'Permanently delete chat and messages'
            : 'Leave this conversation',
        onTap: () {
          Navigator.pop(context);
          onDelete();
        },
      ),
    ];

    return DraggableScrollableSheet(
      initialChildSize: 0.52,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: CustomScrollView(
                controller: scrollController,
                slivers: [
                  // ── Standard Header ──
                  StandardBottomSheetHeader.sliver(
                    title: chat.displayName.isNotEmpty
                        ? chat.displayName
                        : 'Chat Options',
                    subtitle: 'Manage conversation and privacy',
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                    ),
                    onClose: () => Navigator.pop(context),
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // ── Item cards ──
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final item = items[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _OptionCard(
                              data: item,
                              colorScheme: colorScheme,
                              theme: theme,
                            ),
                          );
                        },
                        childCount: items.length,
                      ),
                    ),
                  ),

                  // ── Bottom safe area ──
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: MediaQuery.of(context).padding.bottom + 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
