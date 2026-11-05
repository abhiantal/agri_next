import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../model/chat_member_model.dart';
import '../providers/chat_message_provider.dart';
import '../widgets/common/user_avatar_cached.dart';
import '../widgets/members/member_role_badge.dart';

/// Standalone bottom sheet for chat / community member admin actions.
class MemberAdminBottomSheet extends StatelessWidget {
  final ChatMemberModel member;
  final ChatMessageProvider provider;
  final bool isCommunity;
  final String displayName;
  final VoidCallback onSetNickname;
  final VoidCallback onAssignRole;
  final VoidCallback onPromote;
  final VoidCallback onDemote;
  final VoidCallback onTransferOwnership;
  final VoidCallback onRemove;
  final VoidCallback onBan;

  const MemberAdminBottomSheet({
    super.key,
    required this.member,
    required this.provider,
    required this.isCommunity,
    required this.displayName,
    required this.onSetNickname,
    required this.onAssignRole,
    required this.onPromote,
    required this.onDemote,
    required this.onTransferOwnership,
    required this.onRemove,
    required this.onBan,
  });

  static Future<void> show({
    required BuildContext context,
    required ChatMemberModel member,
    required ChatMessageProvider provider,
    required bool isCommunity,
    required String displayName,
    required VoidCallback onSetNickname,
    required VoidCallback onAssignRole,
    required VoidCallback onPromote,
    required VoidCallback onDemote,
    required VoidCallback onTransferOwnership,
    required VoidCallback onRemove,
    required VoidCallback onBan,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) => MemberAdminBottomSheet(
        member: member,
        provider: provider,
        isCommunity: isCommunity,
        displayName: displayName,
        onSetNickname: onSetNickname,
        onAssignRole: onAssignRole,
        onPromote: onPromote,
        onDemote: onDemote,
        onTransferOwnership: onTransferOwnership,
        onRemove: onRemove,
        onBan: onBan,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bgColor = colorScheme.surface;

    return DraggableScrollableSheet(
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
                  StandardBottomSheetHeader(
                    title: displayName,
                    subtitle: member.username != null
                        ? '@${member.username}'
                        : null,
                    leading: UserAvatarCached(
                      imageUrl: member.avatarUrl,
                      name: displayName,
                      size: 40,
                    ),
                    trailing: MemberRoleBadge(role: member.role),
                    showDragHandle: true,
                    onClose: () => Navigator.pop(context),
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
                          subtitle:
                              member.settings.customTitle != null &&
                                  member.settings.customTitle!.isNotEmpty
                              ? 'Current: "${member.settings.customTitle}"'
                              : 'Add a custom title (e.g. Lead Designer, Mod)',
                          onTap: () {
                            Navigator.pop(context);
                            onSetNickname();
                          },
                        ),

                        // Action 2: Promote to Admin / Demote to Member
                        if (!member.role.isOwner && !member.role.isAdmin)
                          _buildCyberActionTile(
                            icon: Icons.star_rounded,
                            iconColor: const Color(0xFFFFB800),
                            title: 'Promote to Admin',
                            subtitle:
                                'Grant full admin and moderation privileges',
                            onTap: () {
                              Navigator.pop(context);
                              onPromote();
                            },
                          )
                        else if (!member.role.isOwner && member.role.isAdmin)
                          _buildCyberActionTile(
                            icon: Icons.person_outline_rounded,
                            iconColor: Colors.blueGrey,
                            title: 'Demote to Member',
                            subtitle:
                                'Revoke admin privileges and revert to member',
                            onTap: () {
                              Navigator.pop(context);
                              onDemote();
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
                              Navigator.pop(context);
                              onAssignRole();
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
                                'Make $displayName the primary Owner of this ${isCommunity ? 'community' : 'group'}',
                            onTap: () {
                              Navigator.pop(context);
                              onTransferOwnership();
                            },
                          ),

                        // Action 4: Remove Member
                        if (!member.role.isOwner)
                          _buildCyberActionTile(
                            icon: Icons.person_remove_rounded,
                            iconColor: Colors.orangeAccent,
                            title:
                                'Remove from ${isCommunity ? 'Community' : 'Group'}',
                            subtitle: 'Kick user out of this conversation',
                            onTap: () {
                              Navigator.pop(context);
                              onRemove();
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
                              Navigator.pop(context);
                              onBan();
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
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
      ),
    );
  }
}
