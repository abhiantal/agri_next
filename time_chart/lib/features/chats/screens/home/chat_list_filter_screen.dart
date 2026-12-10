import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import 'package:time_chart/features/chats/model/chat_model.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../../providers/chat_provider.dart';
import '../../../social/follow/providers/follow_provider.dart';
import '../../widgets/chat_list/chat_list_tile.dart';
import '../../widgets/common/empty_state_illustration.dart';
import '../../widgets/common/user_avatar_cached.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../bottom_sheets/more_options_bottom_sheet.dart';

enum ChatListFilterType { personal, groups, communities }

enum PersonalChatFollowFilter {
  all,
  mutual,
  following,
  followers,
  other;

  String get label {
    switch (this) {
      case PersonalChatFollowFilter.all:
        return 'All';
      case PersonalChatFollowFilter.mutual:
        return 'Friends';
      case PersonalChatFollowFilter.following:
        return 'Following';
      case PersonalChatFollowFilter.followers:
        return 'Followers';
      case PersonalChatFollowFilter.other:
        return 'Other';
    }
  }

  IconData get icon {
    switch (this) {
      case PersonalChatFollowFilter.all:
        return Icons.chat_bubble_outline_rounded;
      case PersonalChatFollowFilter.mutual:
        return Icons.favorite_rounded;
      case PersonalChatFollowFilter.following:
        return Icons.person_add_alt_1_rounded;
      case PersonalChatFollowFilter.followers:
        return Icons.group_rounded;
      case PersonalChatFollowFilter.other:
        return Icons.person_outline_rounded;
    }
  }

  Color get color {
    switch (this) {
      case PersonalChatFollowFilter.all:
        return const Color(0xFF38BDF8);
      case PersonalChatFollowFilter.mutual:
        return const Color(0xFF10B981);
      case PersonalChatFollowFilter.following:
        return const Color(0xFF06B6D4);
      case PersonalChatFollowFilter.followers:
        return const Color(0xFFA855F7);
      case PersonalChatFollowFilter.other:
        return const Color(0xFF94A3B8);
    }
  }
}

class ChatListFilterScreen extends StatefulWidget {
  final ChatListFilterType filterType;

  const ChatListFilterScreen({super.key, required this.filterType});

  @override
  State<ChatListFilterScreen> createState() => _ChatListFilterScreenState();
}

