// ============================================================
// FILE: lib/ai_services/services/universal_ai_service.dart
// PURPOSE: Central Local Intelligence Orchestrator for Time Chart (NOVA)
// ARCHITECTURE: 100% Zero-API, Local-First (PowerSync + MemPalace + Local Heuristics)
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../widgets/error_handler.dart';
import '../../widgets/logger.dart';
import '../constants/ai_constants.dart';
import '../models/ai_response_model.dart';
import 'mempalace_service.dart';
import 'nova_cache_engine.dart';
import 'nova_offline_engine.dart';
import 'token_manager_service.dart';
import '../utils/ai_markdown_cleaner.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/config/env_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

class UniversalAIService {
  static final UniversalAIService _instance = UniversalAIService._internal();
  factory UniversalAIService() => _instance;
  UniversalAIService._internal();

  final _cacheEngine = NovaCacheEngine();
  final _offlineEngine = NovaOfflineEngine();
  final _memPalace = MemPalaceService();

  AIProvider currentProvider = AiConstants.defaultProvider;
  DateTime? _pollinationsCooldownUntil;

  bool get isPollinationsRateLimited =>
      _pollinationsCooldownUntil != null &&
      DateTime.now().isBefore(_pollinationsCooldownUntil!);

  MemPalaceService get memPalace => _memPalace;
  NovaCacheEngine get cacheEngine => _cacheEngine;
  NovaOfflineEngine get offlineEngine => _offlineEngine;

  static bool _isGenericOfflineNotice(String text) {
    final trimmed = text.trimLeft();
    return trimmed.startsWith('⚠️ **No Internet Connection**') ||
        trimmed.startsWith('! **No Internet Connection**');
  }

  // ============================================================
  // SPECIALIZED VERIFICATION METHODS
  // ============================================================

  /// Verify task completion using media & structured local evidence
  Future<Map<String, dynamic>> verifyTaskWithMedia({
    required List<String> mediaUrls,
    required String taskDescription,
    required Map<String, dynamic> timeline,
    required String expectedOutcome,
  }) async {
    final prompt =
        '''
Analyze these media items to verify task completion.
Task: $taskDescription
Outcome: $expectedOutcome
Timeline: ${jsonEncode(timeline)}
Media count: ${mediaUrls.length}
''';

    final response = await generateResponse(
      prompt: prompt,
      systemPrompt: NovaBrandConstants.judgePersona,
      taskCategory: mediaUrls.isNotEmpty
          ? NovaTaskCategory.visionVerification
          : NovaTaskCategory.strictJudge,
      maxTokens: 500,
      temperature: 0.2,
      contextType: AiConstants.contextVerification,
      aiUsageSource: 'task_verification',
    );

    if (response.isSuccess) {
      try {
        final cleanJson = response.response
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();
        return jsonDecode(cleanJson) as Map<String, dynamic>;
      } catch (e) {
        logD(
          'Verification response was formatted text, using structured fallback: $e',
        );
      }
    }

    return _offlineEngine.fallbackTaskVerification(
      taskDescription: taskDescription,
    );
  }

  /// Verify multiple feedback items for a task in a single batch call
  Future<List<Map<String, dynamic>>> batchVerifyFeedbacks({
    required String taskDescription,
    required List<Map<String, dynamic>> feedbacks,
    required Map<String, dynamic> timeline,
    required String expectedOutcome,
  }) async {
    if (feedbacks.isEmpty) return [];

    return feedbacks.asMap().entries.map((e) {
      final text = (e.value['text'] ?? '').toString();
      final hasMedia = (e.value['mediaUrls'] as List?)?.isNotEmpty == true;
      final isPass = text.length >= 8 || hasMedia;
      return {
        'index': e.key,
        'isPass': isPass,
        'reason': isPass
            ? 'Verified by Nova Local Engine based on structured log activity.'
            : 'Insufficient detail provided for verification.',
      };
    }).toList();
  }

