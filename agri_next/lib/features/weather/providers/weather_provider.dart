import 'package:flutter/foundation.dart';
import '../models/weather_model.dart';
import '../repositories/weather_repository.dart';

class WeatherProvider extends ChangeNotifier {
  final WeatherRepository _repo = WeatherRepository();

  CurrentWeatherModel? _currentWeather;
  AgriWeatherAdvisoryModel? _advisory;
  List<HourlyForecastModel> _hourlyForecast = [];
  List<DailyForecastModel> _dailyForecast = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _selectedCity = 'Ludhiana';

  CurrentWeatherModel? get currentWeather => _currentWeather;
  AgriWeatherAdvisoryModel? get advisory => _advisory;
  List<HourlyForecastModel> get hourlyForecast => _hourlyForecast;
  List<DailyForecastModel> get dailyForecast => _dailyForecast;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get selectedCity => _selectedCity;
  List<String> get availableCities => _repo.availableCities;

  Future<void> loadWeather({bool refresh = false}) async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final saved = await _repo.getSavedCity();
      _selectedCity = saved;
      final data = await _repo.getWeatherData(city: _selectedCity, forceRefresh: refresh);

      _currentWeather = data['current'] as CurrentWeatherModel;
      _advisory = data['advisory'] as AgriWeatherAdvisoryModel;
      _hourlyForecast = (data['hourly'] as List).cast<HourlyForecastModel>();
      _dailyForecast = (data['daily'] as List).cast<DailyForecastModel>();
    } catch (e) {
      _errorMessage = 'मौसम डेटा लोड करने में असमर्थ: ';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> changeCity(String city) async {
    if (_selectedCity == city && _currentWeather != null) return;
    _selectedCity = city;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = await _repo.getWeatherData(city: city, forceRefresh: true);
      _currentWeather = data['current'] as CurrentWeatherModel;
      _advisory = data['advisory'] as AgriWeatherAdvisoryModel;
      _hourlyForecast = (data['hourly'] as List).cast<HourlyForecastModel>();
      _dailyForecast = (data['daily'] as List).cast<DailyForecastModel>();
    } catch (e) {
      _errorMessage = 'मौसम डेटा बदलने में त्रुटि: ';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
