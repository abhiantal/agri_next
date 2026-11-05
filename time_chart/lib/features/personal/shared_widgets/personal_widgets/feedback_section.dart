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

  const FeedbackSection({
    super.key,
    required this.entries,
    required this.accent,
    this.isVisible = true,
    this.isOwner = false,
    this.mediaBucket = MediaBucket.weeklyTaskMedia,
    this.onVisibilityToggled,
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

    final sorted = List<FeedbackEntryViewData>.from(
      visibleEntries,
    )..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));

    final completed = visibleEntries
        .where((e) => e.status == 'completed')
        .length;
    final missed = visibleEntries.where((e) => e.status == 'missed').length;
    final pending = (visibleEntries.length - completed - missed).clamp(
      0,
      visibleEntries.length,
    );
    final totalCheckIns = visibleEntries.fold<int>(
      0,
      (s, e) => s + e.feedbackCount,
    );
    final totalWords = visibleEntries.fold<int>(
      0,
      (s, e) =>
          s +
          e.feedbackText
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length,
    );
    final verified = visibleEntries.where((e) => e.aiVerified == true).length;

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
            child: Row(
              children: [
                StatBox(
                  icon: Icons.check_circle_rounded,
                  value: '$completed',
                  label: 'Completed',
                  color: const Color(0xFF4CAF50),
                ),
                const SizedBox(width: 10),
                StatBox(
                  icon: Icons.cancel_rounded,
                  value: '$missed',
                  label: 'Missed',
                  color: const Color(0xFFF44336),
                ),
                const SizedBox(width: 10),
                StatBox(
                  icon: Icons.chat_rounded,
                  value: '$totalCheckIns',
                  label: 'Check-ins',
                  color: accent,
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
                      ChartSlice(missed.toDouble(), const Color(0xFFF44336)),
                      ChartSlice(pending.toDouble(), const Color(0xFFFF9800)),
                    ],
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${visibleEntries.length}',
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
                        const SizedBox(height: 8),
                        LegendRow(
                          color: const Color(0xFFF44336),
                          label: 'Missed',
                          value: missed,
                        ),
                        const SizedBox(height: 8),
                        LegendRow(
                          color: const Color(0xFFFF9800),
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
            ],
          ),
          // ── daily entries list ────────────────────────────────────
          ...sorted.map(
            (e) => _FeedbackCard(
              key: ValueKey(e.hashCode.toString()),
              entry: e,
              accent: accent,
              mediaBucket: mediaBucket,
              isOwner: isOwner,
              onVisibilityToggled: onVisibilityToggled,
            ),
          ),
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

  const _FeedbackCard({
    super.key,
    required this.entry,
    required this.accent,
    required this.mediaBucket,
    required this.isOwner,
    this.onVisibilityToggled,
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
    'pending': Color(0xFFFF9800),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor =
        _statusColors[widget.entry.status] ?? const Color(0xFFFF9800);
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
          title: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text(
                      widget.entry.date != null
                          ? DateFormat(
                              'MMM dd, yyyy',
                            ).format(widget.entry.date!)
                          : 'Unknown date',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.isOwner) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          _isVisible
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          size: 16,
                          color: _isVisible
                              ? widget.accent
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                        ),
                        onPressed: () {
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
                            snackbarService.showInfo(
                              '$dateStr visibility set to ${_isVisible ? "Public" : "Private"}',
                            );
                          }
                        },
                        tooltip: _isVisible
                            ? 'Publicly visible'
                            : 'Hidden from public',
                      ),
                    ],
                  ],
                ),
              ),
              ChipTag(widget.entry.status.toUpperCase(), color: statusColor),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (widget.entry.dayOfWeek != null)
                  Text(
                    widget.entry.dayOfWeek!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      ),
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
                    color: const Color(0xFF7C4DFF),
                  ),
                _AiBadge(verified: widget.entry.aiVerified),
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
                  icon: Icons.bolt_rounded,
                  value: '${widget.entry.netPoints}',
                  label: 'Net Pts',
                  color: const Color(0xFF009688),
                ),
                const SizedBox(width: 8),
                StatBox(
                  icon: Icons.timer_rounded,
                  value: '${widget.entry.timeSpentHours.toStringAsFixed(1)}h',
                  label: 'Time',
                  color: const Color(0xFF3F51B5),
                ),
              ],
            ),
            if (widget.entry.rating > 0) ...[
              const SizedBox(height: 10),
              Row(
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
                  const SizedBox(width: 6),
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
            if (widget.entry.feedbackText.isNotEmpty) ...[
              const SizedBox(height: 10),
              _buildFormattedFeedbackText(context, widget.entry.feedbackText),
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
            const SizedBox(height: 8),
            Row(
              children: [
                if (widget.entry.submissionDelayMinutes != null)
                  ChipTag(
                    'Delay: ${widget.entry.submissionDelayMinutes}m',
                    color: widget.entry.isOnTime == true
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFFFF9800),
                  ),
              ],
            ),
            // ── Submission Quality tier banner ─────────────────────────────
            if ((widget.entry.submissionQuality ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              _QualityBanner(quality: widget.entry.submissionQuality!),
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

// ─────────────────────────────────────────────────────────────────────────────
// QUALITY BANNER  — shared inside FeedbackCard
// ─────────────────────────────────────────────────────────────────────────────

class _QualityBanner extends StatelessWidget {
  final String quality;
  const _QualityBanner({required this.quality});

  static _QM _meta(String q) {
    switch (q) {
      case 'exceptional':
        return _QM(
          'EXCEPTIONAL',
          '⚡',
          Icons.bolt_rounded,
          const Color(0xFFFFD700),
          'Outstanding performance! Top-tier submission.',
        );
      case 'excellent':
        return _QM(
          'EXCELLENT',
          '✦',
          Icons.auto_awesome_rounded,
          const Color(0xFF00C897),
          'Excellent work. Meets all quality benchmarks.',
        );
      case 'good':
        return _QM(
          'GOOD',
          '👍',
          Icons.thumb_up_rounded,
          const Color(0xFF4E9FFF),
          'Good quality submission. Keep it up!',
        );
      case 'fair':
        return _QM(
          'FAIR',
          '〰︎',
          Icons.remove_circle_outline_rounded,
          const Color(0xFFFFB347),
          'Fair quality — room for improvement.',
        );
      case 'poor':
        return _QM(
          'POOR',
          '⬇',
          Icons.arrow_downward_rounded,
          const Color(0xFFFF7043),
          'Poor quality. Try to add more detail next time.',
        );
      case 'insufficient':
        return _QM(
          'INSUFFICIENT',
          '✗',
          Icons.cancel_rounded,
          const Color(0xFFFF4E6A),
          'Submission did not meet minimum requirements.',
        );
      case 'verified:pass':
        return _QM(
          'AI VERIFIED ✓',
          '🛡',
          Icons.verified_rounded,
          const Color(0xFF00E5FF),
          'AI verification passed. Authenticity confirmed.',
        );
      case 'verified:fail':
        return _QM(
          'VERIFICATION FAILED',
          '🚫',
          Icons.gpp_bad_rounded,
          const Color(0xFFFF4E6A),
          'AI verification failed. Submission flagged.',
        );
      default:
        return _QM(
          q.toUpperCase(),
          '📋',
          Icons.info_outline_rounded,
          Colors.grey,
          '',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _meta(quality);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            m.color.withValues(alpha: 0.14),
            m.color.withValues(alpha: 0.04),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: m.color.withValues(alpha: 0.40), width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: m.color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(
                color: m.color.withValues(alpha: 0.50),
                width: 1.5,
              ),
            ),
            child: Center(child: Icon(m.icon, color: m.color, size: 17)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SUBMISSION QUALITY',
                  style: TextStyle(
                    color: m.color.withValues(alpha: 0.70),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(m.emoji, style: const TextStyle(fontSize: 14)),
                    const SizedBox(width: 5),
                    Text(
                      m.label,
                      style: TextStyle(
                        color: m.color,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                if (m.subtitle.isNotEmpty)
                  Text(
                    m.subtitle,
                    style: TextStyle(
                      color: Colors.grey.withValues(alpha: 0.80),
                      fontSize: 10,
                      height: 1.3,
                    ),
                  ),
              ],
            ),
          ),
          // Tier pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: m.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: m.color.withValues(alpha: 0.35)),
            ),
            child: Text(
              _tier(quality),
              style: TextStyle(
                color: m.color,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _tier(String q) {
    const map = {
      'exceptional': 'T6',
      'excellent': 'T5',
      'good': 'T4',
      'fair': 'T3',
      'poor': 'T2',
      'insufficient': 'T1',
      'verified:pass': 'AI✓',
      'verified:fail': 'AI✗',
    };
    return map[q] ?? '—';
  }
}

class _QM {
  final String label, emoji, subtitle;
  final IconData icon;
  final Color color;
  const _QM(this.label, this.emoji, this.icon, this.color, this.subtitle);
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
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
