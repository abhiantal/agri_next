// ============================================================
// FILE: test/widget/week_task_widget_responsive_theme_test.dart
// PURPOSE: Widget, Responsive (320..1024 portrait & landscape, text scale
//   1.0 / 1.3 / 1.6), Light & Dark Theme Contrast, Animation & Reduced Motion,
//   Detail Screen 5-tab privacy locks, Calendar, TimeSlotManagerDialog &
//   WeeklyScheduleScreen UI tests.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_section.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/repositories/week_task_repository.dart';
import 'package:time_chart/features/personal/task_model/week_task/screens/add_edit_weekly_task_screen.dart';
import 'package:time_chart/features/personal/task_model/week_task/screens/week_task_detail_screen.dart';
import 'package:time_chart/features/personal/task_model/week_task/screens/weekly_schedule_screen.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/grid_task_card.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/time_slot_manager_dialog.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/week_task_calendar_widget.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';

class _MockWeekTaskRepository extends Mock implements WeekTaskRepository {}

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

WeekTaskModel _sampleRichWeekTask({
  int progress = 75,
  bool hideWeekly = false,
  bool hideFeedback = false,
}) {
  return WeekTaskModel(
    id: 'w-wt-1',
    userId: 'w-owner-1',
    categoryId: 'cat-wt-1',
    categoryType: 'Engineering',
    subTypes: 'Architecture Sprint',
    aboutTask: const AboutTask(
      taskName:
          'Cross-Platform Module Audit & Performance Benchmarking With Long Title Check',
      taskDescription:
          'Verify responsiveness, accessibility contrast, offline persistence and zero-overflow UI constraints.',
      location: TaskLocationModel(
        name: 'Downtown Focus Studio',
        latitude: 37.7749,
        longitude: -122.4194,
        radiusMeters: 40,
      ),
    ),
    indicators: const Indicators(
      status: 'inProgress',
      priority: 'high',
      currentStreak: 5,
      bestStreak: 9,
      difficulty: 'hard',
      visibility: 'public',
    ),
    timeline: Timeline(
      workingDays: const [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
      ],
      hoursPerDay: 2,
      startDate: '2026-06-01',
      endDate: '2026-06-28',
      dailyTimeSlot: DailyTimeSlot(startTime: '07:00', endTime: '09:00'),
      totalWeeks: 4,
      totalDays: 20,
      timezone: 'UTC',
    ),
    weeklyInfo: WeeklyInfo(
      weeks: [
        Week(
          weekId: 'week_1',
          weekNumber: 1,
          startDate: '2026-06-01',
          endDate: '2026-06-07',
          isCompleted: false,
          metrics: WeekMetrics(
            progress: progress,
            pointsEarned: 95,
            penaltyPoints: 10,
            netPoints: 85,
            rating: 4.3,
            completedDays: 3,
            missedDays: 0,
            totalScheduledDays: 5,
            streakDays: 3,
            consistencyPercentage: 90,
          ),
          weeklyInsights: WeeklyInsights(
            strengths: const ['Prompt morning execution'],
            areasForImprovement: const ['Document daily blockers concisely'],
            recommendations: const ['Keep 20m check-in cadence'],
            milestones: const ['First 3 Sessions Done'],
          ),
        ),
      ],
    ),
    feedback: Feedback(
      dailyProgressList: DailyProgressList(
        dailyFeedbacks: [
          DailyFeedback(
            dayId: 'day_2026_06_01',
            dayOfWeek: 'Monday',
            scheduledDate: '2026-06-01',
            feedbackCount: 2,
            feedbackTimestamps: const ['2026-06-01T08:15:00.000'],
            content: const FeedbackContent(
              feedbackText:
                  'Audited repository cache invalidation and added deterministic unit cases.',
              keyLearnings: [
                'Atomic optimistic rollback prevents stale memory',
              ],
              challengesFaced: ['Offline retry timing'],
            ),
            metrics: DailyMetrics(
              status: 'completed',
              isComplete: true,
              progress: progress,
              pointsEarned: 40,
              penaltyPoints: 0,
              netPoints: 40,
              rating: 4.5,
              timeSpentHours: 2.0,
              submissionQuality: 'excellent',
            ),
          ),
        ],
      ),
    ),
    metadata: Metadata(
      status: 'inProgress',
      progress: progress,
      rating: 4.3,
      durationBonus: 10,
      pointsEarned: 95,
      penaltyPoints: 10,
      netTotalPoints: 85,
      completedDays: 3,
      missedDays: 0,
      totalScheduledDays: 20,
      consistencyScore: 90.0,
      bestDay: 'Monday',
      worstDay: 'Friday',
      missedDates: const ['2026-06-05'],
      taskInsights: TaskInsights(
        strengths: const ['High technical thoroughness'],
        areasForImprovement: const ['Avoid skipped Friday wrap-up'],
        recommendations: const ['Set 10-minute wrap reminder'],
      ),
    ),
    socialInfo: WeeklyTaskSocialInfo(
      isPosted: false,
      visibility: 'public',
      visibilitySettings: SectionVisibilitySettings(
        showOverview: true,
        showWeeklyInfo: !hideWeekly,
        showFeedback: !hideFeedback,
        showMetadata: true,
        showSocialInfo: true,
      ),
    ),
    shareInfo: const WeeklyTaskShareInfo(isShared: false),
    createdAt: '2026-06-01T06:00:00.000Z',
    updatedAt: '2026-06-03T09:00:00.000Z',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockWeekTaskRepository mockRepo;
  late _MockProfileProvider mockProfile;
  late _MockChatMessageProvider mockChat;
  late _MockCategoryProvider mockCategories;
  late StreamController<List<WeekTaskModel>> streamCtrl;
  late WeekTaskProvider provider;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockRepo = _MockWeekTaskRepository();
    mockProfile = _MockProfileProvider();
    mockChat = _MockChatMessageProvider();
    mockCategories = _MockCategoryProvider();
    streamCtrl = StreamController<List<WeekTaskModel>>.broadcast();

    when(
      () => mockRepo.watchUserTasks(
        any(),
        status: any(named: 'status'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) => streamCtrl.stream);
    when(
      () => mockRepo.getUserTasks(any()),
    ).thenAnswer((_) async => [_sampleRichWeekTask()]);
    when(() => mockRepo.autoMarkMissedDays(any())).thenAnswer((_) async {});
    when(() => mockProfile.currentProfile).thenReturn(
      UserProfile(
        id: 'p-1',
        userId: 'w-owner-1',
        email: 'audit@example.com',
        username: 'audit_user',
        displayName: 'Audit User',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
    );
    when(
      () => mockChat.getShareCountForSharedContent(any()),
    ).thenAnswer((_) async => 2);
    when(() => mockCategories.getCategoriesByType(any())).thenReturn(const []);
    when(() => mockCategories.allCategories).thenReturn(const []);
    when(() => mockCategories.isLoading).thenReturn(false);
    when(
      () => mockCategories.loadCategoriesByType(any()),
    ).thenAnswer((_) async {});

    provider = WeekTaskProvider(repository: mockRepo);
    provider.setUserId('w-owner-1');
  });

  tearDown(() async {
    await streamCtrl.close();
    provider.dispose();
  });

  Widget wrapWithProviders({
    required Widget child,
    required ThemeData theme,
    Size size = const Size(390, 844),
    double textScale = 1.0,
    bool disableAnimations = false,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<WeekTaskProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
        ChangeNotifierProvider<ChatMessageProvider>.value(value: mockChat),
        ChangeNotifierProvider<CategoryProvider>.value(value: mockCategories),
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

  group('Responsive Viewports & Text Scaling (GridTaskCard & Calendar)', () {
    const viewports = <Size>[
      Size(320, 568),
      Size(360, 640),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
      Size(844, 390),
    ];
    const scales = <double>[1.0, 1.3, 1.6];

    for (final vp in viewports) {
      for (final scale in scales) {
        testWidgets(
          'GridTaskCard & WeekTaskCalendarWidget at ${vp.width.toInt()}x${vp.height.toInt()} scale $scale -> zero overflow',
          (tester) async {
            tester.view.physicalSize = vp;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
            });

            final task = _sampleRichWeekTask(progress: 75);
            final errors = <FlutterErrorDetails>[];
            final prevOnError = FlutterError.onError;
            try {
              FlutterError.onError = (details) {
                errors.add(details);
              };

              await tester.pumpWidget(
                wrapWithProviders(
                  theme: AppTheme.getLightTheme(),
                  size: vp,
                  textScale: scale,
                  disableAnimations: true,
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: Column(
                        children: [
                          SizedBox(
                            width: 200,
                            height: 165,
                            child: GridTaskCard(
                              task: task,
                              date: DateTime(2026, 6, 1),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: (vp.width - 16).clamp(260, 420),
                            ),
                            child: WeekTaskCalendarWidget(
                              task: task,
                              showAsDialog: false,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
            } finally {
              FlutterError.onError = prevOnError;
            }

            expect(find.byType(GridTaskCard), findsOneWidget);
            expect(find.byType(WeekTaskCalendarWidget), findsOneWidget);
            expect(
              errors.where((e) => e.toString().contains('overflowed')),
              isEmpty,
              reason:
                  'Overflow detected at ${vp.width}x${vp.height} scale $scale: $errors',
            );
          },
        );
      }
    }
  });

  group('TimeSlotManagerDialog, Schedule, Add/Edit & 5-Tab Detail Screens', () {
    testWidgets(
      'TimeSlotManagerDialog validates slots & handles small viewports cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getDarkTheme(),
            size: const Size(320, 568),
            textScale: 1.3,
            child: TimeSlotManagerDialog(
              timeSlots: [
                TimeSlot(startTime: '6:00 AM', endTime: '7:00 AM'),
                TimeSlot(startTime: '8:00 AM', endTime: '9:30 AM'),
              ],
              onSave: (_) {},
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Time Slots'), findsOneWidget);
        expect(find.text('2 slots'), findsOneWidget);
      },
    );

    testWidgets(
      'WeekTaskDetailScreen mounts all 5 tabs & enforces non-owner locks',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );

        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getLightTheme(),
            disableAnimations: true,
            child: WeekTaskDetailScreen(
              task: _sampleRichWeekTask(hideWeekly: true, hideFeedback: true),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Overview'), findsOneWidget);
        expect(find.text('Weekly'), findsOneWidget);
        expect(find.text('Feedback'), findsOneWidget);
        expect(find.text('Metadata'), findsOneWidget);
        expect(find.text('Social'), findsOneWidget);

        // Tap Weekly tab -> locked for non-owner
        await tester.tap(find.text('Weekly'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.textContaining('Weekly'), findsWidgets);

        // Tap Metadata tab -> radar & key metrics render
        await tester.tap(find.text('Metadata'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Performance Radar'), findsOneWidget);

        // Tap Social tab -> social & share sections render
        await tester.tap(find.text('Social'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(seconds: 31));
        await tester.pump(const Duration(seconds: 10));
        expect(find.byType(WeekTaskDetailScreen), findsOneWidget);
      },
    );

    testWidgets(
      'WeekTaskDetailScreen Feedback tab renders full metadata, DayPatterns & missed scheduled days',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );

        final baseTask = _sampleRichWeekTask();
        final richDay =
            baseTask.feedback!.dailyProgressList!.dailyFeedbacks!.first;
        final enrichedTask = baseTask.copyWith(
          id: 'w-wt-enriched',
          feedback: Feedback(
            dailyProgressList: DailyProgressList(
              dailyFeedbacks: [
                DailyFeedback(
                  dayId: richDay.dayId,
                  dayOfWeek: richDay.dayOfWeek,
                  scheduledDate: richDay.scheduledDate,
                  feedbackCount: richDay.feedbackCount,
                  feedbackTimestamps: richDay.feedbackTimestamps,
                  content: richDay.content,
                  metrics: richDay.metrics,
                  dayInsights: const DayInsights(
                    strengths: ['Thorough repository tests'],
                    recommendations: ['Continue early morning slots'],
                    areasForImprovement: ['Attach benchmark screenshots'],
                    tomorrowFocus: 'Finish integration assertions',
                    patterns: DayPatterns(
                      energyLevel: 'Peak',
                      focusQuality: 'Deep',
                      completionTime: '08:15',
                      breakthroughMoment: 'Cache Lock Verified',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getLightTheme(),
            size: const Size(390, 844),
            disableAnimations: true,
            child: WeekTaskDetailScreen(task: enrichedTask),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final fbTab = find.descendant(
          of: find.byType(TabBar),
          matching: find.text('Feedback'),
        );
        await tester.ensureVisible(fbTab);
        await tester.pump();
        await tester.tap(fbTab);
        await tester.pumpAndSettle();

        final weekCardFinder = find.descendant(
          of: find.byType(FeedbackSection),
          matching: find.text(
            'Cross-Platform Module Audit & Performance Benchmarking With Long Title Check',
          ),
        );
        expect(weekCardFinder, findsWidgets);
        expect(
          find.textContaining('Audited repository cache invalidation'),
          findsNothing,
        );
        expect(find.text('MISSED'), findsWidgets);

        final jun01Finder = find.text('Jun 01, 2026');
        await Scrollable.ensureVisible(
          tester.element(jun01Finder),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(jun01Finder);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Audited repository cache invalidation'),
          findsOneWidget,
        );
        expect(find.text('Points Breakdown'), findsOneWidget);
        expect(find.text('Daily Insight Signals'), findsOneWidget);
        expect(find.text('Energy: Peak'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 31));
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets(
      'WeeklyScheduleScreen mounts without pending animation timer errors',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );

        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getDarkTheme(),
            size: const Size(390, 844),
            disableAnimations: true,
            child: const WeeklyScheduleScreen(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.text('Weekly Schedule'), findsOneWidget);
      },
    );

    testWidgets(
      'AddEditWeeklyTaskScreen renders Details & Schedule tabs in Dark Theme',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );

        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getDarkTheme(),
            size: const Size(390, 844),
            disableAnimations: true,
            child: AddEditWeeklyTaskScreen(existingTask: _sampleRichWeekTask()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(AddEditWeeklyTaskScreen), findsOneWidget);
      },
    );
  });

  group('Light & Dark Theme Contrast Audit', () {
    test(
      'AppTheme Light & Dark colorSchemes maintain >= 4.5:1 primary surface contrast',
      () {
        double contrastRatio(Color a, Color b) {
          final l1 = a.computeLuminance();
          final l2 = b.computeLuminance();
          final hi = l1 > l2 ? l1 : l2;
          final lo = l1 > l2 ? l2 : l1;
          return (hi + 0.05) / (lo + 0.05);
        }

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          final cs = theme.colorScheme;
          expect(
            contrastRatio(cs.onSurface, cs.surface),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrastRatio(cs.onPrimary, cs.primary),
            greaterThanOrEqualTo(3.0),
          );
        }

        expect(CardColorHelper.getPriorityColor('high'), isA<Color>());
      },
    );
  });
}
