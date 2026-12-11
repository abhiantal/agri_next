// ============================================================
// FILE: lib/ai_services/features/studybook/study_ai_assistant_service.dart
// PURPOSE: AI Academic Assistant: Concept Explainer, Note Summarizer, Exam Test Generator & Claude-Style Notes
// MODULE: StudyBook Academic Learning System & AI Engine
// ============================================================

import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/widgets/logger.dart';

class ExamQuestionModel {
  final String id;
  final String question;
  final String type; // 'mcq', 'short', 'one_word'
  final List<String> options; // For MCQs
  final int correctOptionIndex; // 0..3 for MCQs
  final String answer; // Model answer / one-word answer
  final String explanation;

  const ExamQuestionModel({
    required this.id,
    required this.question,
    required this.type,
    this.options = const [],
    this.correctOptionIndex = -1,
    required this.answer,
    required this.explanation,
  });

  factory ExamQuestionModel.fromJson(
    Map<String, dynamic> json,
    String fallbackType,
  ) {
    final rawOptions = json['options'] as List? ?? [];
    return ExamQuestionModel(
      id: const Uuid().v4(),
      question: json['question']?.toString() ?? '',
      type: json['type']?.toString() ?? fallbackType,
      options: rawOptions.map((e) => e.toString()).toList(),
      correctOptionIndex:
          int.tryParse(json['correct_index']?.toString() ?? '-1') ??
          int.tryParse(json['correctIndex']?.toString() ?? '-1') ??
          -1,
      answer: json['answer']?.toString() ?? '',
      explanation: json['explanation']?.toString() ?? '',
    );
  }
}

class StudyAiAssistantService {
  static final StudyAiAssistantService _instance =
      StudyAiAssistantService._internal();
  factory StudyAiAssistantService() => _instance;
  StudyAiAssistantService._internal();

  final _ai = UniversalAIService();

