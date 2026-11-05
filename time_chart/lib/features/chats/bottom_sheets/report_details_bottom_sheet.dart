import 'package:flutter/material.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for viewing and resolving community reports.
class ReportDetailsBottomSheet extends StatelessWidget {
  final ReportedItem report;
  final Function(String) onResolve;
  final bool isAdmin;

  const ReportDetailsBottomSheet({
    super.key,
    required this.report,
    required this.onResolve,
    this.isAdmin = true,
  });

  static Future<void> show(
    BuildContext context, {
    required ReportedItem report,
    required bool isAdmin,
    required Function(String) onResolve,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ReportDetailsBottomSheet(
        report: report,
        isAdmin: isAdmin,
        onResolve: onResolve,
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
            title: 'Report Details',
            leading: Icon(
              Icons.flag_rounded,
              color: colorScheme.error,
              size: 20,
            ),
            trailing: report.status == 'resolved'
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.green.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      'RESOLVED (${report.action?.toUpperCase() ?? 'DONE'})',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.green,
                      ),
                    ),
                  )
                : null,
            onClose: () => Navigator.of(context).pop(),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoSection('Report Information', [
                    _buildInfoRow(
                      'Reported by',
                      report.reporterName,
                      Icons.person_rounded,
                      colorScheme.primary,
                    ),
                    _buildInfoRow(
                      'Type',
                      report.type.toUpperCase(),
                      _getTypeIcon(report.type),
                      colorScheme.primary,
                    ),
                    _buildInfoRow(
                      'Reason',
                      report.reason,
                      Icons.label_rounded,
                      colorScheme.primary,
                    ),
                    _buildInfoRow(
                      'Time',
                      _formatDateTime(report.timestamp),
                      Icons.access_time_rounded,
                      colorScheme.primary,
                    ),
                    _buildInfoRow(
                      'Severity',
                      report.severity.toUpperCase(),
                      Icons.warning_rounded,
                      _getSeverityColor(report.severity),
                    ),
                  ], colorScheme),
                  const SizedBox(height: 20),
                  _buildInfoSection('Reported Content & Context', [
                    if (report.reportedContent != null &&
                        report.reportedContent!.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.5,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'FLAGGED MESSAGE EVIDENCE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: colorScheme.error,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              report.reportedContent!,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (report.reportedName != null)
                      _buildInfoRow(
                        'Target',
                        report.reportedName!,
                        Icons.person_outline_rounded,
                        colorScheme.primary,
                      ),
                  ], colorScheme),
                  const SizedBox(height: 20),
                  _buildInfoSection('Conflict Resolution Tools', [
                    if (report.status == 'resolved')
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Resolved by ${report.resolvedBy ?? 'Admin'} with action: ${report.action ?? 'Resolved'}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      )
                    else if (!isAdmin)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.lock_rounded,
                              color: Colors.amberAccent,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Only Community Admins can resolve or take action on reports.',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(
                                    Icons.check_circle_outline,
                                    size: 16,
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    onResolve('Dismissed');
                                  },
                                  label: const Text('Dismiss'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  icon: const Icon(
                                    Icons.warning_amber_rounded,
                                    size: 16,
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.orange,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    onResolve('Warning');
                                  },
                                  label: const Text('Warn User'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (report.type == 'message') ...[
                                Expanded(
                                  child: FilledButton.icon(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 16,
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.redAccent,
                                    ),
                                    onPressed: () {
                                      Navigator.pop(context);
                                      onResolve('Removed');
                                    },
                                    label: const Text('Remove Content'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: FilledButton.icon(
                                  icon: const Icon(
                                    Icons.gavel_rounded,
                                    size: 16,
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.red.shade900,
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    onResolve('Banned');
                                  },
                                  label: const Text('Ban & Remove'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                  ], colorScheme),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoSection(
    String title,
    List<Widget> children,
    ColorScheme colorScheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    );
  }

  Widget _buildInfoRow(String label, String value, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(flex: 2, child: Text(value)),
        ],
      ),
    );
  }

  IconData _getTypeIcon(String type) {
    switch (type) {
      case 'message':
        return Icons.message_rounded;
      case 'user':
        return Icons.person_rounded;
      case 'widgets':
        return Icons.group_rounded;
      default:
        return Icons.report_rounded;
    }
  }

  Color _getSeverityColor(String severity) {
    switch (severity) {
      case 'high':
        return Colors.red;
      case 'medium':
        return Colors.orange;
      case 'low':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} at ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
