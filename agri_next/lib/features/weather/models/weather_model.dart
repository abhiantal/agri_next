enum SpraySafetyStatus { safe, caution, unsafe }

class CurrentWeatherModel {
  final String city;
  final String state;
  final double temp;
  final double feelsLike;
  final double minTemp;
  final double maxTemp;
  final String condition;
  final String iconCode;
  final int humidity;
  final double windSpeedKmh;
  final String windDirection;
  final int precipitationChance;
  final double uvIndex;
  final int aqi;
  final int pressureHpa;
  final DateTime updatedAt;

  const CurrentWeatherModel({
    required this.city,
    required this.state,
    required this.temp,
    required this.feelsLike,
    required this.minTemp,
    required this.maxTemp,
    required this.condition,
    required this.iconCode,
    required this.humidity,
    required this.windSpeedKmh,
    required this.windDirection,
    required this.precipitationChance,
    required this.uvIndex,
    required this.aqi,
    required this.pressureHpa,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'city': city,
      'state': state,
      'temp': temp,
      'feels_like': feelsLike,
      'min_temp': minTemp,
      'max_temp': maxTemp,
      'condition': condition,
      'icon_code': iconCode,
      'humidity': humidity,
      'wind_speed_kmh': windSpeedKmh,
      'wind_direction': windDirection,
      'precipitation_chance': precipitationChance,
      'uv_index': uvIndex,
      'aqi': aqi,
      'pressure_hpa': pressureHpa,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory CurrentWeatherModel.fromMap(Map<String, dynamic> map) {
    return CurrentWeatherModel(
      city: map['city']?.toString() ?? 'Ludhiana',
      state: map['state']?.toString() ?? 'Punjab',
      temp: (map['temp'] as num?)?.toDouble() ?? 28.0,
      feelsLike: (map['feels_like'] as num?)?.toDouble() ?? 29.0,
      minTemp: (map['min_temp'] as num?)?.toDouble() ?? 22.0,
      maxTemp: (map['max_temp'] as num?)?.toDouble() ?? 33.0,
      condition: map['condition']?.toString() ?? 'Clear Sky',
      iconCode: map['icon_code']?.toString() ?? '01d',
      humidity: (map['humidity'] as num?)?.toInt() ?? 55,
      windSpeedKmh: (map['wind_speed_kmh'] as num?)?.toDouble() ?? 8.5,
      windDirection: map['wind_direction']?.toString() ?? 'NW',
      precipitationChance: (map['precipitation_chance'] as num?)?.toInt() ?? 10,
      uvIndex: (map['uv_index'] as num?)?.toDouble() ?? 6.0,
      aqi: (map['aqi'] as num?)?.toInt() ?? 85,
      pressureHpa: (map['pressure_hpa'] as num?)?.toInt() ?? 1012,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class DailyForecastModel {
  final DateTime date;
  final String dayName;
  final double minTemp;
  final double maxTemp;
  final String condition;
  final String iconCode;
  final int rainChance;
  final int humidity;
  final double windSpeedKmh;
  final SpraySafetyStatus spraySafety;
  final String agriculturalAdvice;

  const DailyForecastModel({
    required this.date,
    required this.dayName,
    required this.minTemp,
    required this.maxTemp,
    required this.condition,
    required this.iconCode,
    required this.rainChance,
    required this.humidity,
    required this.windSpeedKmh,
    required this.spraySafety,
    required this.agriculturalAdvice,
  });
}

class HourlyForecastModel {
  final String time;
  final double temp;
  final String condition;
  final int rainChance;
  final int humidity;

  const HourlyForecastModel({
    required this.time,
    required this.temp,
    required this.condition,
    required this.rainChance,
    required this.humidity,
  });
}

class AgriWeatherAdvisoryModel {
  final String sprayAdvice;
  final SpraySafetyStatus sprayStatus;
  final String irrigationAdvice;
  final bool irrigationRecommended;
  final String pestDiseaseRisk;
  final String heatwaveFrostAlert;

  const AgriWeatherAdvisoryModel({
    required this.sprayAdvice,
    required this.sprayStatus,
    required this.irrigationAdvice,
    required this.irrigationRecommended,
    required this.pestDiseaseRisk,
    required this.heatwaveFrostAlert,
  });
}
