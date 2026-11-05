// ============================================================
// FILE: lib/features/study_notes/studybook/services/study_ai_history_service.dart
// PURPOSE: Local SQLite AI History Bridge for StudyBook (AI Tutor, Exam Prep & Notes)
// MODULE: StudyBook Academic Learning System & AI Engine
// ============================================================

import 'package:uuid/uuid.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/features/nova_chat_bot/services/ai_chat_history_service.dart';
import 'package:time_chart/widgets/logger.dart';

enum StudyAiCategory {
  explain,
  summary,
  recall,
  examPractice,
  masterNotes,
  generalChat,
}

class StudyAiHistoryEntry {
  final AiChatSession session;
  final AiChatMessage? userPromptMessage;
  final AiChatMessage? aiResponseMessage;
  final StudyAiCategory category;

  const StudyAiHistoryEntry({
    required this.session,
    this.userPromptMessage,
    this.aiResponseMessage,
    required this.category,
  });

  String get title => session.title;
  String get preview => session.preview;
  DateTime get timestamp => session.updatedAt;

  String get categoryLabel {
    switch (category) {
      case StudyAiCategory.explain:
        return 'Concept Explanation';
      case StudyAiCategory.summary:
        return 'Revision Summary';
      case StudyAiCategory.recall:
        return 'Active Recall';
      case StudyAiCategory.examPractice:
        return 'Exam Practice Test';
      case StudyAiCategory.masterNotes:
        return 'Master Topic Notes';
      case StudyAiCategory.generalChat:
        return 'AI Chat';
    }
  }

  String get categoryCode {
    switch (category) {
      case StudyAiCategory.explain:
        return 'EXPLAIN';
      case StudyAiCategory.summary:
        return 'SUMMARY';
      case StudyAiCategory.recall:
        return 'RECALL';
      case StudyAiCategory.examPractice:
        return 'EXAM TEST';
      case StudyAiCategory.masterNotes:
        return 'MASTER NOTES';
      case StudyAiCategory.generalChat:
        return 'CHAT';
    }
  }
}

class StudyAiHistoryService {
  static final StudyAiHistoryService _instance =
      StudyAiHistoryService._internal();
  factory StudyAiHistoryService() => _instance;
  StudyAiHistoryService._internal();

  final AiChatHistoryService _historyService = AiChatHistoryService();

  /// Save an AI Tutor interaction (Explain, Summary, or Active Recall) to local SQLite
  Future<void> recordTutorInteraction({
    required String action, // 'explain', 'summarize', 'recall'
    required String prompt,
    required String response,
    String? topicName,
    String? subjectName,
  }) async {
    try {
      String prefix = '[Explain]';
      String persona = 'StudyBook AI Tutor - Explain';
      if (action == 'summarize') {
        prefix = '[Summary]';
        persona = 'StudyBook AI Tutor - Summary';
      } else if (action == 'recall') {
        prefix = '[Active Recall]';
        persona = 'StudyBook AI Tutor - Recall';
      }

      final cleanTopic =
          topicName ??
          (prompt.length > 36 ? '${prompt.substring(0, 36)}...' : prompt);
      final sessionTitle = '$prefix $cleanTopic';

      final session = await _historyService.createSession(
        title: sessionTitle,
        persona: persona,
        isMemPalaceActive: true,
      );

      final now = DateTime.now();

      // 1. User Prompt Message
      await _historyService.saveMessage(
        sessionId: session.id,
        message: AiChatMessage(
          id: const Uuid().v4(),
          text: prompt,
          isUser: true,
          timestamp: now,
          provider: 'local_studybook',
        ),
      );

      // 2. AI Response Message
      await _historyService.saveMessage(
        sessionId: session.id,
        message: AiChatMessage(
          id: const Uuid().v4(),
          text: response,
          isUser: false,
          timestamp: now.add(const Duration(milliseconds: 100)),
          provider: 'studybook_tutor',
        ),
      );

      logI('💾 Stored StudyBook Tutor history locally: ${session.id}');
    } catch (e) {
      logW('⚠️ Failed to store Tutor AI history locally: $e');
    }
  }

