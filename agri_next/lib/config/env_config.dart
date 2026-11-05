import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvConfig {
  EnvConfig._();

  static Future<void> load() async {
    try {
      if (!dotenv.isInitialized) {
        await dotenv.load(fileName: '.env');
      }
    } catch (_) {
      try {
        await dotenv.load(fileName: 'assets/.env');
      } catch (_) {}
    }
  }

  static String _get(String key, [String defaultValue = '']) {
    if (!dotenv.isInitialized) return defaultValue;
    final val = dotenv.env[key];
    if (val != null && val.trim().isNotEmpty) return val.trim();
    return defaultValue;
  }

  // Mandi API
  static String get mandiBaseUrl => _get('MANDI_API_BASE_URL', 'https://api.data.gov.in/resource');
  static String get mandiResourceId => _get('MANDI_RESOURCE_ID', '9ef84268-d588-465a-a308-a864a43d0070');
  static String get mandiApiKey => _get('MANDI_API_KEY');

  // Weather API
  static String get weatherBaseUrl => _get('OPENWEATHER_API_BASE_URL', 'https://api.openweathermap.org/data/2.5');
  static String get weatherApiKey => _get('OPENWEATHER_API_KEY');
  static double get defaultLat => double.tryParse(_get('DEFAULT_LAT', '28.7041')) ?? 28.7041;
  static double get defaultLon => double.tryParse(_get('DEFAULT_LON', '77.1025')) ?? 77.1025;

  // Supabase & PowerSync
  static String get supabaseUrl => _get('SUPABASE_URL');
  static String get supabaseAnonKey => _get('SUPABASE_ANON_KEY');
  static String get powerSyncUrl => _get('POWERSYNC_URL', supabaseUrl);

  // App Metadata
  static String get appName => _get('APP_NAME', 'AgriNext');
  static String get appEnv => _get('APP_ENV', 'development');
  static bool get isDev => appEnv == 'development';

  // ============================================================
  // AUTO-DISCOVERY: reads ALL keys for a provider from .env
  // ============================================================
  static List<Map<String, String>> getProviderKeyPool(String provider) {
    if (!dotenv.isInitialized) return [];
    final upperProvider = provider.toUpperCase();
    final results = <Map<String, String>>[];

    for (final entry in dotenv.env.entries) {
      final key = entry.key.toUpperCase();
      final value = entry.value.trim();
      if (value.isEmpty || value.length <= 8) continue;

      final providerMarker = '_${upperProvider}_';
      if (!key.contains(providerMarker)) continue;

      final markerIdx = key.indexOf(providerMarker);
      final account = key.substring(0, markerIdx);
      final role = key.substring(markerIdx + providerMarker.length);

      results.add({
        'name': entry.key,
        'key': value,
        'role': role.toLowerCase(),
        'account': account,
      });
    }

    results.sort((a, b) => a['name']!.compareTo(b['name']!));
    return results;
  }

  // GROQ
  static String get groqPrimary =>
      _firstNonEmpty(['007_GROQ_PRIMARY', 'NIMITRAJPUT80143_GROQ_PRIMARY', 'GROQ_API_KEY']);
  static String get groqFast =>
      _firstNonEmpty(['111_GROQ_FAST', 'GAVIER1438_GROQ_FAST']);
  static String get groqReasoning =>
      _firstNonEmpty(['011_GROQ_REASONING', 'NIMITRAJPUT22_GROQ_REASONING']);
  static String get groqBackup =>
      _firstNonEmpty(['TC_GROQ_BACKUP', 'NEWFORSOMETHING_GROQ_BACKUP']);
  static String get groqApiKey => groqPrimary;

  // GEMINI
  static String get geminiPrimary =>
      _firstNonEmpty(['007_GEMINI_PRIMARY', 'NIMITRAJPUT80143_GEMINI_PRIMARY', 'GEMINI_API_KEY']);
  static String get geminiVision =>
      _firstNonEmpty(['111_GEMINI_VISION', 'GAVIER1438_GEMINI_VISION']);
  static String get geminiFast =>
      _firstNonEmpty(['011_GEMINI_FAST', 'NIMITRAJPUT22_GEMINI_FAST']);
  static String get geminiBackup =>
      _firstNonEmpty(['TC_GEMINI_BACKUP', 'NEWFORSOMETHING_GEMINI_BACKUP']);
  static String get geminiApiKey => geminiPrimary;

  // OPENAI
  static String get openaiPrimary =>
      _firstNonEmpty(['007_OPENAI_PRIMARY', 'NIMITRAJPUT80143_OPENAI_PRIMARY', 'OPENAI_API_KEY']);
  static String get openaiJudge =>
      _firstNonEmpty(['111_OPENAI_JUDGE', 'GAVIER1438_OPENAI_JUDGE']);
  static String get openaiMedia =>
      _firstNonEmpty(['011_OPENAI_MEDIA', 'NIMITRAJPUT22_OPENAI_MEDIA']);
  static String get openaiBackup =>
      _firstNonEmpty(['TC_OPENAI_BACKUP', 'NEWFORSOMETHING_OPENAI_BACKUP']);
  static String get openaiApiKey => openaiPrimary;

  // DEEPSEEK
  static String get deepseekPrimary => _firstNonEmpty([
    '007_DEEPSEEK_PRIMARY',
    'NIMITRAJPUT80143_DEEPSEEK_PRIMARY',
    'DEEPSEEK_API_KEY',
  ]);
  static String get deepseekReasoning => _firstNonEmpty([
    '111_DEEPSEEK_REASONING',
    'GAVIER1438_DEEPSEEK_REASONING',
  ]);
  static String get deepseekFast =>
      _firstNonEmpty(['011_DEEPSEEK_FAST', 'NIMITRAJPUT22_DEEPSEEK_FAST']);
  static String get deepseekBackup =>
      _firstNonEmpty(['TC_DEEPSEEK_BACKUP', 'NEWFORSOMETHING_DEEPSEEK_BACKUP']);
  static String get deepseekApiKey => deepseekPrimary;

  // MISTRAL
  static String get mistralPrimary => _firstNonEmpty(['007_MISTRAL_PRIMARY', 'MISTRAL_API_KEY']);
  static String get mistralApiKey => mistralPrimary;

  static String _firstNonEmpty(List<String> keys) {
    for (final k in keys) {
      final v = _get(k);
      if (v.isNotEmpty) return v;
    }
    return '';
  }
}
