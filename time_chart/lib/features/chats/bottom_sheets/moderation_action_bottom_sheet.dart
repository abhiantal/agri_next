import 'package:flutter/material.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for selecting and enforcing moderation actions on a report.
class ModerationActionBottomSheet extends StatelessWidget {
  final ReportedItem item;
  final Function(String action) onActionSelected;

  const ModerationActionBottomSheet({
    super.key,
    required this.item,
    required this.onActionSelected,
  });

  static Future<void> show(
    BuildContext context, {
    required ReportedItem item,
    required Function(String action) onActionSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ModerationActionBottomSheet(
        item: item,
        onActionSelected: onActionSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.only(bottom: 32),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StandardBottomSheetHeader(
            title: 'Enforce Moderation Action',
            subtitle: 'Target: ${item.reportedName ?? item.reportedId}',
            leading: Icon(
              Icons.gavel_rounded,
              color: colorScheme.error,
              size: 20,
            ),
            onClose: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.type == 'message') ...[
                  _buildModalActionTile(
                    icon: Icons.delete_forever_rounded,
                    title: 'Delete Reported Message',
                    subtitle: 'Purges message from community history',
                    color: colorScheme.error,
                    onTap: () {
                      Navigator.pop(context);
                      onActionSelected('Message Deleted');
                    },
                  ),
                ],
                _buildModalActionTile(
                  icon: Icons.timer_outlined,
                  title: 'Mute User for 24 Hours',
                  subtitle: 'Restricts user from sending messages',
                  color: Colors.orange,
                  onTap: () {
                    Navigator.pop(context);
                    onActionSelected('Muted for 24h');
                  },
                ),
                _buildModalActionTile(
                  icon: Icons.block_rounded,
                  title: 'Ban & Remove from Community',
                  subtitle: 'Permanently removes user and revokes access',
                  color: colorScheme.error,
                  onTap: () {
                    Navigator.pop(context);
                    onActionSelected('Banned User');
                  },
                ),
                _buildModalActionTile(
                  icon: Icons.warning_amber_rounded,
                  title: 'Issue Formal Warning',
                  subtitle: 'Sends moderation guideline notice',
                  color: colorScheme.primary,
                  onTap: () {
                    Navigator.pop(context);
                    onActionSelected('Warning Issued');
                  },
                ),
                _buildModalActionTile(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'Dismiss Report (No Violation)',
                  subtitle: 'Marks incident report as resolved and clean',
                  color: Colors.green,
                  onTap: () {
                    Navigator.pop(context);
                    onActionSelected('Dismissed / No Violation');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModalActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.zero,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 18),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
          color: color,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
    );
  }
}
