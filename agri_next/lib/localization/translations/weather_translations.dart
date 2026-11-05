class WeatherTranslations {
  WeatherTranslations._();

  static const Map<String, String> en = {
    // Weather Screen Headers
    'weather_app_title': 'Weather & Crop Advisory',
    'weather_forecast': 'Weather & Crop Advisory',
    'weather_subtitle': 'Real-time Radar & Spray Telemetry',
    'weather_select_city': 'Select Region',
    'weather_ask_advisory': 'Ask Weather Advisory',
    'weather_loading': 'Fetching satellite weather radar...',
    'weather_load_error': 'Unable to load weather telemetry',

    // Hero Metrics
    'weather_feels_like': 'Feels like: {temp}°C',
    'weather_min_max': 'Min: {min}°C — Max: {max}°C',
    'weather_rain_chance': 'Rain: {rain}%',

    // Detailed Microclimate Grid
    'weather_metrics_title': 'Agricultural Microclimate Metrics',
    'weather_humidity': 'Humidity (Moisture)',
    'weather_wind': 'Wind Speed',
    'weather_uv': 'UV Index',
    'weather_pressure': 'Atmospheric Pressure',

    // Forecasts
    'weather_hourly_title': 'Next 24-Hour Forecast',
    'weather_daily_title': '5-Day Weather & Agronomy Forecast',

    // AgroMitra Advisory
    'weather_advisory_title': 'AgroMitra Weather Advisory',
    'weather_spray_title': 'Fertilizer & Pesticide Spraying:',
    'weather_irrigation_title': 'Field Irrigation (Watering):',
    'weather_pest_title': 'Disease & Pest Risk:',
    'spray_safe': 'Safe for Spraying: Winds are optimal, low drift risk.',
    'spray_caution': 'Caution: High humidity or wind detected. Exercise care.',
    'spray_unsafe': 'Unsafe: Rain expected soon or high wind speeds. Do not spray.',

    // Conditions
    'condition_sunny': 'Sunny',
    'condition_clear': 'Clear Sky',
    'condition_partly_cloudy': 'Partly Cloudy',
    'condition_cloudy': 'Cloudy',
    'condition_overcast': 'Overcast',
    'condition_rainy': 'Rainy',
    'condition_thunderstorm': 'Thunderstorm',
    'condition_drizzle': 'Light Drizzle',
    'condition_foggy': 'Foggy / Hazy',
    'condition_windy': 'Breezy / Windy',
  };

  static const Map<String, String> hi = {
    // Weather Screen Headers
    'weather_app_title': 'मौसम व कृषि सलाह',
    'weather_forecast': 'मौसम व फसल सलाह',
    'weather_subtitle': 'सटीक उपग्रह रडार व छिड़काव परामर्श',
    'weather_select_city': 'क्षेत्र चुनें',
    'weather_ask_advisory': 'मौसम सलाह पूछें',
    'weather_loading': 'मौसम उपग्रह रडार डेटा लोड हो रहा है...',
    'weather_load_error': 'मौसम डेटा लोड करने में असमर्थ',

    // Hero Metrics
    'weather_feels_like': 'महसूस: {temp}°C',
    'weather_min_max': 'न्यूनतम: {min}°C — अधिकतम: {max}°C',
    'weather_rain_chance': 'वर्षा: {rain}%',

    // Detailed Microclimate Grid
    'weather_metrics_title': 'विस्तृत कृषि मौसम पैरामीटर्स',
    'weather_humidity': 'आर्द्रता (नमी)',
    'weather_wind': 'हवा की गति',
    'weather_uv': 'यूवी (UV) इंडेक्स',
    'weather_pressure': 'वायुमंडलीय दबाव',

    // Forecasts
    'weather_hourly_title': 'अगले 24 घंटों का पूर्वानुमान',
    'weather_daily_title': '5-दिवसीय मौसम व कृषि पूर्वानुमान',

    // AgroMitra Advisory
    'weather_advisory_title': 'एग्रोमित्र कृषि मौसम सलाह',
    'weather_spray_title': 'कीटनाशक व खाद छिड़काव:',
    'weather_irrigation_title': 'खेत सिंचाई (पानी लगाना):',
    'weather_pest_title': 'रोग व कीट जोखिम:',
    'spray_safe': 'छिड़काव के लिए सुरक्षित: हवा सामान्य है, दवा उड़ने का जोखिम कम है।',
    'spray_caution': 'सावधानी बरतें: उच्च नमी या मध्यम हवा दर्ज की गई है।',
    'spray_unsafe': 'असुरक्षित: जल्द बारिश की संभावना या तेज हवाएं। अभी छिड़काव न करें।',

    // Conditions
    'condition_sunny': 'धूप',
    'condition_clear': 'साफ आसमान',
    'condition_partly_cloudy': 'आंशिक बादल',
    'condition_cloudy': 'बादल छाए रहेंगे',
    'condition_overcast': 'घने बादल',
    'condition_rainy': 'बारिश',
    'condition_thunderstorm': 'गरज के साथ बौछारें',
    'condition_drizzle': 'हल्की बूंदाबांदी',
    'condition_foggy': 'कोहरा / धुंध',
    'condition_windy': 'तेज हवाएं',
  };
}
