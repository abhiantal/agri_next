// lib/features/personal/task_model/week_task/widgets/grid_task_card.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/media_utility/media_display.dart';
import '../../../../../../widgets/metric_indicators.dart';
import '../../../../../media_utility/universal_media_service.dart';
import '../models/week_task_model.dart';
import 'weekly_task_options_menu.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';

class GridTaskCard extends StatelessWidget {
  final WeekTaskModel task;
  final Category? category;
  final DateTime? date;
  final DailyFeedback? dailyProgress;

  const GridTaskCard({
    super.key,
    required this.task,
    this.category,
    this.date,
    this.dailyProgress,
  });

  List<Color> _getDailyProgressGradient(int progress, bool isDark) {
    if (progress >= 100) {
      // Emerald Green
      return isDark
          ? const [Color(0xFF0ba360), Color(0xFF3cba92)]
          : const [Color(0xFF00b09b), Color(0xFF96c93d)];
    } else if (progress >= 75) {
      // Vibrant Cyan
      return isDark
          ? const [Color(0xFF005C97), Color(0xFF363795)]
          : const [Color(0xFF4FACFE), Color(0xFF00F2FE)];
    } else if (progress >= 40) {
      // Deep Sunset/Pink
      return isDark
          ? const [Color(0xFFb224ef), Color(0xFF7579ff)]
          : const [Color(0xFFF77062), Color(0xFFFE5196)];
    } else if (progress > 0) {
      // Bright Orange/Amber
      return isDark
          ? const [Color(0xFFf12711), Color(0xFFf5af19)]
          : const [Color(0xFFF7971E), Color(0xFFFFD200)];
    } else {
      // Elegant Slate
      return isDark
          ? const [Color(0xFF141E30), Color(0xFF243B55)]
          : const [Color(0xFF8d99ae), Color(0xFFedf2f4)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    DailyFeedback? effectiveProgress = dailyProgress;
    if (effectiveProgress == null && date != null) {
      final dateStr =
          "${date!.year.toString().padLeft(4, '0')}-${date!.month.toString().padLeft(2, '0')}-${date!.day.toString().padLeft(2, '0')}";
      effectiveProgress = task.feedback?.dailyProgressList?.dailyFeedbacks
          ?.where((df) => df.scheduledDate?.startsWith(dateStr) == true)
          .firstOrNull;
    }

    final progress = effectiveProgress?.metrics ?? DailyMetrics.empty;
    final progressVal = progress.progress ?? 0;

    final hasMedia =
        task.aboutTask?.mediaUrl != null &&
        task.aboutTask!.mediaUrl!.isNotEmpty;

    final bgColors = _getDailyProgressGradient(progressVal, isDark);
    final textColor = (progressVal == 0 && !isDark)
        ? Colors.black87
        : Colors.white;

    final String displayPriority = task.indicators?.priority ?? 'medium';
    final bool hasFeedback =
        (effectiveProgress?.feedbackCount ?? 0) >= 1 ||
        (effectiveProgress?.feedbacks.isNotEmpty ?? false);
    final bool isPastEndTime = date != null && task.isDayPastEndTime(date!);
    final bool isBetweenStartAndEnd =
        date != null && task.isWithinDailyWindow(date!);

    final String displayStatus = isBetweenStartAndEnd
        ? 'inProgress'
        : (isPastEndTime
              ? (hasFeedback ? 'completed' : 'missed')
              : (hasFeedback
                    ? 'completed'
                    : ((progress.status != null && progress.status!.isNotEmpty)
                          ? progress.status!
                          : 'pending')));

    return InkWell(
      onTap: () {
        HapticFeedback.mediumImpact();
        _showOptionsMenu(context);
      },
      onLongPress: () {
        HapticFeedback.heavyImpact();
        _showOptionsMenu(context);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgColors,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: bgColors.last.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Row 1: Media/Icon and Metrics
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (hasMedia)
                      _buildCompactMedia()
                    else
                      _buildCompactIcon(textColor),

                    // Row 2: Title and Rating
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.aboutTask?.taskName ?? 'Weekly Task',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                              height: 1.15,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          // Chips for Category, Points, Penalties
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              if (task.categoryType != null &&
                                  task.categoryType!.isNotEmpty)
                                _buildChip(
                                  task.categoryType!.toUpperCase(),
                                  Icons.label_rounded,
                                  textColor.withValues(alpha: 0.1),
                                  textColor,
                                ),
                              if (task.location != null &&
                                  task.location!.isNotEmpty)
                                _buildChip(
                                  '${task.location!.name} (±${task.location!.radiusMeters.toInt()}m)',
                                  Icons.location_on_rounded,
                                  textColor.withValues(alpha: 0.18),
                                  textColor,
                                ),
                              if (progress.netPoints != null &&
                                  progress.netPoints != 0)
                                _buildChip(
                                  '${progress.netPoints! > 0 ? '+' : ''}${progress.netPoints}',
                                  Icons.insights_rounded,
                                  progress.netPoints! > 0
                                      ? Colors.green.withValues(alpha: 0.8)
                                      : Colors.redAccent.withValues(alpha: 0.9),
                                  Colors.white,
                                )
                              else ...[
                                if ((progress.pointsEarned ?? 0) > 0)
                                  _buildChip(
                                    '+${progress.pointsEarned}',
                                    Icons.stars_rounded,
                                    Colors.black.withValues(alpha: 0.25),
                                    textColor,
                                  ),
                                if ((progress.penaltyPoints ?? 0) > 0)
                                  _buildChip(
                                    '-${progress.penaltyPoints}',
                                    Icons.warning_rounded,
                                    Colors.redAccent.withValues(alpha: 0.9),
                                    Colors.white,
                                  ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 4),

                // Row 2: Title and Rating
                Row(
                  children: [
                    Flexible(
                      child: TaskMetricIndicatorRow(
                        wrapInScroll: true,
                        indicators: [
                          TaskMetricIndicator(
                            type: TaskMetricType.status,
                            value: displayStatus,
                            size: 14,
                            showLabel: false,
                          ),

                          TaskMetricIndicator(
                            type: TaskMetricType.priority,
                            value: displayPriority,
                            size: 14,
                            showLabel: false,
                          ),
                          TaskMetricIndicator(
                            type: TaskMetricType.rating,
                            value: progress.rating,
                            size: 14,
                            showLabel: false,
                          ),
                          TaskMetricIndicator(
                            type: TaskMetricType.feedbackCount,
                            value: effectiveProgress?.feedbackCount ?? 0,
                            size: 14,
                            showLabel: false,
                          ),
                        ],
                        spacing: 8.0,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 4),

                // Row 3: Progress percentage and Reward
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$progressVal%',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // Row 4: Thick elegant Progress Bar
                CustomProgressIndicator(
                  progress: progressVal / 100,
                  progressBarName: '',
                  progressColor: textColor,
                  backgroundColor: textColor.withValues(alpha: 0.15),
                  baseHeight: 5,
                  progressLabelDisplay: ProgressLabelDisplay.none,
                  borderRadius: 6,
                  padding: EdgeInsets.zero,
                  margin: EdgeInsets.zero,
                ),
              ],
            );

            if (!constraints.hasBoundedHeight) return content;
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: content,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildChip(
    String label,
    IconData icon,
    Color bgColor,
    Color textColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: textColor.withValues(alpha: 0.15),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: textColor, size: 10),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 9,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showOptionsMenu(BuildContext context) {
    WeeklyTaskOptionsMenu.show(
      context: context,
      task: task,
      selectedDate: date,
    );
  }

  Widget _buildCompactMedia() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 38,
        height: 38,
        color: Colors.white.withValues(alpha: 0.15),
        child: EnhancedMediaDisplay(
          mediaFiles: [
            EnhancedMediaFile.fromUrl(
              id: 'grid_task_media_${task.id}',
              url: task.aboutTask!.mediaUrl!,
            ),
          ],
          config: MediaDisplayConfig(
            layoutMode: MediaLayoutMode.single,
            mediaBucket: MediaBucket.weeklyTaskMedia,
            allowFullScreen: true,
            showFileName: false,
            showFileSize: false,
            showDate: false,
            allowDelete: false,
            imageFit: BoxFit.cover,
            borderRadius: 12,
            enableAnimations: false,
            showDetails: false,
          ),
        ),
      ),
    );
  }

  Widget _buildCompactIcon(Color tintColor) {
    final icon = category?.icon ?? '📋';
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: tintColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tintColor.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(child: _buildIconContent(icon, tintColor)),
    );
  }

  Widget _buildIconContent(String icon, Color tintColor) {
    if (icon.length <= 4 && _isEmoji(icon)) {
      return Text(icon, style: const TextStyle(fontSize: 20));
    }
    return Icon(Icons.calendar_view_week_rounded, color: tintColor, size: 20);
  }

  bool _isEmoji(String text) {
    if (text.isEmpty) return false;
    final runes = text.runes.toList();
    return runes.any(
      (rune) =>
          (rune >= 0x1F300 && rune <= 0x1F9FF) ||
          (rune >= 0x2600 && rune <= 0x26FF) ||
          (rune >= 0x2700 && rune <= 0x27BF),
    );
  }
}