class _ChatListFilterScreenState extends State<ChatListFilterScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  String? _lastFetchedFollowKey;
  PersonalChatFollowFilter _personalFilter = PersonalChatFollowFilter.all;

  // --- Helpers ---
  String _safeName(ChatModel chat) {
    if (chat.displayName.trim().isNotEmpty) return chat.displayName;
    return switch (widget.filterType) {
      ChatListFilterType.personal => 'Chat',
      ChatListFilterType.groups => 'Group',
      ChatListFilterType.communities => 'Community',
    };
  }

  Color _getThemeColor(ColorScheme colorScheme) => colorScheme.primary;

  UserFollowCategory _getFollowCategory(
    ChatModel chat,
    FollowProvider? followProvider,
  ) {
    if (chat.otherUserId == null || followProvider == null) {
      return UserFollowCategory.none;
    }
    final state = followProvider.getButtonState(chat.otherUserId!);
    return UserFollowCategory.fromStatusCheck(
      iFollow: state.isFollowing,
      theyFollow: state.theyFollow,
      isMutual: state.isMutual,
    );
  }

  // --- Actions ---
  Future<void> _handleRefresh(ChatProvider provider) async {
    HapticFeedback.mediumImpact();
    try {
      await provider.refresh();
      if (widget.filterType == ChatListFilterType.personal && mounted) {
        final otherIds = provider.chats
            .where((c) => c.isOneOnOne && c.otherUserId != null)
            .map((c) => c.otherUserId!)
            .toList();
        final followProvider = Provider.of<FollowProvider?>(
          context,
          listen: false,
        );
        await followProvider?.initializeBatchButtonStates(otherIds);
      }
    } catch (e) {
      logE('ChatListFilterScreen refresh error: $e');
      AppSnackbar.error('Failed to refresh');
    }
  }

  Future<void> _archiveChat(ChatModel chat, ChatProvider provider) async {
    HapticFeedback.mediumImpact();
    try {
      await provider.toggleArchive(chat.id, true);
      if (mounted) {
        AppSnackbar.success('${_safeName(chat)} archived');
      }
    } catch (e) {
      logE('Archive error: $e');
      AppSnackbar.error('Failed to archive');
    }
  }

  Future<void> _deleteOrLeave(ChatModel chat, ChatProvider provider) async {
    final actionLabel = widget.filterType == ChatListFilterType.personal
        ? 'Delete'
        : 'Leave';
    final confirmed = await _showConfirmDialog(
      title: '$actionLabel "${_safeName(chat)}"?',
      content: widget.filterType == ChatListFilterType.personal
          ? 'This chat will be permanently deleted.'
          : 'You will no longer receive updates from this ${widget.filterType == ChatListFilterType.groups ? 'group' : 'community'}.',
      confirmLabel: actionLabel,
    );

    if (!confirmed || !mounted) return;

    HapticFeedback.heavyImpact();
    try {
      await provider.deleteChat(chat.id);
      AppSnackbar.info(title: '$actionLabel success', message: _safeName(chat));
    } catch (e) {
      logE('Delete/Leave error: $e');
      AppSnackbar.error('Action failed');
    }
  }

  Future<void> _blockChat(ChatModel chat, ChatProvider provider) async {
    final entityType = chat.isCommunity
        ? 'community'
        : (chat.isGroup ? 'group' : 'user');
    final confirmed = await _showConfirmDialog(
      title: 'Block "${_safeName(chat)}"?',
      content: chat.isOneOnOne
          ? 'This user will be blocked and conversation will be removed.'
          : 'You will be forcefully removed from this $entityType and will not longer receive any messages.'
                .replaceFirst('will not longer', 'will no longer'),
      confirmLabel: 'Block',
    );

    if (!confirmed || !mounted) return;

    HapticFeedback.heavyImpact();
    try {
      await provider.blockChat(chat);
      AppSnackbar.info(title: 'Blocked "${_safeName(chat)}"');
    } catch (e) {
      logE('Block error: $e');
      AppSnackbar.error('Failed to block');
    }
  }

  void _showOptions(ChatModel chat, ChatProvider provider) {
    ChatOptionsSheet.show(
      context,
      chat: chat,
      deleteLabel: widget.filterType == ChatListFilterType.personal
          ? 'Delete'
          : 'Leave',
      onPin: () => provider.togglePin(chat.id, !chat.isPinned),
      onMarkRead: () => provider.markChatAsRead(chat.id),
      onArchive: () => _archiveChat(chat, provider),
      onDelete: () => _deleteOrLeave(chat, provider),
      onBlock: () => _blockChat(chat, provider),
    );
  }

  Future<bool> _showConfirmDialog({
    required String title,
    required String content,
    required String confirmLabel,
  }) async {
    return (await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(title),
            content: Text(content),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                child: Text(confirmLabel),
              ),
            ],
          ),
        )) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = _getThemeColor(colorScheme);
    final followProvider = Provider.of<FollowProvider?>(context);

    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        List<ChatModel> allTypeItems = [];
        try {
          allTypeItems = chatProvider.chats.where((c) {
            return switch (widget.filterType) {
              ChatListFilterType.personal => c.isOneOnOne,
              ChatListFilterType.groups => c.isGroup && !c.isCommunity,
              ChatListFilterType.communities => c.isCommunity || c.isBroadcast,
            };
          }).toList();
        } catch (e) {
          logE('Data filter error: $e');
          return _buildErrorState(chatProvider);
        }

        if (chatProvider.isLoading && allTypeItems.isEmpty) {
          return const Center(child: FuturisticLoadingIndicator());
        }

        if (chatProvider.error != null && allTypeItems.isEmpty) {
          return _buildErrorState(chatProvider);
        }

        // Trigger batch follow status fetch for personal chats only when participant list changes
        if (widget.filterType == ChatListFilterType.personal &&
            followProvider != null) {
          final otherUserIds =
              allTypeItems
                  .map((c) => c.otherUserId)
                  .whereType<String>()
                  .toSet()
                  .toList()
                ..sort();
          final fetchKey = otherUserIds.join(',');
          if (otherUserIds.isNotEmpty && fetchKey != _lastFetchedFollowKey) {
            _lastFetchedFollowKey = fetchKey;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                followProvider.initializeBatchButtonStates(otherUserIds);
              }
            });
          }
        }

        // Apply personal sub-filter
        List<ChatModel> filteredItems = List.from(allTypeItems);
        if (widget.filterType == ChatListFilterType.personal &&
            _personalFilter != PersonalChatFollowFilter.all) {
          filteredItems = filteredItems.where((c) {
            final cat = _getFollowCategory(c, followProvider);
            switch (_personalFilter) {
              case PersonalChatFollowFilter.all:
                return true;
              case PersonalChatFollowFilter.mutual:
                return cat == UserFollowCategory.mutual;
              case PersonalChatFollowFilter.following:
                return cat == UserFollowCategory.following;
              case PersonalChatFollowFilter.followers:
                return cat == UserFollowCategory.follower;
              case PersonalChatFollowFilter.other:
                return cat == UserFollowCategory.other ||
                    cat == UserFollowCategory.none;
            }
          }).toList();
        }

        // Sorting / Grouping logic (Pinned vs Recent)
        final pinned = filteredItems.where((c) => c.isPinned).toList();
        final recent = filteredItems.where((c) => !c.isPinned).toList();
        final listItems = <dynamic>[];

        if (pinned.isNotEmpty) {
          listItems.add({
            'type': 'header',
            'icon': Icons.push_pin_rounded,
            'label': 'Pinned',
          });
          listItems.addAll(pinned);
          if (recent.isNotEmpty) {
            listItems.add({
              'type': 'header',
              'icon': Icons.history_rounded,
              'label': 'Recent',
            });
            listItems.addAll(recent);
          }
        } else {
          listItems.addAll(recent);
        }

        return Column(
          children: [
            // Personal sub-filter bar for Follow, Following, Mutual, Other
            if (widget.filterType == ChatListFilterType.personal)
              _buildPersonalSubFilterBar(
                theme,
                colorScheme,
                allTypeItems,
                followProvider,
              ),

            Expanded(
              child: filteredItems.isEmpty
                  ? (allTypeItems.isEmpty
                        ? _buildEmptyState(context)
                        : _buildSubFilterEmptyState(context))
                  : RefreshIndicator(
                      onRefresh: () => _handleRefresh(chatProvider),
                      color: color,
                      backgroundColor: colorScheme.surface,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: listItems.length,
                        itemBuilder: (context, index) {
                          final item = listItems[index];
                          if (item is Map) {
                            return _SectionHeader(
                              icon: item['icon'],
                              label: item['label'],
                              color: color,
                            );
                          }
                          final chat = item as ChatModel;
                          final category = _getFollowCategory(
                            chat,
                            followProvider,
                          );
                          return _buildTile(
                            context,
                            chat,
                            chatProvider,
                            category,
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPersonalSubFilterBar(
    ThemeData theme,
    ColorScheme colorScheme,
    List<ChatModel> allPersonalChats,
    FollowProvider? followProvider,
  ) {
    final isDark = theme.brightness == Brightness.dark;

    // Compute counts
    final counts = <PersonalChatFollowFilter, int>{
      PersonalChatFollowFilter.all: allPersonalChats.length,
      PersonalChatFollowFilter.mutual: 0,
      PersonalChatFollowFilter.following: 0,
      PersonalChatFollowFilter.followers: 0,
      PersonalChatFollowFilter.other: 0,
    };

    for (final chat in allPersonalChats) {
      final cat = _getFollowCategory(chat, followProvider);
      if (cat == UserFollowCategory.mutual) {
        counts[PersonalChatFollowFilter.mutual] =
            (counts[PersonalChatFollowFilter.mutual] ?? 0) + 1;
      } else if (cat == UserFollowCategory.following) {
        counts[PersonalChatFollowFilter.following] =
            (counts[PersonalChatFollowFilter.following] ?? 0) + 1;
      } else if (cat == UserFollowCategory.follower) {
        counts[PersonalChatFollowFilter.followers] =
            (counts[PersonalChatFollowFilter.followers] ?? 0) + 1;
      } else {
        counts[PersonalChatFollowFilter.other] =
            (counts[PersonalChatFollowFilter.other] ?? 0) + 1;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.15)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
            width: 0.8,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: PersonalChatFollowFilter.values.map((filter) {
            final isSelected = _personalFilter == filter;
            final count = counts[filter] ?? 0;
            final filterColor = filter.color;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _personalFilter = filter);
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? filterColor.withValues(alpha: isDark ? 0.22 : 0.15)
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.white.withValues(alpha: 0.7)),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected
                            ? filterColor.withValues(alpha: 0.7)
                            : (isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.black.withValues(alpha: 0.08)),
                        width: isSelected ? 1.2 : 0.8,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: filterColor.withValues(alpha: 0.2),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          filter.icon,
                          size: 13,
                          color: isSelected
                              ? filterColor
                              : (isDark
                                    ? Colors.white70
                                    : colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          filter.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? (isDark ? Colors.white : filterColor)
                                : (isDark
                                      ? Colors.white70
                                      : colorScheme.onSurfaceVariant),
                          ),
                        ),
                        if (count > 0) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? filterColor.withValues(alpha: 0.3)
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.12)
                                        : Colors.black.withValues(alpha: 0.06)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? (isDark ? Colors.white : filterColor)
                                    : (isDark
                                          ? Colors.white60
                                          : colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildSubFilterEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _personalFilter.color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _personalFilter.icon,
                size: 36,
                color: _personalFilter.color,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No ${_personalFilter.label} Chats',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'No conversations match the "${_personalFilter.label}" category filter.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () {
                setState(() => _personalFilter = PersonalChatFollowFilter.all);
              },
              child: const Text('Show All Chats'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return switch (widget.filterType) {
      ChatListFilterType.personal => EmptyStateIllustration(
        type: EmptyStateType.noChats,
        icon: Icons.chat_bubble_outline_rounded,
        title: 'No conversations yet',
        description: 'Start a new chat to connect with friends',
        actionLabel: 'Start New Chat',
        onAction: () => context.pushNamed('newChatScreen'),
      ),
      ChatListFilterType.groups => EmptyStateIllustration(
        type: EmptyStateType.custom,
        icon: Icons.group_outlined,
        title: 'No Groups Yet',
        description: 'Create a group to chat with multiple people at once',
        actionLabel: 'Create Group',
        onAction: () {
          if (!EntitlementGuard.canCreateGroupChat(context: context)) return;
          context.pushNamed('createGroupScreen');
        },
      ),
      ChatListFilterType.communities => EmptyStateIllustration(
        type: EmptyStateType.custom,
        icon: Icons.people_outline_rounded,
        title: 'No Communities Yet',
        description:
            'Discover or create communities to connect with like-minded people',
        actionLabel: 'Discover',
        onAction: () => context.pushNamed('discoverCommunitiesScreen'),
        secondaryActionLabel: 'Create',
        onSecondaryAction: () {
          final provider = context.read<ChatProvider>();
          if (!EntitlementGuard.canCreateCommunity(
            context: context,
            existingCreatedCommunities: provider.myCreatedCommunitiesCount,
          )) {
            return;
          }
          context.pushNamed('createCommunityScreen');
        },
      ),
    };
  }

  Widget _buildErrorState(ChatProvider provider) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 64,
            color: Colors.orange.shade400,
          ),
          const SizedBox(height: 16),
          const Text(
            'Something went wrong',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _handleRefresh(provider),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildTile(
    BuildContext context,
    ChatModel chat,
    ChatProvider chatProvider, [
    UserFollowCategory category = UserFollowCategory.none,
  ]) {
    final isTyping = chatProvider.isTypingInChat(chat.id);
    final isDraft = chatProvider.hasDraft(chat.id);
    return ChatListTile(
      item: isDraft
          ? chat.copyWith(previewOverride: chatProvider.getDraft(chat.id))
          : chat,
      isOnline:
          chatProvider.isConnected &&
          chat.otherUserId != null &&
          chatProvider.isUserOnline(chat.otherUserId!),
      isTyping: isTyping,
      isDraft: isDraft,
      typingUsers: chatProvider.getTypingUsers(chat.id),
      followCategory: category,
      onTap: () {
        chatProvider.markChatAsRead(chat.id);
        context.pushNamed(
          widget.filterType == ChatListFilterType.communities
              ? 'communityChatScreen'
              : (widget.filterType == ChatListFilterType.groups
                    ? 'groupChatScreen'
                    : 'personalChatScreen'),
          pathParameters: {'chatId': chat.id},
        );
      },
      onLongPress: () => _showOptions(chat, chatProvider),
      onArchive: () => _archiveChat(chat, chatProvider),
      onDelete: () => _deleteOrLeave(chat, chatProvider),
      onPin: () => chatProvider.togglePin(chat.id, !chat.isPinned),
      onMarkRead: () => chatProvider.markChatAsRead(chat.id),
    );
  }
}

// --- Internal Widgets ---

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _SectionHeader({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 11,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}