  /// Explains complex academic topics (MBBS, B.Tech, Law, Science) in clear levels
  Future<String> explainConcept({
    required String concept,
    String level = 'intermediate', // 'beginner', 'intermediate', 'advanced'
    String courseContext = 'General',
    String? subjectContext,
    String? chapterContext,
    String? attachedNoteContent,
  }) async {
    try {
      final contextStr = [
        courseContext,
        if (subjectContext != null && subjectContext.isNotEmpty) subjectContext,
        if (chapterContext != null && chapterContext.isNotEmpty) chapterContext,
      ].join(' • ');

      final prompt =
          '''
You are an expert academic tutor for students in higher education ($contextStr).
Explain the following concept thoroughly at an $level level.
Use clear headings, bullet points, intuitive analogies, and clinical or technical examples where appropriate.

Concept / Question:
$concept

${attachedNoteContent != null && attachedNoteContent.trim().isNotEmpty ? 'Attached Student Notes & Lecture Materials for Context:\n$attachedNoteContent\n' : ''}
''';

      final response = await _ai.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are StudyBook AI, an elite academic learning tutor for university and professional students.',
        taskCategory: NovaTaskCategory.deepReasoning,
        maxTokens: 1200,
        temperature: 0.3,
        aiUsageSource: 'studybook_explain_concept',
      );

      if (response.isSuccess &&
          response.response.isNotEmpty &&
          !response.response.contains('No Internet Connection')) {
        return response.response.trim();
      }

      // Seamless heuristic synthesis fallback
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: prompt,
      );
    } catch (e) {
      logE('❌ Failed to explain concept via AI', error: e);
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: concept,
      );
    }
  }

  /// Summarizes long lecture transcripts, PDFs, or textbook notes into structured revision summaries
  Future<String> summarizeContent({
    required String content,
    String focus =
        'key_points', // 'key_points', 'exam_high_yield', 'step_by_step'
    String? topicTitle,
    String? subjectContext,
  }) async {
    try {
      final header = [
        if (subjectContext != null && subjectContext.isNotEmpty)
          'Subject: $subjectContext',
        if (topicTitle != null && topicTitle.isNotEmpty) 'Topic: $topicTitle',
      ].join(' • ');

      final prompt =
          '''
Analyze the following academic content ${header.isNotEmpty ? '($header) ' : ''}and generate a high-yield revision summary.
Focus on: $focus.
Format:
- 📌 High-Yield Overview
- 🔑 Key Definitions & Formulae
- 💡 Must-Know Exam Facts & Mnemonics
- ⚠️ Common Pitfalls

Content:
$content
''';

      final response = await _ai.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are StudyBook AI, synthesizing complex academic texts into high-retention revision summaries.',
        taskCategory: NovaTaskCategory.deepReasoning,
        maxTokens: 1200,
        temperature: 0.2,
        aiUsageSource: 'studybook_summarize',
      );

      if (response.isSuccess &&
          response.response.isNotEmpty &&
          !response.response.contains('No Internet Connection')) {
        return response.response.trim();
      }

      // Seamless heuristic synthesis fallback
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: prompt,
      );
    } catch (e) {
      logE('❌ Failed to summarize via AI', error: e);
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: content,
      );
    }
  }

  /// Generate Active Recall Questions, High-Yield Q&A and Flashcard Prompts
  Future<String> generateActiveRecall({
    required String topicOrContent,
    String? subjectContext,
    String? chapterContext,
  }) async {
    try {
      final contextStr = [
        if (subjectContext != null && subjectContext.isNotEmpty) subjectContext,
        if (chapterContext != null && chapterContext.isNotEmpty) chapterContext,
      ].join(' • ');

      final prompt =
          '''
You are an expert university professor creating active recall practice for higher education${contextStr.isNotEmpty ? ' in $contextStr' : ''}.

Topic / Source Material:
$topicOrContent

Generate high-yield active recall materials:
1. ❓ 5 Core Conceptual Questions (with concise, high-yield answers)
2. ⚡ 3 Clinical / Technical Application Scenarios
3. 🧠 2 Memorable Mnemonics or Memory Anchors
4. ⚠️ 2 High-Frequency Exam Traps / Common Mistakes
''';

      final response = await _ai.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are StudyBook AI, an elite exam preparation coach generating high-yield active recall and test questions.',
        taskCategory: NovaTaskCategory.deepReasoning,
        maxTokens: 1200,
        temperature: 0.3,
        aiUsageSource: 'studybook_active_recall',
      );

      if (response.isSuccess &&
          response.response.isNotEmpty &&
          !response.response.contains('No Internet Connection')) {
        return response.response.trim();
      }

      // Seamless heuristic synthesis fallback
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: prompt,
      );
    } catch (e) {
      logE('❌ Failed to generate active recall via AI', error: e);
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: topicOrContent,
      );
    }
  }

  /// Generate Full Comprehensive Topic Notes (like Claude & ChatGPT)
  Future<String> generateClaudeStyleNotes({
    required String topic,
    String? subjectContext,
    String? chapterContext,
    String? existingNotes,
    String depth =
        'comprehensive', // 'comprehensive', 'high_yield_revision', 'clinical_case_study'
  }) async {
    try {
      final contextStr = [
        if (subjectContext != null && subjectContext.isNotEmpty) subjectContext,
        if (chapterContext != null && chapterContext.isNotEmpty) chapterContext,
      ].join(' • ');

      final prompt =
          '''
You are Claude/ChatGPT-level world-class academic professor and textbook author.
Generate elite, comprehensive, executive study notes on the topic: "$topic"${contextStr.isNotEmpty ? ' in the context of $contextStr' : ''}.

Depth Style: $depth.

Format Requirements:
# 📚 $topic
> **Executive Summary & High-Yield Significance:** [2-3 concise sentences defining the core concept and exam importance]

---

## 🔬 1. Core Principles, Mechanisms & Definitions
[Provide in-depth theoretical explanation, physiological/technical mechanisms, and precise definitions. Use numbered points and bold keywords.]

## 📊 2. Comparative Analysis & Key Distinctions
[Present a structured Markdown comparison table contrasting this concept with its nearest clinical/academic counterparts or sub-types.]

## 💡 3. Clinical & Real-World Practical Applications
[Provide 2-3 concrete clinical vignettes or practical engineering/scientific scenarios where this concept applies directly.]

## 🧠 4. High-Yield Mnemonics & Active Recall Anchors
- **Mnemonic:** [A memorable, clever mnemonic for key steps or lists]
- **Key Equation / Formula / Diagnostic Sign:** [Crucial criterion or formula]

## ⚠️ 5. Common Exam Pitfalls & Examiner Favorites
- **Trap 1:** [What students often confuse]
- **Trap 2:** [How examiners phrase questions to test this nuance]

## 📌 6. Summary Checklist
- [ ] [Must-know bullet 1]
- [ ] [Must-know bullet 2]
- [ ] [Must-know bullet 3]

${existingNotes != null && existingNotes.trim().isNotEmpty ? '\nReference Student Notes to incorporate:\n$existingNotes\n' : ''}
''';

      final response = await _ai.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are StudyBook Master Notes AI. You craft impeccably organized, publication-grade academic lecture notes with tables, mnemonics, and real-world clarity.',
        taskCategory: NovaTaskCategory.deepReasoning,
        maxTokens: 2500,
        temperature: 0.25,
        aiUsageSource: 'studybook_claude_notes',
      );

      if (response.isSuccess &&
          response.response.isNotEmpty &&
          !response.response.contains('No Internet Connection')) {
        return response.response.trim();
      }

      // Seamless heuristic synthesis fallback
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: prompt,
      );
    } catch (e) {
      logE('❌ Failed to generate comprehensive notes', error: e);
      return _ai.offlineEngine.generateContextualFallback(
        taskCategory: NovaTaskCategory.deepReasoning,
        prompt: topic,
      );
    }
  }

  /// Generate Interactive Exam Practice Set (MCQs, Short Questions, One-Word Answers)
  Future<List<ExamQuestionModel>> generateExamPracticeSet({
    required String topicOrNotes,
    required String type, // 'mcq', 'short', 'one_word', 'mixed'
    int count = 5,
    String difficulty =
        'exam_level', // 'foundational', 'exam_level', 'advanced_clinical'
    String? subjectContext,
  }) async {
    try {
      final prompt =
          '''
You are a university exam creator. Create an exam practice test of exactly $count questions based on the following material${subjectContext != null ? ' in $subjectContext' : ''}.
Question Type: $type (mcq: multiple choice with 4 options, short: short answer conceptual question, one_word: rapid fill-in-the-blank or single term answer).
Difficulty: $difficulty.

Source Material / Topic:
$topicOrNotes

Return ONLY a valid JSON array of objects with no markdown backticks, no comments, strictly valid JSON.
JSON format for each item:
For 'mcq':
{
  "question": "Question text here?",
  "type": "mcq",
  "options": ["Option A", "Option B", "Option C", "Option D"],
  "correct_index": 0,
  "answer": "Option A",
  "explanation": "Detailed rationale explaining why Option A is correct and why other options are incorrect."
}

For 'short':
{
  "question": "Question text asking for 2-3 points or explanation?",
  "type": "short",
  "options": [],
  "correct_index": -1,
  "answer": "Concise, complete model answer with key scoring points.",
  "explanation": "High-yield marking criteria and examiner tip."
}

For 'one_word':
{
  "question": "Statement with a blank (e.g. The enzyme that catalyzes... is _____)?",
  "type": "one_word",
  "options": [],
  "correct_index": -1,
  "answer": "Single term or one-word answer",
  "explanation": "Brief context and mnemonic clue."
}
''';

      final response = await _ai.generateResponse(
        prompt: prompt,
        systemPrompt:
            'You are an expert exam engine. You output strictly parseable JSON arrays containing high-caliber academic test questions.',
        taskCategory: NovaTaskCategory.strictJudge,
        maxTokens: 2000,
        temperature: 0.2,
        aiUsageSource: 'studybook_exam_practice',
      );

      if (response.isSuccess && response.response.isNotEmpty) {
        String cleanJson = response.response
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();

        // Ensure we isolate the JSON array
        final startIdx = cleanJson.indexOf('[');
        final endIdx = cleanJson.lastIndexOf(']');
        if (startIdx != -1 && endIdx != -1 && endIdx > startIdx) {
          cleanJson = cleanJson.substring(startIdx, endIdx + 1);
        }

        final decoded = jsonDecode(cleanJson);
        if (decoded is List) {
          return decoded
              .map(
                (item) => ExamQuestionModel.fromJson(
                  item as Map<String, dynamic>,
                  type,
                ),
              )
              .toList();
        }
      }
      return _generateFallbackPracticeQuestions(topicOrNotes, type);
    } catch (e) {
      logE('❌ Failed to generate exam questions via AI', error: e);
      return _generateFallbackPracticeQuestions(topicOrNotes, type);
    }
  }

  List<ExamQuestionModel> _generateFallbackPracticeQuestions(
    String topicOrNotes,
    String type,
  ) {
    final cleanTopic = topicOrNotes
        .split('\n')
        .first
        .replaceAll(RegExp(r'[#*>]'), '')
        .trim();
    final topic = cleanTopic.isNotEmpty ? cleanTopic : 'Academic Core Topic';

    return [
      ExamQuestionModel(
        id: const Uuid().v4(),
        question: 'What is the foundational principle underlying $topic?',
        type: 'mcq',
        options: [
          'Primary functional mechanism and core physiological/technical framework',
          'Auxiliary peripheral reaction with secondary degradation',
          'Unrelated static equilibrium state',
          'Transient non-systemic metabolic artifact',
        ],
        correctOptionIndex: 0,
        answer:
            'Primary functional mechanism and core physiological/technical framework',
        explanation:
            'The fundamental law and primary mechanism directly govern the operation and clinical/technical presentation of $topic.',
      ),
      ExamQuestionModel(
        id: const Uuid().v4(),
        question:
            'Which of the following is considered a high-frequency exam pitfall regarding $topic?',
        type: 'mcq',
        options: [
          'Confusing the initial trigger phase with the steady-state feedback pathway',
          'Overestimating the baseline constant by exactly zero',
          'Assuming standard SI unit measurement',
          'Applying fundamental first principles',
        ],
        correctOptionIndex: 0,
        answer:
            'Confusing the initial trigger phase with the steady-state feedback pathway',
        explanation:
            'Examiners frequently construct distractors based on phase transitions and regulatory feedback controls in $topic.',
      ),
      ExamQuestionModel(
        id: const Uuid().v4(),
        question:
            'State two key diagnostic criteria or structural characteristics of $topic.',
        type: 'short',
        options: [],
        correctOptionIndex: -1,
        answer:
            '1. Demonstrates specific activation dynamics or architectural configuration.\n2. Responds quantitatively to regulatory or mechanical adjustments.',
        explanation:
            'Full marks require stating both the dynamic response property and the structural configuration.',
      ),
    ];
  }
}
