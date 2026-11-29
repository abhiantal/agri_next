// ============================================================
// FILE: test/unit/day_tasks_unit_test.dart
// PURPOSE: Exhaustive unit tests for DayTaskModel serialization,
//   SQL/PowerSync string-encoded JSONB round-trip, dd-MM-yyyy & malformed
//   date resilience, calculateStatus, evaluateTask scoring formulas,
//   CRITICAL recalculate() single AI penalty (-50) & [-100, 500] clamp guard,
//   DayTaskAIService quality scoring, and DayTaskNotificationService guards.
// ============================================================

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/features/personal/day_task_ai_service.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/notifications/services/day_task_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DayTaskModel Serialization & SQL/PowerSync Round-Trip', () {
    test('Full JSON & PowerSync string-encoded JSONB round-trip', () {
      final start = DateTime(2026, 6, 15, 9, 0);
      final end = DateTime(2026, 6, 15, 11, 0);
      final task = DayTaskModel(
        id: 'dt-unit-1',
        userId: 'usr-unit-1',
        categoryId: '11111111-1111-4111-8111-111111111111',
        categoryType: 'Engineering',
        subTypes: 'Deep Work',
        aboutTask: AboutTask(
          taskName: 'Implement Zero-Copy Serializer 🚀',
          taskDescription: 'Audit binary codecs and measure frame timings.',
          mediaUrl: 'usr-unit-1/dt-unit-1/spec.png',
          location: const TaskLocationModel(
            name: 'Home Lab',
            latitude: 28.6139,
            longitude: 77.2090,
            radiusMeters: 30,
          ),
        ),
        indicators: Indicators(
          status: 'completed',
          priority: 'high',
          difficulty: 'hard',
          visibility: 'followers',
        ),
        timeline: Timeline(
          taskDate: '2026-06-15',
          startingTime: start,
          endingTime: end,
          completionTime: DateTime(2026, 6, 15, 10, 45),
          overdue: false,
          timezone: 'Asia/Kolkata',
        ),
        feedback: Feedback(
          comments: FeedbackComments(
            items: [
              FeedbackItem(
                feedbackNumber: '1',
                text:
                    'Benchmarked serialization throughput across 5,000 objects.',
                mediaUrls: const ['usr-unit-1/dt-unit-1/proof1.jpg'],
                timestamp: '2026-06-15T05:15:00.000Z',
                isPass: true,
                submissionQuality: 'strong',
              ),
            ],
          ),
        ),
        metadata: Metadata(
          progress: 90,
          pointsEarned: 115,
          penaltyPoints: 0,
          netPoints: 115,
          rating: 4.5,
          taskColor: '#4CAF50',
          isComplete: true,
          submissionQuality: 'strong',
          taskInsights: TaskInsights(
            strengths: const ['Completed before scheduled window end'],
            areasForImprovement: const ['Attach profiling flamegraph'],
            patterns: InsightPatterns(
              completionTime: '10:45:00',
              timeBeforeDeadline: '15 minutes early',
              feedbackEntriesSubmitted: 1,
              averageFeedbackQuality: 'strong',
            ),
            performanceScore: 92,
            recommendations: const ['Reuse fixture harness for nightly checks'],
          ),
        ),
        socialInfo: DayTaskSocialInfo(
          isPosted: true,
          visibility: 'followers',
          postId: 'post-dt-1',
          likesCount: 5,
          commentsCount: 2,
          sharesCount: 1,
          visibilitySettings: const SectionVisibilitySettings(
            showOverview: true,
            showFeedback: true,
          ),
        ),
        shareInfo: DayTaskShareInfo(
          isShared: true,
          shareType: 'private',
          shareCount: 1,
          shareAnalytics: ShareAnalytics(
            sharedWithUsers: [
              SharedWithUser(
                userId: 'friend-1',
                displayName: 'Alex',
                sharedAt: DateTime(2026, 6, 15, 11, 0),
                isRevoked: false,
              ),
            ],
          ),
        ),
        createdAt: DateTime(2026, 6, 15, 7, 0),
        updatedAt: DateTime(2026, 6, 15, 11, 0),
      );

      final mapJson = task.toJson();
      final decodedMap = DayTaskModel.fromJson(mapJson);
      expect(decodedMap.id, task.id);
      expect(decodedMap.aboutTask.taskName, task.aboutTask.taskName);
      expect(decodedMap.metadata.taskInsights?.performanceScore, 92);
      expect(
        decodedMap.shareInfo.shareAnalytics?.sharedWithUsers?.first.userId,
        'friend-1',
      );

      // SQLite/PowerSync string-encoded JSONB row simulation
      final stringifiedRow = <String, dynamic>{
        'id': mapJson['id'],
        'user_id': mapJson['user_id'],
        'category_id': mapJson['category_id'],
        'category_type': mapJson['category_type'],
        'sub_types': mapJson['sub_types'],
        'about_task': jsonEncode(mapJson['about_task']),
        'indicators': jsonEncode(mapJson['indicators']),
        'timeline': jsonEncode(mapJson['timeline']),
        'feedback': jsonEncode(mapJson['feedback']),
        'metadata': jsonEncode(mapJson['metadata']),
        'social_info': jsonEncode(mapJson['social_info']),
        'share_info': jsonEncode(mapJson['share_info']),
        'created_at': mapJson['created_at'],
        'updated_at': mapJson['updated_at'],
      };
      final fromSqlite = DayTaskModel.fromJson(stringifiedRow);
      expect(fromSqlite.aboutTask.location?.name, 'Home Lab');
      expect(fromSqlite.feedbackCount, 1);
      expect(fromSqlite.socialInfo.postId, 'post-dt-1');
    });

    test(
      'Handles dd-MM-yyyy task_date, camelCase aliases & corrupted dates cleanly',
      () {
        final task = DayTaskModel.fromJson({
          'task_id': 'dt-legacy-1',
          'user_id': 'usr-1',
          'about_task': {
            'taskName': 'Legacy Task',
            'taskDescription': 'Alias check',
          },
          'indicators': {'status': 'pending', 'priority': 'high'},
          'timeline': {
            'task_date': '25-11-2026',
            'starting_time': '2026-11-25T09:00:00Z',
            'ending_time': '2026-11-25T10:30:00Z',
            'overdue': 0,
          },
          'feedback': {},
          'metadata': {
            'progress': 50.0,
            'points_earned': 40.0,
            'rating': 3,
            'is_complete': 0,
          },
          'social_info': {'is_posted': 0},
          'share_info': {'is_share': 1, 'is_visible_to_public': 0},
          'created_at': 'not-a-valid-date',
          'updated_at': null,
        });

        expect(task.scheduledDate.year, 2026);
        expect(task.scheduledDate.month, 11);
        expect(task.scheduledDate.day, 25);
        expect(task.aboutTask.taskName, 'Legacy Task');
        expect(task.shareInfo.isShared, isTrue);
        expect(task.shareInfo.isVisibleToPublic, isFalse);
        expect(task.metadata.progress, 50);
      },
    );
  });

  group('Status Transitions, Scoring & CRITICAL AI Penalty Regression', () {
    DayTaskModel buildTaskForScoring({
      required DateTime start,
      required DateTime end,
      DateTime? completion,
      String status = 'pending',
      String priority = 'medium',
      String difficulty = 'medium',
      int feedbackWords = 35,
      int mediaCount = 1,
      PenaltyInfo? penalty,
      bool isComplete = false,
    }) {
      final words = List.generate(feedbackWords, (i) => 'word$i').join(' ');
      return DayTaskModel(
        id: 'dt-score-1',
        userId: 'usr-score-1',
        categoryId: '',
        categoryType: 'Work',
        subTypes: 'Task',
        aboutTask: AboutTask(taskName: 'Scoring Audit Block'),
        indicators: Indicators(
          status: status,
          priority: priority,
          difficulty: difficulty,
        ),
        timeline: Timeline(
          taskDate:
              '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
          startingTime: start,
          endingTime: end,
          completionTime: completion,
          overdue: false,
        ),
        feedback: Feedback(
          comments: FeedbackComments(
            items: feedbackWords == 0 && mediaCount == 0
                ? const []
                : [
                    FeedbackItem(
                      feedbackNumber: '1',
                      text: words,
                      mediaUrls: List.generate(mediaCount, (i) => 'url_$i.jpg'),
                      timestamp: start.toUtc().toIso8601String(),
                    ),
                  ],
          ),
        ),
        metadata: Metadata(
          progress: 0,
          pointsEarned: 0,
          rating: 0.0,
          taskColor: '#667EEA',
          isComplete: isComplete,
          penalty: penalty,
        ),
        socialInfo: DayTaskSocialInfo(isPosted: false),
        shareInfo: const DayTaskShareInfo(isShared: false),
        createdAt: start,
        updatedAt: start,
      );
    }

    test('calculateStatus transitions accurately across lifecycle states', () {
      final start = DateTime(2026, 6, 15, 10, 0);
      final end = DateTime(2026, 6, 15, 11, 0);
      final task = buildTaskForScoring(
        start: start,
        end: end,
        feedbackWords: 0,
        mediaCount: 0,
      );

      expect(task.calculateStatus(now: DateTime(2026, 6, 15, 8, 0)), 'pending');
      expect(
        task.calculateStatus(now: DateTime(2026, 6, 15, 9, 30)),
        'upcoming',
      );
      expect(
        task.calculateStatus(now: DateTime(2026, 6, 15, 10, 30)),
        'inProgress',
      );
      expect(
        task.calculateStatus(now: DateTime(2026, 6, 15, 12, 0)),
        'overdue',
      );
      expect(task.calculateStatus(now: DateTime(2026, 6, 16, 0, 5)), 'missed');

      final withFeedback = buildTaskForScoring(start: start, end: end);
      expect(
        withFeedback.calculateStatus(now: DateTime(2026, 6, 15, 12, 0)),
        'completed',
      );

      final skipped = buildTaskForScoring(
        start: start,
        end: end,
        status: 'skipped',
      );
      expect(
        skipped.calculateStatus(now: DateTime(2026, 6, 16, 1, 0)),
        'skipped',
      );
    });

    test(
      'CRITICAL REGRESSION: recalculate() deducts -50 AI penalty ONLY ONCE and clamps to [-100, 500]',
      () {
        final start = DateTime(2026, 6, 15, 9, 0);
        final end = DateTime(2026, 6, 15, 10, 0);
        final onTime = DateTime(2026, 6, 15, 9, 55);

        final aiFailedTask = buildTaskForScoring(
          start: start,
          end: end,
          completion: onTime,
          status: 'completed',
          isComplete: true,
          feedbackWords: 30,
          mediaCount: 1,
          penalty: const PenaltyInfo(
            penaltyPoints: 50,
            reason: 'Proof mismatched task title',
            aiPenaltyApplied: true,
          ),
        );

        final eval = aiFailedTask.evaluateTask(now: onTime);
        expect(eval['penalty'], 50);

        final recalculated = aiFailedTask.recalculate(now: onTime);
        // Earned reset to 0 on AI verification failure; penalty MUST be 50 (not 100!)
        expect(recalculated.metadata.pointsEarned, 0);
        expect(recalculated.metadata.penaltyPoints, 50);
        expect(recalculated.metadata.netPoints, -50);
        expect(recalculated.metadata.penalty?.aiPenaltyApplied, isTrue);

        // With 2 hours overdue (10 pts) + 50 AI penalty -> total 60, netPoints -60
        final lateEnd = DateTime(2026, 6, 15, 12, 5);
        final aiPlusOverdue = buildTaskForScoring(
          start: start,
          end: end,
          completion: lateEnd,
          status: 'completed',
          isComplete: true,
          feedbackWords: 20,
          mediaCount: 1,
          penalty: const PenaltyInfo(
            penaltyPoints: 50,
            reason: 'AI Verification Failed',
            aiPenaltyApplied: true,
          ),
        ).recalculate(now: lateEnd);
        expect(aiPlusOverdue.metadata.penaltyPoints, 60);
        expect(aiPlusOverdue.metadata.netPoints, -60);

        // Extreme overdue + AI penalty stays clamped >= -100
        final wayLate = DateTime(2026, 6, 15, 23, 30);
        final clamped = buildTaskForScoring(
          start: start,
          end: end,
          completion: wayLate,
          status: 'completed',
          isComplete: true,
          feedbackWords: 10,
          mediaCount: 0,
          penalty: const PenaltyInfo(
            penaltyPoints: 50,
            reason: 'AI Verification Failed',
            aiPenaltyApplied: true,
          ),
        ).recalculate(now: wayLate);
        expect(clamped.metadata.netPoints, greaterThanOrEqualTo(-100));
      },
    );
  });

  group('DayTaskAIService Quality Scoring & Fallbacks', () {
    test(
      'calculateFeedbackQualityScore & mapQualityScoreToTier return deterministic tiers',
      () {
        SharedPreferences.setMockInitialValues({});

        final exceptional = DayTaskAIService.calculateFeedbackQualityScore(
          wordCount: 65,
          mediaCount: 3,
          isOnTime: true,
          learningsCount: 2,
          challengesCount: 2,
        );
        expect(exceptional, 100);
        expect(
          DayTaskAIService.mapQualityScoreToTier(exceptional),
          'exceptional',
        );

        final poor = DayTaskAIService.calculateFeedbackQualityScore(
          wordCount: 4,
          mediaCount: 0,
          isOnTime: true,
        );
        expect(DayTaskAIService.mapQualityScoreToTier(poor), 'poor');

        final insufficient = DayTaskAIService.calculateFeedbackQualityScore(
          wordCount: 1,
          mediaCount: 0,
          isOnTime: false,
        );
        expect(
          DayTaskAIService.mapQualityScoreToTier(insufficient),
          'insufficient',
        );
      },
    );

    test('generateFailureInsights returns structured coaching guidance', () {
      final start = DateTime(2026, 6, 15, 9, 0);
      final task = DayTaskModel(
        id: 'dt-ai-1',
        userId: 'usr-1',
        categoryId: '',
        categoryType: 'Focus',
        subTypes: 'Study',
        aboutTask: AboutTask(taskName: 'Compiler Lab'),
        indicators: Indicators(status: 'missed', priority: 'high'),
        timeline: Timeline(
          taskDate: '2026-06-15',
          startingTime: start,
          endingTime: start.add(const Duration(hours: 1)),
          overdue: true,
        ),
        feedback: Feedback(),
        metadata: Metadata(
          progress: 0,
          pointsEarned: 0,
          rating: 0.0,
          taskColor: '#F44336',
          isComplete: true,
        ),
        socialInfo: DayTaskSocialInfo(isPosted: false),
        shareInfo: const DayTaskShareInfo(isShared: false),
        createdAt: start,
        updatedAt: start,
      );

      final insights = DayTaskAIService().generateFailureInsights(task);
      expect(insights.strengths, isNotEmpty);
      expect(insights.areasForImprovement, isNotEmpty);
      expect(insights.recommendations.length, 3);
    });

    test(
      'DayTaskNotificationService empty/finished guards exit cleanly',
      () async {
        final service = DayTaskNotificationService();
        await service.cancelNotificationsForTask('');
        await service.cancelNotificationsForTask('   ');
      },
    );
  });
}