  /// Save an Exam Practice Test or Master Notes interaction to local SQLite
  Future<void> recordExamInteraction({
    required String type, // 'exam_practice' or 'master_notes'
    required String topic,
    required String prompt,
    required String responseText,
    String? subjectName,
    int? questionCount,
  }) async {
    try {
      final isExam = type == 'exam_practice';
      final prefix = isExam
          ? '[Practice Test${questionCount != null ? ' ($questionCount Qs)' : ''}]'
          : '[Master Notes]';
      final persona = isExam
          ? 'StudyBook Exam Prep - Test'
          : 'StudyBook Exam Prep - Master Notes';

      final cleanTopic = topic.length > 38
          ? '${topic.substring(0, 38)}...'
          : topic;
      final sessionTitle = '$prefix $cleanTopic';

      final session = await _historyService.createSession(
        title: sessionTitle,
        persona: persona,
        isMemPalaceActive: true,
      );

      final now = DateTime.now();

      // 1. User Prompt
      await _historyService.saveMessage(
        sessionId: session.id,
        message: AiChatMessage(
          id: const Uuid().v4(),
          text: prompt,
          isUser: true,
          timestamp: now,
          provider: 'local_studybook',
        ),
      );

      // 2. AI Generated Questions or Master Notes
      await _historyService.saveMessage(
        sessionId: session.id,
        message: AiChatMessage(
          id: const Uuid().v4(),
          text: responseText,
          isUser: false,
          timestamp: now.add(const Duration(milliseconds: 100)),
          provider: 'studybook_exam',
        ),
      );

      logI('💾 Stored StudyBook Exam history locally: ${session.id}');
    } catch (e) {
      logW('⚠️ Failed to store Exam AI history locally: $e');
    }
  }

  /// Load all historical sessions from local SQLite, tagged with their categories
  Future<List<StudyAiHistoryEntry>> getAllHistory({
    String filter = 'all', // 'all', 'tutor', 'exam'
    String searchQuery = '',
  }) async {
    try {
      final sessions = await _historyService.getSessions();
      final entries = <StudyAiHistoryEntry>[];

      for (final s in sessions) {
        final cat = _detectCategory(s.persona, s.title);

        // Filter check
        if (filter == 'tutor') {
          if (cat != StudyAiCategory.explain &&
              cat != StudyAiCategory.summary &&
              cat != StudyAiCategory.recall) {
            continue;
          }
        } else if (filter == 'exam') {
          if (cat != StudyAiCategory.examPractice &&
              cat != StudyAiCategory.masterNotes) {
            continue;
          }
        }

        // Search check
        if (searchQuery.isNotEmpty) {
          final query = searchQuery.toLowerCase();
          final matches =
              s.title.toLowerCase().contains(query) ||
              s.preview.toLowerCase().contains(query) ||
              s.persona.toLowerCase().contains(query);
          if (!matches) continue;
        }

        entries.add(StudyAiHistoryEntry(session: s, category: cat));
      }

      return entries;
    } catch (e) {
      logW('⚠️ Failed to load AI history entries: $e');
      return [];
    }
  }

  /// Fetch full conversation messages for a specific session
  Future<List<AiChatMessage>> getSessionMessages(String sessionId) async {
    return await _historyService.getMessages(sessionId);
  }

  /// Delete a session from local SQLite database
  Future<void> deleteSession(String sessionId) async {
    await _historyService.deleteSession(sessionId);
  }

  /// Delete all AI chat history sessions permanently
  Future<void> clearAllHistory() async {
    await _historyService.clearAllSessions();
  }

  StudyAiCategory _detectCategory(String persona, String title) {
    final lowerP = persona.toLowerCase();
    final lowerT = title.toLowerCase();

    if (lowerP.contains('explain') || lowerT.contains('[explain]')) {
      return StudyAiCategory.explain;
    }
    if (lowerP.contains('summary') || lowerT.contains('[summary]')) {
      return StudyAiCategory.summary;
    }
    if (lowerP.contains('recall') || lowerT.contains('[active recall]')) {
      return StudyAiCategory.recall;
    }
    if (lowerP.contains('exam') || lowerT.contains('[practice test]')) {
      return StudyAiCategory.examPractice;
    }
    if (lowerP.contains('master notes') || lowerT.contains('[master notes]')) {
      return StudyAiCategory.masterNotes;
    }
    return StudyAiCategory.generalChat;
  }
}
