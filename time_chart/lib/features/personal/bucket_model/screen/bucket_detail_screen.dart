import 'package:time_chart/features/personal/shared_widgets/personal_widgets/share_info_section.dart';
// lib/features/personal/bucket_model/screen/bucket_detail_screen.dart
//
// 5-Tab Bucket Detail Screen — May 2026
// Tab 1: Details   (description, motivation, outcome, media, category)
// Tab 2: Timeline  (visual timeline, dates, progress bar)
// Tab 3: Checklist (expandable items with feedback cards)
// Tab 4: Analysis  (scoring, rings, bar chart, AI insights, reward)
// Tab 5: Social    (post info, share info, engagement stats)
//
// Uses: BucketModel, TaskMetricIndicator, AdvancedProgressIndicator,
//       CardColorHelper, RewardPackage, PremiumRewardBox
// ---------------------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_options_menu.dart';
import 'package:time_chart/features/personal/bucket_model/bottom_sheets/checklist_feedback_bottom_sheet.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../../media_utility/media_display.dart';
import '../../../../media_utility/universal_media_service.dart';
import '../../../../widgets/metric_indicators.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_visibility_toggle.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';

import '../../shared_widgets/personal_widgets/feedback_section.dart';
import '../../shared_widgets/personal_widgets/social_info_section.dart';
import '../../shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import '../../../../widgets/circular_progress_indicator.dart';
import '../../../../widgets/bar_progress_indicator.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LOCAL DATE/COLOR HELPERS
// ─────────────────────────────────────────────────────────────────────────────

class _DC {
  static const Color completed = Color(0xFF4CAF50);
  static const Color inProgress = Color(0xFF2196F3);
  static const Color pending = Color(0xFFFF9800);
  static const Color missed = Color(0xFFF44336);
  static const Color gold = Color(0xFFFFB300);
  static const Color purple = Color(0xFF9C27B0);
  static const Color cyan = Color(0xFF00BCD4);
  static const Color deepOrange = Color(0xFFFF7043);
  static const Color teal = Color(0xFF009688);
  static const Color indigo = Color(0xFF3F51B5);
  static const Color pink = Color(0xFFE91E63);
}

class _DF {
  static String full(DateTime? d) =>
      d == null ? '—' : DateFormat('EEE, MMM dd yyyy').format(d);
  static String daysLeft(DateTime? end) {
    if (end == null) return '—';
    final d = end.difference(DateTime.now()).inDays;
    if (d < 0) return '${-d}d overdue';
    if (d == 0) return 'Due today';
    return '${d}d left';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED CARD WRAPPER
// ─────────────────────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  const _Card({
    required this.title,
    required this.icon,
    required this.accent,
    required this.children,
  }) : padding = const EdgeInsets.all(14);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.3)),
          Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

// Info row inside a _Card
class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Widget? trailing;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  }) : trailing = null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: CustomTextField(
              readOnly: true,
              label: label,
              controller: TextEditingController(text: value),
              prefixIcon: icon,
              fillColor: color.withValues(alpha: 0.04),
              borderColor: color.withValues(alpha: 0.15),
              focusedBorderColor: color.withValues(alpha: 0.3),
              isDense: true,
              maxLines: null,
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

// Colored badge pill
class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
    ),
  );
}

// Horizontal progress bar with percent
class _HBar extends StatelessWidget {
  final double progress;
  final Color color;
  final double height;
  final bool showPercent;
  const _HBar({required this.progress, required this.color, this.height = 8})
    : showPercent = false;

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
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class BucketDetailScreen extends StatefulWidget {
  final BucketModel bucket;
  const BucketDetailScreen({super.key, required this.bucket});

  @override
  State<BucketDetailScreen> createState() => _BucketDetailScreenState();
}

class _BucketDetailScreenState extends State<BucketDetailScreen>
    with TickerProviderStateMixin {
  late TabController _tab;

  static const _tabs = [
    ('Overview', Icons.info_outline_rounded),
    ('Timeline', Icons.schedule_rounded),
    ('Checklist', Icons.checklist_rounded),
    ('Analysis', Icons.analytics_rounded),
    ('Social', Icons.public_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  BucketModel get b {
    try {
      return context.read<BucketProvider>().getById(widget.bucket.bucketId) ??
          widget.bucket;
    } catch (_) {
      return widget.bucket;
    }
  }

  Color get _accent => CardColorHelper.getPriorityColor(b.metadata.priority);

  @override
  Widget build(BuildContext context) {
    context.watch<BucketProvider>(); // Rebuild when provider updates
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grad = b.getCardGradient(isDarkMode: isDark);
    final authUserId = Supabase.instance.client.auth.currentUser?.id;
    final isOwner = b.userId == authUserId;
    final v = b.socialInfo.visibilitySettings ?? const SectionVisibilitySettings();

    return SafeArea(
      top: false,
      child: Scaffold(
        floatingActionButton: isOwner && b.status != 'completed'
            ? FloatingActionButton.extended(
                onPressed: () {
                  final pendingIdx = b.checklist.indexWhere((i) => !i.done);
                  final targetIdx = pendingIdx != -1
                      ? pendingIdx
                      : (b.checklist.isNotEmpty ? 0 : -1);
                  if (targetIdx != -1) {
                    ChecklistFeedbackAddDialog.show(
                      context,
                      b,
                      b.checklist[targetIdx],
                      targetIdx,
                    );
                  }
                },
                icon: const Icon(Icons.rate_review_rounded),
                label: const Text('Add Feedback'),
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              )
            : null,
        body: NestedScrollView(
          headerSliverBuilder: (ctx, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(ctx),
              sliver: SliverToBoxAdapter(
                child: _AppBar(
                  bucket: b,
                  grad: grad,
                  tab: _tab,
                  tabs: _tabs,
                  accent: _accent,
                  isOwner: isOwner,
                ),
              ),
            ),
          ],
          body: TabBarView(
            controller: _tab,
            children: [
              (!isOwner && !v.showOverview)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Details',
                      icon: Icons.info_outline_rounded,
                      accent: _accent,
                    )
                  : _Tab1Details(b: b, accent: _accent),
              (!isOwner && !v.showWeeklyInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Timeline',
                      icon: Icons.timeline_rounded,
                      accent: _accent,
                    )
                  : _Tab2Timeline(b: b, accent: _accent),
              (!isOwner && !v.showFeedback)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Checklist',
                      icon: Icons.checklist_rounded,
                      accent: _accent,
                    )
                  : _Tab3Checklist(b: b, accent: _accent, isOwner: isOwner),
              (!isOwner && !v.showMetadata)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Analysis',
                      icon: Icons.donut_large_rounded,
                      accent: _accent,
                    )
                  : _Tab4Analysis(b: b, accent: _accent),
              (!isOwner && !v.showSocialInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Social Info',
                      icon: Icons.public_rounded,
                      accent: _accent,
                    )
                  : _Tab5Social(b: b, isOwner: isOwner),
            ],
          ),
        ),
      ),
    );
  }
}
// ─────────────────────────────────────────────────────────────────────────────
// APP BAR  (gradient + tabs)
// ─────────────────────────────────────────────────────────────────────────────

