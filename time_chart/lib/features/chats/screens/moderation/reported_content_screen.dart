import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../../widgets/common/empty_state_illustration.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/features/chats/bottom_sheets/report_details_bottom_sheet.dart';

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

      final allReports = await chatProvider.getCommunityReports(
        chatId: widget.communityId,
      );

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
      logE('ReportedContentScreen.loadReports error', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Could not load reports.');
      }
    }
  }

  void _resolveReport(ReportedItem report, String action) async {
    if (!_isAdmin) {
      AppSnackbar.error('Only Community Admins can resolve reports');
      return;
    }

    try {
      HapticFeedback.mediumImpact();
      AppSnackbar.loading(title: 'Resolving conflict...');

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

      AppSnackbar.hideLoading();
      AppSnackbar.success('Report resolved: $action');
    } catch (e, st) {
      AppSnackbar.hideLoading();
      logE(
        'ReportedContentScreen.resolveReport error',
        error: e,
        stackTrace: st,
      );
      AppSnackbar.error('Failed to process report');
    }
  }

  void _showReportDetails(ReportedItem report) {
    ReportDetailsBottomSheet.show(
      context,
      report: report,
      isAdmin: _isAdmin,
      onResolve: (action) => _resolveReport(report, action),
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
