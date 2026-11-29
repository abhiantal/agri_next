// ============================================================
// FILE: test/integration/long_goal_integration_test.dart
// PURPOSE: End-to-end integration tests for LongGoalsProvider &
//   LongGoalsRepository:
//   - Realtime stream sync, mutable copy & logout clear()
//   - Optimistic UI createGoal + error propagation from repo & rollback
//   - updateGoalDetails media GC ONLY after DB update succeeds + rollback
//   - shareGoalViaChat checks ChatResult.isSuccess before marking shared
//   - deleteLongGoal post-DB media GC + rollback
//   - Repository searchGoals LIKE escaping, addDailyFeedback merge preserves
//     keyLearnings & challengesFaced, reconcileMissedDays no-op idempotency
// ============================================================

import 'dart:async';
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/ai_services/features/personal/long_goal_ai_service.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/repositories/long_goals_repository.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/notifications/services/long_goal_notification_service.dart';
import 'package:time_chart/notifications/services/subscription_notification_service.dart';
import 'package:time_chart/services/powersync_service.dart';

class _MockLongGoalsRepository extends Mock implements LongGoalsRepository {}

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockMediaService extends Mock implements UniversalMediaService {}

class _MockPowerSyncService extends Mock implements PowerSyncService {}

class _MockLongGoalAIService extends Mock implements LongGoalAIService {}

class _MockPostRepository extends Mock implements PostRepository {}

class _MockLongGoalNotif extends Mock implements LongGoalNotificationService {}

class _MockSubNotif extends Mock implements SubscriptionNotificationService {}

