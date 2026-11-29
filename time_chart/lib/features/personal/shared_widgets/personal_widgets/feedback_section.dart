// FILE: lib/shared/widgets/feedback_section.dart
//
// Fully reusable "Feedback" tab body — daily / task check-ins with
// media, learnings, challenges and AI insights. Feed it a
// `List<FeedbackEntryViewData>` from any model (see
// lib/shared/adapters/*_view_adapter.dart).

import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'feedback_note_document_card.dart';
import '../helper_widgets/mini_charts.dart';
import '../helper_widgets/quality_tier_banner.dart';
import '../helper_widgets/section_view_data.dart';
import '../helper_widgets/section_visibility_toggle.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';

class FeedbackSection extends StatelessWidget {
  final List<FeedbackEntryViewData> entries;
  final Color accent;
  final bool isVisible;
  final bool isOwner;
  final MediaBucket mediaBucket;
  final void Function(FeedbackEntryViewData entry, bool isVisible)?
  onVisibilityToggled;
  final void Function(FeedbackEntryViewData entry)? onAddFeedback;

  const FeedbackSection({
    super.key,
    required this.entries,
    required this.accent,
    this.isVisible = true,
    this.isOwner = false,
    this.mediaBucket = MediaBucket.weeklyTaskMedia,
    this.onVisibilityToggled,
    this.onAddFeedback,
  });

