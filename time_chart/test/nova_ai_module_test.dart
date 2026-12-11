// ============================================================
// FILE: test/nova_ai_module_test.dart
// PURPOSE: Full Test Suite for NOVA AI & Chatbot Module
// INCLUDES: Unit Tests, Model Serialization, Cache Engine, Offline Engine,
//           Markdown Cleaner, and UI Widget Tests.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/models/ai_response_model.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/features/nova_chat_bot/widgets/ai_chat_bubble.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 1. DATA MODELS & SERIALIZATION TESTS
  // ============================================================
  group('NOVA AI Models & Serialization', () {
    test('AiChatMessage toMap and fromMap serialization round-trip', () {
      final now = DateTime.now();
      final original = AiChatMessage(
        id: 'msg_101_test',
        text: 'Hello NOVA AI, what is on my schedule today?',
        isUser: true,
        timestamp: now,
        provider: 'NOVA AI',
        fromMemPalace: false,
        isError: false,
        mediaPath: '/cache/doc.pdf',
        mediaType: 'document',
        isLiked: true,
        replyToText: 'Previous AI statement',
      );

      final map = original.toMap();
      expect(map['id'], equals('msg_101_test'));
      expect(
        map['text'],
        equals('Hello NOVA AI, what is on my schedule today?'),
      );
      expect(map['isUser'], isTrue);
      expect(map['mediaPath'], equals('/cache/doc.pdf'));
      expect(map['mediaType'], equals('document'));
      expect(map['isLiked'], isTrue);

      final restored = AiChatMessage.fromMap(map);
      expect(restored.id, equals(original.id));
      expect(restored.text, equals(original.text));
      expect(restored.isUser, equals(original.isUser));
      expect(restored.mediaPath, equals(original.mediaPath));
      expect(restored.mediaType, equals(original.mediaType));
      expect(restored.isLiked, equals(original.isLiked));
      expect(restored.replyToText, equals(original.replyToText));
    });

    test('AiChatMessage copyWith works correctly', () {
      final msg = AiChatMessage(
        id: 'msg_1',
        text: 'Original',
        isUser: false,
        timestamp: DateTime.now(),
      );

      final updated = msg.copyWith(text: 'Updated Text', isLiked: true);

      expect(updated.id, equals('msg_1'));
      expect(updated.text, equals('Updated Text'));
      expect(updated.isLiked, isTrue);
      expect(updated.isUser, isFalse);
    });

    test('AiChatSession toMap and fromMap serialization round-trip', () {
      final now = DateTime.now();
      final session = AiChatSession(
        id: 'session_99',
        title: 'Morning Routine Brainstorm',
        preview: 'Let us plan your day...',
        persona: 'Executive Coach',
        isMemPalaceActive: true,
        createdAt: now,
        updatedAt: now,
      );

      final map = session.toMap();
      expect(map['id'], equals('session_99'));
      expect(map['title'], equals('Morning Routine Brainstorm'));
      expect(map['is_mempalace_active'], equals(1));

      final restored = AiChatSession.fromMap(map);
      expect(restored.id, equals(session.id));
      expect(restored.title, equals(session.title));
      expect(restored.isMemPalaceActive, isTrue);
      expect(restored.persona, equals('Executive Coach'));
    });

    test('AiResponseModel parses providers and handles defaults safely', () {
      final res = AiResponseModel(
        isSuccess: true,
        response: 'Test generated response',
        totalTokens: 120,
        provider: AIProvider.novaOnline,
        processingTime: const Duration(milliseconds: 150),
      );

      expect(res.isSuccess, isTrue);
      expect(res.response, equals('Test generated response'));
      expect(res.totalTokens, equals(120));
      expect(res.provider, equals(AIProvider.novaOnline));
    });
  });

  // ============================================================
  // 2. NOVA CACHE ENGINE TESTS
  // ============================================================
  group('NovaCacheEngine Tests', () {
    test('generateKey creates deterministic unique keys', () {
      final engine = NovaCacheEngine();
      final k1 = engine.generateKey(
        prompt: 'what is my top priority today',
        systemPrompt: 'You are NOVA AI',
        contextType: 'chat',
      );
      final k2 = engine.generateKey(
        prompt: 'what is my top priority today',
        systemPrompt: 'You are NOVA AI',
        contextType: 'chat',
      );
      final k3 = engine.generateKey(
        prompt: 'different prompt',
        systemPrompt: 'You are NOVA AI',
        contextType: 'chat',
      );

      expect(k1, equals(k2));
      expect(k1, isNot(equals(k3)));
    });

    test('put and get store and retrieve cached response', () {
      final engine = NovaCacheEngine();
      engine.clear();

      final key = engine.generateKey(prompt: 'cache test');
      engine.put(key: key, response: 'Cached Answer', tokens: 42);

      final retrieved = engine.get(key);
      expect(retrieved, isNotNull);
      expect(retrieved?.response, equals('Cached Answer'));
      expect(retrieved?.tokens, equals(42));
    });

    test('clear removes all entries', () {
      final engine = NovaCacheEngine();
      final key = engine.generateKey(prompt: 'item to clear');
      engine.put(key: key, response: 'Temp', tokens: 10);
      expect(engine.get(key), isNotNull);

      engine.clear();
      expect(engine.get(key), isNull);
      expect(engine.size, equals(0));
    });

    test('SingleFlight coalesces concurrent identical requests', () async {
      final engine = NovaCacheEngine();
      int invocationCount = 0;

      Future<Map<String, dynamic>> fetcher() async {
        await Future.delayed(const Duration(milliseconds: 30));
        invocationCount++;
        return {'response': 'Flight Done'};
      }

      final results = await Future.wait([
        engine.singleFlight(key: 'flight_key_1', fetcher: fetcher),
        engine.singleFlight(key: 'flight_key_1', fetcher: fetcher),
        engine.singleFlight(key: 'flight_key_1', fetcher: fetcher),
      ]);

      expect(results.length, equals(3));
      for (final r in results) {
        expect(r?['response'], equals('Flight Done'));
      }
      expect(invocationCount, equals(1)); // Coalesced into 1 execution!
    });
  });

  // ============================================================
  // 3. AI MARKDOWN CLEANER TESTS
  // ============================================================
  group('AiMarkdownCleaner Tests', () {
    test('cleans raw HTML tags safely', () {
      const raw = 'Hello <br> world <p>Paragraph</p> <div>Block</div>';
      final cleaned = AiMarkdownCleaner.clean(raw);
      expect(cleaned.contains('<br>'), isFalse);
      expect(cleaned.contains('<p>'), isFalse);
      expect(cleaned.contains('<div>'), isFalse);
    });

    test('normalizes bolding and spaces', () {
      const raw = '** Heading ** : Some content';
      final cleaned = AiMarkdownCleaner.clean(raw);
      expect(cleaned, isNotEmpty);
    });
  });

  // ============================================================
  // 4. NOVA OFFLINE ENGINE TESTS
  // ============================================================
  group('NovaOfflineEngine Offline Fallbacks (Personal Features Only)', () {
    final engine = NovaOfflineEngine();

    test('generateDayTaskCaption generates motivational task captions', () {
      final caption = engine.generateDayTaskCaption(
        taskName: 'Algorithm Study',
        progress: 100,
      );
      expect(caption, isNotEmpty);
      expect(caption.contains('Algorithm Study'), isTrue);
    });

    test('generateDayTaskSuggestion provides contextual suggestions', () {
      final suggestion = engine.generateDayTaskSuggestion(
        taskName: 'Fitness Workout',
        progress: 40,
      );
      expect(suggestion, isNotEmpty);
      expect(suggestion.contains('Fitness Workout'), isTrue);
    });

    test(
      'generateDailyQuestions generates 8 reflection questions for diary',
      () {
        final questions = engine.generateDailyQuestions(dayOfWeek: 'Wednesday');
        expect(questions.length, equals(8));
        for (final q in questions) {
          expect(q['question'], isNotNull);
          expect(q['category'], isNotNull);
        }
      },
    );

    test('general chat prompt returns offline notice without dummy data', () {
      final fallback = engine.generateContextualFallback(
        taskCategory: NovaTaskCategory.generalChat,
        prompt: 'what is quantum mechanics',
      );
      expect(fallback.contains('⚠️ **No Internet Connection**'), isTrue);
      // Confirmed: NO fake roadmap or corporate insight dummy data!
      expect(fallback.contains('Core Strategic Insight'), isFalse);
      expect(fallback.contains('Actionable Roadmap'), isFalse);
    });
  });

  // ============================================================
  // 5. UI WIDGET TESTS (AiChatMessageTile)
  // ============================================================
  group('AiChatMessageTile Widget Tests', () {
    testWidgets('renders user message bubble cleanly', (tester) async {
      final userMessage = AiChatMessage(
        id: 'msg_user_1',
        text: 'Can you summarize my weekly progress?',
        isUser: true,
        timestamp: DateTime(2026, 11, 12, 10, 30),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiChatMessageTile(
              message: userMessage,
              isDark: false,
              onReaction: (id, liked) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Can you summarize my weekly progress?'),
        findsOneWidget,
      );
      // User bubble should not show NOVA AI header
      expect(find.text('NOVA AI'), findsNothing);
    });

    testWidgets(
      'renders AI message bubble with NOVA AI header and action buttons',
      (tester) async {
        bool? recordedReaction;

        final aiMessage = AiChatMessage(
          id: 'msg_ai_1',
          text:
              'Here is your weekly summary:\n• 14 tasks completed\n• 92% goal adherence',
          isUser: false,
          timestamp: DateTime(2026, 11, 12, 10, 31),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: AiChatMessageTile(
                message: aiMessage,
                isDark: true,
                onReaction: (id, liked) {
                  recordedReaction = liked;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Check AI Header
        expect(find.text('NOVA AI'), findsOneWidget);
        expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);

        // Check Thumbs up button tap
        final thumbsUpFinder = find.byIcon(Icons.thumb_up_outlined);
        expect(thumbsUpFinder, findsOneWidget);
        await tester.tap(thumbsUpFinder);
        await tester.pumpAndSettle();

        expect(recordedReaction, isTrue);
      },
    );
  });
}
