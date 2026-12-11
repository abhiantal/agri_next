// ============================================================
// FILE: test/personal_module_test.dart
// PURPOSE: Full Test Suite for Personal Tasks & Goals Module
// INCLUDES: Unit Tests, Model Serialization, Quality Scorer,
//           Diary Serialization, and UI Widget Tests.
// ============================================================

import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/widgets/day_task_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 1. DAY TASK MODEL & SERIALIZATION TESTS
  // ============================================================
  group('DayTaskModel Tests', () {
    test('DayTaskModel serialization round-trip', () {
      final now = DateTime.now();
      final task = DayTaskModel(
        id: 'task_test_01',
        userId: 'user_athlete_01',
        categoryId: 'cat_health',
        categoryType: 'Fitness',
        subTypes: 'Cardio',
        aboutTask: AboutTask(
          taskName: '5km Morning Run',
          taskDescription: 'Aerobic run around Central Park',
        ),
        indicators: Indicators(
          status: 'pending',
          priority: 'high',
          difficulty: 'medium',
          visibility: 'private',
        ),
        timeline: Timeline(
          taskDate: '2026-11-12',
          startingTime: now,
          endingTime: now.add(const Duration(hours: 1)),
          overdue: false,
        ),
        feedback: Feedback(),
        metadata: Metadata(
          progress: 0,
          pointsEarned: 25,
          penaltyPoints: 0,
          rating: 4.5,
          isComplete: false,
          taskColor: '#10B981',
        ),
        socialInfo: DayTaskSocialInfo(isPosted: false),
        shareInfo: DayTaskShareInfo(isShared: false),
        createdAt: now,
        updatedAt: now,
      );

      final json = task.toJson();
      expect(json['id'], equals('task_test_01'));
      expect(json['user_id'], equals('user_athlete_01'));
      expect(json['category_type'], equals('Fitness'));

      final restored = DayTaskModel.fromJson(json);
      expect(restored.id, equals(task.id));
      expect(restored.aboutTask.taskName, equals('5km Morning Run'));
      expect(restored.indicators.priority, equals('high'));
      expect(restored.metadata.pointsEarned, equals(25));
    });

    test('DayTaskModel calculateStatus returns correct progress values', () {
      final now = DateTime.now();
      final task = DayTaskModel(
        id: 't1',
        userId: 'u1',
        categoryId: 'c1',
        categoryType: 'Work',
        subTypes: 'Coding',
        aboutTask: AboutTask(taskName: 'Ship release build'),
        indicators: Indicators(status: 'pending', priority: 'medium'),
        timeline: Timeline(
          taskDate: '2026-11-12',
          startingTime: now,
          endingTime: now.add(const Duration(hours: 1)),
          overdue: false,
        ),
        feedback: Feedback(),
        metadata: Metadata(
          isComplete: true,
          progress: 100,
          pointsEarned: 50,
          rating: 5.0,
          taskColor: '#10B981',
        ),
        socialInfo: DayTaskSocialInfo(isPosted: false),
        shareInfo: DayTaskShareInfo(isShared: false),
        createdAt: now,
        updatedAt: now,
      );

      expect(task.calculateStatus(), equals('completed'));
    });
  });

  // ============================================================
  // 2. BUCKET MODEL & QUALITY SCORER TESTS
  // ============================================================
  group('BucketModel Quality Scorer Tests', () {
    test('FeedbackTextQuality parses score and detail levels', () {
      final json = {
        'score': 85,
        'word_count': 120,
        'has_key_learnings': true,
        'has_challenges': true,
        'detail_level': 'thorough',
        'emotion': 'accomplished',
      };

      final quality = FeedbackTextQuality.fromJson(json);
      expect(quality.score, equals(85));
      expect(quality.wordCount, equals(120));
      expect(quality.hasKeyLearnings, isTrue);
      expect(quality.hasChallenges, isTrue);
      expect(quality.detailLevel, equals('thorough'));
      expect(quality.emotion, equals('accomplished'));
    });
  });

  // ============================================================
  // 3. DIARY ENTRY MODEL TESTS
  // ============================================================
  group('DiaryEntryModel Tests', () {
    test('DiaryEntryModel serialization and date parsing', () {
      final now = DateTime.now();
      final entry = DiaryEntryModel(
        id: 'diary_entry_101',
        userId: 'user_mindful_1',
        entryDate: DateTime(2026, 11, 12),
        title: 'Reflective Wednesday Evening',
        content: DiaryContent(
          feedbackText: 'Today made steady progress on the project roadmap.',
        ),
        createdAt: now,
        updatedAt: now,
      );

      final json = entry.toJson();
      expect(json['id'], equals('diary_entry_101'));
      expect(json['user_id'], equals('user_mindful_1'));
      expect(json['entry_date'], equals('2026-11-12'));
      expect(json['title'], equals('Reflective Wednesday Evening'));

      final restored = DiaryEntryModel.fromJson(json);
      expect(restored.id, equals(entry.id));
      expect(restored.title, equals(entry.title));
      expect(
        restored.content?.feedbackText,
        equals('Today made steady progress on the project roadmap.'),
      );
    });
  });

  // ============================================================
  // 4. UI WIDGET TESTS (DayTaskCard)
  // ============================================================
  group('DayTaskCard Widget Tests', () {
    testWidgets('renders task name, priority, and responds to tap', (
      tester,
    ) async {
      final now = DateTime.now();
      final task = DayTaskModel(
        id: 'card_task_1',
        userId: 'u1',
        categoryId: 'c1',
        categoryType: 'Health',
        subTypes: 'Gym',
        aboutTask: AboutTask(
          taskName: 'Strength Training: Upper Body',
          taskDescription: 'Bench press, pull-ups, and shoulder press',
        ),
        indicators: Indicators(
          status: 'pending',
          priority: 'high',
          difficulty: 'hard',
        ),
        timeline: Timeline(
          taskDate: '2026-11-12',
          startingTime: now,
          endingTime: now.add(const Duration(hours: 1)),
          overdue: false,
        ),
        feedback: Feedback(),
        metadata: Metadata(
          progress: 50,
          pointsEarned: 30,
          rating: 4.0,
          isComplete: false,
          taskColor: '#3B82F6',
        ),
        socialInfo: DayTaskSocialInfo(isPosted: false),
        shareInfo: DayTaskShareInfo(isShared: false),
        createdAt: now,
        updatedAt: now,
      );

      bool toggled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DayTaskCard(
                task: task,
                isExpanded: false,
                onToggle: () {
                  toggled = true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Strength Training: Upper Body'), findsOneWidget);

      await tester.tap(find.byType(DayTaskCard));
      await tester.pumpAndSettle();

      expect(toggled, isTrue);
    });
  });
}
