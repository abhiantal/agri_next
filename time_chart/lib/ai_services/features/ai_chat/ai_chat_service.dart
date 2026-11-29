// ============================================================
// FILE: lib/ai_services/features/ai_chat/ai_chat_service.dart
// PURPOSE: Fast Conversational Intelligence Service (NOVA AI Engine)
// ARCHITECTURE: Multi-Tier Zero-Key + MemPalace + Offline Synthesis
// ============================================================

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

    // 2. High Performance NOVA system instruction (ChatGPT & Claude quality)
    final highPerformanceInstruction =
        'You are NOVA AI, a helpful, intelligent, and articulate assistant similar to ChatGPT and Claude.\n'
        '1. Direct & Helpful: Directly answer the user\'s question with high accuracy, clarity, and depth.\n'
        '2. Natural Tone: Be conversational, informative, and helpful without robotic rigidity or unnecessary jargon.\n'
        '3. Clean Formatting: Use clean markdown styling (bolding, lists, code blocks) where appropriate.\n'
        '4. Adaptability: If the user asks a simple factual question (e.g. geography, science, math, general trivia), answer it directly and accurately. If they ask for planning, coding, or detailed analysis, provide comprehensive, structured assistance.';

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
          maxTokens: 3000,
          contextType: 'unlimited_chat',
          aiUsageSource: 'unlimited_ai_chat_feature',
          allowOfflineFallback: false,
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

      // Generate intelligent local assistance fallback seamlessly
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

