// ============================================================
// FILE: lib/features/chat/widgets/members/member_tile.dart
// PURPOSE: Single member row with avatar, name, role, actions
// STYLE: WhatsApp-style member tile
// DEPENDENCIES: user_avatar_cached.dart, member_role_badge.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';

import 'package:provider/provider.dart';
import '../../../../../widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import '../../providers/chat_message_provider.dart';
import '../../bottom_sheets/member_admin_bottom_sheet.dart';
import '../common/user_avatar_cached.dart';
import 'member_role_badge.dart';

enum MemberAction {
  manage,
  setNickname,
  assignRole,
  promote,
  demote,
  remove,
  block,
}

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
    final followProvider = Provider.of<FollowProvider?>(context);

    return Consumer<ChatMessageProvider>(
      builder: (context, provider, _) {
        final isMe = member.userId == provider.currentUserId;
        final isOnline = provider.isUserOnline(member.userId);
        final isAdmin = member.role.isAdmin;
        final isOwner = member.role.isOwner;
        final hasCustomTitle =
            member.settings.customTitle != null &&
            member.settings.customTitle!.trim().isNotEmpty;

        final followCategory =
            (!isMe && member.userId.isNotEmpty && followProvider != null)
            ? () {
                final followState = followProvider.getButtonState(
                  member.userId,
                );
                return UserFollowCategory.fromStatusCheck(
                  iFollow: followState.isFollowing,
                  theyFollow: followState.theyFollow,
                  isMutual: followState.isMutual,
                );
              }()
            : UserFollowCategory.none;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: (isDark ? Colors.white : Colors.black).withValues(
              alpha: 0.025,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isMe
                  ? colorScheme.primary.withValues(alpha: 0.3)
                  : (isDark ? Colors.white : Colors.black).withValues(
                      alpha: 0.05,
                    ),
              width: 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap:
                  onTap ??
                  (showActions && !isMe
                      ? () => _showFuturisticAdminSheet(context, provider)
                      : null),
              onLongPress:
                  onLongPress ??
                  (showActions && !isMe
                      ? () => _showFuturisticAdminSheet(context, provider)
                      : null),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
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
                                  color: const Color(
                                    0xFFFFB800,
                                  ).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  spreadRadius: 1,
                                )
                              else if (isAdmin)
                                BoxShadow(
                                  color: const Color(
                                    0xFF00E5FF,
                                  ).withValues(alpha: 0.35),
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
                              showFollowRing:
                                  !isMe &&
                                  followCategory != UserFollowCategory.none,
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
                                    color: isMe
                                        ? colorScheme.primary
                                        : colorScheme.onSurface,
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
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.4,
                                      ),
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
                          if (member.username != null &&
                              member.username!.isNotEmpty)
                            Text(
                              '@${member.username}',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.75,
                                ),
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
                                        Colors.purpleAccent.withValues(
                                          alpha: 0.2,
                                        ),
                                        Colors.deepPurpleAccent.withValues(
                                          alpha: 0.1,
                                        ),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.purpleAccent.withValues(
                                        alpha: 0.45,
                                      ),
                                      width: 1,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.purpleAccent.withValues(
                                          alpha: 0.2,
                                        ),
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
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.purpleAccent
                                              : theme.colorScheme.secondary,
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
                          color: (isDark ? Colors.white : Colors.black)
                              .withValues(alpha: 0.04),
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
    MemberAdminBottomSheet.show(
      context: context,
      member: member,
      provider: provider,
      isCommunity: isCommunity,
      displayName: _getDisplayName(),
      onSetNickname: () => _showNicknameDialog(context, provider),
      onAssignRole: () => _showAssignRoleDialog(context, provider),
      onPromote: () => _showConfirmDialog(
        context,
        'Promote to Admin',
        'Promote ${_getDisplayName()} to Admin?',
        () async {
          await provider.promoteMember(member.userId);
          if (context.mounted) {
            AppSnackbar.success('${_getDisplayName()} promoted to Admin');
          }
        },
      ),
      onDemote: () => _showConfirmDialog(
        context,
        'Demote to Member',
        'Demote ${_getDisplayName()} to regular Member?',
        () async {
          await provider.demoteMember(member.userId);
          if (context.mounted) {
            AppSnackbar.success('${_getDisplayName()} demoted to Member');
          }
        },
      ),
      onTransferOwnership: () => _showConfirmDialog(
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
      ),
      onRemove: () => _showConfirmDialog(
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
      ),
      onBan: () => _showConfirmDialog(
        context,
        'Ban & Block Member',
        'Ban and block ${_getDisplayName()}? They will be forcefully removed.',
        () async {
          await provider.banMember(member.userId);
          if (context.mounted) {
            AppSnackbar.success('${_getDisplayName()} banned');
          }
        },
      ),
    );
  }

  void _showNicknameDialog(BuildContext context, ChatMessageProvider provider) {
    final controller = TextEditingController(
      text: member.settings.customTitle ?? '',
    );
    final presets = [
      'Founder',
      'Security Sentinel',
      'VIP Member',
      'Lead Designer',
      'Strategist',
      'AI Core',
    ];
    final theme = Theme.of(context);
    final accentColor = theme.brightness == Brightness.dark
        ? Colors.purpleAccent
        : theme.colorScheme.secondary;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Row(
              children: [
                Icon(Icons.badge_rounded, color: accentColor),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Set Designation / Nickname',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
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
                  Text(
                    'QUICK PRESETS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ...presets.map(
                        (preset) => ActionChip(
                          label: Text(
                            preset,
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () {
                            controller.text = preset;
                          },
                        ),
                      ),
                      ActionChip(
                        label: Text(
                          'Clear',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.error,
                          ),
                        ),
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
                  try {
                    await provider.setMemberCustomTitle(
                      member.userId,
                      newTitle,
                    );
                    if (context.mounted) {
                      AppSnackbar.success(
                        newTitle.isNotEmpty
                            ? 'Designation set to "$newTitle"'
                            : 'Designation cleared',
                      );
                    }
                  } catch (e) {
                    logE('Set custom title error', error: e);
                    if (context.mounted) {
                      AppSnackbar.error('Failed to update designation.');
                    }
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(controller.dispose);
  }

  void _showAssignRoleDialog(
    BuildContext context,
    ChatMessageProvider provider,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Assign Role',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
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
                  leading: const Icon(
                    Icons.shield_rounded,
                    color: Color(0xFF00E5FF),
                  ),
                  title: const Text(
                    'Admin',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Can manage members, settings & moderation',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: member.role == ChatMemberRole.admin
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF00E5FF),
                        )
                      : null,
                  onTap: () async {
                    Navigator.pop(dialogContext);
                    try {
                      await provider.assignMemberRole(member.userId, 'admin');
                      if (context.mounted) {
                        AppSnackbar.success(
                          '${_getDisplayName()} assigned as Admin',
                        );
                      }
                    } catch (e) {
                      logE('Assign Admin role error', error: e);
                      if (context.mounted) {
                        AppSnackbar.error('Failed to assign Admin role');
                      }
                    }
                  },
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  leading: const Icon(
                    Icons.person_rounded,
                    color: Colors.blueGrey,
                  ),
                  title: const Text(
                    'Member',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Standard participant with messaging access',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: member.role == ChatMemberRole.member
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: Colors.green,
                        )
                      : null,
                  onTap: () async {
                    Navigator.pop(dialogContext);
                    try {
                      await provider.assignMemberRole(member.userId, 'member');
                      if (context.mounted) {
                        AppSnackbar.success(
                          '${_getDisplayName()} assigned as Member',
                        );
                      }
                    } catch (e) {
                      logE('Assign Member role error', error: e);
                      if (context.mounted) {
                        AppSnackbar.error('Failed to assign Member role');
                      }
                    }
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
