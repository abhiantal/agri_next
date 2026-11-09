import 'package:time_chart/features/personal/shared_widgets/personal_widgets/share_info_section.dart';
// FILE: lib/features/personal/task_model/long_goal/create_post_screens/long_goal_detail_screen.dart
// v3.0 — Full redesign: 5 tabs, real data only, custom widgets, charts

import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'dart:math' as math;
import '../providers/long_goals_provider.dart';
import '../../../../../widgets/metric_indicators.dart';
import '../models/long_goal_model.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import '../../../../../widgets/custom_text_field.dart';
import '../../../../../media_utility/media_display.dart';
import '../../../../../media_utility/universal_media_service.dart';

import '../../../shared_widgets/personal_widgets/feedback_section.dart';
import '../../../shared_widgets/personal_widgets/social_info_section.dart';
import '../../../shared_widgets/personal_widgets/weekly_info_section.dart';
import '../../../shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared_widgets/helper_widgets/section_visibility_toggle.dart';
import '../../../../../widgets/circular_progress_indicator.dart';
import '../../../../../widgets/bar_progress_indicator.dart';
import '../widgets/long_goals_options_menu.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LOCAL COLOUR PALETTE
// ─────────────────────────────────────────────────────────────────────────────

class _C {
  static const blue = Color(0xFF4FACFE);
  static const green = Color(0xFF43E97B);
  static const amber = Color(0xFFFFB300);
  static const red = Color(0xFFFF5252);
  static const purple = Color(0xFF9C27B0);
  static const indigo = Color(0xFF5C6BC0);
  static const teal = Color(0xFF00BCD4);
  static const cyan = Color(0xFF00BCD4);
  static const orange = Color(0xFFFF7043);
  static const pink = Color(0xFFE91E63);
  static const deepPurple = Color(0xFF7E57C2);
}

// ─────────────────────────────────────────────────────────────────────────────
// DATE HELPERS
// ─────────────────────────────────────────────────────────────────────────────

class _DF {
  static String full(DateTime? d) {
    if (d == null) return '—';
    if (d.hour == 0 && d.minute == 0) {
      return DateFormat('EEE, MMM dd, yyyy').format(d);
    }
    return DateFormat('EEE, MMM dd, yyyy · hh:mm a').format(d);
  }

  static String short(DateTime? d) =>
      d == null ? '—' : DateFormat('MMM dd').format(d);

  static String formatTime(String? timeStr, [DateTime? fallbackDt]) =>
      TimePickerHelper.formatTimeString(timeStr, fallbackDt: fallbackDt);

