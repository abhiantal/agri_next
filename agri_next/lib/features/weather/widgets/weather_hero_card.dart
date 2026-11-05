import 'package:flutter/material.dart';
import '../../../core/theme/app_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/card_color_helper.dart';
import '../../../localization/services/app_localizations.dart';
import '../models/weather_model.dart';

class WeatherHeroCard extends StatelessWidget {
  final CurrentWeatherModel weather;
  final VoidCallback? onRefresh;

  const WeatherHeroCard({
    super.key,
    required this.weather,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardStyle = CardColorHelper.forWeather(
      condition: weather.condition,
      isDark: isDark,
    );

    final localizedCondition = context.loc.translateCondition(weather.condition);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: cardStyle.toDecoration(borderRadius: AppLayout.radiusXl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on_rounded, color: AppTheme.harvestGold, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    '${weather.city}, ${weather.state}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 20),
                onPressed: onRefresh,
                tooltip: context.tr('refresh'),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${weather.temp.round()}°',
                        style: TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.w900,
                          color: cardStyle.accentColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'C',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: cardStyle.subtextColor,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    context.tr('weather_feels_like', {'temp': '${weather.feelsLike.round()}'}),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: cardStyle.subtextColor,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Icon(
                    _getWeatherIcon(weather.condition),
                    size: 46,
                    color: cardStyle.accentColor,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    localizedCondition,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.tr('weather_min_max', {
                    'min': '${weather.minTemp.round()}',
                    'max': '${weather.maxTemp.round()}',
                  }),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cardStyle.subtextColor,
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.water_drop_rounded, size: 14, color: AppTheme.skyAzure),
                    const SizedBox(width: 4),
                    Text(
                      context.tr('weather_rain_chance', {'rain': '${weather.precipitationChance}'}),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.skyAzure,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _getWeatherIcon(String condition) {
    final lower = condition.toLowerCase();
    if (lower.contains('sun') || lower.contains('clear')) return Icons.wb_sunny_rounded;
    if (lower.contains('rain') || lower.contains('shower')) return Icons.water_drop_rounded;
    if (lower.contains('thunder')) return Icons.thunderstorm_rounded;
    if (lower.contains('cloud')) return Icons.cloud_rounded;
    return Icons.wb_cloudy_rounded;
  }
}
