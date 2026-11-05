import 'package:flutter/material.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class BannedUserViewData {
  final String userId;
  final String displayName;
  final String username;
  final String? profileUrl;
  final String dateInfo;

  BannedUserViewData({
    required this.userId,
    required this.displayName,
    required this.username,
    this.profileUrl,
    required this.dateInfo,
  });
}

/// Standalone bottom sheet for viewing details of a blocked/banned user.
class BlockedUserDetailsBottomSheet extends StatelessWidget {
  final BannedUserViewData user;
  final String actionName;
  final bool canUnblock;
  final VoidCallback onUnblock;

  const BlockedUserDetailsBottomSheet({
    super.key,
    required this.user,
    required this.actionName,
    this.canUnblock = true,
    required this.onUnblock,
  });

  static Future<void> show(
    BuildContext context, {
    required BannedUserViewData user,
    required String actionName,
    bool canUnblock = true,
    required VoidCallback onUnblock,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlockedUserDetailsBottomSheet(
        user: user,
        actionName: actionName,
        canUnblock: canUnblock,
        onUnblock: onUnblock,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StandardBottomSheetHeader(
            title: 'User Details',
            leading: Icon(
              Icons.block_rounded,
              color: colorScheme.error,
              size: 20,
            ),
            onClose: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Stack(
                  children: [
                    UserAvatarCached(
                      imageUrl: user.profileUrl,
                      name: user.displayName,
                      size: 80,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: colorScheme.error,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.block_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  user.displayName,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '@${user.username}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                _buildInfoRow(
                  'Details',
                  user.dateInfo,
                  Icons.help_outline_rounded,
                  colorScheme,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ),
                    if (canUnblock) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            Navigator.pop(context);
                            onUnblock();
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.primary,
                          ),
                          child: Text(actionName),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value,
    IconData icon,
    ColorScheme colorScheme,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
