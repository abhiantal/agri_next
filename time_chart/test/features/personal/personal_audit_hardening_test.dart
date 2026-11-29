// ============================================================
// FILE: test/features/personal/personal_audit_hardening_test.dart
// PURPOSE: Regression, lifecycle, accessibility, widget & backend SQL
//   contract verification for all fixes applied during the personal
//   module deep audit.
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/features/personal/bucket_ai_service.dart';
import 'package:time_chart/ai_services/features/personal/day_task_ai_service.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/diary_model/providers/diary_provider.dart';
import 'package:time_chart/features/personal/diary_model/repositories/diary_repository.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_entry_detail_screen.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_entry_screen.dart';
import 'package:time_chart/features/personal/shared_widgets/add_edit_widgets/daily_feedback_summary_viewer.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart'
    as day_task;
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/repositories/day_task_repository.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/widgets/day_task_calendar_dialog.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart'
    as long_goal;
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/repositories/long_goals_repository.dart';
import 'package:time_chart/features/personal/task_model/long_goal/screens/add_edit_long_goal_screen.dart';
import 'package:time_chart/features/personal/task_model/long_goal/screens/long_goal_detail_screen.dart';
import 'package:time_chart/features/personal/task_model/long_goal/widgets/long_goal_calendar_widget.dart';
import 'package:time_chart/features/personal/task_model/personal_sidebar_header.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as week_task;
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/repositories/week_task_repository.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/week_task_calendar_widget.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_settings/models/settings_model.dart'
    show SecuritySettings;
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class _MockBucketRepo extends Mock implements BucketRepository {}

class _MockBucketAi extends Mock implements BucketAiService {}

class _MockBucketNotif extends Mock implements BucketNotificationService {}

class _MockDayTaskRepo extends Mock implements DayTaskRepository {}

class _MockDayTaskAi extends Mock implements DayTaskAIService {}

class _MockDiaryRepo extends Mock implements DiaryRepository {}

class _MockLongGoalsRepo extends Mock implements LongGoalsRepository {}

class _MockWeekTaskRepo extends Mock implements WeekTaskRepository {}

