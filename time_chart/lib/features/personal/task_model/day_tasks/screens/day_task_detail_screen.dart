import 'package:time_chart/features/personal/shared_widgets/personal_widgets/share_info_section.dart';
import '../../../shared_widgets/helper_widgets/futuristic_detail_card.dart';
// FILE: lib/features/day_task/create_post_screens/day_task_detail_screen.dart
// v2 — Full redesign: custom widgets, richer data, consistent day_feedback_card language
// with the Bucket / LongGoal / WeekTask detail create_post_screens.

import 'package:flutter/material.dart' hide Feedback;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/mini_charts.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_section.dart';
import 'package:time_chart/widgets/metric_indicators.dart';
import '../models/day_task_model.dart';
import '../providers/day_task_provider.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/social_info_section.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_visibility_toggle.dart';
import '../../../../../../widgets/circular_progress_indicator.dart';
import '../../../../../../widgets/bar_progress_indicator.dart';
import '../widgets/task_options_menu.dart';
import '../bottom_sheets/add_feedback_bottom_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LOCAL PALETTE / DATE HELPERS
// ─────────────────────────────────────────────────────────────────────────────

class _C {
  static const completed = Color(0xFF4CAF50);
  static const inProgress = Color(0xFF2196F3);
  static const pending = Color(0xFFFF9800);
  static const missed = Color(0xFFF44336);
  static const gold = Color(0xFFFFB300);
  static const purple = Color(0xFF7C4DFF);
  static const cyan = Color(0xFF00BCD4);
  static const teal = Color(0xFF009688);
  static const indigo = Color(0xFF3F51B5);
  static const deepOrange = Color(0xFFFF5722);
}

class _DF {
  static final _full = DateFormat('MMM dd, yyyy • hh:mm a');
  static final _date = DateFormat('MMM dd, yyyy');
  static String full(DateTime? d) => d == null ? '—' : _full.format(d);
  static String date(DateTime? d) => d == null ? '—' : _date.format(d);
}

