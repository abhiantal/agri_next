// ============================================================
// FILE: test/unit/week_task_unit_test.dart
// PURPOSE: Exhaustive unit tests for WeekTaskModel serialization,
//   SQL/PowerSync key compatibility, timeline & schedule helpers,
//   scoring formulas, TimeSlotValidator, and malformed/edge inputs.
// ============================================================

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/features/personal/weekly_task_ai_service.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/repositories/week_task_repository.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/time_slot_manager_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WeekTaskModel Serialization & SQL/PowerSync Round-Trip', () {
    test('Full JSON & PowerSync string-encoded JSONB round-trip', () {
      final task = WeekTaskModel(
        id: 'wt-unit-1',
        userId: 'usr-unit-1',
        categoryId: 'cat-fit-1',
        categoryType: 'Fitness',
        subTypes: 'Strength Training',
        aboutTask: const AboutTask(
          taskName: 'Morning Kettlebell Routine 💪',
          taskDescription: '45-minute progressive kettlebell conditioning',
          mediaUrl: 'usr-unit-1/wt-unit-1/banner.jpg',
          location: TaskLocationModel(
            name: 'Home Gym',
            latitude: 28.6139,
            longitude: 77.2090,
            radiusMeters: 25,
          ),
        ),
        indicators: const Indicators(
          status: 'inProgress',
          priority: 'high',
          currentStreak: 4,
          bestStreak: 7,
          difficulty: 'moderate',
          visibility: 'followers',
        ),
        timeline: Timeline(
          isUnspecified: false,
          workingDays: const ['Monday', 'Wednesday', 'Friday'],
          hoursPerDay: 2,
          startDate: '2026-03-02',
          endDate: '2026-03-22',
          dailyTimeSlot: DailyTimeSlot(startTime: '06:30', endTime: '08:30'),
          totalWeeks: 3,
          totalDays: 9,
          timezone: 'Asia/Kolkata',
        ),
        weeklyInfo: WeeklyInfo(
          weeks: [
            Week(
              weekId: 'week_1',
              weekNumber: 1,
              startDate: '2026-03-02',
              endDate: '2026-03-08',
              isCompleted: true,
              metrics: WeekMetrics(
                progress: 85,
                pointsEarned: 120,
                penaltyPoints: 10,
                netPoints: 110,
                rating: 4.5,
                completedDays: 3,
                missedDays: 0,
                totalScheduledDays: 3,
                streakDays: 3,
                consistencyPercentage: 100,
              ),
              weeklyInsights: WeeklyInsights(
                strengths: const ['Consistent 6:30 AM starts'],
                recommendations: const ['Increase swing volume week 2'],
                milestones: const ['Week 1 Zero Misses'],
              ),
            ),
          ],
        ),
        feedback: Feedback(
          dailyProgressList: DailyProgressList(
            dailyFeedbacks: [
              DailyFeedback(
                dayId: 'day_2026_03_02',
                dayOfWeek: 'Monday',
                scheduledDate: '2026-03-02',
                feedbackCount: 2,
                feedbackTimestamps: const ['2026-03-02T07:00:00.000'],
                content: const FeedbackContent(
                  feedbackText: 'Solid tempo and clean form across 5 sets.',
                  keyLearnings: ['Hip hinge cues prevented lower-back fatigue'],
                  challengesFaced: ['Grip tired on final set'],
                  mediaUrls: [
                    MediaUrl(
                      type: 'image/jpeg',
                      url: 'usr-unit-1/wt-unit-1/proof1.jpg',
                    ),
                  ],
                ),
                metrics: DailyMetrics(
                  status: 'completed',
                  isComplete: true,
                  progress: 100,
                  pointsEarned: 45,
                  penaltyPoints: 0,
                  netPoints: 45,
                  rating: 4.6,
                  timeSpentHours: 2.0,
                  submissionQuality: 'excellent',
                  isVisibleToPublic: false,
                ),
              ),
            ],
          ),
        ),
        metadata: const Metadata(
          status: 'inProgress',
          progress: 85,
          rating: 4.5,
          durationBonus: 10,
          pointsEarned: 120,
          penaltyPoints: 10,
          netTotalPoints: 110,
          completedDays: 3,
          missedDays: 0,
          totalScheduledDays: 9,
          consistencyScore: 100.0,
          bestDay: 'Monday',
        ),
        socialInfo: WeeklyTaskSocialInfo(
          isPosted: true,
          visibility: 'followers',
          postId: 'post-99',
          likesCount: 5,
          commentsCount: 2,
          sharesCount: 1,
          visibilitySettings: const SectionVisibilitySettings(
            showOverview: true,
            showWeeklyInfo: true,
            showFeedback: false,
            showMetadata: true,
            showSocialInfo: true,
          ),
        ),
        shareInfo: WeeklyTaskShareInfo(
          isShared: true,
          shareType: 'direct',
          shareCount: 1,
          isVisibleToPublic: true,
          shareAnalytics: ShareAnalytics(
            views: 3,
            uniqueViewers: 2,
            sharedWithUsers: [
              SharedWithUser(
                userId: 'friend-1',
                displayName: 'Friend',
                sharedAt: DateTime(2026, 3, 3, 10),
              ),
            ],
          ),
        ),
        createdAt: '2026-03-01T08:00:00.000Z',
        updatedAt: '2026-03-08T09:00:00.000Z',
      );

      final json = task.toJson();
      expect(json['id'], 'wt-unit-1');
      expect(json['user_id'], 'usr-unit-1');
      // WeekTaskModel.toJson() encodes JSONB sub-objects as strings for PowerSync SQLite
      final aboutJson =
          jsonDecode(json['about_task'] as String) as Map<String, dynamic>;
      final timelineJson =
          jsonDecode(json['timeline'] as String) as Map<String, dynamic>;
      final shareJson =
          jsonDecode(json['share_info'] as String) as Map<String, dynamic>;
      expect(aboutJson['task_name'], 'Morning Kettlebell Routine 💪');
      expect(
        (timelineJson['daily_time_slot'] as Map<String, dynamic>)['start_time'],
        '06:30',
      );
      expect(
        (timelineJson['daily_time_slot'] as Map<String, dynamic>)['end_time'],
        '08:30',
      );
      expect(shareJson['is_shared'], isTrue);

      // Direct SQLite/PowerSync string-JSONB round-trip + decoded Map round-trip
      final directRestored = WeekTaskModel.fromJson(json);
      expect(directRestored.aboutTask?.taskName, task.aboutTask?.taskName);

      final decoded = <String, dynamic>{};
      for (final entry in json.entries) {
        if (entry.value is String &&
            (entry.value as String).trim().startsWith('{')) {
          decoded[entry.key] = jsonDecode(entry.value as String);
        } else {
          decoded[entry.key] = entry.value;
        }
      }

      final restored = WeekTaskModel.fromJson(decoded);
      expect(restored.id, task.id);
      expect(restored.userId, task.userId);
      expect(restored.aboutTask?.taskName, task.aboutTask?.taskName);
      expect(restored.location?.name, 'Home Gym');
      expect(restored.timeline?.dailyTimeSlot?.startTime, '06:30');
      expect(restored.timeline?.dailyTimeSlot?.endTime, '08:30');
      expect(restored.weeklyInfo?.weeks?.length, 1);
      expect(restored.totalFeedbacks, 2);
      expect(restored.socialInfo?.visibilitySettings?.showFeedback, isFalse);
      expect(
        restored.shareInfo?.shareAnalytics?.sharedWithUsers?.first.userId,
        'friend-1',
      );
    });

    test(
      'Backward-compatible Timeline parsing supports camelCase & snake_case',
      () {
        final legacyJson = <String, dynamic>{
          'working_days': ['Mon', 'Thu'],
          'startDate': '2026-04-01',
          'endDate': '2026-04-14',
          'daily_time_slot': {'startTime': '07:00', 'endTime': '09:00'},
          'hours_per_day': 2,
        };
        final timeline = Timeline.fromJson(legacyJson);
        expect(timeline.workingDays, ['Mon', 'Thu']);
        expect(timeline.dailyTimeSlot?.startTime, '07:00');
        expect(timeline.dailyTimeSlot?.endTime, '09:00');
        expect(timeline.startingTime, '07:00');
        expect(timeline.endingTime, '09:00');
      },
    );

    test('Malformed/empty JSON does not throw', () {
      final safe = WeekTaskModel.fromJson(<String, dynamic>{
        'id': 'malformed-1',
        'about_task': 'not-json',
        'indicators': 123,
        'timeline': {'start_date': 'invalid-date', 'end_date': ''},
        'feedback': <String, dynamic>{},
      });
      expect(safe.id, 'malformed-1');
      expect(safe.totalFeedbacks, 0);
      expect(safe.isCompleted, isFalse);
      expect(safe.isDateScheduled(DateTime(2026, 5, 1)), isFalse);
    });
  });

  group('Timeline Date, Window & Lock Helpers', () {
    test('isScheduledDate respects date range and working_days', () {
      final tl = Timeline(
        workingDays: const ['Monday', 'Wednesday'],
        startDate: '2026-05-04', // Monday
        endDate: '2026-05-10', // Sunday
        dailyTimeSlot: DailyTimeSlot(startTime: '09:00', endTime: '11:00'),
      );

      expect(tl.isScheduledDate(DateTime(2026, 5, 4)), isTrue); // Mon in range
      expect(tl.isScheduledDate(DateTime(2026, 5, 5)), isFalse); // Tue off
      expect(tl.isScheduledDate(DateTime(2026, 5, 6)), isTrue); // Wed in range
      expect(
        tl.isScheduledDate(DateTime(2026, 5, 11)),
        isFalse,
      ); // Next Mon out of range
    });

    test(
      'isTaskLocked locks completed, missed, failed, and passed endDate',
      () {
        final completedTask = WeekTaskModel(
          id: 'lock-1',
          indicators: const Indicators(status: 'completed'),
          timeline: Timeline(endDate: '2099-01-01'),
        );
        expect(completedTask.isTaskLocked(), isTrue);

        final passedTask = WeekTaskModel(
          id: 'lock-2',
          indicators: const Indicators(status: 'inProgress'),
          timeline: Timeline(endDate: '2020-01-01'),
        );
        expect(passedTask.isTaskLocked(), isTrue);

        final activeTask = WeekTaskModel(
          id: 'lock-3',
          indicators: const Indicators(status: 'inProgress'),
          timeline: Timeline(endDate: '2099-01-01'),
        );
        expect(activeTask.isTaskLocked(), isFalse);
      },
    );
  });

  group('Business Scoring, AI Quality Tiers & TimeSlotValidator', () {
    test('calculateDurationBonus returns expected duration tiers', () {
      expect(WeekTaskRepository.calculateDurationBonus(0), 5);
      expect(WeekTaskRepository.calculateDurationBonus(1), 10);
      expect(WeekTaskRepository.calculateDurationBonus(2), 10);
      expect(WeekTaskRepository.calculateDurationBonus(3), 15);
      expect(WeekTaskRepository.calculateDurationBonus(4), 20);
      expect(WeekTaskRepository.calculateDurationBonus(5), 30);
      expect(WeekTaskRepository.calculateDurationBonus(6), 40);
      expect(WeekTaskRepository.calculateDurationBonus(7), 50);
      expect(WeekTaskRepository.calculateDurationBonus(8), 70);
      expect(WeekTaskRepository.calculateDurationBonus(9), 80);
      expect(WeekTaskRepository.calculateDurationBonus(12), 100);
    });

    test(
      'WeeklyTaskAIService quality scoring & tier mapping are monotonic',
      () {
        final high = WeeklyTaskAIService.calculateFeedbackQualityScore(
          wordCount: 110,
          mediaCount: 3,
          isOnTime: true,
          hasReflections: true,
        );
        final mid = WeeklyTaskAIService.calculateFeedbackQualityScore(
          wordCount: 35,
          mediaCount: 1,
          isOnTime: true,
        );
        final low = WeeklyTaskAIService.calculateFeedbackQualityScore(
          wordCount: 2,
          mediaCount: 0,
          isOnTime: false,
        );

        expect(high, 100);
        expect(WeeklyTaskAIService.mapQualityScoreToTier(high), 'exceptional');
        expect(mid, greaterThan(45));
        expect(low, lessThan(25));
        expect(WeeklyTaskAIService.mapQualityScoreToTier(0), 'insufficient');
      },
    );

    test(
      'TimeSlotValidator detects invalid ranges and overlapping slots',
      () async {
        SharedPreferences.setMockInitialValues({});
        final existing = [
          TimeSlot(startTime: '7:00 AM', endTime: '9:00 AM'),
          TimeSlot(startTime: '6:00 PM', endTime: '8:00 PM'),
        ];

        expect(
          TimeSlotValidator.isValidTimeRange('9:00 AM', '7:00 AM'),
          isFalse,
        );
        expect(
          TimeSlotValidator.isValidTimeRange('7:00 AM', '7:00 AM'),
          isFalse,
        );
        expect(
          TimeSlotValidator.isValidTimeRange('7:00 AM', '8:00 AM'),
          isTrue,
        );

        final overlapping = TimeSlot(startTime: '8:00 AM', endTime: '10:00 AM');
        final nonOverlapping = TimeSlot(
          startTime: '9:00 AM',
          endTime: '11:00 AM',
        );

        expect(TimeSlotValidator.isOverlapping(overlapping, existing), isTrue);
        expect(
          TimeSlotValidator.getOverlappingSlot(overlapping, existing),
          existing.first,
        );
        expect(
          TimeSlotValidator.isOverlapping(nonOverlapping, existing),
          isFalse,
        );
        expect(
          TimeSlotValidator.isOverlapping(
            overlapping,
            existing,
            ignoreIndex: 0,
          ),
          isFalse,
        );

        // Save & reload via SharedPreferences
        expect(await TimeSlotPreferences.saveTimeSlots(existing), isTrue);
        final loaded = await TimeSlotPreferences.loadTimeSlots();
        expect(loaded.length, 2);
        expect(loaded.first.startTime, '7:00 AM');
      },
    );
  });
}
