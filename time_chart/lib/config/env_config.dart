import 'package:flutter_dotenv/flutter_dotenv.dart';

// ============================================================
// EnvConfig — Time Chart Environment Configuration
// ============================================================
// Zero-API Architecture:
// All user AI operations run locally via PowerSync SQLite & MemPalace.
// Cloud AI keys (Groq, OpenAI, Gemini, DeepSeek, Mistral) are eliminated.
// ============================================================

class EnvConfig {
  static Future<void>? _loadFuture;

  static Future<void> load() {
    if (dotenv.isInitialized) return Future.value();
    return _loadFuture ??= _doLoad();
  }

  static Future<void> _doLoad() async {
    try {
      await dotenv.load(fileName: '.env');
    } catch (_) {
      try {
        await dotenv.load(fileName: 'assets/.env');
      } catch (_) {
        // Fallback: If neither exists, dotenv remains uninitialized and getters return defaults
      }
    }
  }

  static String _get(String key) {
    if (!dotenv.isInitialized) return '';
    final val = dotenv.env[key];
    if (val != null && val.trim().isNotEmpty) return val.trim();
    return '';
  }

  // ============================================================
  // Infrastructure
  // ============================================================
  static String get supabaseUrl => _get('SUPABASE_URL');
  static String get supabaseAnonKey => _get('SUPABASE_ANON_KEY');
  static String get powerSyncUrl => _get('POWERSYNC_URL');
  static String get firebaseProjectId => _get('FIREBASE_PROJECT_ID');

  static String get appName =>
      _get('APP_NAME').isNotEmpty ? _get('APP_NAME') : 'TimeChart';
  static String get apiBaseUrl => _get('API_BASE_URL');

  // ============================================================
  // Payment Gateway (Razorpay Client Key)
  // ============================================================
  static String get razorpayKeyId => _get('RAZORPAY_KEY_ID');

  // ============================================================
  // 🏰 Local-First AI & MemPalace Settings (Zero Cloud API)
  // ============================================================
  static bool get localAiEnabled =>
      _get('LOCAL_AI_ENABLED').toLowerCase() != 'false';
  static bool get mempalaceEnabled =>
      _get('MEMPALACE_ENABLED').toLowerCase() != 'false';

  // Optional High-Speed Inference Keys (Groq / Gemini / OpenAI) & Ollama
  static String get groqApiKey => _get('GROQ_API_KEY');
  static String get geminiApiKey => _get('GEMINI_API_KEY');
  static String get openAiApiKey => _get('OPENAI_API_KEY');
  static String get ollamaBaseUrl => _get('OLLAMA_BASE_URL');
  static String get ollamaModel => _get('OLLAMA_MODEL');
  static String get ollamaVisionModel => _get('OLLAMA_VISION_MODEL');


  // ============================================================
  // Validation
  // ============================================================
  static bool get isValid =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      powerSyncUrl.isNotEmpty;
}
