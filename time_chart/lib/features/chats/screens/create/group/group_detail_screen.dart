import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../../widgets/common/user_avatar_cached.dart';
import '../../../providers/chat_provider.dart';
import '../../../model/chat_model.dart';
import '../../../model/chat_member_model.dart';
import '../../../repositories/chat_repository.dart';
import '../../../repositories/chat_member_repository.dart';
import '../../moderation/blocked_users_screen.dart';
import '../../../bottom_sheets/member_picker_bottom_sheet.dart';
import '../../../providers/chat_message_provider.dart';
import '../../../widgets/moderation/admin_chat_exit_handler.dart';

class GroupDetailScreen extends StatefulWidget {
  final String groupId;

  const GroupDetailScreen({super.key, required this.groupId});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  bool _isLoading = true;
  ChatModel? _group;
  List<Map<String, dynamic>> _members = [];
  bool _isAdmin = false;
  StreamSubscription<List<ChatMemberModel>>? _membersSub;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeToMembers();
  }

  void _subscribeToMembers() {
    _membersSub?.cancel();
    _membersSub = ChatMemberRepository()
        .watchChatMembers(widget.groupId)
        .listen((models) {
          if (!mounted) return;
          if (models.isNotEmpty) {
            setState(() {
              _members = models
                  .map(
                    (m) => {
                      'user_id': m.userId,
                      'role': m.role.name,
                      'is_active': m.isActive ? 1 : 0,
                      'joined_at': m.joinedAt.toIso8601String(),
                      'user_profiles': {
                        'username': m.username,
                        'display_name': m.fullName,
                        'profile_url': m.avatarUrl,
                      },
                    },
                  )
                  .toList();
              final currentUserId =
                  Supabase.instance.client.auth.currentUser?.id;
              _isAdmin = models.any(
                (m) =>
                    m.userId == currentUserId && m.role.isAdmin && m.isActive,
              );
            });
          }
        });
  }

  @override
  void dispose() {
    _membersSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final chatProvider = context.read<ChatProvider>();
      final repo = context.read<ChatRepository>();

      var group = await chatProvider.getChatById(widget.groupId);

      if (group == null) {
        try {
          group = chatProvider.chats.firstWhere((c) => c.id == widget.groupId);
        } catch (_) {}
      }
      if (group == null) {
        if (!mounted) return;
        try {
          final msgProvider = context.read<ChatMessageProvider>();
          if (msgProvider.activeChat?.id == widget.groupId) {
            group = msgProvider.activeChat;
          }
        } catch (_) {}
      }

      var members = await repo.getChatMembers(widget.groupId);
      if (members.length <= 1) {
        try {
          final liveList = await ChatMemberRepository()
              .watchChatMembers(widget.groupId)
              .first;
          if (liveList.length > members.length) {
            members = liveList
                .map(
                  (m) => {
                    'user_id': m.userId,
                    'role': m.role.name,
                    'is_active': m.isActive ? 1 : 0,
                    'joined_at': m.joinedAt.toIso8601String(),
                    'user_profiles': {
                      'username': m.username,
                      'display_name': m.fullName,
                      'profile_url': m.avatarUrl,
                    },
                  },
                )
                .toList();
          }
        } catch (_) {}
      }
      final isAdmin = await repo.isCurrentUserAdmin(widget.groupId);

      if (mounted) {
        setState(() {
          _group = group;
          _members = members;
          _isAdmin = isAdmin;
        });
      }
    } catch (e, st) {
      logE('GroupDetailScreen.loadData error', error: e, stackTrace: st);
      if (mounted) {
        AppSnackbar.error('Could not load group details.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _addMembers() async {
    final existingUserIds = _members
        .map((m) => (m['user_id'] ?? m['id'])?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();

    final result = await MemberPickerSheet.show(
      context,
      initialSelectedIds: existingUserIds,
    );

    if (result != null && result.isNotEmpty && mounted) {
      final newIds = result
          .map((c) => c.id)
          .where((id) => !existingUserIds.contains(id))
          .toList();

      if (newIds.isEmpty) {
        AppSnackbar.info(title: 'Selected members are already in this group');
        return;
      }

      try {
        await context.read<ChatProvider>().addMembers(widget.groupId, newIds);
        AppSnackbar.success(
          'Added ${newIds.length} member${newIds.length > 1 ? 's' : ''}',
        );
        await _loadData();
      } catch (e, st) {
        logE('GroupDetailScreen.addMembers error', error: e, stackTrace: st);
        AppSnackbar.error('Could not add members to group.');
      }
    }
  }

  void _openSearch() {
    context.pushNamed(
      'inChatSearchScreen',
      pathParameters: {'chatId': widget.groupId},
      queryParameters: {if (_group?.name != null) 'chatName': _group!.name!},
    );
  }

  Future<void> _leaveGroup() async {
    final name = _group?.name ?? 'Group';
    await AdminChatExitHandler.handleLeaveChat(
      context: context,
      chatId: widget.groupId,
      isCommunity: false,
      chatName: name,
    );
  }

  Future<void> _deleteGroup() async {
    final name = _group?.name ?? 'Group';
    await AdminChatExitHandler.handleDeleteOrDissolveChat(
      context: context,
      chatId: widget.groupId,
      isCommunity: false,
      chatName: name,
    );
  }

  Future<void> _blockGroup() async {
    HapticFeedback.mediumImpact();
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Block Group'),
            content: const Text(
              'Are you sure you want to block this group? You will be forcefully removed and will not receive messages from this group.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.error,
                  foregroundColor: colorScheme.onError,
                ),
                child: const Text('Block'),
              ),
            ],
          ),
        ) ??
        false;

    if (confirmed) {
      if (!mounted) return;
      AppSnackbar.loading(title: 'Blocking group...');
      try {
        await context.read<ChatProvider>().blockChatById(widget.groupId);
        AppSnackbar.hideLoading();
        AppSnackbar.success('Group blocked');
        if (mounted) Navigator.pop(context);
      } catch (e) {
        AppSnackbar.hideLoading();
        logE('Block group failed', error: e);
        AppSnackbar.error('Failed to block group.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          elevation: 0,
          leading: const BackButton(),
          backgroundColor: Colors.transparent,
        ),
        body: const Center(child: FuturisticLoadingIndicator()),
      );
    }

    if (_group == null) {
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(child: Text('Group not found')),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildSliverAppBar(theme),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildActionsRow(theme),
                  const SizedBox(height: 28),

                  if (_group!.description != null &&
                      _group!.description!.isNotEmpty) ...[
                    _buildSectionHeader(
                      'Objective',
                      colorScheme.primary,
                      theme,
                    ),
                    const SizedBox(height: 10),
                    _buildCardContainer(
                      theme: theme,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _group!.description!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                  ],

                  _buildSectionHeader('Management', colorScheme.primary, theme),
                  const SizedBox(height: 10),
                  _buildAdminSection(theme),

                  const SizedBox(height: 28),
                  _buildSectionHeader(
                    'Members (${_members.length})',
                    colorScheme.primary,
                    theme,
                  ),
                  const SizedBox(height: 10),
                  _buildMembersPreviewCard(theme),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _leaveGroup,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.orange,
                        side: BorderSide(
                          color: Colors.orange.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.exit_to_app_rounded, size: 18),
                      label: const Text(
                        'LEAVE',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _blockGroup,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorScheme.error,
                        side: BorderSide(
                          color: colorScheme.error.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text(
                        'BLOCK',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.of(context).padding.bottom + 20),
          ),
        ],
      ),
    );
  }

  Widget _buildSliverAppBar(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return SliverAppBar(
      expandedHeight: 250,
      pinned: true,
      stretch: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        color: colorScheme.onSurface,
        onPressed: () => Navigator.of(context).pop(),
      ),
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                colorScheme.primary.withValues(alpha: 0.12),
                colorScheme.surface.withValues(alpha: 0.05),
                theme.scaffoldBackgroundColor,
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.35),
                      width: 2.5,
                    ),
                  ),
                  child: UserAvatarCached(
                    imageUrl: _group!.avatar,
                    name: _group!.name ?? 'Group',
                    size: 96,
                    isGroup: true,
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _group!.name ?? 'Unnamed Group',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.7,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    'Group • ${_members.length} Members',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionsRow(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildActionButton(
          icon: Icons.person_add_rounded,
          label: 'Add',
          color: colorScheme.primary,
          containerColor: colorScheme.primaryContainer.withValues(alpha: 0.4),
          onTap: _addMembers,
          theme: theme,
        ),
        const SizedBox(width: 40),
        _buildActionButton(
          icon: Icons.search_rounded,
          label: 'Search',
          color: colorScheme.secondary,
          containerColor: colorScheme.secondaryContainer.withValues(alpha: 0.4),
          onTap: _openSearch,
          theme: theme,
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color containerColor,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: containerColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color accentColor, ThemeData theme) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 14,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title.toUpperCase(),
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: accentColor,
          ),
        ),
      ],
    );
  }

  Widget _buildCardContainer({
    required Widget child,
    required ThemeData theme,
  }) {
    final colorScheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: child,
    );
  }

  Widget _buildAdminSection(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return _buildCardContainer(
      theme: theme,
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.shield_outlined,
            title: 'Group Permissions & Settings',
            color: colorScheme.primary,
            onTap: () => context.pushNamed(
              'groupRulesScreen',
              pathParameters: {'groupId': widget.groupId},
            ),
            theme: theme,
          ),
          _buildDivider(theme),
          _buildSettingsTile(
            icon: Icons.block_rounded,
            title: 'Banned Users',
            color: colorScheme.error,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlockedUsersScreen(
                  chatId: widget.groupId,
                  isCommunity: false,
                ),
              ),
            ),
            theme: theme,
          ),
          if (_isAdmin) ...[
            _buildDivider(theme),
            _buildSettingsTile(
              icon: Icons.delete_forever_rounded,
              title: 'Delete & Dissolve Group',
              color: colorScheme.error,
              onTap: _deleteGroup,
              theme: theme,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    final colorScheme = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          size: 20,
        ),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
      ),
    );
  }

  Widget _buildMembersPreviewCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await context.pushNamed(
              'chatMembersScreen',
              pathParameters: {'chatId': widget.groupId},
            );
            if (mounted) {
              _loadData();
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  height: 40,
                  width: (_members.take(4).length * 28.0 + 14).clamp(
                    40.0,
                    140.0,
                  ),
                  child: Stack(
                    children: [
                      for (int i = 0; i < _members.take(4).length; i++)
                        Positioned(
                          left: i * 26.0,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.scaffoldBackgroundColor,
                                width: 2,
                              ),
                            ),
                            child: UserAvatarCached(
                              imageUrl:
                                  (_members[i]['user_profiles']
                                      as Map<String, dynamic>?)?['profile_url'],
                              name:
                                  (_members[i]['user_profiles']
                                      as Map<
                                        String,
                                        dynamic
                                      >?)?['display_name'] ??
                                  'Member',
                              size: 36,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_members.length} Members',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tap to view, add & manage members',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDivider(ThemeData theme) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
    );
  }
}
