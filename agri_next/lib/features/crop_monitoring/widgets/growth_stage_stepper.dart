import 'package:flutter/material.dart';
import '../models/crop_monitoring_model.dart';
import '../utils/crop_monitoring_constants.dart';

class GrowthStageStepper extends StatelessWidget {
  final MonitoredCropModel crop;
  final ValueChanged<String>? onStageSelected;

  const GrowthStageStepper({
    super.key,
    required this.crop,
    this.onStageSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stages = CropMonitoringConstants.standardStages;
    final currentStage = crop.currentStage;
    final currentIndex = stages.indexWhere((s) => s.toLowerCase() == currentStage.toLowerCase());
    final activeIndex = currentIndex >= 0 ? currentIndex : 2;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? CropMonitoringConstants.borderGlow
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: CropMonitoringConstants.neonEmerald
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.timeline_rounded,
                      color: CropMonitoringConstants.neonEmerald,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Growth Cycle & Stage',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: CropMonitoringConstants.cyanGlow
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${crop.daysAfterSowing} DAS • ${(crop.stageProgress * 100).toInt()}% Done',
                  style: const TextStyle(
                    color: CropMonitoringConstants.cyanGlow,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Futuristic Linear Progress Bar with Stage Nodes
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: crop.stageProgress.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: isDark
                  ? const Color(0xFF1E2D44)
                  : const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(
                CropMonitoringConstants.neonEmerald,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Stages Carousel/Horizontal Stepper
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(stages.length, (idx) {
                final isPassed = idx < activeIndex;
                final isCurrent = idx == activeIndex;
                final stageName = stages[idx];

                return InkWell(
                  onTap: onStageSelected != null
                      ? () => onStageSelected!(stageName)
                      : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? CropMonitoringConstants.neonEmerald
                              .withValues(alpha: 0.18)
                          : (isPassed
                              ? (isDark
                                  ? const Color(0xFF182334)
                                  : const Color(0xFFF1F5F9))
                              : Colors.transparent),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isCurrent
                          ? CropMonitoringConstants.neonEmerald
                          : (isPassed
                              ? (isDark
                                  ? CropMonitoringConstants.borderGlow
                                  : const Color(0xFFCBD5E1))
                              : Colors.transparent),
                        width: isCurrent ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPassed
                              ? Icons.check_circle_rounded
                              : (isCurrent
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded),
                          size: 14,
                          color: isCurrent
                              ? CropMonitoringConstants.neonEmerald
                              : (isPassed
                                  ? const Color(0xFF10B981)
                                  : (isDark ? Colors.white38 : Colors.black38)),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          stageName,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isCurrent
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isCurrent
                                ? (isDark
                                    ? CropMonitoringConstants.neonEmerald
                                    : const Color(0xFF047857))
                                : (isDark
                                    ? Colors.white70
                                    : const Color(0xFF475569)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}
