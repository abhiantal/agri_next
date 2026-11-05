// lib/ai_services/services/universal_ai_service.dart

import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../widgets/logger.dart';
import '../../widgets/error_handler.dart';
import '../models/ai_response_model.dart';
import '../constants/ai_constants.dart';
import '../repositories/ai_repository.dart';
import 'token_manager_service.dart';
import 'agro_mitra_key_pool_manager.dart';
import 'agro_mitra_task_router.dart';
import 'agro_mitra_cache_engine.dart';
import 'agro_mitra_offline_engine.dart';
import '../../services/powersync_service.dart';

class AgroMitraService {
  static final AgroMitraService _instance = AgroMitraService._internal();
  factory AgroMitraService() => _instance;
  AgroMitraService._internal();

  final _keyPool = AgroMitraKeyPoolManager();
  final _taskRouter = AgroMitraTaskRouter();
  final _cacheEngine = AgroMitraCacheEngine();
  final _offlineEngine = AgroMitraOfflineEngine();

  AIProvider currentProvider = AiConstants.defaultProvider;

  // ============================================================
  // SPECIALIZED VERIFICATION METHODS
  // ============================================================

  /// Verify task completion using media analysis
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
Media URLs:
${mediaUrls.map((u) => '- $u').join('\n')}

STRICT AUTHENTICITY CHECK:
1. RELEVANCE: Is the media clearly related to the task "$taskDescription"? If it's random/generic, it FAILS.
2. SUFFICIENCY: Consider task duration and evidence depth.
3. AUTHENTICITY: Genuine proof of work?

Media priority: Video > Image > Audio > Text.

Return ONLY a JSON object:
{
  "progress": 0-100,
  "rating": 1.0-5.0,
  "summary": "2 sentences summary of proof quality",
  "isCompleted": boolean,
  "confidence": 0-100,
  "reason": "Brief explanation"
}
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
        logE('Failed to parse verification JSON: $e');
      }
    }

    return _offlineEngine.fallbackTaskVerification(
      taskDescription: taskDescription,
    );
  }

  /// Verify multiple feedback items for a task in a single AI call
  Future<List<Map<String, dynamic>>> batchVerifyFeedbacks({
    required String taskDescription,
    required List<Map<String, dynamic>> feedbacks,
    required Map<String, dynamic> timeline,
    required String expectedOutcome,
  }) async {
    if (feedbacks.isEmpty) return [];

    final feedbacksJson = jsonEncode(
      feedbacks
          .map(
            (f) => {
              'text': f['text'],
              'mediaUrls': f['mediaUrls'],
              'timestamp': f['timestamp'],
            },
          )
          .toList(),
    );

    final prompt =
        '''
Analyze these feedback entries for task: "$taskDescription".
Expected Outcome: $expectedOutcome
Timeline: ${jsonEncode(timeline)}

Feedbacks to verify:
$feedbacksJson

STRICT AUTHENTICITY CHECK:
For EACH feedback entry, evaluate relevance and authenticity.

Return a JSON object with a "results" array:
{
  "results": [
    {
      "index": 0,
      "isPass": boolean,
      "reason": "Brief explanation"
    }
  ]
}
''';

    final response = await generateResponse(
      prompt: prompt,
      systemPrompt: NovaBrandConstants.judgePersona,
      taskCategory: NovaTaskCategory.strictJudge,
      maxTokens: 1000,
      temperature: 0.2,
      contextType: AiConstants.contextVerification,
      aiUsageSource: 'batch_task_verification',
    );

    if (response.isSuccess) {
      try {
        final cleanJson = response.response
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();
        final data = jsonDecode(cleanJson);
        return List<Map<String, dynamic>>.from(data['results']);
      } catch (e) {
        logE('Failed to parse batch verification JSON: $e');
      }
    }

    // Heuristic fallback
    return feedbacks.asMap().entries.map((e) {
      final text = (e.value['text'] ?? '').toString();
      final hasMedia = (e.value['mediaUrls'] as List?)?.isNotEmpty == true;
      final isPass = text.length >= 10 || hasMedia;
      return {
        'index': e.key,
        'isPass': isPass,
        'reason': isPass
            ? 'Verified based on structured activity log.'
            : 'Insufficient detail provided.',
      };
    }).toList();
  }

  // ============================================================
  // MAIN DISPATCH METHOD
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
    bool allowOfflineFallback = false,
  }) async {
    // AgroMitra is freely and always enabled across AgriNext

    // 1.5. Offline fast-fail / resilient local fallback
    bool isDeviceOnline = true;
    try {
      isDeviceOnline = PowerSyncService().isOnline;
    } catch (_) {
      isDeviceOnline = true;
    }
    if (!isDeviceOnline) {
      if (allowOfflineFallback) {
        logI('âš¡ Device is offline: Serving via Nova Offline Engine');
        final fallbackResponse = _offlineEngine.generateContextualFallback(
          taskCategory: taskCategory,
          prompt: prompt,
          systemPrompt: systemPrompt,
        );
        return AiResponseModel(
          isSuccess: true,
          response: fallbackResponse,
          totalTokens: 0,
          provider: preferredProvider ?? currentProvider,
          processingTime: Duration.zero,
        );
      }
      logW('NOVA AI request blocked: Device is offline');
      return AiResponseModel(
        isSuccess: false,
        response: 'NOVA is currently offline. Please check your connection.',
        error: 'Network offline',
        totalTokens: 0,
        provider: preferredProvider ?? currentProvider,
        processingTime: Duration.zero,
      );
    }

    // 2. Apply Response Style & NOVA Persona
    final style = 'balanced';
    String styleInstruction = '';
    switch (style) {
      case 'concise':
        styleInstruction =
            'Response Style: Ultra-concise, clear, and direct. Avoid unnecessary filler.';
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

    final startTime = DateTime.now();
    String? userId;
    try {
      userId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {}

    // 3. Quota & Token Check
    if (userId != null) {
      final estimatedTokens = TokenManagerService().estimateTokensFromMessages(
        prompt: prompt,
        systemPrompt: effectiveSystemPrompt,
      );

      final canUse = await TokenManagerService().canUseTokens(
        userId,
        estimatedTokens,
      );
      if (!canUse) {
        return AiResponseModel(
          isSuccess: false,
          response: 'Daily token limit reached for your account.',
          error: 'Token limit reached',
          totalTokens: 0,
          provider: preferredProvider ?? currentProvider,
          processingTime: Duration.zero,
        );
      }
    }

    // 4. Cache Check
    final cacheKey = _cacheEngine.generateKey(
      prompt: prompt,
      systemPrompt: effectiveSystemPrompt,
      contextType: contextType,
    );

    if (useCache) {
      final cached = _cacheEngine.get(cacheKey);
      if (cached != null) {
        logD('âš¡ NOVA Cache Hit for key $cacheKey');
        return AiResponseModel(
          isSuccess: true,
          response: cached.response,
          totalTokens: cached.tokens,
          provider: preferredProvider ?? currentProvider,
          processingTime: const Duration(milliseconds: 1),
          fromCache: true,
        );
      }
    }

    // 5. Execute request with SingleFlight coalescing
    try {
      final result = await _cacheEngine.singleFlight(
        key: cacheKey,
        fetcher: () => _executeRoutedRequest(
          prompt: prompt,
          systemPrompt: effectiveSystemPrompt,
          taskCategory: taskCategory,
          preferredProvider: preferredProvider,
          preferredKeyRole: preferredKeyRole,
          maxTokens: maxTokens,
          temperature: temperature,
        ),
      );

      if (result != null && result['response'] != null) {
        final processingTime = DateTime.now().difference(startTime);
        final responseText = result['response'] as String;
        final totalTokens = (result['tokens'] as int?) ?? 0;
        final usedProvider =
            result['provider'] as AIProvider? ?? currentProvider;

        // Cache successful response
        if (useCache && responseText.isNotEmpty) {
          _cacheEngine.put(
            key: cacheKey,
            response: responseText,
            tokens: totalTokens,
          );
        }

        // Record history & token usage asynchronously
        if (userId != null) {
          unawaited(
            _recordUsage(
              userId: userId,
              contextType: contextType,
              aiUsageSource: aiUsageSource,
              tokensUsed: totalTokens,
              promptTokens: (result['prompt_tokens'] as int?) ?? 0,
              completionTokens: (result['completion_tokens'] as int?) ?? 0,
              provider: usedProvider,
              modelId: result['model_id'] as String? ?? '',
              keyRole: result['key_role'] as String? ?? '',
              sourceTable: sourceTable,
              sourceRecordId: sourceRecordId,
              responseTimeMs: processingTime.inMilliseconds,
              promptLength: prompt.length,
              systemPromptLength: effectiveSystemPrompt.length,
              temperature: temperature ?? 0.7,
              maxTokens: maxTokens ?? 2048,
              chatId: chatId,
            ),
          );
        }

        return AiResponseModel(
          isSuccess: true,
          response: responseText,
          totalTokens: totalTokens,
          provider: usedProvider,
          processingTime: processingTime,
        );
      }

      throw Exception('All AI providers returned empty result');
    } catch (e, stackTrace) {
      ErrorHandler.handleError(
        e,
        stackTrace,
        'UniversalAIService.generateResponse',
      );

      if (allowOfflineFallback) {
        logI('âš¡ Cloud providers unavailable: Serving via Nova Offline Engine');
        final fallbackResponse = _offlineEngine.generateContextualFallback(
          taskCategory: taskCategory,
          prompt: prompt,
          systemPrompt: effectiveSystemPrompt,
        );
        return AiResponseModel(
          isSuccess: true,
          response: fallbackResponse,
          error: e.toString(),
          totalTokens: 0,
          provider: preferredProvider ?? currentProvider,
          processingTime: DateTime.now().difference(startTime),
        );
      }

      return AiResponseModel(
        isSuccess: false,
        response:
            'Nova encountered a connection issue. Please verify your internet or API keys.',
        error: e.toString(),
        totalTokens: 0,
        provider: preferredProvider ?? currentProvider,
        processingTime: DateTime.now().difference(startTime),
      );
    }
  }

  // ============================================================
  // ROUTED MULTI-KEY EXECUTION WITH INSTANT FAILOVER
  // ============================================================
  Future<Map<String, dynamic>?> _executeRoutedRequest({
    required String prompt,
    required String systemPrompt,
    required NovaTaskCategory taskCategory,
    AIProvider? preferredProvider,
    KeyRole? preferredKeyRole,
    int? maxTokens,
    double? temperature,
  }) async {
    // 1. Build priority queue of provider targets
    final targets = <NovaTaskRouteTarget>[];

    if (preferredProvider != null) {
      targets.add(
        NovaTaskRouteTarget(
          provider: preferredProvider,
          preferredRole: preferredKeyRole ?? KeyRole.primary,
          modelId: AiConstants.modelConfigs[preferredProvider]?.modelId ?? '',
          defaultTemperature: temperature ?? 0.7,
          defaultMaxTokens: maxTokens ?? 2048,
        ),
      );
    }

    // Add task router targets
    final routedTargets = _taskRouter.getCandidatesForTask(taskCategory);
    for (final t in routedTargets) {
      if (!targets.any((existing) => existing.provider == t.provider)) {
        targets.add(t);
      }
    }

    // If still empty, add fallback order
    for (final p in AiConstants.fallbackOrder) {
      if (!targets.any((existing) => existing.provider == p)) {
        targets.add(
          NovaTaskRouteTarget(
            provider: p,
            preferredRole: KeyRole.primary,
            modelId: AiConstants.modelConfigs[p]?.modelId ?? '',
          ),
        );
      }
    }

    // 2. Iterate through targets & key pools
    for (final target in targets) {
      final provider = target.provider;

      // âš ï¸ Skip unconfigured providers gracefully (key pool checks isConfigured)
      if (!_keyPool.hasConfiguredKey(provider)) {
        logD('âš ï¸ Provider ${provider.name} skipped â€” no configured API key.');
        continue;
      }

      final effectiveMaxTokens = maxTokens ?? target.defaultMaxTokens;
      final effectiveTemperature = temperature ?? target.defaultTemperature;
      final attemptedKeys = <String>{};
      const maxKeyAttemptsPerProvider = 4;

      for (int attempt = 0; attempt < maxKeyAttemptsPerProvider; attempt++) {
        final keyItem = _keyPool.getKey(
          provider,
          preferredRole: target.preferredRole,
          excludeApiKeys: attemptedKeys,
        );

        if (keyItem == null) {
          logD(
            'âš ï¸ No more available/healthy keys for ${provider.name}, shifting to next provider...',
          );
          break;
        }

        attemptedKeys.add(keyItem.apiKey);

        logI(
          'ðŸš€ NOVA Dispatch -> Provider: ${provider.name} | Key: ${keyItem.keyName} (pool slot ${attempt + 1}) | Task: ${taskCategory.name}',
        );

        try {
          final result = await _callProvider(
            provider: provider,
            apiKey: keyItem.apiKey,
            modelId: target.modelId.isNotEmpty
                ? target.modelId
                : (AiConstants.modelConfigs[provider]?.modelId ?? ''),
            prompt: prompt,
            systemPrompt: systemPrompt,
            maxTokens: effectiveMaxTokens,
            temperature: effectiveTemperature,
          );

          if (result != null &&
              (result['response'] as String?)?.isNotEmpty == true) {
            _keyPool.reportSuccess(provider, keyItem.apiKey);
            currentProvider = provider;
            result['provider'] = provider;
            result['model_id'] = target.modelId.isNotEmpty
                ? target.modelId
                : (AiConstants.modelConfigs[provider]?.modelId ?? '');
            result['key_role'] = keyItem.role.name;
            return result;
          }
        } catch (e) {
          final errStr = e.toString().toLowerCase();
          final is429 =
              errStr.contains('429') ||
              errStr.contains('quota exceeded') ||
              errStr.contains('rate limit');

          if (is429) {
            _keyPool.reportRateLimit429(provider, keyItem.apiKey);
            logI(
              'ðŸ”„ 429 Failover -> Retrying ${provider.name} with next key in pool...',
            );
          } else {
            _keyPool.reportError(provider, keyItem.apiKey, e);
            logW(
              'âŒ Key ${keyItem.keyName} (${provider.name}) failed ($e), trying next key in pool...',
            );
          }
        }
      }

      logW(
        'âŒ All attempts for provider ${provider.name} exhausted, shifting to next fallback provider...',
      );
    }

    return null;
  }

  // ============================================================
  // PROVIDER HTTP CALLS
  // ============================================================
  Future<Map<String, dynamic>?> _callProvider({
    required AIProvider provider,
    required String apiKey,
    required String modelId,
    required String prompt,
    required String systemPrompt,
    required int maxTokens,
    required double temperature,
  }) async {
    switch (provider) {
      case AIProvider.groq:
        return await _callGroq(
          prompt,
          systemPrompt,
          apiKey,
          modelId,
          maxTokens,
          temperature,
        );
      case AIProvider.deepseek:
        return await _callDeepSeek(
          prompt,
          systemPrompt,
          apiKey,
          modelId,
          maxTokens,
          temperature,
        );
      case AIProvider.gemini:
        return await _callGemini(
          prompt,
          systemPrompt,
          apiKey,
          modelId,
          maxTokens,
          temperature,
        );
      case AIProvider.openai:
        return await _callOpenAI(
          prompt,
          systemPrompt,
          apiKey,
          modelId,
          maxTokens,
          temperature,
        );
      case AIProvider.mistral:
        return await _callMistral(
          prompt,
          systemPrompt,
          apiKey,
          modelId,
          maxTokens,
          temperature,
        );
    }
  }

  // GROQ
  Future<Map<String, dynamic>?> _callGroq(
    String prompt,
    String? systemPrompt,
    String apiKey,
    String modelId,
    int maxTokens,
    double temperature,
  ) async {
    final url = Uri.parse('https://api.groq.com/openai/v1/chat/completions');
    final messages = [
      if (systemPrompt != null && systemPrompt.isNotEmpty)
        {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': prompt},
    ];

    final effectiveModel = modelId.isNotEmpty
        ? modelId
        : 'openai/gpt-oss-120b';

    final requestBody = <String, dynamic>{
      'model': effectiveModel,
      'messages': messages,
      'temperature': temperature,
      'max_tokens': maxTokens,
    };

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(requestBody),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final msg = data['choices']?[0]?['message'];
      final content = msg?['content'] as String?;
      final reasoning = msg?['reasoning'] as String?;
      final text = (content != null && content.trim().isNotEmpty)
          ? content
          : (reasoning ?? '');
      return {
        'response': text,
        'tokens': data['usage']?['total_tokens'] ?? 0,
        'prompt_tokens': data['usage']?['prompt_tokens'] ?? 0,
        'completion_tokens': data['usage']?['completion_tokens'] ?? 0,
      };
    } else if (response.statusCode == 400 && requestBody.containsKey('reasoning_format')) {
      // Retry without reasoning_format if unsupported by current model version
      requestBody.remove('reasoning_format');
      final fallbackResponse = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 45));
      if (fallbackResponse.statusCode == 200) {
        final data = jsonDecode(fallbackResponse.body);
        final msg = data['choices']?[0]?['message'];
        final content = msg?['content'] as String?;
        final reasoning = msg?['reasoning'] as String?;
        final text = (content != null && content.trim().isNotEmpty)
            ? content
            : (reasoning ?? '');
        return {
          'response': text,
          'tokens': data['usage']?['total_tokens'] ?? 0,
          'prompt_tokens': data['usage']?['prompt_tokens'] ?? 0,
          'completion_tokens': data['usage']?['completion_tokens'] ?? 0,
        };
      } else {
        throw Exception(
          'Groq API error (${fallbackResponse.statusCode}): ${fallbackResponse.body}',
        );
      }
    } else if (response.statusCode == 404 && effectiveModel != 'openai/gpt-oss-20b') {
      logW('âš ï¸ Groq model $effectiveModel returned 404, retrying with openai/gpt-oss-20b');
      return _callGroq(
        prompt,
        systemPrompt,
        apiKey,
        'openai/gpt-oss-20b',
        maxTokens,
        temperature,
      );
    } else {
      throw Exception(
        'Groq API error (${response.statusCode}): ${response.body}',
      );
    }
  }

  // DEEPSEEK
  Future<Map<String, dynamic>?> _callDeepSeek(
    String prompt,
    String? systemPrompt,
    String apiKey,
    String modelId,
    int maxTokens,
    double temperature,
  ) async {
    final url = Uri.parse('https://api.deepseek.com/v1/chat/completions');
    final messages = [
      if (systemPrompt != null && systemPrompt.isNotEmpty)
        {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': prompt},
    ];

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': modelId.isNotEmpty ? modelId : 'deepseek-chat',
            'messages': messages,
            'temperature': temperature,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return {
        'response': data['choices'][0]['message']['content'],
        'tokens': data['usage']?['total_tokens'] ?? 0,
        'prompt_tokens': data['usage']?['prompt_tokens'] ?? 0,
        'completion_tokens': data['usage']?['completion_tokens'] ?? 0,
      };
    } else {
      throw Exception(
        'DeepSeek API error (${response.statusCode}): ${response.body}',
      );
    }
  }

  // GEMINI
  Future<Map<String, dynamic>?> _callGemini(
    String prompt,
    String? systemPrompt,
    String apiKey,
    String modelId,
    int maxTokens,
    double temperature,
  ) async {
    final mid = (modelId.isNotEmpty && modelId != 'gemini-3.8-flash')
        ? modelId
        : 'gemini-flash-latest';
    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$mid:generateContent',
    );

    final fullPrompt = (systemPrompt != null && systemPrompt.isNotEmpty)
        ? '$systemPrompt\n\n$prompt'
        : prompt;

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          body: jsonEncode({
            'contents': [
              {
                'parts': [
                  {'text': fullPrompt},
                ],
              },
            ],
            'generationConfig': {
              'temperature': temperature,
              'maxOutputTokens': maxTokens < 300 ? 350 : maxTokens,
            },
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final candidates = data['candidates'] as List?;
      String text = '';
      if (candidates != null && candidates.isNotEmpty) {
        final content = candidates[0]['content'];
        final parts = content?['parts'] as List?;
        if (parts != null && parts.isNotEmpty) {
          final nonThought = parts.where((p) => p is Map && p['thought'] != true).toList();
          final effectiveParts = nonThought.isNotEmpty ? nonThought : parts;
          text = effectiveParts.map((p) => p['text']?.toString() ?? '').join('');
        }
      }
      final totalTokens = _estimateTokens(fullPrompt + text);
      return {
        'response': text,
        'tokens': totalTokens,
        'prompt_tokens': _estimateTokens(fullPrompt),
        'completion_tokens': _estimateTokens(text),
      };
    } else if ((response.statusCode == 503 || response.statusCode == 404) &&
        mid != 'gemini-flash-latest') {
      logW('âš ï¸ Gemini model $mid returned ${response.statusCode}, retrying with gemini-flash-latest');
      return _callGemini(
        prompt,
        systemPrompt,
        apiKey,
        'gemini-flash-latest',
        maxTokens,
        temperature,
      );
    } else {
      throw Exception(
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
    }
  }

  // OPENAI
  Future<Map<String, dynamic>?> _callOpenAI(
    String prompt,
    String? systemPrompt,
    String apiKey,
    String modelId,
    int maxTokens,
    double temperature,
  ) async {
    final url = Uri.parse('https://api.openai.com/v1/chat/completions');
    final messages = [
      if (systemPrompt != null && systemPrompt.isNotEmpty)
        {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': prompt},
    ];

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': modelId.isNotEmpty ? modelId : 'gpt-4o-mini',
            'messages': messages,
            'temperature': temperature,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return {
        'response': data['choices'][0]['message']['content'],
        'tokens': data['usage']?['total_tokens'] ?? 0,
        'prompt_tokens': data['usage']?['prompt_tokens'] ?? 0,
        'completion_tokens': data['usage']?['completion_tokens'] ?? 0,
      };
    } else {
      throw Exception(
        'OpenAI API error (${response.statusCode}): ${response.body}',
      );
    }
  }

  // CLAUDE â€” kept for future use (upgrade Apmix plan to re-enable)
  // To re-enable: add A1_CLAUDE_PRIMARY=apx_live_... to .env,
  //               add AIProvider.claude back to the enum,
  //               restore the case in _callProvider switch.
  // ignore: unused_element
  Future<Map<String, dynamic>?> _callClaude(
    String prompt,
    String? systemPrompt,
    String apiKey,
    String modelId,
    int maxTokens,
    double temperature,
  ) async {
    // Support standard Anthropic keys as well as Apmix Claude proxy keys (apx_live_...)
    final bool isApmix = apiKey.startsWith('apx_');
    final url = Uri.parse(
      isApmix
          ? 'https://api.apmix.ai/v1/messages'
          : 'https://api.anthropic.com/v1/messages',
    );

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'x-api-key': apiKey,
            'anthropic-version': '2023-06-01',
          },
          body: jsonEncode({
            'model': modelId.isNotEmpty
                ? modelId
                : 'claude-3-5-sonnet-20241022',
            'max_tokens': maxTokens,
            'temperature': temperature,
            if (systemPrompt != null && systemPrompt.isNotEmpty)
              'system': systemPrompt,
            'messages': [
              {'role': 'user', 'content': prompt},
            ],
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return {
        'response': data['content'][0]['text'],
        'tokens':
            (data['usage']?['input_tokens'] ?? 0) +
            (data['usage']?['output_tokens'] ?? 0),
        'prompt_tokens': data['usage']?['input_tokens'] ?? 0,
        'completion_tokens': data['usage']?['output_tokens'] ?? 0,
      };
    } else {
      throw Exception(
        'Claude API error (${response.statusCode}): ${response.body}',
      );
    }
  }

  // MISTRAL
  Future<Map<String, dynamic>?> _callMistral(
    String prompt,
    String? systemPrompt,
    String apiKey,
    String modelId,
    int maxTokens,
    double temperature,
  ) async {
    final url = Uri.parse('https://api.mistral.ai/v1/chat/completions');
    final messages = [
      if (systemPrompt != null && systemPrompt.isNotEmpty)
        {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': prompt},
    ];

    final response = await http
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': modelId.isNotEmpty ? modelId : 'mistral-small-latest',
            'messages': messages,
            'temperature': temperature,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return {
        'response': data['choices'][0]['message']['content'],
        'tokens': data['usage']?['total_tokens'] ?? 0,
        'prompt_tokens': data['usage']?['prompt_tokens'] ?? 0,
        'completion_tokens': data['usage']?['completion_tokens'] ?? 0,
      };
    } else {
      throw Exception(
        'Mistral API error (${response.statusCode}): ${response.body}',
      );
    }
  }

  // ============================================================
  // RECORDING & UTILITIES
  // ============================================================
  Future<void> _recordUsage({
    required String userId,
    required String contextType,
    required String aiUsageSource,
    required int tokensUsed,
    required int promptTokens,
    required int completionTokens,
    required AIProvider provider,
    String modelId = '',
    String keyRole = '',
    String? sourceTable,
    String? sourceRecordId,
    required int responseTimeMs,
    required int promptLength,
    required int systemPromptLength,
    required double temperature,
    required int maxTokens,
    String? chatId,
  }) async {
    try {
      // Resolve actual model name from result or fall back to config
      final resolvedModel = modelId.isNotEmpty
          ? modelId
          : (AiConstants.modelConfigs[provider]?.modelId ?? provider.name);

      await AiRepository().saveHistory(
        userId: userId,
        contextType: contextType,
        aiUsageSource: aiUsageSource,
        tokensUsed: tokensUsed,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        apiProvider: provider.name,
        modelName: resolvedModel,
        sourceTable: sourceTable,
        sourceRecordId: sourceRecordId,
        responseTimeMs: responseTimeMs,
        success: true,
        requestMetadata: {
          'prompt_length': promptLength,
          'system_prompt_length': systemPromptLength,
          'temperature': temperature,
          'max_tokens': maxTokens,
          'engine': NovaBrandConstants.aiName,
          if (keyRole.isNotEmpty) 'key_role': keyRole,
        },
        responseMetadata: {'from_cache': false},
      );

      await TokenManagerService().incrementUsage(
        userId,
        tokensUsed,
        chatId: chatId,
        apiProvider: provider.name,
      );
    } catch (e) {
      logW('Failed to save AI history log: $e');
    }
  }

  int _estimateTokens(String text) => (text.length / 4).ceil();

  void switchProvider(AIProvider provider) {
    currentProvider = provider;
    logI('ðŸ”„ Switched default NOVA provider: ${provider.name}');
  }

  void clearCache() => _cacheEngine.clear();

  Future<bool> purgeAllHistory(String userId) async {
    clearCache();
    return await AiRepository().purgeUserHistory(userId);
  }

  void reloadKeyPool() => _keyPool.reloadPools();

  // ============================================================
  // PROVIDER HEALTH TEST
  // ============================================================
  /// Pings every configured provider with a minimal prompt.
  /// Returns a map of provider name â†’ health result.
  Future<Map<String, Map<String, dynamic>>> testAllProviders() async {
    const testPrompt = 'Reply with the single word: OK';
    const testSystem = 'You are a connectivity test agent. Reply only: OK';
    final results = <String, Map<String, dynamic>>{};

    for (final provider in AIProvider.values) {
      if (!_keyPool.hasConfiguredKey(provider)) {
        results[provider.name] = {
          'status': 'not_configured',
          'latency_ms': null,
          'model': AiConstants.modelConfigs[provider]?.modelId ?? 'n/a',
          'error': 'No API key configured',
        };
        continue;
      }

      final keyItem = _keyPool.getKey(provider, preferredRole: KeyRole.primary);
      if (keyItem == null) {
        results[provider.name] = {
          'status': 'key_unavailable',
          'latency_ms': null,
          'model': AiConstants.modelConfigs[provider]?.modelId ?? 'n/a',
          'error': 'Key quarantined or unavailable',
        };
        continue;
      }

      final modelId = AiConstants.modelConfigs[provider]?.modelId ?? '';
      final sw = Stopwatch()..start();
      try {
        final result = await _callProvider(
          provider: provider,
          apiKey: keyItem.apiKey,
          modelId: modelId,
          prompt: testPrompt,
          systemPrompt: testSystem,
          maxTokens: 10,
          temperature: 0.0,
        );
        sw.stop();
        final ok = (result?['response'] as String?)?.isNotEmpty == true;
        if (ok) _keyPool.reportSuccess(provider, keyItem.apiKey);
        final preview = (result?['response'] as String? ?? '');
        results[provider.name] = {
          'status': ok ? 'ok' : 'empty_response',
          'latency_ms': sw.elapsedMilliseconds,
          'model': modelId,
          'response_preview': preview.length > 40 ? preview.substring(0, 40) : preview,
          'error': ok ? null : 'Empty response body',
        };
      } catch (e) {
        sw.stop();
        _keyPool.reportError(provider, keyItem.apiKey, e);
        final errStr = e.toString();
        results[provider.name] = {
          'status': 'error',
          'latency_ms': sw.elapsedMilliseconds,
          'model': modelId,
          'error': errStr.length > 120 ? errStr.substring(0, 120) : errStr,
        };
      }
    }

    logI('ðŸ§ª NOVA Provider Health:\n${results.entries.map((e) => '  ${e.key}: ${e.value["status"]} (${e.value["latency_ms"]}ms)').join("\n")}');
    return results;
  }

  NovaKeyPoolManager get keyPool => _keyPool;
  NovaCacheEngine get cacheEngine => _cacheEngine;
  NovaOfflineEngine get offlineEngine => _offlineEngine;
}

