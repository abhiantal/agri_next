// ============================================================
// FILE: lib/features/notes/services/note_ai_service.dart
// PURPOSE: Dedicated Nova AI Service for Notes Module (Polish, Checklist Extraction,
//          Summaries, Brainstorming, and Smart Tagging)
// OPTIMIZATION:
//   - NovaCacheEngine deterministic response caching (0 tokens on hit)
//   - Input content truncation to avoid runaway token burns
//   - TokenManagerService token quota pre-flight verification
//   - Tight maxTokens constraints across all generation tasks
// ============================================================

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/widgets/logger.dart';

class NoteAIService extends ChangeNotifier {
  bool _isDisposed = false;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  static final NoteAIService _instance = NoteAIService._internal();
  factory NoteAIService() => _instance;
  NoteAIService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  final TokenManagerService _tokenManager = TokenManagerService();

  bool _isPolishing = false;
  bool _isExtractingTasks = false;
  bool _isSummarizing = false;
  bool _isBrainstorming = false;
  String? _lastError;

  bool get isPolishing => _isPolishing;
  bool get isExtractingTasks => _isExtractingTasks;
  bool get isSummarizing => _isSummarizing;
  bool get isBrainstorming => _isBrainstorming;
  bool get isLoading =>
      _isPolishing || _isExtractingTasks || _isSummarizing || _isBrainstorming;
  String? get lastError => _lastError;

  String? get _currentUserId => Supabase.instance.client.auth.currentUser?.id;

  double _resolveTemperature() {
    try {
      final aiSettings = SettingsProvider().ai;
      switch (aiSettings.responseStyle) {
        case ResponseStyle.concise:
          return 0.2;
        case ResponseStyle.detailed:
          return 0.7;
        case ResponseStyle.balanced:
          return 0.4;
      }
    } catch (_) {
      return 0.3;
    }
  }

  String _cleanAiResponse(String raw) {
    return AiMarkdownCleaner.clean(raw);
  }