class _AppBar extends StatelessWidget {
  final BucketModel bucket;
  final List<Color> grad;
  final TabController tab;
  final List<(String, IconData)> tabs;
  final Color accent;
  final bool isOwner;

  const _AppBar({
    required this.bucket,
    required this.grad,
    required this.tab,
    required this.tabs,
    required this.accent,
    required this.isOwner,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final b = bucket;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: grad,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        children: [
          SizedBox(height: top),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    b.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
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
                      size: 22,
                    ),
                    tooltip: 'Options',
                    onPressed: () {
                      showBucketOptionsMenu(
                        context: context,
                        bucket: b,
                        position: Offset(
                          MediaQuery.sizeOf(context).width - 40,
                          top + 40,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          TabBar(
            controller: tab,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withValues(alpha: 0.5),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
            indicator: UnderlineTabIndicator(
              borderSide: const BorderSide(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(2),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tabs: tabs
                .map(
                  (t) => Tab(
                    height: 46,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(t.$2, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            t.$1,
                            softWrap: false,
                            overflow: TextOverflow.visible,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1 — DETAILS
// ─────────────────────────────────────────────────────────────────────────────

class _Tab1Details extends StatelessWidget {
  final BucketModel b;
  final Color accent;
  const _Tab1Details({required this.b, required this.accent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = b.details;
    final done = b.checklist.where((i) => i.done).length;
    final total = b.checklist.length;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 12, bottom: 100),
          sliver: SliverList.list(
            children: [
              // Hero media (if any)
              if (details.mediaUrl.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: SizedBox(
                      height: 200,
                      child: EnhancedMediaDisplay(
                        mediaFiles: convertUrlsToEnhancedMedia(
                          details.mediaUrl,
                        ),
                        config: MediaDisplayConfig(
                          layoutMode: details.mediaUrl.length == 1
                              ? MediaLayoutMode.single
                              : MediaLayoutMode.carousel,
                          mediaBucket: MediaBucket.bucketMedia,
                          allowDelete: false,
                          allowFullScreen: true,
                          borderRadius: 20,
                          imageFit: BoxFit.cover,
                          maxHeight: 200,
                        ),
                      ),
                    ),
                  ),
                ),

              // Progress hero card
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accent.withValues(alpha: 0.12),
                      accent.withValues(alpha: 0.04),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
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
                      width: 96,
                      height: 96,
                      child: AdvancedProgressIndicator(
                        progress: (b.metadata.progress / 100).clamp(0.0, 1.0),
                        size: 96,
                        strokeWidth: 8,
                        shape: ProgressShape.circular,
                        gradientColors: [accent.withValues(alpha: 0.6), accent],
                        backgroundColor: accent.withValues(alpha: 0.12),
                        labelStyle: ProgressLabelStyle.percentage,
                        labelTextStyle: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: accent,
                        ),
                        animated: true,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.checklist_rounded,
                                size: 13,
                                color: accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$done / $total tasks',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.flag_rounded,
                                size: 13,
                                color: b.isOverdue ? _DC.missed : accent,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  b.timeline.dueDate != null
                                      ? 'Due: ${_DF.full(b.timeline.dueDate)} \u2022 ${_DF.daysLeft(b.timeline.dueDate)}'
                                      : 'Open-ended goal (no due date)',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: b.isOverdue
                                        ? _DC.missed
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.7),
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _HBar(
                            progress: total == 0 ? 0 : (done / total * 100),
                            color: accent,
                          ),
                          const SizedBox(height: 8),
                          if (b.isCompleted)
                            _Badge(label: 'Completed 🎉', color: _DC.completed)
                          else if (b.isMissed)
                            _Badge(label: 'Missed ✗', color: _DC.missed),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              _Card(
                title: 'About This Bucket',
                icon: Icons.info_outline_rounded,
                accent: accent,
                children: [
                  _InfoRow(
                    icon: Icons.speed_rounded,
                    label: 'Status',
                    value: b.metadata.status.toUpperCase().replaceAll('_', ' '),
                    color: _DC.cyan,
                  ),
                  _InfoRow(
                    icon: Icons.flag_rounded,
                    label: 'Priority',
                    value: b.metadata.priority.toUpperCase(),
                    color: b.metadata.priority == 'high'
                        ? _DC.missed
                        : (b.metadata.priority == 'low'
                              ? Colors.grey
                              : _DC.gold),
                  ),
                  if (b.details.location != null &&
                      b.details.location!.isNotEmpty) ...[
                    _InfoRow(
                      icon: Icons.location_on_rounded,
                      label: 'Venue / Geofence',
                      value:
                          '${b.details.location!.name} (±${b.details.location!.radiusMeters.toInt()}m)',
                      color: accent,
                    ),
                    if (b.details.location!.address?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(left: 36, bottom: 8),
                        child: Text(
                          b.details.location!.address!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                  _InfoRow(
                    icon: Icons.play_circle_outline_rounded,
                    label: 'Start Date',
                    value: _DF.full(
                      b.timeline.startDate ?? b.timeline.addedDate,
                    ),
                    color: _DC.inProgress,
                  ),
                  _InfoRow(
                    icon: Icons.flag_rounded,
                    label: 'Due Date',
                    value: b.timeline.dueDate != null
                        ? _DF.full(b.timeline.dueDate)
                        : 'Not set (Open-ended)',
                    color: b.isOverdue ? _DC.missed : _DC.deepOrange,
                  ),
                  if (b.timeline.dueDate != null)
                    _InfoRow(
                      icon: Icons.timelapse_rounded,
                      label: 'Timeline Status',
                      value: _DF.daysLeft(b.timeline.dueDate),
                      color: b.isOverdue ? _DC.missed : _DC.teal,
                    ),
                  if (b.timeline.completeDate != null)
                    _InfoRow(
                      icon: Icons.check_circle_rounded,
                      label: 'Completed Date',
                      value: _DF.full(b.timeline.completeDate),
                      color: _DC.completed,
                    ),
                  if (details.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: CustomTextField(
                        readOnly: true,
                        maxLines: null,
                        label: 'Description',
                        labelIcon: Icons.description_rounded,
                        controller: TextEditingController(
                          text: details.description,
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        labelStyle: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.bold,
                        ),
                        borderColor: accent.withValues(alpha: 0.3),
                        fillColor: accent.withValues(alpha: 0.05),
                      ),
                    ),
                  if (details.motivation.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: CustomTextField(
                        readOnly: true,
                        maxLines: null,
                        label: 'Motivation',
                        labelIcon: Icons.favorite_rounded,
                        controller: TextEditingController(
                          text: details.motivation,
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        labelStyle: const TextStyle(
                          color: _DC.pink,
                          fontWeight: FontWeight.bold,
                        ),
                        borderColor: _DC.pink.withValues(alpha: 0.3),
                        fillColor: _DC.pink.withValues(alpha: 0.05),
                      ),
                    ),
                  if (details.outCome.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: CustomTextField(
                        readOnly: true,
                        maxLines: null,
                        label: 'Desired Outcome',
                        labelIcon: Icons.emoji_events_rounded,
                        controller: TextEditingController(
                          text: details.outCome,
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        labelStyle: const TextStyle(
                          color: _DC.gold,
                          fontWeight: FontWeight.bold,
                        ),
                        borderColor: _DC.gold.withValues(alpha: 0.3),
                        fillColor: _DC.gold.withValues(alpha: 0.05),
                      ),
                    ),
                  _InfoRow(
                    icon: Icons.calendar_today_rounded,
                    label: 'Created At',
                    value: _DF.full(b.createdAt),
                    color: _DC.purple,
                  ),
                  _InfoRow(
                    icon: Icons.update_rounded,
                    label: 'Updated At',
                    value: _DF.full(b.updatedAt),
                    color: _DC.deepOrange,
                  ),
                ],
              ),

              // Category section
              _Card(
                title: 'Classification',
                icon: Icons.category_rounded,
                accent: _DC.indigo,
                children: [
                  _InfoRow(
                    icon: Icons.folder_outlined,
                    label: 'Category ID',
                    value: b.categoryId ?? '—',
                    color: _DC.indigo,
                  ),
                  _InfoRow(
                    icon: Icons.style_rounded,
                    label: 'Category Type',
                    value: b.categoryType ?? '—',
                    color: _DC.indigo,
                  ),
                  _InfoRow(
                    icon: Icons.label_outline_rounded,
                    label: 'Sub Type',
                    value: b.subTypes ?? '—',
                    color: _DC.cyan,
                  ),
                  _InfoRow(
                    icon: Icons.fingerprint_rounded,
                    label: 'Bucket ID',
                    value: b.id.length > 20
                        ? '${b.id.substring(0, 20)}…'
                        : b.id,
                    color: Colors.grey,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 — TIMELINE
// ─────────────────────────────────────────────────────────────────────────────

class _Tab2Timeline extends StatelessWidget {
  final BucketModel b;
  final Color accent;
  const _Tab2Timeline({required this.b, required this.accent});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final tl = b.timeline;
    final now = DateTime.now();

    // calculate timeline progress
    double pct = 0.0;
    bool overdue = false;
    final start = tl.startDate ?? tl.addedDate;
    if (tl.dueDate != null) {
      final total = tl.dueDate!.difference(start).inDays;
      final elapsed = now.difference(start).inDays;
      pct = total > 0 ? (elapsed / total).clamp(0.0, 1.0) : 0.0;
      overdue = now.isAfter(tl.dueDate!) && !b.isCompleted;
    }
    final barColor = overdue ? _DC.missed : accent;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 12, bottom: 100),
          sliver: SliverList.list(
            children: [
              // Visual timeline arc
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accent.withValues(alpha: 0.10),
                      accent.withValues(alpha: 0.03),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: accent.withValues(alpha: 0.2)),
                ),
                child: Column(
                  children: [
                    // Arc progress
                    SizedBox(
                      height: 130,
                      child: AdvancedProgressIndicator(
                        progress: tl.dueDate == null ? 0.0 : pct,
                        size: 130,
                        strokeWidth: 14,
                        shape: ProgressShape.arc,
                        arcStartAngle: -200,
                        arcSweepAngle: 220,
                        gradientColors: [
                          barColor.withValues(alpha: 0.5),
                          barColor,
                        ],
                        backgroundColor: barColor.withValues(alpha: 0.12),
                        labelStyle: ProgressLabelStyle.percentage,
                        labelTextStyle: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: barColor,
                        ),
                        animated: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tl.dueDate == null
                          ? 'Open-Ended Goal'
                          : _DF.daysLeft(tl.dueDate),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                      ),
                    ),
                    if (tl.dueDate != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Due: ${_DF.full(tl.dueDate)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: barColor.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Vertical timeline events
              _VerticalTimeline(b: b, accent: accent),

              if (overdue && !b.isCompleted)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: TaskMetricIndicator(
                    type: TaskMetricType.overdue,
                    value: true,
                    size: 36,
                    showLabel: true,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VerticalTimeline extends StatelessWidget {
  final BucketModel b;
  final Color accent;
  const _VerticalTimeline({required this.b, required this.accent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final tl = b.timeline;

    final events = <(String, DateTime?, Color, IconData, bool)>[
      (
        'Added',
        tl.addedDate,
        Colors.grey,
        Icons.add_circle_outline_rounded,
        true,
      ),
      if (tl.startDate != null)
        (
          'Start',
          tl.startDate,
          _DC.inProgress,
          Icons.play_circle_outline_rounded,
          now.isAfter(tl.startDate!),
        ),
      if (tl.dueDate != null)
        (
          'Due Date',
          tl.dueDate,
          (now.isAfter(tl.dueDate!) && !b.isCompleted)
              ? _DC.missed
              : _DC.deepOrange,
          Icons.flag_rounded,
          now.isAfter(tl.dueDate!),
        )
      else
        ('Due Date', null, Colors.grey, Icons.flag_outlined, false),
      if (tl.completeDate != null)
        (
          'Done',
          tl.completeDate,
          _DC.completed,
          Icons.check_circle_rounded,
          true,
        ),
    ];

    // Add feedbacks to the timeline events
    for (var item in b.checklist) {
      for (var fb in item.feedbacks) {
        events.add((
          'Feedback',
          fb.timestamp,
          _DC.cyan,
          Icons.chat_bubble_outline_rounded,
          true,
        ));
      }
    }

    // Sort all events chronologically (oldest to newest, or newest first?)
    // Typically a vertical timeline flows from top to bottom.
    // If we want oldest at the top, we sort ascending.
    events.sort((e1, e2) {
      if (e1.$2 == null && e2.$2 == null) return 0;
      if (e1.$2 == null) return 1;
      if (e2.$2 == null) return -1;
      return e1.$2!.compareTo(e2.$2!);
    });

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          for (int i = 0; i < events.length; i++) ...[
            _TimelineEvent(
              label: events[i].$1,
              date: events[i].$2,
              color: events[i].$3,
              icon: events[i].$4,
              isPast: events[i].$5,
            ),
            if (i < events.length - 1)
              Padding(
                padding: const EdgeInsets.only(left: 19),
                child: Container(
                  width: 2,
                  height: 28,
                  color: accent.withValues(alpha: 0.3),
                ),
              ),
          ],

          if (tl.timezone != null) ...[
            const SizedBox(height: 16),
            Divider(color: accent.withValues(alpha: 0.1)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.language_rounded, size: 14, color: Colors.grey),
                const SizedBox(width: 6),
                Text(
                  'Timezone: ${tl.timezone}',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TimelineEvent extends StatelessWidget {
  final String label;
  final DateTime? date;
  final Color color;
  final IconData icon;
  final bool isPast;
  const _TimelineEvent({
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
          width: 40,
          height: 40,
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
            size: 18,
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
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
        if (isPast)
          Icon(Icons.check_circle_rounded, color: _DC.completed, size: 16),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3 — CHECKLIST  (expandable cards with feedback)
// ─────────────────────────────────────────────────────────────────────────────

class _Tab3Checklist extends StatelessWidget {
  final BucketModel b;
  final Color accent;
  final bool isOwner;
  const _Tab3Checklist({
    required this.b,
    required this.accent,
    required this.isOwner,
  });

  @override
  Widget build(BuildContext context) {
    if (b.checklist.isEmpty) {
      return CustomScrollView(
        slivers: [
          SliverOverlapInjector(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Center(
                child: Text(
                  'No checklist items found.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          ),
        ],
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
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = b.checklist[index];

              final entries = item.feedbacks.map((f) {
                final c = f.content;
                return FeedbackEntryViewData(
                  date: f.timestamp,
                  dayOfWeek: null,
                  feedbackText: c.feedbackText,
                  keyLearnings: c.keyLearnings,
                  challengesFaced: c.challengesFaced,
                  media: c.mediaUrls
                      .map(
                        (m) => FeedbackMediaViewData(type: 'image', url: m.url),
                      )
                      .toList(),
                  status: item.done ? 'completed' : 'pending',
                  aiVerified: f.isAiVerified,
                  aiFeedback: f.aiFeedback,
                  specialRecognition: f.feedbackInsights?.specialRecognition,
                  feedbackCount: 1,
                  strengths: const [],
                  recommendations: const [],
                  areasForImprovement: const [],
                  tomorrowFocus: null,
                  isVisibleToPublic: item.isVisibleToPublic,
                );
              }).toList();

              return Card(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: accent.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Checklist Item Header
                    ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      onTap: isOwner
                          ? () => ChecklistFeedbackAddDialog.show(
                              context,
                              b,
                              item,
                              index,
                            )
                          : null,
                      leading: CircleAvatar(
                        backgroundColor: item.done
                            ? accent.withValues(alpha: 0.15)
                            : Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                        child: Icon(
                          item.done
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked,
                          color: item.done
                              ? accent
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      title: Text(
                        item.task,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              decoration: item.done
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${item.points} pts',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                    ),

                    // Item Insights if available
                    if (item.itemInsights != null) ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.itemInsights!.strengths.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: CustomTextField(
                                  readOnly: true,
                                  maxLines: null,
                                  label: 'Strengths',
                                  controller: TextEditingController(
                                    text:
                                        '• ${item.itemInsights!.strengths.join('\n• ')}',
                                  ),
                                  labelIcon: Icons.fitness_center_rounded,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _DC.completed,
                                  ),
                                  borderColor: _DC.completed.withAlpha(80),
                                  fillColor: _DC.completed.withAlpha(15),
                                ),
                              ),
                            if (item.itemInsights!.recommendations != null &&
                                item.itemInsights!.recommendations!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: CustomTextField(
                                  readOnly: true,
                                  maxLines: null,
                                  label: 'Recommendations',
                                  controller: TextEditingController(
                                    text:
                                        '• ${item.itemInsights!.recommendations!.join('\n• ')}',
                                  ),
                                  labelIcon: Icons.lightbulb_rounded,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _DC.indigo,
                                  ),
                                  borderColor: _DC.indigo.withAlpha(80),
                                  fillColor: _DC.indigo.withAlpha(15),
                                ),
                              ),
                            Row(
                              children: [
                                Expanded(
                                  child: CustomTextField(
                                    readOnly: true,
                                    label: 'Quality',
                                    controller: TextEditingController(
                                      text:
                                          item.itemInsights!.completionQuality,
                                    ),
                                    labelIcon: Icons.star_rounded,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _DC.gold,
                                    ),
                                    borderColor: _DC.gold.withAlpha(80),
                                    fillColor: _DC.gold.withAlpha(15),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: CustomTextField(
                                    readOnly: true,
                                    label: 'Score',
                                    controller: TextEditingController(
                                      text:
                                          '${item.itemInsights!.engagementScore}',
                                    ),
                                    labelIcon: Icons.score_rounded,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: _DC.inProgress,
                                    ),
                                    borderColor: _DC.inProgress.withAlpha(80),
                                    fillColor: _DC.inProgress.withAlpha(15),
                                  ),
                                ),
                              ],
                            ),
                            if (item.itemInsights!.timeToCompletion.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: CustomTextField(
                                  readOnly: true,
                                  label: 'Time to Completion',
                                  controller: TextEditingController(
                                    text: item.itemInsights!.timeToCompletion,
                                  ),
                                  labelIcon: Icons.timer_rounded,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _DC.teal,
                                  ),
                                  borderColor: _DC.teal.withAlpha(80),
                                  fillColor: _DC.teal.withAlpha(15),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],

                    if (entries.isNotEmpty) ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Text(
                          'Feedbacks',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      // We use a small horizontal offset because FeedbackSection already has padding
                      Transform.translate(
                        offset: const Offset(0, -8),
                        child: FeedbackSection(
                          entries: entries,
                          accent: accent,
                          isOwner: isOwner,
                          mediaBucket: MediaBucket.bucketMedia,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }, childCount: b.checklist.length),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 4 — ANALYSIS  (scoring, charts, AI insights, reward)
// ─────────────────────────────────────────────────────────────────────────────

class _Tab4Analysis extends StatelessWidget {
  final BucketModel b;
  final Color accent;
  const _Tab4Analysis({required this.b, required this.accent});

  @override
  Widget build(BuildContext context) {
    final meta = b.metadata;
    final done = b.checklist.where((i) => i.done).length;
    final total = b.checklist.length;
    final consist = total == 0 ? 0.0 : (done / total * 100).toDouble();
    final rp = meta.rewardPackage;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 12, bottom: 100),
          sliver: SliverList.list(
            children: [
              // Score overview hero
              _ScoreHero(
                b: b,
                accent: accent,
                consistencyScore: consist,
                done: done,
                total: total,
              ),

              // Points breakdown card
              _Card(
                title: 'Points Breakdown',
                icon: Icons.bolt_rounded,
                accent: _DC.gold,
                children: [
                  _PointsBar(
                    label: 'Points Earned',
                    value: meta.pointsEarned,
                    maxVal: (meta.pointsEarned + meta.penaltyPoints).clamp(
                      1,
                      9999,
                    ),
                    color: _DC.completed,
                  ),
                  const SizedBox(height: 6),
                  _PointsBar(
                    label: 'Penalty Points',
                    value: meta.penaltyPoints,
                    maxVal: (meta.pointsEarned + meta.penaltyPoints).clamp(
                      1,
                      9999,
                    ),
                    color: _DC.missed,
                  ),
                  const SizedBox(height: 6),
                  _PointsBar(
                    label: 'Net Score',
                    value: meta.netTotalPoints,
                    maxVal: (meta.pointsEarned + meta.penaltyPoints).clamp(
                      1,
                      9999,
                    ),
                    color: _DC.gold,
                  ),
                ],
              ),

              // Checklist bar chart
              if (b.checklist.isNotEmpty)
                _ChecklistBarChart(items: b.checklist, accent: accent),

              // Per-item feedback metrics
              if (b.checklist.any((i) => i.feedbacks.isNotEmpty))
                _FeedbackMetrics(checklist: b.checklist, accent: accent),

              // AI Insights (BucketInsights)
              if (meta.bucketInsights != null)
                _Card(
                  title: 'AI Insights',
                  icon: Icons.psychology_rounded,
                  accent: _DC.indigo,
                  children: [
                    if ((meta.bucketInsights!.strengths).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CustomTextField(
                          readOnly: true,
                          maxLines: null,
                          label: 'Strengths',
                          controller: TextEditingController(
                            text:
                                '• ${meta.bucketInsights!.strengths.join('\n• ')}',
                          ),
                          labelIcon: Icons.fitness_center_rounded,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _DC.completed,
                          ),
                          borderColor: _DC.completed.withAlpha(80),
                          fillColor: _DC.completed.withAlpha(15),
                        ),
                      ),
                    if ((meta.bucketInsights!.areasForImprovement).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CustomTextField(
                          readOnly: true,
                          maxLines: null,
                          label: 'Areas for Improvement',
                          controller: TextEditingController(
                            text:
                                '• ${meta.bucketInsights!.areasForImprovement.join('\n• ')}',
                          ),
                          labelIcon: Icons.trending_up_rounded,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _DC.deepOrange,
                          ),
                          borderColor: _DC.deepOrange.withAlpha(80),
                          fillColor: _DC.deepOrange.withAlpha(15),
                        ),
                      ),
                    if ((meta.bucketInsights!.achievementHighlights).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CustomTextField(
                          readOnly: true,
                          maxLines: null,
                          label: 'Achievement Highlights',
                          controller: TextEditingController(
                            text:
                                '• ${meta.bucketInsights!.achievementHighlights.join('\n• ')}',
                          ),
                          labelIcon: Icons.stars_rounded,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _DC.gold,
                          ),
                          borderColor: _DC.gold.withAlpha(80),
                          fillColor: _DC.gold.withAlpha(15),
                        ),
                      ),
                    if ((meta.bucketInsights!.recommendations).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CustomTextField(
                          readOnly: true,
                          maxLines: null,
                          label: 'Recommendations',
                          controller: TextEditingController(
                            text:
                                '• ${meta.bucketInsights!.recommendations.join('\n• ')}',
                          ),
                          labelIcon: Icons.lightbulb_rounded,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _DC.indigo,
                          ),
                          borderColor: _DC.indigo.withAlpha(80),
                          fillColor: _DC.indigo.withAlpha(15),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: CustomTextField(
                        readOnly: true,
                        maxLines: null,
                        label: 'Personal Growth',
                        controller: TextEditingController(
                          text:
                              'Confidence: ${meta.bucketInsights!.personalGrowth.confidenceIncrease}\n'
                              'Fear Management: ${meta.bucketInsights!.personalGrowth.fearManagement}\n'
                              'Planning Skills: ${meta.bucketInsights!.personalGrowth.planningSkills}\n'
                              'Documentation: ${meta.bucketInsights!.personalGrowth.documentationAbility}\n'
                              'Inspiration: ${meta.bucketInsights!.personalGrowth.inspirationToOthers}\n'
                              'Self Awareness: ${meta.bucketInsights!.personalGrowth.selfAwareness}',
                        ),
                        labelIcon: Icons.psychology_rounded,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _DC.teal,
                        ),
                        borderColor: _DC.teal.withAlpha(80),
                        fillColor: _DC.teal.withAlpha(15),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: CustomTextField(
                        readOnly: true,
                        maxLines: null,
                        label:
                            'Peer Comparison (Top ${100 - meta.bucketInsights!.comparisonToPeers.percentile})%',
                        controller: TextEditingController(
                          text:
                              '${meta.bucketInsights!.comparisonToPeers.message}\n\n'
                              'Top Categories:\n• ${(meta.bucketInsights!.comparisonToPeers.topCategories).join('\n• ')}',
                        ),
                        labelIcon: Icons.people_alt_rounded,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _DC.cyan,
                        ),
                        borderColor: _DC.cyan.withAlpha(80),
                        fillColor: _DC.cyan.withAlpha(15),
                      ),
                    ),
                    if (meta.bucketInsights!.milestoneSignificance.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CustomTextField(
                          readOnly: true,
                          maxLines: null,
                          label: 'Milestone Significance',
                          controller: TextEditingController(
                            text: meta.bucketInsights!.milestoneSignificance,
                          ),
                          labelIcon: Icons.emoji_events_rounded,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _DC.inProgress,
                          ),
                          borderColor: _DC.inProgress.withAlpha(80),
                          fillColor: _DC.inProgress.withAlpha(15),
                        ),
                      ),
                  ],
                ),

              // Core Rewards Collection
              const SizedBox(height: 4),
              _Card(
                title: 'Core Rewards Collection',
                icon: Icons.workspace_premium_rounded,
                accent: rp?.primaryColor ?? _DC.gold,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children:
                        [
                          RewardTier.spark,
                          RewardTier.flame,
                          RewardTier.ember,
                          RewardTier.blaze,
                          RewardTier.crystal,
                          RewardTier.prism,
                          RewardTier.radiant,
                          RewardTier.nova,
                        ].map((tier) {
                          final rewardsSummary = b.metadata.rewardsSummary;
                          final capitalizedTier =
                              tier.name[0].toUpperCase() +
                              tier.name.substring(1);
                          final isEarned =
                              (rp != null && rp.tier == tier && rp.earned) ||
                              (rewardsSummary?.rewardTiersUnlocked.contains(
                                    capitalizedTier,
                                  ) ??
                                  false);

                          if (rp != null && rp.tier == tier && rp.earned) {
                            return PremiumRewardBox(
                              taskId: b.id,
                              taskType: 'bucket',
                              taskTitle: b.title,
                              rewardPackage: rp,
                              width: 80,
                              height: 80,
                              borderRadius: BorderRadius.circular(6),
                            );
                          }
                          final dummyRp =
                              RewardManager.packageForCollectionTile(
                                tier: tier,
                                isEarned: isEarned,
                                source: RewardSource.bucket,
                              );
                          return PremiumRewardBox(
                            taskId: '${b.id}_$tier',
                            taskType: 'bucket',
                            taskTitle: b.title,
                            rewardPackage: dummyRp,
                            width: 80,
                            height: 80,
                            borderRadius: BorderRadius.circular(6),
                          );
                        }).toList(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScoreHero extends StatelessWidget {
  final BucketModel b;
  final Color accent;
  final double consistencyScore;
  final int done, total;
  const _ScoreHero({
    required this.b,
    required this.accent,
    required this.consistencyScore,
    required this.done,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final meta = b.metadata;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [accent.withValues(alpha: 0.22), accent.withValues(alpha: 0.08)]
              : [
                  accent.withValues(alpha: 0.08),
                  accent.withValues(alpha: 0.02),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 110,
                height: 110,
                child: AdvancedProgressIndicator(
                  progress: (meta.progress / 100).clamp(0.0, 1.0),
                  size: 110,
                  strokeWidth: 10,
                  shape: ProgressShape.arc,
                  arcStartAngle: -200,
                  arcSweepAngle: 220,
                  gradientColors: [accent.withValues(alpha: 0.6), accent],
                  backgroundColor: accent.withValues(alpha: 0.12),
                  labelStyle: ProgressLabelStyle.percentage,
                  labelTextStyle: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: accent,
                  ),
                  animated: true,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  children: [
                    _SideStat(
                      icon: Icons.star_rounded,
                      label: 'Rating',
                      value: meta.rating.toStringAsFixed(1),
                      color: _DC.gold,
                    ),
                    const SizedBox(height: 6),
                    _SideStat(
                      icon: Icons.track_changes_rounded,
                      label: 'Consistency',
                      value: '${consistencyScore.toInt()}%',
                      color: _DC.cyan,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tasks Completed',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.withValues(alpha: 0.7),
                ),
              ),
              Text(
                '$done / $total',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _HBar(
            progress: total == 0 ? 0 : (done / total * 100),
            color: accent,
            height: 8,
          ),
        ],
      ),
    );
  }
}

class _SideStat extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  const _SideStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 15, color: color),
      ),
      const SizedBox(width: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    ],
  );
}

class _PointsBar extends StatelessWidget {
  final String label;
  final int value, maxVal;
  final Color color;
  const _PointsBar({
    required this.label,
    required this.value,
    required this.maxVal,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pct = maxVal > 0 ? (value / maxVal).clamp(0.0, 1.0) : 0.0;
    return Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: CustomProgressIndicator(
            progress: pct,
            progressBarName: '',
            progressColor: color,
            backgroundColor: color.withValues(alpha: 0.12),
            baseHeight: 10,
            progressLabelDisplay: ProgressLabelDisplay.none,
            borderRadius: 8,
            padding: EdgeInsets.zero,
            margin: EdgeInsets.zero,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 40,
          child: Text(
            '$value',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChecklistBarChart extends StatelessWidget {
  final List<ChecklistItem> items;
  final Color accent;
  const _ChecklistBarChart({required this.items, required this.accent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.bar_chart_rounded, color: accent, size: 16),
              ),
              const SizedBox(width: 10),
              Text(
                'Checklist Progress',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...items.map((item) {
            final pct = item.done ? 100.0 : 0.0;
            final barColor = item.done
                ? _DC.completed
                : accent.withValues(alpha: 0.5);
            final shortLabel = item.task.length > 16
                ? '${item.task.substring(0, 16)}…'
                : item.task;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 100,
                    child: Text(
                      shortLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: barColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CustomProgressIndicator(
                      progress: pct / 100,
                      progressBarName: '',
                      progressColor: barColor,
                      backgroundColor: barColor.withValues(alpha: 0.15),
                      baseHeight: 10,
                      progressLabelDisplay: ProgressLabelDisplay.none,
                      borderRadius: 8,
                      padding: EdgeInsets.zero,
                      margin: EdgeInsets.zero,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    children: [
                      if (item.feedbacks.isNotEmpty) ...[
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 11,
                          color: _DC.cyan,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${item.feedbacks.length}',
                          style: TextStyle(
                            fontSize: 10,
                            color: _DC.cyan,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      SizedBox(
                        width: 30,
                        child: Text(
                          '${pct.toInt()}%',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: barColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _FeedbackMetrics extends StatelessWidget {
  final List<ChecklistItem> checklist;
  final Color accent;
  const _FeedbackMetrics({required this.checklist, required this.accent});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final totalFb = checklist.fold<int>(0, (s, i) => s + i.feedbackCount);
    final verifiedFb = checklist
        .expand((i) => i.feedbacks)
        .where((f) => f.isAiVerified == true)
        .length;
    final pendingFb = checklist
        .expand((i) => i.feedbacks)
        .where((f) => f.isAiVerified == null)
        .length;
    final rejectedFb = checklist
        .expand((i) => i.feedbacks)
        .where((f) => f.isAiVerified == false)
        .length;
    final totalMedia = checklist.expand((i) => i.allMedia).length;
    final totalWords = checklist
        .expand((i) => i.feedbacks)
        .fold<int>(0, (s, f) => s + f.content.wordCount);

    return _Card(
      title: 'Feedback Analytics',
      icon: Icons.feedback_outlined,
      accent: _DC.cyan,
      children: [
        Row(
          children: [
            _FbStat('Total', '$totalFb', _DC.cyan),
            _FbStat('Verified', '$verifiedFb', _DC.completed),
            _FbStat('Pending', '$pendingFb', _DC.pending),
            _FbStat('Rejected', '$rejectedFb', _DC.missed),
          ],
        ),
        const SizedBox(height: 12),
        _InfoRow(
          icon: Icons.photo_library_outlined,
          label: 'Total Media Attached',
          value: '$totalMedia files',
          color: _DC.indigo,
        ),
        _InfoRow(
          icon: Icons.text_fields_rounded,
          label: 'Total Words Written',
          value: '$totalWords words',
          color: _DC.teal,
        ),
      ],
    );
  }
}

class _FbStat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _FbStat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 5 — SOCIAL  (post info + share info + engagement)
// ─────────────────────────────────────────────────────────────────────────────

class _Tab5Social extends StatefulWidget {
  final BucketModel b;
  final bool isOwner;
  const _Tab5Social({required this.b, required this.isOwner});

  @override
  State<_Tab5Social> createState() => _Tab5SocialState();
}

class _Tab5SocialState extends State<_Tab5Social> {
  int _chatShareCount = 0;

  @override
  void initState() {
    super.initState();
    _loadChatShares();
  }

  Future<void> _loadChatShares() async {
    try {
      final chatShareCount = await context
          .read<ChatMessageProvider>()
          .getShareCountForSharedContent(widget.b.bucketId);
      if (mounted && chatShareCount > 0) {
        setState(() {
          _chatShareCount = chatShareCount;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.b.socialInfo;
    final sh = widget.b.shareInfo;
    final profile = context.watch<ProfileProvider>().currentProfile;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16, bottom: 100),
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                children: [
                  SocialInfoSection(
                    accentColor: _DC.indigo,
                    isAuthUser: widget.isOwner,
                    isVisibleToPublic: sh.isVisibleToPublic,
                    authorName: profile?.displayName ?? 'Owner',
                    authorAvatar: profile?.profileUrl,
                    authorHandle: profile?.username != null
                        ? '@${profile!.username}'
                        : '@creator',
                    sourceItem: widget.b,
                    postType: 'bucket_model',
                    visibilitySettings: si.visibilitySettings ??
                        const SectionVisibilitySettings(),
                    onVisibilityChanged: (newSettings) async {
                      final updated = widget.b.copyWith(
                        socialInfo: widget.b.socialInfo.copyWith(
                          visibilitySettings: newSettings,
                        ),
                      );
                      await context.read<BucketProvider>().updateBucket(updated);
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
                              engagementRate:
                                  si.postInsights!.engagementRate ?? '',
                              reach: si.postInsights!.reach ?? 0,
                              audienceSentiment:
                                  si.postInsights!.audienceSentiment ?? '',
                              topComments: (si.postInsights!.topComments ?? [])
                                  .map(
                                    (c) => SharedTopComment(
                                      user: c.user ?? '',
                                      text: c.text ?? '',
                                      timestamp:
                                          DateTime.tryParse(
                                            c.timestamp ?? '',
                                          ) ??
                                          DateTime.now(),
                                    ),
                                  )
                                  .toList(),
                            )
                          : null,
                      visibilitySettings: si.visibilitySettings ??
                          const SectionVisibilitySettings(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ShareInfoSection(
                    isAuthUser: widget.isOwner,
                    accentColor: _DC.indigo,
                    sourceItem: widget.b,
                    postType: 'bucket_model',
                    chatShareCount: _chatShareCount,
                    onShareVisibilityChanged: (isVisible) async {
                      final updatedShareInfo = widget.b.shareInfo.copyWith(
                        isVisibleToPublic: isVisible,
                      );
                      final updatedTask = widget.b.copyWith(
                        shareInfo: updatedShareInfo,
                      );
                      await context.read<BucketProvider>().updateBucket(
                        updatedTask,
                      );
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
                              uniqueViewers:
                                  sh.shareAnalytics!.uniqueViewers ?? 0,
                              clickThroughRate:
                                  sh.shareAnalytics!.clickThroughRate ?? '',
                              sharedByOthers:
                                  sh.shareAnalytics!.sharedByOthers ?? 0,
                              sharesPerRecipient:
                                  sh.shareAnalytics!.sharesPerRecipient ?? 0.0,
                            )
                          : null,
                      isVisibleToPublic: sh.isVisibleToPublic,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
