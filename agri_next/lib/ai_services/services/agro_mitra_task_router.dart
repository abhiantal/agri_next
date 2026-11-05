// lib/ai_services/services/nova_task_router.dart
import 'package:agri_next/widgets/logger.dart';
import '../constants/ai_constants.dart';
import 'agro_mitra_key_pool_manager.dart';

class AgroMitraTaskRouteTarget {
  final AIProvider provider;
  final KeyRole preferredRole;
  final String modelId;
  final double defaultTemperature;
  final int defaultMaxTokens;

  const AgroMitraTaskRouteTarget({
    required this.provider,
    required this.preferredRole,
    required this.modelId,
    this.defaultTemperature = 0.7,
    this.defaultMaxTokens = 2048,
  });
}

class AgroMitraTaskRouter {
  static final AgroMitraTaskRouter _instance = AgroMitraTaskRouter._internal();
  factory AgroMitraTaskRouter() => _instance;
  AgroMitraTaskRouter._internal();

  final _keyPool = AgroMitraKeyPoolManager();

  /// Defines primary and fallback targets for each specialized task category
  static const Map<AgroMitraTaskCategory, List<AgroMitraTaskRouteTarget>>
  _routingTable = {
    // âš¡ HIGH-VOLUME FAST (Day task captions, quick suggestions, UI helpers)
    AgroMitraTaskCategory.highVolumeFast: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.fast,
        modelId: 'openai/gpt-oss-20b',
        defaultTemperature: 0.7,
        defaultMaxTokens: 256,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.6,
        defaultMaxTokens: 256,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.mistral,
        preferredRole: KeyRole.fast,
        modelId: 'mistral-small-latest',
        defaultTemperature: 0.7,
        defaultMaxTokens: 256,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.primary,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.6,
        defaultMaxTokens: 256,
      ),
    ],

    // ðŸ‘€ VISION & MULTIMODAL VERIFICATION (Photo / Video Evidence)
    AgroMitraTaskCategory.visionCropDoctor: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.vision,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.3,
        defaultMaxTokens: 1024,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.openai,
        preferredRole: KeyRole.vision,
        modelId: 'gpt-4o',
        defaultTemperature: 0.2,
        defaultMaxTokens: 1024,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.primary,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.2,
        defaultMaxTokens: 1024,
      ),
    ],

    // ðŸ”” STRICT TASK & BUCKET JUDGE (Deterministic scoring, R6 submission quality)
    AgroMitraTaskCategory.cropDoctor: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.primary,
        modelId: 'openai/gpt-oss-120b',
        defaultTemperature: 0.2,
        defaultMaxTokens: 1024,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.2,
        defaultMaxTokens: 1024,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.openai,
        preferredRole: KeyRole.judge,
        modelId: 'gpt-4o-mini',
        defaultTemperature: 0.1,
        defaultMaxTokens: 1024,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.primary,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.2,
        defaultMaxTokens: 1024,
      ),
    ],

    // ðŸ§  DEEP REASONING & STRATEGIC ROADMAPS (R4 multi-week goal plans, monthly audits)
    AgroMitraTaskCategory.soilWaterAdvisory: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.primary,
        modelId: 'openai/gpt-oss-120b',
        defaultTemperature: 0.5,
        defaultMaxTokens: 4096,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.5,
        defaultMaxTokens: 4096,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.reasoning,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.5,
        defaultMaxTokens: 4096,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.openai,
        preferredRole: KeyRole.primary,
        modelId: 'gpt-4o-mini',
        defaultTemperature: 0.4,
        defaultMaxTokens: 4096,
      ),
    ],

    AgroMitraTaskCategory.marketInsights: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.primary,
        modelId: 'openai/gpt-oss-120b',
        defaultTemperature: 0.5,
        defaultMaxTokens: 4096,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.5,
        defaultMaxTokens: 4096,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.reasoning,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.5,
        defaultMaxTokens: 4096,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.openai,
        preferredRole: KeyRole.primary,
        modelId: 'gpt-4o-mini',
        defaultTemperature: 0.4,
        defaultMaxTokens: 4096,
      ),
    ],

    // ðŸ“ DIARY REFLECTION & EMOTIONAL INSIGHTS (Empathetic prompts, growth questions)
    AgroMitraTaskCategory.weatherAdvisor: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.fast,
        modelId: 'openai/gpt-oss-120b',
        defaultTemperature: 0.7,
        defaultMaxTokens: 1500,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.6,
        defaultMaxTokens: 1500,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.primary,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.7,
        defaultMaxTokens: 1500,
      ),
    ],

    AgroMitraTaskCategory.schemeAdvisor: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.fast,
        modelId: 'openai/gpt-oss-120b',
        defaultTemperature: 0.7,
        defaultMaxTokens: 1500,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.6,
        defaultMaxTokens: 1500,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.primary,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.7,
        defaultMaxTokens: 1500,
      ),
    ],

    // ðŸ’¬ GENERAL CHAT & NOVA ASSISTANT
    AgroMitraTaskCategory.generalAgriChat: [
      AgroMitraTaskRouteTarget(
        provider: AIProvider.groq,
        preferredRole: KeyRole.primary,
        modelId: 'openai/gpt-oss-120b',
        defaultTemperature: 0.7,
        defaultMaxTokens: 2048,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.gemini,
        preferredRole: KeyRole.primary,
        modelId: 'gemini-flash-latest',
        defaultTemperature: 0.7,
        defaultMaxTokens: 2048,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.deepseek,
        preferredRole: KeyRole.primary,
        modelId: 'deepseek-chat',
        defaultTemperature: 0.7,
        defaultMaxTokens: 2048,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.mistral,
        preferredRole: KeyRole.primary,
        modelId: 'mistral-small-latest',
        defaultTemperature: 0.7,
        defaultMaxTokens: 2048,
      ),
      AgroMitraTaskRouteTarget(
        provider: AIProvider.openai,
        preferredRole: KeyRole.primary,
        modelId: 'gpt-4o-mini',
        defaultTemperature: 0.7,
        defaultMaxTokens: 2048,
      ),
    ],
  };

  /// Returns an ordered list of candidate targets for a given task category, filtered by key availability
  List<AgroMitraTaskRouteTarget> getCandidatesForTask(AgroMitraTaskCategory category) {
    final targets =
        _routingTable[category] ?? _routingTable[AgroMitraTaskCategory.generalAgriChat]!;
    final validTargets = <AgroMitraTaskRouteTarget>[];

    for (final target in targets) {
      if (_keyPool.hasConfiguredKey(target.provider)) {
        validTargets.add(target);
      }
    }

    // If no provider in the specialized routing table has configured keys, fallback to ANY provider with a key
    if (validTargets.isEmpty) {
      for (final provider in AiConstants.fallbackOrder) {
        if (_keyPool.hasConfiguredKey(provider)) {
          validTargets.add(
            AgroMitraTaskRouteTarget(
              provider: provider,
              preferredRole: KeyRole.primary,
              modelId: AiConstants.modelConfigs[provider]?.modelId ?? '',
            ),
          );
        }
      }
    }

    logD(
      'ðŸ§­ NOVA TaskRouter for ${category.name}: [${validTargets.map((t) => "${t.provider.name}:${t.preferredRole.name}").join(", ")}]',
    );
    return validTargets;
  }
}


// Backward compatibility aliases
typedef NovaTaskRouter = AgroMitraTaskRouter;
typedef NovaTaskRouteTarget = AgroMitraTaskRouteTarget;
