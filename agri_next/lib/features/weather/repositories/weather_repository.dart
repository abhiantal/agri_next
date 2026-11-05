import 'package:shared_preferences/shared_preferences.dart';
import '../models/weather_model.dart';
import '../services/weather_api_service.dart';
import '../services/agri_weather_advisory_service.dart';

class WeatherRepository {
  static final WeatherRepository _instance = WeatherRepository._internal();
  factory WeatherRepository() => _instance;
  WeatherRepository._internal();

  final WeatherApiService _api = WeatherApiService();
  final AgriWeatherAdvisoryService _advisoryService = AgriWeatherAdvisoryService();
  static const String _savedCityKey = 'agri_next_selected_weather_city';

  CurrentWeatherModel? _cachedWeather;
  String _currentCity = 'Ludhiana';

  Future<String> getSavedCity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentCity = prefs.getString(_savedCityKey) ?? 'Ludhiana';
    } catch (_) {}
    return _currentCity;
  }

  Future<void> saveCity(String city) async {
    _currentCity = city;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedCityKey, city);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> getWeatherData({String? city, bool forceRefresh = false}) async {
    final targetCity = city ?? await getSavedCity();

    if (_cachedWeather != null && !forceRefresh && _cachedWeather!.city == targetCity) {
      final advisory = _advisoryService.generateAdvisory(_cachedWeather!);
      final hourly = _api.generateHourlyForecast(_cachedWeather!);
      final daily = _api.generate5DayForecast(_cachedWeather!);
      return {
        'current': _cachedWeather!,
        'advisory': advisory,
        'hourly': hourly,
        'daily': daily,
      };
    }

    final current = await _api.fetchCurrentWeather(targetCity);
    _cachedWeather = current;
    await saveCity(targetCity);

    final advisory = _advisoryService.generateAdvisory(current);
    final hourly = _api.generateHourlyForecast(current);
    final daily = _api.generate5DayForecast(current);

    return {
      'current': current,
      'advisory': advisory,
      'hourly': hourly,
      'daily': daily,
    };
  }

  List<String> get availableCities => _api.supportedCities;
}