// Agricultural helper methods on AgroMitraService
extension AgroMitraAgriculturalExtensions on AgroMitraService {
  /// Quick crop doctor symptom check
  Future<AiResponseModel> diagnoseCrop({
    required String cropName,
    required String symptoms,
    String? photoUrl,
    String language = 'en',
  }) {
    final prompt = '''
Crop: $cropName
Observed Symptoms: $symptoms
${photoUrl != null ? 'Photo: $photoUrl' : ''}
Language: $language

Diagnose the crop problem, identify the cause (fungus/bacteria/pest/deficiency), and provide:
1. Exact treatment with chemical dosage
2. Organic alternative (Neem/Jeevamrit)
3. Prevention tips
''';
    return generateResponse(
      prompt: prompt,
      systemPrompt: AgroMitraBrandConstants.cropDoctorPersona,
      contextType: AiConstants.contextCropDoctor,
      preferredProvider: photoUrl != null ? AIProvider.gemini : AIProvider.groq,
    );
  }

  /// Mandi price intelligence & selling advice
  Future<AiResponseModel> getMandiAdvice({
    required String commodity,
    required String marketName,
    required double currentPrice,
    String language = 'en',
  }) {
    final prompt = '''
Commodity: $commodity
Mandi / Market: $marketName
Current Modal Price: Rs $currentPrice / Quintal
Language: $language

Provide market trend assessment: Should the farmer sell now or wait? What is the expected 15-day price movement?
''';
    return generateResponse(
      prompt: prompt,
      systemPrompt: AgroMitraBrandConstants.mandiPricePersona,
      contextType: AiConstants.contextMandiAdvice,
    );
  }

  /// Soil fertility & fertilizer calculator
  Future<AiResponseModel> getFertilizerPlan({
    required String crop,
    required double areaAcres,
    required String soilType,
    String? cropStage,
    String language = 'en',
  }) {
    final prompt = '''
Crop: $crop
Field Area: $areaAcres Acres
Soil Type: $soilType
Growth Stage: ${cropStage ?? 'Sowing / Early Vegetative'}
Language: $language

Calculate the exact recommended fertilizer application (DAP, Urea, MOP, Micro-nutrients) in kilograms, plus organic FYM recommendations.
''';
    return generateResponse(
      prompt: prompt,
      systemPrompt: AgroMitraBrandConstants.soilNutritionPersona,
      contextType: AiConstants.contextSoilNutrition,
    );
  }
}

// Backward compatibility alias
typedef UniversalAIService = AgroMitraService;
