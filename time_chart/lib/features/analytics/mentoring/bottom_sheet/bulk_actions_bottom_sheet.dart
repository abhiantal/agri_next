import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for bulk actions on incoming mentorship requests.
class BulkActionsBottomSheet extends StatelessWidget {
  final VoidCallback onAcceptAll;
  final VoidCallback onDeclineAll;

  const BulkActionsBottomSheet({
    super.key,
    required this.onAcceptAll,
    required this.onDeclineAll,
  });

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onAcceptAll,
    required VoidCallback onDeclineAll,
  }) {
    final theme = Theme.of(context);
    return showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => BulkActionsBottomSheet(
        onAcceptAll: onAcceptAll,
        onDeclineAll: onDeclineAll,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StandardBottomSheetHeader(
            title: 'Bulk Actions',
            subtitle: 'Quickly resolve all pending requests',
            icon: Icons.checklist_rounded,
            showDragHandle: true,
            showDivider: true,
          ),
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.check_circle, color: Colors.green),
            ),
            title: const Text('Accept All'),
            subtitle: const Text('Approve all pending requests'),
            onTap: () {
              Navigator.pop(context);
              onAcceptAll();
            },
          ),
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.cancel, color: Colors.red),
            ),
            title: const Text('Decline All'),
            subtitle: const Text('Reject all pending requests'),
            onTap: () {
              Navigator.pop(context);
              onDeclineAll();
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
