// ============================================================
// FILE: test/unit/long_goal_unit_test.dart
// PURPOSE: Exhaustive unit tests for LongGoalModel serialization,
//   SQL/PowerSync JSONB round-trip, malformed/adversarial JSON recovery,
//   R9 status lifecycle, write-lock checks, AI service JSON safety,
//   and notification service null/empty-ID guards.
// ============================================================

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/features/personal/long_goal_ai_service.dart';
import 'package:time_chart/ai_services/models/ai_response_model.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/notifications/services/long_goal_notification_service.dart';

class _MockUniversalAIService extends Mock implements UniversalAIService {}

class _MockTokenManagerService extends Mock implements TokenManagerService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(NovaTaskCategory.highVolumeFast);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LongGoalModel Serialization & SQL/PowerSync Round-Trip', () {
    test('Full JSON & PowerSync string-encoded JSONB round-trip', () {
      final goal = LongGoalModel(
        id: 'lg-unit-1',
        userId: 'usr-unit-1',
        categoryId: 'cat-lg-1',
        categoryType: 'Career',
        subTypes: 'Systems Architecture',
        title: 'Master Distributed Systems 🚀',
        description: const Description(
          need: 'Design fault-tolerant services at scale',
          motivation: 'Lead principal architecture reviews',
          outcome: 'Ship 99.99% reliable core pipeline',
          mediaUrl: 'usr-unit-1/lg-unit-1/cover.jpg',
          location: TaskLocationModel(
            name: 'Home Study',
            latitude: 28.6139,
            longitude: 77.2090,
            radiusMeters: 30,
          ),
        ),
        timeline: const Timeline(
          workingDays: ['Monday', 'Wednesday', 'Friday'],
          hoursPerDay: 2,
          startDate: '2026-03-02T00:00:00.000Z',
          endDate: '2026-04-12T23:59:59.000Z',
          dailyTimeSlot: DailyTimeSlot(startTime: '06:30', endTime: '08:30'),
          totalWeeks: 6,
          totalDays: 18,
          timezone: 'Asia/Kolkata',
        ),
        indicators: const Indicators(
          status: 'in_progress',
          priority: 'high',
          difficulty: 'hard',
          visibility: 'followers',
          currentStreak: 4,
          bestStreak: 7,
        ),
        weeklyInfo: WeeklyInfo(
          currentWeek: 'week_1',
          totalWeeks: 6,
          weeks: [
            Weeks(
              weekId: 'week_1',
              weekNumber: 1,
              weeklyGoal: 'Consensus algorithms deep dive',
              startDate: '2026-03-02',
              endDate: '2026-03-08',
              isCompleted: false,
              weeklyPlan: const WeeklyPlan(
                milestone: 'Implement Raft state machine',
                focusAreas: ['Leader election', 'Log replication'],
                dailyBreakdown: {
                  'Monday': 'Read Raft paper',
                  'Wednesday': 'Code',
                },
                motivationalNote: 'Stay consistent!',
              ),
              metrics: const WeekMetrics(
                progress: 65,
                pointsEarned: 80,
                penaltyPoints: 0,
                netPoints: 80,
                rating: 4.5,
                completedDays: 2,
                totalScheduledDays: 3,
                consistencyPercentage: 67,
              ),
            ),
          ],
        ),
        metadata: const Metadata(
          overallStats: OverallStats(
            totalProgress: 42,
            averageWeeklyProgress: 42,
            averageRating: 4.5,
            totalPointsEarned: 80,
            totalPenaltyPoints: 0,
            netTotalPoints: 80,
            consistencyScore: 67,
            overallStreak: 4,
            bestStreak: 7,
            totalCompletedDays: 2,
            totalScheduledDays: 18,
            totalMissedDays: 0,
            completionRate: 11,
            taskStack: 1,
          ),
          rewardsSummary: RewardsSummary(
            totalRewardsEarned: 1,
            highestTierAchieved: 'flame',
            highestTierLevel: 2,
            totalRewardPoints: 80,
            totalAchievementBonus: 20,
            rewardTiersUnlocked: ['spark', 'flame'],
          ),
        ),
        feedback: Feedback(
          totalEntries: 1,
          weeklyLogs: [
            WeeklyLog(
              weekId: 'week_1',
              weekNumber: 1,
              totalDailyFeedbacks: 1,
              dailyFeedbacks: [
                DailyFeedbackEntry(
                  dayId: '20260302',
                  dayOfWeek: 'Monday',
                  feedbackDate: '2026-03-02T08:15:00.000Z',
                  scheduledDate: '2026-03-02T00:00:00.000Z',
                  isOnTime: true,
                  submissionDelayMinutes: 0,
                  content: const FeedbackContent(
                    feedbackCount: 1,
                    feedbackText: 'Implemented election timers cleanly',
                    keyLearnings: ['Randomized timeouts avoid split votes'],
                    challengesFaced: ['Edge timer race'],
                    mediaUrls: [MediaUrl(type: 'image', url: 'img/1.jpg')],
                  ),
                  metrics: const DailyMetrics(
                    progress: 100,
                    pointsEarned: 40,
                    penaltyPoints: 0,
                    netPoints: 40,
                    rating: 4.5,
                    timeSpentHours: 2.0,
                    isComplete: true,
                    status: 'completed',
                    submissionQuality: 'detailed',
                  ),
                  dayInsights: const DayInsights(
                    strengths: ['Strong pacing'],
                    areasForImprovement: ['Add unit tests early'],
                    performanceScore: 9.0,
                    tomorrowFocus: 'Replication state',
                  ),
                ),
              ],
            ),
          ],
        ),
        socialInfo: LongGoalSocialInfo(
          isPosted: true,
          visibility: 'followers',
          postId: 'post-lg-1',
          likesCount: 12,
          commentsCount: 3,
          sharesCount: 1,
          postInsights: PostInsights(
            engagementRate: '14%',
            reach: 120,
            audienceSentiment: 'positive',
            topComments: [
              const TopComment(
                user: 'alex',
                text: 'Great progress!',
                timestamp: '2026-03-02T10:00:00Z',
              ),
            ],
          ),
          visibilitySettings: const SectionVisibilitySettings(
            showOverview: true,
            showWeeklyInfo: false,
            showFeedback: true,
          ),
        ),
        shareInfo: LongGoalShareInfo(
          isShared: true,
          shareType: 'chat',
          shareCount: 2,
          shareAnalytics: ShareAnalytics(
            views: 5,
            uniqueViewers: 3,
            clickThroughRate: '60%',
            sharedWithUsers: [
              SharedWithUser(
                userId: 'chat-1',
                displayName: 'Study Buddies',
                sharedAt: DateTime(2026, 3, 2, 9, 0),
                isRevoked: false,
              ),
            ],
          ),
        ),
        createdAt: '2026-03-01T00:00:00.000Z',
        updatedAt: '2026-03-02T08:30:00.000Z',
      );

      final sqliteMap = goal.toJson();
      expect(sqliteMap['title'], 'Master Distributed Systems 🚀');
      expect(sqliteMap['description'], isA<String>());
      expect(sqliteMap['timeline'], isA<String>());
      expect(sqliteMap['weekly_info'], isA<String>());
      expect(sqliteMap['metadata'], isA<String>());
      expect(sqliteMap['feedback'], isA<String>());

      final hydrated = LongGoalModel.fromJson(sqliteMap);
      expect(hydrated.id, 'lg-unit-1');
      expect(hydrated.title, 'Master Distributed Systems 🚀');
      expect(hydrated.description?.location?.name, 'Home Study');
      expect(hydrated.timeline?.totalWeeks, 6);
      expect(
        hydrated.weeklyInfo?.weeks?.first.weeklyPlan?.dailyBreakdown?['Monday'],
        'Read Raft paper',
      );
      expect(
        hydrated
            .feedback
            ?.weeklyLogs
            ?.first
            .dailyFeedbacks
            ?.first
            .content
            ?.keyLearnings,
        ['Randomized timeouts avoid split votes'],
      );
      expect(hydrated.socialInfo?.visibilitySettings?.showWeeklyInfo, isFalse);
      expect(
        hydrated.shareInfo?.shareAnalytics?.sharedWithUsers?.first.userId,
        'chat-1',
      );
    });

    test(
      'Adversarial & malformed JSON string/num coercion recovers safely',
      () {
        final malformed = <String, dynamic>{
          'id': 'lg-mal-1',
          'user_id': 'usr-1',
          'title': 'Resilience Test',
          'timeline': jsonEncode({
            'working_days': ['Monday'],
            'hours_per_day': '3',
            'total_weeks': '4.0',
            'total_days': '12',
            'start_date': '2026-01-01',
            'end_date': '2026-01-31',
          }),
          'indicators': jsonEncode({
            'status': 'in_progress',
            'current_streak': '5',
            'best_streak': '9',
          }),
          'weekly_info': jsonEncode({
            'total_weeks': '4',
            'weeks': [
              {
                'week_id': 'week_1',
                'week_number': '1',
                'is_completed': 'true',
                'weekly_plan': {
                  'milestone': 'Phase 1',
                  'daily_breakdown': {'Monday': 123, 'Tuesday': true},
                },
                'metrics': {
                  'progress': '75.5',
                  'rating': '4.25',
                  'is_visible_to_public': 'false',
                },
              },
            ],
          }),
          'feedback': jsonEncode({
            'total_entries': '2',
            'weekly_logs': [
              {
                'week_id': 'week_1',
                'week_number': '1',
                'total_daily_feedbacks': '1',
                'daily_feedbacks': [
                  {
                    'day_id': '1',
                    'is_on_time': '1',
                    'submission_delay_minutes': '12',
                    'content': {
                      'feedback_count': '3',
                      'feedback_text': 'Solid',
                    },
                    'metrics': {
                      'progress': '80',
                      'rating': '4.0',
                      'is_complete': 'true',
                    },
                    'day_insights': {'performance_score': '8.5'},
                  },
                ],
              },
            ],
          }),
          'social_info': jsonEncode({
            'is_posted': 'true',
            'likes_count': '10',
            'post_insights': {
              'reach': '99',
              'top_comments': [
                {'user': 'u2', 'text': 'nice'},
              ],
            },
            'visibility_settings': {'show_overview': false},
          }),
          'share_info': jsonEncode({
            'is_shared': 'true',
            'share_count': '4',
            'share_analytics': {
              'views': '10',
              'shares_per_recipient': '2.5',
              'shared_with_users': [
                {
                  'user_id': 'u3',
                  'display_name': 'Peer',
                  'shared_at': 'not-a-valid-date',
                  'is_revoked': 1,
                },
              ],
            },
          }),
        };

        final parsed = LongGoalModel.fromJson(malformed);
        expect(parsed.timeline?.hoursPerDay, 3);
        expect(parsed.timeline?.totalWeeks, 4);
        expect(parsed.timeline?.totalDays, 12);
        expect(parsed.indicators?.currentStreak, 5);
        expect(parsed.weeklyInfo?.weeks?.first.isCompleted, isTrue);
        expect(
          parsed.weeklyInfo?.weeks?.first.weeklyPlan?.dailyBreakdown?['Monday'],
          '123',
        );
        expect(parsed.weeklyInfo?.weeks?.first.metrics?.progress, 75);
        expect(parsed.weeklyInfo?.weeks?.first.metrics?.rating, 4.25);
        expect(
          parsed.weeklyInfo?.weeks?.first.metrics?.isVisibleToPublic,
          isFalse,
        );
        expect(
          parsed.feedback?.weeklyLogs?.first.dailyFeedbacks?.first.isOnTime,
          isTrue,
        );
        expect(
          parsed
              .feedback
              ?.weeklyLogs
              ?.first
              .dailyFeedbacks
              ?.first
              .metrics
              ?.isComplete,
          isTrue,
        );
        expect(parsed.socialInfo?.likesCount, 10);
        expect(parsed.socialInfo?.visibilitySettings?.showOverview, isFalse);
        expect(
          parsed.shareInfo?.shareAnalytics?.sharedWithUsers?.first.isRevoked,
          isTrue,
        );
        expect(
          parsed.shareInfo?.shareAnalytics?.sharedWithUsers?.first.sharedAt,
          isA<DateTime>(),
        );
      },
    );
  });

  group('LongGoalModel Business Logic & Write Lock', () {
    test(
      'calculateGoalStatus covers upcoming, in_progress, completed, missed',
      () {
        final now = DateTime(2026, 6, 15, 12, 0);

        expect(
          LongGoalModel.calculateGoalStatus(
            startDate: DateTime(2026, 6, 20),
            endDate: DateTime(2026, 7, 20),
            createdDate: DateTime(2026, 6, 1),
            totalScheduledDays: 10,
            totalCompletedDays: 0,
            avgProgress: 0,
            avgRating: 0,
            completionRate: 0,
            now: now,
          ),
          'upcoming',
        );

        expect(
          LongGoalModel.calculateGoalStatus(
            startDate: DateTime(2026, 6, 1),
            endDate: DateTime(2026, 6, 30),
            createdDate: DateTime(2026, 5, 25),
            totalScheduledDays: 10,
            totalCompletedDays: 3,
            avgProgress: 30,
            avgRating: 4.0,
            completionRate: 30,
            now: now,
          ),
          'in_progress',
        );

        expect(
          LongGoalModel.calculateGoalStatus(
            startDate: DateTime(2026, 5, 1),
            endDate: DateTime(2026, 6, 1),
            createdDate: DateTime(2026, 4, 25),
            totalScheduledDays: 10,
            totalCompletedDays: 10,
            avgProgress: 100,
            avgRating: 4.5,
            completionRate: 100,
            now: now,
          ),
          'completed',
        );

        expect(
          LongGoalModel.calculateGoalStatus(
            startDate: DateTime(2026, 5, 1),
            endDate: DateTime(2026, 6, 1),
            createdDate: DateTime(2026, 4, 25),
            totalScheduledDays: 10,
            totalCompletedDays: 0,
            avgProgress: 0,
            avgRating: 0,
            completionRate: 0,
            now: now,
          ),
          'missed',
        );
      },
    );

    test('isWithinActivePeriod enforces end-of-day lock properly', () {
      final pastGoal = LongGoalModel(
        id: 'g-past',
        timeline: Timeline(startDate: '2020-01-01', endDate: '2020-01-31'),
      );
      expect(pastGoal.isWithinActivePeriod, isFalse);

      final todayStr = DateTime.now().toIso8601String();
      final todayGoal = LongGoalModel(
        id: 'g-today',
        timeline: Timeline(startDate: todayStr, endDate: todayStr),
      );
      expect(todayGoal.isWithinActivePeriod, isTrue);
    });
  });

  group('LongGoalAIService & Notification Service Hardening', () {
    test(
      'LongGoalAIService handles array JSON & token quota fallbacks safely',
      () async {
        final mockAi = _MockUniversalAIService();
        final mockTokens = _MockTokenManagerService();

        when(() => mockTokens.estimateTokensFromText(any())).thenReturn(100);
        when(
          () => mockTokens.canUseTokens(any(), any()),
        ).thenAnswer((_) async => true);
        when(
          () => mockAi.generateResponse(
            prompt: any(named: 'prompt'),
            systemPrompt: any(named: 'systemPrompt'),
            taskCategory: any(named: 'taskCategory'),
            maxTokens: any(named: 'maxTokens'),
            temperature: any(named: 'temperature'),
            sourceTable: any(named: 'sourceTable'),
            sourceRecordId: any(named: 'sourceRecordId'),
            contextType: any(named: 'contextType'),
            aiUsageSource: any(named: 'aiUsageSource'),
          ),
        ).thenAnswer(
          (_) async => AiResponseModel(
            isSuccess: true,
            response: '["unexpected_json_array"]',
            totalTokens: 10,
            provider: AIProvider.localOffline,
            processingTime: Duration.zero,
          ),
        );

        final aiService = LongGoalAIService(
          aiService: mockAi,
          tokenManager: mockTokens,
        );
        final goal = const LongGoalModel(
          id: 'lg-ai-1',
          userId: 'usr-ai-1',
          title: 'Learn Rust',
        );

        // Should fall back gracefully instead of throwing TypeError cast error
        final insights = await aiService.generateGoalInsights(
          userId: 'usr-ai-1',
          goal: goal,
        );
        expect(insights, isNotNull);
        expect(insights?['strengths'], isA<List>());

        final dayInsights = await aiService.generateDayInsights(
          userId: 'usr-ai-1',
          goal: goal,
          feedback: const DailyFeedbackEntry(dayId: '1'),
        );
        expect(dayInsights, isNotNull);
        expect(dayInsights?['performance_score'], isNotNull);
      },
    );

    test(
      'LongGoalAIService falls back cleanly on non-JSON offline notices or failed AI responses',
      () async {
        final mockAi = _MockUniversalAIService();
        final mockTokens = _MockTokenManagerService();

        when(() => mockTokens.estimateTokensFromText(any())).thenReturn(50);
        when(
          () => mockTokens.canUseTokens(any(), any()),
        ).thenAnswer((_) async => true);
        when(
          () => mockAi.generateResponse(
            prompt: any(named: 'prompt'),
            systemPrompt: any(named: 'systemPrompt'),
            taskCategory: any(named: 'taskCategory'),
            maxTokens: any(named: 'maxTokens'),
            temperature: any(named: 'temperature'),
            sourceTable: any(named: 'sourceTable'),
            sourceRecordId: any(named: 'sourceRecordId'),
            contextType: any(named: 'contextType'),
            aiUsageSource: any(named: 'aiUsageSource'),
          ),
        ).thenAnswer(
          (_) async => AiResponseModel(
            isSuccess: false,
            response: '! **No Internet Connection**',
            error: 'Cloud AI rate limit (402) reached',
            totalTokens: 0,
            provider: AIProvider.localOffline,
            processingTime: Duration.zero,
          ),
        );

        final aiService = LongGoalAIService(
          aiService: mockAi,
          tokenManager: mockTokens,
        );
        const goal = LongGoalModel(
          id: 'lg-ai-2',
          userId: 'usr-ai-2',
          title: 'Master Algorithms',
        );

        final insights = await aiService.generateGoalInsights(
          userId: 'usr-ai-2',
          goal: goal,
        );
        expect(insights, isNotNull);
        expect(insights?['strengths'], isA<List>());

        final suggestions = await aiService.generateSuggestions(
          userId: 'usr-ai-2',
          goal: goal,
        );
        expect(suggestions, isNotEmpty);

        final daily = await aiService.verifyDailyProgress(
          userId: 'usr-ai-2',
          goal: goal,
          dayFeedbacks: const [
            DailyFeedbackEntry(
              dayId: 'd1',
              content: FeedbackContent(
                feedbackText:
                    'Completed two dynamic programming problem sets covering knapsack, LCS, and tree DP with full unit test coverage and documented edge cases.',
                keyLearnings: [
                  'Top-down memoization vs bottom-up state compression',
                ],
              ),
            ),
          ],
          weekId: 'w1',
          scheduledDate: DateTime(2026, 11, 27),
        );
        expect(daily.verified, isTrue);
      },
    );

    test(
      'LongGoalNotificationService guards blank and null goal IDs',
      () async {
        final notif = LongGoalNotificationService();
        await notif.scheduleNotificationsForGoal(const LongGoalModel(id: null));
        await notif.scheduleNotificationsForGoal(const LongGoalModel(id: '  '));
        await notif.rescheduleNotificationsForGoal(const LongGoalModel(id: ''));
        await notif.cancelNotificationsForGoal('');
      },
    );
  });

  group('LongGoal Daily Tasks, Overdue Feedback Cards & Penalty Helpers', () {
    test(
      'buildFeedbackEntries synthesizes overdue cards & daily tasks when weeklyLogs is empty',
      () {
        final goal = LongGoalModel(
          id: 'lg-fb-empty',
          userId: 'u1',
          title: 'Algorithm Mastery',
          timeline: const Timeline(
            workingDays: ['Monday', 'Wednesday', 'Friday'],
            hoursPerDay: 2,
            startDate: '2026-11-23T00:00:00.000Z', // Monday
            endDate: '2026-12-20T23:59:59.000Z',
            dailyTimeSlot: DailyTimeSlot(startTime: '07:00', endTime: '09:00'),
          ),
          weeklyInfo: WeeklyInfo(
            weeks: [
              Weeks(
                weekId: 'week_1',
                weekNumber: 1,
                weeklyGoal: 'Complete DP foundations',
                startDate: '2026-11-23',
                endDate: '2026-11-29',
                weeklyPlan: const WeeklyPlan(
                  dailyBreakdown: {
                    'monday': 'Solve 3 knapsack problems',
                    'Wednesday': 'Review memoization patterns',
                    'Friday': 'Timed DP contest set',
                  },
                ),
              ),
            ],
          ),
          feedback: const Feedback(totalEntries: 0, weeklyLogs: []),
        );

        // Friday Nov 27 at 08:00 AM (before Friday 09:00 endTime)
        final morningEntries = goal.buildFeedbackEntries(
          now: DateTime(2026, 11, 27, 8, 0),
        );
        // Monday Nov 23 (5 days overdue = -50), Wednesday Nov 25 (3 days overdue = -30), Friday Nov 27 (pending active today)
        expect(morningEntries.length, 3);
        // Sorted newest first
        expect(morningEntries[0].date, DateTime(2026, 11, 27));
        expect(morningEntries[0].status, 'pending');
        expect(morningEntries[0].penaltyPoints, 0);
        expect(morningEntries[0].dailyTask, 'Timed DP contest set');
        expect(morningEntries[0].feedbackCount, 0);

        expect(morningEntries[1].date, DateTime(2026, 11, 25));
        expect(morningEntries[1].status, 'overdue');
        expect(morningEntries[1].penaltyPoints, 30);
        expect(morningEntries[1].netPoints, -30);
        expect(morningEntries[1].dailyTask, 'Review memoization patterns');
        expect(morningEntries[1].penaltyReason, isNotEmpty);
        expect(morningEntries[1].feedbackCount, 0);

        expect(morningEntries[2].date, DateTime(2026, 11, 23));
        expect(morningEntries[2].status, 'overdue');
        expect(morningEntries[2].penaltyPoints, 50);
        expect(morningEntries[2].netPoints, -50);
        expect(morningEntries[2].dailyTask, 'Solve 3 knapsack problems');

        // After Friday 09:00 AM cutoff -> Friday also transitions to overdue (-10 pts)
        final afternoonEntries = goal.buildFeedbackEntries(
          now: DateTime(2026, 11, 27, 10, 0),
        );
        expect(afternoonEntries.length, 3);
        expect(afternoonEntries.every((e) => e.status == 'overdue'), isTrue);
        expect(afternoonEntries.map((e) => e.penaltyPoints).toList(), [
          10,
          30,
          50,
        ]);

        // Overdue daily penalty is capped at -100 max per daily feedback
        expect(
          LongGoalModel.calculateDailyOverduePenalty(
            DateTime(2026, 11, 10),
            referenceNow: DateTime(2026, 11, 27),
          ),
          100,
        );
      },
    );

    test(
      'buildFeedbackEntries handles flexible null & 12h AM/PM endTime and transitions to missed after goal endDate',
      () {
        final flexibleGoal = LongGoalModel(
          id: 'lg-flex',
          title: 'Daily Reading',
          timeline: const Timeline(
            workingDays: ['Monday', 'Tuesday'],
            hoursPerDay: 1,
            startDate: '2026-11-23', // Monday
            endDate: '2026-11-24', // Tuesday
            dailyTimeSlot: DailyTimeSlot(startTime: null, endTime: null),
          ),
          weeklyInfo: WeeklyInfo(
            weeks: [
              Weeks(
                weekId: 'week_1',
                weekNumber: 1,
                weeklyGoal: 'Finish chapters 1 and 2',
                startDate: '2026-11-23',
                endDate: '2026-11-29',
              ),
            ],
          ),
          feedback: Feedback(
            totalEntries: 1,
            weeklyLogs: [
              WeeklyLog(
                weekId: 'week_1',
                weekNumber: 1,
                dailyFeedbacks: [
                  DailyFeedbackEntry(
                    dayId: '20261123',
                    scheduledDate: '2026-11-23',
                    feedbackDate: '2026-11-23T20:00:00.000Z',
                    content: const FeedbackContent(
                      feedbackCount: 1,
                      feedbackText: 'Finished chapter 1 cleanly',
                    ),
                    metrics: const DailyMetrics(
                      status: 'completed',
                      isComplete: true,
                      pointsEarned: 30,
                      penaltyPoints: 0,
                      netPoints: 30,
                      progress: 60,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        // After goal endDate (Nov 25) -> Nov 24 without feedback becomes 'missed' with -100 max penalty; Nov 23 stays 'completed'
        final afterGoalEnd = flexibleGoal.buildFeedbackEntries(
          now: DateTime(2026, 11, 25, 9, 0),
        );
        expect(afterGoalEnd.length, 2);
        expect(afterGoalEnd[0].date, DateTime(2026, 11, 24));
        expect(afterGoalEnd[0].status, 'missed');
        expect(afterGoalEnd[0].penaltyPoints, 100);
        expect(afterGoalEnd[0].netPoints, -100);
        expect(afterGoalEnd[0].dailyTask, 'Finish chapters 1 and 2');
        expect(afterGoalEnd[0].pointsBreakdown, {'Missed Penalty': -100});

        expect(afterGoalEnd[1].date, DateTime(2026, 11, 23));
        expect(afterGoalEnd[1].status, 'completed');
        expect(afterGoalEnd[1].penaltyPoints, 0);
        expect(afterGoalEnd[1].netPoints, 30);
        expect(afterGoalEnd[1].submittedAt, isNotNull);
        expect(afterGoalEnd[1].feedbackNumber, '20261123');
        expect(afterGoalEnd[1].pointsBreakdown, {'Earned': 30});

        // Verify 12h AM/PM parsing
        final ampmDeadline = LongGoalModel.slotDeadlineForDate(
          DateTime(2026, 11, 27),
          '5:30 PM',
        );
        expect(ampmDeadline, DateTime(2026, 11, 27, 17, 30));
      },
    );
  });
}
