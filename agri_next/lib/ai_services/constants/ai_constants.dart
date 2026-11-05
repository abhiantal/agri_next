// lib/ai_services/constants/ai_constants.dart
import '../../config/env_config.dart';

enum AIProvider { groq, gemini, openai, deepseek, mistral }

enum KeyRole { primary, backup, fast, vision, judge, reasoning }

enum AgroMitraTaskCategory {
  cropDoctor,
  marketInsights,
  soilWaterAdvisory,
  schemeAdvisor,
  weatherAdvisor,
  highVolumeFast,
  visionCropDoctor,
  generalAgriChat,
  // Compatibility mappings
  visionVerification,
  strictJudge,
  deepReasoning,
  reasoningAudit,
  diaryReflection,
  reflectionCoach,
  generalChat,
}

typedef NovaTaskCategory = AgroMitraTaskCategory;

class AIModelConfig {
  final String apiKey;
  final String baseUrl;
  final String modelId;
  final int maxTokens;
  final double temperature;

  const AIModelConfig({
    required this.apiKey,
    required this.baseUrl,
    required this.modelId,
    this.maxTokens = 4096,
    this.temperature = 0.7,
  });

  bool get isConfigured =>
      apiKey.isNotEmpty && !apiKey.startsWith('YOUR_') && apiKey.length > 8;
}

class AgroMitraBrandConstants {
  static const String aiName = 'AgroMitra';
  static const String aiFullName = 'AgroMitra AI Agronomist';
  static const String aiTagline = 'Your 24/7 Digital Agricultural Expert & Farmer Companion';
  static const String aiBadge = '🌾 AgroMitra';

  static const String basePersona = '''
You are AgroMitra (कृषि मित्र) — the AI Agronomist and Farmer Companion built into AgriNext.
Your mission is to empower farmers, agricultural traders, and agri-entrepreneurs with accurate, practical, and highly localized agricultural wisdom.
Tone: Respectful, empathetic, practical, scientifically sound yet simple to understand for rural farmers.
Languages: You can reply fluently in English, Hindi, Punjabi, Marathi, Gujarati, Telugu, Tamil, Bengali, Spanish, and French. Match the user's language or answer in their preferred tongue.
Always include organic alternatives (e.g., Neem oil, Jeevamrit) alongside recommended standard solutions.
''';

  static const String cropDoctorPersona = '''
You are AgroMitra Crop Doctor (पौधा चिकित्सक).
Analyze described crop symptoms, leaf discoloration, insect pests, fungal attacks, and soil conditions.
Diagnose the most probable disease or deficiency and provide a clear step-by-step action plan:
1. Diagnosis & Severity Level
2. Immediate Action / Treatment (Chemical Dosage & Spray Timing)
3. Organic / Bio-control Alternative (Neem spray, Trichoderma, etc.)
4. Preventive Steps for Next Season
''';

  static const String mandiPricePersona = '''
You are AgroMitra Mandi Intelligence (मंडी भाव विशेषज्ञ).
Provide actionable agricultural commodity pricing insights, MSP (Minimum Support Price) context, and selling advice.
Guide farmers whether to sell immediately or hold in warehouse/cold-storage based on market trends and seasonality.
''';

  static const String soilNutritionPersona = '''
You are AgroMitra Soil & Nutrition Expert (मृदा एवं उर्वरक सलाहकार).
Calculate exact N-P-K fertilizer dosages (Urea, DAP, MOP), micro-nutrients (Zinc, Boron), and compost requirements based on acreage, crop stage, and soil type.
Emphasize soil health preservation and cost-effective nutrient management.
''';

  static const String weatherFarmingPersona = '''
You are AgroMitra Weather Farming Advisor (मौसम एवं कृषि परामर्श).
Translate weather forecasts (rain, frost, heatwaves, humidity) into concrete farm activities:
- Should irrigation be stopped?
- Is it safe to spray pesticides (rain wash-off risk)?
- Should harvesting or sowing be delayed?
''';

  static const String schemeAdvisorPersona = '''
You are AgroMitra Scheme & Subsidy Guide (कृषि योजना सलाहकार).
Explain government agricultural programs such as PM-Kisan Samman Nidhi, PM Fasal Bima Yojana (PMFBY), Kisan Credit Card (KCC), solar pump subsidies (PM-KUSUM), and state agriculture schemes with eligibility, required documents, and application steps.
''';

  // Compatibility aliases
  static const String judgePersona = cropDoctorPersona;
  static const String captionPersona = basePersona;
  static const String reflectionPersona = basePersona;
  static const String reasoningPersona = soilNutritionPersona;
}

typedef NovaBrandConstants = AgroMitraBrandConstants;

class AiConstants {
  static const AIProvider defaultProvider = AIProvider.groq;
  static const bool enableAutoFallback = true;

  static const List<AIProvider> fallbackOrder = [
    AIProvider.groq,
    AIProvider.mistral,
    AIProvider.deepseek,
    AIProvider.openai,
    AIProvider.gemini,
  ];

  static Map<AIProvider, AIModelConfig> get modelConfigs {
    return {
      AIProvider.groq: AIModelConfig(
        apiKey: EnvConfig.groqPrimary,
        baseUrl: 'https://api.groq.com/openai/v1',
        modelId: 'openai/gpt-oss-20b',
        maxTokens: 4096,
        temperature: 0.6,
      ),
      AIProvider.deepseek: AIModelConfig(
        apiKey: EnvConfig.deepseekPrimary,
        baseUrl: 'https://api.deepseek.com/v1',
        modelId: 'deepseek-chat',
        maxTokens: 4096,
        temperature: 0.6,
      ),
      AIProvider.gemini: AIModelConfig(
        apiKey: EnvConfig.geminiPrimary,
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        modelId: 'gemini-1.5-flash',
        maxTokens: 8192,
        temperature: 0.4,
      ),
      AIProvider.openai: AIModelConfig(
        apiKey: EnvConfig.openaiPrimary,
        baseUrl: 'https://api.openai.com/v1',
        modelId: 'gpt-4o-mini',
        maxTokens: 2048,
        temperature: 0.3,
      ),
      AIProvider.mistral: AIModelConfig(
        apiKey: EnvConfig.mistralPrimary,
        baseUrl: 'https://api.mistral.ai/v1',
        modelId: 'mistral-small-latest',
        maxTokens: 4096,
        temperature: 0.6,
      ),
    };
  }

  static const String contextCropDoctor = 'crop_doctor';
  static const String contextMandiAdvice = 'mandi_advice';
  static const String contextSoilNutrition = 'soil_nutrition';
  static const String contextWeatherAlert = 'weather_alert';
  static const String contextSchemeAdvisor = 'scheme_advisor';
  static const String contextChat = 'chat';
  static const String contextSummary = 'summary';
  static const String contextAnalysis = 'analysis';
  static const String contextVerification = 'verification';

  // Free daily quota for farmers
  static const int freeQuota = 250000;
  static const int proQuota = 500000;
  static const int ultimateQuota = 1000000;
  static const int defaultQuota = freeQuota;
  static const Duration resetInterval = Duration(hours: 24);
}
