import '../../../../widgets/feature_info_widgets.dart';
import 'nova_chat_copilot_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import '../providers/chat_message_provider.dart';
import '../model/chat_model.dart';
import '../model/chat_member_model.dart';
import '../widgets/common/user_avatar_cached.dart';
import '../providers/chat_provider.dart';
import 'member_picker_bottom_sheet.dart';
import '../widgets/moderation/admin_chat_exit_handler.dart';
import '../../../../subscription/services/entitlement_guard.dart';

// ============================================================
// CHAT INFO BOTTOM SHEET
// ============================================================
class ChatInfoBottomSheet extends StatelessWidget {
  final String chatId;
  final Function(String replyText)? onSelectReply;

  const ChatInfoBottomSheet({
    super.key,
    required this.chatId,
    this.onSelectReply,
  });

  static Future<String?> show(
    BuildContext context,
    String chatId, {
    Function(String replyText)? onSelectReply,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          ChatInfoBottomSheet(chatId: chatId, onSelectReply: onSelectReply),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Consumer<ChatMessageProvider>(
                builder: (context, provider, _) {
                  final chat = provider.activeChat;
                  if (chat == null) {
                    return const Center(child: FuturisticLoadingIndicator());
                  }

                  final members = provider.members;
                  final myMembership = provider.myMembership;
                  final isAdmin = myMembership?.role.isAdmin ?? false;

                  return Column(
                    children: [
                      // Standard Header
                      StandardBottomSheetHeader(
                        title: chat.displayName,
                        subtitle: _getSubLabel(chat, members, provider),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: UserAvatarCached(
                              imageUrl: chat.isOneOnOne
                                  ? chat.otherUserAvatar
                                  : chat.avatar,
                              name: chat.displayName,
                              size: 38,
                              isGroup: !chat.isOneOnOne,
                            ),
                          ),
                        ),
                        showDragHandle: true,
                        showDivider: true,
                      ),

                      // Scrollable content
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: _buildCards(
                            context,
                            chat,
                            provider,
                            isAdmin,
                            isDark,
                            colorScheme,
                            theme,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Helpers ──────────────────────────────────────────

  String _getSubLabel(
    ChatModel chat,
    List<ChatMemberModel> members,
    ChatMessageProvider provider,
  ) {
    if (chat.isOneOnOne) {
      final otherUserId = chat.otherUserId ?? '';
      return otherUserId.isNotEmpty && provider.isUserOnline(otherUserId)
          ? 'Online'
          : 'Last seen recently';
    }
    final onlineCount = members
        .where((m) => provider.isUserOnline(m.userId))
        .length;
    return '${members.length} members • $onlineCount online';
  }

  List<Widget> _buildCards(
    BuildContext context,
    ChatModel chat,
    ChatMessageProvider provider,
    bool isAdmin,
    bool isDark,
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    Widget card(
      IconData icon,
      Color iconColor,
      String label,
      String subtitle,
      VoidCallback onTap, {
      bool isDestructive = false,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _InfoCard(
          icon: icon,
          iconColor: isDestructive ? colorScheme.error : iconColor,
          label: label,
          subtitle: subtitle,
          isDark: isDark,
          colorScheme: colorScheme,
          theme: theme,
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
        ),
      );
    }

    Widget sectionLabel(String text) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4, left: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
          letterSpacing: 0.8,
        ),
      ),
    );

    return [
      // ─── AI Assistant ───
      sectionLabel('AI ASSISTANT'),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _NovaCopilotCard(
          isDark: isDark,
          colorScheme: colorScheme,
          theme: theme,
          onTap: () {
            Navigator.pop(context);
            NovaChatCopilotSheet.show(
              context,
              chatId: chat.id,
              chatTitle: chat.displayName,
              recentMessages: provider.messages.take(25).toList(),
              onSelectReply: onSelectReply,
            );
          },
        ),
      ),

      // ─── Shared content ───
      sectionLabel('SHARED CONTENT'),
      card(
        Icons.perm_media_rounded,
        colorScheme.primary,
        'Media, Links, Docs & Items',
        'Photos, videos, files, links & tasks',
        () => _navigateToSharedTab(context, 0),
      ),

      // ─── Members ───
      if (!chat.isOneOnOne) ...[
        sectionLabel('MEMBERS'),
        card(
          Icons.people_alt_rounded,
          colorScheme.primary,
          'Members',
          'View all members',
          () => _navigateTo(context, 'chatMembersScreen'),
        ),
        if (isAdmin ||
            chat.whoCanAddMembers == ChatPermission.all ||
            chat.metadata['members_can_invite'] == true)
          card(
            Icons.person_add_rounded,
            colorScheme.secondary,
            'Add Members',
            'Invite people to this ${chat.type == ChatType.community ? 'community' : 'group'}',
            () async {
              if (chat.type == ChatType.community) {
                final currentCount =
                    (chat.metadata['member_count'] as int?) ??
                    chat.totalMembers;
                if (!EntitlementGuard.canAddCommunityMember(
                  context: context,
                  currentMemberCount: currentCount,
                )) {
                  return;
                }
              }
              final result = await MemberPickerBottomSheet.show(context);
              if (result != null && result.isNotEmpty && context.mounted) {
                if (chat.type == ChatType.community) {
                  final currentCount =
                      (chat.metadata['member_count'] as int?) ??
                      chat.totalMembers;
                  if (!EntitlementGuard.canAddCommunityMember(
                    context: context,
                    currentMemberCount: currentCount + result.length,
                  )) {
                    return;
                  }
                }
                final chatProvider = context.read<ChatProvider>();
                await chatProvider.addMembers(
                  chatId,
                  result.map((c) => c.id).toList(),
                );
              }
            },
          ),
        card(
          Icons.qr_code_2_rounded,
          colorScheme.tertiary,
          'QR Code',
          'Share QR to invite members',
          () => _navigateTo(context, 'qrCodeScreen'),
        ),
      ],

      // ─── Search ───
      sectionLabel('TOOLS'),
      card(
        Icons.search_rounded,
        colorScheme.primary,
        'Search in Chat',
        'Find messages in this conversation',
        () => _navigateTo(context, 'inChatSearchScreen'),
      ),

      // ─── Community / Group management & Info ───
      if (chat.type == ChatType.community) ...[
        sectionLabel('COMMUNITY'),
        card(
          Icons.help_outline_rounded,
          colorScheme.primary,
          'About Communities',
          'Learn about elite community features',
          () {
            FeatureInfoCard.showEliteDialog(context, EliteFeatures.community);
          },
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _PromoteCard(
            chatId: chatId,
            isDark: isDark,
            colorScheme: colorScheme,
            theme: theme,
          ),
        ),
        if (isAdmin)
          card(
            Icons.admin_panel_settings_rounded,
            colorScheme.primary,
            'Permissions & Rules',
            'Posting, invites, member approvals & guidelines',
            () {
              context.pushNamed(
                'communityRulesPage',
                pathParameters: {'communityId': chatId},
              );
            },
          ),
      ] else if (chat.type == ChatType.group) ...[
        sectionLabel('GROUP'),
        card(
          Icons.help_outline_rounded,
          colorScheme.primary,
          'About Groups',
          'Learn about group limits & member features',
          () {
            FeatureInfoCard.showEliteDialog(context, EliteFeatures.community);
          },
        ),
        if (isAdmin)
          card(
            Icons.admin_panel_settings_rounded,
            colorScheme.primary,
            'Permissions & Rules',
            'Messages, invites, edit permissions & reactions',
            () {
              context.pushNamed(
                'groupRulesScreen',
                pathParameters: {'groupId': chatId},
              );
            },
          ),
      ] else if (chat.isOneOnOne) ...[
        sectionLabel('ABOUT'),
        card(
          Icons.help_outline_rounded,
          colorScheme.primary,
          'About Direct Chats',
          'Learn about secure messaging & chat features',
          () {
            FeatureInfoCard.showEliteDialog(context, EliteFeatures.community);
          },
        ),
      ],

      // ─── Settings ───
      sectionLabel('CUSTOMISE'),
      card(
        Icons.palette_rounded,
        colorScheme.primary,
        'Chat Theme',
        'Change the chat colour theme',
        () {
          Navigator.pop(context);
          context.pushNamed(
            'chatThemeScreen',
            pathParameters: {'chatId': chatId},
          );
        },
      ),
      card(
        Icons.wallpaper_rounded,
        colorScheme.secondary,
        'Wallpaper',
        'Set a custom chat wallpaper',
        () {
          Navigator.pop(context);
          context.pushNamed(
            'chatWallpaperScreen',
            pathParameters: {'chatId': chatId},
          );
        },
      ),

      // ─── Danger zone ───
      sectionLabel('DANGER ZONE'),
      card(
        Icons.delete_sweep_rounded,
        colorScheme.error,
        'Clear History',
        'Delete all messages for you',
        () {
          _confirmAction(
            context,
            'Clear History?',
            'This will delete all messages for you.',
            'Clear',
            () async {
              await provider.clearChatHistory();
              if (context.mounted) {
                Navigator.pop(context);
                AppSnackbar.success('Chat history cleared');
              }
            },
          );
        },
      ),
      if (chat.isOneOnOne)
        card(
          Icons.delete_forever_rounded,
          colorScheme.error,
          'Delete Chat',
          'Permanently delete this conversation',
          () {
            _confirmAction(
              context,
              'Delete Chat?',
              'This will permanently delete this conversation.',
              'Delete',
              () async {
                await provider.deleteChat();
                if (context.mounted) {
                  Navigator.pop(context);
                  context.goNamed('chatHubScreen');
                  AppSnackbar.success('Chat deleted');
                }
              },
            );
          },
          isDestructive: true,
        )
      else ...[
        card(
          Icons.exit_to_app_rounded,
          colorScheme.error,
          chat.isCommunity ? 'Leave Community' : 'Leave Group',
          chat.isCommunity
              ? 'Leave or transfer ownership of this community'
              : 'Leave or transfer ownership of this group',
          () {
            final targetLabel = chat.isCommunity ? 'Community' : 'Group';
            AdminChatExitHandler.handleLeaveChat(
              context: context,
              chatId: chatId,
              isCommunity: chat.isCommunity,
              chatName: chat.name ?? targetLabel,
              onCompleted: () {
                if (context.mounted) {
                  context.goNamed('chatHubScreen');
                }
              },
            );
          },
          isDestructive: true,
        ),
        if (isAdmin)
          card(
            Icons.delete_forever_rounded,
            colorScheme.error,
            chat.isCommunity
                ? 'Delete & Dissolve Community'
                : 'Delete & Dissolve Group',
            'Permanently delete and disband for all members',
            () {
              final targetLabel = chat.isCommunity ? 'Community' : 'Group';
              AdminChatExitHandler.handleDeleteOrDissolveChat(
                context: context,
                chatId: chatId,
                isCommunity: chat.isCommunity,
                chatName: chat.name ?? targetLabel,
                onCompleted: () {
                  if (context.mounted) {
                    context.goNamed('chatHubScreen');
                  }
                },
              );
            },
            isDestructive: true,
          ),
      ],
    ];
  }

  void _navigateTo(BuildContext context, String routeName) {
    context.pushNamed(routeName, pathParameters: {'chatId': chatId});
  }

  Future<void> _navigateToSharedTab(
    BuildContext context,
    int initialIndex,
  ) async {
    final result = await context.pushNamed(
      'chatSharedContentScreen',
      pathParameters: {'chatId': chatId},
      extra: {'initialIndex': initialIndex},
    );
    if (result is String && context.mounted) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _confirmAction(
    BuildContext context,
    String title,
    String message,
    String confirmLabel,
    Future<void> Function() onConfirm,
  ) async {
    final theme = Theme.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
            ),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await onConfirm();
      } catch (e, s) {
        logE('Action failed', error: e, stackTrace: s);
        if (context.mounted) {
          AppSnackbar.error('Action failed. Please try again.');
        }
      }
    }
  }
}

