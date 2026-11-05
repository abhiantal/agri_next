import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/features/chats/model/community_report_model.dart';
import 'package:agri_next/features/chats/providers/chat_provider.dart';
import 'package:agri_next/features/chats/repositories/chat_repository.dart';
import '../../../../widgets/error_handler.dart';
import '../../widgets/common/empty_state_illustration.dart';
import 'package:agri_next/widgets/futuristic_loading_indicator.dart';

class ReportedContentScreen extends StatefulWidget {
  final String? communityId;
  const ReportedContentScreen({super.key, this.communityId});

  @override
  State<ReportedContentScreen> createState() => _ReportedContentScreenState();
}

class _ReportedContentScreenState extends State<ReportedContentScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  bool _isAdmin = true;
  final List<ReportedItem> _pendingReports = [];
  final List<ReportedItem> _resolvedReports = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadReports();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadReports() async {
    try {
      setState(() => _isLoading = true);

      final chatRepo = context.read<ChatRepository>();
      final chatProvider = context.read<ChatProvider>();
      bool isAdmin = true;
      if (widget.communityId != null) {
        isAdmin = await chatRepo.isCurrentUserAdmin(widget.communityId!);
      }

      final allReports = await chatProvider
          .getCommunityReports(chatId: widget.communityId);

      if (mounted) {
        setState(() {
          _isAdmin = isAdmin;
          _pendingReports.clear();
          _resolvedReports.clear();
          for (final r in allReports) {
            if (r.status == 'pending') {
              _pendingReports.add(r);
            } else {
              _resolvedReports.add(r);
            }
          }
          _isLoading = false;
        });
      }
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'ReportedContentScreen.loadReports');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resolveReport(ReportedItem report, String action) async {
    if (!_isAdmin) {
      ErrorHandler.showErrorSnackbar('Only Community Admins can resolve reports');
      return;
    }

    try {
      HapticFeedback.mediumImpact();
      ErrorHandler.showLoading('Resolving conflict...');

      final chatRepo = context.read<ChatRepository>();
      final chatProv = context.read<ChatProvider>();

      // 1. If action is Ban, forcefully remove the offender from the community
      if ((action.toLowerCase().contains('ban') || action == 'Banned') &&
          report.reportedId.isNotEmpty &&
          (report.chatId != null || widget.communityId != null)) {
        final cid = report.chatId ?? widget.communityId!;
        try {
          await chatRepo.removeMember(cid, report.reportedId);
        } catch (_) {}
      }

      // 2. If action is Remove Content, delete the message from the chat
      if ((action.toLowerCase().contains('remove') || action == 'Removed') &&
          report.type == 'message' &&
          report.reportedId.isNotEmpty) {
        try {
          await chatRepo.deleteMessage(report.reportedId);
        } catch (_) {}
      }

      // 3. Mark the report resolved in persistent store & Supabase
      await chatProv.resolveCommunityReport(report.id, action);

      if (mounted) {
        setState(() {
          report.status = 'resolved';
          report.resolvedAt = DateTime.now();
          report.resolvedBy = 'Community Admin';
          report.action = action;
          _pendingReports.removeWhere((r) => r.id == report.id);
          _resolvedReports.removeWhere((r) => r.id == report.id);
          _resolvedReports.insert(0, report);
        });
      }

      ErrorHandler.hideLoading();
      ErrorHandler.showSuccessSnackbar('Report resolved: $action');
    } catch (e, st) {
      ErrorHandler.hideLoading();
      ErrorHandler.handleError(e, st, 'ReportedContentScreen.resolveReport');
      ErrorHandler.showErrorSnackbar('Failed to process report');
    }
  }

  void _showReportDetails(ReportedItem report) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ReportDetailsSheet(
        report: report,
        isAdmin: _isAdmin,
        onResolve: (action) => _resolveReport(report, action),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,

        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        title: Text(
          'Reported Content',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: colorScheme.primary,
          labelColor: colorScheme.primary,
          unselectedLabelColor: colorScheme.onSurfaceVariant,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Pending'),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_pendingReports.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            Tab(text: 'Resolved'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildReportsList(_pendingReports, theme, colorScheme),
                _buildReportsList(
                  _resolvedReports,
                  theme,
                  colorScheme,
                  isResolved: true,
                ),
              ],
            ),
    );
  }

  Widget _buildReportsList(
    List<ReportedItem> reports,
    ThemeData theme,
    ColorScheme colorScheme, {
    bool isResolved = false,
  }) {
    if (reports.isEmpty) {
      return EmptyStateIllustration(
        type: EmptyStateType.custom,
        icon: isResolved
            ? Icons.check_circle_outline_rounded
            : Icons.report_outlined,
        title: isResolved ? 'No Resolved Reports' : 'No Pending Reports',
        description: isResolved
            ? 'Resolved reports will appear here'
            : 'All clear! No pending reports to review',
        compact: true,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: reports.length,
      itemBuilder: (context, index) {
        final report = reports[index];
        return _ReportCard(
          report: report,
          onTap: () => _showReportDetails(report),
          onResolve: isResolved
              ? null
              : (action) => _resolveReport(report, action),
          colorScheme: colorScheme,
        );
      },
    );
  }
}

class _ReportCard extends StatelessWidget {
  final ReportedItem report;
  final VoidCallback onTap;
  final Function(String)? onResolve;
  final ColorScheme colorScheme;

  const _ReportCard({
    required this.report,
    required this.onTap,
    this.onResolve,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: _getSeverityColor(report.severity).withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _getTypeColor(report.type).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      _getTypeIcon(report.type),
                      color: _getTypeColor(report.type),
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.type.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _getTypeColor(report.type),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          _formatTime(report.timestamp),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _getSeverityColor(
                        report.severity,
                      ).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      report.severity.toUpperCase(),
                      style: TextStyle(
                        color: _getSeverityColor(report.severity),
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(report.content, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.person_rounded,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Reported by: ${report.reporterName}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.label_rounded,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Reason: ${report.reason}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (onResolve != null)
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: onResolve,
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'Removed',
                          child: Row(
                            children: [
                              Icon(Icons.delete_rounded, color: Colors.red),
                              SizedBox(width: 8),
                              Text('Remove Content'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'Warning',
                          child: Row(
                            children: [
                              Icon(Icons.warning_rounded, color: Colors.orange),
                              SizedBox(width: 8),
                              Text('Send Warning'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'Dismissed',
                          child: Row(
                            children: [
                              Icon(Icons.check_rounded, color: Colors.green),
                              SizedBox(width: 8),
                              Text('Dismiss Report'),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getTypeColor(String type) {
    switch (type) {
      case 'message':
        return Colors.blue;
      case 'user':
        return Colors.purple;
      case 'widgets':
        return Colors.green;
      default:
        return Colors.grey;
    }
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

  String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }
}

class _ReportDetailsSheet extends StatelessWidget {
  final ReportedItem report;
  final Function(String) onResolve;
  final bool isAdmin;

  const _ReportDetailsSheet({
    required this.report,
    required this.onResolve,
    this.isAdmin = true,
  });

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
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colorScheme.outline.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Report Details',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (report.status == 'resolved')
                  Container(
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
                  ),
              ],
            ),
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
                          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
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
                              style: const TextStyle(fontWeight: FontWeight.w500),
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
                                  icon: const Icon(Icons.check_circle_outline, size: 16),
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
                                  icon: const Icon(Icons.warning_amber_rounded, size: 16),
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
                                    icon: const Icon(Icons.delete_outline, size: 16),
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
                                  icon: const Icon(Icons.gavel_rounded, size: 16),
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
