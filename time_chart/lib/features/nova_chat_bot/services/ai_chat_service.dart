// lib/ai_services/features/ai_chat/services/ai_chat_service.dart
// ZERO-API UNLIMITED TOKEN BACKEND SERVICE

import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/ai_services/services/mempalace_service.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/widgets/logger.dart';

class AiChatService {
  static final AiChatService _instance = AiChatService._internal();
  factory AiChatService() => _instance;
  AiChatService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  final MemPalaceService _memPalace = MemPalaceService();

  /// Sends a message using Fast Online AI Engine + MemPalace Local Memory.
  /// Delivers fast, high-accuracy conversational intelligence.
  Future<AiChatMessage> sendMessage({
    required String prompt,
    String persona = 'NOVA AI',
    bool enableMemPalace = true,
    String? mediaPath,
    String? mediaType,
  }) async {
    // Fast check for internet connectivity
    final isOnline = await _aiService.hasInternet();
    if (!isOnline) {
      return AiChatMessage(
        id: 'msg_${DateTime.now().millisecondsSinceEpoch}_offline',
        text:
            '⚠️ **No Internet Connection**\n\nPlease connect to Wi-Fi or mobile data to chat with NOVA AI.',
        isUser: false,
        timestamp: DateTime.now(),
        provider: 'Offline',
        isError: true,
      );
    }

    String augmentedPrompt = prompt;
    bool memoryHit = false;

    // 1. MemPalace verbatim memory enrichment
    if (enableMemPalace && mediaPath == null) {
      try {
        String userId = '';
        try {
          userId = Supabase.instance.client.auth.currentUser?.id ?? '';
        } catch (_) {}

        if (userId.isNotEmpty) {
          final memories = await _memPalace.searchVerbatim(
            userId: userId,
            query: prompt,
            limit: 3,
          );
          if (memories.isNotEmpty) {
            memoryHit = true;
            final memoryContext = memories
                .map((m) => '• [${m.wing}/${m.room}] ${m.verbatimContent}')
                .join('\n');
            augmentedPrompt =
                'User Query: $prompt\n\n'
                '[Retrieved MemPalace Context (Verbatim Local Memory)]:\n'
                '$memoryContext\n\n'
                'Please answer using the user context where relevant.';
          }
        }
      } catch (e) {
        logW('MemPalace context lookup skipped: $e');
      }
    }

    // 2. Set permanent All-Time High Performance NOVA system instruction
    final highPerformanceInstruction =
        'You are NOVA AI — the premier, high-performance intelligence, reasoning, and productivity engine.\n'
        'Operating Mode: All-Time High Quality (Maximum accuracy, deep insight, and executive-level clarity).\n'
        '1. Accuracy & Truth: Deliver rigorous, fact-based, authoritative, and completely articulate answers.\n'
        '2. Clean Structure: Organize responses using clean bold section titles and logical, structured bullet points.\n'
        '3. Zero Fluff: Eliminate generic filler, pleasantries, or preamble. Deliver pure high-value signal and actionable steps.\n'
        '4. Flawless Formatting: Do NOT use raw HTML tags (<br>, <p>, <div>). Do NOT use markdown pipe tables — present structured information via bulleted hierarchies with bold terms.\n'
        '5. Maximum Impact: Provide strategic perspective, practical breakdowns, and clear next steps for every question.';

    try {
      String replyText;
      String provider = 'NOVA AI';

      // If media is attached, route to multimodal processor
      if (mediaPath != null && mediaPath.isNotEmpty) {
        replyText = await _aiService.processMultimodalMedia(
          mediaPathOrUrl: mediaPath,
          mediaType: mediaType ?? 'image',
          userPrompt: prompt.isNotEmpty ? prompt : null,
        );
        provider = 'NOVA Multimodal (${(mediaType ?? "media").toUpperCase()})';
      } else {
        // 3. Dispatch to Zero-API Universal AI router
        final response = await _aiService.generateResponse(
          prompt: augmentedPrompt,
          systemPrompt: highPerformanceInstruction,
          taskCategory: NovaTaskCategory.generalChat,
          temperature: 0.7,
          maxTokens: 1200,
          contextType: 'unlimited_chat',
          aiUsageSource: 'unlimited_ai_chat_feature',
          allowOfflineFallback: true,
        );

        replyText = response.isSuccess
            ? response.response
            : (response.response.isNotEmpty
                  ? response.response
                  : 'I encountered a temporary processing glitch, but I am ready for your next question.');
        provider = response.provider.name;
      }

      return AiChatMessage(
        id: 'msg_${DateTime.now().millisecondsSinceEpoch}_ai',
        text: AiMarkdownCleaner.clean(replyText),
        isUser: false,
        timestamp: DateTime.now(),
        provider: provider,
        fromMemPalace: memoryHit,
      );
    } catch (e, stack) {
      logE(
        'Error generating AI chat response: $e',
        error: e,
        stackTrace: stack,
      );

      final isOnline = await _aiService.hasInternet();
      if (!isOnline) {
        return AiChatMessage(
          id: 'msg_${DateTime.now().millisecondsSinceEpoch}_offline',
          text:
              '⚠️ **No Internet Connection**\n\nPlease connect to Wi-Fi or mobile data to chat with NOVA AI.',
          isUser: false,
          timestamp: DateTime.now(),
          provider: 'Offline',
          isError: true,
        );
      }

      // If user is connected to internet, generate local assistance fallback instead of false offline warning
      final fallbackText = NovaOfflineEngine().generateContextualFallback(
        taskCategory: NovaTaskCategory.generalChat,
        prompt: prompt,
        systemPrompt: highPerformanceInstruction,
      );

      return AiChatMessage(
        id: 'msg_${DateTime.now().millisecondsSinceEpoch}_local',
        text: AiMarkdownCleaner.clean(fallbackText),
        isUser: false,
        timestamp: DateTime.now(),
        provider: 'NOVA Local Assistant',
        fromMemPalace: memoryHit,
      );
    }
  }
}
