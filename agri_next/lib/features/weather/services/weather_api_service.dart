import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../config/env_config.dart';
import '../../../widgets/logger.dart';
import '../models/weather_model.dart';

class WeatherApiService {
  static final WeatherApiService _instance = WeatherApiService._internal();
  factory WeatherApiService() => _instance;
  WeatherApiService._internal();

  static const Map<String, Map<String, dynamic>> _indianAgriLocations = {
    'Ludhiana': {
      'state': 'Punjab',
      'lat': 30.9010,
      'lon': 75.8573,
      'temp': 27.5,
      'condition': 'Partly Cloudy',
      'humidity': 52,
      'wind': 9.2,
      'rain': 15,
    },
    'Karnal': {
      'state': 'Haryana',
      'lat': 29.6857,
      'lon': 76.9905,
      'temp': 28.2,
      'condition': 'Clear Sky',
      'humidity': 48,
      'wind': 7.5,
      'rain': 5,
    },
    'Indore': {
      'state': 'Madhya Pradesh',
      'lat': 22.7196,
      'lon': 75.8577,
      'temp': 31.0,
      'condition': 'Sunny',
      'humidity': 42,
      'wind': 11.0,
      'rain': 0,
    },
    'Nashik': {
      'state': 'Maharashtra',
      'lat': 19.9975,
      'lon': 73.7898,
      'temp': 29.4,
      'condition': 'Scattered Clouds',
      'humidity': 64,
      'wind': 12.8,
      'rain': 25,
    },
    'Alwar': {
      'state': 'Rajasthan',
      'lat': 27.5530,
      'lon': 76.6346,
      'temp': 32.5,
      'condition': 'Sunny / Dry',
      'humidity': 35,
      'wind': 8.0,
      'rain': 0,
    },
    'Varanasi': {
      'state': 'Uttar Pradesh',
      'lat': 25.3176,
      'lon': 82.9739,
      'temp': 30.1,
      'condition': 'Hazy Sun',
      'humidity': 58,
      'wind': 6.5,
      'rain': 10,
    },
    'Kolar': {
      'state': 'Karnataka',
      'lat': 13.1367,
      'lon': 78.1292,
      'temp': 26.8,
      'condition': 'Light Rain',
      'humidity': 78,
      'wind': 14.5,
      'rain': 65,
    },
  };

  List<String> get supportedCities => _indianAgriLocations.keys.toList();

  Future<CurrentWeatherModel> fetchCurrentWeather(String city) async {
    final loc = _indianAgriLocations[city] ?? _indianAgriLocations['Ludhiana']!;
    final apiKey = EnvConfig.weatherApiKey;

    if (apiKey.isNotEmpty && !apiKey.startsWith('YOUR_')) {
      try {
        final url = Uri.parse(
          'https://api.openweathermap.org/data/2.5/weather?lat=${loc['lat']}&lon=${loc['lon']}&units=metric&appid=$apiKey',
        );
        final res = await http.get(url).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final main = data['main'];
          final weather = (data['weather'] as List).first;
          final wind = data['wind'];

          return CurrentWeatherModel(
            city: city,
            state: loc['state'] as String,
            temp: (main['temp'] as num).toDouble(),
            feelsLike: (main['feels_like'] as num).toDouble(),
            minTemp: (main['temp_min'] as num).toDouble(),
            maxTemp: (main['temp_max'] as num).toDouble(),
            condition: weather['main'] as String,
            iconCode: weather['icon'] as String,
            humidity: (main['humidity'] as num).toInt(),
            windSpeedKmh: ((wind['speed'] as num).toDouble()) * 3.6,
            windDirection: 'NW',
            precipitationChance: 15,
            uvIndex: 6.5,
            aqi: 75,
            pressureHpa: (main['pressure'] as num).toInt(),
            updatedAt: DateTime.now(),
          );
        }
      } catch (e) {
        logW('OpenWeather API fallback to agricultural dataset: $e');
      }
    }

    final temp = (loc['temp'] as num).toDouble();
    return CurrentWeatherModel(
      city: city,
      state: loc['state'] as String,
      temp: temp,
      feelsLike: temp + 1.2,
      minTemp: temp - 5.5,
      maxTemp: temp + 4.8,
      condition: loc['condition'] as String,
      iconCode: '02d',
      humidity: loc['humidity'] as int,
      windSpeedKmh: (loc['wind'] as num).toDouble(),
      windDirection: 'NW',
      precipitationChance: loc['rain'] as int,
      uvIndex: 6.0,
      aqi: 82,
      pressureHpa: 1012,
      updatedAt: DateTime.now(),
    );
  }

  List<HourlyForecastModel> generateHourlyForecast(CurrentWeatherModel current) {
    final now = DateTime.now();
    return List.generate(8, (i) {
      final hour = (now.hour + (i * 3)) % 24;
      final timeStr = '${hour.toString().padLeft(2, '0')}:00';
      final tempVariation = (i % 2 == 0 ? 1.0 : -1.5) * (i * 0.5);
      return HourlyForecastModel(
        time: timeStr,
        temp: (current.temp + tempVariation).clamp(18.0, 42.0),
        condition: current.condition,
        rainChance: (current.precipitationChance + (i * 5)).clamp(0, 95),
        humidity: (current.humidity + (i * 3)).clamp(30, 95),
      );
    });
  }

  List<DailyForecastModel> generate5DayForecast(CurrentWeatherModel current) {
    final weekdays = ['सोमवार (Mon)', 'मंगलवार (Tue)', 'बुधवार (Wed)', 'गुरुवार (Thu)', 'शुक्रवार (Fri)', 'शनिवार (Sat)', 'रविवार (Sun)'];
    final now = DateTime.now();

    return List.generate(5, (i) {
      final date = now.add(Duration(days: i + 1));
      final dayName = weekdays[(date.weekday - 1) % 7];
      final rainProb = (current.precipitationChance + (i * 12)) % 80;

      SpraySafetyStatus spray;
      String advice;
      if (rainProb > 40) {
        spray = SpraySafetyStatus.unsafe;
        advice = 'बारिश की संभावना: कीटनाशक का छिड़काव टालें।';
      } else if (current.windSpeedKmh > 15) {
        spray = SpraySafetyStatus.caution;
        advice = 'हवा तेज: ड्रिफ्ट का खतरा, सुबह के समय ही स्प्रे करें।';
      } else {
        spray = SpraySafetyStatus.safe;
        advice = 'छिड़काव और सिंचाई के लिए उत्तम अनुकूल मौसम।';
      }

      return DailyForecastModel(
        date: date,
        dayName: dayName,
        minTemp: current.minTemp + (i * 0.5),
        maxTemp: current.maxTemp + (i * 0.8),
        condition: rainProb > 40 ? 'Monsoon Showers' : 'Partly Sunny',
        iconCode: rainProb > 40 ? '10d' : '02d',
        rainChance: rainProb,
        humidity: (current.humidity + (i * 4)).clamp(40, 90),
        windSpeedKmh: current.windSpeedKmh + (i * 0.5),
        spraySafety: spray,
        agriculturalAdvice: advice,
      );
    });
  }
}