  static String daysLeft(DateTime? end) {
    if (end == null) return '—';
    final d = end.difference(DateTime.now()).inDays;
    if (d < 0) return '${-d}d overdue';
    if (d == 0) return 'Due today';
    return '${d}d left';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// REUSABLE SMALL WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  const _SectionTitle(this.title, {required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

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
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        border: Border.all(color: color.withValues(alpha: 0.15)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: color.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFamily: 'sans-serif',
              color: Theme.of(context).colorScheme.onSurface,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  const _Card({required this.child}) : padding = null;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    padding: padding ?? const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
      border: Border.all(
        color: Theme.of(context).dividerColor.withValues(alpha: 0.18),
      ),
    ),
    child: child,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// RADIAL STAT
// ─────────────────────────────────────────────────────────────────────────────

class _RadialStat extends StatelessWidget {
  final String label;
  final String value;
  final double percent;
  final Color color;
  final double size;
  const _RadialStat({
    required this.label,
    required this.value,
    required this.percent,
    required this.color,
  }) : size = 72;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        width: size,
        height: size,
        child: AdvancedProgressIndicator(
          progress: percent / 100,
          size: size,
          strokeWidth: 6,
          shape: ProgressShape.circular,
          gradientColors: [color.withValues(alpha: 0.5), color],
          backgroundColor: color.withValues(alpha: 0.12),
          labelStyle: ProgressLabelStyle.custom,
          customLabel: value,
          labelTextStyle: TextStyle(
            fontSize: size * 0.2,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.55),
        ),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// EXPANDABLE CARD
// ─────────────────────────────────────────────────────────────────────────────

class _ExpandCard extends StatefulWidget {
  final Widget header;
  final Widget body;
  final Color accentColor;
  const _ExpandCard({
    required this.header,
    required this.body,
    required this.accentColor,
  });

  @override
  State<_ExpandCard> createState() => _ExpandCardState();
}

class _ExpandCardState extends State<_ExpandCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LongGoalsProvider>();
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: widget.accentColor.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: widget.accentColor.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          collapsedShape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          tilePadding: const EdgeInsets.all(12),
          title: widget.header,
          children: [
            Divider(
              height: 1,
              color: widget.accentColor.withValues(alpha: 0.2),
            ),
            Padding(padding: const EdgeInsets.all(14), child: widget.body),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DONUT PAINTER
// ─────────────────────────────────────────────────────────────────────────────

class _DonutChart extends StatelessWidget {
  final List<_DonutSegment> segments;
  final double size;
  final Widget? center;
  const _DonutChart({required this.segments, this.size = 140, this.center});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(
          size: Size(size, size),
          painter: _DonutPainter(segments: segments),
        ),
        ?center,
      ],
    ),
  );
}

class _DonutSegment {
  final double value;
  final Color color;
  const _DonutSegment(this.value, this.color);
}

class _DonutPainter extends CustomPainter {
  final List<_DonutSegment> segments;
  const _DonutPainter({required this.segments});

  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.fold<double>(0, (s, e) => s + e.value);
    if (total == 0) return;
    final rect = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    double startAngle = -math.pi / 2;
    for (final seg in segments) {
      final sweep = (seg.value / total) * 2 * math.pi;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle + 0.04, sweep - 0.08, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class LongGoalDetailScreen extends StatefulWidget {
  final LongGoalModel goal;
  const LongGoalDetailScreen({super.key, required this.goal});

  @override
  State<LongGoalDetailScreen> createState() => _LongGoalDetailScreenState();
}

class _LongGoalDetailScreenState extends State<LongGoalDetailScreen>
    with TickerProviderStateMixin {
  late final TabController _tab = TabController(length: 5, vsync: this);

  LongGoalModel get g {
    try {
      return context.read<LongGoalsProvider>().getGoalById(
            widget.goal.id ?? '',
          ) ??
          widget.goal;
    } catch (_) {
      return widget.goal;
    }
  }

  static const _tabs = [
    (Icons.help_outline_rounded, 'Overview'),
    (Icons.calendar_view_week_rounded, 'Weekly'),
    (Icons.chat_bubble_outline_rounded, 'Feedback'),
    (Icons.analytics_outlined, 'Metadata'),
    (Icons.public_rounded, 'Social'),
  ];

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LongGoalsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grad = g.getCardGradient(isDarkMode: isDark);
    final authUserId = Supabase.instance.client.auth.currentUser?.id;
    final isOwner = g.userId == authUserId;
    final v = g.socialInfo?.visibilitySettings ?? const SectionVisibilitySettings();

    return SafeArea(
      top: false,
      child: Scaffold(
        floatingActionButton: isOwner && g.indicators?.status != 'completed'
            ? FloatingActionButton.extended(
                onPressed: () => LongGoalsOptionsMenu.navigateToAddFeedback(
                  context,
                  g,
                  date: DateTime.now(),
                ),
                icon: const Icon(Icons.rate_review_rounded),
                label: const Text('Add Feedback'),
                backgroundColor: grad.first,
                foregroundColor: Colors.white,
              )
            : null,
        body: NestedScrollView(
          headerSliverBuilder: (ctx, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(ctx),
              sliver: SliverToBoxAdapter(
                child: _AppBar(
                  goal: g,
                  gradColors: grad,
                  tabController: _tab,
                  tabs: _tabs,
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
                      sectionName: 'Overview',
                      icon: Icons.info_outline_rounded,
                      accent: grad.first,
                    )
                  : _OverviewTab(g: g),
              (!isOwner && !v.showWeeklyInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Weekly',
                      icon: Icons.calendar_view_week_rounded,
                      accent: _C.cyan,
                    )
                  : _WeeklyTab(g: g, isOwner: isOwner),
              (!isOwner && !v.showFeedback)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Feedback',
                      icon: Icons.chat_bubble_outline_rounded,
                      accent: _C.orange,
                    )
                  : _FeedbackTab(g: g, isOwner: isOwner),
              (!isOwner && !v.showMetadata)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Metadata',
                      icon: Icons.data_object_rounded,
                      accent: _C.purple,
                    )
                  : _MetadataTab(g: g),
              (!isOwner && !v.showSocialInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Social Info',
                      icon: Icons.public_rounded,
                      accent: _C.indigo,
                    )
                  : _SocialTab(g: g, isOwner: isOwner),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// APP BAR
// ─────────────────────────────────────────────────────────────────────────────

class _AppBar extends StatelessWidget {
  final LongGoalModel goal;
  final List<Color> gradColors;
  final TabController tabController;
  final List<(IconData, String)> tabs;
  final bool isOwner;
  const _AppBar({
    required this.goal,
    required this.gradColors,
    required this.tabController,
    required this.tabs,
    required this.isOwner,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final tl = goal.timeline;
    final startDate = tl?.startDate != null
        ? DateTime.tryParse(tl!.startDate!)
        : null;
    final endDate = tl?.endDate != null
        ? DateTime.tryParse(tl!.endDate!)
        : null;
    final startTimeStr = _DF.formatTime(
      tl?.dailyTimeSlot?.startTime,
      startDate,
    );
    final endTimeStr = _DF.formatTime(tl?.dailyTimeSlot?.endTime, endDate);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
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
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goal.title ?? 'Goal',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today_rounded,
                                size: 11,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${_DF.short(startDate)} – ${_DF.short(endDate)}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 11,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                (startTimeStr != '—' && endTimeStr != '—')
                                    ? '$startTimeStr – $endTimeStr'
                                    : (startTimeStr != '—'
                                          ? startTimeStr
                                          : (tl?.hoursPerDay != null &&
                                                    tl!.hoursPerDay! > 0
                                                ? '${tl.hoursPerDay}h/day'
                                                : 'Daily Goal')),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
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
                    onPressed: () => LongGoalsOptionsMenu.showFromContext(
                      context: context,
                      goal: goal,
                    ),
                  ),
              ],
            ),
          ),

          TabBar(
            controller: tabController,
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
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tabs: tabs
                .map(
                  (t) => Tab(
                    height: 46,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(t.$1, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            t.$2,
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
// TAB 1 — OVERVIEW  (description + timeline + indicators)
// ─────────────────────────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  final LongGoalModel g;
  const _OverviewTab({required this.g});

  @override
  Widget build(BuildContext context) {
    final tl = g.timeline;
    final ind = g.indicators;
    final desc = g.description;
    final startDate = tl?.startDate != null
        ? DateTime.tryParse(tl!.startDate!)
        : null;
    final endDate = tl?.endDate != null
        ? DateTime.tryParse(tl!.endDate!)
        : null;
    final isOverdue = g.isOverdue;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // ── Description ──────────────────────────────────────────
              _SectionTitle(
                'Goal Description',
                icon: Icons.flag_rounded,
                color: _C.blue,
              ),
              _Card(
                child: Column(
                  children: [
                    if ((desc?.need ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: CustomTextField(
                          controller: TextEditingController(text: desc!.need!),
                          label: 'Need',
                          labelIcon: Icons.help_outline_rounded,
                          readOnly: true,
                          maxLines: null,
                          fillColor: _C.blue.withAlpha(15),
                          borderColor: _C.blue.withAlpha(80),
                        ),
                      ),
                    if ((desc?.motivation ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: CustomTextField(
                          controller: TextEditingController(
                            text: desc!.motivation!,
                          ),
                          label: 'Motivation',
                          labelIcon: Icons.favorite_border_rounded,
                          readOnly: true,
                          maxLines: null,
                          fillColor: _C.pink.withAlpha(15),
                          borderColor: _C.pink.withAlpha(80),
                        ),
                      ),
                    if ((desc?.outcome ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: CustomTextField(
                          controller: TextEditingController(
                            text: desc!.outcome!,
                          ),
                          label: 'Outcome',
                          labelIcon: Icons.emoji_events_rounded,
                          readOnly: true,
                          maxLines: null,
                          fillColor: _C.amber.withAlpha(15),
                          borderColor: _C.amber.withAlpha(80),
                        ),
                      ),
                    if ((g.categoryType ?? '').isNotEmpty) ...[
                      Divider(height: 1),
                      _InfoRow(
                        icon: Icons.category_rounded,
                        label: 'Category · SubType',
                        value:
                            '${g.categoryType ?? '—'}  ·  ${g.subTypes ?? '—'}',
                        color: _C.teal,
                      ),
                    ],
                    if (g.location != null && g.location!.isNotEmpty) ...[
                      const Divider(height: 1),
                      _InfoRow(
                        icon: Icons.location_on_rounded,
                        label: 'Venue / Geofence',
                        value:
                            '${g.location!.name} (±${g.location!.radiusMeters.toInt()}m)',
                        color: _C.blue,
                      ),
                      if (g.location!.address?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(left: 36, bottom: 8),
                          child: Text(
                            g.location!.address!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                    ],
                    Divider(height: 1),
                    _InfoRow(
                      icon: Icons.calendar_today_rounded,
                      label: 'Created At',
                      value: _DF.full(DateTime.tryParse(g.createdAt ?? '')),
                      color: _C.purple,
                    ),
                    _InfoRow(
                      icon: Icons.update_rounded,
                      label: 'Updated At',
                      value: _DF.full(DateTime.tryParse(g.updatedAt ?? '')),
                      color: _C.orange,
                    ),
                    if (desc?.mediaUrl != null &&
                        desc!.mediaUrl!.isNotEmpty) ...[
                      Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: EnhancedMediaDisplay(
                          mediaFiles: [
                            EnhancedMediaFile.fromUrl(
                              id: 'desc_media',
                              url: desc.mediaUrl!,
                            ),
                          ],
                          config: const MediaDisplayConfig(
                            layoutMode: MediaLayoutMode.single,
                            mediaBucket: MediaBucket.longGoalsMedia,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // ── Indicators ───────────────────────────────────────────
              _SectionTitle(
                'Indicators',
                icon: Icons.speed_rounded,
                color: _C.purple,
              ),
              _Card(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              TaskMetricIndicator(
                                type: TaskMetricType.status,
                                value: ind?.status,
                                size: 48,
                                showLabel: true,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Status',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              TaskMetricIndicator(
                                type: TaskMetricType.priority,
                                value: ind?.priority,
                                size: 48,
                                showLabel: true,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Priority',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              TaskMetricIndicator(
                                type: TaskMetricType.overdue,
                                value: isOverdue,
                                size: 48,
                                showLabel: true,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Overdue',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _StatPill(
                          icon: Icons.local_fire_department_rounded,
                          label: 'Current Streak',
                          value: '${ind?.currentStreak ?? 0}d',
                          color: _C.orange,
                        ),
                        _StatPill(
                          icon: Icons.military_tech_rounded,
                          label: 'Best Streak',
                          value: '${ind?.bestStreak ?? 0}d',
                          color: _C.amber,
                        ),
                        _StatPill(
                          icon: Icons.visibility_outlined,
                          label: 'Visibility',
                          value: ind?.visibility ?? 'private',
                          color: _C.indigo,
                        ),
                        _StatPill(
                          icon: Icons.psychology_rounded,
                          label: 'Difficulty',
                          value: ind?.difficulty ?? '—',
                          color: _C.deepPurple,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Timeline ─────────────────────────────────────────────
              _SectionTitle(
                'Timeline',
                icon: Icons.timeline_rounded,
                color: _C.teal,
              ),
              _Card(
                child: Column(
                  children: [
                    _TimelineBar(
                      startDate: startDate,
                      endDate: endDate,
                      isOverdue: isOverdue,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.play_circle_outline_rounded,
                            label: 'Start Date',
                            value: _DF.full(startDate),
                            color: _C.green,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.flag_outlined,
                            label: 'End Date',
                            value: _DF.full(endDate),
                            color: isOverdue ? _C.red : _C.green,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.timelapse_rounded,
                            label: 'Remaining',
                            value: _DF.daysLeft(endDate),
                            color: _C.teal,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.hourglass_empty_rounded,
                            label: 'Total Days',
                            value: '${tl?.totalDays ?? 0}',
                            color: _C.blue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.calendar_view_week,
                            label: 'Total Weeks',
                            value: '${tl?.totalWeeks ?? 0}',
                            color: _C.purple,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.access_time_rounded,
                            label: 'Hrs/Day',
                            value: '${tl?.hoursPerDay ?? 0}h',
                            color: _C.orange,
                          ),
                        ),
                      ],
                    ),
                    if ((tl?.workingDays ?? []).isNotEmpty) ...[
                      const Divider(height: 12),
                      _WorkDaysDots(workDays: tl?.workingDays ?? []),
                    ],
                    const Divider(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.access_time_rounded,
                            label: 'Start Time',
                            value:
                                _DF.formatTime(
                                      tl?.dailyTimeSlot?.startTime,
                                      startDate,
                                    ) !=
                                    '—'
                                ? _DF.formatTime(
                                    tl?.dailyTimeSlot?.startTime,
                                    startDate,
                                  )
                                : 'Flexible',
                            color: _C.amber,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _InfoRow(
                            icon: Icons.timelapse_rounded,
                            label: 'End Time',
                            value:
                                _DF.formatTime(
                                      tl?.dailyTimeSlot?.endTime,
                                      endDate,
                                    ) !=
                                    '—'
                                ? _DF.formatTime(
                                    tl?.dailyTimeSlot?.endTime,
                                    endDate,
                                  )
                                : 'Flexible',
                            color: _C.indigo,
                          ),
                        ),
                        if ((tl?.timezone ?? '').isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _InfoRow(
                              icon: Icons.public_rounded,
                              label: 'Timezone',
                              value: tl!.timezone!,
                              color: _C.teal,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ]),
          ),
        ),
      ],
    );
  }
}

class _TimelineBar extends StatelessWidget {
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isOverdue;
  const _TimelineBar({
    required this.startDate,
    required this.endDate,
    required this.isOverdue,
  });

  @override
  Widget build(BuildContext context) {
    double pct = 0;
    String label = '—';
    if (startDate != null && endDate != null) {
      final total = endDate!.difference(startDate!).inDays;
      final elapsed = DateTime.now()
          .difference(startDate!)
          .inDays
          .clamp(0, total + 9999);
      pct = total > 0 ? (elapsed / total * 100).clamp(0, 100) : 0;
      label = _DF.daysLeft(endDate);
    }
    final barColor = isOverdue ? _C.red : _C.teal;

    return Column(
      children: [
        Row(
          children: [
            _DateDot(
              label: 'Start',
              date: startDate,
              color: _C.green,
              icon: Icons.play_circle_outline,
            ),
            Expanded(
              child: Column(
                children: [
                  CustomProgressIndicator(
                    progress: pct / 100,
                    progressBarName: '',
                    progressColor: barColor,
                    backgroundColor: barColor.withValues(alpha: 0.12),
                    baseHeight: 8,
                    progressLabelDisplay: ProgressLabelDisplay.none,
                    borderRadius: 99,
                    padding: EdgeInsets.zero,
                    margin: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: barColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _DateDot(
              label: 'End',
              date: endDate,
              color: isOverdue ? _C.red : _C.green,
              icon: Icons.flag_rounded,
            ),
          ],
        ),
      ],
    );
  }
}

class _DateDot extends StatelessWidget {
  final String label;
  final DateTime? date;
  final Color color;
  final IconData icon;
  const _DateDot({
    required this.label,
    required this.date,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 15),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        style: TextStyle(
          fontSize: 8,
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.45),
        ),
      ),
      Text(
        _DF.short(date),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    ],
  );
}

class _WorkDaysDots extends StatelessWidget {
  final List<String> workDays;
  const _WorkDaysDots({required this.workDays});
  static const _s = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _f = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  bool _on(String s) => workDays.any(
    (d) =>
        d.toLowerCase().startsWith(s.toLowerCase()) ||
        _f[_s.indexOf(s)].toLowerCase() == d.toLowerCase(),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Working Days',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.45),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: _s.map((d) {
          final on = _on(d);
          final color = _C.blue;
          return Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: on
                      ? color
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    d[0],
                    style: TextStyle(
                      color: on
                          ? Colors.white
                          : Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.3),
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                d,
                style: TextStyle(
                  fontSize: 7,
                  color: on
                      ? color
                      : Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.3),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    ],
  );
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.2)),
    ),
    child: Column(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 8,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.45),
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 — WEEKLY INFO
// ─────────────────────────────────────────────────────────────────────────────

class _WeeklyTab extends StatelessWidget {
  final LongGoalModel g;
  final bool isOwner;
  const _WeeklyTab({required this.g, required this.isOwner});

  @override
  Widget build(BuildContext context) {
    final weeks = g.weeklyInfo?.weeks ?? [];
    List<WeekViewData> weekData = weeks.map((w) {
      final m = w.metrics;
      final wp = w.weeklyPlan;
      final wi = w.weeklyInsights;

      final wEnd = w.endDate != null ? DateTime.tryParse(w.endDate!) : null;
      final now = DateTime.now();
      final isWeekPast =
          wEnd != null && now.isAfter(wEnd.add(const Duration(days: 1)));
      final isLocked =
          (w.isCompleted == true) || isWeekPast || !g.isWithinActivePeriod;

      return WeekViewData(
        weekLabel: w.weekNumber != null ? 'Week ${w.weekNumber}' : 'Week',
        weekNumber: w.weekNumber ?? 0,
        startDate: w.startDate != null ? DateTime.tryParse(w.startDate!) : null,
        endDate: wEnd,
        isCompleted: w.isCompleted == true,
        isLocked: isLocked,
        mood: w.mood,
        goalText: w.weeklyGoal,
        milestone: wp?.milestone,
        focusAreas: wp?.focusAreas ?? const [],
        dailyBreakdown: wp?.dailyBreakdown ?? const {},
        targetMetrics: wp?.targetMetrics ?? const {},
        motivationalNote: wp?.motivationalNote,
        bestDay: wi?.patterns?.bestDay,
        challengingDay: wi?.patterns?.challengingDay,
        progress: m?.progress ?? 0,
        pointsEarned: m?.pointsEarned ?? 0,
        penaltyPoints: m?.penaltyPoints ?? 0,
        netPoints: m?.netPoints ?? 0,
        rating: m?.rating ?? 0.0,
        completedDays: m?.completedDays ?? 0,
        missedDays: m?.missedDays ?? 0,
        pendingDays: m?.pendingDays ?? 0,
        totalScheduledDays: m?.totalScheduledDays ?? 0,
        streakDays: m?.streakDays ?? 0,
        consistencyPercentage: m?.consistencyPercentage ?? 0,
        pendingDates: m?.pendingDates ?? const [],
        strengths: wi?.strengths ?? const [],
        recommendations: wi?.recommendations ?? const [],
        areasForImprovement: wi?.areasForImprovement ?? const [],
        achievements: wi?.achievements ?? const [],
        isVisibleToPublic: m?.isVisibleToPublic ?? true,
      );
    }).toList();

    // Fallback if weeklyInfo is missing but we have feedback weeklyLogs
    if (weekData.isEmpty && (g.feedback?.weeklyLogs?.isNotEmpty ?? false)) {
      weekData = g.feedback!.weeklyLogs!.map((wl) {
        return WeekViewData(
          weekLabel: wl.weekNumber != null ? 'Week ${wl.weekNumber}' : 'Week',
          weekNumber: wl.weekNumber ?? 0,
          startDate: null,
          endDate: null,
          isCompleted: false,
          mood: null,
          goalText: null,
          progress: 0,
          pointsEarned: 0,
          penaltyPoints: 0,
          netPoints: 0,
          rating: 0.0,
          completedDays: wl.totalDailyFeedbacks ?? 0,
          missedDays: 0,
          pendingDays: 0,
          totalScheduledDays: 0,
          streakDays: 0,
          consistencyPercentage: 0,
          pendingDates: [],
          strengths: [],
          recommendations: [],
          areasForImprovement: [],
          achievements: [],
          isVisibleToPublic: true,
        );
      }).toList();
    }

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16, bottom: 100),
          sliver: SliverToBoxAdapter(
            child: WeeklyInfoSection(
              weeks: weekData,
              accent: _C.cyan,
              isVisible: true,
              isOwner: isOwner,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3 — FEEDBACK
// ─────────────────────────────────────────────────────────────────────────────

class _FeedbackTab extends StatelessWidget {
  final LongGoalModel g;
  final bool isOwner;
  const _FeedbackTab({required this.g, required this.isOwner});

  @override
  Widget build(BuildContext context) {
    final weeklyLogs = g.feedback?.weeklyLogs ?? [];

    if (weeklyLogs.isEmpty) {
      return CustomScrollView(
        slivers: [
          SliverOverlapInjector(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          ),
          SliverToBoxAdapter(
            child: FeedbackSection(
              entries: const [],
              accent: _C.orange,
              isOwner: isOwner,
              mediaBucket: MediaBucket.longGoalsMedia,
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
              final wl = weeklyLogs[index];
              final dailyFeedbacks = wl.dailyFeedbacks ?? [];

              final entries = dailyFeedbacks.map((f) {
                return FeedbackEntryViewData(
                  date: f.feedbackDate != null
                      ? DateTime.tryParse(f.feedbackDate!)
                      : null,
                  dayOfWeek: f.dayOfWeek,
                  feedbackText: f.content?.feedbackText ?? '',
                  keyLearnings: f.content?.keyLearnings ?? [],
                  challengesFaced: f.content?.challengesFaced ?? [],
                  media:
                      f.content?.mediaUrls
                          ?.map(
                            (m) => FeedbackMediaViewData(
                              type: 'image',
                              url: m.url ?? '',
                            ),
                          )
                          .toList() ??
                      [],
                  progress: f.metrics?.progress ?? 0,
                  pointsEarned: f.metrics?.pointsEarned ?? 0,
                  netPoints: f.metrics?.netPoints ?? 0,
                  penaltyPoints: f.metrics?.penaltyPoints ?? 0,
                  penaltyReason: f.metrics?.penaltyReason,
                  rating: f.metrics?.rating ?? 0.0,
                  timeSpentHours: f.metrics?.timeSpentHours ?? 0.0,
                  status: f.metrics?.status ?? 'pending',
                  isOnTime: f.isOnTime,
                  submissionDelayMinutes: f.submissionDelayMinutes,
                  submissionQuality: f.metrics?.submissionQuality,
                  aiVerified: () {
                    final q = f.metrics?.submissionQuality;
                    if (q != null && q.isNotEmpty) {
                      return q != 'verified:fail' && q != 'insufficient';
                    }
                    return f.dayInsights != null;
                  }(),
                  aiFeedback: f.dayInsights?.recommendations?.isNotEmpty == true
                      ? f.dayInsights!.recommendations!.join(', ')
                      : f.dayInsights?.tomorrowFocus,
                  specialRecognition: f.dayInsights?.milestoneAlert,
                  feedbackCount: f.content?.feedbackCount ?? 1,
                  strengths: f.dayInsights?.strengths ?? [],
                  recommendations: f.dayInsights?.recommendations ?? [],
                  areasForImprovement: f.dayInsights?.areasForImprovement ?? [],
                  tomorrowFocus: f.dayInsights?.tomorrowFocus,
                  isVisibleToPublic: f.metrics?.isVisibleToPublic ?? true,
                );
              }).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                    child: Text(
                      'Week ${wl.weekNumber ?? (index + 1)}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: _C.purple,
                      ),
                    ),
                  ),
                  FeedbackSection(
                    entries: entries,
                    accent: _C.orange,
                    isOwner: isOwner,
                    mediaBucket: MediaBucket.longGoalsMedia,
                  ),
                ],
              );
            }, childCount: weeklyLogs.length),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 4 — METADATA
// ─────────────────────────────────────────────────────────────────────────────

class _MetadataTab extends StatelessWidget {
  final LongGoalModel g;
  const _MetadataTab({required this.g});

  @override
  Widget build(BuildContext context) {
    final meta = g.metadata;
    final stats = meta?.overallStats;
    final rewards = meta?.rewardsSummary;

    if (meta == null) {
      return _EmptyState(
        icon: Icons.analytics_outlined,
        title: 'No Metadata Yet',
        sub: 'Data will appear as you progress.',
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
              // ── Overall Stats ─────────────────────────────────────────
              _SectionTitle(
                'Overall Stats',
                icon: Icons.analytics_outlined,
                color: _C.blue,
              ),
              if (stats != null) ...[
                _Card(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _RadialStat(
                        label: 'Progress',
                        value: '${stats.totalProgress ?? 0}%',
                        percent: (stats.totalProgress ?? 0).toDouble(),
                        color: _C.blue,
                      ),
                      _RadialStat(
                        label: 'Completion',
                        value: '${stats.completionRate ?? 0}%',
                        percent: (stats.completionRate ?? 0).toDouble(),
                        color: _C.green,
                      ),
                      _RadialStat(
                        label: 'Consistency',
                        value: '${stats.consistencyScore ?? 0}%',
                        percent: (stats.consistencyScore ?? 0).toDouble(),
                        color: _C.purple,
                      ),
                    ],
                  ),
                ),
                // Days donut
                _Card(
                  child: Row(
                    children: [
                      _DonutChart(
                        size: 120,
                        segments: [
                          _DonutSegment(
                            (stats.totalCompletedDays ?? 0).toDouble(),
                            _C.green,
                          ),
                          _DonutSegment(
                            (stats.totalMissedDays ?? 0).toDouble(),
                            _C.red,
                          ),
                          _DonutSegment(
                            ((stats.totalScheduledDays ?? 0) -
                                    (stats.totalCompletedDays ?? 0) -
                                    (stats.totalMissedDays ?? 0))
                                .clamp(0, 9999)
                                .toDouble(),
                            _C.orange,
                          ),
                        ],
                        center: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${stats.totalScheduledDays ?? 0}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              'days',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _LegendItem(
                              'Completed',
                              '${stats.totalCompletedDays ?? 0}',
                              _C.green,
                            ),
                            const SizedBox(height: 6),
                            _LegendItem(
                              'Missed',
                              '${stats.totalMissedDays ?? 0}',
                              _C.red,
                            ),
                            const SizedBox(height: 6),
                            _LegendItem(
                              'Pending',
                              '${(stats.totalScheduledDays ?? 0) - (stats.totalCompletedDays ?? 0) - (stats.totalMissedDays ?? 0)}',
                              _C.orange,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Points card
                _Card(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _PointStat(
                        'Earned',
                        stats.totalPointsEarned ?? 0,
                        _C.green,
                      ),
                      _PointStat(
                        'Penalty',
                        stats.totalPenaltyPoints ?? 0,
                        _C.red,
                      ),
                      _PointStat('Net', stats.netTotalPoints ?? 0, _C.purple),
                      _PointStat(
                        'Avg Rating',
                        stats.averageRating ?? 0,
                        _C.amber,
                        suffix: '/5.0',
                      ),
                    ],
                  ),
                ),
                // Streak
                _Card(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _StatPill(
                        icon: Icons.local_fire_department_rounded,
                        label: 'Overall Streak',
                        value: '${stats.overallStreak ?? 0}d',
                        color: _C.orange,
                      ),
                      _StatPill(
                        icon: Icons.military_tech_rounded,
                        label: 'Best Streak',
                        value: '${stats.bestStreak ?? 0}d',
                        color: _C.amber,
                      ),
                      _StatPill(
                        icon: Icons.trending_up_rounded,
                        label: 'Avg Progress',
                        value: '${stats.averageWeeklyProgress ?? 0}%',
                        color: _C.blue,
                      ),
                    ],
                  ),
                ),
              ],

              // ── Weekly breakdown bar chart (from metadata) ────────────

              // ── AI Insights ───────────────────────────────
              if (meta.goalInsights != null) ...[
                _SectionTitle(
                  'AI Insights',
                  icon: Icons.psychology_rounded,
                  color: _C.indigo,
                ),
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (meta.goalInsights!.patterns != null)
                        Builder(
                          builder: (ctx) {
                            final p = meta.goalInsights!.patterns!;
                            final lines = <String>[];
                            if ((p.mostProductiveDay ?? '').isNotEmpty) {
                              lines.add(
                                'Most Productive: ${p.mostProductiveDay}',
                              );
                            }
                            if ((p.challengingDay ?? '').isNotEmpty) {
                              lines.add('Challenging Day: ${p.challengingDay}');
                            }
                            if ((p.averageSessionDuration ?? '').isNotEmpty) {
                              lines.add(
                                'Avg Session: ${p.averageSessionDuration}',
                              );
                            }
                            if ((p.bestTimePerformance ?? '').isNotEmpty) {
                              lines.add('Best Time: ${p.bestTimePerformance}');
                            }
                            if ((p.weatherPreference ?? '').isNotEmpty) {
                              lines.add('Weather: ${p.weatherPreference}');
                            }
                            if ((p.consistencyTrend ?? '').isNotEmpty) {
                              lines.add('Consistency: ${p.consistencyTrend}');
                            }
                            if (p.peakPerformanceWeeks != null &&
                                p.peakPerformanceWeeks!.isNotEmpty) {
                              lines.add(
                                'Peak Weeks: ${p.peakPerformanceWeeks!.join(', ')}',
                              );
                            }

                            if (lines.isEmpty) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: CustomTextField(
                                readOnly: true,
                                maxLines: null,
                                label: 'Patterns',
                                controller: TextEditingController(
                                  text: '• ${lines.join('\n• ')}',
                                ),
                                labelIcon: Icons.trending_up_rounded,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _C.teal,
                                ),
                                borderColor: _C.teal.withAlpha(80),
                                fillColor: _C.teal.withAlpha(15),
                              ),
                            );
                          },
                        ),
                      if (meta.goalInsights!.predictions != null)
                        Builder(
                          builder: (ctx) {
                            final p = meta.goalInsights!.predictions!;
                            final lines = <String>[];
                            if ((p.estimatedGoalCompletion ?? '').isNotEmpty) {
                              lines.add(
                                'Est. Completion: ${p.estimatedGoalCompletion}',
                              );
                            }
                            if ((p.projectedMarathonTime ?? '').isNotEmpty) {
                              lines.add(
                                'Projected Marathon: ${p.projectedMarathonTime}',
                              );
                            }
                            if (p.successProbability != null) {
                              lines.add(
                                'Success Probability: ${p.successProbability}%',
                              );
                            }
                            if (p.readinessScore != null) {
                              lines.add('Readiness Score: ${p.readinessScore}');
                            }

                            if (lines.isEmpty) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: CustomTextField(
                                readOnly: true,
                                maxLines: null,
                                label: 'Predictions',
                                controller: TextEditingController(
                                  text: '• ${lines.join('\n• ')}',
                                ),
                                labelIcon: Icons.batch_prediction_rounded,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _C.purple,
                                ),
                                borderColor: _C.purple.withAlpha(80),
                                fillColor: _C.purple.withAlpha(15),
                              ),
                            );
                          },
                        ),
                      if ((meta.goalInsights!.strengths ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: CustomTextField(
                            readOnly: true,
                            maxLines: null,
                            label: 'Strengths',
                            controller: TextEditingController(
                              text:
                                  '• ${meta.goalInsights!.strengths!.join('\n• ')}',
                            ),
                            labelIcon: Icons.fitness_center_rounded,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _C.green,
                            ),
                            borderColor: _C.green.withAlpha(80),
                            fillColor: _C.green.withAlpha(15),
                          ),
                        ),
                      if ((meta.goalInsights!.areasForImprovement ?? [])
                          .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: CustomTextField(
                            readOnly: true,
                            maxLines: null,
                            label: 'Areas for Improvement',
                            labelIcon: Icons.trending_up_rounded,
                            controller: TextEditingController(
                              text:
                                  '• ${meta.goalInsights!.areasForImprovement!.join('\n• ')}',
                            ),

                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _C.orange,
                            ),
                            borderColor: _C.orange.withAlpha(80),
                            fillColor: _C.orange.withAlpha(15),
                          ),
                        ),
                      if ((meta.goalInsights!.recommendations ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: CustomTextField(
                            readOnly: true,
                            maxLines: null,
                            label: 'Recommendations',
                            labelIcon: Icons.lightbulb_rounded,
                            controller: TextEditingController(
                              text:
                                  '• ${meta.goalInsights!.recommendations!.join('\n• ')}',
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _C.indigo,
                            ),
                            borderColor: _C.indigo.withAlpha(80),
                            fillColor: _C.indigo.withAlpha(15),
                          ),
                        ),
                      if ((meta.goalInsights!.achievements ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: CustomTextField(
                            readOnly: true,
                            maxLines: null,
                            label: 'Achievements',
                            labelIcon: Icons.star_rounded,
                            controller: TextEditingController(
                              text:
                                  '• ${meta.goalInsights!.achievements!.join('\n• ')}',
                            ),

                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _C.amber,
                            ),
                            borderColor: _C.amber.withAlpha(80),
                            fillColor: _C.amber.withAlpha(15),
                          ),
                        ),
                    ],
                  ),
                ),
              ],

              // ── Rewards Summary ───────────────────────────────
              if (rewards != null) ...[
                _SectionTitle(
                  'Rewards Summary',
                  icon: Icons.star_rounded,
                  color: _C.purple,
                ),
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Quick stats row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _PointStat(
                            'Earned',
                            rewards.totalRewardsEarned ?? 0,
                            _C.amber,
                          ),
                          _PointStat(
                            'Points',
                            rewards.totalRewardPoints ?? 0,
                            _C.purple,
                          ),
                          _PointStat(
                            'Bonus',
                            rewards.totalAchievementBonus ?? 0,
                            _C.green,
                          ),
                          _PointStat(
                            'Tier Lvl',
                            rewards.highestTierLevel ?? 0,
                            _C.orange,
                          ),
                        ],
                      ),
                      if ((rewards.highestTierAchieved ?? '').isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _InfoRow(
                          icon: Icons.military_tech_rounded,
                          label: 'Highest Tier',
                          value: rewards.highestTierAchieved ?? '—',
                          color: _C.amber,
                        ),
                      ],
                      if ((rewards.lastRewardEarned ?? '').isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _InfoRow(
                          icon: Icons.access_time_rounded,
                          label: 'Last Reward',
                          value: rewards.lastRewardEarned ?? '—',
                          color: _C.teal,
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              // ── Core Rewards Collection ───────────────────────────────
              const SizedBox(height: 16),
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle(
                      'Core Rewards Collection',
                      icon: Icons.workspace_premium_rounded,
                      color: _C.amber,
                    ),
                    const SizedBox(height: 16),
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
                            // Check if this tier name (capitalized) is in the unlocked list
                            final capitalizedTier =
                                tier.name[0].toUpperCase() +
                                tier.name.substring(1);
                            final isEarned =
                                rewards?.rewardTiersUnlocked?.contains(
                                  capitalizedTier,
                                ) ??
                                false;

                            final dummyRp =
                                RewardManager.packageForCollectionTile(
                                  tier: tier,
                                  isEarned: isEarned,
                                  source: RewardSource.longGoal,
                                );
                            return PremiumRewardBox(
                              taskId: '${g.id}_$tier',
                              taskType: 'longGoal',
                              taskTitle: g.title ?? 'Long Goal',
                              rewardPackage: dummyRp,
                              width: 80,
                              height: 80,
                              borderRadius: BorderRadius.circular(6),
                            );
                          }).toList(),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
            ]),
          ),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _LegendItem(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(width: 8),
      Text(
        value,
        style: TextStyle(fontWeight: FontWeight.bold, color: color),
      ),
    ],
  );
}

class _PointStat extends StatelessWidget {
  final String label;
  final num value;
  final Color color;
  final String? suffix;
  const _PointStat(this.label, this.value, this.color, {this.suffix});

  @override
  Widget build(BuildContext context) {
    final displayValue = value is double
        ? (value as double).toStringAsFixed(1)
        : value.toString();
    return Column(
      children: [
        Text(
          suffix != null ? '$displayValue$suffix' : displayValue,
          style: TextStyle(
            fontSize: 18,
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
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 5 — SOCIAL
// ─────────────────────────────────────────────────────────────────────────────

class _SocialTab extends StatefulWidget {
  final LongGoalModel g;
  final bool isOwner;
  const _SocialTab({required this.g, required this.isOwner});

  @override
  State<_SocialTab> createState() => _SocialTabState();
}

class _SocialTabState extends State<_SocialTab> {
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
          .getShareCountForSharedContent(widget.g.id ?? '');
      if (mounted && chatShareCount > 0) {
        setState(() {
          _chatShareCount = chatShareCount;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.g.socialInfo;
    final sh = widget.g.shareInfo;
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
                    accentColor: _C.indigo,
                    isAuthUser: widget.isOwner,
                    isVisibleToPublic: sh?.isVisibleToPublic ?? true,
                    authorName: profile?.displayName ?? 'Owner',
                    authorAvatar: profile?.profileUrl,
                    authorHandle: profile?.username != null
                        ? '@${profile!.username}'
                        : '@creator',
                    sourceItem: widget.g,
                    postType: 'long_goal',
                    visibilitySettings: si?.visibilitySettings ??
                        const SectionVisibilitySettings(),
                    onVisibilityChanged: (newSettings) async {
                      final updated = widget.g.copyWith(
                        socialInfo: (widget.g.socialInfo ??
                                const LongGoalSocialInfo())
                            .copyWith(visibilitySettings: newSettings),
                      );
                      await context.read<LongGoalsProvider>().updateGoal(updated);
                    },
                    socialInfo: SharedSocialInfo(
                      isPosted: si?.isPosted ?? false,
                      visibility: si?.visibility ?? 'public',
                      postId: si?.postId ?? '',
                      likesCount: si?.likesCount ?? 0,
                      commentsCount: si?.commentsCount ?? 0,
                      sharesCount: si?.sharesCount ?? 0,
                      chatShareCount: _chatShareCount,
                      postedAt: si?.postedAt != null
                          ? DateTime.tryParse(si!.postedAt!)
                          : null,
                      postInsights: si?.postInsights != null
                          ? SharedPostInsights(
                              engagementRate:
                                  si!.postInsights!.engagementRate ?? '',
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
                      visibilitySettings: si?.visibilitySettings ??
                          const SectionVisibilitySettings(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ShareInfoSection(
                    isAuthUser: widget.isOwner,
                    accentColor: _C.indigo,
                    sourceItem: widget.g,
                    postType: 'long_goal',
                    chatShareCount: _chatShareCount,
                    onShareVisibilityChanged: (isVisible) async {
                      final sh = widget.g.shareInfo;
                      if (sh != null) {
                        final updatedShareInfo = sh.copyWith(
                          isVisibleToPublic: isVisible,
                        );
                        final updatedTask = widget.g.copyWith(
                          shareInfo: updatedShareInfo,
                        );
                        await context.read<LongGoalsProvider>().updateGoal(
                          updatedTask,
                        );
                      }
                    },
                    shareInfo: SharedShareInfo(
                      isShared: sh?.isShared ?? false,
                      shareType: sh?.shareType ?? 'public',
                      shareCount: sh?.shareCount ?? 0,
                      shareLink: sh?.shareLink ?? '',
                      sharedWith:
                          sh?.shareAnalytics?.sharedWithUsers
                              ?.map((e) => e.userId)
                              .toList() ??
                          const [],
                      lastSharedAt: sh?.lastSharedAt != null
                          ? DateTime.tryParse(sh!.lastSharedAt!)
                          : null,
                      shareAnalytics: sh?.shareAnalytics != null
                          ? SharedShareAnalytics(
                              views: sh!.shareAnalytics!.views ?? 0,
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
                      isVisibleToPublic: sh?.isVisibleToPublic ?? true,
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

class _EmptyState extends StatelessWidget {
  final String title;
  final String sub;
  final IconData icon;
  const _EmptyState({
    required this.title,
    required this.sub,
    required this.icon,
  });
  @override
  Widget build(BuildContext context) => Center(child: Text(sub));
}
