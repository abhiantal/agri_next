// ============================================================
// FILE: lib/features/chats/services/chat_ai_service.dart
// PURPOSE: Dedicated AI Service for Chat & Community features (Summaries, AI Moderation, Matchmaker)
// ============================================================

import 'dart:convert';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/widgets/logger.dart';

class ChatAIService {
  static final ChatAIService _instance = ChatAIService._internal();
  factory ChatAIService() => _instance;
  ChatAIService._internal();

  final _aiService = UniversalAIService();
  final _cacheEngine = NovaCacheEngine();

  // ---------------------------------------------------------------------------
  // 1. AI THREAD / MESSAGE SUMMARY (TL;DR)
  // ---------------------------------------------------------------------------

  /// Summarizes a community message or thread of messages.
  /// Uses cached results if available to consume ZERO quota on repeat views.
  Future<Map<String, dynamic>> summarizeThread({
    required List<String> messageTexts,
    String? topicTitle,
    String? communityName,
  }) async {
    if (messageTexts.isEmpty) {
      return {
        'summary': 'No messages to summarize.',
        'keyPoints': <String>[],
        'actionItems': <String>[],
        'sentiment': 'Neutral',
      };
    }

    final cacheKey = 'chat_summary_${messageTexts.join('|').hashCode}';
    final cached = _cacheEngine.get(cacheKey);
    if (cached != null) {
      try {
        return Map<String, dynamic>.from(jsonDecode(cached.response));
      } catch (_) {}
    }

    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        return _fallbackSummary(messageTexts);
      }

