// ============================================================
// FILE: lib/features/chat/widgets/members/member_role_badge.dart
// PURPOSE: Badge showing member role (owner, admin, moderator)
// STYLE: Color-coded badge with icon
// DEPENDENCIES: chat_member_model.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';

class MemberRoleBadge extends StatelessWidget {
  final ChatMemberRole role;
  final bool compact;
  final double size;

  const MemberRoleBadge({
    super.key,
    required this.role,
    this.compact = false,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    if (role == ChatMemberRole.member) return const SizedBox.shrink();

    final config = _getRoleConfig();

    if (compact) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: config.color.withValues(alpha: 0.18),
          shape: BoxShape.circle,
          border: Border.all(
            color: config.color.withValues(alpha: 0.6),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: config.color.withValues(alpha: 0.35),
              blurRadius: 6,
              spreadRadius: 0.5,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(config.icon, size: size * 0.65, color: config.color),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            config.color.withValues(alpha: 0.22),
            config.color.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: config.color.withValues(alpha: 0.5),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: config.color.withValues(alpha: 0.25),
            blurRadius: 8,
            spreadRadius: -1,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: 12, color: config.color),
          const SizedBox(width: 4),
          Text(
            config.label.toUpperCase(),
            style: TextStyle(
              color: config.color,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  _RoleConfig _getRoleConfig() {
    switch (role) {
      case ChatMemberRole.owner:
        return const _RoleConfig(
          label: 'Owner',
          icon: Icons.workspace_premium_rounded,
          color: Color(0xFFFFB800),
        );
      case ChatMemberRole.admin:
        return const _RoleConfig(
          label: 'Admin',
          icon: Icons.shield_rounded,
          color: Color(0xFF00E5FF),
        );
      case ChatMemberRole.member:
        return const _RoleConfig(
          label: 'Member',
          icon: Icons.person_rounded,
          color: Color(0xFF94A3B8),
        );
    }
  }
}

class _RoleConfig {
  final String label;
  final IconData icon;
  final Color color;

  const _RoleConfig({
    required this.label,
    required this.icon,
    required this.color,
  });
}

/// Role badge with dropdown for role selection
class RoleSelectorBadge extends StatelessWidget {
  final ChatMemberRole currentRole;
  final bool canEdit;
  final Function(ChatMemberRole)? onRoleSelected;

  const RoleSelectorBadge({
    super.key,
    required this.currentRole,
    this.canEdit = false,
    this.onRoleSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (!canEdit) {
      return MemberRoleBadge(role: currentRole, compact: true);
    }

    return PopupMenuButton<ChatMemberRole>(
      onSelected: onRoleSelected,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MemberRoleBadge(role: currentRole, compact: true),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 16,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
      itemBuilder: (context) => [
        const PopupMenuItem(value: ChatMemberRole.admin, child: Text('Admin')),
        const PopupMenuItem(
          value: ChatMemberRole.member,
          child: Text('Member'),
        ),
      ],
    );
  }
}
