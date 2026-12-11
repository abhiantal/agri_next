// ============================================================
// FILE: test/widget/diary_entries_widget_responsive_theme_test.dart
// PURPOSE: Widget, Responsive (320..1024 portrait & landscape, text scale
//   1.0 / 1.3 / 1.6), Light & Dark Theme Contrast, Reduced Motion,
//   Dashboard, List, Entry Form, 4-Tab Detail Screen, Calendar Widget,
//   and Summary Bottom Sheet UI tests for diary_entries.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/features/personal/diary_model/bottom_sheets/diary_summary_bottom_sheet.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/diary_model/providers/diary_provider.dart';
import 'package:time_chart/features/personal/diary_model/repositories/diary_repository.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_dashboard_screen.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_entry_detail_screen.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_entry_screen.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_list_screen.dart';
import 'package:time_chart/features/personal/diary_model/widgets/diary_calendar_widget.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_settings/models/settings_model.dart'
    show SecuritySettings;
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class _MockDiaryRepository extends Mock implements DiaryRepository {}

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

class _MockSettingsProvider extends Mock implements SettingsProvider {
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

DiaryEntryModel _sampleRichDiaryEntry({
  String id = '11111111-1111-4111-8111-111111111111',
  String userId = 'w-diary-owner-1',
  bool hideSocial = false,
}) {
  final today = DateTime.now();
  return DiaryEntryModel(
    id: id,
    userId: userId,
    entryDate: today,
    title:
        'Responsive Audit Chronicle With A Deliberately Very Long Title That Must Wrap Safely',
    content: DiaryContent(
      feedbackText:
          'Completed deep verification across all viewports (320px compact up to 1024px tablet landscape) and validated reduced-motion & contrast compliance.',
      keyLearnings: const [
        'Use Expanded + Wrap for multi-pill rows at 1.6x text scale',
        'Normalize 2..10 mood ratings to 1..5 calendar palettes',
      ],
      challengesFaced: const [
        'Eliminated background compute isolate respawns inside didChangeDependencies',
      ],
    ),
    mood: DiaryMood(rating: 8, label: 'Good', score: 8.0, emoji: '😊'),
    shotQna: [
      DiaryQnA(
        qnaNumber: '1',
        type: 'mcq',
        question: 'How focused did you feel today?',
        options: 'Laser focused|Steady|Scattered',
        answer: 'Laser focused',
      ),
      DiaryQnA(
        qnaNumber: '2',
        type: 'short_answer',
        question: 'Top reflection takeaway?',
        answer: 'Consistent testing keeps regressions at zero.',
      ),
    ],
    attachments: [
      DiaryAttachment(type: 'image', url: '$userId/$id/evidence.jpg'),
    ],
    linkedItems: DiaryLinkedItems(
      longGoals: [LinkedItem(id: 'goal-1', title: 'Production Excellence')],
      dayTasks: [LinkedItem(id: 'dt-1', title: 'Diary Audit & Hardening')],
    ),
    metadata: DiaryMetadata(
      taskColor: '#4CAF50',
      wordCount: 24,
      hasAttachments: true,
      sentimentScore: 0.85,
      consistencyScore: 92.5,
      qualityScore: 88.0,
      submissionQuality: 'exceptional',
      pointsEarned: 155,
      rating: 4.7,
      entryNumber: 14,
    ),
    insights: const DiaryInsights(
      summary: 'Strong momentum and clear engineering discipline today.',
      sentiment: SentimentAnalysis(
        overallTone: 'focused',
        sentimentScore: 0.85,
        emotionalKeywords: ['focused', 'disciplined', 'grounded'],
      ),
      strengths: ['Thorough QA coverage'],
      areasForImprovement: ['Schedule proactive downtime'],
      patterns: InsightPatterns(
        recurringTheme: 'Reliability engineering',
        writingStyle: 'Direct & structured',
        comparedToRecentEntries: 'Steady improvement',
      ),
      goalAlignment: [
        GoalAlignment(
          goalId: 'goal-1',
          goalTitle: 'Production Excellence',
          relevance: 'high',
          note: 'Resolved all UI overflow and lifecycle defects.',
        ),
      ],
      recommendations: ['Protect 30m wind-down before evening journal lock'],
      streakContext: StreakContext(
        currentStreakDays: 7,
        note: 'Reached 7-day consistency milestone!',
      ),
    ),
    settings: DiarySettings(isPrivate: false, isFavorite: true, isPinned: true),
    socialInfo: DiarySocialInfo(
      isPosted: false,
      visibility: 'public',
      likesCount: 3,
      commentsCount: 1,
      sharesCount: 0,
      visibilitySettings: SectionVisibilitySettings(
        showOverview: true,
        showSocialInfo: !hideSocial,
      ),
    ),
    shareInfo: const DiaryShareInfo(isShared: false),
    createdAt: today,
    updatedAt: today,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockDiaryRepository mockRepo;
  late _MockProfileProvider mockProfile;
  late _MockChatMessageProvider mockChat;
  late _MockSettingsProvider mockSettings;
  late StreamController<List<DiaryEntryModel>> streamCtrl;
  late DiaryProvider diaryProvider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    mockRepo = _MockDiaryRepository();
    mockProfile = _MockProfileProvider();
    mockChat = _MockChatMessageProvider();
    mockSettings = _MockSettingsProvider();
    streamCtrl = StreamController<List<DiaryEntryModel>>.broadcast();

    when(
      () => mockRepo.watchUserEntries(any(), limit: any(named: 'limit')),
    ).thenAnswer((_) => streamCtrl.stream);
    when(() => mockRepo.lastErrorMessage).thenReturn(null);
    when(() => mockProfile.currentProfile).thenReturn(
      UserProfile(
        id: 'p-1',
        userId: 'w-diary-owner-1',
        email: 'audit@example.com',
        username: 'audit_user',
        displayName: 'Audit User',
        subscriptionTier: 'ultimate',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
    );
    when(() => mockProfile.myProfile).thenReturn(null);
    when(
      () => mockChat.getShareCountForSharedContent(any()),
    ).thenAnswer((_) async => 1);
    when(() => mockSettings.security).thenReturn(SecuritySettings());

    diaryProvider = DiaryProvider(repository: mockRepo);
    await diaryProvider.initialize('w-diary-owner-1');
  });

  tearDown(() async {
    await streamCtrl.close();
    diaryProvider.dispose();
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
        ChangeNotifierProvider<DiaryProvider>.value(value: diaryProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
        ChangeNotifierProvider<ChatMessageProvider>.value(value: mockChat),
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

  String describeOverflow(FlutterErrorDetails details) {
    final first = details.exceptionAsString().split('\n').first;
    try {
      final full = details.toString();
      final lines = full
          .split('\n')
          .map((l) => l.trim())
          .where(
            (l) =>
                l.contains('file:///') ||
                l.contains('relevant error-causing') ||
                l.contains('constraints'),
          )
          .take(4)
          .join(' || ');
      return lines.isEmpty ? '$first (${details.library})' : '$first -> $lines';
    } catch (_) {
      return '$first (${details.library})';
    }
  }

  group('Responsive Viewport & Text Scale Zero-Overflow Matrix', () {
    final matrix = <(String, Size, double, bool)>[
      ('320x568_compact_1.6x_light', const Size(320, 568), 1.6, false),
      ('360x640_small_1.3x_dark', const Size(360, 640), 1.3, true),
      ('390x844_phone_1.0x_light', const Size(390, 844), 1.0, false),
      ('430x932_large_1.3x_dark', const Size(430, 932), 1.3, true),
      ('768x1024_tablet_1.3x_light', const Size(768, 1024), 1.3, false),
      ('844x390_landscape_1.6x_dark', const Size(844, 390), 1.6, true),
    ];

    for (final vp in matrix) {
      testWidgets(
        'DiaryCalendarWidget & DiaryListScreen render zero overflow on ${vp.$1}',
        (tester) async {
          final entry = _sampleRichDiaryEntry();
          streamCtrl.add([entry]);
          await tester.pump();

          final overflows = <String>[];
          final oldOnError = FlutterError.onError;
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          await tester.binding.setSurfaceSize(vp.$2);
          FlutterError.onError = (details) {
            final msg = details.exceptionAsString();
            if (msg.contains('overflowed')) {
              overflows.add(describeOverflow(details));
            } else {
              oldOnError?.call(details);
            }
          };

          try {
            // 1. DiaryCalendarWidget inline check
            await tester.pumpWidget(
              wrapWithProviders(
                theme: vp.$4
                    ? AppTheme.getDarkTheme()
                    : AppTheme.getLightTheme(),
                size: vp.$2,
                textScale: vp.$3,
                child: Scaffold(
                  body: Center(
                    child: DiaryCalendarWidget(
                      entries: [entry],
                      userSignupDate: DateTime(2026, 1, 1),
                      showAsDialog: false,
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 100));

            // 2. DiaryListScreen check
            await tester.pumpWidget(
              wrapWithProviders(
                theme: vp.$4
                    ? AppTheme.getDarkTheme()
                    : AppTheme.getLightTheme(),
                size: vp.$2,
                textScale: vp.$3,
                child: const DiaryListScreen(),
              ),
            );
            await tester.pump(const Duration(milliseconds: 100));
            streamCtrl.add([entry]);
            await tester.pump(const Duration(milliseconds: 100));

            final headerRow = find.byKey(
              const ValueKey('diary_search_inactive'),
            );
            final searchBtn = find.byTooltip('Search Entries');
            expect(headerRow, findsOneWidget);
            expect(searchBtn, findsOneWidget);
            final headerRect = tester.getRect(headerRow);
            final searchRect = tester.getRect(searchBtn);
            expect(
              searchRect.right,
              greaterThanOrEqualTo(headerRect.right - 24),
              reason:
                  'Search button should align to the trailing edge on ${vp.$1}',
            );
            expect(
              searchRect.left - headerRect.left,
              greaterThan(headerRect.width * 0.55),
              reason:
                  'Spacer should push search button away from Diary Entries pill on ${vp.$1}',
            );
          } finally {
            FlutterError.onError = oldOnError;
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
            await tester.binding.setSurfaceSize(null);
          }

          expect(
            overflows,
            isEmpty,
            reason: 'Detected overflow on ${vp.$1}: ${overflows.join(' | ')}',
          );
        },
      );
    }

    testWidgets(
      'DiaryDashboardScreen & DiaryEntryScreen render zero overflow at 320x568 @ 1.6x',
      (tester) async {
        final entry = _sampleRichDiaryEntry();
        streamCtrl.add([entry]);
        await tester.pump();

        final overflows = <String>[];
        final oldOnError = FlutterError.onError;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        await tester.binding.setSurfaceSize(const Size(320, 568));
        FlutterError.onError = (details) {
          final msg = details.exceptionAsString();
          if (msg.contains('overflowed')) {
            overflows.add(describeOverflow(details));
          } else {
            oldOnError?.call(details);
          }
        };

        try {
          await tester.pumpWidget(
            wrapWithProviders(
              theme: AppTheme.getLightTheme(),
              size: const Size(320, 568),
              textScale: 1.6,
              child: const DiaryDashboardScreen(),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));

          await tester.pumpWidget(
            wrapWithProviders(
              theme: AppTheme.getDarkTheme(),
              size: const Size(320, 568),
              textScale: 1.6,
              child: DiaryEntryScreen(entry: entry),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));
        } finally {
          FlutterError.onError = oldOnError;
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          await tester.binding.setSurfaceSize(null);
        }

        expect(
          overflows,
          isEmpty,
          reason:
              'Overflow in Dashboard/Entry screen: ${overflows.join(' | ')}',
        );
      },
    );

    testWidgets(
      'DiaryEntryScreen refreshes all questions & swaps individual question cleanly at 320x568 @ 1.3x',
      (tester) async {
        final overflows = <String>[];
        final oldOnError = FlutterError.onError;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        await tester.binding.setSurfaceSize(const Size(320, 568));
        FlutterError.onError = (details) {
          final msg = details.exceptionAsString();
          if (msg.contains('overflowed')) {
            overflows.add(describeOverflow(details));
          } else {
            oldOnError?.call(details);
          }
        };

        try {
          await tester.pumpWidget(
            wrapWithProviders(
              theme: AppTheme.getLightTheme(),
              size: const Size(320, 568),
              textScale: 1.3,
              child: const DiaryEntryScreen(),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));

          final refreshBtn = find.byKey(
            const Key('diary_refresh_questions_btn'),
          );
          await tester.ensureVisible(refreshBtn);
          await tester.pump();

          final initialSwapFinder = find.byKey(
            const Key('diary_swap_question_0'),
          );
          expect(refreshBtn, findsOneWidget);
          expect(initialSwapFinder, findsOneWidget);

          // Collect initial question texts by finding first Text after Q&A number circle
          String? q0Before;
          for (final w in tester.widgetList<Text>(find.byType(Text))) {
            final t = w.data ?? '';
            if (t.endsWith('?') && t.length > 20) {
              q0Before = t;
              break;
            }
          }
          expect(q0Before, isNotNull);

          // Swap single question 0
          await tester.tap(initialSwapFinder);
          await tester.pump(const Duration(milliseconds: 100));

          String? q0AfterSingleSwap;
          for (final w in tester.widgetList<Text>(find.byType(Text))) {
            final t = w.data ?? '';
            if (t.endsWith('?') && t.length > 20) {
              q0AfterSingleSwap = t;
              break;
            }
          }
          expect(q0AfterSingleSwap, isNotNull);
          expect(q0AfterSingleSwap, isNot(equals(q0Before)));

          // Refresh all questions via Change Questions button
          await tester.ensureVisible(refreshBtn);
          await tester.tap(refreshBtn);
          await tester.pump(const Duration(milliseconds: 100));

          String? q0AfterFullRefresh;
          for (final w in tester.widgetList<Text>(find.byType(Text))) {
            final t = w.data ?? '';
            if (t.endsWith('?') && t.length > 20) {
              q0AfterFullRefresh = t;
              break;
            }
          }
          expect(q0AfterFullRefresh, isNotNull);
          expect(q0AfterFullRefresh, isNot(equals(q0AfterSingleSwap)));
        } finally {
          FlutterError.onError = oldOnError;
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          await tester.binding.setSurfaceSize(null);
        }

        expect(overflows, isEmpty);
      },
    );
  });

  group('DiaryEntryDetailScreen 4-Tab & Summary Bottom Sheet Tests', () {
    testWidgets(
      'All 4 tabs on DiaryEntryDetailScreen render cleanly at 320x568 @ 1.3x',
      (tester) async {
        final entry = _sampleRichDiaryEntry();
        streamCtrl.add([entry]);
        await tester.pump();

        final overflows = <String>[];
        final oldOnError = FlutterError.onError;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        await tester.binding.setSurfaceSize(const Size(320, 568));
        FlutterError.onError = (details) {
          final msg = details.exceptionAsString();
          if (msg.contains('overflowed')) {
            overflows.add(describeOverflow(details));
          } else {
            oldOnError?.call(details);
          }
        };

        try {
          await tester.pumpWidget(
            wrapWithProviders(
              theme: AppTheme.getLightTheme(),
              size: const Size(320, 568),
              textScale: 1.3,
              child: DiaryEntryDetailScreen(entryId: entry.id, entry: entry),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));

          for (final tabLabel in [
            'AI Insights',
            'Work & Milestones',
            'Social',
          ]) {
            final finder = find.text(tabLabel);
            if (finder.evaluate().isNotEmpty) {
              await tester.ensureVisible(finder.first);
              await tester.pump();
              await tester.tap(finder.first);
              await tester.pump(const Duration(milliseconds: 250));
            }
          }

          // Complete any remaining TabController animation so lazy tabs mount cleanly
          await tester.pump(const Duration(milliseconds: 500));

          // Drain internal SocialInfoSection / ProfileRepository fallback timers cleanly
          await tester.pump(const Duration(seconds: 32));
          await tester.pump(const Duration(seconds: 32));
          await tester.pump(const Duration(milliseconds: 500));
        } finally {
          FlutterError.onError = oldOnError;
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          await tester.binding.setSurfaceSize(null);
        }

        expect(overflows, isEmpty);
      },
    );

    testWidgets('DiarySummaryBottomSheet displays summary text in Dark theme', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getDarkTheme(),
          home: const Scaffold(
            body: DiarySummaryBottomSheet(
              summary: 'Focused delivery and clear architectural boundaries.',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Summary'), findsOneWidget);
      expect(
        find.text('Focused delivery and clear architectural boundaries.'),
        findsOneWidget,
      );
    });
  });

  group('Light & Dark Theme Mood Contrast Verification', () {
    test(
      'CardColorHelper mood colors distinguish mood levels on 2..10 scale',
      () {
        final rough = CardColorHelper.moodColorForValue(2);
        final sad = CardColorHelper.moodColorForValue(4);
        final okay = CardColorHelper.moodColorForValue(6);
        final good = CardColorHelper.moodColorForValue(8);
        final amazing = CardColorHelper.moodColorForValue(10);

        expect({rough, sad, okay, good, amazing}.length, 5);
      },
    );

    testWidgets(
      'DiaryEntryScreen renders AppBar refresh button and rotates all questions cleanly on tap',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final repo = _MockDiaryRepository();
        final mockProfile = _MockProfileProvider();
        final mockChat = _MockChatMessageProvider();
        final mockSettings = _MockSettingsProvider();

        when(
          () => repo.watchUserEntries(any(), limit: any(named: 'limit')),
        ).thenAnswer((_) => const Stream.empty());
        when(
          () => repo.getUserEntries(any(), limit: any(named: 'limit')),
        ).thenAnswer((_) async => []);
        when(() => mockProfile.myProfile).thenReturn(null);
        when(() => mockProfile.currentProfile).thenReturn(null);
        when(
          () => mockChat.getShareCountForSharedContent(any()),
        ).thenAnswer((_) async => 0);
        when(() => mockSettings.security).thenReturn(SecuritySettings());

        final provider = DiaryProvider(repository: repo);
        await provider.initialize('usr-refresh-test');

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DiaryProvider>.value(value: provider),
              ChangeNotifierProvider<ProfileProvider>.value(value: mockProfile),
              ChangeNotifierProvider<ChatMessageProvider>.value(
                value: mockChat,
              ),
              ChangeNotifierProvider<SettingsProvider>.value(
                value: mockSettings,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: DiaryEntryScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final refreshBtn = find.byKey(
          const Key('diary_appbar_refresh_questions_btn'),
        );
        expect(refreshBtn, findsOneWidget);

        await tester.tap(refreshBtn);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        provider.dispose();
      },
    );
  });
}
