import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../../../../widgets/error_handler.dart';
import '../../../social/follow/providers/follow_provider.dart';
import '../../model/chat_model.dart';
import '../../providers/chat_provider.dart';
import '../../widgets/common/empty_state_illustration.dart';
import '../../widgets/common/user_avatar_cached.dart';

class BlockedChatsScreen extends StatefulWidget {
  const BlockedChatsScreen({super.key});

  @override
  State<BlockedChatsScreen> createState() => _BlockedChatsScreenState();
}

class _BlockedChatsScreenState extends State<BlockedChatsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;

  List<ChatModel> _blockedChats = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadData();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final chatProvider = context.read<ChatProvider>();
      final followProvider = context.read<FollowProvider>();

      await Future.wait([
        followProvider.loadBlockedUsers(refresh: true),
        chatProvider.getBlockedChats().then((chats) {
          if (mounted) {
            _blockedChats = chats;
          }
        }),
      ]);
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'BlockedChatsScreen.loadData');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<ChatModel> get _blockedGroups =>
      _blockedChats.where((c) => c.isGroup).toList();

  List<ChatModel> get _blockedCommunities =>
      _blockedChats.where((c) => c.isCommunity).toList();

  Future<void> _unblockChat(ChatModel chat) async {
    final typeName = chat.isCommunity
        ? 'community'
        : (chat.isGroup ? 'group' : 'conversation');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Unblock ${chat.displayName}?'),
        content: Text(
          'Are you sure you want to unblock this $typeName? You will be able to rejoin and interact with it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unblock'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    HapticFeedback.mediumImpact();
    try {
      await context.read<ChatProvider>().unblockChat(
            chat.id,
            otherUserId: chat.otherUserId,
          );
      setState(() {
        _blockedChats.removeWhere((c) => c.id == chat.id);
      });
      AppSnackbar.success('${chat.displayName} unblocked');
    } catch (e) {
      AppSnackbar.error('Failed to unblock ${chat.displayName}');
    }
  }

  Future<void> _unblockUser(String userId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Unblock $displayName?'),
        content: Text(
          'Are you sure you want to unblock $displayName? They will be able to message you and view your profile.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unblock'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    HapticFeedback.mediumImpact();
    try {
      await context.read<FollowProvider>().unblockUser(userId);
      await _loadData();
      AppSnackbar.success('$displayName unblocked');
    } catch (e) {
      AppSnackbar.error('Failed to unblock $displayName');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Blocked List',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: UnderlineTabIndicator(
                borderSide: BorderSide(color: colorScheme.primary, width: 3),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(3),
                ),
                insets: const EdgeInsets.symmetric(horizontal: 16),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: colorScheme.primary,
              unselectedLabelColor: colorScheme.onSurfaceVariant.withValues(
                alpha: 0.7,
              ),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
              tabs: const [
                Tab(
                  icon: Icon(Icons.person_off_rounded, size: 18),
                  text: 'Users',
                  iconMargin: EdgeInsets.only(bottom: 2),
                ),
                Tab(
                  icon: Icon(Icons.group_off_rounded, size: 18),
                  text: 'Groups',
                  iconMargin: EdgeInsets.only(bottom: 2),
                ),
                Tab(
                  icon: Icon(Icons.public_off_rounded, size: 18),
                  text: 'Communities',
                  iconMargin: EdgeInsets.only(bottom: 2),
                ),
              ],
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildUsersTab(theme, colorScheme),
                _buildGroupsTab(theme, colorScheme),
                _buildCommunitiesTab(theme, colorScheme),
              ],
            ),
    );
  }

  // ── 1. USERS TAB ──
  Widget _buildUsersTab(ThemeData theme, ColorScheme colorScheme) {
    return Consumer<FollowProvider>(
      builder: (context, followProvider, _) {
        final users = followProvider.blockedUsers;
        final oneOnOneChats = _blockedChats.where((c) => c.isOneOnOne).toList();

        if (users.isEmpty && oneOnOneChats.isEmpty) {
          return EmptyStateIllustration(
            type: EmptyStateType.custom,
            title: 'No Blocked Users',
            description: 'Users you block will appear here.',
            icon: Icons.person_off_outlined,
          );
        }

        return RefreshIndicator(
          onRefresh: _loadData,
          color: colorScheme.primary,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            children: [
              if (users.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    'Blocked Contacts & Users (${users.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
                ...users.map((u) {
                  return _buildItemCard(
                    theme: theme,
                    colorScheme: colorScheme,
                    imageUrl: u.profileUrl,
                    title: u.displayName,
                    subtitle: '@${u.username}',
                    badgeLabel: 'Blocked User',
                    badgeColor: colorScheme.error,
                    onUnblock: () => _unblockUser(u.userId, u.displayName),
                  );
                }),
                const SizedBox(height: 14),
              ],
              if (oneOnOneChats.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    'Blocked Direct Conversations (${oneOnOneChats.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
                ...oneOnOneChats.map((chat) {
                  return _buildItemCard(
                    theme: theme,
                    colorScheme: colorScheme,
                    imageUrl: chat.avatar,
                    title: chat.displayName,
                    subtitle: 'Direct Message',
                    badgeLabel: 'Blocked Chat',
                    badgeColor: colorScheme.error,
                    onUnblock: () => _unblockChat(chat),
                  );
                }),
              ],
            ],
          ),
        );
      },
    );
  }

  // ── 2. GROUPS TAB ──
  Widget _buildGroupsTab(ThemeData theme, ColorScheme colorScheme) {
    final groups = _blockedGroups;

    if (groups.isEmpty) {
      return EmptyStateIllustration(
        type: EmptyStateType.custom,
        title: 'No Blocked Groups',
        description:
            'Groups you block will appear here, and you will be removed from them.',
        icon: Icons.group_off_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: colorScheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          return _buildItemCard(
            theme: theme,
            colorScheme: colorScheme,
            imageUrl: group.avatar,
            title: group.displayName,
            subtitle: group.description ?? 'Group Conversation',
            badgeLabel: 'Blocked Group',
            badgeColor: colorScheme.error,
            onUnblock: () => _unblockChat(group),
          );
        },
      ),
    );
  }

  // ── 3. COMMUNITIES TAB ──
  Widget _buildCommunitiesTab(ThemeData theme, ColorScheme colorScheme) {
    final communities = _blockedCommunities;

    if (communities.isEmpty) {
      return EmptyStateIllustration(
        type: EmptyStateType.custom,
        title: 'No Blocked Communities',
        description:
            'Communities you block will appear here, and you will be removed from them.',
        icon: Icons.public_off_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: colorScheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        itemCount: communities.length,
        itemBuilder: (context, index) {
          final community = communities[index];
          return _buildItemCard(
            theme: theme,
            colorScheme: colorScheme,
            imageUrl: community.avatar,
            title: community.displayName,
            subtitle: community.description ?? 'Community Channel',
            badgeLabel: 'Blocked Community',
            badgeColor: colorScheme.error,
            onUnblock: () => _unblockChat(community),
          );
        },
      ),
    );
  }

  Widget _buildItemCard({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required String? imageUrl,
    required String title,
    required String subtitle,
    required String badgeLabel,
    required Color badgeColor,
    required VoidCallback onUnblock,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            children: [
              UserAvatarCached(
                imageUrl: imageUrl,
                name: title,
                size: 46,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colorScheme.surface,
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.block,
                    color: Colors.white,
                    size: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badgeLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: badgeColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: onUnblock,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
              foregroundColor: colorScheme.onSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Unblock',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
