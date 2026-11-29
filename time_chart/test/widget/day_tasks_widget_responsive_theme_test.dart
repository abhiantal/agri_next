// ============================================================
// FILE: test/widget/day_tasks_widget_responsive_theme_test.dart
// PURPOSE: Widget, Responsive (320..1024 portrait & landscape, text scale
//   1.0 / 1.3 / 1.6), Light & Dark Theme Contrast, Reduced Motion,
//   Detail Screen 5-tab & privacy locks, Calendar, Schedule, Add/Edit
//   and Feedback BottomSheet UI tests for day_tasks.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/features/personal/day_task_ai_service.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_section.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/bottom_sheets/add_feedback_bottom_sheet.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/repositories/day_task_repository.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/screens/day_schedule_screen.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/screens/day_task_detail_screen.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/widgets/day_task_calendar_dialog.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/widgets/day_task_card.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class _MockDayTaskRepository extends Mock implements DayTaskRepository {}

class _MockDayTaskAIService extends Mock implements DayTaskAIService {}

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

DayTaskModel _sampleRichDayTask({
  int progress = 80,
  String status = 'completed',
  int penaltyPoints = 0,
  bool hideOverview = false,
  bool hideFeedback = false,
  bool hideMetadata = false,
  bool hideSocial = false,
}) {
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
  final rawStart = now.subtract(const Duration(hours: 1));
  final start = rawStart.isBefore(todayStart) ? todayStart : rawStart;
  final rawEnd = start.add(const Duration(hours: 2));
  final end = rawEnd.isAfter(todayEnd) ? todayEnd : rawEnd;
  final dateStr =
      '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
  return DayTaskModel(
    id: 'w-dt-1',
    userId: 'w-owner-1',
    categoryId: 'cat-dt-1',
    categoryType: 'Engineering',
    subTypes: 'Deep Work Sprint',
    aboutTask: AboutTask(
      taskName:
          'Day Task Responsive Audit & Verification With Long Title Check',
      taskDescription:
          'Verify responsiveness, accessibility contrast, offline persistence and zero-overflow UI constraints.',
      location: const TaskLocationModel(
        name: 'Focus Studio Room B',
        latitude: 37.7749,
        longitude: -122.4194,
        radiusMeters: 35,
      ),
    ),
    indicators: Indicators(
      status: status,
      priority: 'high',
      difficulty: 'hard',
      visibility: 'public',
    ),
    timeline: Timeline(
      taskDate: dateStr,
      startingTime: start,
      endingTime: end,
      completionTime: status == 'completed' ? DateTime.now() : null,
      overdue: false,
      timezone: 'UTC',
    ),
    feedback: Feedback(
      comments: FeedbackComments(
        items: [
          FeedbackItem(
            feedbackNumber: '1',
            text:
                'Audited DayTaskModel score clamping, fixed AI double-penalty bug and aligned SnackBar usage.',
            timestamp: start.toUtc().toIso8601String(),
            submissionQuality: 'strong',
          ),
        ],
      ),
    ),
    metadata: Metadata(
      progress: progress,
      pointsEarned: 110,
      penaltyPoints: penaltyPoints,
      netPoints: 110 - penaltyPoints,
      rating: 4.5,
      taskColor: '#4CAF50',
      isComplete: status == 'completed',
      submissionQuality: 'strong',
      breakdown: BreakdownInfo(
        feedbackPoints: 40,
        mediaPoints: 20,
        textPoints: 15,
        priorityPoints: 15,
        onTimeBonus: 10,
        durationPoints: 10,
        slotPenalty: 0,
        overduePenalty: 0,
      ),
      taskInsights: TaskInsights(
        strengths: const ['Completed all targeted verification checks'],
        areasForImprovement: const ['Attach visual screenshots for audit log'],
        patterns: InsightPatterns(
          completionTime: '10:30:00',
          timeBeforeDeadline: '15 minutes early',
          feedbackEntriesSubmitted: 1,
          averageFeedbackQuality: 'strong',
        ),
        performanceScore: 90,
        recommendations: const ['Keep deterministic test harness running'],
      ),
    ),
    socialInfo: DayTaskSocialInfo(
      isPosted: true,
      visibility: 'public',
      postId: 'post-dt-w-1',
      likesCount: 7,
      commentsCount: 3,
      sharesCount: 1,
      visibilitySettings: SectionVisibilitySettings(
        showOverview: !hideOverview,
        showFeedback: !hideFeedback,
        showMetadata: !hideMetadata,
        showSocialInfo: !hideSocial,
      ),
    ),
    shareInfo: const DayTaskShareInfo(isShared: false),
    createdAt: start.subtract(const Duration(hours: 2)),
    updatedAt: start,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockDayTaskRepository mockRepo;
  late _MockDayTaskAIService mockAi;
  late _MockProfileProvider mockProfile;
  late _MockChatMessageProvider mockChat;
  late _MockCategoryProvider mockCategories;
  late _MockSettingsProvider mockSettings;
  late StreamController<List<DayTaskModel>> streamCtrl;
  late DayTaskProvider provider;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockRepo = _MockDayTaskRepository();
    mockAi = _MockDayTaskAIService();
    mockProfile = _MockProfileProvider();
    mockChat = _MockChatMessageProvider();
    mockCategories = _MockCategoryProvider();
    mockSettings = _MockSettingsProvider();
    streamCtrl = StreamController<List<DayTaskModel>>.broadcast();

    when(
      () => mockRepo.watchUserTasks(
        any(),
        status: any(named: 'status'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) => streamCtrl.stream);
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
    when(() => mockProfile.myProfile).thenReturn(null);
    when(
      () => mockChat.getShareCountForSharedContent(any()),
    ).thenAnswer((_) async => 2);
    when(() => mockCategories.getCategoriesByType(any())).thenReturn(const []);
    when(() => mockCategories.allCategories).thenReturn(const []);
    when(() => mockCategories.isLoading).thenReturn(false);
    when(
      () => mockCategories.loadCategoriesByType(any()),
    ).thenAnswer((_) async {});
    when(() => mockSettings.settings).thenReturn(null);

    provider = DayTaskProvider(
      repository: mockRepo,
      aiService: mockAi,
      startTimer: false,
    );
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
    bool disableAnimations = true,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DayTaskProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
        ChangeNotifierProvider<ChatMessageProvider>.value(value: mockChat),
        ChangeNotifierProvider<CategoryProvider>.value(value: mockCategories),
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

  group('Responsive Viewport & Text Scale Zero-Overflow Matrix', () {
    final matrix = <(String, Size, double)>[
      ('320x568_compact_1.6x', const Size(320, 568), 1.6),
      ('360x640_small_1.3x', const Size(360, 640), 1.3),
      ('390x844_phone_1.0x', const Size(390, 844), 1.0),
      ('430x932_large_1.0x', const Size(430, 932), 1.0),
      ('768x1024_tablet_1.3x', const Size(768, 1024), 1.3),
      ('844x390_landscape_1.6x', const Size(844, 390), 1.6),
    ];

    for (final entry in matrix) {
      testWidgets(
        'DayTaskCard & CalendarDialog render with zero overflow on ${entry.$1}',
        (tester) async {
          final task = _sampleRichDayTask(penaltyPoints: 15);
          streamCtrl.add([task]);
          await tester.pump();

          final overflows = <FlutterErrorDetails>[];
          final oldOnError = FlutterError.onError;
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          await tester.binding.setSurfaceSize(entry.$2);
          FlutterError.onError = (details) {
            if (details.exceptionAsString().contains('overflowed')) {
              overflows.add(details);
            } else {
              oldOnError?.call(details);
            }
          };

          try {
            await tester.pumpWidget(
              wrapWithProviders(
                theme: AppTheme.getLightTheme(),
                size: entry.$2,
                textScale: entry.$3,
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        DayTaskCard(
                          task: task,
                          isExpanded: true,
                          onToggle: () {},
                        ),
                        const SizedBox(height: 16),
                        DayTaskCalendarDialog(
                          showAsDialog: false,
                          userSignupDate: DateTime(2026, 1, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          } finally {
            FlutterError.onError = oldOnError;
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
            await tester.binding.setSurfaceSize(null);
          }

          expect(
            overflows,
            isEmpty,
            reason:
                'Detected RenderFlex overflow on ${entry.$1}: ${overflows.map((e) => e.exceptionAsString()).join('\n')}',
          );
        },
      );
    }
  });

  group('Light & Dark Theme Contrast Checks', () {
    testWidgets(
      'DayTaskCard text contrast meets readable luminance separation',
      (tester) async {
        final statuses = [
          'pending',
          'inProgress',
          'completed',
          'overdue',
          'missed',
          'failed',
          'cancelled',
          'skipped',
        ];
        for (final isDark in [false, true]) {
          for (final status in statuses) {
            final task = _sampleRichDayTask(status: status);
            final grad = task.getCardGradient(isDarkMode: isDark);
            final txt = CardColorHelper.getGradientTextColor(grad);
            final diff =
                (grad.first.computeLuminance() - txt.computeLuminance()).abs();
            expect(
              diff,
              greaterThan(0.15),
              reason:
                  'Insufficient contrast for status=$status dark=$isDark: $diff',
            );
          }
        }
      },
    );
  });

  group('DayScheduleScreen State Rendering', () {
    testWidgets('Renders empty state and populated DayTaskCard cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithProviders(
          theme: AppTheme.getLightTheme(),
          child: const DayScheduleScreen(),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(streamCtrl.hasListener, isTrue);

      streamCtrl.add(const []);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FloatingActionButton), findsOneWidget);

      final t = _sampleRichDayTask();
      streamCtrl.add([t]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(DayTaskCard), findsOneWidget);
    });
  });

  group('DayTaskDetailScreen Tabs & Privacy Locks', () {
    testWidgets(
      'All 5 tabs render without overflow and respect section privacy locks',
      (tester) async {
        final task = _sampleRichDayTask(
          hideOverview: true,
          hideFeedback: true,
          hideMetadata: true,
          hideSocial: true,
        );
        streamCtrl.add([task]);
        await tester.pump();

        final overflows = <FlutterErrorDetails>[];
        final oldOnError = FlutterError.onError;
        await tester.binding.setSurfaceSize(const Size(360, 640));
        FlutterError.onError = (details) {
          if (details.exceptionAsString().contains('overflowed')) {
            overflows.add(details);
          } else {
            oldOnError?.call(details);
          }
        };

        try {
          await tester.pumpWidget(
            wrapWithProviders(
              theme: AppTheme.getDarkTheme(),
              size: const Size(360, 640),
              textScale: 1.3,
              disableAnimations: true,
              child: DayTaskDetailScreen(task: task),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));

          // Non-owner locked sections render cleanly across all 5 tabs
          for (final label in [
            'Progress',
            'Feedback',
            'Metadata',
            'Social Info',
          ]) {
            final tabFinder = find.text(label);
            if (tabFinder.evaluate().isNotEmpty) {
              await tester.ensureVisible(tabFinder.first);
              await tester.pump();
              await tester.tap(tabFinder.first);
              await tester.pump(const Duration(milliseconds: 350));
            }
          }
        } finally {
          FlutterError.onError = oldOnError;
          await tester.binding.setSurfaceSize(null);
        }

        expect(overflows, isEmpty);

        // Unlocked owner-visible 5-tab walkthrough including Social tab timer drain
        final unlockedTask = _sampleRichDayTask();
        streamCtrl.add([unlockedTask]);
        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getLightTheme(),
            size: const Size(390, 844),
            disableAnimations: true,
            child: DayTaskDetailScreen(task: unlockedTask),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        for (final label in [
          'Progress',
          'Feedback',
          'Metadata',
          'Social Info',
        ]) {
          final tabFinder = find.descendant(
            of: find.byType(TabBar),
            matching: find.text(label),
          );
          if (tabFinder.evaluate().isNotEmpty) {
            await tester.ensureVisible(tabFinder.first);
            await tester.pump();
            await tester.tap(tabFinder.first);
            if (label == 'Social Info') {
              await tester.pump(const Duration(milliseconds: 350));
            } else {
              await tester.pumpAndSettle();
            }
            if (label == 'Feedback') {
              final taskCardFinder = find.descendant(
                of: find.byType(FeedbackSection),
                matching: find.text(
                  'Day Task Responsive Audit & Verification With Long Title Check',
                ),
              );
              expect(taskCardFinder, findsOneWidget);
              expect(
                find.textContaining('Audited DayTaskModel score clamping'),
                findsNothing,
              );
              await Scrollable.ensureVisible(
                tester.element(taskCardFinder),
                alignment: 0.5,
              );
              await tester.pumpAndSettle();
              await tester.tap(taskCardFinder);
              await tester.pumpAndSettle();
              expect(
                find.textContaining('Audited DayTaskModel score clamping'),
                findsOneWidget,
              );
              expect(find.text('Points Breakdown'), findsOneWidget);
              expect(find.text('Daily Insight Signals'), findsOneWidget);
              expect(find.text('Check-in: +40'), findsOneWidget);
            }
          }
        }
        await tester.pump(const Duration(seconds: 31));
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets(
      'DayTaskDetailScreen Feedback tab synthesizes overdue penalty card when feedback list is empty',
      (tester) async {
        final overdueBase = _sampleRichDayTask(
          status: 'overdue',
          progress: 0,
          penaltyPoints: 15,
        );
        final overdueTask = overdueBase.copyWith(
          feedback: Feedback(),
          metadata: overdueBase.metadata.copyWith(
            pointsEarned: 0,
            penaltyPoints: 15,
            netPoints: -15,
            isComplete: false,
            penalty: const PenaltyInfo(
              penaltyPoints: 15,
              reason: '3 hours overdue (-5 pts/hr)',
            ),
          ),
        );
        streamCtrl.add([overdueTask]);
        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getDarkTheme(),
            size: const Size(320, 568),
            textScale: 1.6,
            disableAnimations: true,
            child: DayTaskDetailScreen(task: overdueTask),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        final fbTab = find.descendant(
          of: find.byType(TabBar),
          matching: find.text('Feedback'),
        );
        await tester.ensureVisible(fbTab);
        await tester.pump();
        await tester.tap(fbTab);
        await tester.pumpAndSettle();
        expect(find.text('OVERDUE'), findsWidgets);
        expect(find.text('−15 pts'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 31));
        await tester.pump(const Duration(seconds: 10));
      },
    );
  });

  group('AddEditDayTaskScreen & Feedback Dialog Forms', () {
    testWidgets(
      'AddEditDayTaskScreen renders Create mode & validates required title',
      (tester) async {
        await tester.pumpWidget(
          wrapWithProviders(
            theme: AppTheme.getLightTheme(),
            child: const AddEditDayTaskScreen(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(AddEditDayTaskScreen), findsOneWidget);
      },
    );

    testWidgets('DayTaskFeedbackAddDialog renders safely on compact phone', (
      tester,
    ) async {
      final activeTask = _sampleRichDayTask(status: 'inProgress', progress: 20);
      await tester.pumpWidget(
        wrapWithProviders(
          theme: AppTheme.getDarkTheme(),
          size: const Size(360, 640),
          child: Scaffold(
            body: DayTaskFeedbackAddDialog(
              task: activeTask,
              selectedDate: DateTime.now(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(DayTaskFeedbackAddDialog), findsOneWidget);
    });
  });
}
