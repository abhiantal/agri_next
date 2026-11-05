// lib/ai_services/constants/ai_constants.dart
// ZERO-API ARCHITECTURE CONSTANTS FOR TIME CHART (NOVA)

enum AIProvider { localOffline, mempalace, novaOnline }

enum KeyRole { primary, backup, fast, vision, judge, reasoning }

enum NovaTaskCategory {
  highVolumeFast,
  visionVerification,
  strictJudge,
  deepReasoning,
  reasoningAudit,
  diaryReflection,
  reflectionCoach,
  generalChat,
}

class AIModelConfig {
  final String modelId;
  final String baseUrl;
  final int maxTokens;
  final double temperature;

  const AIModelConfig({
    required this.modelId,
    required this.baseUrl,
    this.maxTokens = 4096,
    this.temperature = 0.6,
  });

  bool get isConfigured => true;
}

class NovaBrandConstants {
  static const String aiName = 'NOVA';
  static const String aiFullName = 'NOVA Local Intelligence';
  static const String aiTagline = 'Neural Omniscient Virtual Assistant';
  static const String aiBadge = '✨ NOVA';

  static const String basePersona = '''
You are NOVA — the state-of-the-art Neural Omniscient Virtual Assistant built into time chart.
Your mission is to empower users with relentless focus, peak productivity, and disciplined habit mastery.
Tone: Fresh, sharp, empowering, empathetic, highly intelligent, and direct.
Provide actionable, high-impact value in every response based strictly on local verified data.
''';

  static const String captionPersona = '''
You are NOVA. Generate punchy, inspiring, and engaging social captions (under 120 chars) that celebrate user discipline, consistency, and progress.
''';

  static const String judgePersona = '''
You are NOVA Judge — an objective, strict, and fair verification intelligence. 
Analyze submitted work, text descriptions, and media proof with precision. Reward genuine effort, detect fake or low-effort submissions, and compute accurate scores.
''';

  static const String reflectionPersona = '''
You are NOVA Reflection Coach. Formulate deeply insightful, psychologically grounding questions that foster self-awareness, emotional resilience, and personal growth.
''';

  static const String reasoningPersona = '''
You are NOVA Strategic Architect. Build detailed, realistic, multi-week execution roadmaps and audit progress trends with rigorous clarity.
''';
}

class AiConstants {
  // ============================================================
  // Production Default: Fast Online Cloud AI Engine
  // ============================================================
  static const AIProvider defaultProvider = AIProvider.novaOnline;

  // Fallback order: Fast Online -> MemPalace Memory -> Local Heuristic
  static const List<AIProvider> fallbackOrder = [
    AIProvider.novaOnline,
    AIProvider.mempalace,
    AIProvider.localOffline,
  ];

  // ============================================================
  // 🔔 Model configurations (Zero API keys needed)
  // ============================================================
  static Map<AIProvider, AIModelConfig> get modelConfigs => {
    AIProvider.novaOnline: const AIModelConfig(
      modelId: 'nova-neural-online',
      baseUrl: 'https://text.pollinations.ai',
      maxTokens: 4096,
      temperature: 0.7,
    ),
    AIProvider.mempalace: const AIModelConfig(
      modelId: 'mempalace-verbatim-engine',
      baseUrl: 'local',
      maxTokens: 4096,
      temperature: 0.1,
    ),
    AIProvider.localOffline: const AIModelConfig(
      modelId: 'nova-local-engine',
      baseUrl: 'local',
      maxTokens: 4096,
      temperature: 0.2,
    ),
  };

  // ============================================================
  // 🧩 Context types
  // ============================================================
  static const String contextChat = 'chat';
  static const String contextSummary = 'summary';
  static const String contextAnalysis = 'analysis';
  static const String contextGeneration = 'generation';
  static const String contextFeedback = 'feedback';
  static const String contextVerification = 'verification';
  static const String contextMemory = 'memory';

  // ============================================================
  // 🎟️ Token limits per 24h day
  // ============================================================
  static const int freeQuota = 10000;
  static const int proQuota = 50000;
  static const int ultimateQuota = 150000;
  static const int creatorVipQuota = 500000;

  static const int defaultQuota = freeQuota;
  static const int premiumQuota = ultimateQuota;
  static const Duration resetInterval = Duration(hours: 24);
}