class _MockProfileProvider extends Mock implements ProfileProvider {
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _MockChatMessageProvider extends Mock implements ChatMessageProvider {
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _MockCategoryProvider extends Mock implements CategoryProvider {
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _MockSettingsProvider extends Mock implements SettingsProvider {
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Model & CopyWith Hardening', () {
    test(
      'BucketTimeline & BucketMetadata support explicit null clears and recalculateRewards drops stale rewardPackage',
      () {
        final now = DateTime(2026, 11, 20, 10, 0);
        final rp = RewardManager.calculate(
          progress: 100,
          rating: 5.0,
          pointsEarned: 150,
          completedDays: 1,
          totalDays: 1,
          hoursPerDay: 1,
          taskStack: 1,
          source: RewardSource.bucket,
          onTimeCompletion: true,
        );

        final clearedTimeline = BucketTimeline(
          addedDate: now,
          completeDate: now,
        ).copyWith(clearCompleteDate: true);
        expect(clearedTimeline.completeDate, isNull);

        final clearedMeta = BucketMetadata(
          rewardPackage: rp,
        ).copyWith(clearRewardPackage: true);
        expect(clearedMeta.rewardPackage, isNull);

        final bucket = BucketModel(
          id: 'b-clear-1',
          userId: 'usr-1',
          title: 'Reversible Checklist Bucket',
          details: const BucketDetails(
            description: 'd',
            motivation: 'm',
            outCome: 'o',
          ),
          checklist: const [
            ChecklistItem(id: 'c1', task: 'Step 1', done: false),
          ],
          timeline: BucketTimeline(
            addedDate: now,
            dueDate: now.add(const Duration(days: 5)),
            completeDate: now,
          ),
          metadata: BucketMetadata(status: 'completed', rewardPackage: rp),
          socialInfo: const BucketSocialInfo(),
          shareInfo: const BucketShareInfo(),
          createdAt: now,
          updatedAt: now,
        );

        final recalculated = bucket.recalculateRewards();
        expect(recalculated.timeline.completeDate, isNull);
        expect(recalculated.metadata.rewardPackage, isNull);
      },
    );

    test('DiaryMetadata copyWith clearRewardPackage clears stale badge', () {
      final rp = RewardManager.calculate(
        progress: 100,
        rating: 4.5,
        pointsEarned: 120,
        completedDays: 1,
        totalDays: 1,
        hoursPerDay: 1,
        taskStack: 1,
        source: RewardSource.diary,
        onTimeCompletion: true,
      );
      final cleared = DiaryMetadata(
        wordCount: 50,
        hasAttachments: false,
        rewardPackage: rp,
      ).copyWith(clearRewardPackage: true);
      expect(cleared.rewardPackage, isNull);
    });

    test(
      'DayTaskModel marks urgent missed tasks as failed and clears nullable copyWith fields',
      () {
        final pastDay = DateTime.now().subtract(const Duration(days: 2));
        final start = DateTime(pastDay.year, pastDay.month, pastDay.day, 9, 0);
        final end = DateTime(pastDay.year, pastDay.month, pastDay.day, 10, 0);
        final rp = RewardManager.calculate(
          progress: 100,
          rating: 5.0,
          pointsEarned: 120,
          completedDays: 1,
          totalDays: 1,
          hoursPerDay: 1,
          taskStack: 1,
          source: RewardSource.dayTask,
          onTimeCompletion: true,
        );

        final urgentTask = day_task.DayTaskModel(
          id: 'dt-urgent-1',
          userId: 'usr-1',
          categoryId: 'cat-1',
          categoryType: 'Work',
          subTypes: 'Incident',
          aboutTask: day_task.AboutTask(taskName: 'Urgent Production Fix'),
          indicators: day_task.Indicators(
            priority: 'URGENT',
            status: 'pending',
          ),
          timeline: day_task.Timeline(
            taskDate: _isoDate(pastDay),
            startingTime: start,
            endingTime: end,
            completionTime: end,
            overdue: false,
          ),
          feedback: day_task.Feedback(),
          metadata: day_task.Metadata(
            rewardPackage: rp,
            progress: 0,
            pointsEarned: 0,
            rating: 0.0,
            taskColor: '#EF4444',
            isComplete: false,
          ),
          socialInfo: day_task.DayTaskSocialInfo(isPosted: false),
          shareInfo: const day_task.DayTaskShareInfo(isShared: false),
          createdAt: start,
          updatedAt: start,
        );

        expect(urgentTask.calculateStatus(), 'failed');
        expect(urgentTask.evaluateTask()['status'], 'failed');
        expect(
          urgentTask.timeline
              .copyWith(clearCompletionTime: true)
              .completionTime,
          isNull,
        );
        expect(
          urgentTask.metadata.copyWith(clearRewardPackage: true).rewardPackage,
          isNull,
        );
      },
    );

    test('LongGoalModel isOverdue honors end-of-day 23:59:59.999 deadline', () {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final goalToday = long_goal.LongGoalModel(
        id: 'lg-today',
        userId: 'usr-1',
        title: 'Active Same-Day Goal',
        indicators: const long_goal.Indicators(status: 'in_progress'),
        timeline: long_goal.Timeline(endDate: _isoDate(now)),
      );
      final goalYesterday = long_goal.LongGoalModel(
        id: 'lg-past',
        userId: 'usr-1',
        title: 'Past Deadline Goal',
        indicators: const long_goal.Indicators(status: 'in_progress'),
        timeline: long_goal.Timeline(endDate: _isoDate(yesterday)),
      );

      expect(goalToday.isOverdue, isFalse);
      expect(goalYesterday.isOverdue, isTrue);
    });

    test(
      'WeekTaskModel locks after end-of-day, matches working days case-insensitively, and handles bad shared_at',
      () {
        final now = DateTime.now();
        final monday = DateTime(2026, 11, 23); // Monday
        const weekRp = week_task.RewardPackage(
          earned: true,
          tagName: 'Spark',
          rewardDisplayName: 'Spark',
          tier: week_task.RewardTier.spark,
          tierLevel: 1,
          primaryColor: Color(0xFF667EEA),
        );

        final activeTodayTask = week_task.WeekTaskModel(
          id: 'wt-1',
          userId: 'usr-1',
          indicators: const week_task.Indicators(status: 'inProgress'),
          timeline: week_task.Timeline(
            startDate: '2026-11-23',
            endDate: _isoDate(now),
            workingDays: const ['monday', 'WEDNESDAY'],
          ),
          metadata: const week_task.Metadata(rewardPackage: weekRp),
        );

        expect(activeTodayTask.isTaskLocked(), isFalse);
        expect(activeTodayTask.timeline!.isScheduledDate(monday), isTrue);
        expect(
          activeTodayTask.metadata!
              .copyWith(clearRewardPackage: true)
              .rewardPackage,
          isNull,
        );

        final parsedRecipient = week_task.SharedWithUser.fromJson({
          'user_id': 'u2',
          'display_name': 'Peer',
          'shared_at': 'not-a-valid-date',
        });
        expect(parsedRecipient.userId, 'u2');
      },
    );
  });

  group('Provider Lifecycle Hardening', () {
    test('BucketProvider notifyListeners is safe after dispose', () {
      final bucketProvider = BucketProvider(
        repository: _MockBucketRepo(),
        aiService: _MockBucketAi(),
        notificationService: _MockBucketNotif(),
      );
      bucketProvider.dispose();
      expect(() => bucketProvider.clearError(), returnsNormally);
    });

    test('WeekTaskProvider notifyListeners is safe after dispose', () {
      final weekRepo = _MockWeekTaskRepo();
      final weekProvider = WeekTaskProvider(repository: weekRepo);
      weekProvider.dispose();
      expect(() => weekProvider.notifyListeners(), returnsNormally);
    });

    test(
      'LongGoalsProvider deleteLongGoal rollback restores goals and currentGoal on failure',
      () async {
        final goalRepo = _MockLongGoalsRepo();
        final goal = const long_goal.LongGoalModel(
          id: 'lg-rollback-1',
          userId: 'usr-1',
          title: 'Rollback Goal',
        );
        when(
          () => goalRepo.watchUserGoals(
            userId: any(named: 'userId'),
            limit: any(named: 'limit'),
          ),
        ).thenAnswer((_) => Stream.value([goal]));
        when(
          () => goalRepo.getUserGoals(
            userId: any(named: 'userId'),
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
          ),
        ).thenAnswer((_) async => [goal]);
        when(
          () => goalRepo.getGoalById(id: any(named: 'id')),
        ).thenAnswer((_) async => goal);
        when(
          () => goalRepo.deleteGoal('lg-rollback-1'),
        ).thenAnswer((_) async => false);

        final provider = LongGoalsProvider(repository: goalRepo);
        await provider.initialize('usr-1');
        await Future<void>.delayed(Duration.zero);
        provider.setCurrentGoal(goal);
        expect(provider.currentGoal?.id, 'lg-rollback-1');

        final deleted = await provider.deleteLongGoal('lg-rollback-1');
        expect(deleted, isFalse);
        expect(provider.goals.any((g) => g.id == 'lg-rollback-1'), isTrue);
        expect(provider.currentGoal?.id, 'lg-rollback-1');

        provider.dispose();
      },
    );
  });

  group('UI, Accessibility & Widget Hardening', () {
    testWidgets(
      'QualityTierBanner & DailyFeedbackSummaryDialog render strong tier as STRONG / T5 with disableAnimations',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: const Scaffold(body: QualityTierBanner(quality: 'strong')),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('STRONG'), findsOneWidget);
        expect(QualityTierBanner.tierLabel('strong'), 'T5');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: DailyFeedbackSummaryDialog(
                data: DailyFeedbackSummaryData(
                  taskId: 't-1',
                  taskType: 'Day Task',
                  taskTitle: 'Audit Task',
                  date: DateTime(2026, 11, 26),
                  progress: 90,
                  pointsEarned: 120,
                  rating: 4.6,
                  isComplete: true,
                  isMissed: false,
                  isToday: true,
                  statusLabel: 'Completed',
                  statusData: const {'status': 'completed', 'priority': 'high'},
                  feedbackTexts: const ['Completed verification thoroughly'],
                  mediaFiles: const [],
                  submissionQuality: 'strong',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('STRONG'), findsOneWidget);
        expect(find.text('T5'), findsOneWidget);
      },
    );

    testWidgets(
      'CinematicOceanScene, DayTaskCalendarDialog, WeekTaskCalendarWidget & LongGoalCalendarWidget settle with disableAnimations',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: CinematicOceanScene(height: 200, width: 280),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final dayTaskRepo = _MockDayTaskRepo();
        final dayTaskAi = _MockDayTaskAi();
        when(
          () => dayTaskRepo.watchUserTasks(any(), limit: any(named: 'limit')),
        ).thenAnswer((_) => const Stream.empty());
        final dayTaskProvider = DayTaskProvider(
          repository: dayTaskRepo,
          aiService: dayTaskAi,
          startTimer: false,
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<DayTaskProvider>.value(
            value: dayTaskProvider,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Scaffold(
                  body: DayTaskCalendarDialog(
                    showAsDialog: false,
                    userSignupDate: DateTime(2026, 1, 1),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        dayTaskProvider.dispose();

        final weekTask = week_task.WeekTaskModel(
          id: 'wt-cal-1',
          userId: 'usr-1',
          aboutTask: const week_task.AboutTask(taskName: 'Weekly Cal'),
          indicators: const week_task.Indicators(status: 'inProgress'),
          timeline: week_task.Timeline(
            startDate: '2026-11-01',
            endDate: '2026-11-30',
            workingDays: const ['Monday', 'Wednesday'],
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: WeekTaskCalendarWidget(
                    task: weekTask,
                    showAsDialog: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final goalScheduledOnlyDay = long_goal.DailyFeedbackEntry(
          dayId: '2026-11-10',
          scheduledDate: '2026-11-10',
          metrics: const long_goal.DailyMetrics(
            status: 'missed',
            penaltyPoints: 10,
          ),
        );
        final lgCalGoal = long_goal.LongGoalModel(
          id: 'lg-cal-1',
          userId: 'usr-1',
          title: 'Goal Scheduled Date Lookup',
          indicators: const long_goal.Indicators(status: 'in_progress'),
          timeline: const long_goal.Timeline(
            startDate: '2026-11-01',
            endDate: '2026-11-30',
            workingDays: ['Tuesday'],
          ),
          feedback: long_goal.Feedback(
            weeklyLogs: [
              long_goal.WeeklyLog(dailyFeedbacks: [goalScheduledOnlyDay]),
            ],
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: LongGoalCalendarWidget(
                    goal: lgCalGoal,
                    showAsDialog: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AddEditLongGoalScreen edits past-date goals safely & LongGoalDetailScreen unlocks all 8 tier aliases',
      (tester) async {
        final goalRepo = _MockLongGoalsRepo();
        final mockProfile = _MockProfileProvider();
        final mockChats = _MockChatMessageProvider();
        final mockCats = _MockCategoryProvider();
        final mockSettings = _MockSettingsProvider();
        final pastStart = DateTime.now().subtract(const Duration(days: 60));
        final pastEnd = DateTime.now().subtract(const Duration(days: 10));

        final pastGoal = long_goal.LongGoalModel(
          id: 'lg-past-edit-1',
          userId: 'usr-owner-1',
          title: 'Past Date Goal',
          timeline: long_goal.Timeline(
            startDate: _isoDate(pastStart),
            endDate: _isoDate(pastEnd),
            workingDays: const ['Monday', 'Friday'],
            dailyTimeSlot: const long_goal.DailyTimeSlot(
              startTime: '09:00',
              endTime: null, // verifies null-safe endTime parsing
            ),
          ),
          indicators: const long_goal.Indicators(
            priority: 'HIGH',
            status: 'in_progress',
          ),
          metadata: const long_goal.Metadata(
            rewardsSummary: long_goal.RewardsSummary(
              highestTierLevel: 8,
              highestTierAchieved: 'Nova Legend',
              rewardTiersUnlocked: [
                'Spark',
                'Flame',
                'Flare',
                'Blaze',
                'Inferno',
                'Supernova',
                'Hypernova',
                'Nova Legend',
              ],
            ),
          ),
        );

        when(
          () => goalRepo.watchUserGoals(
            userId: any(named: 'userId'),
            limit: any(named: 'limit'),
          ),
        ).thenAnswer((_) => Stream.value([pastGoal]));
        when(
          () => goalRepo.getUserGoals(
            userId: any(named: 'userId'),
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
          ),
        ).thenAnswer((_) async => [pastGoal]);
        when(() => mockProfile.myProfile).thenReturn(
          UserProfile(
            id: 'p-1',
            userId: 'usr-owner-1',
            email: 'audit@example.com',
            username: 'owner',
            displayName: 'Audit Owner',
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        );
        when(() => mockProfile.currentProfile).thenReturn(null);
        when(
          () => mockChats.getShareCountForSharedContent(any()),
        ).thenAnswer((_) async => 0);
        when(
          () => mockCats.loadCategoriesByType(any()),
        ).thenAnswer((_) async {});
        when(() => mockCats.getCategoriesByType(any())).thenReturn(const []);
        when(() => mockCats.allCategories).thenReturn(const []);
        when(() => mockCats.isLoading).thenReturn(false);
        when(() => mockSettings.settings).thenReturn(null);

        final goalsProvider = LongGoalsProvider(repository: goalRepo);
        await goalsProvider.initialize('usr-owner-1');

        Widget wrap(Widget child) => MultiProvider(
          providers: [
            ChangeNotifierProvider<LongGoalsProvider>.value(
              value: goalsProvider,
            ),
            ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
            ChangeNotifierProvider<ChatMessageProvider>.value(value: mockChats),
            ChangeNotifierProvider<CategoryProvider>.value(value: mockCats),
            ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
          ],
          child: MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: child,
            ),
          ),
        );

        await tester.pumpWidget(
          wrap(AddEditLongGoalScreen(initialGoal: pastGoal)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byType(Tab).at(1));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Start date'));
        await tester.tap(find.text('Start date'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(CalendarDatePicker), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(wrap(LongGoalDetailScreen(goal: pastGoal)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.byType(Tab).at(3));
        await tester.tap(find.byType(Tab).at(3));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);

        final rewardBoxes = tester
            .widgetList<PremiumRewardBox>(find.byType(PremiumRewardBox))
            .toList();
        expect(rewardBoxes.length, 8);
        expect(rewardBoxes.every((b) => b.rewardPackage.earned), isTrue);

        goalsProvider.dispose();
      },
    );

    testWidgets(
      'DiaryEntryScreen shows Edit Entry title and DiaryEntryDetailScreen normalizes consistencyScore %',
      (tester) async {
        final diaryRepo = _MockDiaryRepo();
        final mockProfile = _MockProfileProvider();
        final mockChat = _MockChatMessageProvider();
        final mockSettings = _MockSettingsProvider();
        final entry = DiaryEntryModel(
          id: 'd-hardening-1',
          userId: 'usr-d-1',
          entryDate: DateTime(2026, 11, 26),
          title: 'Edit Chronicle',
          content: DiaryContent(feedbackText: 'Measured audit fixes.'),
          mood: DiaryMood(rating: 8, label: 'Good', score: 8.0, emoji: '😊'),
          metadata: DiaryMetadata(
            wordCount: 3,
            hasAttachments: false,
            consistencyScore: 85.0,
            pointsEarned: 75,
            rating: 4.5,
          ),
          createdAt: DateTime(2026, 11, 26),
          updatedAt: DateTime(2026, 11, 26),
        );

        when(
          () => diaryRepo.watchUserEntries(any(), limit: any(named: 'limit')),
        ).thenAnswer((_) => Stream.value([entry]));
        when(
          () => diaryRepo.getUserEntries(any(), limit: any(named: 'limit')),
        ).thenAnswer((_) async => [entry]);
        when(() => mockProfile.myProfile).thenReturn(null);
        when(() => mockProfile.currentProfile).thenReturn(null);
        when(
          () => mockChat.getShareCountForSharedContent(any()),
        ).thenAnswer((_) async => 0);
        when(() => mockSettings.security).thenReturn(SecuritySettings());

        final diaryProvider = DiaryProvider(repository: diaryRepo);
        await diaryProvider.initialize('usr-d-1');

        Widget wrap(Widget child) => MultiProvider(
          providers: [
            ChangeNotifierProvider<DiaryProvider>.value(value: diaryProvider),
            ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
            ChangeNotifierProvider<ChatMessageProvider>.value(value: mockChat),
            ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
          ],
          child: MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: child,
            ),
          ),
        );

        await tester.pumpWidget(wrap(DiaryEntryScreen(entry: entry)));
        await tester.pumpAndSettle();
        expect(find.text('📝 Edit Entry'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrap(DiaryEntryDetailScreen(entryId: entry.id, entry: entry)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Tab).at(2));
        await tester.pumpAndSettle();
        expect(find.text('85%'), findsOneWidget);
        expect(find.text('8500%'), findsNothing);
        expect(tester.takeException(), isNull);

        diaryProvider.dispose();
      },
    );
  });

  group('Backend SQL Migration & Modular Sync Verification', () {
    test(
      'Personal audit hardening migration and modular SQL files stay synchronized',
      () {
        final migration = File(
          'package/supabase/migrations/20261126000600_personal_audit_hardening.sql',
        );
        expect(migration.existsSync(), isTrue);
        final migrationSql = migration.readAsStringSync();

        expect(migrationSql, contains('weekly_tasks_select_shared'));
        expect(
          migrationSql,
          contains(
            "COALESCE((recipient->>'is_revoked')::boolean, false) = false",
          ),
        );
        expect(migrationSql, contains('diary_entries_shared_read'));
        expect(migrationSql, contains("p.source_type = 'diary_entry'"));
        expect(migrationSql, contains('internal.fn_guard_day_task_billing()'));
        expect(migrationSql, contains('internal.fn_get_user_tz(NEW.user_id)'));
        expect(migrationSql, contains('internal.fn_notify_bucket_morning()'));
        expect(migrationSql, contains('internal.fn_notify_bucket_reminder()'));
        expect(migrationSql, contains("q.data->>'bucket_id' = b.id::text"));
        expect(
          migrationSql,
          contains('AFTER INSERT OR UPDATE OR DELETE ON public.bucket_models'),
        );
        expect(
          migrationSql,
          contains('AFTER INSERT OR UPDATE OR DELETE ON public.day_tasks'),
        );
        expect(
          migrationSql,
          contains('AFTER INSERT OR UPDATE OR DELETE ON public.weekly_tasks'),
        );
        expect(
          migrationSql,
          contains('AFTER INSERT OR UPDATE OR DELETE ON public.long_goals'),
        );
        expect(
          migrationSql,
          contains('AFTER INSERT OR UPDATE OR DELETE ON public.diary_entries'),
        );
        expect(
          migrationSql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.handle_task_change_analytics() FROM PUBLIC, anon, authenticated;',
          ),
        );
        expect(
          migrationSql,
          contains(
            'GRANT EXECUTE ON FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) TO postgres, service_role, authenticated;',
          ),
        );

        final weeklySql = File(
          'package/sql_schma_repo/Task_Goal/weekly_tasks.sql',
        ).readAsStringSync();
        expect(
          weeklySql,
          contains(
            "COALESCE((recipient->>'is_revoked')::boolean, false) = false",
          ),
        );

        final diarySql = File(
          'package/sql_schma_repo/Task_Goal/diary_entries.sql',
        ).readAsStringSync();
        expect(diarySql, contains("p.source_type = 'diary_entry'"));

        final dayBillingSql = File(
          'package/helpers_functions/subscription_helpers_sql/personal/day_task_billing.sql',
        ).readAsStringSync();
        expect(dayBillingSql, contains('internal.fn_get_user_tz(NEW.user_id)'));

        final bucketNotifSql = File(
          'package/helpers_functions/notification_helpers_sql/personal/bucket_notifications.sql',
        ).readAsStringSync();
        expect(bucketNotifSql, contains("q.data->>'bucket_id' = b.id::text"));
        expect(
          bucketNotifSql,
          isNot(
            contains(
              'CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_reminder()\nCREATE OR REPLACE FUNCTION internal.fn_notify_bucket_reminder()',
            ),
          ),
        );
        expect(
          bucketNotifSql,
          contains(
            r"COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'",
          ),
        );

        final sharedSql = File(
          'package/sql_schma_repo/Task_Goal/SHARED_FUNCTIONS.sql',
        ).readAsStringSync();
        expect(
          sharedSql,
          contains('AFTER INSERT OR UPDATE OR DELETE ON public.day_tasks'),
        );
        expect(
          sharedSql,
          isNot(
            contains(
              'GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO authenticated',
            ),
          ),
        );
      },
    );
  });
}