// ─────────────────────────────────────────────────────────────────────────────
// LOCAL ATOMS (specific to this screen)
// ─────────────────────────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineDot extends StatelessWidget {
  final String label;
  final DateTime? date;
  final Color color;
  final IconData icon;
  final bool isPast;
  const _TimelineDot({
    required this.label,
    required this.date,
    required this.color,
    required this.icon,
    required this.isPast,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: isPast ? 0.2 : 0.08),
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: isPast ? 0.8 : 0.3),
              width: 2,
            ),
          ),
          child: Icon(
            icon,
            color: color.withValues(alpha: isPast ? 1.0 : 0.4),
            size: 17,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              Text(
                date != null ? _DF.full(date) : 'Not set',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
        if (isPast)
          Icon(Icons.check_circle_rounded, color: _C.completed, size: 16),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class DayTaskDetailScreen extends StatefulWidget {
  final DayTaskModel task;
  const DayTaskDetailScreen({super.key, required this.task});

  @override
  State<DayTaskDetailScreen> createState() => _DayTaskDetailScreenState();
}

class _DayTaskDetailScreenState extends State<DayTaskDetailScreen>
    with TickerProviderStateMixin {
  late final TabController _tabController;
  int _chatShareCount = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadChatShares();
  }

  Future<void> _loadChatShares() async {
    try {
      final chatShareCount = await context
          .read<ChatMessageProvider>()
          .getShareCountForSharedContent(widget.task.id);
      if (mounted && chatShareCount > 0) {
        setState(() {
          _chatShareCount = chatShareCount;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  DayTaskModel get _task {
    try {
      return context.read<DayTaskProvider>().tasks.firstWhere(
        (t) => t.id == widget.task.id,
      );
    } catch (_) {
      return widget.task;
    }
  }

  RewardPackage get _rewardPackage =>
      _task.metadata.rewardPackage ?? _task.calculateRewardPackage();

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<DayTaskProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = _task.indicators.statusColor;

    final authUserId = _safeCurrentUserId();
    final isOwner = authUserId != null && _task.userId == authUserId;
    final canAddFeedback = _canAddFeedbackForOwner(isOwner);
    final v =
        _task.socialInfo.visibilitySettings ??
        const SectionVisibilitySettings();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButton: canAddFeedback
          ? FloatingActionButton.extended(
              onPressed: () => DayTaskFeedbackAddDialog.show(
                context,
                task: _task,
                selectedDate: _task.scheduledDate,
              ),
              icon: const Icon(Icons.rate_review_rounded),
              label: Text(
                _task.feedbackCount > 0 ? 'Add Note / Proof' : 'Add Feedback',
              ),
              backgroundColor: accent,
              foregroundColor: Colors.white,
            )
          : null,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverToBoxAdapter(
                child: _buildAppBar(context, isDark, accent, isOwner),
              ),
            ),
          ];
        },
        body: TabBarView(
          controller: _tabController,
          children: [
            Builder(
              builder: (context) => (!isOwner && !v.showOverview)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Overview',
                      icon: Icons.info_outline_rounded,
                      accent: accent,
                    )
                  : _buildOverviewTab(context, accent),
            ),
            Builder(
              builder: (context) => (!isOwner && !v.showMetadata)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Progress',
                      icon: Icons.bar_chart_rounded,
                      accent: accent,
                    )
                  : _buildProgressTab(context, accent),
            ),
            Builder(
              builder: (context) => (!isOwner && !v.showFeedback)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Feedback',
                      icon: Icons.chat_bubble_outline_rounded,
                      accent: accent,
                    )
                  : _buildFeedbackTab(context, accent, isOwner),
            ),
            Builder(
              builder: (context) => (!isOwner && !v.showMetadata)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Metadata',
                      icon: Icons.data_object_rounded,
                      accent: accent,
                    )
                  : _buildMetadataTab(context, accent),
            ),
            Builder(
              builder: (context) => (!isOwner && !v.showSocialInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Social Info',
                      icon: Icons.public_rounded,
                      accent: accent,
                    )
                  : _buildSocialTab(context, isDark, accent, isOwner),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, Color accent) {
    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 14),
              _buildQuickInfoRow(context, accent),
              _buildAboutCard(context, accent),
              _buildClassificationCard(context),
              _buildTimelineCard(context, accent),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildProgressTab(BuildContext context, Color accent) {
    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 14),
              _buildProgressHero(context, accent),
              _buildIndicatorsRow(context),
              _buildStatsGrid(context),
              const SizedBox(height: 14),
              _buildRewardCard(context, accent),
              if (_task.metadata.achievements.isNotEmpty)
                _buildAchievementsCard(context),
            ]),
          ),
        ),
      ],
    );
  }

  bool _canAddFeedbackForOwner(bool isOwner) {
    final statusLower = _task.indicators.status.toLowerCase();
    return isOwner &&
        !_task.metadata.isComplete &&
        !const {
          'completed',
          'cancelled',
          'skipped',
          'failed',
          'missed',
          'hold',
          'onhold',
          'on_hold',
        }.contains(statusLower);
  }

  Widget _buildFeedbackTab(BuildContext context, Color accent, bool isOwner) {
    final canAddFeedback = _canAddFeedbackForOwner(isOwner);
    final items = _task.feedback.comments.items;
    final ti = _task.metadata.taskInsights;
    final bd = _task.metadata.breakdown;
    final achievementsText = _task.metadata.achievements
        .map((a) => a.title.trim())
        .where((t) => t.isNotEmpty)
        .join(' • ');

    final breakdownMap = <String, int>{};
    if (bd != null) {
      if (bd.feedbackPoints > 0) breakdownMap['Check-in'] = bd.feedbackPoints;
      if (bd.textPoints > 0) breakdownMap['Text'] = bd.textPoints;
      if (bd.mediaPoints > 0) breakdownMap['Media'] = bd.mediaPoints;
      if (bd.onTimeBonus > 0) breakdownMap['On-Time'] = bd.onTimeBonus;
      if (bd.durationPoints > 0) breakdownMap['Duration'] = bd.durationPoints;
      if (bd.priorityPoints > 0) breakdownMap['Priority'] = bd.priorityPoints;
      if (bd.slotPenalty > 0) breakdownMap['Slot Penalty'] = -bd.slotPenalty;
      if (bd.overduePenalty > 0) {
        breakdownMap['Overdue Penalty'] = -bd.overduePenalty;
      }
    }
    if (_task.metadata.penalty?.aiPenaltyApplied == true) {
      breakdownMap['AI Penalty'] = -50;
    }

    final metaSignals = <String, String>{};
    if (ti != null) {
      final p = ti.patterns;
      if ((p.completionTime ?? '').isNotEmpty) {
        metaSignals['Completed At'] = p.completionTime!;
      }
      if ((p.timeBeforeDeadline ?? '').isNotEmpty) {
        metaSignals['Before Deadline'] = p.timeBeforeDeadline!;
      }
      if (p.averageFeedbackQuality.isNotEmpty) {
        metaSignals['Feedback Quality'] = p.averageFeedbackQuality;
      }
      if (p.consistencyRating.isNotEmpty) {
        metaSignals['Consistency'] = p.consistencyRating;
      }
      if (p.engagementLevel.isNotEmpty) {
        metaSignals['Engagement'] = p.engagementLevel;
      }
      if (p.mediaTypesProvided.isNotEmpty) {
        metaSignals['Media'] = p.mediaTypesProvided.join(', ');
      }
    }

    final scheduled = _task.scheduledDate;
    final durationHours = (_task.timeline.duration.inMinutes / 60.0).clamp(
      0.0,
      24.0,
    );

    final feedbackEntries = items.asMap().entries.map((entry) {
      final idx = entry.key;
      final item = entry.value;
      final isPrimary = idx == items.length - 1;
      final parsedAt = DateTime.tryParse(item.timestamp)?.toLocal();
      final endDt = _task.timeline.endingTime;
      final bool? isOnTime = parsedAt != null
          ? !parsedAt.isAfter(endDt)
          : (_task.timeline.completionTime != null
                ? !_task.timeline.completionTime!.isAfter(endDt)
                : null);
      final int? delayMins = (parsedAt != null && parsedAt.isAfter(endDt))
          ? parsedAt.difference(endDt).inMinutes
          : null;

      return FeedbackEntryViewData(
        date: parsedAt ?? scheduled,
        submittedAt: parsedAt,
        feedbackNumber: item.feedbackNumber.isNotEmpty
            ? item.feedbackNumber
            : 'FB-${idx + 1}',
        dayOfWeek: DateFormat('EEEE').format(scheduled),
        dailyTask: _task.aboutTask.taskName,
        feedbackText: item.text,
        media: item.mediaUrls.isNotEmpty
            ? item.mediaUrls.map((url) {
                final resolvedType =
                    switch (EnhancedMediaFile.detectMediaType(url)) {
                      MediaFileType.video => 'video',
                      MediaFileType.audio => 'audio',
                      MediaFileType.document => 'document',
                      _ => 'image',
                    };
                return FeedbackMediaViewData(type: resolvedType, url: url);
              }).toList()
            : const [],
        feedbackCount: 1,
        submissionQuality:
            item.submissionQuality ?? _task.metadata.submissionQuality,
        aiVerified: item.isPass,
        aiFeedback: item.verificationReason,
        specialRecognition: isPrimary && achievementsText.isNotEmpty
            ? achievementsText
            : null,
        performanceScore: isPrimary && ti != null && ti.performanceScore > 0
            ? ti.performanceScore.toDouble()
            : null,
        comparedToPlan:
            isPrimary && ti != null && ti.comparedToAverage.isNotEmpty
            ? ti.comparedToAverage
            : null,
        status: _task.indicators.status,
        isOnTime: isOnTime,
        submissionDelayMinutes: delayMins,
        timeSpentHours: isPrimary ? durationHours : 0.0,
        progress: isPrimary ? _task.metadata.progress : 0,
        pointsEarned: isPrimary ? _task.metadata.pointsEarned : 0,
        netPoints: isPrimary ? _task.metadata.netPoints : 0,
        penaltyPoints: isPrimary ? _task.metadata.penaltyPoints : 0,
        penaltyReason: isPrimary ? _task.metadata.penalty?.reason : null,
        rating: isPrimary ? _task.metadata.rating : 0.0,
        pointsBreakdown: isPrimary ? breakdownMap : const {},
        insightsMetadata: isPrimary ? metaSignals : const {},
        strengths: isPrimary ? (ti?.strengths ?? const []) : const [],
        recommendations: isPrimary
            ? (ti?.recommendations ?? const [])
            : const [],
        areasForImprovement: isPrimary
            ? (ti?.areasForImprovement ?? const [])
            : const [],
        isVisibleToPublic: _task.metadata.isVisibleToPublic,
      );
    }).toList();

    final statusLower = _task.indicators.status.toLowerCase();
    if (feedbackEntries.isEmpty &&
        (_task.metadata.penaltyPoints > 0 ||
            statusLower == 'overdue' ||
            statusLower == 'missed' ||
            statusLower == 'failed')) {
      final penaltyPts = _task.metadata.penaltyPoints;
      feedbackEntries.add(
        FeedbackEntryViewData(
          date: scheduled,
          dayOfWeek: DateFormat('EEEE').format(scheduled),
          dailyTask: _task.aboutTask.taskName,
          feedbackText: '',
          feedbackCount: 0,
          status: _task.indicators.status,
          isOnTime: false,
          progress: _task.metadata.progress,
          pointsEarned: _task.metadata.pointsEarned,
          penaltyPoints: penaltyPts,
          netPoints: _task.metadata.netPoints,
          penaltyReason:
              (_task.metadata.penalty?.reason ?? '').isNotEmpty
              ? _task.metadata.penalty!.reason
              : (statusLower == 'overdue'
                    ? 'Task session overdue (-5 pts/hr penalty)'
                    : 'Scheduled task missed without feedback'),
          submissionQuality: _task.metadata.submissionQuality,
          pointsBreakdown: breakdownMap.isNotEmpty
              ? breakdownMap
              : (penaltyPts > 0 ? {'Penalty': -penaltyPts} : const {}),
          insightsMetadata: metaSignals,
          strengths: ti?.strengths ?? const [],
          recommendations: ti?.recommendations ?? const [],
          areasForImprovement: ti?.areasForImprovement ?? const [],
          isVisibleToPublic: _task.metadata.isVisibleToPublic,
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 14),
              if (feedbackEntries.isNotEmpty) ...[
                FeedbackSection(
                  entries: feedbackEntries,
                  accent: accent,
                  isOwner: isOwner,
                  mediaBucket: MediaBucket.dailyTaskMedia,
                  onAddFeedback: canAddFeedback
                      ? (entry) => DayTaskFeedbackAddDialog.show(
                          context,
                          task: _task,
                          selectedDate: entry.date ?? scheduled,
                        )
                      : null,
                ),
                if (canAddFeedback) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => DayTaskFeedbackAddDialog.show(
                          context,
                          task: _task,
                          selectedDate: _task.scheduledDate,
                        ),
                        icon: const Icon(Icons.rate_review_rounded),
                        label: const Text('Add Feedback & Proof'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(
                            color: accent.withValues(alpha: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ] else ...[
                _buildEmptyFeedbackCard(
                  context,
                  accent,
                  canAddFeedback: canAddFeedback,
                ),
              ],
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyFeedbackCard(
    BuildContext context,
    Color accent, {
    required bool canAddFeedback,
  }) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              size: 36,
              color: accent,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Feedback Submitted Yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Log your qualitative reflections and photo proof to unlock maximum quality bonus points and AI verification.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          if (canAddFeedback)
            ElevatedButton.icon(
              onPressed: () => DayTaskFeedbackAddDialog.show(
                context,
                task: _task,
                selectedDate: _task.scheduledDate,
              ),
              icon: const Icon(Icons.rate_review_rounded),
              label: const Text('Submit Feedback Now'),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// NEW — Metadata tab: score breakdown, penalty, AI insights, summary
  Widget _buildMetadataTab(BuildContext context, Color accent) {
    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 14),
              _buildMetaHeaderCard(context, accent),
              if (_task.metadata.breakdown != null)
                _buildBreakdownCard(context),
              if (_task.metadata.penalty != null &&
                  _task.metadata.penalty!.penaltyPoints > 0)
                _buildPenaltyCard(context),
              if (_task.metadata.taskInsights != null)
                _buildInsightsCard(context)
              else
                _buildPendingInsightsCard(context, accent),
              if ((_task.metadata.submissionQuality ?? '').isNotEmpty)
                _buildAiSummaryCard(context),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildPendingInsightsCard(BuildContext context, Color accent) {
    final theme = Theme.of(context);
    return SectionCard(
      title: 'AI Verification & Insights',
      icon: Icons.psychology_rounded,
      color: _C.indigo,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _C.indigo.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _C.indigo.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: _C.indigo,
                size: 28,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _task.metadata.isComplete
                          ? 'Evaluation in progress'
                          : 'Awaiting Task Completion',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _task.metadata.isComplete
                          ? 'AI insights and verification are being generated in the background.'
                          : 'AI insights, consistency patterns, and verification score will generate automatically once the session is completed or finalized.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSocialTab(
    BuildContext context,
    bool isDark,
    Color accent,
    bool isOwner,
  ) {
    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 14),
              _buildSocialAndShareCard(context, isDark, accent),
            ]),
          ),
        ),
      ],
    );
  }

  // ── APP BAR ────────────────────────────────────────────────────────────

  Widget _buildAppBar(
    BuildContext context,
    bool isDark,
    Color accent,
    bool isOwner,
  ) {
    final top = MediaQuery.of(context).padding.top;
    final gradColors = _task.getCardGradient(isDarkMode: isDark);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradColors,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: top + 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    _task.aboutTask.taskName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isOwner)
                  IconButton(
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white,
                    ),
                    tooltip: 'Options',
                    onPressed: () => showTaskOptionsMenu(
                      context,
                      _task,
                      popScreenOnDelete: true,
                    ),
                  ),
              ],
            ),
          ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withValues(alpha: 0.5),
            indicator: const UnderlineTabIndicator(
              borderSide: BorderSide(color: Colors.white, width: 3),
            ),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
            tabs: const [
              Tab(
                height: 46,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 16),
                    SizedBox(width: 8),
                    Text('Overview'),
                  ],
                ),
              ),
              Tab(
                height: 46,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bar_chart_rounded, size: 16),
                    SizedBox(width: 8),
                    Text('Progress'),
                  ],
                ),
              ),
              Tab(
                height: 46,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chat_bubble_outline_rounded, size: 16),
                    SizedBox(width: 8),
                    Text('Feedback'),
                  ],
                ),
              ),
              Tab(
                height: 46,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.data_object_rounded, size: 16),
                    SizedBox(width: 8),
                    Text('Metadata'),
                  ],
                ),
              ),
              Tab(
                height: 46,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.public_rounded, size: 16),
                    SizedBox(width: 8),
                    Text('Social'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── QUICK INFO ─────────────────────────────────────────────────────────

  Widget _buildQuickInfoRow(BuildContext context, Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ChipTag(
            _task.indicators.status.toUpperCase(),
            color: _task.indicators.statusColor,
            icon: Icons.lens_rounded,
          ),
          const SizedBox(width: 8),
          ChipTag(
            _task.indicators.priority.toUpperCase(),
            color: _task.indicators.priorityColor,
            icon: Icons.flag_rounded,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _DF.date(_task.scheduledDate),
                  maxLines: 1,
                  style: TextStyle(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── ABOUT ──────────────────────────────────────────────────────────────

  Widget _buildAboutCard(BuildContext context, Color accent) {
    final about = _task.aboutTask;
    return SectionCard(
      title: 'About This Task',
      icon: Icons.info_outline_rounded,
      color: accent,
      children: [
        if (about.mediaUrl != null && about.mediaUrl!.isNotEmpty) ...[
          if (FeedbackNoteDocumentCard.isStudyNotePdf(about.mediaUrl!))
            FeedbackNoteDocumentCard(
              documentUrl: about.mediaUrl!,
              isReadOnly: true,
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 160,
                width: double.infinity,
                child: EnhancedMediaDisplay(
                  mediaFiles: [
                    EnhancedMediaFile.fromUrl(
                      id: 'banner',
                      url: about.mediaUrl!,
                    ),
                  ],
                  config: const MediaDisplayConfig(
                    layoutMode: MediaLayoutMode.single,
                    mediaBucket: MediaBucket.dailyTaskMedia,
                    allowDelete: false,
                    allowFullScreen: true,
                    borderRadius: 16,
                    imageFit: BoxFit.cover,
                    maxHeight: 160,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (about.taskDescription?.isNotEmpty ?? false)
          FuturisticDetailCard(
            label: 'Task Description & Objective',
            content: about.taskDescription!,
            icon: Icons.description_rounded,
            accent: accent,
          ),
        if (_task.location != null && _task.location!.isNotEmpty) ...[
          _InfoRow(
            icon: Icons.location_on_rounded,
            label: 'Venue / Geofence',
            value:
                '${_task.location!.name} (±${_task.location!.radiusMeters.toInt()}m)',
            color: _C.teal,
          ),
          if (_task.location!.address?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(left: 36, bottom: 8),
              child: Text(
                _task.location!.address!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
        _InfoRow(
          icon: Icons.calendar_today_rounded,
          label: 'Created At',
          value: _DF.full(_task.createdAt),
          color: _C.purple,
        ),
        _InfoRow(
          icon: Icons.update_rounded,
          label: 'Updated At',
          value: _DF.full(_task.updatedAt),
          color: _C.deepOrange,
        ),
      ],
    );
  }

  Widget _buildClassificationCard(BuildContext context) {
    return SectionCard(
      title: 'Classification',
      icon: Icons.category_rounded,
      color: _C.indigo,
      children: [
        _InfoRow(
          icon: Icons.folder_outlined,
          label: 'Category ID',
          value: _task.categoryId.isEmpty ? '—' : _task.categoryId,
          color: _C.indigo,
        ),
        _InfoRow(
          icon: Icons.style_rounded,
          label: 'Category Type',
          value: _task.categoryType.isEmpty ? '—' : _task.categoryType,
          color: _C.indigo,
        ),
        _InfoRow(
          icon: Icons.label_outline_rounded,
          label: 'Sub Type',
          value: _task.subTypes.isEmpty ? '—' : _task.subTypes,
          color: _C.cyan,
        ),
        _InfoRow(
          icon: Icons.fingerprint_rounded,
          label: 'Task ID',
          value: _task.id.length > 20
              ? '${_task.id.substring(0, 20)}…'
              : _task.id,
          color: Colors.grey,
        ),
      ],
    );
  }

  // ── PROGRESS HERO ──────────────────────────────────────────────────────

  Widget _buildProgressHero(BuildContext context, Color accent) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.10),
            accent.withValues(alpha: 0.03),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.1),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: AdvancedProgressIndicator(
              progress: _task.metadata.progress / 100,
              size: 120,
              strokeWidth: 12,
              shape: ProgressShape.circular,
              labelStyle: ProgressLabelStyle.percentage,
              labelTextStyle: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
              gradientColors: [accent.withValues(alpha: 0.55), accent],
              backgroundColor: accent.withValues(alpha: 0.12),
              showGlow: true,
              animated: !MediaQuery.disableAnimationsOf(context),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'COMPLETION',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: Colors.grey,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _task.metadata.isComplete
                      ? 'Task completed'
                      : (_task.isOverdue ? 'Overdue' : 'In progress'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                _HBar(
                  progress: _task.metadata.progress.toDouble(),
                  color: accent,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 13,
                      color: _C.cyan,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${_task.feedbackCount} feedback',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── INDICATORS (custom TaskMetricIndicator row) ───────────────────────

  Widget _buildIndicatorsRow(BuildContext context) {
    return SectionCard(
      title: 'Indicators',
      icon: Icons.speed_rounded,
      color: _C.purple,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              TaskMetricIndicator(
                type: TaskMetricType.status,
                value: _task.indicators.status,
                size: 48,
                showLabel: true,
              ),
              const SizedBox(width: 16),
              TaskMetricIndicator(
                type: TaskMetricType.priority,
                value: _task.indicators.priority,
                size: 48,
                showLabel: true,
              ),
              const SizedBox(width: 16),
              TaskMetricIndicator(
                type: TaskMetricType.progress,
                value: _task.metadata.progress,
                size: 48,
                showLabel: true,
              ),
              const SizedBox(width: 16),
              TaskMetricIndicator(
                type: TaskMetricType.rating,
                value: _task.metadata.rating,
                size: 48,
                showLabel: true,
              ),
              const SizedBox(width: 16),
              TaskMetricIndicator(
                type: TaskMetricType.overdue,
                value: _task.isOverdue,
                size: 48,
                showLabel: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── STATS GRID ─────────────────────────────────────────────────────────

  Widget _buildStatsGrid(BuildContext context) {
    final totalMinutes = _task.timeline.duration.inMinutes;
    final efficiency = totalMinutes > 0 ? (_task.metadata.progress / 100) : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              StatBox(
                icon: Icons.star_rounded,
                value: _task.metadata.rating.toStringAsFixed(1),
                label: 'Rating',
                color: _C.gold,
              ),
              const SizedBox(width: 10),
              StatBox(
                icon: Icons.bolt_rounded,
                value: '${(efficiency * 100).toInt()}%',
                label: 'Efficiency',
                color: _C.completed,
              ),
              const SizedBox(width: 10),
              StatBox(
                icon: Icons.chat_bubble_rounded,
                value: '${_task.feedbackCount}',
                label: 'Feedback',
                color: _C.inProgress,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              StatBox(
                icon: Icons.psychology_rounded,
                value: _task.indicators.difficulty.toUpperCase(),
                label: 'Difficulty',
                color: _C.cyan,
              ),
              const SizedBox(width: 10),
              StatBox(
                icon: Icons.visibility_rounded,
                value: _task.indicators.visibility.toUpperCase(),
                label: 'Visibility',
                color: _C.indigo,
              ),
              const SizedBox(width: 10),
              StatBox(
                icon: Icons.timer_outlined,
                value: '${totalMinutes}m',
                label: 'Duration',
                color: _C.deepOrange,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── META HEADER (top of Metadata tab) ─────────────────────────────────

  Widget _buildMetaHeaderCard(BuildContext context, Color accent) {
    final m = _task.metadata;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _C.indigo.withValues(alpha: 0.12),
            _C.purple.withValues(alpha: 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _C.indigo.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TASK METADATA',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.5,
              color: _C.indigo,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MetaKV(
                      'Task ID',
                      _task.id.length > 16
                          ? '…${_task.id.substring(_task.id.length - 12)}'
                          : _task.id,
                      _C.indigo,
                    ),
                    _MetaKV(
                      'User ID',
                      _task.userId.length > 16
                          ? '…${_task.userId.substring(_task.userId.length - 12)}'
                          : _task.userId,
                      _C.purple,
                    ),
                    _MetaKV(
                      'Category',
                      _task.categoryType.isEmpty ? '—' : _task.categoryType,
                      _C.cyan,
                    ),
                    _MetaKV(
                      'Sub-type',
                      _task.subTypes.isEmpty ? '—' : _task.subTypes,
                      _C.teal,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF5C6BC0), Color(0xFF9575CD)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${m.netPoints > 0 ? '+' : ''}${m.netPoints}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Text(
                          'NET PTS',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ChipTag(
                    m.isComplete ? 'COMPLETE' : 'PENDING',
                    color: m.isComplete ? _C.completed : _C.pending,
                    icon: m.isComplete
                        ? Icons.check_circle_rounded
                        : Icons.pending_rounded,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _MetaStatPill('Earned', '${m.pointsEarned} pts', _C.completed),
              const SizedBox(width: 8),
              _MetaStatPill('Penalty', '-${m.penaltyPoints} pts', _C.missed),
              const SizedBox(width: 8),
              _MetaStatPill(
                'Rating',
                '${m.rating.toStringAsFixed(1)}★',
                _C.gold,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── SCORE BREAKDOWN ────────────────────────────────────────────────────

  Widget _buildBreakdownCard(BuildContext context) {
    final b = _task.metadata.breakdown!;

    final entries = <(String, int, Color, IconData)>[
      ('Feedback', b.feedbackPoints, _C.completed, Icons.check_circle_outline),
      ('Media', b.mediaPoints, _C.cyan, Icons.image_outlined),
      ('Text', b.textPoints, _C.indigo, Icons.text_fields),
      ('Priority', b.priorityPoints, _C.deepOrange, Icons.priority_high),
      ('On-Time', b.onTimeBonus, _C.teal, Icons.timer_outlined),
      ('Duration', b.durationPoints, _C.purple, Icons.hourglass_empty),
    ];
    final maxVal = entries
        .map((e) => e.$2)
        .fold<int>(1, (a, c) => c > a ? c : a)
        .clamp(1, 999999);
    final bars = entries
        .map((e) => ChartBar(e.$1, (e.$2 / maxVal * 100), e.$3))
        .toList();

    final slotPenalty = b.slotPenalty;
    final overduePenalty = b.overduePenalty;

    return SectionCard(
      title: 'Score Breakdown',
      icon: Icons.bar_chart_rounded,
      color: _C.gold,
      children: [
        MiniBarChart(bars: bars, height: 110),
        const SizedBox(height: 10),
        ...entries.map(
          (e) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(e.$4, size: 16, color: e.$3.withValues(alpha: 0.8)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    e.$1,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '+${e.$2}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: e.$3,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (slotPenalty > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.error_outline, size: 16, color: _C.missed),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Missed Slots',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '-$slotPenalty',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _C.missed,
                  ),
                ),
              ],
            ),
          ),
        if (overduePenalty > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(
                  Icons.history_toggle_off,
                  size: 16,
                  color: _C.missed,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Overdue Time',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '-$overduePenalty',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _C.missed,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ── PENALTY ────────────────────────────────────────────────────────────

  Widget _buildPenaltyCard(BuildContext context) {
    final penalty = _task.metadata.penalty!;
    return SectionCard(
      title: 'Penalty Applied',
      icon: Icons.warning_amber_rounded,
      color: _C.missed,
      children: [
        Row(
          children: [
            Text(
              '-${penalty.penaltyPoints} Pts',
              style: const TextStyle(
                color: _C.missed,
                fontSize: 26,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Spacer(),
            if (penalty.aiPenaltyApplied)
              const ChipTag(
                'AI FLAGGED',
                color: _C.missed,
                icon: Icons.smart_toy_outlined,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          penalty.reason,
          style: TextStyle(
            color: _C.missed.withValues(alpha: 0.85),
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ── REWARD ─────────────────────────────────────────────────────────────

  Widget _buildRewardCard(BuildContext context, Color accent) {
    final package = _rewardPackage;
    final theme = Theme.of(context);

    return SectionCard(
      title: 'Points & Reward',
      icon: Icons.stars_rounded,
      color: _C.gold,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF5C6BC0), Color(0xFF9575CD)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(Icons.stars_rounded, color: Colors.white, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'POINTS EARNED',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${_task.metadata.pointsEarned} Pts',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_task.metadata.netPoints != _task.metadata.pointsEarned) ...[
                const SizedBox(width: 8),
                ChipTag(
                  'Net ${_task.metadata.netPoints}',
                  color: Colors.white,
                  icon: Icons.calculate_outlined,
                ),
              ],
            ],
          ),
        ),
        if (package.earned) ...[
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PremiumRewardBox(
                taskId: _task.id,
                taskType: 'day_task',
                taskTitle: _task.aboutTask.taskName,
                rewardPackage: package,
                width: 84,
                height: 84,
                borderRadius: BorderRadius.circular(18),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      package.tagName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: package.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      package.rewardDisplayName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChipTag(
                          'Tier ${package.tierLevel}',
                          color: package.primaryColor,
                        ),
                        ChipTag(package.source.label, color: _C.indigo),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (package.tagReason.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: package.primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                package.tagReason,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
              ),
            ),
          ],
        ],
      ],
    );
  }

  // ── ACHIEVEMENTS ───────────────────────────────────────────────────────

  Widget _buildAchievementsCard(BuildContext context) {
    final achievements = _task.metadata.achievements;
    final theme = Theme.of(context);
    return SectionCard(
      title: 'Achievements',
      icon: Icons.military_tech_rounded,
      color: _C.purple,
      children: [
        Text(
          'Total Bonus: +${_task.metadata.totalAchievementBonus} pts',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: _C.purple,
          ),
        ),
        const SizedBox(height: 10),
        ...achievements.map(
          (a) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _C.purple.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Text(a.icon, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      if (a.earnedAt != null)
                        Text(
                          _DF.date(a.earnedAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.45,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                ChipTag('+${a.bonusPoints}', color: _C.purple),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── AI SUMMARY ─────────────────────────────────────────────────────────

  Widget _buildAiSummaryCard(BuildContext context) {
    final quality = _task.metadata.submissionQuality!;
    return SectionCard(
      title: 'Submission Quality',
      icon: Icons.auto_awesome_rounded,
      color: QualityTierBanner.tierColor(quality),
      children: [QualityTierBanner(quality: quality)],
    );
  }

  // ── TIMELINE ───────────────────────────────────────────────────────────

  Widget _buildTimelineCard(BuildContext context, Color accent) {
    final tl = _task.timeline;
    final now = DateTime.now();
    return SectionCard(
      title: 'Timeline',
      icon: Icons.schedule_rounded,
      color: _C.teal,
      children: [
        _HBar(
          progress: tl.timeProgress,
          color: tl.overdue ? _C.missed : _C.teal,
          showPercent: true,
        ),
        const SizedBox(height: 14),
        _TimelineDot(
          label: 'Start',
          date: tl.startingTime,
          color: _C.inProgress,
          icon: Icons.play_circle_outline_rounded,
          isPast: now.isAfter(tl.startingTime.toLocal()),
        ),
        const Padding(
          padding: EdgeInsets.only(left: 19),
          child: SizedBox(height: 4),
        ),
        _TimelineDot(
          label: 'End',
          date: tl.endingTime,
          color: tl.overdue ? _C.missed : accent,
          icon: Icons.flag_rounded,
          isPast: now.isAfter(tl.endingTime.toLocal()),
        ),
        const Padding(
          padding: EdgeInsets.only(left: 19),
          child: SizedBox(height: 4),
        ),
        _TimelineDot(
          label: 'Completed',
          date: tl.completionTime,
          color: _C.completed,
          icon: Icons.check_circle_rounded,
          isPast: tl.completionTime != null,
        ),
        const SizedBox(height: 12),
        _InfoRow(
          icon: Icons.hourglass_empty_rounded,
          label: 'Total Duration',
          value: '${tl.duration.inMinutes} mins',
          color: _C.purple,
        ),
        if (tl.completionTime != null)
          _InfoRow(
            icon: tl.wasCompletedOnTime
                ? Icons.verified_rounded
                : Icons.timer_off_rounded,
            label: 'Completed On Time',
            value: tl.wasCompletedOnTime ? 'Yes' : 'No',
            color: tl.wasCompletedOnTime ? _C.completed : _C.missed,
          ),
        if ((tl.timezone ?? '').isNotEmpty)
          _InfoRow(
            icon: Icons.language_rounded,
            label: 'Timezone',
            value: tl.timezone!,
            color: _C.cyan,
          ),
      ],
    );
  }

  // ── AI INSIGHTS ────────────────────────────────────────────────────────

  Widget _buildInsightsCard(BuildContext context) {
    final insights = _task.metadata.taskInsights!;
    final p = insights.patterns;
    final theme = Theme.of(context);

    return SectionCard(
      title: 'AI Task Insights',
      icon: Icons.psychology_rounded,
      color: _C.indigo,
      children: [
        if (insights.strengths.isNotEmpty)
          FuturisticDetailCard(
            label: 'Key Strengths',
            items: insights.strengths,
            icon: Icons.star_rounded,
            accent: _C.completed,
          ),
        if (insights.areasForImprovement.isNotEmpty)
          FuturisticDetailCard(
            label: 'Areas for Improvement',
            items: insights.areasForImprovement,
            icon: Icons.build_rounded,
            accent: _C.pending,
          ),
        if (insights.recommendations.isNotEmpty)
          FuturisticDetailCard(
            label: 'AI Recommendations',
            items: insights.recommendations,
            icon: Icons.lightbulb_rounded,
            accent: _C.indigo,
          ),
        if (p.consistencyRating.isNotEmpty ||
            p.engagementLevel.isNotEmpty ||
            p.averageFeedbackQuality.isNotEmpty ||
            p.mediaTypesProvided.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Patterns',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: _C.cyan,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (p.consistencyRating.isNotEmpty)
                ChipTag('Consistency: ${p.consistencyRating}', color: _C.cyan),
              if (p.engagementLevel.isNotEmpty)
                ChipTag('Engagement: ${p.engagementLevel}', color: _C.purple),
              if (p.averageFeedbackQuality.isNotEmpty)
                ChipTag('Quality: ${p.averageFeedbackQuality}', color: _C.teal),
              if (p.feedbackEntriesSubmitted > 0)
                ChipTag(
                  '${p.feedbackEntriesSubmitted} entries',
                  color: _C.indigo,
                ),
              ...p.mediaTypesProvided.map(
                (m) => ChipTag(m, color: _C.deepOrange),
              ),
            ],
          ),
          if ((p.completionTime ?? '').isNotEmpty ||
              (p.timeBeforeDeadline ?? '').isNotEmpty) ...[
            const SizedBox(height: 16),
            if ((p.completionTime ?? '').isNotEmpty)
              _InfoRow(
                icon: Icons.access_time_rounded,
                label: 'Completion Time',
                value: p.completionTime!,
                color: _C.teal,
              ),
            if ((p.timeBeforeDeadline ?? '').isNotEmpty)
              _InfoRow(
                icon: Icons.hourglass_bottom_rounded,
                label: 'Time Before Deadline',
                value: p.timeBeforeDeadline!,
                color: _C.pending,
              ),
          ],
        ],
      ],
    );
  }

  // ── SOCIAL & SHARE ─────────────────────────────────────────────────────

  Widget _buildSocialAndShareCard(
    BuildContext context,
    bool isDark,
    Color accent,
  ) {
    final profile = context.watch<ProfileProvider>().currentProfile;
    final si = _task.socialInfo;
    final sh = _task.shareInfo;
    final authUserId = _safeCurrentUserId();
    final isOwner = _task.userId == authUserId;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        children: [
          SocialInfoSection(
            accentColor: accent,
            isAuthUser: isOwner,
            isVisibleToPublic: sh.isVisibleToPublic,
            authorName: profile?.displayName ?? 'Owner',
            authorAvatar: profile?.profileUrl,
            authorHandle: profile?.username != null
                ? '@${profile!.username}'
                : '@creator',
            sourceItem: _task,
            postType: 'day_task',
            visibilitySettings:
                si.visibilitySettings ?? const SectionVisibilitySettings(),
            onVisibilityChanged: (newSettings) async {
              final updated = _task.copyWith(
                socialInfo: _task.socialInfo.copyWith(
                  visibilitySettings: newSettings,
                ),
              );
              await context.read<DayTaskProvider>().updateTask(updated);
            },
            socialInfo: SharedSocialInfo(
              isPosted: si.isPosted,
              visibility: si.visibility,
              postId: si.postId ?? '',
              likesCount: si.likesCount,
              commentsCount: si.commentsCount,
              sharesCount: si.sharesCount,
              chatShareCount: _chatShareCount,
              postedAt: si.postedAt,
              postInsights: si.postInsights != null
                  ? SharedPostInsights(
                      engagementRate: si.postInsights!.engagementRate,
                      reach: si.postInsights!.reach,
                      audienceSentiment: si.postInsights!.audienceSentiment,
                      topComments: si.postInsights!.topComments
                          .map(
                            (c) => SharedTopComment(
                              user: c.user,
                              text: c.text,
                              timestamp:
                                  DateTime.tryParse(c.timestamp) ??
                                  DateTime.now(),
                            ),
                          )
                          .toList(),
                    )
                  : null,
              visibilitySettings:
                  si.visibilitySettings ?? const SectionVisibilitySettings(),
            ),
          ),
          const SizedBox(height: 16),
          ShareInfoSection(
            isAuthUser: isOwner,
            accentColor: accent,
            sourceItem: _task,
            postType: 'day_task',
            chatShareCount: _chatShareCount,
            onShareVisibilityChanged: (isVisible) async {
              final updatedShareInfo = _task.shareInfo.copyWith(
                isVisibleToPublic: isVisible,
              );
              final updatedTask = _task.copyWith(shareInfo: updatedShareInfo);
              await context.read<DayTaskProvider>().updateTask(updatedTask);
            },
            shareInfo: SharedShareInfo(
              isShared: sh.isShared,
              shareType: sh.shareType,
              shareCount: sh.shareCount,
              shareLink: sh.shareLink ?? '',
              sharedWith:
                  sh.shareAnalytics?.sharedWithUsers
                      ?.map((e) => e.userId)
                      .toList() ??
                  const [],
              lastSharedAt: sh.lastSharedAt,
              shareAnalytics: sh.shareAnalytics != null
                  ? SharedShareAnalytics(
                      views: sh.shareAnalytics!.views ?? 0,
                      uniqueViewers: sh.shareAnalytics!.uniqueViewers ?? 0,
                      clickThroughRate:
                          sh.shareAnalytics!.clickThroughRate ?? '',
                      sharedByOthers: sh.shareAnalytics!.sharedByOthers ?? 0,
                      sharesPerRecipient:
                          sh.shareAnalytics!.sharesPerRecipient ?? 0.0,
                    )
                  : null,
              isVisibleToPublic: sh.isVisibleToPublic,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOCAL HORIZONTAL BAR
// ─────────────────────────────────────────────────────────────────────────────

class _HBar extends StatelessWidget {
  final double progress;
  final Color color;
  final double height;
  final bool showPercent;
  const _HBar({
    required this.progress,
    required this.color,
    this.showPercent = false,
  }) : height = 8;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: CustomProgressIndicator(
          progress: (progress / 100).clamp(0.0, 1.0),
          progressBarName: '',
          progressColor: color,
          backgroundColor: color.withValues(alpha: 0.12),
          baseHeight: height,
          progressLabelDisplay: ProgressLabelDisplay.none,
          borderRadius: 99,
          padding: EdgeInsets.zero,
          margin: EdgeInsets.zero,
        ),
      ),
      if (showPercent) ...[
        const SizedBox(width: 8),
        Text(
          '${progress.toInt()}%',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// META KEY-VALUE ROW
// ─────────────────────────────────────────────────────────────────────────────

class _MetaKV extends StatelessWidget {
  final String k;
  final String v;
  final Color color;
  const _MetaKV(this.k, this.v, this.color);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$k:  ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontStyle: FontStyle.italic,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              letterSpacing: 0.2,
            ),
          ),
          Flexible(
            child: Text(
              v,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// META STAT PILL
// ─────────────────────────────────────────────────────────────────────────────

class _MetaStatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MetaStatPill(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: color.withValues(alpha: 0.7),
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
