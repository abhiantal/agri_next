// ============================================================
// FILE: test/widget/bucket_model_widget_responsive_theme_test.dart
// PURPOSE: Widget, Responsive (320..768+ portrait & landscape, text scale
//   1.0 / 1.3 / 1.6), Light & Dark Theme Contrast, Animation & Reduced Motion,
//   and ChecklistFeedbackViewDialog controller-free rendering tests.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/features/personal/bucket_ai_service.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/features/personal/bucket_model/screen/bucket_list_screen.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_calendar_widget.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_card_widget.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/checklist_feedback_view_dialog.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_section.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class _MockRepo extends Mock implements BucketRepository {}

class _MockAi extends Mock implements BucketAiService {}

class _MockNotif extends Mock implements BucketNotificationService {}

BucketModel _sampleRichBucket() {
  final now = DateTime(2026, 6, 10, 9, 0);
  return BucketModel(
    id: 'w-bucket-1',
    userId: 'w-user-1',
    categoryType: 'Travel',
    subTypes: 'Solo Adventure',
    title:
        'Cross-Continental Rail Expedition With Extra Long Title Wrapping Check 🚂',
    details: const BucketDetails(
      description:
          'Experience scenic alpine passes and historic stops across Europe with structured weekly checkpoints.',
      motivation: 'Broaden horizons before 2027',
      outCome: 'Completed rail pass log & photography journal',
    ),
    checklist: [
      ChecklistItem(
        id: 'chk-1',
        task: 'Reserve Eurail Global Pass and seat bookings',
        done: true,
        date: now,
        feedbacks: [
          ChecklistFeedback(
            id: 'fb-1',
            timestamp: now,
            content: const ChecklistFeedbackContent(
              feedbackText:
                  'Booked 1st-class pass with scenic panoramic carriage reservations along Bernina Express.',
              keyLearnings: ['Early reservations save 40%'],
              challengesFaced: ['Swiss mountain leg filled up fast'],
            ),
            isAiVerified: true,
            aiFeedback: 'Great detailed reflection and milestone verification.',
            feedbackInsights: const FeedbackInsights(
              qualityScore: 88,
              submissionQuality: 'excellent',
              specialRecognition: 'Well Planned Explorer',
              assessment: FeedbackAssessment(
                textQuality: FeedbackTextQuality(
                  score: 88,
                  wordCount: 14,
                  detailLevel: 'thorough',
                  emotion: 'excited',
                  reflectionQuality: 'reflective',
                ),
                mediaQuality: FeedbackMediaQuality(),
                goalAlignment: FeedbackGoalAlignment(),
              ),
            ),
          ),
        ],
      ),
      const ChecklistItem(
        id: 'chk-2',
        task: 'Pack compact camera kit & rain shell',
        done: false,
      ),
    ],
    timeline: BucketTimeline(
      addedDate: DateTime(2026, 1, 1),
      startDate: DateTime(2026, 2, 1),
      dueDate: DateTime(2026, 12, 20),
    ),
    metadata: const BucketMetadata(
      priority: 'high',
      status: 'in_progress',
      progress: 50,
      rating: 4.5,
      pointsEarned: 35,
      netTotalPoints: 35,
    ),
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_sampleRichBucket());
  });

  Widget wrapWidget({
    required Widget child,
    required ThemeData theme,
    Size size = const Size(390, 844),
    double textScale = 1.0,
    bool disableAnimations = false,
  }) {
    return ChangeNotifierProvider<CategoryProvider>.value(
      value: CategoryProvider(),
      child: MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }

  group('Responsive Viewports & Text Scaling (Light & Dark)', () {
    const viewports = <Size>[
      Size(320, 568),
      Size(360, 640),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
      Size(844, 390),
      Size(1024, 768),
    ];
    const scales = <double>[1.0, 1.3, 1.6];

    for (final vp in viewports) {
      for (final scale in scales) {
        testWidgets(
          'BucketCardWidget list & compact at ${vp.width.toInt()}x${vp.height.toInt()} scale $scale -> zero overflow',
          (tester) async {
            tester.view.physicalSize = vp;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
            });

            final bucket = _sampleRichBucket();
            await tester.pumpWidget(
              wrapWidget(
                theme: AppTheme.getLightTheme(),
                size: vp,
                textScale: scale,
                child: Column(
                  children: [
                    BucketCardWidget(
                      bucket: bucket,
                      isListView: true,
                      onTap: () {},
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: (vp.width - 32).clamp(160, 260),
                      height: 360,
                      child: BucketCardWidget(
                        bucket: bucket,
                        isListView: false,
                        onTap: () {},
                      ),
                    ),
                  ],
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 550));
            await tester.pump();

            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('Light / Dark Theme & Contrast Tokens', () {
    testWidgets(
      'BucketCardWidget and ChecklistFeedbackViewDialog render in both Light and Dark modes',
      (tester) async {
        final bucket = _sampleRichBucket();
        final repo = _MockRepo();
        final ai = _MockAi();
        final notif = _MockNotif();
        final streamCtrl = StreamController<List<BucketModel>>.broadcast();

        when(
          () => repo.watchUserBuckets(any()),
        ).thenAnswer((_) => streamCtrl.stream);
        when(
          () => repo.getPendingFinalisationBuckets(any()),
        ).thenAnswer((_) async => []);
        when(
          () => notif.scheduleNotificationsForBucket(any()),
        ).thenAnswer((_) async {});

        final provider = BucketProvider(
          repository: repo,
          aiService: ai,
          notificationService: notif,
        );
        await provider.loadBuckets('w-user-1');
        streamCtrl.add([bucket]);
        await tester.pump(const Duration(milliseconds: 20));

        for (final isDark in [false, true]) {
          final theme = isDark
              ? AppTheme.getDarkTheme()
              : AppTheme.getLightTheme();
          final gradient = bucket.getCardGradient(isDarkMode: isDark);
          final fg = CardColorHelper.getGradientTextColor(gradient);
          expect(
            fg.computeLuminance() != gradient.first.computeLuminance(),
            isTrue,
          );

          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<CategoryProvider>.value(
                  value: CategoryProvider(),
                ),
                ChangeNotifierProvider<BucketProvider>.value(value: provider),
              ],
              child: MaterialApp(
                theme: theme,
                home: ChecklistFeedbackViewDialog(
                  itemId: 'chk-1',
                  bucketId: bucket.id,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 550));
          await tester.pump();

          expect(find.text('Feedback'), findsOneWidget);
          expect(find.text('AI Feedback'), findsOneWidget);
          expect(find.text('Key Learnings'), findsOneWidget);
          expect(find.text('Challenges Faced'), findsOneWidget);
          expect(find.text('Special Recognition'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        provider.dispose();
        await streamCtrl.close();
      },
    );
  });

  group('Animations, Reduced Motion & Calendar Widget Lifecycle', () {
    testWidgets(
      'BucketCardWidget completes animation cleanly under normal & reduced-motion settings',
      (tester) async {
        final bucket = _sampleRichBucket();

        await tester.pumpWidget(
          wrapWidget(
            theme: AppTheme.getDarkTheme(),
            disableAnimations: false,
            child: BucketCardWidget(bucket: bucket, isListView: true),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 550));
        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrapWidget(
            theme: AppTheme.getLightTheme(),
            disableAnimations: true,
            child: BucketCardWidget(bucket: bucket, isListView: true),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'BucketCalendarWidget renders across Light/Dark themes and disposes cleanly',
      (tester) async {
        final bucket = _sampleRichBucket();
        await tester.pumpWidget(
          wrapWidget(
            theme: AppTheme.getDarkTheme(),
            size: const Size(360, 740),
            child: BucketCalendarWidget(bucket: bucket, showAsDialog: false),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FeedbackSection displays Bucket checklist assessment metadata & overdue item at 320px 1.6x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568) * 2;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final bucketEntries = [
          FeedbackEntryViewData(
            date: DateTime(2026, 6, 10, 9, 0),
            submittedAt: DateTime(2026, 6, 10, 9, 0),
            feedbackNumber: '#1',
            dayOfWeek: 'Wednesday',
            dailyTask: 'Reserve Eurail Global Pass and seat bookings',
            feedbackText:
                'Booked 1st-class pass with scenic panoramic carriage reservations.',
            keyLearnings: const ['Early reservations save 40%'],
            challengesFaced: const ['Swiss mountain leg filled up fast'],
            progress: 100,
            pointsEarned: 43,
            netPoints: 43,
            status: 'completed',
            isOnTime: true,
            submissionQuality: 'excellent',
            qualityScore: 88,
            detailLevel: 'thorough',
            aiVerified: true,
            aiFeedback: 'Great detailed reflection and milestone verification.',
            specialRecognition: 'Well Planned Explorer',
            performanceScore: 88,
            pointsBreakdown: const {'Item Score': 43},
            insightsMetadata: const {
              'Text Score': '88 (thorough)',
              'Emotion': 'excited',
              'Alignment': '90 (strong)',
            },
          ),
          FeedbackEntryViewData(
            date: DateTime(2026, 6, 15),
            dayOfWeek: 'Monday',
            dailyTask: 'Pack compact camera kit & rain shell',
            feedbackCount: 0,
            status: 'overdue',
            isOnTime: false,
            penaltyReason:
                'Target due date passed without completing checklist item (-2 pts/day overdue)',
          ),
        ];

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            wrapWidget(
              theme: theme,
              size: const Size(320, 568),
              textScale: 1.6,
              child: FeedbackSection(
                key: ValueKey(theme.brightness),
                entries: bucketEntries,
                accent: Colors.purple,
                isOwner: true,
                onAddFeedback: (_) {},
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('Q 88%'), findsOneWidget);
          expect(find.text('OVERDUE'), findsOneWidget);

          await tester.ensureVisible(
            find.text('Reserve Eurail Global Pass and seat bookings'),
          );
          await tester.tap(
            find.text('Reserve Eurail Global Pass and seat bookings'),
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Points Breakdown'), findsOneWidget);
          expect(find.text('Daily Insight Signals'), findsOneWidget);
          expect(find.text('Text Score: 88 (thorough)'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'BucketListScreen applies bottom SafeArea across locked and list scaffolds',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'user_bucket_lock_enabled': true,
          'user_secure_pin_bucket': 'hashed_pin_value',
        });

        final repo = _MockRepo();
        final ai = _MockAi();
        final notif = _MockNotif();
        final streamCtrl = StreamController<List<BucketModel>>.broadcast();
        addTearDown(streamCtrl.close);
        when(
          () => repo.watchUserBuckets(any()),
        ).thenAnswer((_) => streamCtrl.stream);
        when(
          () => repo.getPendingFinalisationBuckets(any()),
        ).thenAnswer((_) async => []);

        final bucketProvider = BucketProvider(
          repository: repo,
          aiService: ai,
          notificationService: notif,
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(
                value: SettingsProvider(),
              ),
              ChangeNotifierProvider<CategoryProvider>.value(
                value: CategoryProvider(),
              ),
              ChangeNotifierProvider<BucketProvider>.value(
                value: bucketProvider,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(390, 844),
                  padding: EdgeInsets.only(top: 24, bottom: 34),
                  disableAnimations: true,
                ),
                child: BucketListScreen(),
              ),
            ),
          ),
        );

        // Lock-checking state wraps Scaffold in bottom SafeArea(top: false)
        final checkingSafeArea = tester.widget<SafeArea>(
          find.ancestor(
            of: find.byType(Scaffold).first,
            matching: find.byType(SafeArea),
          ),
        );
        expect(checkingSafeArea.top, isFalse);
        expect(checkingSafeArea.bottom, isTrue);

        // Resolve async lock check -> Locked PinEntryScreen state also wraps Scaffold in bottom SafeArea
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Bucket List Locked'), findsNWidgets(2));
        final lockedSafeArea = tester.widget<SafeArea>(
          find
              .ancestor(
                of: find.byType(Scaffold).first,
                matching: find.byType(SafeArea),
              )
              .first,
        );
        expect(lockedSafeArea.top, isFalse);
        expect(lockedSafeArea.bottom, isTrue);

        // Simulated unlock -> Main populated BucketListScreen scaffold also uses bottom SafeArea(top: false)
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const SizedBox.shrink());
        await bucketProvider.loadBuckets('w-user-1');
        streamCtrl.add([_sampleRichBucket()]);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(
                value: SettingsProvider(),
              ),
              ChangeNotifierProvider<CategoryProvider>.value(
                value: CategoryProvider(),
              ),
              ChangeNotifierProvider<BucketProvider>.value(
                value: bucketProvider,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(390, 844),
                  padding: EdgeInsets.only(top: 24, bottom: 34),
                  disableAnimations: true,
                ),
                child: BucketListScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        final mainSafeArea = tester.widget<SafeArea>(
          find
              .ancestor(
                of: find.byType(Scaffold).first,
                matching: find.byType(SafeArea),
              )
              .first,
        );
        expect(mainSafeArea.top, isFalse);
        expect(mainSafeArea.bottom, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
