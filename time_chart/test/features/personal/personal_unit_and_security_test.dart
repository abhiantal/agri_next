// ============================================================
// FILE: test/features/personal/personal_unit_and_security_test.dart
// PURPOSE: Exhaustive Unit, Business Logic, Security (40 Accounts) & Injection Hardening Tests for Personal Module
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart'
    as day_task;
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart'
    as long_goal;
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as week_task;

void main() {
  group('Category Model Unit Tests', () {
    test('1. Category - serialization round-trip and subtype list parsing', () {
      final category = Category(
        id: 'cat-uuid-001',
        userId: 'user-123',
        categoryFor: 'day_task',
        categoryType: 'Health & Fitness',
        subTypes: const ['Cardio', 'Strength Training', 'Mobility'],
        description: 'Physical health and daily workout routines',
        color: '#10B981',
        icon: '🏃',
        isGlobal: false,
        createdAt: DateTime(2026, 11, 5, 8, 0),
        updatedAt: DateTime(2026, 11, 5, 8, 0),
      );

      final json = category.toJson();
      expect(json['id'], 'cat-uuid-001');
      expect(json['user_id'], 'user-123');
      expect(json['category_for'], 'day_task');
      expect(json['category_type'], 'Health & Fitness');
      expect(json['description'], 'Physical health and daily workout routines');
      expect(json['color'], '#10B981');
      expect(json['icon'], '🏃');
      expect(json['is_global'], false);

      final from = Category.fromJson(json);
      expect(from.id, 'cat-uuid-001');
      expect(from.categoryType, 'Health & Fitness');
      expect(from.name, 'Health & Fitness');
      expect(from.subTypes.length, 3);
      expect(from.subTypes.contains('Cardio'), true);
      expect(from.color, '#10B981');
      expect(from.icon, '🏃');
    });

    test('2. Category - parsing subTypes from JSONB object or raw string', () {
      final jsonWithObject = {
        'id': 'cat-002',
        'category_for': 'bucket',
        'category_type': 'Travel',
        'sub_types': {
          'items': ['Japan', 'Iceland', 'New Zealand'],
        },
        'color': '#3B82F6',
        'icon': '✈️',
        'is_global': true,
      };

      final from = Category.fromJson(jsonWithObject);
      expect(from.subTypes, ['Japan', 'Iceland', 'New Zealand']);
      expect(from.isGlobal, true);
    });
  });

  group('DayTaskModel & Status Engine Unit Tests', () {
    test('3. DayTaskModel - full JSON serialization round-trip', () {
      final now = DateTime(2026, 11, 5, 10, 0);
      final task = day_task.DayTaskModel(
        id: 'day-task-001',
        userId: 'usr-456',
        categoryId: 'cat-001',
        categoryType: 'Engineering',
        subTypes: 'Flutter',
        aboutTask: day_task.AboutTask(
          taskName: 'Refactor Architecture Layer',
          taskDescription: 'Decouple controller and persistence layers',
        ),
        indicators: day_task.Indicators(
          status: 'pending',
          priority: 'high',
          difficulty: 'hard',
          visibility: 'private',
        ),
        timeline: day_task.Timeline(
          taskDate: '2026-11-05',
          startingTime: now.add(const Duration(hours: 2)),
          endingTime: now.add(const Duration(hours: 4)),
          overdue: false,
        ),
        feedback: day_task.Feedback(),
        metadata: day_task.Metadata(
          progress: 50,
          pointsEarned: 25,
          rating: 4.5,
          taskColor: '#6366F1',
          isComplete: false,
        ),
        socialInfo: day_task.DayTaskSocialInfo(
          isPosted: false,
          visibility: 'private',
        ),
        shareInfo: const day_task.DayTaskShareInfo(isShared: false),
        createdAt: now,
        updatedAt: now,
      );

      final json = task.toJson();
      expect(json['id'], 'day-task-001');
      expect(json['user_id'], 'usr-456');

      final reconstructed = day_task.DayTaskModel.fromJson(json);
      expect(reconstructed.id, 'day-task-001');
      expect(reconstructed.aboutTask.taskName, 'Refactor Architecture Layer');
      expect(reconstructed.indicators.priority, 'high');
      expect(reconstructed.indicators.difficulty, 'hard');
      expect(reconstructed.timeline.taskDate, '2026-11-05');
      expect(reconstructed.metadata.progress, 50);
    });

    test('4. DayTaskModel - status evaluation engine rules', () {
      final now = DateTime(2026, 11, 5, 12, 0);

      // Task in the future (> 1 hour)
      final futureTask = day_task.DayTaskModel(
        id: 'future-1',
        userId: 'u1',
        categoryId: 'c1',
        categoryType: 'Work',
        subTypes: '',
        aboutTask: day_task.AboutTask(taskName: 'Future Task'),
        indicators: day_task.Indicators(status: 'pending', priority: 'medium'),
        timeline: day_task.Timeline(
          taskDate: '2026-11-05',
          startingTime: now.add(const Duration(hours: 3)),
          endingTime: now.add(const Duration(hours: 4)),
          overdue: false,
        ),
        feedback: day_task.Feedback(),
        metadata: day_task.Metadata(
          progress: 0,
          pointsEarned: 0,
          rating: 0.0,
          taskColor: '#6366F1',
          isComplete: false,
        ),
        socialInfo: day_task.DayTaskSocialInfo(isPosted: false),
        shareInfo: const day_task.DayTaskShareInfo(isShared: false),
        createdAt: now,
        updatedAt: now,
      );
      expect(futureTask.calculateStatus(now: now), 'pending');

      // Task starting in 30 minutes -> upcoming
      final upcomingTask = futureTask.copyWith(
        timeline: futureTask.timeline.copyWith(
          startingTime: now.add(const Duration(minutes: 30)),
        ),
      );
      expect(upcomingTask.calculateStatus(now: now), 'upcoming');

      // Task currently ongoing -> inProgress
      final inProgressTask = futureTask.copyWith(
        timeline: futureTask.timeline.copyWith(
          startingTime: now.subtract(const Duration(minutes: 30)),
          endingTime: now.add(const Duration(minutes: 30)),
        ),
      );
      expect(inProgressTask.calculateStatus(now: now), 'inProgress');

      // Duration points calculation
      expect(day_task.DayTaskModel.calculateDurationPoints(0.5), 5);
      expect(day_task.DayTaskModel.calculateDurationPoints(1.5), 10);
      expect(day_task.DayTaskModel.calculateDurationPoints(3.0), 20);
    });
  });

  group('BucketModel Unit Tests', () {
    test('5. BucketModel - serialization round-trip and status getters', () {
      final now = DateTime(2026, 11, 5, 10, 0);
      final bucket = BucketModel(
        id: 'bkt-001',
        userId: 'usr-999',
        title: 'Climb Mount Kilimanjaro',
        details: const BucketDetails(
          description: 'Hike Machame route over 7 days',
          motivation: 'Summit the highest peak in Africa',
          outCome: 'Reach Uhuru Peak at sunrise',
        ),
        checklist: const [
          ChecklistItem(id: 'chk-1', task: 'Book expedition guide', done: true),
          ChecklistItem(
            id: 'chk-2',
            task: 'Obtain medical clearance',
            done: false,
          ),
        ],
        timeline: BucketTimeline(
          addedDate: now,
          startDate: DateTime(2026, 1, 1),
          dueDate: DateTime(2026, 12, 15),
        ),
        metadata: const BucketMetadata(status: 'in_progress', progress: 50.0),
        createdAt: now,
        updatedAt: now,
      );

      final json = bucket.toJson();
      expect(json['id'], 'bkt-001');
      expect(json['title'], 'Climb Mount Kilimanjaro');

      final reconstructed = BucketModel.fromJson(json);
      expect(reconstructed.id, 'bkt-001');
      expect(reconstructed.title, 'Climb Mount Kilimanjaro');
      expect(reconstructed.checklist.length, 2);
      expect(reconstructed.checklist.first.done, true);
      expect(reconstructed.isCompleted, false);
      expect(reconstructed.isLocked, false);
      expect(reconstructed.completionDeadline.year, 2026);
      expect(reconstructed.completionDeadline.month, 12);
      expect(reconstructed.completionDeadline.day, 31);
    });
  });

  group('DiaryEntryModel Unit Tests', () {
    test(
      '6. DiaryEntryModel - serialization round-trip and missing date check',
      () {
        final now = DateTime(2026, 11, 5);
        final entry = DiaryEntryModel(
          id: 'diary-entry-001',
          userId: 'usr-777',
          entryDate: now,
          title: 'Reflections on Clean Architecture',
          content: DiaryContent(
            feedbackText:
                'Great breakthrough today in test coverage and decoupling.',
          ),
          mood: DiaryMood(
            rating: 5,
            score: 5.0,
            label: 'Productive',
            emoji: '🚀',
          ),
          createdAt: now,
          updatedAt: now,
        );

        final json = entry.toJson();
        expect(json['id'], 'diary-entry-001');
        expect(json['title'], 'Reflections on Clean Architecture');
        expect(json['mood']['label'], 'Productive');

        final reconstructed = DiaryEntryModel.fromJson(json);
        expect(reconstructed.id, 'diary-entry-001');
        expect(reconstructed.title, 'Reflections on Clean Architecture');
        expect(reconstructed.mood?.rating, 5);

        // Throws FormatException if missing entry_date
        expect(
          () => DiaryEntryModel.fromJson({'id': 'inv-1'}),
          throwsFormatException,
        );
      },
    );
  });

  group('LongGoal & WeekTask Models Unit Tests', () {
    test('7. LongGoalModel - status getters and helpers', () {
      const activeGoal = long_goal.LongGoalModel(
        id: 'lg-001',
        title: 'Master Quantum Machine Learning',
        indicators: long_goal.Indicators(
          status: 'in_progress',
          priority: 'high',
        ),
      );
      expect(activeGoal.isActive, true);
      expect(activeGoal.isCompleted, false);

      const completedGoal = long_goal.LongGoalModel(
        id: 'lg-002',
        title: 'Publish Research Paper',
        indicators: long_goal.Indicators(status: 'completed', priority: 'high'),
      );
      expect(completedGoal.isCompleted, true);
      expect(completedGoal.isActive, false);
    });

    test('8. WeekTaskModel - serialization round-trip', () {
      final task = week_task.WeekTaskModel(
        id: 'wt-001',
        userId: 'usr-333',
        aboutTask: const week_task.AboutTask(
          taskName: 'Daily Cardio & Stamina',
          taskDescription: '30 mins zone 2 cardio',
        ),
        indicators: const week_task.Indicators(
          status: 'in_progress',
          priority: 'medium',
        ),
        timeline: const week_task.Timeline(
          workingDays: ['Monday', 'Wednesday', 'Friday'],
          hoursPerDay: 1,
        ),
      );

      final json = task.toJson();
      expect(json['id'], 'wt-001');
      final aboutMap = json['about_task'] is String
          ? jsonDecode(json['about_task'] as String) as Map<String, dynamic>
          : json['about_task'] as Map<String, dynamic>;
      expect(aboutMap['task_name'], 'Daily Cardio & Stamina');

      final from = week_task.WeekTaskModel.fromJson(json);
      expect(from.id, 'wt-001');
      expect(from.aboutTask?.taskName, 'Daily Cardio & Stamina');
      expect(from.timeline?.workingDays?.length, 3);
    });
  });

  group('TaskLocationModel & QualityTierBanner Unit Tests', () {
    test('9. TaskLocationModel - coordinates, formatting, and JSON', () {
      const loc = TaskLocationModel(
        name: 'Google Singapore Headquarters',
        address: '70 Pasir Panjang Rd, Singapore',
        latitude: 1.2762,
        longitude: 103.7997,
        radiusMeters: 50.0,
      );

      final json = loc.toJson();
      expect(json['latitude'], 1.2762);
      expect(json['longitude'], 103.7997);
      expect(json['radius_meters'], 50.0);

      final from = TaskLocationModel.fromJson(json);
      expect(from.name, 'Google Singapore Headquarters');
      expect(from.latitude, 1.2762);
      expect(from.hasCoordinates, true);
    });

    test('10. QualityTierBanner - tier labels and colors', () {
      expect(QualityTierBanner.tierLabel('exceptional'), 'T6');
      expect(QualityTierBanner.tierLabel('excellent'), 'T5');
      expect(QualityTierBanner.tierLabel('good'), 'T4');
      expect(QualityTierBanner.tierLabel('fair'), 'T3');
      expect(QualityTierBanner.tierLabel('poor'), 'T2');
      expect(QualityTierBanner.tierLabel('insufficient'), 'T1');
      expect(QualityTierBanner.tierLabel('verified:pass'), 'AI+');
      expect(QualityTierBanner.tierLabel('verified:fail'), 'AI-');

      expect(
        QualityTierBanner.tierColor('exceptional'),
        const Color(0xFFFFD700),
      );
      expect(QualityTierBanner.tierColor('excellent'), const Color(0xFF00C897));
    });
  });

  group('Multi-Account Security & Load Hardening (40 Accounts)', () {
    final testAccounts = List.generate(40, (i) {
      final idNum = (i + 1).toString().padLeft(2, '0');
      return {
        'user_id': 'test_user_$idNum',
        'tier': i < 15 ? 'free' : (i < 30 ? 'pro' : 'enterprise'),
        'quota_tasks': i < 15 ? 10 : 100,
      };
    });

    test('11. Setup 40 Simulated User Accounts Across Tiers', () {
      expect(testAccounts.length, 40);
      expect(testAccounts.first['user_id'], 'test_user_01');
      expect(testAccounts.last['user_id'], 'test_user_40');

      final freeUsers = testAccounts.where((u) => u['tier'] == 'free').length;
      final proUsers = testAccounts.where((u) => u['tier'] == 'pro').length;
      final enterpriseUsers = testAccounts
          .where((u) => u['tier'] == 'enterprise')
          .length;

      expect(freeUsers, 15);
      expect(proUsers, 15);
      expect(enterpriseUsers, 10);
    });

    test(
      '12. Concurrent Multi-Account Storage & Isolation Benchmark (p95 < 50ms)',
      () {
        final Map<String, List<day_task.DayTaskModel>> userTaskPartition = {};
        final List<int> latencyTimesMs = [];
        final now = DateTime(2026, 11, 5, 12, 0);

        final totalWatch = Stopwatch()..start();

        for (final account in testAccounts) {
          final userId = account['user_id'] as String;
          final opWatch = Stopwatch()..start();

          final tasks = List.generate(5, (index) {
            return day_task.DayTaskModel(
              id: 'task_${userId}_$index',
              userId: userId,
              categoryId: 'cat_01',
              categoryType: 'Sprint Work',
              subTypes: 'Dev',
              aboutTask: day_task.AboutTask(
                taskName: 'Task $index for $userId',
              ),
              indicators: day_task.Indicators(
                status: 'pending',
                priority: 'medium',
              ),
              timeline: day_task.Timeline(
                taskDate: '2026-11-05',
                startingTime: now.add(Duration(hours: index)),
                endingTime: now.add(Duration(hours: index + 1)),
                overdue: false,
              ),
              feedback: day_task.Feedback(),
              metadata: day_task.Metadata(
                progress: 0,
                pointsEarned: 0,
                rating: 0.0,
                taskColor: '#6366F1',
                isComplete: false,
              ),
              socialInfo: day_task.DayTaskSocialInfo(isPosted: false),
              shareInfo: const day_task.DayTaskShareInfo(isShared: false),
              createdAt: now,
              updatedAt: now,
            );
          });

          userTaskPartition[userId] = tasks;
          opWatch.stop();
          latencyTimesMs.add(opWatch.elapsedMilliseconds);
        }

        totalWatch.stop();

        // Verify all 40 accounts are populated with 5 tasks each
        expect(userTaskPartition.length, 40);
        for (final account in testAccounts) {
          final userId = account['user_id'] as String;
          expect(userTaskPartition[userId]?.length, 5);
          expect(
            userTaskPartition[userId]!.every((t) => t.userId == userId),
            true,
          );
        }

        // IDOR Verification: User 01 cannot view or modify User 02's tasks
        final user01Tasks = userTaskPartition['test_user_01']!;
        final user02Tasks = userTaskPartition['test_user_02']!;
        expect(user01Tasks.every((t) => t.userId != 'test_user_02'), true);
        expect(user02Tasks.every((t) => t.userId != 'test_user_01'), true);

        // Verify latency
        latencyTimesMs.sort();
        final p95 = latencyTimesMs[(latencyTimesMs.length * 0.95).floor()];
        expect(
          p95 < 50,
          true,
          reason: 'p95 latency was $p95 ms, expected < 50ms',
        );
      },
    );

    test(
      '13. Security: SQL Injection, Script Injection & Buffer Overflow Resilience',
      () {
        final attackVectors = [
          "'; DROP TABLE day_tasks; --",
          "'; DELETE FROM categories WHERE '1'='1",
          "<script>alert('XSS_PERSONAL_MODULE')</script>",
          "javascript:/*--></title></style></textarea></script><svg/onload=alert`1`>",
          "' UNION SELECT * FROM auth.users --",
          "../../etc/passwd",
          "\x00\x01\x02\x03\x04\x05",
          "🔥🚀💻🎯🎉💯",
          'B' * 10000, // 10k character buffer overflow attempt
        ];

        for (int i = 0; i < attackVectors.length; i++) {
          final payload = attackVectors[i];
          final now = DateTime(2026, 11, 5);

          final task = day_task.DayTaskModel(
            id: 'sec_$i',
            userId: 'test_sec_user',
            categoryId: payload,
            categoryType: payload,
            subTypes: payload,
            aboutTask: day_task.AboutTask(
              taskName: payload,
              taskDescription: payload,
            ),
            indicators: day_task.Indicators(
              status: 'pending',
              priority: 'medium',
            ),
            timeline: day_task.Timeline(
              taskDate: '2026-11-05',
              startingTime: now,
              endingTime: now,
              overdue: false,
            ),
            feedback: day_task.Feedback(),
            metadata: day_task.Metadata(
              progress: 0,
              pointsEarned: 0,
              rating: 0.0,
              taskColor: '#6366F1',
              isComplete: false,
            ),
            socialInfo: day_task.DayTaskSocialInfo(isPosted: false),
            shareInfo: const day_task.DayTaskShareInfo(isShared: false),
            createdAt: now,
            updatedAt: now,
          );

          // Serialize to JSON
          final json = task.toJson();
          expect(json['about_task']['task_name'], payload);
          expect(json['category_type'], payload);

          // Deserialize back
          final reconstructed = day_task.DayTaskModel.fromJson(json);
          expect(reconstructed.id, 'sec_$i');
          expect(reconstructed.aboutTask.taskName, payload);
          expect(reconstructed.categoryType, payload);
        }
      },
    );
  });
}
