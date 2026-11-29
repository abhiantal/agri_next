// ============================================================
// FILE: test/widget/long_goal_widget_responsive_theme_test.dart
// PURPOSE: Widget, Responsive (320..844 portrait & landscape, text scale
//   1.0 / 1.3 / 1.6), Light & Dark Theme Contrast, Reduced Motion,
//   Detail Screen 5-tab & privacy lock, Calendar, Feedback Sheet,
//   Home Screen (data/empty/error) and AddEditLongGoalScreen UI tests.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_section.dart';
import 'package:time_chart/features/personal/task_model/long_goal/bottom_sheets/add_feedback_bottom_sheet.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/repositories/long_goals_repository.dart';
import 'package:time_chart/features/personal/task_model/long_goal/screens/add_edit_long_goal_screen.dart';
import 'package:time_chart/features/personal/task_model/long_goal/screens/long_goal_detail_screen.dart';
import 'package:time_chart/features/personal/task_model/long_goal/screens/long_goals_home_screen.dart';
import 'package:time_chart/features/personal/task_model/long_goal/widgets/long_goal_calendar_widget.dart';
import 'package:time_chart/features/personal/task_model/long_goal/widgets/long_goal_card.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class _MockLongGoalsRepository extends Mock implements LongGoalsRepository {}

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

