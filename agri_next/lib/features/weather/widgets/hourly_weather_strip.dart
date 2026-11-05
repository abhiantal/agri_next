import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../localization/services/app_localizations.dart';
import '../models/weather_model.dart';

class HourlyWeatherStrip extends StatelessWidget {
  final List<HourlyForecastModel> hourly;

  const HourlyWeatherStrip({super.key, required this.hourly});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (hourly.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('weather_hourly_title'),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 100,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: hourly.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final h = hourly[index];
              return Container(
                width: 70,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      h.time,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                    Icon(
                      h.rainChance > 40 ? Icons.water_drop_rounded : Icons.wb_sunny_rounded,
                      size: 20,
                      color: h.rainChance > 40 ? AppTheme.skyAzure : AppTheme.harvestGold,
                    ),
                    Text(
                      '${h.temp.round()}°C',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${h.rainChance}%',
                      style: const TextStyle(fontSize: 10, color: AppTheme.skyAzure, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