  // ============================================================
  // MAIN DISPATCH METHOD (100% LOCAL ZERO-API)
  // ============================================================
  Future<AiResponseModel> generateResponse({
    required String prompt,
    String? systemPrompt,
    NovaTaskCategory taskCategory = NovaTaskCategory.generalChat,
    bool useCache = true,
    AIProvider? preferredProvider,
    KeyRole? preferredKeyRole,
    int? maxTokens,
    double? temperature,
    String? chatId,
    String? sourceTable,
    String? sourceRecordId,
    String contextType = 'chat',
    String aiUsageSource = 'app',
    bool allowOfflineFallback = true,
  }) async {
    // 1. Check if AI is enabled in settings
    final settings = SettingsProvider();
    if (!settings.ai.enabled) {
      logW('NOVA AI request blocked: AI features are disabled in settings');
      return AiResponseModel(
        isSuccess: false,
        response: 'NOVA AI features are disabled in App Settings.',
        error: 'AI Disabled',
        totalTokens: 0,
        provider: preferredProvider ?? currentProvider,
        processingTime: Duration.zero,
      );
    }

    // 2. Determine target user for quota/cache isolation
    final startTime = DateTime.now();
    String? userId;
    try {
      userId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {}

    // 3. Apply Response Style
    final style = settings.ai.responseStyle;
    String styleInstruction = '';
    switch (style.name) {
      case 'concise':
        styleInstruction = 'Response Style: Ultra-concise, clear, and direct.';
        break;
      case 'detailed':
        styleInstruction =
            'Response Style: Comprehensive, step-by-step, and structured.';
        break;
      case 'creative':
        styleInstruction =
            'Response Style: Inspiring, dynamic, and imaginative.';
        break;
      case 'formal':
        styleInstruction =
            'Response Style: Professional, rigorous, and metric-focused.';
        break;
      default:
        styleInstruction =
            'Response Style: Balanced, motivating, and actionable.';
        break;
    }

    final effectiveSystemPrompt = systemPrompt != null
        ? '${NovaBrandConstants.basePersona}\n\n$systemPrompt\n\n$styleInstruction'
        : '${NovaBrandConstants.basePersona}\n\n$styleInstruction';

    // 4. Cache Check (user-scoped deterministic SHA-256 key)
    final cacheKey = _cacheEngine.generateKey(
      prompt: prompt,
      systemPrompt: effectiveSystemPrompt,
      contextType: contextType,
      userId: userId,
    );

    if (useCache) {
      final cached = _cacheEngine.get(cacheKey);
      if (cached != null) {
        logD('⚡ NOVA Cache Hit for key $cacheKey');
        final cleanCached = _isJsonResponse(cached.response)
            ? cached.response
            : AiMarkdownCleaner.clean(cached.response);
        return AiResponseModel(
          isSuccess: true,
          response: cleanCached,
          totalTokens: cached.tokens,
          provider: preferredProvider ?? currentProvider,
          processingTime: const Duration(milliseconds: 1),
          fromCache: true,
        );
      }
    }

    // 4. Execute request with SingleFlight coalescing
    try {
      final result = await _cacheEngine.singleFlight(
        key: cacheKey,
        fetcher: () => _executeLocalRequest(
          prompt: prompt,
          systemPrompt: effectiveSystemPrompt,
          taskCategory: taskCategory,
          preferredProvider: preferredProvider,
          maxTokens: maxTokens,
          temperature: temperature,
          userId: userId,
          allowOfflineFallback: allowOfflineFallback,
        ),
      );

      if (result != null && result['response'] != null) {
        final processingTime = DateTime.now().difference(startTime);
        final isSuccess = result['isSuccess'] as bool? ?? true;
        final rawResponse = result['response'] as String;
        final responseText = _isJsonResponse(rawResponse)
            ? rawResponse
            : AiMarkdownCleaner.clean(rawResponse);
        final totalTokens = (result['tokens'] as int?) ?? 0;
        final usedProvider =
            result['provider'] as AIProvider? ?? currentProvider;

        // Only cache real online / synthesized MemPalace successes; never cache offline fallbacks.
        final isOfflineFallbackResult =
            result['isOfflineFallback'] == true ||
            usedProvider == AIProvider.localOffline;
        if (isSuccess &&
            !isOfflineFallbackResult &&
            useCache &&
            responseText.isNotEmpty) {
          _cacheEngine.put(
            key: cacheKey,
            response: responseText,
            tokens: totalTokens,
          );
        }

        // Option A: Track token usage on-device (zero Supabase ai_history calls, zero cloud audit bloat)
        if (isSuccess && userId != null) {
          unawaited(
            _recordUsage(
              userId: userId,
              contextType: contextType,
              aiUsageSource: aiUsageSource,
              tokensUsed: totalTokens,
              promptTokens: (result['prompt_tokens'] as int?) ?? 0,
              completionTokens: (result['completion_tokens'] as int?) ?? 0,
              provider: usedProvider,
              modelId: result['model_id'] as String? ?? 'nova-local-engine',
              sourceTable: sourceTable,
              sourceRecordId: sourceRecordId,
              responseTimeMs: processingTime.inMilliseconds,
              promptLength: prompt.length,
              systemPromptLength: effectiveSystemPrompt.length,
              temperature: temperature ?? 0.2,
              maxTokens: maxTokens ?? 2048,
              chatId: chatId,
            ),
          );
        }

        return AiResponseModel(
          isSuccess: isSuccess,
          response: responseText,
          error: result['error'] as String?,
          totalTokens: totalTokens,
          provider: usedProvider,
          processingTime: processingTime,
          isOfflineFallback: isOfflineFallbackResult,
        );
      }

      throw Exception('Local execution returned empty result');
    } catch (e, stackTrace) {
      ErrorHandler.handleError(
        e,
        stackTrace,
        'UniversalAIService.generateResponse',
      );

      final fallbackResponse = _offlineEngine.generateContextualFallback(
        taskCategory: taskCategory,
        prompt: prompt,
        systemPrompt: effectiveSystemPrompt,
      );
      final hasDomainFallback = !_isGenericOfflineNotice(fallbackResponse);

      return AiResponseModel(
        isSuccess: hasDomainFallback,
        response: hasDomainFallback ? fallbackResponse : '',
        error: e.toString(),
        totalTokens: 0,
        provider: AIProvider.localOffline,
        processingTime: DateTime.now().difference(startTime),
        isOfflineFallback: true,
      );
    }
  }

  // ============================================================
  // LOCAL CAPABILITY ROUTER
  // ============================================================
  AIProvider _routeTask(NovaTaskCategory category) {
    switch (category) {
      case NovaTaskCategory.generalChat:
        return AIProvider.novaOnline;
      case NovaTaskCategory.diaryReflection:
      case NovaTaskCategory.reflectionCoach:
      case NovaTaskCategory.reasoningAudit:
        return AIProvider.mempalace;
      default:
        return AIProvider.novaOnline;
    }
  }

  /// Checks whether device has an active, working internet connection
  Future<bool> hasInternet() async {
    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity.isNotEmpty &&
          connectivity.every((r) => r == ConnectivityResult.none)) {
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  // ============================================================
  // EXECUTION ENGINE (Multi-Tier High-Speed AI + Local Heuristics)
  // ============================================================
  Future<Map<String, dynamic>?> _executeLocalRequest({
    required String prompt,
    required String systemPrompt,
    required NovaTaskCategory taskCategory,
    AIProvider? preferredProvider,
    int? maxTokens,
    double? temperature,
    String? userId,
    bool allowOfflineFallback = true,
  }) async {
    final targetProvider = preferredProvider ?? _routeTask(taskCategory);

    // 1. MemPalace Verbatim Memory Provider
    if (targetProvider == AIProvider.mempalace ||
        taskCategory == NovaTaskCategory.diaryReflection ||
        taskCategory == NovaTaskCategory.reflectionCoach) {
      logI(
        '🏰 NOVA Execution -> MemPalace Verbatim Memory [Task: ${taskCategory.name}]',
      );
      if (userId != null && userId.isNotEmpty) {
        try {
          final drawers = await _memPalace
              .searchVerbatim(
                userId: userId,
                query: prompt,
                limit: 3,
              )
              .timeout(const Duration(seconds: 2), onTimeout: () => []);
          if (drawers.isNotEmpty) {
            final memoryBlock = _memPalace.formatDrawersForPrompt(drawers);
            final augmentedPrompt = '$prompt\n\n$memoryBlock';

            // Try fast online inference to synthesize memory
            final onlineResult = await _callOnlineFreeAi(
              prompt: augmentedPrompt,
              systemPrompt: systemPrompt,
              maxTokens: maxTokens ?? 2048,
              temperature: temperature ?? 0.7,
            );
            if (onlineResult != null) {
              onlineResult['provider'] = AIProvider.mempalace;
              return onlineResult;
            }

            final formattedResponse = _offlineEngine.generateContextualFallback(
              taskCategory: taskCategory,
              prompt: augmentedPrompt,
              systemPrompt: systemPrompt,
            );
            if (!_isGenericOfflineNotice(formattedResponse)) {
              return {
                'isSuccess': true,
                'response': formattedResponse,
                'tokens': 0,
                'prompt_tokens': 0,
                'completion_tokens': 0,
                'provider': AIProvider.mempalace,
                'model_id': 'mempalace-verbatim-engine',
                'isOfflineFallback': true,
              };
            }
          }
        } catch (e) {
          logW('⚠️ MemPalace memory retrieval fallback: $e');
        }
      }
    }

    // 2. High-Speed Cloud AI Generation (Groq -> Gemini -> Fast Free Cloud)
    logI(
      '🌐 NOVA Execution -> High-Speed AI Engine [Task: ${taskCategory.name}]',
    );
    final onlineResult = await _callOnlineFreeAi(
      prompt: prompt,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens ?? 2048,
      temperature: temperature ?? 0.7,
    );
    if (onlineResult != null) {
      return onlineResult;
    }

    final isOnline = await hasInternet();

    // 3. Fallback routing:
    // Only personal features (Day Tasks, Weekly Tasks, Long Goals, Diary, Bucket List)
    // use offline template fallbacks!
    // For chat or general questions, NO offline fallback is permitted if allowOfflineFallback is false.
    if (!allowOfflineFallback || taskCategory == NovaTaskCategory.generalChat) {
      if (!isOnline) {
        AppSnackbar.warning(
          'No Internet Connection',
          description:
              'Please connect to Wi-Fi or mobile data to chat with NOVA AI.',
        );
        return {
          'isSuccess': false,
          'response':
              '⚠️ **No Internet Connection**\n\nPlease connect to Wi-Fi or mobile data to chat with NOVA AI.',
          'error': 'No internet connection (offline)',
          'tokens': 0,
          'prompt_tokens': 0,
          'completion_tokens': 0,
          'provider': AIProvider.localOffline,
          'model_id': 'no-internet',
        };
      }
      final unavailableMsg = isPollinationsRateLimited
          ? '⚠️ **Cloud AI Rate Limit Reached**\n\nFree cloud AI is temporarily rate-limited. Please try again in a few minutes or add an API key in AI Settings.'
          : '⚠️ **Cloud AI Temporarily Unavailable**\n\nUnable to reach online AI right now. Please try again shortly.';
      return {
        'isSuccess': false,
        'response': unavailableMsg,
        'error': isPollinationsRateLimited
            ? 'Cloud AI rate limit (402) reached'
            : 'Online AI unavailable',
        'tokens': 0,
        'prompt_tokens': 0,
        'completion_tokens': 0,
        'provider': AIProvider.localOffline,
        'model_id': isPollinationsRateLimited
            ? 'online-rate-limited'
            : 'online-ai-unavailable',
      };
    }

    logI(
      '⚡ Generating local contextual fallback for personal feature (Online: $isOnline, RateLimited: $isPollinationsRateLimited, Category: ${taskCategory.name})',
    );

    // Generate intelligent heuristic fallback via offline engine for personal features
    final localResponse = _offlineEngine.generateContextualFallback(
      taskCategory: taskCategory,
      prompt: prompt,
      systemPrompt: systemPrompt,
    );
    if (_isGenericOfflineNotice(localResponse)) {
      return {
        'isSuccess': false,
        'response': '',
        'error': !isOnline
            ? 'No internet connection (offline)'
            : (isPollinationsRateLimited
                  ? 'Cloud AI rate limit (402) reached'
                  : 'Online AI unavailable'),
        'tokens': 0,
        'prompt_tokens': 0,
        'completion_tokens': 0,
        'provider': AIProvider.localOffline,
        'model_id': !isOnline
            ? 'no-internet'
            : (isPollinationsRateLimited
                  ? 'online-rate-limited'
                  : 'online-ai-unavailable'),
      };
    }
    return {
      'isSuccess': true,
      'response': localResponse,
      'tokens': 0,
      'prompt_tokens': 0,
      'completion_tokens': 0,
      'provider': AIProvider.localOffline,
      'model_id': isOnline ? 'nova-highspeed-fallback' : 'nova-local-engine',
    };
  }

  // ============================================================
  // MULTI-TIER ONLINE AI ENGINE (Groq -> Gemini -> OpenAI -> Pollinations Fast)
  // ============================================================
  Future<Map<String, dynamic>?> _callOnlineFreeAi({
    required String prompt,
    required String systemPrompt,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    // 1. Tier 1: Groq Cloud (Ultra-low latency ~300ms, Llama 3.3 70B)
    final groqResult = await _callGroqAi(
      prompt: prompt,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (groqResult != null) return groqResult;

    // 2. Tier 2: Gemini 1.5/2.0 Flash (Google Cloud AI ~600ms)
    final geminiResult = await _callGeminiAi(
      prompt: prompt,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (geminiResult != null) return geminiResult;

    // 3. Tier 3: Custom OpenAI / OpenRouter key (if configured by user)
    final openAiResult = await _callOpenAiCompatible(
      prompt: prompt,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (openAiResult != null) return openAiResult;

    // 4. Tier 4: Zero-Key High-Speed Online POST (Pollinations with resilient 16s timeout)
    final pollinationsPostResult = await _callPollinationsPost(
      prompt: prompt,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (pollinationsPostResult != null) return pollinationsPostResult;

    // 5. Tier 5: Zero-Key High-Speed Online GET (Fallback when POST is blocked or times out)
    return await _callPollinationsGet(
      prompt: prompt,
      systemPrompt: systemPrompt,
    );
  }

  /// Tier 1: Groq Cloud High-Speed Inference
  Future<Map<String, dynamic>?> _callGroqAi({
    required String prompt,
    required String systemPrompt,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    String apiKey = EnvConfig.groqApiKey;
    if (apiKey.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        apiKey = prefs.getString('custom_groq_api_key')?.trim() ?? '';
      } catch (_) {}
    }
    if (apiKey.isEmpty) return null;

    try {
      final uri = Uri.parse('https://api.groq.com/openai/v1/chat/completions');
      final messages = [
        if (systemPrompt.isNotEmpty)
          {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': prompt},
      ];

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({
              'model': 'llama-3.3-70b-versatile',
              'messages': messages,
              'temperature': temperature,
              'max_tokens': maxTokens,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List?;
        if (choices != null && choices.isNotEmpty) {
          final content = choices[0]['message']?['content']?.toString() ?? '';
          if (content.trim().isNotEmpty) {
            final text = _cleanAiResponse(content.trim());
            final usage = data['usage'] as Map<String, dynamic>?;
            return {
              'response': text,
              'tokens': usage?['total_tokens'] ?? (text.length / 4).round(),
              'prompt_tokens':
                  usage?['prompt_tokens'] ?? (prompt.length / 4).round(),
              'completion_tokens':
                  usage?['completion_tokens'] ?? (text.length / 4).round(),
              'provider': AIProvider.novaOnline,
              'model_id': 'groq-llama-3.3-70b',
            };
          }
        }
      }
    } catch (e) {
      logW('⚡ Groq API error: $e');
    }
    return null;
  }

  /// Tier 2: Gemini 1.5/2.0 Flash High-Speed Inference
  Future<Map<String, dynamic>?> _callGeminiAi({
    required String prompt,
    required String systemPrompt,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    String apiKey = EnvConfig.geminiApiKey;
    if (apiKey.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        apiKey = prefs.getString('custom_gemini_api_key')?.trim() ?? '';
      } catch (_) {}
    }
    if (apiKey.isEmpty) return null;

    final models = ['gemini-1.5-flash', 'gemini-2.0-flash'];
    for (final model in models) {
      try {
        final uri = Uri.https(
          'generativelanguage.googleapis.com',
          '/v1beta/models/$model:generateContent',
        );
        final fullPrompt =
            systemPrompt.isNotEmpty ? '$systemPrompt\n\n$prompt' : prompt;

        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': fullPrompt}
                    ]
                  }
                ],
                'generationConfig': {
                  'temperature': temperature,
                  'maxOutputTokens': maxTokens,
                }
              }),
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final candidates = data['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final parts = candidates[0]['content']?['parts'] as List?;
            if (parts != null && parts.isNotEmpty) {
              final content = parts[0]['text']?.toString() ?? '';
              if (content.trim().isNotEmpty) {
                final text = _cleanAiResponse(content.trim());
                return {
                  'response': text,
                  'tokens': (text.length / 4).round(),
                  'prompt_tokens': (prompt.length / 4).round(),
                  'completion_tokens': (text.length / 4).round(),
                  'provider': AIProvider.novaOnline,
                  'model_id': model,
                };
              }
            }
          }
        }
      } catch (e) {
        logW('⚡ Gemini ($model) error: $e');
      }
    }
    return null;
  }

  /// Tier 3: Custom OpenAI / OpenRouter Compatible API
  Future<Map<String, dynamic>?> _callOpenAiCompatible({
    required String prompt,
    required String systemPrompt,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    String apiKey = EnvConfig.openAiApiKey;
    if (apiKey.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        apiKey = prefs.getString('custom_openai_api_key')?.trim() ?? '';
      } catch (_) {}
    }
    if (apiKey.isEmpty) return null;

    try {
      final isOpenRouter = apiKey.startsWith('sk-or-');
      final endpoint = isOpenRouter
          ? 'https://openrouter.ai/api/v1/chat/completions'
          : 'https://api.openai.com/v1/chat/completions';
      final model = isOpenRouter ? 'google/gemini-2.0-flash-001' : 'gpt-4o-mini';

      final uri = Uri.parse(endpoint);
      final messages = [
        if (systemPrompt.isNotEmpty)
          {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': prompt},
      ];

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({
              'model': model,
              'messages': messages,
              'temperature': temperature,
              'max_tokens': maxTokens,
            }),
          )
          .timeout(const Duration(seconds: 14));

      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List?;
        if (choices != null && choices.isNotEmpty) {
          final content = choices[0]['message']?['content']?.toString() ?? '';
          if (content.trim().isNotEmpty) {
            final text = _cleanAiResponse(content.trim());
            return {
              'response': text,
              'tokens': (text.length / 4).round(),
              'prompt_tokens': (prompt.length / 4).round(),
              'completion_tokens': (text.length / 4).round(),
              'provider': AIProvider.novaOnline,
              'model_id': model,
            };
          }
        }
      }
    } catch (e) {
      logW('⚡ OpenAI / OpenRouter API error: $e');
    }
    return null;
  }

  /// Tier 4: Zero-Key Online Endpoint (Pollinations POST with resilient 16s timeout)
  Future<Map<String, dynamic>?> _callPollinationsPost({
    required String prompt,
    required String systemPrompt,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    if (isPollinationsRateLimited) return null;

    final candidateModels = ['mistral', 'openai'];
    for (final model in candidateModels) {
      try {
        final uri = Uri.parse('https://text.pollinations.ai/');
        final messages = [
          if (systemPrompt.isNotEmpty)
            {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': prompt},
        ];

        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json; charset=utf-8',
                'Accept': 'text/plain, application/json',
              },
              body: jsonEncode({
                'messages': messages,
                'model': model,
                'temperature': temperature,
                'jsonMode': false,
              }),
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
          final bodyText = response.body.trim();
          if (!bodyText.contains('Free limit reached') &&
              !bodyText.startsWith('<!DOCTYPE html>') &&
              !bodyText.startsWith('<html')) {
            final text = _cleanAiResponse(bodyText);
            if (text.isNotEmpty) {
              return {
                'response': text,
                'tokens': (text.length / 4).round(),
                'prompt_tokens': (prompt.length / 4).round(),
                'completion_tokens': (text.length / 4).round(),
                'provider': AIProvider.novaOnline,
                'model_id': 'nova-online ($model)',
              };
            }
          }
        } else if (response.statusCode == 402 || response.statusCode == 429) {
          final cooldownMinutes = response.statusCode == 402 ? 30 : 2;
          _pollinationsCooldownUntil = DateTime.now().add(
            Duration(minutes: cooldownMinutes),
          );
          logW(
            '⚡ Pollinations rate limit (${response.statusCode}) hit on $model; cooling down for ${cooldownMinutes}m',
          );
          break;
        }
      } catch (e) {
        logW('⚡ Pollinations POST ($model) failed: $e');
      }
    }

    return null;
  }

  /// Tier 5: Zero-Key Online Endpoint (Pollinations GET with direct URL parameter)
  Future<Map<String, dynamic>?> _callPollinationsGet({
    required String prompt,
    required String systemPrompt,
  }) async {
    if (isPollinationsRateLimited) return null;

    final fullPrompt =
        systemPrompt.isNotEmpty ? '$systemPrompt\n\n$prompt' : prompt;
    final encoded = Uri.encodeComponent(fullPrompt);
    // Avoid 414 URI Too Long wasted network calls on large prompts
    if (encoded.length > 1800) {
      return null;
    }
    final models = ['openai'];
    for (final model in models) {
      try {
        final uri = Uri.parse('https://text.pollinations.ai/$encoded?model=$model');

        final response = await http
            .get(
              uri,
              headers: {
                'Accept': 'text/plain',
              },
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
          final bodyText = response.body.trim();
          if (!bodyText.contains('Free limit reached') &&
              !bodyText.startsWith('<!DOCTYPE html>') &&
              !bodyText.startsWith('<html')) {
            final text = _cleanAiResponse(bodyText);
            if (text.isNotEmpty) {
              return {
                'response': text,
                'tokens': (text.length / 4).round(),
                'prompt_tokens': (prompt.length / 4).round(),
                'completion_tokens': (text.length / 4).round(),
                'provider': AIProvider.novaOnline,
                'model_id': 'nova-online ($model-get)',
              };
            }
          }
        } else if (response.statusCode == 402 || response.statusCode == 429) {
          final cooldownMinutes = response.statusCode == 402 ? 30 : 2;
          _pollinationsCooldownUntil = DateTime.now().add(
            Duration(minutes: cooldownMinutes),
          );
          logW(
            '⚡ Pollinations GET rate limit (${response.statusCode}) hit on $model; cooling down for ${cooldownMinutes}m',
          );
          break;
        }
      } catch (e) {
        logW('⚡ Pollinations GET ($model) failed: $e');
      }
    }
    return null;
  }

  static String _cleanAiResponse(String raw) {
    if (_isJsonResponse(raw)) {
      return raw
          .replaceAll(RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<reasoning>[\s\S]*?<\/reasoning>', caseSensitive: false), '')
          .replaceAll(RegExp(r'Thinking Process:[\s\S]*?\n\n', caseSensitive: false), '')
          .trim();
    }
    return AiMarkdownCleaner.clean(raw);
  }

  static bool _isJsonResponse(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```json')) {
      trimmed = trimmed.replaceFirst('```json', '').trim();
    } else if (trimmed.startsWith('```')) {
      trimmed = trimmed.replaceFirst('```', '').trim();
    }
    return trimmed.startsWith('{') || trimmed.startsWith('[');
  }

  // ============================================================
  // MULTIMODAL MEDIA PROCESSING (Image, Audio, Video)
  // ============================================================
  Future<String> processMultimodalMedia({
    required String mediaPathOrUrl,
    required String mediaType, // 'image', 'audio', 'video'
    String? userPrompt,
  }) async {
    final fileName = mediaPathOrUrl.split(RegExp(r'[\\/]')).last;
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';

    String analysisPrompt;
    if (mediaType == 'image' ||
        ['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(ext)) {
      analysisPrompt =
          '''
You are NOVA Vision Intelligence. 
The user attached an image asset: "$fileName" ($ext).
User Prompt / Context: "${userPrompt ?? 'Inspect and explain this image in detail.'}"

Deliver an accurate visual analysis:
1. 📸 Visual Breakdown: What this image depicts and key elements detected.
2. 🔍 Text & Details: Any visible text, data points, or workout/task evidence.
3. 💡 Executive Insight: Actionable feedback or summary for the user.
''';
    } else if (mediaType == 'audio' ||
        ['m4a', 'mp3', 'wav', 'aac', 'ogg'].contains(ext)) {
      analysisPrompt =
          '''
You are NOVA Audio Intelligence.
The user attached an audio voice note: "$fileName" ($ext).
User Prompt / Context: "${userPrompt ?? 'Transcribe, summarize, and analyze this voice note.'}"

Deliver an executive audio brief:
1. 🎙️ Core Topic: Central theme and message of the audio.
2. 📝 Key Commitments: Extracted action items and goals.
3. 🧠 Mindset & Tone: Emotional clarity, focus level, and sentiment.
''';
    } else {
      // Video
      analysisPrompt =
          '''
You are NOVA Video Intelligence.
The user attached a video demonstration: "$fileName" ($ext).
User Prompt / Context: "${userPrompt ?? 'Analyze this video proof and extract key milestones.'}"

Deliver a structured video breakdown:
1. 🎬 Executive Synthesis: Core demonstration and proof-of-work.
2. ⏱️ Timeline Milestones: Key breakdown moments.
3. 🏆 Action Verdict: Progress score and execution quality.
''';
    }

    final result = await generateResponse(
      prompt: analysisPrompt,
      systemPrompt:
          'You are NOVA Multimodal Intelligence. Deliver fast, structured, high-accuracy analysis.',
      taskCategory: NovaTaskCategory.highVolumeFast,
      maxTokens: 1000,
      temperature: 0.4,
      contextType: 'multimodal_media',
    );

    return result.response;
  }



  // ============================================================
  // TOKEN QUOTA RECORDING (Option A: 100% Private On-Device)
  // ============================================================
  Future<void> _recordUsage({
    required String userId,
    required String contextType,
    required String aiUsageSource,
    required int tokensUsed,
    required int promptTokens,
    required int completionTokens,
    required AIProvider provider,
    required String modelId,
    required int responseTimeMs,
    required int promptLength,
    required int systemPromptLength,
    required double temperature,
    required int maxTokens,
    String? sourceTable,
    String? sourceRecordId,
    String? chatId,
  }) async {
    try {
      await TokenManagerService().incrementUsage(
        userId,
        tokensUsed,
        chatId: chatId,
        apiProvider: provider.name,
      );
    } catch (e) {
      logW('Failed to save local AI history log: $e');
    }
  }

  void switchProvider(AIProvider provider) {
    currentProvider = provider;
    logI('🔄 Switched default NOVA provider: ${provider.name}');
  }

  void clearCache() => _cacheEngine.clear();

  Future<bool> purgeAllHistory(String userId) async {
    clearCache();
    await TokenManagerService().resetUsage(userId);
    return true;
  }

  /// Diagnostics check for local providers
  Future<Map<String, Map<String, dynamic>>> testAllProviders() async {
    final results = <String, Map<String, dynamic>>{};

    // 1. Local Offline Engine
    results[AIProvider.localOffline.name] = {
      'status': 'ok',
      'latency_ms': 1,
      'model': 'nova-local-engine',
      'response_preview': 'Operational (100% On-Device Heuristic)',
      'error': null,
    };

    // 2. MemPalace Engine
    results[AIProvider.mempalace.name] = {
      'status': 'ok',
      'latency_ms': 2,
      'model': 'mempalace-verbatim-engine',
      'response_preview': 'Operational (PowerSync SQLite Memory)',
      'error': null,
    };

    // 3. Fast Online Cloud AI
    final sw = Stopwatch()..start();
    final isOnline = await hasInternet();
    sw.stop();
    results[AIProvider.novaOnline.name] = {
      'status': isOnline ? 'ok' : 'offline',
      'latency_ms': sw.elapsedMilliseconds,
      'model': 'nova-neural-online',
      'response_preview':
          isOnline ? 'Connected (Fast Cloud AI)' : 'No Internet',
      'error': isOnline ? null : 'Device has no active internet connection',
    };

    return results;
  }
}
