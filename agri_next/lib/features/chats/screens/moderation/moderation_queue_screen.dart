import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/error_handler.dart';
import '../../../../widgets/futuristic_loading_indicator.dart';
import '../../model/community_report_model.dart';
import '../../providers/chat_provider.dart';
import '../../repositories/chat_repository.dart';
import '../../services/chat_ai_service.dart';
import '../../widgets/common/user_avatar_cached.dart';

class ModerationQueueScreen extends StatefulWidget {
  final String? communityId;
  const ModerationQueueScreen({super.key, this.communityId});

  @override
  State<ModerationQueueScreen> createState() => _ModerationQueueScreenState();
}

class _ModerationQueueScreenState extends State<ModerationQueueScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  final List<ReportedItem> _messageQueue = [];
  final List<ReportedItem> _userQueue = [];
  final List<ReportedItem> _communityQueue = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadQueue();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadQueue() async {
    try {
      setState(() => _isLoading = true);

      final realReports = await context
          .read<ChatProvider>()
          .getCommunityReports(chatId: widget.communityId);

      if (mounted) {
        setState(() {
          _messageQueue.clear();
          _userQueue.clear();
          _communityQueue.clear();

          // Populate purely real submitted reports
          for (final r in realReports.where((r) => r.status == 'pending')) {
            if (r.type == 'message') {
              _messageQueue.add(r);
            } else if (r.type == 'user') {
              _userQueue.add(r);
            } else {
              _communityQueue.add(r);
            }
          }

          _isLoading = false;
        });
      }
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'ModerationQueueScreen.loadQueue');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  double _calculateHealthIndex() {
    final total = _messageQueue.length + _userQueue.length + _communityQueue.length;
    if (total == 0) return 1.0;

    final criticalCount = _messageQueue
            .where((r) => r.severity == 'high')
            .length +
        _userQueue.where((r) => r.severity == 'high').length +
        _communityQueue.where((r) => r.severity == 'high').length;

    final health = 1.0 - ((criticalCount * 0.15) + (total * 0.05));
    return health.clamp(0.20, 1.0);
  }

  Future<void> _processReport(ReportedItem item, String action) async {
    HapticFeedback.mediumImpact();
    ErrorHandler.showLoading('Executing $action...');

    try {
      final chatProvider = context.read<ChatProvider>();
      final chatRepo = context.read<ChatRepository>();

      if (action.startsWith('Dismiss')) {
        await chatProvider.dismissCommunityReport(item.id);
      } else {
        await chatProvider.resolveCommunityReport(item.id, action);
      }

      // If action is Ban User and chat exists
      if (action.contains('Ban') && item.chatId != null) {
        try {
          await chatRepo.removeMember(item.chatId!, item.reportedId);
        } catch (_) {}
      }

      ErrorHandler.hideLoading();

      if (mounted) {
        setState(() {
          _messageQueue.removeWhere((i) => i.id == item.id);
          _userQueue.removeWhere((i) => i.id == item.id);
          _communityQueue.removeWhere((i) => i.id == item.id);
        });
        AppSnackbar.success('Action Executed: $action');
      }
    } catch (e, st) {
      ErrorHandler.hideLoading();
      ErrorHandler.handleError(e, st, 'ModerationQueueScreen.processReport');
    }
  }

  void _runAiDeepScan(ReportedItem item) async {
    HapticFeedback.mediumImpact();
    ErrorHandler.showLoading('AI Sentinel Threat Scan...');

    try {
      final contentToAnalyze = item.reportedContent ?? item.content;
      final result = await ChatAIService().analyzeReportToxicity(
        content: contentToAnalyze,
        reason: item.reason,
      );

      ErrorHandler.hideLoading();
      if (!mounted) return;

      final toxicity = result['toxicityScore'] as num? ?? 50;
      final riskLevel = result['riskLevel']?.toString() ?? 'Moderate';
      final recommendedAction = result['recommendedAction']?.toString() ?? 'Warn User';
      final reasoning = result['reasoning']?.toString() ?? 'Content analyzed by AI model.';
      final theme = Theme.of(context);
      final colorScheme = theme.colorScheme;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: colorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'AI Threat Assessment',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: toxicity > 65
                        ? colorScheme.error.withValues(alpha: 0.5)
                        : colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Toxicity Index',
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$toxicity / 100',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: toxicity > 65
                                ? colorScheme.error
                                : colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (toxicity > 65 ? colorScheme.error : colorScheme.primary)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        riskLevel.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: toxicity > 65
                              ? colorScheme.error
                              : colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Recommended Enforcement:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                recommendedAction,
                style: TextStyle(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'AI Model Analysis:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                reasoning,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: colorScheme.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Dismiss Scan'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _processReport(item, recommendedAction);
              },
              child: Text(
                'Execute ($recommendedAction)',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    } catch (e, st) {
      ErrorHandler.hideLoading();
      ErrorHandler.handleError(e, st, 'ModerationQueueScreen.runAiDeepScan');
    }
  }

  void _showActionSheet(ReportedItem item) {
    HapticFeedback.selectionClick();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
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
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Enforce Moderation Action',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Target: ${item.reportedName ?? item.reportedId}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (item.type == 'message') ...[
              _buildModalActionTile(
                icon: Icons.delete_forever_rounded,
                title: 'Delete Reported Message',
                subtitle: 'Purges message from community history',
                color: colorScheme.error,
                onTap: () {
                  Navigator.pop(ctx);
                  _processReport(item, 'Message Deleted');
                },
              ),
            ],
            _buildModalActionTile(
              icon: Icons.timer_outlined,
              title: 'Mute User for 24 Hours',
              subtitle: 'Restricts user from sending messages',
              color: Colors.orange,
              onTap: () {
                Navigator.pop(ctx);
                _processReport(item, 'Muted for 24h');
              },
            ),
            _buildModalActionTile(
              icon: Icons.block_rounded,
              title: 'Ban & Remove from Community',
              subtitle: 'Permanently removes user and revokes access',
              color: colorScheme.error,
              onTap: () {
                Navigator.pop(ctx);
                _processReport(item, 'Banned User');
              },
            ),
            _buildModalActionTile(
              icon: Icons.warning_amber_rounded,
              title: 'Issue Formal Warning',
              subtitle: 'Sends moderation guideline notice',
              color: colorScheme.primary,
              onTap: () {
                Navigator.pop(ctx);
                _processReport(item, 'Warning Issued');
              },
            ),
            _buildModalActionTile(
              icon: Icons.check_circle_outline_rounded,
              title: 'Dismiss Report (No Violation)',
              subtitle: 'Marks incident report as resolved and clean',
              color: Colors.green,
              onTap: () {
                Navigator.pop(ctx);
                _processReport(item, 'Dismissed / No Violation');
              },
            ),
          ],
        ),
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
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: color),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final health = _calculateHealthIndex();
    final healthPercent = (health * 100).toInt();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        title: Text(
          'Moderation Sentinel',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: false,
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _loadQueue,
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(124),
          child: Column(
            children: [
              // Community Health Index Gauge
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.shield_rounded,
                        color: healthPercent > 80
                            ? Colors.greenAccent
                            : (healthPercent > 50 ? Colors.orangeAccent : colorScheme.error),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Community Safety Index',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '$healthPercent% Safe',
                                  style: TextStyle(
                                    color: healthPercent > 80
                                        ? Colors.greenAccent
                                        : (healthPercent > 50
                                            ? Colors.orangeAccent
                                            : colorScheme.error),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            FuturisticLinearLoadingIndicator(
                              value: health,
                              backgroundColor: isDark ? Colors.white10 : Colors.black12,
                              color: healthPercent > 80
                                  ? Colors.greenAccent
                                  : (healthPercent > 50
                                      ? Colors.orangeAccent
                                      : colorScheme.error),
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Tab Bar
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: UnderlineTabIndicator(
                    borderSide: BorderSide(color: colorScheme.primary, width: 3),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    insets: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  labelColor: colorScheme.primary,
                  unselectedLabelColor: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                  tabs: [
                    Tab(
                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                      text: 'Messages (${_messageQueue.length})',
                      iconMargin: const EdgeInsets.only(bottom: 2),
                    ),
                    Tab(
                      icon: const Icon(Icons.person_outline_rounded, size: 16),
                      text: 'Users (${_userQueue.length})',
                      iconMargin: const EdgeInsets.only(bottom: 2),
                    ),
                    Tab(
                      icon: const Icon(Icons.groups_outlined, size: 16),
                      text: 'Communities (${_communityQueue.length})',
                      iconMargin: const EdgeInsets.only(bottom: 2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildQueueList(_messageQueue, 'message', isDark, theme),
                _buildQueueList(_userQueue, 'user', isDark, theme),
                _buildQueueList(_communityQueue, 'community', isDark, theme),
              ],
            ),
    );
  }

  Widget _buildQueueList(
    List<ReportedItem> items,
    String type,
    bool isDark,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;

    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.verified_user_rounded,
                  size: 48,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'No Pending ${type.toUpperCase()} Reports',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'All reports in this queue have been resolved and verified.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _buildReportCard(item, isDark, theme);
      },
    );
  }

  Widget _buildReportCard(
    ReportedItem item,
    bool isDark,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final isCritical = item.severity == 'high';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCritical
              ? colorScheme.error.withValues(alpha: 0.4)
              : colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatarCached(
                  imageUrl: null,
                  name: item.reportedName ?? item.reportedId,
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.reportedName ??
                            'User ${item.reportedId.length > 6 ? item.reportedId.substring(0, 6) : item.reportedId}',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Reported for: ${item.reason.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isCritical ? colorScheme.error : colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isCritical ? colorScheme.error : colorScheme.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.severity.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: isCritical ? colorScheme.error : colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Reported content quote
            if (item.reportedContent != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  item.reportedContent!,
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: colorScheme.onSurface.withValues(alpha: 0.9),
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 8),
            ],

            Text(
              item.content,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),

            // Action Bar
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _runAiDeepScan(item),
                    icon: Icon(Icons.auto_awesome_rounded, size: 14, color: colorScheme.primary),
                    label: Text(
                      'AI Sentinel Scan',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: colorScheme.primary, width: 1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _showActionSheet(item),
                    icon: const Icon(Icons.gavel_rounded, size: 14),
                    label: const Text(
                      'Take Action',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
