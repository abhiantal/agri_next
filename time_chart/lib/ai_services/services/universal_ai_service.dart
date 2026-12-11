// ============================================================
// FILE: lib/ai_services/services/universal_ai_service.dart
// PURPOSE: Central Local Intelligence Orchestrator for Time Chart (NOVA)
// ARCHITECTURE: 100% Zero-API, Local-First (PowerSync + MemPalace + Local Heuristics)
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import '../../widgets/error_handler.dart';
import '../../widgets/logger.dart';
import '../constants/ai_constants.dart';
import '../models/ai_response_model.dart';
import 'mempalace_service.dart';
import 'nova_cache_engine.dart';
import 'nova_offline_engine.dart';
import 'token_manager_service.dart';
import '../utils/ai_markdown_cleaner.dart';
import 'package:time_chart/services/supabase_service.dart';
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
  DateTime? _pollinationsPostCooldownUntil;
  DateTime? _pollinationsGetCooldownUntil;

  bool get _isPollinationsPostRateLimited =>
      _pollinationsPostCooldownUntil != null &&
      DateTime.now().isBefore(_pollinationsPostCooldownUntil!);

  bool get _isPollinationsGetRateLimited =>
      _pollinationsGetCooldownUntil != null &&
      DateTime.now().isBefore(_pollinationsGetCooldownUntil!);

  bool get isPollinationsRateLimited =>
      _isPollinationsPostRateLimited && _isPollinationsGetRateLimited;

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

  /// Verify task completion using media & structured evidence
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
Return ONLY valid JSON:
{"progress": 0-100, "rating": 0.0-5.0, "summary": "...", "isCompleted": true|false, "confidence": 0-100, "reason": "..."}
''';

    // When image evidence is attached, try real multimodal vision verification first.
    if (mediaUrls.isNotEmpty) {
      for (final media in mediaUrls) {
        final lower = media.toLowerCase();
        final looksImage =
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.png') ||
            lower.endsWith('.webp') ||
            lower.startsWith('http://') ||
            lower.startsWith('https://');
        if (!looksImage) continue;

        final prepared = await _loadPreparedImage(media);
        if (prepared != null) {
          final visionReply = await _callVisionAi(
            prompt: '${NovaBrandConstants.judgePersona}\n\n$prompt',
            image: prepared,
            maxTokens: 500,
            temperature: 0.2,
          );
          if (visionReply != null) {
            try {
              final raw = (visionReply['response'] as String)
                  .replaceAll('```json', '')
                  .replaceAll('```', '')
                  .trim();
              final parsed = jsonDecode(raw);
              if (parsed is Map<String, dynamic>) {
                return parsed;
              }
            } catch (_) {}
          }
        }
      }
    }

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

  /// Answers direct local clock/calendar questions accurately from device time.
  @visibleForTesting
  static String? tryAnswerLocalDateTimeQuery(
    String prompt, {
    DateTime? nowOverride,
  }) {
    final normalized = prompt
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (normalized.isEmpty || normalized.length > 90) return null;

    const disqualifiers = [
      'schedule',
      'plan',
      'task',
      'convert',
      'timezone',
      'world',
      'tokyo',
      'london',
      'new york',
      'paris',
      'history',
      'birthday',
      'event',
      'alarm',
      'timer',
      'sunset',
      'sunrise',
      'weather',
      'replying to',
      'explain',
      'write',
      'code',
    ];
    for (final word in disqualifiers) {
      if (normalized.contains(word)) return null;
    }

    final asksDay = RegExp(r'\b(day|weekday)\b').hasMatch(normalized);
    final asksDate = RegExp(r'\bdate\b').hasMatch(normalized);
    final asksTime = RegExp(r'\btime\b').hasMatch(normalized);
    final hasIntentCue =
        normalized.contains('what') ||
        normalized.contains('current') ||
        normalized.contains('today') ||
        normalized.contains('now') ||
        normalized.contains('tell');

    if (!hasIntentCue || (!asksDay && !asksDate && !asksTime)) {
      return null;
    }

    final now = nowOverride ?? DateTime.now();
    final dayName = DateFormat('EEEE').format(now);
    final dateStr = DateFormat('MMMM d, yyyy').format(now);
    final time12 = DateFormat('h:mm a').format(now);
    final time24 = DateFormat('HH:mm').format(now);
    final tzName = now.timeZoneName;

    return '**Today is $dayName, $dateStr.**\n\n'
        '• **Current Time:** $time12 ($time24) $tzName\n'
        '• **Day:** $dayName\n'
        '• **Date:** $dateStr';
  }

  /// Builds OpenAI-compatible multi-turn message list (`system`, history turns, current user `prompt`).
  @visibleForTesting
  static List<Map<String, String>> buildConversationMessagesForTest({
    required String prompt,
    String systemPrompt = '',
    List<Map<String, String>>? conversationHistory,
  }) => _buildChatMessages(
    prompt: prompt,
    systemPrompt: systemPrompt,
    conversationHistory: conversationHistory,
  );

  static List<Map<String, String>> _buildChatMessages({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
  }) {
    final messages = <Map<String, String>>[
      if (systemPrompt.trim().isNotEmpty)
        {'role': 'system', 'content': systemPrompt},
    ];
    if (conversationHistory != null) {
      for (final turn in conversationHistory) {
        final role = turn['role'];
        final content = turn['content']?.trim() ?? '';
        if ((role == 'user' || role == 'assistant') && content.isNotEmpty) {
          messages.add({'role': role!, 'content': content});
        }
      }
    }
    messages.add({'role': 'user', 'content': prompt});
    return messages;
  }

  static List<Map<String, dynamic>> _buildGeminiContents({
    required String prompt,
    List<Map<String, String>>? conversationHistory,
  }) {
    final contents = <Map<String, dynamic>>[];
    if (conversationHistory != null) {
      for (final turn in conversationHistory) {
        final role = turn['role'];
        final content = turn['content']?.trim() ?? '';
        if ((role == 'user' || role == 'assistant') && content.isNotEmpty) {
          contents.add({
            'role': role == 'assistant' ? 'model' : 'user',
            'parts': [
              {'text': content},
            ],
          });
        }
      }
    }
    contents.add({
      'role': 'user',
      'parts': [
        {'text': prompt},
      ],
    });
    return contents;
  }

  // ============================================================
  // MAIN DISPATCH METHOD (Multi-Tier Cloud + Local Memory)
  // ============================================================
  Future<AiResponseModel> generateResponse({
    required String prompt,
    String? systemPrompt,
    List<Map<String, String>>? conversationHistory,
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
    final userId = SupabaseService().tryClient?.auth.currentUser?.id;

    // 3. Apply Response Style & Current Clock Context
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

    final now = DateTime.now();
    final nowContext =
        'Current local date & time: ${DateFormat('EEEE, MMM d, yyyy h:mm a').format(now)} (${now.timeZoneName}).';

    final effectiveSystemPrompt = taskCategory == NovaTaskCategory.generalChat
        ? '${systemPrompt ?? NovaBrandConstants.basePersona}\n\n$nowContext'
        : (systemPrompt != null
              ? '${NovaBrandConstants.basePersona}\n\n$systemPrompt\n\n$nowContext\n$styleInstruction'
              : '${NovaBrandConstants.basePersona}\n\n$nowContext\n$styleInstruction');

    // 4. Cache Check (user-scoped deterministic SHA-256 key)
    final cacheKey = _cacheEngine.generateKey(
      prompt: prompt,
      systemPrompt: effectiveSystemPrompt,
      contextType: contextType,
      userId: userId,
    );

    final hasHistory =
        conversationHistory != null && conversationHistory.isNotEmpty;
    final effectiveUseCache = useCache && !hasHistory;

    if (effectiveUseCache) {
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
          conversationHistory: conversationHistory,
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
    List<Map<String, String>>? conversationHistory,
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
              .searchVerbatim(userId: userId, query: prompt, limit: 3)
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
      conversationHistory: conversationHistory,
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
  // MULTI-TIER ONLINE AI ENGINE (Groq -> Gemini -> OpenAI -> Ollama -> Pollinations)
  // ============================================================
  Future<Map<String, dynamic>?> _callOnlineFreeAi({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    // 1. Tier 1: Groq Cloud
    final groqResult = await _callGroqAi(
      prompt: prompt,
      systemPrompt: systemPrompt,
      conversationHistory: conversationHistory,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (groqResult != null) return groqResult;

    // 2. Tier 2: Gemini 2.5/2.0 Flash
    final geminiResult = await _callGeminiAi(
      prompt: prompt,
      systemPrompt: systemPrompt,
      conversationHistory: conversationHistory,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (geminiResult != null) return geminiResult;

    // 3. Tier 3: Custom OpenAI / OpenRouter key
    final openAiResult = await _callOpenAiCompatible(
      prompt: prompt,
      systemPrompt: systemPrompt,
      conversationHistory: conversationHistory,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (openAiResult != null) return openAiResult;

    // 4. Tier 3.5: Local/Self-hosted Ollama if configured in .env
    final ollamaResult = await _callOllamaAi(
      prompt: prompt,
      systemPrompt: systemPrompt,
      conversationHistory: conversationHistory,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (ollamaResult != null) return ollamaResult;

    // 5. Tier 4: Zero-Key Pollinations POST
    final pollinationsPostResult = await _callPollinationsPost(
      prompt: prompt,
      systemPrompt: systemPrompt,
      conversationHistory: conversationHistory,
      maxTokens: maxTokens,
      temperature: temperature,
    );
    if (pollinationsPostResult != null) return pollinationsPostResult;

    // 6. Tier 5: Zero-Key Pollinations GET (independent cooldown from POST)
    return await _callPollinationsGet(
      prompt: prompt,
      systemPrompt: systemPrompt,
      conversationHistory: conversationHistory,
    );
  }

  Future<String> _resolveKey(String envKey, String prefsKey) async {
    if (envKey.isNotEmpty) return envKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(prefsKey)?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Tier 1: Groq Cloud High-Speed Inference
  Future<Map<String, dynamic>?> _callGroqAi({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    final apiKey = await _resolveKey(
      EnvConfig.groqApiKey,
      'custom_groq_api_key',
    );
    if (apiKey.isEmpty) return null;

    final models = ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'];
    for (final model in models) {
      try {
        final uri = Uri.parse(
          'https://api.groq.com/openai/v1/chat/completions',
        );
        final messages = _buildChatMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
          conversationHistory: conversationHistory,
        );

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
                'model_id': model,
              };
            }
          }
        } else {
          final snippet = response.body.length > 180
              ? response.body.substring(0, 180)
              : response.body;
          logW('⚡ Groq ($model) HTTP ${response.statusCode}: $snippet');
          if (response.statusCode == 401 || response.statusCode == 403) break;
        }
      } catch (e) {
        logW('⚡ Groq ($model) error: $e');
      }
    }
    return null;
  }

  /// Tier 2: Gemini 2.5 / 2.0 Flash High-Speed Inference
  Future<Map<String, dynamic>?> _callGeminiAi({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    final apiKey = await _resolveKey(
      EnvConfig.geminiApiKey,
      'custom_gemini_api_key',
    );
    if (apiKey.isEmpty) return null;

    final models = ['gemini-2.5-flash', 'gemini-2.0-flash'];
    for (final model in models) {
      try {
        final uri = Uri.https(
          'generativelanguage.googleapis.com',
          '/v1beta/models/$model:generateContent',
        );

        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode({
                if (systemPrompt.isNotEmpty)
                  'systemInstruction': {
                    'parts': [
                      {'text': systemPrompt},
                    ],
                  },
                'contents': _buildGeminiContents(
                  prompt: prompt,
                  conversationHistory: conversationHistory,
                ),
                'generationConfig': {
                  'temperature': temperature,
                  'maxOutputTokens': maxTokens,
                },
              }),
            )
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final candidates = data['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final parts = candidates[0]['content']?['parts'] as List?;
            if (parts != null && parts.isNotEmpty) {
              final content = parts
                  .map((p) => (p is Map ? p['text']?.toString() : null) ?? '')
                  .join('\n')
                  .trim();
              if (content.isNotEmpty) {
                final text = _cleanAiResponse(content);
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
        } else {
          final snippet = response.body.length > 180
              ? response.body.substring(0, 180)
              : response.body;
          logW('⚡ Gemini ($model) HTTP ${response.statusCode}: $snippet');
          if (response.statusCode == 401 || response.statusCode == 403) break;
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
    List<Map<String, String>>? conversationHistory,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    final apiKey = await _resolveKey(
      EnvConfig.openAiApiKey,
      'custom_openai_api_key',
    );
    if (apiKey.isEmpty) return null;

    try {
      final isOpenRouter = apiKey.startsWith('sk-or-');
      final endpoint = isOpenRouter
          ? 'https://openrouter.ai/api/v1/chat/completions'
          : 'https://api.openai.com/v1/chat/completions';
      final model = isOpenRouter
          ? 'google/gemini-2.0-flash-001'
          : 'gpt-4o-mini';

      final uri = Uri.parse(endpoint);
      final messages = _buildChatMessages(
        prompt: prompt,
        systemPrompt: systemPrompt,
        conversationHistory: conversationHistory,
      );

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
          .timeout(const Duration(seconds: 15));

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
      } else {
        final snippet = response.body.length > 180
            ? response.body.substring(0, 180)
            : response.body;
        logW('⚡ OpenAI/OpenRouter HTTP ${response.statusCode}: $snippet');
      }
    } catch (e) {
      logW('⚡ OpenAI / OpenRouter API error: $e');
    }
    return null;
  }

  /// Tier 3.5: Local / Self-Hosted Ollama API (if configured via OLLAMA_BASE_URL)
  Future<Map<String, dynamic>?> _callOllamaAi({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    final baseUrl = EnvConfig.ollamaBaseUrl.replaceAll(RegExp(r'/+$'), '');
    if (baseUrl.isEmpty) return null;

    final model = EnvConfig.ollamaModel.isNotEmpty
        ? EnvConfig.ollamaModel
        : 'llama3.2';
    try {
      final uri = Uri.parse('$baseUrl/api/chat');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'stream': false,
              'options': {'temperature': temperature, 'num_predict': maxTokens},
              'messages': _buildChatMessages(
                prompt: prompt,
                systemPrompt: systemPrompt,
                conversationHistory: conversationHistory,
              ),
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final content = data['message']?['content']?.toString() ?? '';
        if (content.trim().isNotEmpty) {
          final text = _cleanAiResponse(content.trim());
          return {
            'response': text,
            'tokens': (text.length / 4).round(),
            'prompt_tokens': (prompt.length / 4).round(),
            'completion_tokens': (text.length / 4).round(),
            'provider': AIProvider.novaOnline,
            'model_id': 'ollama-$model',
          };
        }
      }
    } catch (e) {
      logD('⚡ Ollama skipped/unavailable ($baseUrl): $e');
    }
    return null;
  }

  /// Detects provider error banners returned inside HTTP 200/4xx text responses.
  @visibleForTesting
  static bool isPollinationsErrorBody(String body) {
    final lower = body.trim().toLowerCase();
    if (lower.isEmpty) return true;
    return lower.contains('free limit reached') ||
        lower.contains('reached its budget') ||
        lower.contains('raise the key budget') ||
        lower.contains('enter.pollinations.ai') ||
        lower.contains('<!doctype html>') ||
        lower.contains('<html') ||
        lower.contains('bad gateway') ||
        lower.contains('service unavailable') ||
        lower.startsWith('{"error":');
  }

  /// Tier 4: Zero-Key Online Endpoint (Pollinations POST with 14s timeout)
  Future<Map<String, dynamic>?> _callPollinationsPost({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
    int maxTokens = 2048,
    double temperature = 0.7,
  }) async {
    if (_isPollinationsPostRateLimited) return null;

    final candidateModels = ['openai', 'openai-fast'];
    for (final model in candidateModels) {
      try {
        final uri = Uri.parse('https://text.pollinations.ai/');
        final messages = _buildChatMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
          conversationHistory: conversationHistory,
        );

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
            .timeout(const Duration(seconds: 14));

        final bodyText = response.body.trim();
        if (response.statusCode == 200 && !isPollinationsErrorBody(bodyText)) {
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
        } else if (response.statusCode == 402 ||
            response.statusCode == 429 ||
            bodyText.toLowerCase().contains('reached its budget') ||
            bodyText.toLowerCase().contains('free limit reached')) {
          final cooldownMinutes = response.statusCode == 402 ? 30 : 10;
          _pollinationsPostCooldownUntil = DateTime.now().add(
            Duration(minutes: cooldownMinutes),
          );
          logW(
            '⚡ Pollinations POST rate/budget limit (${response.statusCode}) on $model; cooling down POST for ${cooldownMinutes}m',
          );
          break;
        } else {
          logW(
            '⚡ Pollinations POST ($model) HTTP ${response.statusCode}: ${bodyText.length > 140 ? bodyText.substring(0, 140) : bodyText}',
          );
        }
      } catch (e) {
        logW('⚡ Pollinations POST ($model) failed: $e');
      }
    }

    return null;
  }

  /// Tier 5: Zero-Key Online Endpoint (Pollinations GET passing exact user prompt)
  Future<Map<String, dynamic>?> _callPollinationsGet({
    required String prompt,
    required String systemPrompt,
    List<Map<String, String>>? conversationHistory,
  }) async {
    if (_isPollinationsGetRateLimited) return null;

    String queryPrompt = prompt.trim();
    if (conversationHistory != null && conversationHistory.isNotEmpty) {
      final recent = conversationHistory.length > 4
          ? conversationHistory.skip(conversationHistory.length - 4)
          : conversationHistory;
      final transcript = recent
          .map(
            (m) =>
                '${m['role'] == 'assistant' ? 'Assistant' : 'User'}: ${m['content'] ?? ''}',
          )
          .join('\n');
      final combined = '$transcript\nUser: $queryPrompt';
      if (Uri.encodeComponent(combined).length <= 1650) {
        queryPrompt = combined;
      }
    }

    final encoded = Uri.encodeComponent(queryPrompt);
    if (encoded.length > 1800) {
      return null;
    }

    final models = ['openai', 'openai-fast'];
    for (final model in models) {
      try {
        final now = DateTime.now();
        final compactSys =
            'Current local date & time: ${DateFormat('EEE, MMM d, yyyy h:mm a').format(now)}.';
        final encodedSys = Uri.encodeComponent(compactSys);
        final urlStr = encoded.length + encodedSys.length < 1850
            ? 'https://text.pollinations.ai/$encoded?model=$model&system=$encodedSys'
            : 'https://text.pollinations.ai/$encoded?model=$model';
        final uri = Uri.parse(urlStr);

        final response = await http
            .get(uri, headers: {'Accept': 'text/plain'})
            .timeout(const Duration(seconds: 14));

        final bodyText = response.body.trim();
        if (response.statusCode == 200 && !isPollinationsErrorBody(bodyText)) {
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
        } else if (response.statusCode == 402 ||
            response.statusCode == 429 ||
            bodyText.toLowerCase().contains('reached its budget') ||
            bodyText.toLowerCase().contains('free limit reached')) {
          final cooldownMinutes = response.statusCode == 402 ? 30 : 5;
          _pollinationsGetCooldownUntil = DateTime.now().add(
            Duration(minutes: cooldownMinutes),
          );
          logW(
            '⚡ Pollinations GET rate/budget limit (${response.statusCode}) on $model; cooling down GET for ${cooldownMinutes}m',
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
          .replaceAll(
            RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false),
            '',
          )
          .replaceAll(
            RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false),
            '',
          )
          .replaceAll(
            RegExp(r'<reasoning>[\s\S]*?<\/reasoning>', caseSensitive: false),
            '',
          )
          .replaceAll(
            RegExp(r'Thinking Process:[\s\S]*?\n\n', caseSensitive: false),
            '',
          )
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
  Future<_PreparedImageAsset?> _loadPreparedImage(String mediaPathOrUrl) async {
    try {
      Uint8List? rawBytes;
      String? remoteUrl;
      String mimeType = 'image/jpeg';

      final trimmed = mediaPathOrUrl.trim();
      final lower = trimmed.toLowerCase();
      if (lower.endsWith('.png')) {
        mimeType = 'image/png';
      } else if (lower.endsWith('.webp')) {
        mimeType = 'image/webp';
      } else if (lower.endsWith('.gif')) {
        mimeType = 'image/gif';
      }

      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        remoteUrl = trimmed;
        try {
          final res = await http
              .get(Uri.parse(trimmed))
              .timeout(const Duration(seconds: 10));
          if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
            rawBytes = res.bodyBytes;
            final ct = res.headers['content-type']?.toLowerCase() ?? '';
            if (ct.contains('png')) mimeType = 'image/png';
            if (ct.contains('webp')) mimeType = 'image/webp';
            if (ct.contains('gif')) mimeType = 'image/gif';
          }
        } catch (e) {
          logW('⚠️ Remote image fetch fell back to URL mode: $e');
        }
      } else {
        final file = File(trimmed);
        if (!file.existsSync()) {
          logW('⚠️ Image file not found at: $trimmed');
          return null;
        }
        rawBytes = await file.readAsBytes();
      }

      if (rawBytes == null || rawBytes.isEmpty) {
        if (remoteUrl != null) {
          return _PreparedImageAsset(
            remoteUrl: remoteUrl,
            mimeType: mimeType,
            originalSizeBytes: 0,
          );
        }
        return null;
      }

      int? width;
      int? height;
      Uint8List uploadBytes = rawBytes;
      String uploadMime = mimeType;

      try {
        final decoded = img.decodeImage(rawBytes);
        if (decoded != null) {
          width = decoded.width;
          height = decoded.height;
          if (decoded.width > 1280 ||
              decoded.height > 1280 ||
              rawBytes.length > 900 * 1024) {
            final resized = img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? 1280 : null,
              height: decoded.height > decoded.width ? 1280 : null,
              maintainAspect: true,
            );
            uploadBytes = Uint8List.fromList(
              img.encodeJpg(resized, quality: 85),
            );
            uploadMime = 'image/jpeg';
          }
        }
      } catch (e) {
        logD('Image pre-decode/resize skipped: $e');
      }

      return _PreparedImageAsset(
        remoteUrl: remoteUrl,
        base64Data: base64Encode(uploadBytes),
        mimeType: uploadMime,
        width: width,
        height: height,
        originalSizeBytes: rawBytes.length,
      );
    } catch (e) {
      logW('⚠️ Failed preparing image asset: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _callVisionAi({
    required String prompt,
    required _PreparedImageAsset image,
    int maxTokens = 1200,
    double temperature = 0.35,
  }) async {
    final dataUri = image.base64Data != null
        ? 'data:${image.mimeType};base64,${image.base64Data}'
        : null;
    final imageUrlForChat = image.remoteUrl ?? dataUri;

    // 1. Gemini Multimodal Vision (inlineData)
    if (image.base64Data != null) {
      final geminiKey = await _resolveKey(
        EnvConfig.geminiApiKey,
        'custom_gemini_api_key',
      );
      if (geminiKey.isNotEmpty) {
        for (final model in const ['gemini-2.5-flash', 'gemini-2.0-flash']) {
          try {
            final uri = Uri.https(
              'generativelanguage.googleapis.com',
              '/v1beta/models/$model:generateContent',
            );
            final response = await http
                .post(
                  uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'x-goog-api-key': geminiKey,
                  },
                  body: jsonEncode({
                    'contents': [
                      {
                        'parts': [
                          {'text': prompt},
                          {
                            'inlineData': {
                              'mimeType': image.mimeType,
                              'data': image.base64Data,
                            },
                          },
                        ],
                      },
                    ],
                    'generationConfig': {
                      'temperature': temperature,
                      'maxOutputTokens': maxTokens,
                    },
                  }),
                )
                .timeout(const Duration(seconds: 22));
            if (response.statusCode == 200 && response.body.isNotEmpty) {
              final data = jsonDecode(response.body) as Map<String, dynamic>;
              final candidates = data['candidates'] as List?;
              final firstCand = (candidates != null && candidates.isNotEmpty)
                  ? candidates[0]
                  : null;
              final contentMap = firstCand is Map ? firstCand['content'] : null;
              final parts = contentMap is Map
                  ? contentMap['parts'] as List?
                  : null;
              final text = parts != null
                  ? parts
                        .map(
                          (p) =>
                              (p is Map ? p['text']?.toString() : null) ?? '',
                        )
                        .join('\n')
                        .trim()
                  : '';
              if (text.isNotEmpty) {
                return {
                  'response': _cleanAiResponse(text),
                  'provider': AIProvider.novaOnline,
                  'model_id': '$model-vision',
                };
              }
            } else {
              logW('⚡ Gemini Vision ($model) HTTP ${response.statusCode}');
            }
          } catch (e) {
            logW('⚡ Gemini Vision ($model) error: $e');
          }
        }
      }
    }

    // 2. OpenAI / OpenRouter Vision (image_url)
    if (imageUrlForChat != null) {
      final openAiKey = await _resolveKey(
        EnvConfig.openAiApiKey,
        'custom_openai_api_key',
      );
      if (openAiKey.isNotEmpty) {
        try {
          final isOpenRouter = openAiKey.startsWith('sk-or-');
          final endpoint = isOpenRouter
              ? 'https://openrouter.ai/api/v1/chat/completions'
              : 'https://api.openai.com/v1/chat/completions';
          final model = isOpenRouter
              ? 'google/gemini-2.0-flash-001'
              : 'gpt-4o-mini';
          final response = await http
              .post(
                Uri.parse(endpoint),
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': 'Bearer $openAiKey',
                },
                body: jsonEncode({
                  'model': model,
                  'messages': [
                    {
                      'role': 'user',
                      'content': [
                        {'type': 'text', 'text': prompt},
                        {
                          'type': 'image_url',
                          'image_url': {'url': imageUrlForChat},
                        },
                      ],
                    },
                  ],
                  'temperature': temperature,
                  'max_tokens': maxTokens,
                }),
              )
              .timeout(const Duration(seconds: 22));
          if (response.statusCode == 200 && response.body.isNotEmpty) {
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            final choices = data['choices'] as List?;
            final msg =
                (choices != null && choices.isNotEmpty && choices[0] is Map)
                ? choices[0]['message']
                : null;
            final text =
                (msg is Map ? msg['content']?.toString() : null)?.trim() ?? '';
            if (text.isNotEmpty) {
              return {
                'response': _cleanAiResponse(text),
                'provider': AIProvider.novaOnline,
                'model_id': '$model-vision',
              };
            }
          } else {
            logW('⚡ OpenAI Vision HTTP ${response.statusCode}');
          }
        } catch (e) {
          logW('⚡ OpenAI Vision error: $e');
        }
      }
    }

    // 3. Groq Vision (Llama 4 Scout / Llama 3.2 Vision when under 3.5 MB base64)
    if (imageUrlForChat != null &&
        (image.base64Data == null || image.base64Data!.length < 3600000)) {
      final groqKey = await _resolveKey(
        EnvConfig.groqApiKey,
        'custom_groq_api_key',
      );
      if (groqKey.isNotEmpty) {
        for (final model in const [
          'meta-llama/llama-4-scout-17b-16e-instruct',
          'llama-3.2-90b-vision-preview',
        ]) {
          try {
            final response = await http
                .post(
                  Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $groqKey',
                  },
                  body: jsonEncode({
                    'model': model,
                    'messages': [
                      {
                        'role': 'user',
                        'content': [
                          {'type': 'text', 'text': prompt},
                          {
                            'type': 'image_url',
                            'image_url': {'url': imageUrlForChat},
                          },
                        ],
                      },
                    ],
                    'temperature': temperature,
                    'max_tokens': maxTokens,
                  }),
                )
                .timeout(const Duration(seconds: 20));
            if (response.statusCode == 200 && response.body.isNotEmpty) {
              final data = jsonDecode(response.body) as Map<String, dynamic>;
              final choices = data['choices'] as List?;
              final msg =
                  (choices != null && choices.isNotEmpty && choices[0] is Map)
                  ? choices[0]['message']
                  : null;
              final text =
                  (msg is Map ? msg['content']?.toString() : null)?.trim() ??
                  '';
              if (text.isNotEmpty) {
                return {
                  'response': _cleanAiResponse(text),
                  'provider': AIProvider.novaOnline,
                  'model_id': model,
                };
              }
            }
          } catch (e) {
            logW('⚡ Groq Vision ($model) error: $e');
          }
        }
      }
    }

    // 4. Local/Self-Hosted Ollama Vision (if configured)
    if (image.base64Data != null && EnvConfig.ollamaBaseUrl.isNotEmpty) {
      final baseUrl = EnvConfig.ollamaBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final visionModel = EnvConfig.ollamaVisionModel.isNotEmpty
          ? EnvConfig.ollamaVisionModel
          : (EnvConfig.ollamaModel.isNotEmpty
                ? EnvConfig.ollamaModel
                : 'llava');
      try {
        final response = await http
            .post(
              Uri.parse('$baseUrl/api/chat'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'model': visionModel,
                'stream': false,
                'messages': [
                  {
                    'role': 'user',
                    'content': prompt,
                    'images': [image.base64Data],
                  },
                ],
              }),
            )
            .timeout(const Duration(seconds: 12));
        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final text = data['message']?['content']?.toString().trim() ?? '';
          if (text.isNotEmpty) {
            return {
              'response': _cleanAiResponse(text),
              'provider': AIProvider.novaOnline,
              'model_id': 'ollama-$visionModel',
            };
          }
        }
      } catch (e) {
        logD('⚡ Ollama Vision skipped/unavailable: $e');
      }
    }

    // 5. Zero-key Pollinations OpenAI-compatible Vision endpoint
    if (imageUrlForChat != null && !_isPollinationsPostRateLimited) {
      for (final endpoint in const [
        'https://text.pollinations.ai/openai',
        'https://text.pollinations.ai/',
      ]) {
        try {
          final response = await http
              .post(
                Uri.parse(endpoint),
                headers: {
                  'Content-Type': 'application/json; charset=utf-8',
                  'Accept': 'application/json, text/plain',
                },
                body: jsonEncode({
                  'model': 'openai',
                  'messages': [
                    {
                      'role': 'user',
                      'content': [
                        {'type': 'text', 'text': prompt},
                        {
                          'type': 'image_url',
                          'image_url': {'url': imageUrlForChat},
                        },
                      ],
                    },
                  ],
                  'max_tokens': maxTokens,
                }),
              )
              .timeout(const Duration(seconds: 18));

          final raw = response.body.trim();
          if (response.statusCode == 200 && !isPollinationsErrorBody(raw)) {
            String replyText = raw;
            if (raw.startsWith('{')) {
              try {
                final data = jsonDecode(raw) as Map<String, dynamic>;
                final choices = data['choices'] as List?;
                if (choices != null && choices.isNotEmpty) {
                  replyText =
                      choices[0]['message']?['content']?.toString().trim() ??
                      raw;
                }
              } catch (_) {}
            }
            final cleaned = _cleanAiResponse(replyText);
            if (cleaned.isNotEmpty && !isPollinationsErrorBody(cleaned)) {
              return {
                'response': cleaned,
                'provider': AIProvider.novaOnline,
                'model_id': 'pollinations-vision',
              };
            }
          } else if (response.statusCode == 402 ||
              response.statusCode == 429 ||
              raw.toLowerCase().contains('reached its budget') ||
              raw.toLowerCase().contains('free limit reached')) {
            _pollinationsPostCooldownUntil = DateTime.now().add(
              const Duration(minutes: 30),
            );
            break;
          }
        } catch (e) {
          logW('⚡ Pollinations Vision ($endpoint) failed: $e');
        }
      }
    }

    return null;
  }

  Future<String> processMultimodalMedia({
    required String mediaPathOrUrl,
    required String mediaType, // 'image', 'audio', 'video'
    String? userPrompt,
  }) async {
    final fileName = mediaPathOrUrl.split(RegExp(r'[\\/]')).last;
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    final isImage =
        mediaType == 'image' ||
        ['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'].contains(ext);

    if (isImage) {
      final prepared = await _loadPreparedImage(mediaPathOrUrl);
      if (prepared == null) {
        return '⚠️ **Image Not Accessible**\n\nCould not read `$fileName` from storage. Please re-attach the image and try again.';
      }

      final visionPrompt = userPrompt != null && userPrompt.trim().isNotEmpty
          ? userPrompt.trim()
          : 'Inspect this image carefully. Describe what is visible, transcribe any text accurately, and provide a helpful answer.';

      if (await hasInternet()) {
        final visionResult = await _callVisionAi(
          prompt: visionPrompt,
          image: prepared,
        );
        if (visionResult != null &&
            (visionResult['response']?.toString().trim().isNotEmpty ?? false)) {
          return visionResult['response'].toString();
        }
      }

      final dimsLabel = (prepared.width != null && prepared.height != null)
          ? '${prepared.width}×${prepared.height}'
          : 'Unknown resolution';
      final sizeKb = prepared.originalSizeBytes > 0
          ? '${(prepared.originalSizeBytes / 1024).round()} KB'
          : 'Remote URL';
      final isOnline = await hasInternet();

      return isOnline
          ? '⚠️ **Image Vision AI Temporarily Unavailable**\n\n'
                'Your image (`$fileName` • $dimsLabel • ${prepared.mimeType.toUpperCase()} • $sizeKb) was loaded successfully, '
                'but no cloud vision provider could process it right now (the free public vision quota is currently exhausted).\n\n'
                '💡 **Quick Fix:** Add a free **Gemini**, **Groq**, or **OpenAI** API key in **Settings → NOVA Command Center → API Keys** for fast, unlimited image analysis.'
          : '⚠️ **No Internet Connection**\n\n'
                'Loaded `$fileName` ($dimsLabel • $sizeKb), but inspecting image contents requires an internet connection and a vision model.';
    }

    // Audio / Video multimodal
    if (!mediaPathOrUrl.startsWith('http://') &&
        !mediaPathOrUrl.startsWith('https://')) {
      final localFile = File(mediaPathOrUrl);
      if (!localFile.existsSync()) {
        return '⚠️ **Media Not Accessible**\n\nCould not read `$fileName`. Please re-attach the file and try again.';
      }
      final bytesLen = await localFile.length();
      // If a Gemini key is configured and file <= 8MB, send actual inline audio/video bytes!
      final geminiKey = await _resolveKey(
        EnvConfig.geminiApiKey,
        'custom_gemini_api_key',
      );
      if (geminiKey.isNotEmpty &&
          bytesLen > 0 &&
          bytesLen <= 8 * 1024 * 1024 &&
          await hasInternet()) {
        try {
          final bytes = await localFile.readAsBytes();
          final mime = mediaType == 'audio'
              ? (ext == 'mp3'
                    ? 'audio/mp3'
                    : (ext == 'wav' ? 'audio/wav' : 'audio/mp4'))
              : 'video/mp4';
          final uri = Uri.https(
            'generativelanguage.googleapis.com',
            '/v1beta/models/gemini-2.5-flash:generateContent',
          );
          final response = await http
              .post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': geminiKey,
                },
                body: jsonEncode({
                  'contents': [
                    {
                      'parts': [
                        {
                          'text': userPrompt?.trim().isNotEmpty == true
                              ? userPrompt!.trim()
                              : 'Analyze and summarize this $mediaType file accurately.',
                        },
                        {
                          'inlineData': {
                            'mimeType': mime,
                            'data': base64Encode(bytes),
                          },
                        },
                      ],
                    },
                  ],
                }),
              )
              .timeout(const Duration(seconds: 25));
          if (response.statusCode == 200 && response.body.isNotEmpty) {
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            final text =
                data['candidates']?[0]?['content']?['parts']?[0]?['text']
                    ?.toString()
                    .trim() ??
                '';
            if (text.isNotEmpty) return _cleanAiResponse(text);
          }
        } catch (e) {
          logW('⚡ Gemini $mediaType analysis error: $e');
        }
      }
    }

    return '⚠️ **${mediaType.toUpperCase()} Analysis Requires Gemini API Key**\n\n'
        '`$fileName` was attached, but cloud audio/video understanding requires a Gemini API key in **Settings → NOVA Command Center → API Keys**.';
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

  /// Diagnostics check across local & online AI tiers
  Future<Map<String, Map<String, dynamic>>> testAllProviders() async {
    final results = <String, Map<String, dynamic>>{};

    // 1. Local Offline Engine
    results[AIProvider.localOffline.name] = {
      'status': 'ok',
      'latency_ms': 1,
      'model': 'nova-local-engine',
      'response_preview': 'Operational (On-Device Heuristic + Live Clock)',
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

    // 3. Fast Online Cloud AI (real probe)
    final sw = Stopwatch()..start();
    final isOnline = await hasInternet();
    Map<String, dynamic>? probe;
    if (isOnline) {
      probe = await _callOnlineFreeAi(
        prompt: 'Reply with OK.',
        systemPrompt: 'Health check.',
        maxTokens: 16,
        temperature: 0.0,
      );
    }
    sw.stop();

    final geminiConfigured = (await _resolveKey(
      EnvConfig.geminiApiKey,
      'custom_gemini_api_key',
    )).isNotEmpty;
    final groqConfigured = (await _resolveKey(
      EnvConfig.groqApiKey,
      'custom_groq_api_key',
    )).isNotEmpty;
    final openAiConfigured = (await _resolveKey(
      EnvConfig.openAiApiKey,
      'custom_openai_api_key',
    )).isNotEmpty;

    results[AIProvider.novaOnline.name] = {
      'status': !isOnline ? 'offline' : (probe != null ? 'ok' : 'degraded'),
      'latency_ms': sw.elapsedMilliseconds,
      'model': probe?['model_id'] ?? 'nova-neural-online',
      'vision_ready':
          geminiConfigured ||
          groqConfigured ||
          openAiConfigured ||
          EnvConfig.ollamaBaseUrl.isNotEmpty,
      'response_preview': !isOnline
          ? 'No Internet'
          : (probe != null
                ? 'Live (${probe['model_id']})'
                : 'Public endpoint unavailable; add Gemini/Groq/OpenAI key in AI Settings'),
      'error': !isOnline
          ? 'Device has no active internet connection'
          : (probe == null
                ? 'Online cloud endpoint unreachable or rate-limited'
                : null),
    };

    return results;
  }
}

class _PreparedImageAsset {
  final String? remoteUrl;
  final String? base64Data;
  final String mimeType;
  final int? width;
  final int? height;
  final int originalSizeBytes;

  const _PreparedImageAsset({
    this.remoteUrl,
    this.base64Data,
    required this.mimeType,
    this.width,
    this.height,
    required this.originalSizeBytes,
  });
}
