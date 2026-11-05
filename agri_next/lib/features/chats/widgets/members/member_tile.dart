// ============================================================
// FILE: lib/features/chat/widgets/members/member_tile.dart
// PURPOSE: Single member row with avatar, name, role, actions
// STYLE: WhatsApp-style member tile
// DEPENDENCIES: user_avatar_cached.dart, member_role_badge.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:agri_next/features/chats/model/chat_member_model.dart';

import 'package:provider/provider.dart';
import '../../../../../widgets/app_snackbar.dart';
import 'package:agri_next/widgets/logger.dart';
import '../../providers/chat_message_provider.dart';
import '../common/user_avatar_cached.dart';
import 'member_role_badge.dart';

enum MemberAction { manage, setNickname, assignRole, promote, demote, remove, block }

class MemberTile extends StatelessWidget {
  final ChatMemberModel member;
  final bool isGroup;
  final bool isCommunity;
  final bool showRole;
  final bool showActions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const MemberTile({
    super.key,
    required this.member,
    this.isGroup = true,
    this.isCommunity = false,
    this.showRole = true,
    this.showActions = true,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const followCategory = UserFollowCategory.none;

    return Consumer<ChatMessageProvider>(
      builder: (context, provider, _) {
        final isMe = member.userId == provider.currentUserId;
        final isOnline = provider.isUserOnline(member.userId);
        final isAdmin = member.role.isAdmin;
        final isOwner = member.role.isOwner;
        final hasCustomTitle = member.settings.customTitle != null &&
            member.settings.customTitle!.trim().isNotEmpty;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.025),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isMe
                  ? colorScheme.primary.withValues(alpha: 0.3)
                  : (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
              width: 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap ?? (showActions && !isMe ? () => _showFuturisticAdminSheet(context, provider) : null),
              onLongPress: onLongPress ?? (showActions && !isMe ? () => _showFuturisticAdminSheet(context, provider) : null),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    // Avatar with Cyber Glow and Follow Ring
                    Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              if (isOwner)
                                BoxShadow(
                                  color: const Color(0xFFFFB800).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  spreadRadius: 1,
                                )
                              else if (isAdmin)
                                BoxShadow(
                                  color: const Color(0xFF00E5FF).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  spreadRadius: 1,
                                ),
                            ],
                          ),
                          child: GestureDetector(
                            onTap: () {
                              if (!isMe && member.userId.isNotEmpty) {
                                HapticFeedback.lightImpact();
                                context.pushNamed(
                                  'otherUserProfileScreen',
                                  pathParameters: {'userId': member.userId},
                                );
                              }
                            },
                            child: UserAvatarCached(
                              imageUrl: member.avatarUrl,
                              name: _getDisplayName(),
                              size: 46,
                              followCategory: followCategory,
                              showFollowRing: !isMe && followCategory != UserFollowCategory.none,
                            ),
                          ),
                        ),
                        if (isOnline)
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: const Color(0xFF22C55E),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.scaffoldBackgroundColor,
                                  width: 2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0xFF22C55E),
                                    blurRadius: 6,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),

                    // Name, username, role badges & designations
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _getDisplayName(),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: isMe ? colorScheme.primary : colorScheme.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isMe) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(alpha: 0.4),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    'YOU',
                                    style: TextStyle(
                                      color: colorScheme.primary,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 9.5,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          if (member.username != null && member.username!.isNotEmpty)
                            Text(
                              '@${member.username}',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (showRole && (isAdmin || isOwner))
                                MemberRoleBadge(role: member.role),
                              if (hasCustomTitle)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.purpleAccent.withValues(alpha: 0.2),
                                        Colors.deepPurpleAccent.withValues(alpha: 0.1),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.purpleAccent.withValues(alpha: 0.45),
                                      width: 1,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.purpleAccent.withValues(alpha: 0.2),
                                        blurRadius: 6,
                                        spreadRadius: -1,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 11,
                                        color: Colors.purpleAccent,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        member.settings.customTitle!,
                                        style: const TextStyle(
                                          color: Colors.purpleAccent,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Admin Action Button
                    if (showActions && !isMe)
                      Container(
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            _showFuturisticAdminSheet(context, provider);
                          },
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

  String _getDisplayName() {
    if (member.fullName != null && member.fullName!.trim().isNotEmpty) {
      return member.fullName!;
    }
    if (member.username != null && member.username!.trim().isNotEmpty) {
      return member.username!;
    }
    if (member.userId.length >= 6) {
      return 'User ${member.userId.substring(0, 6)}';
    }
    return 'Member';
  }

  void _showFuturisticAdminSheet(
    BuildContext context,
    ChatMessageProvider provider,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? Colors.black : theme.scaffoldBackgroundColor;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        expand: false,
        builder: (sheetInnerContext, scrollController) {
          final bottomPadding = MediaQuery.of(sheetInnerContext).padding.bottom;
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: Material(
              color: bgColor,
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // Handle pill
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 8),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header (Grey elevated container)
                    Container(
                      color: colorScheme.surfaceContainer,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(
                        children: [
                          UserAvatarCached(
                            imageUrl: member.avatarUrl,
                            name: _getDisplayName(),
                            size: 52,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _getDisplayName(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (member.username != null)
                                  Text(
                                    '@${member.username}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colorScheme.primary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          MemberRoleBadge(role: member.role),
                          const SizedBox(width: 6),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: Icon(
                              Icons.close,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),

                    Divider(
                      height: 1,
                      color: colorScheme.outline.withValues(alpha: 0.15),
                    ),

                    // Action List
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: EdgeInsets.only(
                          top: 8,
                          bottom: bottomPadding + 20,
                        ),
                        children: [
                          // Action 1: Set Designation / Nickname
                    _buildCyberActionTile(
                      icon: Icons.badge_rounded,
                      iconColor: Colors.purpleAccent,
                      title: 'Set Nickname / Designation',
                      subtitle: member.settings.customTitle != null && member.settings.customTitle!.isNotEmpty
                          ? 'Current: "${member.settings.customTitle}"'
                          : 'Add a custom title (e.g. Lead Designer, Mod)',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _showNicknameDialog(context, provider);
                      },
                    ),

                    // Action 2: Promote to Admin / Demote to Member
                    if (!member.role.isOwner && !member.role.isAdmin)
                      _buildCyberActionTile(
                        icon: Icons.star_rounded,
                        iconColor: const Color(0xFFFFB800),
                        title: 'Promote to Admin',
                        subtitle: 'Grant full admin and moderation privileges',
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _showConfirmDialog(
                            context,
                            'Promote to Admin',
                            'Promote ${_getDisplayName()} to Admin?',
                            () async {
                              await provider.promoteMember(member.userId);
                              if (context.mounted) {
                                AppSnackbar.success('${_getDisplayName()} promoted to Admin');
                              }
                            },
                          );
                        },
                      )
                    else if (!member.role.isOwner && member.role.isAdmin)
                      _buildCyberActionTile(
                        icon: Icons.person_outline_rounded,
                        iconColor: Colors.blueGrey,
                        title: 'Demote to Member',
                        subtitle: 'Revoke admin privileges and revert to member',
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _showConfirmDialog(
                            context,
                            'Demote to Member',
                            'Demote ${_getDisplayName()} to regular Member?',
                            () async {
                              await provider.demoteMember(member.userId);
                              if (context.mounted) {
                                AppSnackbar.success('${_getDisplayName()} demoted to Member');
                              }
                            },
                          );
                        },
                      ),

                    // Action 3: Assign Role modal
                    if (!member.role.isOwner)
                      _buildCyberActionTile(
                        icon: Icons.shield_rounded,
                        iconColor: const Color(0xFF00E5FF),
                        title: 'Assign Role & Permissions',
                        subtitle: 'Choose role from selection list',
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _showAssignRoleDialog(context, provider);
                        },
                      ),

                    // Action 3.5: Transfer Ownership
                    if (!member.role.isOwner &&
                        (provider.myMembership?.role.isOwner == true ||
                            provider.myMembership?.role.isAdmin == true))
                      _buildCyberActionTile(
                        icon: Icons.workspace_premium_rounded,
                        iconColor: const Color(0xFFFFB800),
                        title: 'Transfer Ownership',
                        subtitle:
                            'Make ${_getDisplayName()} the primary Owner of this ${isCommunity ? 'community' : 'group'}',
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _showConfirmDialog(
                            context,
                            'Transfer Ownership',
                            'Transfer full ownership to ${_getDisplayName()}? They will become the primary owner.',
                            () async {
                              await provider.transferOwnership(member.userId);
                              if (context.mounted) {
                                AppSnackbar.success(
                                  'Ownership transferred to ${_getDisplayName()}',
                                );
                              }
                            },
                          );
                        },
                      ),

                    // Action 4: Remove Member
                    if (!member.role.isOwner)
                      _buildCyberActionTile(
                        icon: Icons.person_remove_rounded,
                        iconColor: Colors.orangeAccent,
                        title: 'Remove from ${isCommunity ? 'Community' : 'Group'}',
                        subtitle: 'Kick user out of this conversation',
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _showConfirmDialog(
                            context,
                            'Remove Member',
                            'Remove ${_getDisplayName()} from the ${isCommunity ? 'community' : 'group'}?',
                            () async {
                              await provider.removeMember(member.userId);
                              if (context.mounted) {
                                AppSnackbar.success(
                                  '${_getDisplayName()} removed from ${isCommunity ? 'community' : 'group'}',
                                );
                              }
                            },
                          );
                        },
                      ),

                    // Action 5: Ban & Block Member
                    if (!member.role.isOwner)
                      _buildCyberActionTile(
                        icon: Icons.block_rounded,
                        iconColor: Colors.redAccent,
                        title: 'Ban & Force-Remove User',
                        subtitle: 'Permanently block from re-joining',
                        isDanger: true,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _showConfirmDialog(
                            context,
                            'Ban & Block Member',
                            'Ban and block ${_getDisplayName()}? They will be forcefully removed.',
                            () async {
                              await provider.banMember(member.userId);
                              if (context.mounted) {
                                AppSnackbar.success('${_getDisplayName()} banned');
                              }
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
        },
      ),
    );
  }

  Widget _buildCyberActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: iconColor.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14.5,
            color: isDanger ? Colors.redAccent : null,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
      ),
    );
  }

  void _showNicknameDialog(
    BuildContext context,
    ChatMessageProvider provider,
  ) {
    final controller = TextEditingController(
      text: member.settings.customTitle ?? '',
    );
    final presets = ['Founder', 'Security Sentinel', 'VIP Member', 'Lead Designer', 'Strategist', 'AI Core'];

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Row(
              children: [
                Icon(Icons.badge_rounded, color: Colors.purpleAccent),
                SizedBox(width: 10),
                Text('Set Designation / Nickname', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Assign a custom title or nickname for ${_getDisplayName()}:',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'e.g. Lead Designer, Mod, Sentinel',
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'QUICK PRESETS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: Colors.purpleAccent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ...presets.map(
                        (preset) => ActionChip(
                          label: Text(preset, style: const TextStyle(fontSize: 11)),
                          onPressed: () {
                            controller.text = preset;
                          },
                        ),
                      ),
                      ActionChip(
                        label: const Text('Clear', style: TextStyle(fontSize: 11, color: Colors.redAccent)),
                        onPressed: () {
                          controller.clear();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final newTitle = controller.text.trim();
                  Navigator.pop(dialogContext);
                  await provider.setMemberCustomTitle(member.userId, newTitle);
                  if (context.mounted) {
                    AppSnackbar.success(
                      newTitle.isNotEmpty
                          ? 'Designation set to "$newTitle"'
                          : 'Designation cleared',
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAssignRoleDialog(
    BuildContext context,
    ChatMessageProvider provider,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Assign Role', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.4),
                ),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  leading: const Icon(Icons.shield_rounded, color: Color(0xFF00E5FF)),
                  title: const Text('Admin', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Can manage members, settings & moderation', style: TextStyle(fontSize: 12)),
                  trailing: member.role == ChatMemberRole.admin ? const Icon(Icons.check_circle_rounded, color: Color(0xFF00E5FF)) : null,
                  onTap: () {
                    Navigator.pop(dialogContext);
                    provider.assignMemberRole(member.userId, 'admin');
                    AppSnackbar.success('${_getDisplayName()} assigned as Admin');
                  },
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.grey.withValues(alpha: 0.3),
                ),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  leading: const Icon(Icons.person_rounded, color: Colors.blueGrey),
                  title: const Text('Member', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Standard participant with messaging access', style: TextStyle(fontSize: 12)),
                  trailing: member.role == ChatMemberRole.member ? const Icon(Icons.check_circle_rounded, color: Colors.green) : null,
                  onTap: () {
                    Navigator.pop(dialogContext);
                    provider.assignMemberRole(member.userId, 'member');
                    AppSnackbar.success('${_getDisplayName()} assigned as Member');
                  },
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showConfirmDialog(
    BuildContext context,
    String title,
    String message,
    Future<void> Function() onConfirm,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await onConfirm();
      } catch (e) {
        logE('Member action error', error: e);
        if (context.mounted) {
          AppSnackbar.error('Action failed. Please try again.');
        }
      }
    }
  }
}
