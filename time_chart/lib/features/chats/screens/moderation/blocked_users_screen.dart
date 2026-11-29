import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../../widgets/common/empty_state_illustration.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../widgets/common/user_avatar_cached.dart';
import '../../repositories/chat_repository.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import 'package:time_chart/features/chats/bottom_sheets/blocked_user_details_bottom_sheet.dart';

class BlockedUsersScreen extends StatefulWidget {
  final String? chatId;
  final bool isCommunity;

  const BlockedUsersScreen({super.key, this.chatId, this.isCommunity = false});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  bool _isLoading = true;
  bool _isAdmin = false;
  List<BannedUserViewData> _bannedUsers = [];

  bool get _isLocalMode => widget.chatId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadUsers();
    });
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      if (_isLocalMode) {
        final repo = context.read<ChatRepository>();
        final data = await repo.getBannedUsers(widget.chatId!);
        final isAdmin = await repo.isCurrentUserAdmin(widget.chatId!);

        final mapped = data.map((e) {
          final profile = e['user_profiles'] as Map<String, dynamic>? ?? {};
          return BannedUserViewData(
            userId: e['user_id'] as String,
            displayName: profile['full_name'] ?? 'Unknown User',
            username: profile['username'] ?? 'unknown',
            profileUrl: profile['profile_url'] ?? profile['avatar_url'],
            dateInfo: 'Banned from this ${_communityOrGroup()}',
          );
        }).toList();

        if (mounted) {
          setState(() {
            _bannedUsers = mapped;
            _isAdmin = isAdmin;
          });
        }
      } else {
        await context.read<FollowProvider>().loadBlockedUsers(refresh: true);
        if (mounted) {
          final users = context.read<FollowProvider>().blockedUsers;
          setState(() {
            _isAdmin = true;
            _bannedUsers = users
                .map(
                  (u) => BannedUserViewData(
                    userId: u.userId,
                    displayName: u.displayName,
                    username: u.username,
                    profileUrl: u.profileUrl,
                    dateInfo: 'Blocked ${u.followedTimeAgo}',
                  ),
                )
                .toList();
          });
        }
      }
    } catch (e, st) {
      logE('BlockedUsersScreen.loadUsers error', error: e, stackTrace: st);
      if (mounted) {
        AppSnackbar.error('Could not load blocked users.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _communityOrGroup() => widget.isCommunity ? 'Community' : 'Group';

  Future<void> _unblockUser(BannedUserViewData user) async {
    if (_isLocalMode && !_isAdmin) {
      AppSnackbar.error('Only admins can unban users');
      return;
    }
    try {
      final actionWord = _isLocalMode ? 'unban' : 'unblock';
      final colorScheme = Theme.of(context).colorScheme;
      final confirmed =
          await showDialog<bool>(
            context: context,
            builder: (dialogCtx) => AlertDialog(
              title: Text('${_capitalize(actionWord)} User'),
              content: Text(
                'Are you sure you want to $actionWord ${user.displayName}?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogCtx, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                  ),
                  child: Text(_capitalize(actionWord)),
                ),
              ],
            ),
          ) ??
          false;

      if (confirmed) {
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        AppSnackbar.loading(title: '${_capitalize(actionWord)}ing...');

        if (_isLocalMode) {
          await context.read<ChatRepository>().unbanUser(
            widget.chatId!,
            user.userId,
          );
        } else {
          await context.read<FollowProvider>().unblockUser(user.userId);
        }

        if (!mounted) {
          AppSnackbar.hideLoading();
          return;
        }
        await _loadUsers();

        AppSnackbar.hideLoading();
        AppSnackbar.success(
          '${user.displayName} $actionWord'
          'ed',
        );
      }
    } catch (e, st) {
      AppSnackbar.hideLoading();
      logE('BlockedUsersScreen.unblockUser error', error: e, stackTrace: st);
      AppSnackbar.error('Failed to action user');
    }
  }

  void _showUserDetails(BannedUserViewData user) {
    BlockedUserDetailsBottomSheet.show(
      context,
      user: user,
      actionName: _isLocalMode ? 'Unban' : 'Unblock',
      canUnblock: _isAdmin,
      onUnblock: () => _unblockUser(user),
    );
  }

  String _capitalize(String s) =>
      s.isNotEmpty ? '${s[0].toUpperCase()}${s.substring(1)}' : s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = _isLocalMode ? 'Banned Users' : 'Blocked Users';
    final emptyDesc = _isLocalMode
        ? 'Users banned from this ${_communityOrGroup()} will appear here'
        : 'Users you block will appear here';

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
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : _bannedUsers.isEmpty
          ? EmptyStateIllustration(
              type: EmptyStateType.custom,
              icon: Icons.block_rounded,
              title: 'No $title',
              description: emptyDesc,
              compact: true,
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount:
                  _bannedUsers.length + (!_isAdmin && _isLocalMode ? 1 : 0),
              itemBuilder: (context, index) {
                if (!_isAdmin && _isLocalMode && index == 0) {
                  final isDark = theme.brightness == Brightness.dark;
                  final warnFg = isDark
                      ? const Color(0xFFFBBF24)
                      : const Color(0xFF92400E);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lock_rounded, color: warnFg, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Read-Only View: ${_communityOrGroup()} members can view banned users, but only admins can unban.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: warnFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final userIndex = !_isAdmin && _isLocalMode ? index - 1 : index;
                final user = _bannedUsers[userIndex];
                return _BlockedUserCard(
                  user: user,
                  actionName: _isLocalMode ? 'Unban' : 'Unblock',
                  canUnblock: _isAdmin,
                  onTap: () => _showUserDetails(user),
                  onUnblock: () => _unblockUser(user),
                  colorScheme: colorScheme,
                );
              },
            ),
    );
  }
}

class _BlockedUserCard extends StatelessWidget {
  final BannedUserViewData user;
  final String actionName;
  final bool canUnblock;
  final VoidCallback onTap;
  final VoidCallback onUnblock;
  final ColorScheme colorScheme;

  const _BlockedUserCard({
    required this.user,
    required this.actionName,
    this.canUnblock = true,
    required this.onTap,
    required this.onUnblock,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.1)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Stack(
                children: [
                  UserAvatarCached(
                    imageUrl: user.profileUrl,
                    name: user.displayName,
                    size: 56,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: colorScheme.error,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colorScheme.surface,
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.block_rounded,
                        size: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@${user.username}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.help_outline_rounded,
                          size: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          user.dateInfo,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (canUnblock)
                FilledButton(
                  onPressed: onUnblock,
                  style: FilledButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                  child: Text(actionName),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    'Banned',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