  // ---------------------------------------------------------------------------
  // 1. FORMAT & POLISH MARKDOWN
  // ---------------------------------------------------------------------------
  Future<String?> polishMarkdown({
    required String content,
    String? noteTitle,
  }) async {
    final cleanContent = content.trim();
    if (cleanContent.isEmpty) return null;

    // Truncate to max 2500 chars to prevent massive token dumps
    final truncatedContent = cleanContent.length > 2500
        ? '${cleanContent.substring(0, 2500)}...'
        : cleanContent;

    // Cache Check
    final cacheKey =
        'note_polish_${truncatedContent.hashCode}_${noteTitle?.hashCode ?? 0}';
    final cached = NovaCacheEngine().get(cacheKey);
    if (cached != null) {
      logI('⚡ NoteAIService.polishMarkdown: Cache hit (0 tokens used)');
      return cached.response;
    }

    _isPolishing = true;
    _lastError = null;
    notifyListeners();

    try {
      final prompt =
          '''
Structure and polish the following note with high-clarity markdown headers, bullet hierarchy, and refined syntax without losing information:
${noteTitle != null && noteTitle.isNotEmpty ? 'Title: "$noteTitle"\n' : ''}
Content:
"$truncatedContent"

Return ONLY the polished markdown content.
''';

      const systemPrompt = 'You are Nova AI. Output only refined markdown.';

      final userId = _currentUserId;
      if (userId != null && userId.isNotEmpty) {
        final estimatedTokens = _tokenManager.estimateTokensFromMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
        );
        final canUse = await _tokenManager.canUseTokens(
          userId,
          estimatedTokens,
        );
        if (!canUse) {
          _lastError = 'Token limit reached. Please check your daily AI quota.';
          return null;
        }
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 500,
        temperature: _resolveTemperature(),
        contextType: AiConstants.contextSummary,
        aiUsageSource: 'note_polish',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final polished = _cleanAiResponse(response.response);
        NovaCacheEngine().put(key: cacheKey, response: polished, tokens: 180);
        return polished;
      } else {
        _lastError = response.error;
        return null;
      }
    } catch (e, st) {
      logE('Error polishing note with AI', error: e, stackTrace: st);
      _lastError = e.toString();
      return null;
    } finally {
      _isPolishing = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 2. EXTRACT ACTIONABLE CHECKLIST ITEMS
  // ---------------------------------------------------------------------------
  Future<List<String>> extractChecklist({required String content}) async {
    final cleanContent = content.trim();
    if (cleanContent.isEmpty) return [];

    final truncatedContent = cleanContent.length > 1800
        ? '${cleanContent.substring(0, 1800)}...'
        : cleanContent;

    final cacheKey = 'note_checklist_${truncatedContent.hashCode}';
    final cached = NovaCacheEngine().get(cacheKey);
    if (cached != null) {
      try {
        final list = jsonDecode(cached.response) as List? ?? [];
        logI('⚡ NoteAIService.extractChecklist: Cache hit (0 tokens used)');
        return list
            .map((item) => item.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
      } catch (_) {}
    }

    _isExtractingTasks = true;
    _lastError = null;
    notifyListeners();

    try {
      final prompt =
          '''
Extract 3 to 6 actionable checklist items from this note content:
"$truncatedContent"

Return ONLY a valid JSON array of strings: ["Item 1", "Item 2"]
''';

      const systemPrompt = 'Output only valid JSON array of strings.';

      final userId = _currentUserId;
      if (userId != null && userId.isNotEmpty) {
        final estimatedTokens = _tokenManager.estimateTokensFromMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
        );
        final canUse = await _tokenManager.canUseTokens(
          userId,
          estimatedTokens,
        );
        if (!canUse) {
          _lastError = 'Token limit reached.';
          return [];
        }
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 220,
        temperature: 0.2,
        contextType: AiConstants.contextSummary,
        aiUsageSource: 'note_checklist_extraction',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final raw = _cleanAiResponse(
          response.response,
        ).replaceAll('```json', '').replaceAll('```', '').trim();
        final list = jsonDecode(raw) as List? ?? [];
        final parsed = list
            .map((item) => item.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();

        NovaCacheEngine().put(
          key: cacheKey,
          response: jsonEncode(parsed),
          tokens: 100,
        );
        return parsed;
      }
      return [];
    } catch (e, st) {
      logE('Error extracting checklist with AI', error: e, stackTrace: st);
      _lastError = e.toString();
      return [];
    } finally {
      _isExtractingTasks = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 3. GENERATE EXECUTIVE SUMMARY
  // ---------------------------------------------------------------------------
  Future<String?> generateExecutiveSummary({
    required String content,
    String? noteTitle,
  }) async {
    final cleanContent = content.trim();
    if (cleanContent.isEmpty) return null;

    final truncatedContent = cleanContent.length > 1800
        ? '${cleanContent.substring(0, 1800)}...'
        : cleanContent;

    final cacheKey =
        'note_summary_${truncatedContent.hashCode}_${noteTitle?.hashCode ?? 0}';
    final cached = NovaCacheEngine().get(cacheKey);
    if (cached != null) {
      logI(
        '⚡ NoteAIService.generateExecutiveSummary: Cache hit (0 tokens used)',
      );
      return cached.response;
    }

    _isSummarizing = true;
    _lastError = null;
    notifyListeners();

    try {
      final prompt =
          '''
Create a crisp 2-3 bullet Executive Summary / TL;DR of this note:
${noteTitle != null && noteTitle.isNotEmpty ? 'Title: "$noteTitle"\n' : ''}
Content:
"$truncatedContent"

Return ONLY concise summary bullets.
''';

      const systemPrompt = 'Output concise executive summary bullets.';

      final userId = _currentUserId;
      if (userId != null && userId.isNotEmpty) {
        final estimatedTokens = _tokenManager.estimateTokensFromMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
        );
        final canUse = await _tokenManager.canUseTokens(
          userId,
          estimatedTokens,
        );
        if (!canUse) {
          _lastError = 'Token limit reached.';
          return null;
        }
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 180,
        temperature: 0.25,
        contextType: AiConstants.contextSummary,
        aiUsageSource: 'note_summary',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final summary = _cleanAiResponse(response.response);
        NovaCacheEngine().put(key: cacheKey, response: summary, tokens: 80);
        return summary;
      }
      return null;
    } catch (e, st) {
      logE('Error generating note summary with AI', error: e, stackTrace: st);
      _lastError = e.toString();
      return null;
    } finally {
      _isSummarizing = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 4. BRAINSTORM NEXT STEPS & INSIGHTS
  // ---------------------------------------------------------------------------
  Future<String?> brainstormNextSteps({
    required String content,
    required String noteTitle,
  }) async {
    final cleanContent = content.trim();
    final truncatedContent = cleanContent.length > 1200
        ? '${cleanContent.substring(0, 1200)}...'
        : cleanContent;

    final cacheKey =
        'note_brainstorm_${truncatedContent.hashCode}_${noteTitle.hashCode}';
    final cached = NovaCacheEngine().get(cacheKey);
    if (cached != null) {
      logI('⚡ NoteAIService.brainstormNextSteps: Cache hit (0 tokens used)');
      return cached.response;
    }

    _isBrainstorming = true;
    _lastError = null;
    notifyListeners();

    try {
      final prompt =
          '''
Note Title: "$noteTitle"
Content: "$truncatedContent"

Brainstorm 3 strategic next steps or extensions. Format as concise bullet points.
''';

      const systemPrompt =
          'Output structured next steps and strategic extensions.';

      final userId = _currentUserId;
      if (userId != null && userId.isNotEmpty) {
        final estimatedTokens = _tokenManager.estimateTokensFromMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
        );
        final canUse = await _tokenManager.canUseTokens(
          userId,
          estimatedTokens,
        );
        if (!canUse) {
          _lastError = 'Token limit reached.';
          return null;
        }
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 250,
        temperature: 0.4,
        contextType: AiConstants.contextSummary,
        aiUsageSource: 'note_brainstorm',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final brainstorm = _cleanAiResponse(response.response);
        NovaCacheEngine().put(key: cacheKey, response: brainstorm, tokens: 120);
        return brainstorm;
      }
      return null;
    } catch (e, st) {
      logE('Error brainstorming next steps with AI', error: e, stackTrace: st);
      _lastError = e.toString();
      return null;
    } finally {
      _isBrainstorming = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // 5. SUGGEST SMART TAGS
  // ---------------------------------------------------------------------------
  Future<List<String>> suggestTags({
    required String title,
    required String content,
  }) async {
    try {
      final cleanContent = content.trim();
      final truncatedContent = cleanContent.length > 800
          ? '${cleanContent.substring(0, 800)}...'
          : cleanContent;

      final cacheKey =
          'note_tags_${truncatedContent.hashCode}_${title.hashCode}';
      final cached = NovaCacheEngine().get(cacheKey);
      if (cached != null) {
        try {
          final list = jsonDecode(cached.response) as List? ?? [];
          return list
              .map((item) => item.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList();
        } catch (_) {}
      }

      final prompt =
          '''
Suggest 3 to 5 categorization tags for:
Title: "$title"
Content: "$truncatedContent"

Return ONLY a valid JSON array of tags with #: ["#Idea", "#Task"]
''';

      const systemPrompt = 'Output only valid JSON array of hashtag strings.';

      final userId = _currentUserId;
      if (userId != null && userId.isNotEmpty) {
        final estimatedTokens = _tokenManager.estimateTokensFromMessages(
          prompt: prompt,
          systemPrompt: systemPrompt,
        );
        final canUse = await _tokenManager.canUseTokens(
          userId,
          estimatedTokens,
          showSnackbar: false,
        );
        if (!canUse) return [];
      }

      final response = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        maxTokens: 80,
        temperature: 0.2,
        contextType: AiConstants.contextGeneration,
        aiUsageSource: 'note_tag_suggestion',
        allowOfflineFallback: true,
      );

      if (response.isSuccess && response.response.trim().isNotEmpty) {
        final raw = _cleanAiResponse(
          response.response,
        ).replaceAll('```json', '').replaceAll('```', '').trim();
        final list = jsonDecode(raw) as List? ?? [];
        final tags = list
            .map((item) => item.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();

        NovaCacheEngine().put(
          key: cacheKey,
          response: jsonEncode(tags),
          tokens: 40,
        );
        return tags;
      }
      return [];
    } catch (e) {
      logW('Failed to suggest note tags: $e');
      return [];
    }
  }
}
