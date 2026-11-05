import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../localization/services/app_localizations.dart';
import '../../../localization/providers/language_provider.dart';
import '../../../localization/screens/language_selection_screen.dart';
import '../../../widgets/futuristic_loading_indicator.dart';
import '../providers/weather_provider.dart';
import '../widgets/agri_advisory_card.dart';
import '../widgets/daily_forecast_list.dart';
import '../widgets/hourly_weather_strip.dart';
import '../widgets/weather_hero_card.dart';
import '../widgets/weather_metrics_grid.dart';

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WeatherProvider>().loadWeather();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<WeatherProvider>();
    final weather = provider.currentWeather;
    final advisory = provider.advisory;
    final currentLang = context.watch<LanguageProvider>().currentLanguage;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.wb_sunny_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 8),
            Text(
              context.tr('weather_app_title'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          // Language Switcher Chip
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: InkWell(
              onTap: () => LanguageSelectionScreen.show(context),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(currentLang.flagEmoji, style: const TextStyle(fontSize: 14)),
                    const SizedBox(width: 4),
                    Text(
                      currentLang.code.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Region Selector Dropdown
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: provider.selectedCity,
                dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                items: provider.availableCities.map((city) {
                  return DropdownMenuItem(
                    value: city,
                    child: Text(
                      city,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (newCity) {
                  if (newCity != null) provider.changeCity(newCity);
                },
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsivePageShell(
          child: provider.isLoading && weather == null
              ? const Center(child: FuturisticLoadingIndicator(radius: 20))
              : provider.errorMessage != null && weather == null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: AppTheme.dangerAlert, size: 40),
                          const SizedBox(height: 10),
                          Text(provider.errorMessage ?? context.tr('weather_load_error')),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () => provider.loadWeather(refresh: true),
                            child: Text(context.tr('retry')),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => provider.loadWeather(refresh: true),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (weather != null) ...[
                              WeatherHeroCard(
                                weather: weather,
                                onRefresh: () => provider.loadWeather(refresh: true),
                              ),
                              const SizedBox(height: 14),
                            ],

                            if (advisory != null) ...[
                              AgriAdvisoryCard(advisory: advisory),
                              const SizedBox(height: 14),
                            ],

                            HourlyWeatherStrip(hourly: provider.hourlyForecast),
                            const SizedBox(height: 18),

                            DailyForecastList(daily: provider.dailyForecast),
                            const SizedBox(height: 18),

                            if (weather != null) ...[
                              WeatherMetricsGrid(weather: weather),
                              const SizedBox(height: 24),
                            ],
                          ],
                        ),
                      ),
                    ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.agroMitra),
        backgroundColor: AppTheme.primaryGreen,
        icon: const Icon(Icons.psychology_rounded, color: Colors.white),
        label: Text(
          context.tr('weather_ask_advisory'),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
