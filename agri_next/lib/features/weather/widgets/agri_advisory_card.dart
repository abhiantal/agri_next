import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../localization/services/app_localizations.dart';
import '../models/weather_model.dart';

class AgriAdvisoryCard extends StatelessWidget {
  final AgriWeatherAdvisoryModel advisory;

  const AgriAdvisoryCard({super.key, required this.advisory});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final sprayAdviceText = _getSprayAdvice(context, advisory);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFBBF7D0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology_rounded, color: AppTheme.primaryGreen, size: 22),
              const SizedBox(width: 8),
              Text(
                context.tr('weather_advisory_title'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _buildItem(
            icon: Icons.sanitizer_rounded,
            title: context.tr('weather_spray_title'),
            content: sprayAdviceText,
            color: _getSprayColor(advisory.sprayStatus),
            isDark: isDark,
          ),

          const SizedBox(height: 10),

          _buildItem(
            icon: Icons.shower_rounded,
            title: context.tr('weather_irrigation_title'),
            content: advisory.irrigationAdvice,
            color: AppTheme.skyAzure,
            isDark: isDark,
          ),

          const SizedBox(height: 10),

          _buildItem(
            icon: Icons.bug_report_rounded,
            title: context.tr('weather_pest_title'),
            content: advisory.pestDiseaseRisk,
            color: AppTheme.sunAmber,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  String _getSprayAdvice(BuildContext context, AgriWeatherAdvisoryModel adv) {
    if (adv.sprayAdvice.isNotEmpty && adv.sprayAdvice.length > 5) {
      return adv.sprayAdvice;
    }
    switch (adv.sprayStatus) {
      case SpraySafetyStatus.safe:
        return context.tr('spray_safe');
      case SpraySafetyStatus.caution:
        return context.tr('spray_caution');
      case SpraySafetyStatus.unsafe:
        return context.tr('spray_unsafe');
    }
  }

  Widget _buildItem({
    required IconData icon,
    required String title,
    required String content,
    required Color color,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                content,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _getSprayColor(SpraySafetyStatus status) {
    switch (status) {
      case SpraySafetyStatus.safe:
        return AppTheme.primaryGreen;
      case SpraySafetyStatus.caution:
        return AppTheme.harvestGold;
      case SpraySafetyStatus.unsafe:
        return AppTheme.dangerAlert;
    }
  }
}
