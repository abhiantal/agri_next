import 'package:flutter/material.dart';
import '../models/crop_monitoring_model.dart';
import '../utils/crop_monitoring_constants.dart';

class VitalMetricsRow extends StatelessWidget {
  final MonitoredCropModel crop;

  const VitalMetricsRow({super.key, required this.crop});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        _buildMetricItem(
          context,
          isDark: isDark,
          title: 'Moisture',
          value: '${crop.soilMoisturePercent.toStringAsFixed(0)}%',
          status: crop.soilMoisturePercent < 55
              ? 'Low'
              : (crop.soilMoisturePercent > 75 ? 'Wet' : 'Ideal'),
          icon: Icons.water_drop_rounded,
          color: CropMonitoringConstants.cyanGlow,
        ),
        const SizedBox(width: 8),
        _buildMetricItem(
          context,
          isDark: isDark,
          title: 'NDVI Index',
          value: crop.ndviScore.toStringAsFixed(2),
          status: crop.ndviScore > 0.75 ? 'Dense' : 'Average',
          icon: Icons.satellite_alt_rounded,
          color: CropMonitoringConstants.neonEmerald,
        ),
        const SizedBox(width: 8),
        _buildMetricItem(
          context,
          isDark: isDark,
          title: 'Nitrogen (N)',
          value: crop.nitrogenLevel.toUpperCase(),
          status: 'Soil Test',
          icon: Icons.biotech_rounded,
          color: CropMonitoringConstants.vitalAmber,
        ),
        const SizedBox(width: 8),
        _buildMetricItem(
          context,
          isDark: isDark,
          title: 'Pest Risk',
          value: crop.pestRisk.toUpperCase(),
          status: 'AI Scan',
          icon: Icons.shield_rounded,
          color: crop.pestRisk == 'high'
              ? CropMonitoringConstants.alertRed
              : (crop.pestRisk == 'medium'
                  ? CropMonitoringConstants.vitalAmber
                  : CropMonitoringConstants.neonEmerald),
        ),
      ],
    );
  }

  Widget _buildMetricItem(
    BuildContext context, {
    required bool isDark,
    required String title,
    required String value,
    required String status,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.25 : 0.18),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: isDark ? 0.08 : 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 15, color: color),
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 1),
            Text(
              title,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
