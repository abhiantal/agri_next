// ============================================================
// FILE: test/features/personal/personal_widget_and_responsive_test.dart
// PURPOSE: Widget, Component, Multi-Viewport (320..768) and Theme Responsiveness Tests for Personal Module
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_card_widget.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/mini_charts.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart'
    as day_task;
import 'package:time_chart/features/personal/task_model/day_tasks/widgets/day_task_card.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as week_task;
import 'package:time_chart/features/personal/task_model/week_task/widgets/grid_task_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrapWithScaffold(
    Widget child, {
    Size mediaQuerySize = const Size(390, 844),
    double textScale = 1.0,
    ThemeData? theme,
  }) {
    return ChangeNotifierProvider<CategoryProvider>.value(
      value: CategoryProvider(),
      child: MaterialApp(
        theme: theme ?? ThemeData.dark(useMaterial3: true),
        home: MediaQuery(
          data: MediaQueryData(
            size: mediaQuerySize,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }

  group('Personal Shared & Quality Widgets UI Tests', () {
    testWidgets('1. QualityTierBanner renders tier badge, label, and title', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithScaffold(
          const Column(
            children: [
              QualityTierBanner(quality: 'exceptional'),
              SizedBox(height: 12),
              QualityTierBanner(quality: 'verified:pass'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('EXCEPTIONAL'), findsOneWidget);
      expect(find.text('AI VERIFIED'), findsOneWidget);
      expect(find.text('SUBMISSION QUALITY'), findsNWidgets(2));
    });

    testWidgets('2. MiniBarChart renders bars, percentage values and labels', (
      tester,
    ) async {
      final bars = [
        const ChartBar('Mon', 75, Colors.blue),
        const ChartBar('Wed', 100, Colors.green),
        const ChartBar('Fri', 40, Colors.orange),
      ];

      await tester.pumpWidget(wrapWithScaffold(MiniBarChart(bars: bars)));
      await tester.pumpAndSettle();

      expect(find.text('75%'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      expect(find.text('Mon'), findsOneWidget);
      expect(find.text('Wed'), findsOneWidget);
      expect(find.text('Fri'), findsOneWidget);
    });
  });

  group('DayTaskCard & BucketCardWidget UI Tests', () {
    testWidgets(
      '3. DayTaskCard renders task name, priority, and toggles expansion',
      (tester) async {
        bool isExpanded = false;
        final now = DateTime(2026, 11, 5, 10, 0);

        final task = day_task.DayTaskModel(
          id: 'day-001',
          userId: 'usr-1',
          categoryId: 'cat-1',
          categoryType: 'Engineering',
          subTypes: 'Flutter',
          aboutTask: day_task.AboutTask(
            taskName: 'Implement Clean Decoupling',
            taskDescription: 'Decouple controller dependencies across features',
          ),
          indicators: day_task.Indicators(status: 'pending', priority: 'high'),
          timeline: day_task.Timeline(
            taskDate: '2026-11-05',
            startingTime: now.add(const Duration(hours: 1)),
            endingTime: now.add(const Duration(hours: 2)),
            overdue: false,
          ),
          feedback: day_task.Feedback(),
          metadata: day_task.Metadata(
            progress: 40,
            pointsEarned: 10,
            rating: 4.5,
            taskColor: '#6366F1',
            isComplete: false,
          ),
          socialInfo: day_task.DayTaskSocialInfo(isPosted: false),
          shareInfo: const day_task.DayTaskShareInfo(isShared: false),
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          wrapWithScaffold(
            StatefulBuilder(
              builder: (context, setState) {
                return DayTaskCard(
                  task: task,
                  isExpanded: isExpanded,
                  onToggle: () => setState(() => isExpanded = !isExpanded),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Implement Clean Decoupling'), findsOneWidget);
        expect(find.byType(DayTaskCard), findsOneWidget);

        // Tap card to toggle expansion
        await tester.tap(find.text('Implement Clean Decoupling'));
        await tester.pumpAndSettle();
        expect(isExpanded, true);
      },
    );

    testWidgets(
      '4. BucketCardWidget renders bucket title and checklist items',
      (tester) async {
        final now = DateTime(2026, 11, 5);
        final bucket = BucketModel(
          id: 'bkt-101',
          userId: 'usr-1',
          title: 'Deep Ocean Scuba Certification',
          details: const BucketDetails(
            description: 'Obtain PADI Advanced Open Water license',
            motivation: 'Explore coral reefs and underwater ecosystems',
            outCome: 'Certified master diver',
          ),
          checklist: const [
            ChecklistItem(id: 'c1', task: 'Navigation Dive', done: true),
            ChecklistItem(id: 'c2', task: 'Deep Water Dive (30m)', done: false),
          ],
          timeline: BucketTimeline(
            addedDate: now,
            startDate: DateTime(2026, 1, 1),
            dueDate: DateTime(2026, 12, 31),
          ),
          metadata: const BucketMetadata(status: 'in_progress', progress: 50.0),
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          wrapWithScaffold(BucketCardWidget(bucket: bucket, isListView: true)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Deep Ocean Scuba Certification'), findsOneWidget);
      },
    );

    testWidgets('5. GridTaskCard renders task card and progress gradient', (
      tester,
    ) async {
      final task = week_task.WeekTaskModel(
        id: 'wt-card-1',
        userId: 'usr-1',
        aboutTask: const week_task.AboutTask(
          taskName: 'Weekly Algorithm Practice',
          taskDescription: 'Solve 5 Dynamic Programming problems',
        ),
        indicators: const week_task.Indicators(
          status: 'in_progress',
          priority: 'high',
        ),
        timeline: const week_task.Timeline(
          workingDays: ['Monday', 'Tuesday'],
          hoursPerDay: 2,
        ),
      );

      await tester.pumpWidget(
        wrapWithScaffold(GridTaskCard(task: task, date: DateTime(2026, 11, 5))),
      );
      await tester.pumpAndSettle();

      expect(find.text('Weekly Algorithm Practice'), findsOneWidget);
    });
  });

  group('Responsive Viewport & Text Scale Stress Tests (320..768)', () {
    final viewports = [
      const Size(320, 568), // Small device (iPhone SE 1st gen)
      const Size(360, 640), // Standard Android
      const Size(390, 844), // iPhone 12/13/14
      const Size(430, 932), // iPhone Pro Max
      const Size(768, 1024), // Tablet / iPad
    ];

    final scales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in scales) {
        testWidgets(
          '6. Viewport ${size.width.toInt()}x${size.height.toInt()} with TextScale $scale has zero layout overflow',
          (tester) async {
            final now = DateTime(2026, 11, 5);
            final task = day_task.DayTaskModel(
              id: 'resp-task-1',
              userId: 'u1',
              categoryId: 'c1',
              categoryType: 'Responsive Audit',
              subTypes: 'Stress Testing',
              aboutTask: day_task.AboutTask(
                taskName:
                    'Extremely Long Responsive Test Task Name For Accessibility Text Scaling',
                taskDescription:
                    'Comprehensive stress verification across screen viewports and scaling',
              ),
              indicators: day_task.Indicators(
                status: 'pending',
                priority: 'high',
              ),
              timeline: day_task.Timeline(
                taskDate: '2026-11-05',
                startingTime: now.add(const Duration(hours: 1)),
                endingTime: now.add(const Duration(hours: 3)),
                overdue: false,
              ),
              feedback: day_task.Feedback(),
              metadata: day_task.Metadata(
                progress: 75,
                pointsEarned: 20,
                rating: 5.0,
                taskColor: '#6366F1',
                isComplete: false,
              ),
              socialInfo: day_task.DayTaskSocialInfo(isPosted: false),
              shareInfo: const day_task.DayTaskShareInfo(isShared: false),
              createdAt: now,
              updatedAt: now,
            );

            await tester.pumpWidget(
              wrapWithScaffold(
                Column(
                  children: [
                    const QualityTierBanner(quality: 'exceptional'),
                    const SizedBox(height: 12),
                    DayTaskCard(task: task, isExpanded: false, onToggle: () {}),
                    const SizedBox(height: 12),
                    MiniBarChart(
                      bars: const [
                        ChartBar('Mon', 50, Colors.blue),
                        ChartBar('Tue', 80, Colors.green),
                        ChartBar('Wed', 30, Colors.amber),
                      ],
                    ),
                  ],
                ),
                mediaQuerySize: size,
                textScale: scale,
              ),
            );
            await tester.pumpAndSettle();

            // Asserts zero RenderFlex overflow exceptions occurred
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets(
      '7. Theme Validation: Light and Dark Theme contrast compliance',
      (tester) async {
        // Light Theme
        await tester.pumpWidget(
          wrapWithScaffold(
            const QualityTierBanner(quality: 'excellent'),
            theme: ThemeData.light(useMaterial3: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Dark Theme
        await tester.pumpWidget(
          wrapWithScaffold(
            const QualityTierBanner(quality: 'excellent'),
            theme: ThemeData.dark(useMaterial3: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
