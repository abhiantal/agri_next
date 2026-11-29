import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import '../../providers/chat_message_provider.dart';
import '../../providers/chat_provider.dart';
import '../../model/chat_member_model.dart';
import '../../widgets/common/empty_state_illustration.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../widgets/members/member_tile.dart';
import '../../bottom_sheets/member_picker_bottom_sheet.dart';

class ChatMembersScreen extends StatefulWidget {
  final String chatId;

  const ChatMembersScreen({super.key, required this.chatId});

  @override
  State<ChatMembersScreen> createState() => _ChatMembersScreenState();
}

class _ChatMembersScreenState extends State<ChatMembersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _showOnlyAdmins = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      setState(() => _isLoading = true);

      final provider = context.read<ChatMessageProvider>();
      // Ensure chat is loaded
      if (provider.activeChatId != widget.chatId) {
        await provider.openChat(widget.chatId);
      }

      final userIds = provider.members
          .map((m) => m.userId)
          .where((id) => id.isNotEmpty)
          .toList();
      if (mounted && userIds.isNotEmpty) {
        final followProvider = Provider.of<FollowProvider?>(
          context,
          listen: false,
        );
        await followProvider?.initializeBatchButtonStates(userIds);
      }

      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e, st) {
      logE('ChatMembersScreen.loadMembers error', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Could not load chat members.');
      }
    }
  }

  void _toggleAdminFilter() {
    HapticFeedback.selectionClick();
    setState(() => _showOnlyAdmins = !_showOnlyAdmins);
  }

  void _clearSearch() {
    HapticFeedback.lightImpact();
    setState(() {
      _searchController.clear();
      _searchQuery = '';
    });
  }

  void _inviteMembers() async {
    final result = await MemberPickerSheet.show(context);
    if (result != null && result.isNotEmpty) {
      if (!mounted) return;
      final provider = context.read<ChatProvider>();
      await provider.addMembers(
        widget.chatId,
        result.map((c) => c.id).toList(),
      );
    }
  }

  List<ChatMemberModel> _filterMembers(List<ChatMemberModel> members) {
    var filtered = members;

    // Filter by search
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered.where((member) {
        final customTitle = member.settings.customTitle?.toLowerCase() ?? '';
        final fullName = member.fullName?.toLowerCase() ?? '';
        final username = member.username?.toLowerCase() ?? '';
        final userId = member.userId.toLowerCase();

        return customTitle.contains(query) ||
            fullName.contains(query) ||
            username.contains(query) ||
            userId.contains(query);
      }).toList();
    }

    // Filter by admins only
    if (_showOnlyAdmins) {
      filtered = filtered.where((member) => member.role.isAdmin).toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Consumer<ChatMessageProvider>(
      builder: (context, chatProvider, _) {
        final allMembers = chatProvider.members;
        final myMembership = chatProvider.myMembership;
        final isAdmin = myMembership?.role.isAdmin ?? false;
        final canAddMembers =
            isAdmin ||
            (chatProvider.activeChat?.whoCanAddMembers == ChatPermission.all) ||
            (chatProvider.activeChat?.metadata['members_can_invite'] == true);
        final currentUserId = chatProvider.currentUserId;

        final filteredMembers = _filterMembers(allMembers);
        final onlineCount = allMembers
            .where((m) => chatProvider.isUserOnline(m.userId))
            .length;

        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: Theme.of(context).colorScheme.surface,
            elevation: 0,

            leading: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: Icon(
                Icons.arrow_back_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            title: Text(
              'Members',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            actions: [
              if (canAddMembers)
                IconButton(
                  tooltip: 'Add Member',
                  onPressed: _inviteMembers,
                  icon: Icon(
                    Icons.person_add_rounded,
                    color: colorScheme.primary,
                  ),
                ),
            ],
          ),
          body: _isLoading
              ? const Center(child: FuturisticLoadingIndicator())
              : Column(
                  children: [
                    // Search and filter bar
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: TextField(
                                controller: _searchController,
                                onChanged: (value) =>
                                    setState(() => _searchQuery = value),
                                decoration: InputDecoration(
                                  hintText: 'Search members...',
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 20,
                                  ),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          onPressed: _clearSearch,
                                          icon: const Icon(
                                            Icons.clear_rounded,
                                            size: 18,
                                          ),
                                        )
                                      : null,
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            label: const Text('Admins'),
                            selected: _showOnlyAdmins,
                            onSelected: (_) => _toggleAdminFilter(),
                            selectedColor: colorScheme.primaryContainer,
                          ),
                        ],
                      ),
                    ),

                    // Stats bar
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.3,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${filteredMembers.length} members',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onPrimaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF22C55E),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '$onlineCount online',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF22C55E),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Members list
                    Expanded(
                      child: filteredMembers.isEmpty
                          ? EmptyStateIllustration(
                              type: EmptyStateType.custom,
                              icon: Icons.people_outline_rounded,
                              title: 'No members found',
                              description: _searchQuery.isNotEmpty
                                  ? 'Try a different search term'
                                  : 'No members in this chat',
                              compact: true,
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: filteredMembers.length,
                              itemBuilder: (context, index) {
                                final member = filteredMembers[index];
                                final isCurrentUser =
                                    member.userId == currentUserId;

                                return MemberTile(
                                  key: ValueKey(member.userId),
                                  member: member,
                                  isGroup:
                                      chatProvider.activeChat?.type !=
                                      ChatType.community,
                                  isCommunity:
                                      chatProvider.activeChat?.type ==
                                          ChatType.community ||
                                      chatProvider.activeChat?.isCommunity ==
                                          true,
                                  showRole: true,
                                  showActions: isAdmin && !isCurrentUser,
                                  onTap: () {
                                    if (!isCurrentUser) {
                                      context.pushNamed(
                                        'otherUserProfileScreen',
                                        pathParameters: {
                                          'userId': member.userId,
                                        },
                                      );
                                    }
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