// Retain alias for existing callers
typedef ChatInfoPanel = ChatInfoBottomSheet;

// ── Info card ──
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.subtitle,
    required this.isDark,
    required this.colorScheme,
    required this.theme,
    required this.onTap,
  });
  final IconData icon;
  final Color iconColor;
  final String label;
  final String subtitle;
  final bool isDark;
  final ColorScheme colorScheme;
  final ThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 19),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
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

// ── Promote community card ────────────────────────────
class _PromoteCard extends StatefulWidget {
  const _PromoteCard({
    required this.chatId,
    required this.isDark,
    required this.colorScheme,
    required this.theme,
  });
  final String chatId;
  final bool isDark;
  final ColorScheme colorScheme;
  final ThemeData theme;

  @override
  State<_PromoteCard> createState() => _PromoteCardState();
}

class _PromoteCardState extends State<_PromoteCard> {
  bool _isToggling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<ProfileProvider>();
      if (provider.myProfile == null) {
        provider.loadMyProfile(silent: true);
      }
    });
  }

  Future<void> _handleToggle(
    bool newValue,
    ProfileProvider profileProvider,
  ) async {
    if (_isToggling) return;
    setState(() => _isToggling = true);

    try {
      if (profileProvider.myProfile == null) {
        await profileProvider.loadMyProfile(silent: true);
      }
      final myProfile = profileProvider.myProfile;
      if (myProfile == null) {
        AppSnackbar.error('Unable to load profile. Please try again.');
        return;
      }

      final currentIds = List<String>.from(
        myProfile.promotedCommunityIds ?? [],
      );
      if (newValue) {
        if (!currentIds.contains(widget.chatId)) {
          currentIds.add(widget.chatId);
        }
      } else {
        currentIds.remove(widget.chatId);
      }

      final updatedProfile = myProfile.copyWith(
        promotedCommunityIds: currentIds,
      );
      final success = await profileProvider.updateProfile(
        ProfileUpdateDto.fromProfile(updatedProfile),
      );

      if (mounted) {
        if (success) {
          AppSnackbar.success(
            newValue
                ? 'Community promoted on your profile!'
                : 'Community removed from your profile',
          );
        } else {
          AppSnackbar.error('Failed to update promotion status');
        }
      }
    } catch (e, s) {
      logE('Error updating promotion', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Could not update promotion status. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isToggling = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ProfileProvider>(
      builder: (context, profileProvider, _) {
        final myProfile = profileProvider.myProfile;
        final isPromoted =
            myProfile?.promotedCommunityIds?.contains(widget.chatId) ?? false;

        return Material(
          color: widget.colorScheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: widget.colorScheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _isToggling
                ? null
                : () => _handleToggle(!isPromoted, profileProvider),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: widget.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.campaign_rounded,
                      color: widget.colorScheme.primary,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Promote Community',
                          style: widget.theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Show this community on your profile',
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isToggling)
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: FuturisticLoadingIndicator(
                        strokeWidth: 2,
                        color: widget.colorScheme.primary,
                      ),
                    )
                  else
                    Switch.adaptive(
                      value: isPromoted,
                      activeThumbColor: widget.colorScheme.primary,
                      activeTrackColor: widget.colorScheme.primaryContainer,
                      onChanged: (value) =>
                          _handleToggle(value, profileProvider),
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

// ── Nova AI Copilot card ─────────────────────────────
class _NovaCopilotCard extends StatelessWidget {
  final VoidCallback onTap;
  final bool isDark;
  final ColorScheme colorScheme;
  final ThemeData theme;

  const _NovaCopilotCard({
    required this.onTap,
    required this.isDark,
    required this.colorScheme,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF6366F1).withValues(alpha: 0.18),
                  const Color(0xFF8B5CF6).withValues(alpha: 0.08),
                ]
              : [
                  const Color(0xFF6366F1).withValues(alpha: 0.08),
                  const Color(0xFF8B5CF6).withValues(alpha: 0.03),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Nova AI Copilot',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'AI 2.0',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF6366F1),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Thread summary, action items & smart tasks',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: Color(0xFF6366F1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
