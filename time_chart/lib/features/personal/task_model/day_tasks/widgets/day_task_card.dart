// lib/features/day_task/message_bubbles/day_task_card.dart

import 'package:flutter/material.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../../../../../media_utility/media_display.dart';
import '../../../../../../widgets/metric_indicators.dart';
import '../models/day_task_model.dart';
import 'task_options_menu.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../shared_widgets/location/location_service.dart';

class DayTaskCard extends StatelessWidget {
  final DayTaskModel task;
  final bool isExpanded;
  final VoidCallback onToggle;

  const DayTaskCard({
    super.key,
    required this.task,
    required this.isExpanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isCompleted = task.calculateStatus() == 'completed';

    final isDark = theme.brightness == Brightness.dark;
    final cardGradient = task.getCardGradient(isDarkMode: isDark);
    final cardTextColor = CardColorHelper.getGradientTextColor(cardGradient);
    final chipBg = CardColorHelper.getGradientChipBgColor(cardGradient);
    final chipBorder = CardColorHelper.getGradientChipBorderColor(cardGradient);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ✅ TOP PART - Gradient Background
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: cardGradient,
                    ),
                    borderRadius: isExpanded
                        ? const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(16),
                          )
                        : BorderRadius.circular(16),
                    border: Border.all(
                      color: isCompleted
                          ? cardTextColor.withValues(alpha: 0.5)
                          : cardTextColor.withValues(alpha: 0.25),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ✅ Task Title Row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  task.aboutTask.taskName,
                                  style: GoogleFonts.outfit(
                                    textStyle: textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 22,
                                      height: 1.2,
                                      color: cardTextColor,
                                      decoration: isCompleted
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (task.categoryType.isNotEmpty ||
                                    task.subTypes.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (task.categoryType.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: chipBg,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: chipBorder,
                                            ),
                                          ),
                                          child: Text(
                                            task.categoryType,
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                                  color: cardTextColor,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                      if (task.subTypes.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: chipBg,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: chipBorder,
                                            ),
                                          ),
                                          child: Text(
                                            task.subTypes,
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                                  color: cardTextColor,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (task.location != null &&
                                      task.location!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: () {
                                        LocationService()
                                            .openTurnByTurnNavigation(
                                              latitude: task.location!.latitude,
                                              longitude:
                                                  task.location!.longitude,
                                              placeName: task.location!.name,
                                            );
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: chipBg,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(color: chipBorder),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.location_on_rounded,
                                              size: 13,
                                              color: cardTextColor,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                '${task.location!.name} (±${task.location!.radiusMeters.toInt()}m)',
                                                style: textTheme.labelSmall
                                                    ?.copyWith(
                                                      color: cardTextColor,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Row(
                            children: [
                              const SizedBox(width: 8),
                              Material(
                                color: chipBg,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTapDown: (details) => showTaskOptionsMenu(
                                    context,
                                    task,
                                    position: details.globalPosition,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Icon(
                                      Icons.more_vert_rounded,
                                      color: cardTextColor,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: TaskMetricIndicatorRow(
                              wrapInScroll: true,
                              indicators: [
                                TaskMetricIndicator(
                                  type: TaskMetricType.priority,
                                  value: task.indicators.priority,
                                  size: 28,
                                  animate: false,
                                  adaptToTheme: false,
                                ),
                                TaskMetricIndicator(
                                  type: TaskMetricType.status,
                                  value: task.calculateStatus(),
                                  size: 28,
                                  animate: false,
                                  adaptToTheme: false,
                                ),
                                TaskMetricIndicator(
                                  type: TaskMetricType.overdue,
                                  value: task.calculateStatus() == 'overdue',
                                  size: 28,
                                  animate: false,
                                  adaptToTheme: false,
                                ),
                                TaskMetricIndicator(
                                  type: TaskMetricType.rating,
                                  value: task.metadata.rating,
                                  size: 28,
                                  animate: true,
                                  adaptToTheme: false,
                                ),
                                TaskMetricIndicator(
                                  type: TaskMetricType.feedbackCount,
                                  value: task.feedbackCount,
                                  size: 28,
                                  animate: false,
                                  adaptToTheme: false,
                                ),
                                TaskMetricIndicator(
                                  type: TaskMetricType.shared,
                                  value: task.shareInfo.isShared,
                                  size: 28,
                                  animate: false,
                                  adaptToTheme: false,
                                ),
                                TaskMetricIndicator(
                                  type: TaskMetricType.posted,
                                  value: task.socialInfo.isPosted,
                                  size: 28,
                                  animate: false,
                                  adaptToTheme: false,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // ✅ BOTTOM PART - Expanded Content
                if (isExpanded) ...[
                  Container(
                    height: 3,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.6),
                          Colors.white.withValues(alpha: 0.3),
                          Colors.white.withValues(alpha: 0.6),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(16),
                      ),
                      border: Border.all(
                        color: colorScheme.outlineVariant,
                        width: 2,
                      ),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (task.feedbackCount == 0) ...[
                          _buildSectionTitle(
                            context,
                            icon: Icons.feedback_outlined,
                            title: 'No feedback yet',
                            useThemeColor: true,
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.hourglass_bottom_rounded,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Add media updates every 20 minutes. Final text at end time.',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onPrimaryContainer,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (task.feedbackCount > 0) ...[
                          _buildSectionTitle(
                            context,
                            icon: Icons.comment_rounded,
                            title: 'Feedback (${task.feedbackCount})',
                            useThemeColor: true,
                          ),
                          const SizedBox(height: 12),
                          ..._buildAggregatedFeedback(context, task),
                          const SizedBox(height: 16),
                        ],
                        // ── Submission Quality ─────────────────────────────────
                        if ((task.metadata.submissionQuality ?? '')
                            .isNotEmpty) ...[
                          QualityTierBanner(
                            quality: task.metadata.submissionQuality!,
                          ),
                          const SizedBox(height: 12),
                        ],
                        // ── Penalty row ─────────────────────────────────────
                        if (task.metadata.penaltyPoints > 0) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: colorScheme.error.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: colorScheme.error,
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '−${task.metadata.penaltyPoints} pts penalty applied',
                                    style: TextStyle(
                                      color: colorScheme.error,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HELPER WIDGETS
  // ============================================================

  Widget _buildSectionTitle(
    BuildContext context, {
    required IconData icon,
    required String title,
    bool useThemeColor = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    final iconColor = useThemeColor ? colorScheme.primary : Colors.white;
    final textColor = useThemeColor ? colorScheme.onSurface : Colors.white;
    final bgColor = useThemeColor
        ? colorScheme.primaryContainer
        : Colors.white.withValues(alpha: 0.2);

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildAggregatedFeedback(
    BuildContext context,
    DayTaskModel task,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    final widgets = <Widget>[];

    if (task.feedback.hasText) {
      widgets.add(
        _buildFormattedFeedbackText(context, task.feedback.feedbackText),
      );
    }

    final allMedia = <EnhancedMediaFile>[];
    for (int i = 0; i < task.feedback.mediaItems.length; i++) {
      for (var url in task.feedback.mediaItems[i].mediaUrls) {
        allMedia.add(
          EnhancedMediaFile.fromUrl(
            id: 'feedback_media_${i}_${url.hashCode}',
            url: url,
          ),
        );
      }
    }

    if (allMedia.isNotEmpty) {
      final gridColumns = allMedia.length == 1
          ? 1
          : allMedia.length == 2
          ? 2
          : 3;

      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.2),
            ),
          ),
          child: EnhancedMediaDisplay(
            mediaFiles: allMedia,
            config: MediaDisplayConfig(
              layoutMode: MediaLayoutMode.grid,
              gridColumns: gridColumns,
              mediaBucket: MediaBucket.dailyTaskMedia,
              allowDelete: false,
              allowFullScreen: true,
              showFileName: false,
              showFileSize: false,
              showDate: false,
              spacing: 8,
              borderRadius: 10,
              imageFit: BoxFit.cover,
            ),
          ),
        ),
      );
    }

    return widgets;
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
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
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
