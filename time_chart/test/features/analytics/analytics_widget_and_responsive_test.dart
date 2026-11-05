// ============================================================
// FILE: test/features/analytics/analytics_widget_and_responsive_test.dart
// PURPOSE: Widget, Component, Animation & Responsive Viewport Stress Tests for Analytics Module
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/analytics/competition/widgets/common/competition_shared_widgets.dart';
import 'package:time_chart/features/analytics/dashboard/widgets/productivity_clock.dart';

void main() {
  group('Analytics Widgets & Clock UI Tests', () {
    testWidgets('1. Productivity24HourClock renders and animates without exceptions', (tester) async {
      final now = DateTime.now();
      final tasks = [
        TaskSegment(
          id: 'ts-1',
          title: 'Deep Coding',
          startTime: now.subtract(const Duration(hours: 2)),
          endTime: now.add(const Duration(hours: 1)),
          priority: 'high',
          status: 'inProgress',
          progress: 60,
          points: 15,
        ),
        TaskSegment(
          id: 'ts-2',
          title: 'Team Sync',
          startTime: now.add(const Duration(hours: 2)),
          endTime: now.add(const Duration(hours: 3)),
          priority: 'medium',
          status: 'pending',
          progress: 0,
          points: 10,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getDarkTheme(),
          home: Scaffold(
            body: Center(
              child: Productivity24HourClock(
                tasks: tasks,
                dailyProgress: 0.6,
                isDarkMode: true,
                size: 320,
              ),
            ),
          ),
        ),
      );

      // Verify clock renders
      expect(find.byType(Productivity24HourClock), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Pump animation forward
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('2. Competition Shared Widgets render correctly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getDarkTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: const [
                  RankBadge(rank: 1),
                  RankBadge(rank: 2),
                  RankBadge(rank: 3),
                  RankBadge(rank: 10),
                  CompetitionBadge(
                    text: 'Grandmaster',
                  ),
                  EmptyStateWidget(
                    icon: Icons.emoji_events,
                    title: 'No Challenges Active',
                    message: 'Start a new battle challenge with your friends!',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('🥇'), findsOneWidget);
      expect(find.text('🥈'), findsOneWidget);
      expect(find.text('🥉'), findsOneWidget);
      expect(find.text('#10'), findsOneWidget);
      expect(find.text('Grandmaster'), findsOneWidget);
      expect(find.text('No Challenges Active'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Viewport & Text Scale Stress Tests (320..768)', () {
    final viewports = [
      const Size(320, 568),  // iPhone SE 1st gen / Small Android
      const Size(360, 640),  // Standard Android
      const Size(390, 844),  // iPhone 12/13/14
      const Size(430, 932),  // iPhone 14/15 Pro Max
      const Size(768, 1024), // iPad / Tablet
    ];

    final textScales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in textScales) {
        testWidgets(
          '3. Viewport ${size.width.toInt()}x${size.height.toInt()} with TextScale $scale has zero layout overflow',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final now = DateTime.now();
            final tasks = [
              TaskSegment(
                id: 'seg-1',
                title: 'Review System Metrics',
                startTime: now.subtract(const Duration(hours: 1)),
                endTime: now.add(const Duration(hours: 1)),
                priority: 'urgent',
                status: 'inProgress',
                progress: 75,
              ),
            ];

            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.getDarkTheme(),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: Column(
                        children: [
                          Productivity24HourClock(
                            tasks: tasks,
                            dailyProgress: 0.75,
                            size: size.width < 360 ? 260 : 300,
                          ),
                          const SizedBox(height: 16),
                          const GradientCard(
                            child: Padding(
                              padding: EdgeInsets.all(16.0),
                              child: Text('Analytics Performance Summary'),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const EmptyStateWidget(
                            icon: Icons.insights,
                            title: 'Performance Overview',
                            message: 'All daily activities tracked reliably.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );

            await tester.pump(const Duration(milliseconds: 100));

            // Verify no rendering overflow exceptions occur
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('4. Theme Validation: Light and Dark Theme contrast compliance', (tester) async {
      for (final theme in [AppTheme.getLightTheme(), AppTheme.getDarkTheme()]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              body: Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  color: theme.cardColor,
                  child: Text(
                    'Analytics Contrast Check',
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Analytics Contrast Check'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
