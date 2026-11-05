import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/crop_monitoring_model.dart';
import '../providers/crop_monitoring_provider.dart';
import '../utils/crop_monitoring_constants.dart';
import '../widgets/add_activity_dialog.dart';
import '../widgets/growth_stage_stepper.dart';
import '../widgets/vital_metrics_row.dart';

class MonitoredCropDetailScreen extends StatelessWidget {
  final MonitoredCropModel crop;

  const MonitoredCropDetailScreen({super.key, required this.crop});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<CropMonitoringProvider>();
    final currentCrop = provider.allCrops.where((c) => c.id == crop.id).firstOrNull ?? crop;
    final logs = provider.activityLogs;
    final alerts = provider.alerts;

    return Scaffold(
      backgroundColor: isDark ? CropMonitoringConstants.deepBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              currentCrop.fieldName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            Text(
              '${currentCrop.cropName} • ${currentCrop.variety}',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? CropMonitoringConstants.neonEmerald : const Color(0xFF047857),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_task_rounded),
            tooltip: 'Log Activity',
            onPressed: () => AddActivityDialog.show(context, cropId: currentCrop.id),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero Field Overview Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: CropMonitoringConstants.fieldHeroGradient,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF064E3B).withValues(alpha: 0.4),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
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
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.eco_rounded, color: Colors.white, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentCrop.cropName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${currentCrop.areaAcres} Acres • Sown ${currentCrop.sowingDate.toString().split(' ')[0]}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white30),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${currentCrop.healthScore}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const Text(
                              'VITALITY',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white24, height: 1),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildHeroStat('Days After Sowing', '${currentCrop.daysAfterSowing} DAS'),
                      _buildHeroStat('Days to Harvest', '${currentCrop.daysUntilHarvest} Days'),
                      _buildHeroStat('Expected Harvest', currentCrop.expectedHarvestDate.toString().split(' ')[0]),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Growth Cycle Stepper
            GrowthStageStepper(
              crop: currentCrop,
              onStageSelected: (stage) async {
                final stages = CropMonitoringConstants.standardStages;
                final idx = stages.indexOf(stage);
                final progress = idx >= 0 ? (idx + 1) / stages.length : 0.5;
                await provider.updateCropStage(
                  cropId: currentCrop.id,
                  newStage: stage,
                  newProgress: progress,
                );
              },
            ),
            const SizedBox(height: 16),

            // Field Sensors & Precision Vitals
            const Text(
              'Field Sensor Vitals & Telemetry',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            VitalMetricsRow(crop: currentCrop),
            const SizedBox(height: 16),

            // Recommended Action & Advisory
            if (currentCrop.nextAction.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: CropMonitoringConstants.vitalAmber.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: CropMonitoringConstants.vitalAmber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.lightbulb_rounded,
                        color: CropMonitoringConstants.vitalAmber,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'AI Agronomist Next Action (सलाह)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: CropMonitoringConstants.vitalAmber,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            currentCrop.nextAction,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white70 : Colors.black87,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),

            // Crop Health Alerts
            if (alerts.isNotEmpty) ...[
              const Text(
                'Crop Stress & Protection Alerts',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...alerts.map((al) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: al.severity == 'critical'
                            ? CropMonitoringConstants.alertRed
                            : (al.severity == 'warning'
                                ? CropMonitoringConstants.vitalAmber
                                : CropMonitoringConstants.sensorBlue)
                            .withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          al.severity == 'critical'
                              ? Icons.error_outline_rounded
                              : Icons.warning_amber_rounded,
                          color: al.severity == 'critical'
                              ? CropMonitoringConstants.alertRed
                              : CropMonitoringConstants.vitalAmber,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                al.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                al.message,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white60 : Colors.black54,
                                ),
                              ),
                              if (al.recommendation.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Recommendation: ${al.recommendation}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? CropMonitoringConstants.neonEmerald
                                        : const Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  )),
              const SizedBox(height: 16),
            ],

            // Activity Log Timeline Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Field Operation Journal (गतिविधियां)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  onPressed: () => AddActivityDialog.show(context, cropId: currentCrop.id),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add Entry'),
                ),
              ],
            ),
            const SizedBox(height: 6),

            if (logs.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? CropMonitoringConstants.borderGlow : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.history_rounded, size: 36, color: Colors.grey),
                    const SizedBox(height: 8),
                    const Text('No field activities logged yet'),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () => AddActivityDialog.show(context, cropId: currentCrop.id),
                      icon: const Icon(Icons.add_task_rounded, size: 16),
                      label: const Text('Record First Operation'),
                    ),
                  ],
                ),
              )
            else
              ...logs.map((log) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? CropMonitoringConstants.borderGlow : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: CropMonitoringConstants.getActivityColor(log.activityType)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            CropMonitoringConstants.getActivityIcon(log.activityType),
                            color: CropMonitoringConstants.getActivityColor(log.activityType),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      log.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    log.activityDate.toString().split(' ')[0],
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? Colors.white54 : Colors.black45,
                                    ),
                                  ),
                                ],
                              ),
                              if (log.description.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  log.description,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark ? Colors.white70 : Colors.black87,
                                  ),
                                ),
                              ],
                              if (log.costIncurred > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Cost: ₹${log.costIncurred.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: CropMonitoringConstants.neonEmerald,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  )),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroStat(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 10.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
