// ============================================================
// FILE: lib/notifications/presentation/widgets/notification_item.dart
// Clean, seamless notification item styled like ChatListTile:
//   • Transparent default background (sits on scaffold background)
//   • Subtle highlight container for unread notifications
//   • 48px rounded avatar/category leading icon
//   • Bottom hairline border
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:time_chart/notifications/presentation/models/notification_model.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifications/core/notification_text_registry.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';

class NotificationItem extends StatelessWidget {
  final NotificationModel notification;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const NotificationItem({
    super.key,
    required this.notification,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final displayTitle = _resolveDisplayTitle(notification);

    return Dismissible(
      key: Key('notif_${notification.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: colorScheme.error.withValues(alpha: 0.15),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.delete_outline_rounded,
              color: colorScheme.error,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              'Delete',
              style: TextStyle(
                color: colorScheme.error,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
      onDismissed: (_) {
        HapticFeedback.mediumImpact();
        onDelete();
      },
      child: Container(
        decoration: BoxDecoration(
          color: notification.isRead
              ? Colors.transparent
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          border: Border(
            bottom: BorderSide(
              color: colorScheme.outline.withValues(alpha: 0.08),
              width: 0.5,
            ),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            splashColor: colorScheme.primary.withValues(alpha: 0.05),
            highlightColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLeading(context),
                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: notification.isRead
                                      ? FontWeight.w600
                                      : FontWeight.w700,
                                  fontSize: 14.5,
                                  color: colorScheme.onSurface,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _formatDate(notification.createdAt),
                              style: TextStyle(
                                color: notification.isRead
                                    ? colorScheme.onSurfaceVariant.withValues(alpha: 0.6)
                                    : colorScheme.primary,
                                fontWeight: notification.isRead
                                    ? FontWeight.w400
                                    : FontWeight.w600,
                                fontSize: 11.5,
                              ),
                            ),
                            if (!notification.isRead) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                onDelete();
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          notification.body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
                            height: 1.35,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _resolveDisplayTitle(NotificationModel notif) {
    final rawTitle = notif.title.trim();
    if (rawTitle.isNotEmpty && rawTitle.contains('·')) {
      return rawTitle;
    }

    final copy = NotificationContentBuilder.build(
      typeValue: notif.type,
      itemName: rawTitle.isNotEmpty && rawTitle.toLowerCase() != 'notification' ? rawTitle : '',
      extra: notif.payload,
    );
    return copy.title;
  }

  bool _isValidHttpUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Widget _buildLeading(BuildContext context) {
    final theme = Theme.of(context);

    if (notification.hasPersonAvatar) {
      final avatarUrl = notification.senderAvatar;
      if (avatarUrl != null && _isValidHttpUrl(avatarUrl)) {
        return Stack(
          children: [
            UserAvatarCached(
              imageUrl: avatarUrl,
              name: notification.senderName,
              size: 46,
            ),
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: _getCategoryColor(notification.type),
                  shape: BoxShape.circle,
                  border: Border.all(color: theme.colorScheme.surface, width: 1.5),
                ),
                child: Icon(
                  _getCategoryIcon(notification.type),
                  size: 8,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      }
    }

    final color = _getCategoryColor(notification.type);
    final icon = _getCategoryIcon(notification.type);

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }

  IconData _getCategoryIcon(String typeStr) {
    final t = typeStr.toLowerCase();
    if (t.contains('leaderboard')) {
      return Icons.leaderboard_rounded;
    }
    if (t.contains('competition') || t.contains('battle')) {
      return Icons.emoji_events_outlined;
    }
    if (t.contains('chat') || t.contains('message') || t.contains('msg')) {
      return Icons.chat_bubble_outline_rounded;
    }
    if (t.contains('long_goal') || t.contains('goal') || t.contains('milestone')) {
      return Icons.star_border_purple500_rounded;
    }
    if (t.contains('bucket')) {
      return Icons.shopping_bag_outlined;
    }
    if (t.contains('task') || t.contains('remind') || t.contains('overdue')) {
      return Icons.checklist_rtl_rounded;
    }
    if (t.contains('ai') || t.contains('gpt') || t.contains('token')) {
      return Icons.auto_awesome_outlined;
    }
    if (t.contains('like') ||
        t.contains('love') ||
        t.contains('react') ||
        t.contains('social')) {
      return Icons.favorite_outline_rounded;
    }
    if (t.contains('comment') || t.contains('reply')) {
      return Icons.add_comment_outlined;
    }
    if (t.contains('follow')) {
      return Icons.person_add_alt_1_outlined;
    }
    if (t.contains('mentor') || t.contains('learn') || t.contains('mentee')) {
      return Icons.school_outlined;
    }
    if (t.contains('diary')) {
      return Icons.menu_book_rounded;
    }
    if (t.contains('analytic') ||
        t.contains('insight') ||
        t.contains('weekly_progress') ||
        t.contains('dashboard')) {
      return Icons.analytics_outlined;
    }
    if (t.contains('system') ||
        t.contains('announcement') ||
        t.contains('maintenance')) {
      return Icons.shield_outlined;
    }
    return Icons.notifications_none_rounded;
  }

  Color _getCategoryColor(String typeStr) {
    final type = NotificationType.fromString(typeStr);
    final data = NotificationTextRegistry.getDisplayData(type);
    if (data != null && data.colorHex.isNotEmpty) {
      final hex = data.colorHex.replaceAll('#', '');
      if (hex.length == 6) {
        return Color(int.parse('FF$hex', radix: 16));
      }
    }

    final t = typeStr.toLowerCase();
    if (t.contains('leaderboard')) return const Color(0xFFFFD700);
    if (t.contains('competition') || t.contains('battle')) return const Color(0xFF6366F1);
    if (t.contains('chat') || t.contains('message') || t.contains('msg')) {
      return const Color(0xFF00C6FF);
    }
    if (t.contains('long_goal') || t.contains('goal') || t.contains('milestone')) {
      return const Color(0xFFFF9900);
    }
    if (t.contains('bucket')) {
      return const Color(0xFFFF5E36);
    }
    if (t.contains('task') || t.contains('remind') || t.contains('overdue')) {
      return const Color(0xFF00E676);
    }
    if (t.contains('ai') || t.contains('gpt') || t.contains('token')) {
      return const Color(0xFFD500F9);
    }
    if (t.contains('like') ||
        t.contains('love') ||
        t.contains('react') ||
        t.contains('social')) {
      return const Color(0xFFFF2D55);
    }
    if (t.contains('comment') || t.contains('reply')) {
      return const Color(0xFF00BFA5);
    }
    if (t.contains('follow')) {
      return const Color(0xFFFF4081);
    }
    if (t.contains('mentor') || t.contains('learn')) {
      return const Color(0xFF3F51B5);
    }
    if (t.contains('analytic') ||
        t.contains('insight') ||
        t.contains('weekly_progress') ||
        t.contains('dashboard')) {
      return const Color(0xFFEC4899);
    }
    if (t.contains('system') ||
        t.contains('announcement') ||
        t.contains('maintenance')) {
      return const Color(0xFF78909C);
    }
    return const Color(0xFF607D8B);
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.isNegative) {
      if (diff.inMinutes.abs() < 2) return 'now';
      if (diff.inHours.abs() < 24) return TimePickerHelper.formatTimeString(date);
      return DateFormat('MMM d').format(date.toLocal());
    }

    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return DateFormat('MMM d').format(date.toLocal());
  }
}
