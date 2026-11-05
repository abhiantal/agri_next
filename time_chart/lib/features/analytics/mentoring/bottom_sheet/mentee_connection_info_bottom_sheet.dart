import 'package:flutter/material.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';
import 'package:time_chart/features/analytics/mentoring/widgets/mentoring_utils.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for displaying connection info between mentor and mentee.
class MenteeConnectionInfoBottomSheet extends StatelessWidget {
  final MentorshipConnection connection;

  const MenteeConnectionInfoBottomSheet({super.key, required this.connection});

  static Future<void> show(
    BuildContext context, {
    required MentorshipConnection connection,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          MenteeConnectionInfoBottomSheet(connection: connection),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    StandardBottomSheetHeader(
                      title: 'Connection Info',
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.help_outline_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      onClose: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _InfoRow(
                              label: 'Relationship',
                              value: connection.displayLabel,
                            ),
                            const Divider(height: 24),
                            _InfoRow(
                              label: 'Status',
                              value: connection.accessStatus.label,
                              valueColor: connection.accessStatus.color,
                            ),
                            const Divider(height: 24),
                            _InfoRow(
                              label: 'Duration',
                              value: connection.duration.label,
                            ),
                            const Divider(height: 24),
                            _InfoRow(
                              label: 'Expires',
                              value: connection.hasExpiration
                                  ? MentoringHelpers.formatDate(
                                      connection.expiresAt,
                                    )
                                  : 'Never',
                            ),
                            const Divider(height: 24),
                            _InfoRow(
                              label: 'Your Views',
                              value: '${connection.viewCount}',
                            ),
                            const Divider(height: 24),
                            _InfoRow(
                              label: 'Encouragements Sent',
                              value: '${connection.encouragementCount}',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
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
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
