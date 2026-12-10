// ============================================================
// FILE: lib/ai_services/features/ai_chat/ai_chat_service.dart
// PURPOSE: Fast Conversational Intelligence Service (NOVA AI Engine)
// ARCHITECTURE: Multi-Tier Zero-Key + MemPalace + Offline Synthesis
// ============================================================

import 'dart:async';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/ai_services/services/mempalace_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/services/supabase_service.dart';
import 'package:time_chart/widgets/logger.dart';

class AiChatService {
  static final AiChatService _instance = AiChatService._internal();
  factory AiChatService() => _instance;
  AiChatService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  final MemPalaceService _memPalace = MemPalaceService();

  /// Sends a conversational turn directly to the live AI model with session history
  /// (ChatGPT-style multi-turn context, without offline fallback prompt templates).
  Future<AiChatMessage> sendMessage({
    required String prompt,
    String persona = 'NOVA AI',
    bool enableMemPalace = true,
    String? mediaPath,
    String? mediaType,
    List<AiChatMessage>? conversationHistory,
  }) async {
    String? memoryContext;
    bool memoryHit = false;

    // 1. Optional MemPalace verbatim context (kept in system context, never altering user prompt)
    if (enableMemPalace && mediaPath == null) {
      try {
        final userId = SupabaseService().tryClient?.auth.currentUser?.id ?? '';

        if (userId.isNotEmpty) {
          final memories = await _memPalace.searchVerbatim(
            userId: userId,
            query: prompt,
            limit: 3,
          );
          if (memories.isNotEmpty) {
            memoryHit = true;
            memoryContext = memories
                .map((m) => '• [${m.wing}/${m.room}] ${m.verbatimContent}')
                .join('\n');
          }
        }
      } catch (e) {
        logW('MemPalace context lookup skipped: $e');
      }
    }

    // 2. Clean ChatGPT-style system instruction + optional personal memory context
    final baseInstruction =
        'You are NOVA AI, a helpful, accurate, conversational assistant.\n'
        'Answer directly and clearly with clean markdown when helpful.';
    final effectiveInstruction =
        (memoryContext != null && memoryContext.isNotEmpty)
        ? '$baseInstruction\n\nRelevant saved user context (use only if helpful):\n$memoryContext'
        : baseInstruction;

    // 3. Build multi-turn message history (skip error notices, keep last 12 turns)
    final historyTurns = <Map<String, String>>[];
    if (conversationHistory != null && conversationHistory.isNotEmpty) {
      final filtered = conversationHistory.where(
        (m) =>
            m.text.trim().isNotEmpty &&
            !m.text.trimLeft().startsWith('⚠️') &&
            m.id.contains('_err') == false,
      );
      final recent = filtered.length > 12
          ? filtered.skip(filtered.length - 12)
          : filtered;
      for (final msg in recent) {
        historyTurns.add({
          'role': msg.isUser ? 'user' : 'assistant',
          'content': msg.text,
        });
      }
    }

    try {
      String replyText;
      String provider = 'NOVA AI';

      // If media is attached, route to multimodal vision/media processor
      if (mediaPath != null && mediaPath.isNotEmpty) {
        replyText = await _aiService.processMultimodalMedia(
          mediaPathOrUrl: mediaPath,
          mediaType: mediaType ?? 'image',
          userPrompt: prompt.isNotEmpty ? prompt : null,
        );
        provider = 'NOVA Multimodal (${(mediaType ?? "media").toUpperCase()})';
      } else {
        // 4. Live AI generation with full multi-turn context and NO offline fallback prompts
        final response = await _aiService.generateResponse(
          prompt: prompt,
          systemPrompt: effectiveInstruction,
          conversationHistory: historyTurns,
          taskCategory: NovaTaskCategory.generalChat,
          useCache: false,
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
                  : '⚠️ **Cloud AI Temporarily Unavailable**\n\nUnable to reach online AI right now. Please try again shortly.');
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

      final isMedia = mediaPath != null && mediaPath.isNotEmpty;
      final errorReply = isMedia
          ? '⚠️ **Media AI Temporarily Unavailable**\n\nCould not process the attached ${mediaType ?? 'media'} right now. Please verify your internet connection or add a Gemini / OpenAI / Groq API key in **AI Settings**.'
          : '⚠️ **Cloud AI Temporarily Unavailable**\n\nUnable to reach online AI right now. Please check your connection or configure an API key in **AI Settings**.';

      return AiChatMessage(
        id: 'msg_${DateTime.now().millisecondsSinceEpoch}_err',
        text: errorReply,
        isUser: false,
        timestamp: DateTime.now(),
        provider: 'NOVA AI',
        fromMemPalace: memoryHit,
      );
    }
  }
}