  @override
  Widget build(BuildContext context) {
    if (!isVisible && !isOwner) {
      return LockedSectionPlaceholder(
        sectionName: 'Feedback',
        icon: Icons.chat_bubble_outline_rounded,
        accent: accent,
      );
    }
    final visibleEntries = isOwner
        ? entries
        : entries.where((e) => e.isVisibleToPublic).toList();

    if (visibleEntries.isEmpty) return _Empty(accent: accent);

    // Deduplicate entries by calendar date:
    // Completed feedbacks strictly eliminate stale overdue / missed / pending placeholders for that day!
    final completedDates = <String>{};
    for (final e in visibleEntries) {
      final st = e.status.toLowerCase();
      final isDone =
          st == 'completed' ||
          (st != 'overdue' && st != 'missed' && st != 'pending' && e.feedbackCount > 0);
      if (isDone && e.date != null) {
        final dStr =
            '${e.date!.year}-${e.date!.month.toString().padLeft(2, '0')}-${e.date!.day.toString().padLeft(2, '0')}';
        completedDates.add(dStr);
      }
    }

    final cleanEntries = <FeedbackEntryViewData>[];
    final seenPlaceholderDates = <String>{};
    for (final e in visibleEntries) {
      final st = e.status.toLowerCase();
      final isPlaceholder =
          st == 'overdue' || st == 'missed' || (st == 'pending' && e.feedbackCount == 0);
      if (isPlaceholder && e.date != null) {
        final dStr =
            '${e.date!.year}-${e.date!.month.toString().padLeft(2, '0')}-${e.date!.day.toString().padLeft(2, '0')}';
        if (completedDates.contains(dStr)) {
          // Completed entry exists for this day! Drop this false/stale placeholder!
          continue;
        }
        if (seenPlaceholderDates.contains(dStr)) {
          // Duplicate placeholder for same day, drop duplicate
          continue;
        }
        seenPlaceholderDates.add(dStr);
      }
      cleanEntries.add(e);
    }

    final sorted = List<FeedbackEntryViewData>.from(
      cleanEntries,
    )..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));

    final completed = cleanEntries
        .where((e) => e.status.toLowerCase() == 'completed')
        .length;
    final overdue = cleanEntries
        .where((e) => e.status.toLowerCase() == 'overdue')
        .length;
    final missed = cleanEntries
        .where((e) => e.status.toLowerCase() == 'missed')
        .length;
    final pending = (cleanEntries.length - completed - overdue - missed).clamp(
      0,
      cleanEntries.length,
    );
    final totalCheckIns = cleanEntries.fold<int>(
      0,
      (s, e) => s + e.feedbackCount,
    );
    final totalEarned = cleanEntries.fold<int>(
      0,
      (s, e) => s + e.pointsEarned,
    );
    final totalPenalty = cleanEntries.fold<int>(
      0,
      (s, e) => s + e.penaltyPoints,
    );
    final totalNet = cleanEntries.fold<int>(
      0,
      (s, e) => s + e.netPoints,
    );
    final totalMedia = cleanEntries.fold<int>(
      0,
      (s, e) => s + e.media.length,
    );
    final ratedEntries = cleanEntries.where((e) => e.rating > 0).toList();
    final avgRating = ratedEntries.isEmpty
        ? 0.0
        : ratedEntries.fold<double>(0, (s, e) => s + e.rating) /
            ratedEntries.length;
    final totalHours = cleanEntries.fold<double>(
      0,
      (s, e) => s + e.timeSpentHours,
    );
    final totalWords = cleanEntries.fold<int>(
      0,
      (s, e) =>
          s +
          e.feedbackText
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length,
    );
    final verified = cleanEntries.where((e) => e.aiVerified == true).length;

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isVisible && isOwner)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ChipTag(
                'Hidden from other viewers',
                color: Colors.grey,
                icon: Icons.visibility_off_rounded,
              ),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              children: [
                Row(
                  children: [
                    StatBox(
                      icon: Icons.check_circle_rounded,
                      value: '$completed',
                      label: 'Completed',
                      color: const Color(0xFF4CAF50),
                    ),
                    const SizedBox(width: 8),
                    StatBox(
                      icon: Icons.schedule_rounded,
                      value: '$overdue',
                      label: 'Overdue',
                      color: const Color(0xFFFF9800),
                    ),
                    const SizedBox(width: 8),
                    StatBox(
                      icon: Icons.cancel_rounded,
                      value: '$missed',
                      label: 'Missed',
                      color: const Color(0xFFF44336),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    StatBox(
                      icon: Icons.stars_rounded,
                      value: '+$totalEarned',
                      label: 'Earned Pts',
                      color: const Color(0xFF4CAF50),
                    ),
                    const SizedBox(width: 8),
                    StatBox(
                      icon: Icons.warning_amber_rounded,
                      value: totalPenalty > 0 ? '-$totalPenalty' : '0',
                      label: 'Penalty Pts',
                      color: totalPenalty > 0
                          ? const Color(0xFFF44336)
                          : Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    StatBox(
                      icon: Icons.bolt_rounded,
                      value: totalNet > 0 ? '+$totalNet' : '$totalNet',
                      label: 'Net Pts',
                      color: totalNet < 0
                          ? const Color(0xFFF44336)
                          : const Color(0xFF009688),
                    ),
                  ],
                ),
              ],
            ),
          ),

          SectionCard(
            title: 'Day Breakdown',
            icon: Icons.donut_large_rounded,
            color: const Color(0xFF00BCD4),
            children: [
              Row(
                children: [
                  MiniDonutChart(
                    size: 110,
                    slices: [
                      ChartSlice(completed.toDouble(), const Color(0xFF4CAF50)),
                      ChartSlice(overdue.toDouble(), const Color(0xFFFF9800)),
                      ChartSlice(missed.toDouble(), const Color(0xFFF44336)),
                      ChartSlice(pending.toDouble(), const Color(0xFF2196F3)),
                    ],
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${cleanEntries.length}',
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
                      children: [
                        LegendRow(
                          color: const Color(0xFF4CAF50),
                          label: 'Completed',
                          value: completed,
                        ),
                        const SizedBox(height: 6),
                        LegendRow(
                          color: const Color(0xFFFF9800),
                          label: 'Overdue',
                          value: overdue,
                        ),
                        const SizedBox(height: 6),
                        LegendRow(
                          color: const Color(0xFFF44336),
                          label: 'Missed',
                          value: missed,
                        ),
                        const SizedBox(height: 6),
                        LegendRow(
                          color: const Color(0xFF2196F3),
                          label: 'Pending',
                          value: pending,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          SectionCard(
            title: 'Engagement',
            icon: Icons.insights_rounded,
            color: const Color(0xFF7C4DFF),
            children: [
              Row(
                children: [
                  StatBox(
                    icon: Icons.chat_rounded,
                    value: '$totalCheckIns',
                    label: 'Check-ins',
                    color: accent,
                  ),
                  const SizedBox(width: 8),
                  StatBox(
                    icon: Icons.verified_rounded,
                    value: '$verified',
                    label: 'AI Verified',
                    color: const Color(0xFF4CAF50),
                  ),
                  const SizedBox(width: 8),
                  StatBox(
                    icon: Icons.text_fields_rounded,
                    value: '$totalWords',
                    label: 'Words Written',
                    color: const Color(0xFF009688),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  StatBox(
                    icon: Icons.perm_media_rounded,
                    value: '$totalMedia',
                    label: 'Media Files',
                    color: const Color(0xFF3F51B5),
                  ),
                  const SizedBox(width: 8),
                  StatBox(
                    icon: Icons.star_rounded,
                    value: avgRating > 0 ? avgRating.toStringAsFixed(1) : '—',
                    label: 'Avg Rating',
                    color: const Color(0xFFFFB300),
                  ),
                  const SizedBox(width: 8),
                  StatBox(
                    icon: Icons.timer_rounded,
                    value: '${totalHours.toStringAsFixed(1)}h',
                    label: 'Logged Time',
                    color: const Color(0xFF00BCD4),
                  ),
                ],
              ),
            ],
          ),
          // ── daily entries list ────────────────────────────────────
          ...sorted.asMap().entries.map((mapEntry) {
            final idx = mapEntry.key;
            final e = mapEntry.value;
            return _FeedbackCard(
              key: ValueKey(
                '${idx}_${e.date?.toIso8601String()}_${e.status}_${e.penaltyPoints}_${e.feedbackText.hashCode}',
              ),
              entry: e,
              accent: accent,
              mediaBucket: mediaBucket,
              isOwner: isOwner,
              onVisibilityToggled: onVisibilityToggled,
              onAddFeedback: onAddFeedback,
            );
          }),
        ],
      ),
    );
  }
}

class _FeedbackCard extends StatefulWidget {
  final FeedbackEntryViewData entry;
  final Color accent;
  final MediaBucket mediaBucket;
  final bool isOwner;
  final void Function(FeedbackEntryViewData entry, bool isVisible)?
  onVisibilityToggled;
  final void Function(FeedbackEntryViewData entry)? onAddFeedback;

  const _FeedbackCard({
    super.key,
    required this.entry,
    required this.accent,
    required this.mediaBucket,
    required this.isOwner,
    this.onVisibilityToggled,
    this.onAddFeedback,
  });

  @override
  State<_FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends State<_FeedbackCard> {
  bool _isExpanded = false;
  bool _showMedia = false;
  late bool _isVisible;

  @override
  void initState() {
    super.initState();
    _isVisible = widget.entry.isVisibleToPublic;
  }

  @override
  void didUpdateWidget(covariant _FeedbackCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry.isVisibleToPublic != oldWidget.entry.isVisibleToPublic) {
      _isVisible = widget.entry.isVisibleToPublic;
    }
  }

  void _handleExpansion(bool expanded) {
    setState(() {
      _isExpanded = expanded;
      if (!expanded) {
        _showMedia = false;
      }
    });

    if (expanded) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _isExpanded) {
          setState(() {
            _showMedia = true;
          });
        }
      });
    }
  }

  static const _statusColors = {
    'completed': Color(0xFF4CAF50),
    'missed': Color(0xFFF44336),
    'overdue': Color(0xFFFF9800),
    'pending': Color(0xFF2196F3),
    'inprogress': Color(0xFF2196F3),
    'in_progress': Color(0xFF2196F3),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusLower = widget.entry.status.toLowerCase();
    final statusColor =
        _statusColors[statusLower] ?? const Color(0xFFFF9800);
    final pColor = _progressColor(widget.entry.progress);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.surface,
            theme.colorScheme.surface.withValues(alpha: 0.9),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.25),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.12),
            blurRadius: 20,
            spreadRadius: -2,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          onExpansionChanged: _handleExpansion,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          collapsedShape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          leading: SizedBox(
            width: 48,
            height: 48,
            child: AdvancedProgressIndicator(
              progress: widget.entry.progress / 100,
              size: 48,
              strokeWidth: 5,
              shape: ProgressShape.circular,
              gradientColors: [pColor.withValues(alpha: 0.4), pColor],
              backgroundColor: pColor.withValues(alpha: 0.1),
              labelStyle: ProgressLabelStyle.percentage,
              labelTextStyle: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: pColor,
              ),
            ),
          ),
          title: LayoutBuilder(
            builder: (context, constraints) {
              final dateText = Flexible(
                child: Text(
                  widget.entry.date != null
                      ? DateFormat('MMM dd, yyyy').format(widget.entry.date!)
                      : 'Unknown date',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
              final visibilityToggle = widget.isOwner
                  ? Semantics(
                      button: true,
                      label: _isVisible
                          ? 'Publicly visible'
                          : 'Hidden from public',
                      child: Tooltip(
                        message: _isVisible
                            ? 'Publicly visible'
                            : 'Hidden from public',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() {
                              _isVisible = !_isVisible;
                            });
                            if (widget.onVisibilityToggled != null) {
                              widget.onVisibilityToggled!(
                                widget.entry,
                                _isVisible,
                              );
                            } else {
                              final dateStr = widget.entry.date != null
                                  ? DateFormat(
                                      'MMM dd',
                                    ).format(widget.entry.date!)
                                  : 'Entry';
                              AppSnackbar.info(
                                title:
                                    '$dateStr visibility set to ${_isVisible ? "Public" : "Private"}',
                              );
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              _isVisible
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded,
                              size: 16,
                              color: _isVisible
                                  ? widget.accent
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null;
              final statusBadge = ChipTag(
                widget.entry.status.toUpperCase(),
                color: statusColor,
              );

              if (constraints.maxWidth < 210) {
                return Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        dateText,
                        if (visibilityToggle != null) ...[
                          const SizedBox(width: 6),
                          visibilityToggle,
                        ],
                      ],
                    ),
                    statusBadge,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        dateText,
                        if (visibilityToggle != null) ...[
                          const SizedBox(width: 6),
                          visibilityToggle,
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(flex: 0, child: statusBadge),
                ],
              );
            },
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.entry.dayOfWeek != null &&
                        widget.entry.dayOfWeek!.isNotEmpty)
                      Text(
                        widget.entry.dayOfWeek!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (widget.entry.feedbackNumber != null &&
                        widget.entry.feedbackNumber!.isNotEmpty &&
                        !widget.entry.feedbackNumber!.startsWith('day_') &&
                        !RegExp(
                          r'^\d{4}-?\d{2}-?\d{2}$',
                        ).hasMatch(widget.entry.feedbackNumber!))
                      ChipTag(
                        widget.entry.feedbackNumber!,
                        color: widget.accent,
                      ),
                    if (widget.entry.submittedAt != null &&
                        (widget.entry.submittedAt!.hour != 0 ||
                            widget.entry.submittedAt!.minute != 0 ||
                            widget.entry.submittedAt!.second != 0))
                      Text(
                        DateFormat('hh:mm a').format(widget.entry.submittedAt!),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (widget.entry.feedbackCount > 0)
                      ChipTag(
                        '${widget.entry.feedbackCount} check-in${widget.entry.feedbackCount > 1 ? 's' : ''}',
                        color: widget.accent,
                      ),
                    if (widget.entry.pointsEarned > 0)
                      ChipTag(
                        '+${widget.entry.pointsEarned} pts',
                        color: const Color(0xFF4CAF50),
                        icon: Icons.stars_rounded,
                      ),
                    if (widget.entry.penaltyPoints > 0)
                      ChipTag(
                        '−${widget.entry.penaltyPoints} pts',
                        color: const Color(0xFFF44336),
                        icon: Icons.warning_amber_rounded,
                      ),
                    if (widget.entry.rating > 0)
                      ChipTag(
                        '★ ${widget.entry.rating.toStringAsFixed(1)}',
                        color: const Color(0xFFFFB300),
                      ),
                    if (widget.entry.qualityScore != null)
                      ChipTag(
                        'Q ${widget.entry.qualityScore}%',
                        color: const Color(0xFF7C4DFF),
                      ),
                    if (widget.entry.isOnTime != null &&
                        (widget.entry.feedbackCount > 0 ||
                            statusLower == 'completed'))
                      ChipTag(
                        widget.entry.isOnTime! ? 'On Time' : 'Late',
                        color: widget.entry.isOnTime!
                            ? const Color(0xFF4CAF50)
                            : const Color(0xFFFF9800),
                      ),
                    if (widget.entry.media.isNotEmpty)
                      ChipTag(
                        '${widget.entry.media.length} media',
                        color: const Color(0xFF3F51B5),
                        icon: Icons.perm_media_rounded,
                      ),
                    if (widget.entry.feedbackCount > 0 ||
                        widget.entry.aiVerified != null)
                      _AiBadge(verified: widget.entry.aiVerified),
                  ],
                ),
                if (widget.entry.dailyTask != null &&
                    widget.entry.dailyTask!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.assignment_outlined,
                        size: 13,
                        color: widget.accent,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          widget.entry.dailyTask!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 12),
            if (widget.entry.dailyTask != null &&
                widget.entry.dailyTask!.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: widget.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: widget.accent.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.task_alt_rounded,
                          size: 14,
                          color: widget.accent,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'DAILY TASK',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: widget.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.entry.dailyTask!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                StatBox(
                  icon: Icons.trending_up_rounded,
                  value: '${widget.entry.progress}%',
                  label: 'Progress',
                  color: pColor,
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.stars_rounded,
                  value: '+${widget.entry.pointsEarned}',
                  label: 'Earned',
                  color: const Color(0xFF4CAF50),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.warning_amber_rounded,
                  value: widget.entry.penaltyPoints > 0
                      ? '-${widget.entry.penaltyPoints}'
                      : '0',
                  label: 'Penalty',
                  color: widget.entry.penaltyPoints > 0
                      ? const Color(0xFFF44336)
                      : Colors.grey,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                StatBox(
                  icon: Icons.bolt_rounded,
                  value: widget.entry.netPoints > 0
                      ? '+${widget.entry.netPoints}'
                      : '${widget.entry.netPoints}',
                  label: 'Net Pts',
                  color: widget.entry.netPoints < 0
                      ? const Color(0xFFF44336)
                      : const Color(0xFF009688),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.timer_rounded,
                  value: '${widget.entry.timeSpentHours.toStringAsFixed(1)}h',
                  label: 'Time',
                  color: const Color(0xFF3F51B5),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.speed_rounded,
                  value: widget.entry.performanceScore != null
                      ? '${widget.entry.performanceScore!.toStringAsFixed(0)}%'
                      : (widget.entry.qualityScore != null
                            ? '${widget.entry.qualityScore}%'
                            : '${widget.entry.feedbackCount}x'),
                  label: widget.entry.performanceScore != null
                      ? 'Perf Score'
                      : (widget.entry.qualityScore != null
                            ? 'Quality'
                            : 'Check-ins'),
                  color: const Color(0xFF7C4DFF),
                ),
              ],
            ),
            if (widget.entry.rating > 0) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 2,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Rating: ',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  ...List.generate(
                    5,
                    (i) => Icon(
                      i < widget.entry.rating.floor()
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 15,
                      color: const Color(0xFFFFB300),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    widget.entry.rating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFFB300),
                    ),
                  ),
                ],
              ),
            ],
            if (widget.entry.submittedAt != null ||
                widget.entry.submissionDelayMinutes != null ||
                widget.entry.isOnTime != null ||
                widget.entry.detailLevel != null ||
                widget.entry.comparedToPlan != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (widget.entry.submittedAt != null)
                    ChipTag(
                      'Submitted ${DateFormat('MMM dd, hh:mm a').format(widget.entry.submittedAt!)}',
                      color: const Color(0xFF3F51B5),
                      icon: Icons.schedule_rounded,
                    ),
                  if (widget.entry.isOnTime != null &&
                      (widget.entry.feedbackCount > 0 ||
                          statusLower == 'completed'))
                    ChipTag(
                      widget.entry.isOnTime! ? 'On Time' : 'Late Submission',
                      color: widget.entry.isOnTime!
                          ? const Color(0xFF4CAF50)
                          : const Color(0xFFFF9800),
                      icon: widget.entry.isOnTime!
                          ? Icons.verified_rounded
                          : Icons.history_toggle_off_rounded,
                    ),
                  if (widget.entry.submissionDelayMinutes != null)
                    ChipTag(
                      'Delay: ${widget.entry.submissionDelayMinutes}m',
                      color: widget.entry.isOnTime == true
                          ? const Color(0xFF4CAF50)
                          : const Color(0xFFFF9800),
                    ),
                  if (widget.entry.detailLevel != null &&
                      widget.entry.detailLevel!.isNotEmpty)
                    ChipTag(
                      'Detail: ${widget.entry.detailLevel}',
                      color: const Color(0xFF009688),
                    ),
                  if (widget.entry.comparedToPlan != null &&
                      widget.entry.comparedToPlan!.isNotEmpty)
                    ChipTag(
                      widget.entry.comparedToPlan!,
                      color: const Color(0xFF7C4DFF),
                      icon: Icons.compare_arrows_rounded,
                    ),
                ],
              ),
            ],
            if (widget.entry.checkInTimestamps.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: widget.entry.checkInTimestamps.asMap().entries.map((
                  tEntry,
                ) {
                  final parsed = DateTime.tryParse(tEntry.value)?.toLocal();
                  final label = parsed != null
                      ? '#${tEntry.key + 1} • ${DateFormat('hh:mm a').format(parsed)}'
                      : '#${tEntry.key + 1} • ${tEntry.value}';
                  return ChipTag(
                    label,
                    color: widget.accent,
                    icon: Icons.access_time_rounded,
                  );
                }).toList(),
              ),
            ],
            if (widget.entry.pointsBreakdown.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Points Breakdown',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.entry.pointsBreakdown.entries.map((kv) {
                  final isNeg = kv.value < 0;
                  final signed = kv.value > 0 ? '+${kv.value}' : '${kv.value}';
                  return ChipTag(
                    '${kv.key}: $signed',
                    color: isNeg
                        ? const Color(0xFFF44336)
                        : const Color(0xFF4CAF50),
                  );
                }).toList(),
              ),
            ],
            if (widget.entry.feedbackText.isNotEmpty) ...[
              const SizedBox(height: 10),
              _buildFormattedFeedbackText(context, widget.entry.feedbackText),
            ] else ...[
              const SizedBox(height: 10),
              Text(
                statusLower == 'overdue'
                    ? 'Overdue: No feedback was submitted for this scheduled date yet. Submit late feedback to complete this day.'
                    : statusLower == 'missed'
                    ? 'Missed: Scheduled date passed without completing feedback.'
                    : statusLower == 'failed'
                    ? 'Failed: Session closed without meeting passing requirements.'
                    : statusLower == 'completed'
                    ? 'Completed session check-in.'
                    : 'Scheduled daily task — awaiting feedback check-in.',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (widget.entry.keyLearnings.isNotEmpty)
              ..._bulletBlock(
                theme,
                'Key Learnings',
                widget.entry.keyLearnings,
                Icons.lightbulb_rounded,
                const Color(0xFFFFB300),
              ),
            if (widget.entry.challengesFaced.isNotEmpty)
              ..._bulletBlock(
                theme,
                'Challenges',
                widget.entry.challengesFaced,
                Icons.warning_rounded,
                const Color(0xFFF44336),
              ),
            if (widget.entry.strengths.isNotEmpty)
              ..._bulletBlock(
                theme,
                'Strengths',
                widget.entry.strengths,
                Icons.fitness_center_rounded,
                const Color(0xFF4CAF50),
              ),
            if (widget.entry.recommendations.isNotEmpty)
              ..._bulletBlock(
                theme,
                'Recommendations',
                widget.entry.recommendations,
                Icons.auto_awesome_rounded,
                const Color(0xFF9C27B0),
              ),
            if (widget.entry.areasForImprovement.isNotEmpty)
              ..._bulletBlock(
                theme,
                'Areas for Improvement',
                widget.entry.areasForImprovement,
                Icons.trending_up_rounded,
                const Color(0xFFFF9800),
              ),
            if (widget.entry.tomorrowFocus != null &&
                widget.entry.tomorrowFocus!.isNotEmpty)
              ..._bulletBlock(
                theme,
                'Tomorrow\'s Focus',
                [widget.entry.tomorrowFocus!],
                Icons.wb_sunny_rounded,
                const Color(0xFF03A9F4),
              ),
            if (widget.entry.aiFeedback != null &&
                widget.entry.aiFeedback!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF3F51B5).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.psychology_rounded,
                      size: 15,
                      color: Color(0xFF3F51B5),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.entry.aiFeedback!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF3F51B5),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.entry.specialRecognition != null &&
                widget.entry.specialRecognition!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.military_tech_rounded,
                    size: 15,
                    color: Color(0xFF00BCD4),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.entry.specialRecognition!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (widget.entry.insightsMetadata.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daily Insight Signals',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.entry.insightsMetadata.entries
                          .where((kv) => kv.value.trim().isNotEmpty)
                          .map(
                            (kv) => ChipTag(
                              '${kv.key}: ${kv.value}',
                              color: widget.accent,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.entry.media.isNotEmpty && _showMedia) ...[
              const SizedBox(height: 10),
              ...widget.entry.media
                  .where((m) => FeedbackNoteDocumentCard.isStudyNotePdf(m.url))
                  .map(
                    (m) => FeedbackNoteDocumentCard(
                      documentUrl: m.url,
                      isReadOnly: true,
                    ),
                  ),
              if (widget.entry.media.any(
                (m) => !FeedbackNoteDocumentCard.isStudyNotePdf(m.url),
              ))
                EnhancedMediaDisplay(
                  mediaFiles: widget.entry.media
                      .where(
                        (m) => !FeedbackNoteDocumentCard.isStudyNotePdf(m.url),
                      )
                      .toList()
                      .asMap()
                      .entries
                      .map(
                        (m) => EnhancedMediaFile.fromUrl(
                          id: 'media_${m.key}_${m.value.url}',
                          url: m.value.url,
                        ),
                      )
                      .toList(),
                  config: MediaDisplayConfig(
                    layoutMode: MediaLayoutMode.grid,
                    mediaBucket: widget.mediaBucket,
                    gridColumns: 3,
                    spacing: 8,
                    borderRadius: 12,
                    showDate: false,
                    showFileName: false,
                    showFileSize: false,
                    allowDelete: false,
                    allowFullScreen: true,
                    enableAnimations: true,
                    audioStyle: AudioPlayerStyle.card,
                  ),
                ),
            ],
            // ── Submission Quality tier banner ─────────────────────────────
            if ((widget.entry.submissionQuality ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              QualityTierBanner(quality: widget.entry.submissionQuality!),
            ],
            // ── Penalty row ────────────────────────────────────────────────
            if (widget.entry.penaltyPoints > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF44336).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFF44336).withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFF44336),
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '−${widget.entry.penaltyPoints} pts — ${widget.entry.penaltyReason ?? 'missed check-in slots'}',
                        style: const TextStyle(
                          color: Color(0xFFF44336),
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.onAddFeedback != null &&
                widget.isOwner &&
                statusLower != 'completed' &&
                statusLower != 'missed') ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => widget.onAddFeedback!(widget.entry),
                  icon: Icon(
                    statusLower == 'overdue'
                        ? Icons.history_edu_rounded
                        : Icons.rate_review_rounded,
                    size: 16,
                  ),
                  label: Text(
                    statusLower == 'overdue'
                        ? 'Submit Late Feedback'
                        : 'Add Feedback',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: statusColor,
                    side: BorderSide(color: statusColor.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _bulletBlock(
    ThemeData theme,
    String title,
    List<String> items,
    IconData icon,
    Color color,
  ) => [
    const SizedBox(height: 10),
    Text(
      title,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
    ),
    const SizedBox(height: 5),
    ...items.map(
      (s) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
            Expanded(child: Text(s, style: theme.textTheme.bodySmall)),
          ],
        ),
      ),
    ),
  ];

  Color _progressColor(int p) {
    if (p >= 80) return const Color(0xFF4CAF50);
    if (p >= 50) return const Color(0xFFFFB300);
    if (p >= 25) return const Color(0xFFFF7043);
    return const Color(0xFFF44336);
  }

  Widget _buildFormattedFeedbackText(BuildContext context, String text) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    String cleaned = text.trim().replaceAll(RegExp(r'\n{2,}'), '\n');
    cleaned = cleaned.replaceAllMapped(RegExp(r'(:)[ \t]*\n+'), (m) => ':\n');

    final keyRegex = RegExp(r'(?<=^|\n)[ \t]*([a-zA-Z][a-zA-Z ]{0,30}:)');

    final matches = keyRegex.allMatches(cleaned).toList();

    Widget buildIntro(String introText) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          introText,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurface,
            height: 1.5,
          ),
        ),
      );
    }

    if (matches.isEmpty) {
      return buildIntro(cleaned);
    }

    final widgets = <Widget>[];
    int lastMatchEnd = 0;

    for (int i = 0; i < matches.length; i++) {
      final match = matches[i];

      if (match.start > lastMatchEnd) {
        final preText = cleaned.substring(lastMatchEnd, match.start).trim();
        if (preText.isNotEmpty) {
          widgets.add(buildIntro(preText));
        }
      }

      final keyText = match.group(1)!.trim();
      final lowerKey = keyText.toLowerCase();

      Color keyColor = colorScheme.primary;
      IconData icon = Icons.label_important_rounded;

      if (lowerKey.contains('learning') || lowerKey.contains('focus')) {
        keyColor = const Color(0xFFFFB300);
        icon = Icons.lightbulb_rounded;
      } else if (lowerKey.contains('challenge') ||
          lowerKey.contains('improv')) {
        keyColor = const Color(0xFFF44336);
        icon = Icons.warning_rounded;
      } else if (lowerKey.contains('strength') ||
          lowerKey.contains('success')) {
        keyColor = const Color(0xFF4CAF50);
        icon = Icons.fitness_center_rounded;
      } else if (lowerKey.contains('recommend')) {
        keyColor = const Color(0xFF9C27B0);
        icon = Icons.auto_awesome_rounded;
      }

      final valueStart = match.end;
      final valueEnd = (i + 1 < matches.length)
          ? matches[i + 1].start
          : cleaned.length;
      final valueText = cleaned.substring(valueStart, valueEnd).trim();

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                keyText.replaceAll(':', ''),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: keyColor,
                ),
              ),
              if (valueText.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2.0),
                      child: Icon(icon, size: 16, color: keyColor),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        valueText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );

      lastMatchEnd = valueEnd;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

class _AiBadge extends StatelessWidget {
  final bool? verified;
  const _AiBadge({required this.verified});

  @override
  Widget build(BuildContext context) {
    if (verified == null) {
      return const ChipTag(
        'Verifying',
        color: Colors.grey,
        icon: Icons.pending_rounded,
      );
    }
    return verified!
        ? const ChipTag(
            'AI Verified ✓',
            color: Color(0xFF4CAF50),
            icon: Icons.verified_rounded,
          )
        : const ChipTag(
            'Not Verified',
            color: Color(0xFFF44336),
            icon: Icons.error_outline_rounded,
          );
  }
}

class _Empty extends StatelessWidget {
  final Color accent;
  const _Empty({required this.accent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 44,
                color: accent.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No Feedback Yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Log a check-in to see it here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