LongGoalModel _makeGoal({
  String id = 'lg-int-1',
  String userId = 'usr-int-1',
  String title = 'Long Goal Audit Goal',
  String status = 'in_progress',
  String endDate = '2099-12-31T23:59:59.000Z',
  String? mediaUrl,
  Feedback? feedback,
  WeeklyInfo? weeklyInfo,
}) {
  return LongGoalModel(
    id: id,
    userId: userId,
    categoryId: 'cat-1',
    categoryType: 'Career',
    title: title,
    description: Description(
      need: 'Verify resilience',
      motivation: 'Zero regressions',
      outcome: 'Production readiness',
      mediaUrl: mediaUrl,
    ),
    indicators: Indicators(status: status, priority: 'high'),
    timeline: Timeline(
      workingDays: const ['Monday', 'Wednesday', 'Friday'],
      hoursPerDay: 2,
      startDate: '2026-01-01T00:00:00.000Z',
      endDate: endDate,
      dailyTimeSlot: const DailyTimeSlot(startTime: '09:00', endTime: '11:00'),
      totalWeeks: 4,
      totalDays: 12,
    ),
    weeklyInfo: weeklyInfo ?? const WeeklyInfo(weeks: []),
    feedback: feedback ?? const Feedback(totalEntries: 0, weeklyLogs: []),
    metadata: const Metadata(),
    socialInfo: const LongGoalSocialInfo(
      visibilitySettings: SectionVisibilitySettings(showFeedback: true),
    ),
    createdAt: '2026-01-01T00:00:00.000Z',
    updatedAt: '2026-01-01T00:00:00.000Z',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_makeGoal());
    registerFallbackValue(const LongGoalShareInfo());
    registerFallbackValue(const DailyFeedbackEntry());
    registerFallbackValue(MediaBucket.longGoalsMedia);
    registerFallbackValue(SharedContentType.longGoal);
  });

  group('LongGoalsProvider Integration Journeys', () {
    late _MockLongGoalsRepository repo;
    late _MockChatRepository chatRepo;
    late _MockMediaService mediaService;
    late LongGoalsProvider provider;
    late StreamController<List<LongGoalModel>> streamCtrl;

    setUp(() {
      repo = _MockLongGoalsRepository();
      chatRepo = _MockChatRepository();
      mediaService = _MockMediaService();
      streamCtrl = StreamController<List<LongGoalModel>>.broadcast();

      when(
        () => repo.watchUserGoals(
          userId: any(named: 'userId'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) => streamCtrl.stream);
      when(() => repo.lastErrorMessage).thenReturn(null);
      when(
        () => mediaService.deleteSingle(
          mediaUrl: any(named: 'mediaUrl'),
          bucket: any(named: 'bucket'),
        ),
      ).thenAnswer((_) async => true);

      provider = LongGoalsProvider(
        repository: repo,
        chatRepository: chatRepo,
        mediaService: mediaService,
      );
    });

    tearDown(() async {
      await streamCtrl.close();
      provider.dispose();
    });

    test(
      'Stream sync emits unmodifiable list safely without breaking create/delete',
      () async {
        await provider.initialize('usr-int-1');
        final g1 = _makeGoal(id: 'lg-1');
        // Explicitly emit an unmodifiable list to assert List.from protection
        streamCtrl.add(List<LongGoalModel>.unmodifiable([g1]));
        await Future<void>.delayed(Duration.zero);

        expect(provider.goals.length, 1);
        expect(provider.isLoading, isFalse);

        when(
          () => repo.createGoal(
            userId: any(named: 'userId'),
            goal: any(named: 'goal'),
          ),
        ).thenAnswer((_) async => null);
        when(() => repo.lastErrorMessage).thenReturn('Quota exceeded');

        final res = await provider.createGoal(
          title: 'Second Goal',
          categoryId: 'cat-1',
          categoryType: 'Career',
          subTypes: 'Dart',
          need: 'Need',
          motivation: 'Motivation',
          outcome: 'Outcome',
          startDate: DateTime(2026, 6, 1),
          endDate: DateTime(2026, 7, 1),
          workingDays: const ['Monday'],
          hoursPerDay: 1,
          dailyStartTime: '08:00',
          dailyEndTime: '09:00',
          priority: 'medium',
        );

        expect(res, isNull);
        expect(provider.goals.length, 1);
        expect(provider.error, 'Quota exceeded');
      },
    );

    test(
      'updateGoalDetails deletes old media only after DB save succeeds',
      () async {
        await provider.initialize('usr-int-1');
        final existing = _makeGoal(id: 'lg-2', mediaUrl: 'old/path.jpg');
        streamCtrl.add([existing]);
        await Future<void>.delayed(Duration.zero);

        when(
          () => repo.updateGoal(
            goal: any(named: 'goal'),
            checkActivePeriod: any(named: 'checkActivePeriod'),
          ),
        ).thenAnswer((_) async => null);

        final failed = await provider.updateGoalDetails(
          goalId: 'lg-2',
          description: existing.description!.copyWith(mediaUrl: 'new/path.jpg'),
        );
        expect(failed, isNull);
        verifyNever(
          () => mediaService.deleteSingle(
            mediaUrl: any(named: 'mediaUrl'),
            bucket: any(named: 'bucket'),
          ),
        );

        final savedGoal = existing.copyWith(
          description: existing.description!.copyWith(mediaUrl: 'new/path.jpg'),
        );
        when(
          () => repo.updateGoal(
            goal: any(named: 'goal'),
            checkActivePeriod: any(named: 'checkActivePeriod'),
          ),
        ).thenAnswer((_) async => savedGoal);

        final ok = await provider.updateGoalDetails(
          goalId: 'lg-2',
          description: savedGoal.description,
        );
        expect(ok, isNotNull);
        verify(
          () => mediaService.deleteSingle(
            mediaUrl: 'old/path.jpg',
            bucket: MediaBucket.longGoalsMedia,
          ),
        ).called(1);
      },
    );

    test(
      'shareGoalViaChat aborts and avoids updateShareInfo when ChatResult fails',
      () async {
        await provider.initialize('usr-int-1');
        final g = _makeGoal(id: 'lg-3');
        streamCtrl.add([g]);
        await Future<void>.delayed(Duration.zero);

        when(
          () => chatRepo.sendSharedContent(
            chatId: any(named: 'chatId'),
            contentType: any(named: 'contentType'),
            contentId: any(named: 'contentId'),
            caption: any(named: 'caption'),
            metadata: any(named: 'metadata'),
          ),
        ).thenAnswer((_) async => ChatResult.fail('Network offline'));

        final shared = await provider.shareGoalViaChat(
          goalId: 'lg-3',
          chatId: 'chat-99',
        );
        expect(shared, isFalse);
        expect(provider.error, 'Network offline');
        verifyNever(
          () => repo.updateShareInfo(
            id: any(named: 'id'),
            shareInfo: any(named: 'shareInfo'),
          ),
        );
      },
    );

    test(
      'deleteLongGoal deletes media only after DB delete succeeds and rolls back on failure',
      () async {
        await provider.initialize('usr-int-1');
        final g = _makeGoal(id: 'lg-del-1', mediaUrl: 'user/lg-del-1/hero.png');
        streamCtrl.add([g]);
        await Future<void>.delayed(Duration.zero);

        when(() => repo.deleteGoal('lg-del-1')).thenAnswer((_) async => false);
        final failed = await provider.deleteLongGoal('lg-del-1');
        expect(failed, isFalse);
        expect(provider.goals.length, 1);
        verifyNever(
          () => mediaService.deleteSingle(
            mediaUrl: any(named: 'mediaUrl'),
            bucket: any(named: 'bucket'),
          ),
        );

        when(() => repo.deleteGoal('lg-del-1')).thenAnswer((_) async => true);
        final ok = await provider.deleteLongGoal('lg-del-1');
        await Future<void>.delayed(Duration.zero);
        expect(ok, isTrue);
        expect(provider.goals, isEmpty);
        verify(
          () => mediaService.deleteSingle(
            mediaUrl: 'user/lg-del-1/hero.png',
            bucket: MediaBucket.longGoalsMedia,
          ),
        ).called(1);
      },
    );

    test('Stream event arriving after dispose() does not throw', () async {
      final p2 = LongGoalsProvider(repository: repo);
      await p2.initialize('usr-int-1');
      p2.dispose();
      streamCtrl.add([_makeGoal(id: 'lg-after')]);
      await Future<void>.delayed(Duration.zero);
    });
  });

  group('LongGoalsRepository Hardened Persistence Tests', () {
    late _MockPowerSyncService powerSync;
    late _MockLongGoalAIService aiService;
    late _MockPostRepository postRepo;
    late _MockMediaService mediaService;
    late _MockLongGoalNotif notif;
    late _MockSubNotif subNotif;
    late LongGoalsRepository repo;

    setUp(() {
      powerSync = _MockPowerSyncService();
      aiService = _MockLongGoalAIService();
      postRepo = _MockPostRepository();
      mediaService = _MockMediaService();
      notif = _MockLongGoalNotif();
      subNotif = _MockSubNotif();

      when(() => powerSync.parseJsonbFields(any(), any())).thenAnswer(
        (inv) => Map<String, dynamic>.from(
          inv.positionalArguments[0] as Map<String, dynamic>,
        ),
      );
      when(
        () => notif.scheduleNotificationsForGoal(any()),
      ).thenAnswer((_) async {});
      when(
        () => notif.rescheduleNotificationsForGoal(any()),
      ).thenAnswer((_) async {});
      when(
        () => subNotif.checkLongGoalLimitsOffline(any()),
      ).thenAnswer((_) async {});

      repo = LongGoalsRepository(
        currentUserId: 'usr-repo-1',
        powerSync: powerSync,
        aiService: aiService,
        postRepository: postRepo,
        mediaService: mediaService,
        notificationService: notif,
        subscriptionNotificationService: subNotif,
      );
    });

    test('searchGoals escapes LIKE wildcards & clamps limit', () async {
      when(
        () =>
            powerSync.executeQuery(any(), parameters: any(named: 'parameters')),
      ).thenAnswer((_) async => []);

      expect(await repo.searchGoals(query: 'abc', userId: '   '), isEmpty);

      await repo.searchGoals(
        query: r'100%_off\test',
        userId: 'usr-repo-1',
        limit: 999,
      );

      final captured = verify(
        () => powerSync.executeQuery(
          captureAny(),
          parameters: captureAny(named: 'parameters'),
        ),
      ).captured;
      expect(captured[0] as String, contains("ESCAPE '\\'"));
      final params = captured[1] as List<dynamic>;
      expect(params[1], r'%100\%\_off\\test%');
      expect(params[3], 100);
    });

    test(
      'addDailyFeedback merge preserves keyLearnings and challengesFaced',
      () async {
        final base = _makeGoal(
          id: 'lg-fb-1',
          userId: 'usr-repo-1',
          weeklyInfo: const WeeklyInfo(
            weeks: [
              Weeks(
                weekId: 'week_1',
                weekNumber: 1,
                startDate: '2026-01-01',
                endDate: '2099-12-31',
              ),
            ],
          ),
          feedback: const Feedback(
            totalEntries: 1,
            weeklyLogs: [
              WeeklyLog(
                weekId: 'week_1',
                weekNumber: 1,
                totalDailyFeedbacks: 1,
                dailyFeedbacks: [
                  DailyFeedbackEntry(
                    dayId: '20260501',
                    feedbackDate: '2026-05-01T10:00:00.000Z',
                    scheduledDate: '2026-05-01',
                    content: FeedbackContent(
                      feedbackText: 'Session 1',
                      keyLearnings: ['Learning A'],
                      challengesFaced: ['Challenge X'],
                      feedbackCount: 1,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        when(
          () => powerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => []);
        when(
          () => powerSync.getById('long_goals', 'lg-fb-1'),
        ).thenAnswer((_) async => base.toJson());
        when(
          () => aiService.calculateFallbackDailyProgress(any(), any()),
        ).thenReturn(
          DailyProgressResult(
            verified: true,
            reason: 'Verified mock submission',
            suggestedPoints: 35,
            qualityRating: 4.5,
            submissionQuality: 'detailed',
            qualityScore: 85,
          ),
        );
        when(
          () => aiService.verifyDailyProgress(
            userId: any(named: 'userId'),
            goal: any(named: 'goal'),
            dayFeedbacks: any(named: 'dayFeedbacks'),
            weekId: any(named: 'weekId'),
            scheduledDate: any(named: 'scheduledDate'),
          ),
        ).thenAnswer(
          (_) async => DailyProgressResult(
            verified: true,
            reason: 'Verified mock submission',
            suggestedPoints: 35,
            qualityRating: 4.5,
            submissionQuality: 'detailed',
            qualityScore: 85,
          ),
        );
        when(
          () => aiService.generateDayInsights(
            userId: any(named: 'userId'),
            goal: any(named: 'goal'),
            feedback: any(named: 'feedback'),
          ),
        ).thenAnswer((_) async => null);
        when(
          () => powerSync.update('long_goals', any(), 'lg-fb-1'),
        ).thenAnswer((_) async {});

        final updated = await repo.addDailyFeedback(
          id: 'lg-fb-1',
          weekId: 'week_1',
          feedbackEntry: const DailyFeedbackEntry(
            dayId: '20260501',
            feedbackDate: '2026-05-01T15:00:00.000Z',
            scheduledDate: '2026-05-01',
            content: FeedbackContent(
              feedbackText: 'Session 2',
              keyLearnings: ['Learning B'],
              challengesFaced: ['Challenge Y'],
            ),
          ),
        );

        final mergedContent =
            updated?.feedback?.weeklyLogs?.first.dailyFeedbacks?.first.content;
        expect(mergedContent?.feedbackText, 'Session 1\nSession 2');
        expect(mergedContent?.keyLearnings, ['Learning A', 'Learning B']);
        expect(mergedContent?.challengesFaced, ['Challenge X', 'Challenge Y']);
        expect(mergedContent?.feedbackCount, 2);
      },
    );

    test('deletePost preserves visibilitySettings', () async {
      final posted = _makeGoal(id: 'lg-post-1').copyWith(
        socialInfo: const LongGoalSocialInfo(
          isPosted: true,
          postId: 'post-99',
          visibility: 'followers',
          visibilitySettings: SectionVisibilitySettings(
            showOverview: false,
            showWeeklyInfo: true,
            showFeedback: false,
          ),
        ),
      );

      when(
        () =>
            powerSync.executeQuery(any(), parameters: any(named: 'parameters')),
      ).thenAnswer((_) async => []);
      when(
        () => powerSync.getById('long_goals', 'lg-post-1'),
      ).thenAnswer((_) async => posted.toJson());
      when(() => postRepo.deletePost('post-99')).thenAnswer((_) async => true);
      when(
        () => powerSync.update('long_goals', any(), 'lg-post-1'),
      ).thenAnswer((_) async {});

      final ok = await repo.deletePost(id: 'lg-post-1');
      expect(ok, isTrue);

      final captured = verify(
        () => powerSync.update('long_goals', captureAny(), 'lg-post-1'),
      ).captured;
      final savedModel = LongGoalModel.fromJson(
        captured.first as Map<String, dynamic>,
      );
      expect(savedModel.socialInfo?.isPosted, isFalse);
      expect(savedModel.socialInfo?.postId, isNull);
      expect(savedModel.socialInfo?.visibilitySettings?.showOverview, isFalse);
      expect(savedModel.socialInfo?.visibilitySettings?.showFeedback, isFalse);
    });

    test(
      'reconcileMissedDays skips redundant _updateGoalDirect when unchanged',
      () async {
        final tomorrow = DateTime.now().add(const Duration(days: 5));
        final futureGoal = LongGoalModel(
          id: 'lg-noop-1',
          userId: 'usr-repo-1',
          title: 'Upcoming Future Goal',
          timeline: Timeline(
            workingDays: const ['Monday'],
            hoursPerDay: 2,
            startDate: tomorrow.toIso8601String(),
            endDate: tomorrow.add(const Duration(days: 30)).toIso8601String(),
            dailyTimeSlot: const DailyTimeSlot(
              startTime: '08:00',
              endTime: '10:00',
            ),
          ),
          indicators: const Indicators(status: 'upcoming'),
          weeklyInfo: const WeeklyInfo(weeks: []),
          feedback: const Feedback(totalEntries: 0, weeklyLogs: []),
          metadata: const Metadata(),
        );

        when(
          () => powerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => []);
        when(
          () => powerSync.getById('long_goals', 'lg-noop-1'),
        ).thenAnswer((_) async => futureGoal.toJson());

        final result = await repo.reconcileMissedDays(goalId: 'lg-noop-1');
        expect(result, isNotNull);
        verifyNever(() => powerSync.update(any(), any(), any()));
      },
    );

    test(
      'reconcileMissedDays marks flexible/null-endTime past dates overdue with -10 penalty & updates stats, then late addDailyFeedback completes them cleanly',
      () async {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final twoDaysAgo = today.subtract(const Duration(days: 2));
        final futureEnd = today.add(const Duration(days: 14));
        const allDays = [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ];

        final activeFlexibleGoal = LongGoalModel(
          id: 'lg-rec-flex',
          userId: 'usr-repo-1',
          title: 'Flexible Schedule Goal',
          timeline: Timeline(
            workingDays: allDays,
            hoursPerDay: 1,
            startDate: LongGoalModel.formatDateKey(twoDaysAgo),
            endDate: LongGoalModel.formatDateKey(futureEnd),
            dailyTimeSlot: const DailyTimeSlot(startTime: null, endTime: null),
          ),
          indicators: const Indicators(status: 'in_progress'),
          weeklyInfo: WeeklyInfo(
            weeks: [
              Weeks(
                weekId: 'week_1',
                weekNumber: 1,
                startDate: LongGoalModel.formatDateKey(twoDaysAgo),
                endDate: LongGoalModel.formatDateKey(futureEnd),
              ),
            ],
          ),
          feedback: const Feedback(totalEntries: 0, weeklyLogs: []),
          metadata: const Metadata(),
        );

        when(
          () => powerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => []);
        when(
          () => powerSync.getById('long_goals', 'lg-rec-flex'),
        ).thenAnswer((_) async => activeFlexibleGoal.toJson());
        when(
          () => powerSync.update('long_goals', any(), 'lg-rec-flex'),
        ).thenAnswer((_) async {});

        final reconciled = await repo.reconcileMissedDays(goalId: 'lg-rec-flex');
        expect(reconciled, isNotNull);

        final entries =
            reconciled!.feedback?.weeklyLogs?.first.dailyFeedbacks ?? [];
        // twoDaysAgo (3d overdue = 30) & yesterday (2d overdue = 20) both passed; today is still active
        expect(entries.length, 2);
        expect(entries.every((e) => e.metrics?.status == 'overdue'), isTrue);
        expect(
          entries.map((e) => e.metrics?.penaltyPoints).toSet(),
          {20, 30},
        );
        expect(
          entries.every(
            (e) => (e.metrics?.penaltyReason ?? '').isNotEmpty,
          ),
          isTrue,
        );
        expect(reconciled.weeklyInfo?.weeks?.first.metrics?.penaltyPoints, 50);
        expect(reconciled.metadata?.overallStats?.totalPenaltyPoints, 50);
        expect(reconciled.metadata?.overallStats?.netTotalPoints, -50);

        // Now submit late feedback for twoDaysAgo (picker passes midnight date)
        when(
          () => powerSync.getById('long_goals', 'lg-rec-flex'),
        ).thenAnswer((_) async => reconciled.toJson());
        when(
          () => aiService.calculateFallbackDailyProgress(any(), any()),
        ).thenReturn(
          DailyProgressResult(
            verified: true,
            reason: 'Good late submission',
            suggestedPoints: 35,
            qualityRating: 4.2,
            submissionQuality: 'detailed',
            qualityScore: 80,
          ),
        );
        when(
          () => aiService.verifyDailyProgress(
            userId: any(named: 'userId'),
            goal: any(named: 'goal'),
            dayFeedbacks: any(named: 'dayFeedbacks'),
            weekId: any(named: 'weekId'),
            scheduledDate: any(named: 'scheduledDate'),
          ),
        ).thenAnswer(
          (_) async => DailyProgressResult(
            verified: true,
            reason: 'Good late submission',
            suggestedPoints: 35,
            qualityRating: 4.2,
            submissionQuality: 'detailed',
            qualityScore: 80,
          ),
        );
        when(
          () => aiService.generateDayInsights(
            userId: any(named: 'userId'),
            goal: any(named: 'goal'),
            feedback: any(named: 'feedback'),
          ),
        ).thenAnswer((_) async => null);

        final twoDaysAgoMidnight = DateTime(
          twoDaysAgo.year,
          twoDaysAgo.month,
          twoDaysAgo.day,
        );
        final afterLateSubmit = await repo.addDailyFeedback(
          id: 'lg-rec-flex',
          weekId: 'week_1',
          markDayCompleted: true,
          feedbackEntry: DailyFeedbackEntry(
            dayId:
                '${twoDaysAgoMidnight.year}${twoDaysAgoMidnight.month.toString().padLeft(2, '0')}${twoDaysAgoMidnight.day.toString().padLeft(2, '0')}',
            scheduledDate: twoDaysAgoMidnight.toIso8601String(),
            feedbackDate: twoDaysAgoMidnight.toIso8601String(),
            content: const FeedbackContent(
              feedbackText: 'Caught up on the overdue module thoroughly.',
            ),
          ),
        );

        final updatedDays =
            afterLateSubmit?.feedback?.weeklyLogs?.first.dailyFeedbacks ?? [];
        // Still exactly 2 entries (no duplicate placeholder!)
        expect(updatedDays.length, 2);
        final completedDay = updatedDays.firstWhere(
          (d) =>
              LongGoalModel.parseDateOnly(d.scheduledDate) == twoDaysAgoMidnight,
        );
        expect(completedDay.metrics?.status, 'completed');
        expect(completedDay.metrics?.isComplete, isTrue);
        expect(completedDay.metrics?.pointsEarned, 35);
        expect(completedDay.metrics?.penaltyPoints, 30);
        expect(completedDay.metrics?.netPoints, 5);
        expect(
          afterLateSubmit?.metadata?.overallStats?.totalCompletedDays,
          1,
        );
        // 30 late penalty on twoDaysAgo completed day + 20 on still-overdue yesterday = 50 total penalty, net -15
        expect(
          afterLateSubmit?.metadata?.overallStats?.totalPenaltyPoints,
          50,
        );
        expect(afterLateSubmit?.metadata?.overallStats?.totalPointsEarned, 35);
        expect(afterLateSubmit?.metadata?.overallStats?.netTotalPoints, -15);
      },
    );

    test(
      'reconcileMissedDays transitions existing overdue placeholders to missed after goal endDate',
      () async {
        const allDays = [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ];
        final endedGoal = LongGoalModel(
          id: 'lg-rec-ended',
          userId: 'usr-repo-1',
          title: 'Ended Goal',
          timeline: const Timeline(
            workingDays: allDays,
            hoursPerDay: 1,
            startDate: '2026-10-01',
            endDate: '2026-10-02',
            dailyTimeSlot: DailyTimeSlot(startTime: '09:00', endTime: '11:00'),
          ),
          indicators: const Indicators(status: 'in_progress'),
          weeklyInfo: const WeeklyInfo(weeks: []),
          feedback: const Feedback(
            totalEntries: 0,
            weeklyLogs: [
              WeeklyLog(
                weekId: 'week_1',
                weekNumber: 1,
                totalDailyFeedbacks: 1,
                dailyFeedbacks: [
                  DailyFeedbackEntry(
                    dayId: 'day_2026_10_1',
                    scheduledDate: '2026-10-01',
                    metrics: DailyMetrics(
                      status: 'overdue',
                      penaltyPoints: 0,
                      isComplete: false,
                    ),
                  ),
                ],
              ),
            ],
          ),
          metadata: const Metadata(),
        );

        when(
          () => powerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => []);
        when(
          () => powerSync.getById('long_goals', 'lg-rec-ended'),
        ).thenAnswer((_) async => endedGoal.toJson());
        when(
          () => powerSync.update('long_goals', any(), 'lg-rec-ended'),
        ).thenAnswer((_) async {});

        final reconciled = await repo.reconcileMissedDays(goalId: 'lg-rec-ended');
        final days =
            reconciled?.feedback?.weeklyLogs?.first.dailyFeedbacks ?? [];
        expect(days.length, 2);
        expect(days.every((d) => d.metrics?.status == 'missed'), isTrue);
        expect(days.every((d) => d.metrics?.penaltyPoints == 100), isTrue);
        // Empty weeklyInfo.weeks still aggregates unmapped log penalties (200) + R7 -100 goal penalty = 300
        expect(reconciled?.metadata?.overallStats?.totalMissedDays, 2);
        expect(reconciled?.metadata?.overallStats?.totalPenaltyPoints, 300);
        verify(
          () => powerSync.update('long_goals', any(), 'lg-rec-ended'),
        ).called(1);
      },
    );
  });
}
