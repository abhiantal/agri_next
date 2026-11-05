import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/offline_ai_upgrade_manager.dart';
import 'package:time_chart/ai_services/features/personal/long_goal_ai_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NOVA AI Offline Engine Tests', () {
    final engine = NovaOfflineEngine();

    test('generateDayTaskCaption returns valid non-empty string', () {
      final caption = engine.generateDayTaskCaption(
        taskName: 'Math Study',
        progress: 100,
      );
      expect(caption, isNotEmpty);
      expect(caption.contains('Math Study'), isTrue);
    });

    test('generateDayTaskSuggestion returns meaningful directives', () {
      final suggestion = engine.generateDayTaskSuggestion(
        taskName: 'Workout',
        progress: 60,
      );
      expect(suggestion, isNotEmpty);
      expect(suggestion.toLowerCase().contains('workout'), isTrue);
    });

    test('generateWeeklySuggestion provides structured feedback', () {
      final suggestion = engine.generateWeeklySuggestion(
        taskName: 'Flutter App',
        completedDays: 5,
        totalDays: 7,
      );
      expect(suggestion, isNotEmpty);
      expect(suggestion.contains('Flutter App'), isTrue);
    });

    test(
      'generateDailyQuestions generates 8 structured reflection questions',
      () {
        final questions = engine.generateDailyQuestions(dayOfWeek: 'Monday');
        expect(questions.length, equals(8));
        for (final q in questions) {
          expect(q['question'], isNotNull);
          expect(q['category'], isNotNull);
        }
      },
    );

    test('generateBucketPlan produces actionable 3-phase roadmap', () {
      final plan = engine.generateBucketPlan(bucketTitle: 'Learn Scuba Diving');
      expect(plan['summary'], isNotNull);
      expect(plan['aiPlan'], isA<List>());
      expect((plan['aiPlan'] as List).length, greaterThanOrEqualTo(3));
    });
  });

  group('Offline AI Upgrade Manager Queue Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Queues upgrade items correctly into SharedPreferences', () async {
      final manager = OfflineAiUpgradeManager();

      await manager.queueUpgrade(
        type: 'week_task_insights',
        recordId: 'task_123',
        userId: 'user_abc',
      );

      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('pending_offline_ai_upgrades');
      expect(list, isNotNull);
      expect(list!.length, equals(1));
      expect(list.first.contains('week_task_insights'), isTrue);
      expect(list.first.contains('task_123'), isTrue);
    });

    test('Deduplicates queued items for same record and type', () async {
      final manager = OfflineAiUpgradeManager();

      await manager.queueUpgrade(
        type: 'week_task_insights',
        recordId: 'task_123',
        userId: 'user_abc',
      );

      await manager.queueUpgrade(
        type: 'week_task_insights',
        recordId: 'task_123',
        userId: 'user_abc',
      );

      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('pending_offline_ai_upgrades');
      expect(list!.length, equals(1));
    });
  });

  group('Long Goal AI Service Exceptions', () {
    test('AIOfflineException has descriptive user message', () {
      const ex = AIOfflineException();
      expect(ex.message, contains('active internet connection is required'));
      expect(ex.toString(), contains('active internet connection is required'));
    });

    test('AIQuotaExceededException has descriptive message', () {
      const ex = AIQuotaExceededException();
      expect(ex.message, contains('AI token limit reached'));
    });
  });

  group('AiMarkdownCleaner Clean Human Language Tests', () {
    test('Strips thinking and reasoning tags completely', () {
      const raw = '''
<think>
Evaluating user query...
Need to suggest 3 habits.
</think>
Here is your guidance:
1. Wake up at 6am
2. Drink water
''';
      final clean = AiMarkdownCleaner.clean(raw);
      expect(clean.contains('<think>'), isFalse);
      expect(clean.contains('Evaluating user query'), isFalse);
      expect(clean.contains('Wake up at 6am'), isTrue);
    });

    test('Converts markdown tables into clean bullet points', () {
      const raw = '''
| Day | Target | Status |
|---|---|---|
| Monday | Deep Work 2h | Done |
| Tuesday | Gym Session | Done |
''';
      final clean = AiMarkdownCleaner.clean(raw);
      expect(clean.contains('|'), isFalse);
      expect(clean.contains('• Monday'), isTrue);
      expect(clean.contains('Target: Deep Work 2h'), isTrue);
      expect(clean.contains('Status: Done'), isTrue);
      expect(clean.contains('• Tuesday'), isTrue);
    });

    test('Strips stray HTML tags and unescapes entities', () {
      const raw =
          '<p>Great job!&nbsp;Keep moving <strong>forward</strong> &amp; conquer your goals.</p><br>Next step: practice &quot;mindfulness&quot;.';
      final clean = AiMarkdownCleaner.clean(raw);
      expect(clean.contains('<p>'), isFalse);
      expect(clean.contains('</p>'), isFalse);
      expect(clean.contains('<strong>'), isFalse);
      expect(clean.contains('&nbsp;'), isFalse);
      expect(clean.contains('&amp;'), isFalse);
      expect(clean.contains('&quot;'), isFalse);
      expect(
        clean.contains('Great job! Keep moving forward & conquer your goals.'),
        isTrue,
      );
      expect(clean.contains('Next step: practice "mindfulness".'), isTrue);
    });

    test('cleanList properly formats lists of insight strings', () {
      final rawList = [
        '<think>test</think>• Maintain daily schedule &amp; routine',
        '- Upload <strong>evidence</strong> media',
      ];
      final cleaned = AiMarkdownCleaner.cleanList(rawList);
      expect(cleaned.length, equals(2));
      expect(cleaned[0], equals('Maintain daily schedule & routine'));
      expect(cleaned[1], equals('Upload evidence media'));
    });
  });
}