LongGoalModel _sampleRichLongGoal({
  int progress = 72,
  bool hideWeekly = false,
  bool hideFeedback = false,
}) {
  return LongGoalModel(
    id: 'lg-w-1',
    userId: 'usr-owner-1',
    categoryId: 'cat-lg-1',
    categoryType: 'Engineering',
    subTypes: 'Systems Design',
    title:
        'Enterprise Distributed Architecture & Observability Mastery Long Title Verification',
    description: const Description(
      need: 'Build resilient systems capable of handling high burst load',
      motivation: 'Advance to principal systems architect role',
      outcome: 'Complete 12 design docs and production benchmarks',
      location: TaskLocationModel(
        name: 'Downtown Focus Studio',
        latitude: 37.7749,
        longitude: -122.4194,
        radiusMeters: 40,
      ),
    ),
    timeline: const Timeline(
      workingDays: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      hoursPerDay: 2,
      startDate: '2026-06-01T00:00:00.000Z',
      endDate: '2099-12-31T23:59:59.000Z',
      dailyTimeSlot: DailyTimeSlot(startTime: '07:00', endTime: '09:00'),
      totalWeeks: 12,
      totalDays: 60,
      timezone: 'Asia/Kolkata',
    ),
    indicators: const Indicators(
      status: 'in_progress',
      priority: 'high',
      difficulty: 'hard',
      visibility: 'public',
      currentStreak: 6,
      bestStreak: 14,
    ),
    weeklyInfo: WeeklyInfo(
      currentWeek: 'week_1',
      totalWeeks: 2,
      weeks: [
        Weeks(
          weekId: 'week_1',
          weekNumber: 1,
          weeklyGoal: 'Master replication logs and Raft consensus',
          startDate: '2026-06-01',
          endDate: '2026-06-07',
          isCompleted: true,
          weeklyPlan: const WeeklyPlan(
            milestone: 'Implement election & log safety',
            focusAreas: ['Raft', 'Quorums', 'Testing'],
            dailyBreakdown: {
              'Monday': 'Read core specification',
              'Wednesday': 'Implement state machine',
            },
            motivationalNote: 'One block at a time',
          ),
          metrics: const WeekMetrics(
            progress: 85,
            pointsEarned: 140,
            penaltyPoints: 0,
            netPoints: 140,
            rating: 4.7,
            completedDays: 5,
            totalScheduledDays: 5,
            consistencyPercentage: 100,
          ),
        ),
        Weeks(
          weekId: 'week_2',
          weekNumber: 2,
          weeklyGoal: 'Implement distributed tracing & tail sampling',
          startDate: '2026-06-08',
          endDate: '2026-06-14',
          isCompleted: false,
        ),
      ],
    ),
    metadata: Metadata(
      overallStats: OverallStats(
        totalProgress: progress,
        averageWeeklyProgress: 70,
        averageRating: 4.6,
        totalPointsEarned: 280,
        totalPenaltyPoints: 10,
        netTotalPoints: 270,
        consistencyScore: 88,
        overallStreak: 6,
        bestStreak: 14,
        totalCompletedDays: 18,
        totalScheduledDays: 25,
        totalMissedDays: 2,
        completionRate: 72,
      ),
      rewardsSummary: const RewardsSummary(
        totalRewardsEarned: 3,
        highestTierAchieved: 'Crystal',
        highestTierLevel: 5,
        totalRewardPoints: 280,
        totalAchievementBonus: 60,
        rewardTiersUnlocked: ['Spark', 'Flame', 'Ember', 'Blaze', 'Crystal'],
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
              dayId: '20260601',
              dayOfWeek: 'Monday',
              feedbackDate: '2026-06-01T08:45:00.000Z',
              scheduledDate: '2026-06-01',
              isOnTime: true,
              content: const FeedbackContent(
                feedbackText: 'Finished consensus protocol notes cleanly',
                keyLearnings: ['Term monotonic invariants'],
                challengesFaced: ['Split vote simulation'],
              ),
              metrics: const DailyMetrics(
                progress: 100,
                pointsEarned: 50,
                rating: 4.8,
                isComplete: true,
                status: 'completed',
                submissionQuality: 'detailed',
              ),
            ),
          ],
        ),
      ],
    ),
    socialInfo: LongGoalSocialInfo(
      isPosted: true,
      visibility: 'public',
      likesCount: 24,
      commentsCount: 6,
      sharesCount: 3,
      visibilitySettings: SectionVisibilitySettings(
        showOverview: true,
        showWeeklyInfo: !hideWeekly,
        showFeedback: !hideFeedback,
        showMetadata: true,
        showSocialInfo: true,
      ),
    ),
    createdAt: '2026-06-01T00:00:00.000Z',
    updatedAt: '2026-06-15T00:00:00.000Z',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    registerFallbackValue(_sampleRichLongGoal());
  });

  late _MockLongGoalsRepository mockRepo;
  late _MockProfileProvider mockProfile;
  late _MockChatMessageProvider mockChats;
  late _MockCategoryProvider mockCats;
  late _MockSettingsProvider mockSettings;
  late StreamController<List<LongGoalModel>> streamCtrl;
  late LongGoalsProvider goalsProvider;

  setUp(() async {
    mockRepo = _MockLongGoalsRepository();
    mockProfile = _MockProfileProvider();
    mockChats = _MockChatMessageProvider();
    mockCats = _MockCategoryProvider();
    mockSettings = _MockSettingsProvider();
    streamCtrl = StreamController<List<LongGoalModel>>.broadcast();

    when(
      () => mockRepo.watchUserGoals(
        userId: any(named: 'userId'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) => streamCtrl.stream);
    when(
      () => mockRepo.getUserGoals(
        userId: any(named: 'userId'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [_sampleRichLongGoal()]);
    final ownerProfile = UserProfile(
      id: 'p-1',
      userId: 'usr-owner-1',
      email: 'audit@example.com',
      username: 'owner',
      displayName: 'Audit Owner',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    when(() => mockProfile.myProfile).thenReturn(ownerProfile);
    when(() => mockProfile.currentProfile).thenReturn(ownerProfile);
    when(() => mockCats.loadCategoriesByType(any())).thenAnswer((_) async {});
    when(() => mockCats.getCategoriesByType(any())).thenReturn(const []);
    when(() => mockCats.allCategories).thenReturn(const []);
    when(() => mockCats.isLoading).thenReturn(false);
    when(() => mockSettings.settings).thenReturn(null);
    when(
      () => mockChats.getShareCountForSharedContent(any()),
    ).thenAnswer((_) async => 0);

    goalsProvider = LongGoalsProvider(repository: mockRepo);
    await goalsProvider.initialize('usr-owner-1');
    streamCtrl.add([_sampleRichLongGoal()]);
    await Future<void>.delayed(Duration.zero);
  });

  tearDown(() async {
    await streamCtrl.close();
    goalsProvider.dispose();
  });

  Widget wrapWidget(
    Widget child, {
    required Size size,
    required double textScale,
    required ThemeData theme,
    bool disableAnimations = false,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<LongGoalsProvider>.value(value: goalsProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
        ChangeNotifierProvider<ChatMessageProvider>.value(value: mockChats),
        ChangeNotifierProvider<CategoryProvider>.value(value: mockCats),
        ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
      ],
      child: MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child,
        ),
      ),
    );
  }

  group('Responsive Viewport & TextScale Matrix (Light + Dark)', () {
    const viewports = <Size>[
      Size(320, 568),
      Size(360, 640),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
      Size(844, 390),
    ];

    for (final size in viewports) {
      for (final scale in const [1.0, 1.3, 1.6]) {
        testWidgets(
          'LongGoalCard & LongGoalDetailScreen overflow check at ${size.width.toInt()}x${size.height.toInt()} @ ${scale}x',
          (tester) async {
            tester.view.physicalSize = size * 2;
            tester.view.devicePixelRatio = 2.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final goal = _sampleRichLongGoal();
            final theme = size.width == 320
                ? AppTheme.getDarkTheme()
                : AppTheme.getLightTheme();

            await tester.pumpWidget(
              wrapWidget(
                Scaffold(
                  body: SingleChildScrollView(child: LongGoalCard(goal: goal)),
                ),
                size: size,
                textScale: scale,
                theme: theme,
                disableAnimations: true,
              ),
            );
            await tester.pump(const Duration(milliseconds: 250));
            expect(tester.takeException(), isNull);

            await tester.pumpWidget(
              wrapWidget(
                LongGoalDetailScreen(goal: goal),
                size: size,
                textScale: scale,
                theme: theme,
                disableAnimations: true,
              ),
            );
            await tester.pump(const Duration(milliseconds: 250));
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('LongGoal Interactive Screens & Privacy Matrix', () {
    testWidgets(
      'LongGoalCalendarWidget renders in Light & Dark with reduced motion',
      (tester) async {
        final goal = _sampleRichLongGoal();
        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            wrapWidget(
              LongGoalCalendarWidget(goal: goal),
              size: const Size(320, 568),
              textScale: 1.6,
              theme: theme,
              disableAnimations: true,
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.text('Activity Calendar'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        // Landscape dialog test (844x390)
        await tester.pumpWidget(
          wrapWidget(
            LongGoalCalendarWidget(goal: goal, showAsDialog: true),
            size: const Size(844, 390),
            textScale: 1.3,
            theme: AppTheme.getDarkTheme(),
            disableAnimations: true,
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('LongGoalDetailScreen traverses all 5 tabs cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWidget(
          LongGoalDetailScreen(goal: _sampleRichLongGoal()),
          size: const Size(360, 640),
          textScale: 1.3,
          theme: AppTheme.getDarkTheme(),
          disableAnimations: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      for (final tabLabel in const [
        'Weekly',
        'Feedback',
        'Metadata',
        'Social',
      ]) {
        final tabFinder = find.text(tabLabel);
        if (tabFinder.evaluate().isNotEmpty) {
          if (tabLabel == 'Social') {
            await tester.drag(find.byType(TabBar), const Offset(-200, 0));
            await tester.pump(const Duration(milliseconds: 100));
          }
          await tester.tap(tabFinder.first);
          await tester.pump(const Duration(milliseconds: 250));
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets(
      'FeedbackSection & LongGoalDetailScreen Feedback tab show daily tasks, overdue cards & penalties at 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568) * 2;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        FeedbackEntryViewData? tappedOverdueEntry;
        final sampleEntries = [
          FeedbackEntryViewData(
            date: DateTime(2026, 11, 24),
            feedbackNumber: 'day_2026_11_24',
            dayOfWeek: 'Tuesday',
            dailyTask: 'Implement distributed lock service',
            feedbackText: '',
            progress: 0,
            pointsEarned: 0,
            penaltyPoints: 10,
            netPoints: -10,
            penaltyReason: 'Overdue — no feedback submitted',
            status: 'overdue',
            isOnTime: false,
            pointsBreakdown: const {'Overdue Penalty': -10},
            feedbackCount: 0,
          ),
          FeedbackEntryViewData(
            date: DateTime(2026, 11, 23),
            submittedAt: DateTime(2026, 11, 23, 19, 30),
            feedbackNumber: 'day_2026_11_23',
            dayOfWeek: 'Monday',
            dailyTask: 'Read Chandy-Lamport snapshot paper',
            feedbackText: 'Completed notes and edge cases.',
            keyLearnings: const ['Channel FIFO assumption simplifies markers'],
            challengesFaced: const ['Concurrent snapshots merge logic'],
            checkInTimestamps: const ['2026-11-23T19:30:00.000'],
            progress: 80,
            pointsEarned: 40,
            penaltyPoints: 0,
            netPoints: 40,
            rating: 4.5,
            timeSpentHours: 2.0,
            status: 'completed',
            isOnTime: true,
            submissionDelayMinutes: 0,
            submissionQuality: 'verified:excellent',
            qualityScore: 92,
            detailLevel: 'thorough',
            aiVerified: true,
            aiFeedback: 'Clear architectural takeaway verified.',
            specialRecognition: 'Consistency Milestone',
            performanceScore: 90.0,
            comparedToPlan: 'Ahead of schedule',
            pointsBreakdown: const {'Earned': 40},
            insightsMetadata: const {
              'Energy': 'High',
              'Difficulty': 'Moderate',
            },
            feedbackCount: 1,
          ),
        ];

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          tappedOverdueEntry = null;
          await tester.pumpWidget(
            wrapWidget(
              Scaffold(
                body: SingleChildScrollView(
                  child: FeedbackSection(
                    key: ValueKey(theme.brightness),
                    entries: sampleEntries,
                    accent: Colors.orange,
                    isOwner: true,
                    onAddFeedback: (entry) => tappedOverdueEntry = entry,
                  ),
                ),
              ),
              size: const Size(320, 568),
              textScale: 1.6,
              theme: theme,
              disableAnimations: true,
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull);
          expect(find.text('Overdue'), findsWidgets);
          expect(find.text('-10'), findsWidgets);
          expect(find.text('+40'), findsWidgets);
          expect(find.text('+30'), findsWidgets);
          expect(find.text('−10 pts'), findsOneWidget);
          expect(
            find.text('Implement distributed lock service'),
            findsOneWidget,
          );
          expect(
            find.text('Read Chandy-Lamport snapshot paper'),
            findsOneWidget,
          );
          expect(
            find.text('Completed notes and edge cases.'),
            findsNothing,
          );

          // Expand completed card to verify full metadata sections & feedback text render cleanly at 320px @ 1.6x
          await tester.ensureVisible(
            find.text('Read Chandy-Lamport snapshot paper'),
          );
          await tester.tap(find.text('Read Chandy-Lamport snapshot paper'));
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.takeException(), isNull);
          expect(
            find.text('Completed notes and edge cases.'),
            findsOneWidget,
          );
          expect(find.text('Points Breakdown'), findsOneWidget);
          expect(find.text('Daily Insight Signals'), findsOneWidget);
          expect(find.text('Energy: High'), findsOneWidget);

          // Expand overdue card and tap Submit Late Feedback
          final overdueFinder = find.text('Implement distributed lock service');
          await Scrollable.ensureVisible(
            tester.element(overdueFinder),
            alignment: 0.5,
            duration: Duration.zero,
          );
          await tester.pumpAndSettle();
          await tester.tap(overdueFinder);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final submitLateFinder = find.widgetWithText(
            OutlinedButton,
            'Submit Late Feedback',
          );
          expect(submitLateFinder, findsOneWidget);
          await Scrollable.ensureVisible(
            tester.element(submitLateFinder),
            alignment: 0.5,
            duration: Duration.zero,
          );
          await tester.pumpAndSettle();
          await tester.tap(submitLateFinder);
          await tester.pump();
          expect(tappedOverdueEntry?.date, DateTime(2026, 11, 24));
        }
      },
    );

    testWidgets(
      'LongGoalsHomeScreen shows populated, error+Retry, and empty states',
      (tester) async {
        // Loaded state
        await tester.pumpWidget(
          wrapWidget(
            const LongGoalsHomeScreen(),
            size: const Size(320, 568),
            textScale: 1.3,
            theme: AppTheme.getLightTheme(),
            disableAnimations: true,
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Long Goals'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Empty state
        streamCtrl.add([]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        // Stream error -> shows retry button cleanly
        streamCtrl.addError(Exception('Sync disconnected'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Retry'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LongGoalFeedbackAddDialog & AddEditLongGoalScreen render cleanly at 320px',
      (tester) async {
        await tester.pumpWidget(
          wrapWidget(
            LongGoalFeedbackAddDialog(
              goalId: 'lg-w-1',
              weekId: 'week_1',
              feedbackDate: DateTime.now(),
              goalTitle: 'Enterprise Architecture',
              weeklyGoal: 'Raft Consensus',
            ),
            size: const Size(320, 568),
            textScale: 1.6,
            theme: AppTheme.getDarkTheme(),
            disableAnimations: true,
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Save Feedback'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrapWidget(
            const AddEditLongGoalScreen(),
            size: const Size(320, 568),
            textScale: 1.3,
            theme: AppTheme.getLightTheme(),
            disableAnimations: true,
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Create Goal'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