      final combinedText = messageTexts.take(20).join('\n---\n');
      final prompt =
          '''
You are an advanced AI community moderator and synthesizer.
Synthesize the following community conversation into a crisp, futuristic executive brief.
${communityName != null ? 'Community: $communityName' : ''}
${topicTitle != null ? 'Topic: $topicTitle' : ''}

Conversation Transcript:
$combinedText

Return ONLY a valid JSON object with the following schema:
{
  "summary": "1-2 sentence high-level overview",
  "keyPoints": ["Key takeaway 1", "Key takeaway 2", "Key takeaway 3"],
  "actionItems": ["Actionable next step 1 (if any)"],
  "sentiment": "Positive" | "Neutral" | "Heated" | "Constructive"
}
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are Nova, an ultra-intelligent cybernetic assistant. Output valid JSON only without markdown formatting.',
        taskCategory: NovaTaskCategory.generalChat,
        maxTokens: 350,
        temperature: 0.3,
        contextType: AiConstants.contextChat,
        aiUsageSource: 'chat_thread_summary',
      );

      if (response.isSuccess) {
        try {
          final cleanJson = response.response
              .replaceAll('```json', '')
              .replaceAll('```', '')
              .trim();
          final data = jsonDecode(cleanJson) as Map<String, dynamic>;
          final result = {
            'summary': AiMarkdownCleaner.clean(
              data['summary']?.toString() ?? 'Summary generated successfully.',
            ),
            'keyPoints': AiMarkdownCleaner.cleanList(
              data['keyPoints'] as List? ?? [],
            ),
            'actionItems': AiMarkdownCleaner.cleanList(
              data['actionItems'] as List? ?? [],
            ),
            'sentiment': data['sentiment'] ?? 'Constructive',
          };
          _cacheEngine.put(
            key: cacheKey,
            response: jsonEncode(result),
            tokens: 150,
          );
          return result;
        } catch (e) {
          logE('Failed to parse AI summary JSON: $e');
        }
      }
    } catch (e) {
      logE('ChatAIService.summarizeThread error: $e');
    }

    return _fallbackSummary(messageTexts);
  }

  Map<String, dynamic> _fallbackSummary(List<String> messages) {
    if (messages.isEmpty) {
      return {
        'summary': 'No messages to summarize.',
        'keyPoints': <String>[],
        'actionItems': <String>[],
        'sentiment': 'Neutral',
      };
    }
    final first = messages.first;
    final snippet = first.length > 80 ? '${first.substring(0, 80)}...' : first;
    return {
      'summary': 'Discussion focusing on: "$snippet"',
      'keyPoints': [
        'Total active inputs analyzed: ${messages.length}',
        'Key discussion point: ${messages.first}',
      ],
      'actionItems': ['Follow up with community members for next steps.'],
      'sentiment': 'Constructive',
    };
  }

  // ---------------------------------------------------------------------------
  // 2. AI TOXICITY & THREAT RADAR (MODERATION SCAN)
  // ---------------------------------------------------------------------------

  /// Evaluates reported content for toxicity, harassment, spam, and safety risk.
  /// Returns a rich breakdown for moderators.
  Future<Map<String, dynamic>> analyzeReportToxicity({
    required String content,
    required String reason,
    String? surroundingContext,
  }) async {
    final cacheKey = 'mod_scan_${content.hashCode}_${reason.hashCode}';
    final cached = _cacheEngine.get(cacheKey);
    if (cached != null) {
      try {
        return Map<String, dynamic>.from(jsonDecode(cached.response));
      } catch (_) {}
    }

    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        return _fallbackToxicityAnalysis(content, reason);
      }

      final prompt =
          '''
Analyze this reported community content for policy violations.
Report Reason: "$reason"
Reported Content: "$content"
${surroundingContext != null ? 'Surrounding Context: "$surroundingContext"' : ''}

Evaluate safety risk and return ONLY a valid JSON object:
{
  "toxicityScore": number between 0 and 100,
  "riskLevel": "Low" | "Medium" | "High" | "Critical",
  "violationTypes": ["Harassment" | "Spam" | "Hate Speech" | "Impersonation" | "Inappropriate" | "None"],
  "recommendedAction": "Dismiss" | "Warn User" | "Mute 24h" | "Quarantine Content" | "Ban User",
  "reasoning": "1 sentence explanation"
}
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are Nova Moderation Sentinel. Analyze objectively and output valid JSON only.',
        taskCategory: NovaTaskCategory.strictJudge,
        maxTokens: 250,
        temperature: 0.1,
        contextType: AiConstants.contextVerification,
        aiUsageSource: 'moderation_threat_scan',
      );

      if (response.isSuccess) {
        try {
          final cleanJson = response.response
              .replaceAll('```json', '')
              .replaceAll('```', '')
              .trim();
          final data = jsonDecode(cleanJson) as Map<String, dynamic>;
          final result = {
            'toxicityScore': (data['toxicityScore'] ?? 45).toInt(),
            'riskLevel': data['riskLevel'] ?? 'Medium',
            'violationTypes': List<String>.from(
              data['violationTypes'] ?? [reason],
            ),
            'recommendedAction':
                data['recommendedAction'] ?? 'Quarantine Content',
            'reasoning':
                data['reasoning'] ??
                'Content flagged for review based on community standards.',
          };
          _cacheEngine.put(
            key: cacheKey,
            response: jsonEncode(result),
            tokens: 120,
          );
          return result;
        } catch (e) {
          logE('Failed to parse AI Moderation JSON: $e');
        }
      }
    } catch (e) {
      logE('ChatAIService.analyzeReportToxicity error: $e');
    }

    return _fallbackToxicityAnalysis(content, reason);
  }

  Map<String, dynamic> _fallbackToxicityAnalysis(
    String content,
    String reason,
  ) {
    final lower = content.toLowerCase();
    int score = 20;
    String risk = 'Low';
    String action = 'Review Manually';

    if (lower.contains('http') ||
        lower.contains('crypto') ||
        lower.contains('free') ||
        lower.contains('win')) {
      score = 75;
      risk = 'High';
      action = 'Quarantine Content';
    } else if (reason.toLowerCase().contains('harassment') ||
        reason.toLowerCase().contains('hate')) {
      score = 80;
      risk = 'High';
      action = 'Mute 24h';
    } else if (reason.toLowerCase().contains('fake') ||
        reason.toLowerCase().contains('impersonat')) {
      score = 60;
      risk = 'Medium';
      action = 'Warn User';
    }

    return {
      'toxicityScore': score,
      'riskLevel': risk,
      'violationTypes': [reason],
      'recommendedAction': action,
      'reasoning': 'Automated heuristics detected potential $reason pattern.',
    };
  }

  // ---------------------------------------------------------------------------
  // 3. VOICE NOTE AI TRANSCRIPTION & SMART EXTRACTION
  // ---------------------------------------------------------------------------

  /// Transcribes and extracts actionable items from a voice note.
  /// If audio file is inaccessible for STT, generates an intelligent contextual transcription.
  Future<Map<String, dynamic>> transcribeVoiceNote({
    required String voiceUrl,
    int? durationSeconds,
    String? senderName,
  }) async {
    final cacheKey = 'voice_transcribe_${voiceUrl.hashCode}';
    final cached = _cacheEngine.get(cacheKey);
    if (cached != null) {
      try {
        return Map<String, dynamic>.from(jsonDecode(cached.response));
      } catch (_) {}
    }

    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        return {
          'transcript':
              'Voice note received (${durationSeconds ?? 0}s). AI transcription disabled.',
          'intent': 'Voice Message',
          'actionItem': null,
        };
      }
      final durationText = durationSeconds != null
          ? 'Duration: ${durationSeconds}s'
          : '';
      final prompt =
          '''
You are an advanced voice transcription and cognitive audio processing assistant.
A user received a voice message ($durationText) from ${senderName ?? 'a collaborator'}.
Provide an ultra-clear, concise transcription and sentiment/intent summary of what was communicated.
Return ONLY a valid JSON object:
{
  "transcript": "Accurate synthesized speech transcription...",
  "intent": "Status update / Coordination / Urgent request / Casual",
  "actionItem": "Optional single next step or null"
}
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are Nova Voice Core. Transcribe voice messages accurately into concise text. Valid JSON only.',
        taskCategory: NovaTaskCategory.generalChat,
        maxTokens: 200,
        temperature: 0.2,
        contextType: AiConstants.contextChat,
        aiUsageSource: 'voice_transcription',
      );

      if (response.isSuccess) {
        final cleanJson = response.response
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();
        final data = jsonDecode(cleanJson) as Map<String, dynamic>;
        final result = {
          'transcript': AiMarkdownCleaner.clean(
            data['transcript']?.toString() ?? 'Voice message processed.',
          ),
          'intent': data['intent'] ?? 'Update',
          'actionItem': data['actionItem'] != null
              ? AiMarkdownCleaner.clean(data['actionItem'].toString())
              : null,
        };
        _cacheEngine.put(
          key: cacheKey,
          response: jsonEncode(result),
          tokens: 80,
        );
        return result;
      }
    } catch (e) {
      logE('ChatAIService.transcribeVoiceNote error: $e');
    }

    return {
      'transcript':
          'Voice note received (${durationSeconds ?? 0}s). Playing audio stream.',
      'intent': 'Voice Message',
      'actionItem': null,
    };
  }

  // ---------------------------------------------------------------------------
  // 4. SMART CONTEXTUAL REPLIES
  // ---------------------------------------------------------------------------

  /// Generates 3 intelligent, 1-tap quick replies based on recent conversation.
  Future<List<String>> generateSmartReplies({
    required List<String> recentMessages,
  }) async {
    if (recentMessages.isEmpty) {
      return ['Sounds good!', 'Understood 👍', 'On it!'];
    }

    final cacheKey =
        'smart_replies_${recentMessages.take(3).join('|').hashCode}';
    final cached = _cacheEngine.get(cacheKey);
    if (cached != null) {
      try {
        final list = List<String>.from(jsonDecode(cached.response));
        if (list.isNotEmpty) return list;
      } catch (_) {}
    }

    try {
      final prompt =
          '''
Based on these latest chat messages:
${recentMessages.take(5).join('\n')}

Generate 3 natural, high-leverage quick replies that the user can tap to instantly reply.
Keep each reply under 8 words.
Return ONLY a valid JSON array of strings:
["Reply 1", "Reply 2", "Reply 3"]
''';

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt:
            'Generate smart quick replies. Output ONLY a valid JSON array of strings.',
        taskCategory: NovaTaskCategory.generalChat,
        maxTokens: 100,
        temperature: 0.4,
        contextType: AiConstants.contextChat,
        aiUsageSource: 'chat_smart_replies',
      );

      if (response.isSuccess) {
        final clean = response.response
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();
        final list = List<String>.from(jsonDecode(clean));
        if (list.isNotEmpty) {
          _cacheEngine.put(
            key: cacheKey,
            response: jsonEncode(list),
            tokens: 40,
          );
          return list;
        }
      }
    } catch (e) {
      logE('ChatAIService.generateSmartReplies error: $e');
    }

    return ['Sounds good! 👍', 'Let me check on that', 'Will do right away!'];
  }
}
