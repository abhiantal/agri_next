import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/analytics/analytics_sidebar_header.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart';
import 'package:time_chart/features/analytics/competition/widgets/common/competition_shared_widgets.dart';
import 'package:time_chart/features/analytics/competition/widgets/screen_specific/competition_charts.dart';
import 'package:time_chart/features/analytics/dashboard/widgets/productivity_clock.dart';
import 'package:time_chart/features/analytics/dashboard/widgets/today_active_shared_widgets.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';
import 'package:time_chart/features/analytics/mentoring/widgets/mentoring_common_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Analytics Responsive, Theme & Reduced-Motion Tests', () {
    const viewports = <Size>[
      Size(320, 640),
      Size(360, 740),
      Size(412, 915),
      Size(768, 1024),
      Size(640, 360),
    ];
    const scales = <double>[1.0, 1.3, 1.6];

    testWidgets(
      'Charts, clock, badges, and animated headers render across 320-768px, 1.0-1.6x text scale & light/dark themes under disableAnimations without overflow or leaks',
      (tester) async {
        final now = DateTime.now();
        final clockTasks = [
          TaskSegment(
            id: 't-1',
            title: 'Focused Deep Work Session',
            startTime: now.subtract(const Duration(hours: 2)),
            endTime: now.add(const Duration(hours: 1)),
            priority: 'high',
            status: 'inProgress',
            progress: 70,
            points: 40,
          ),
        ];

        for (final size in viewports) {
          for (final scale in scales) {
            for (final isDark in [false, true]) {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1.0;

              await tester.pumpWidget(
                MaterialApp(
                  theme: AppTheme.getLightTheme(),
                  darkTheme: AppTheme.getDarkTheme(),
                  themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: true,
                    ),
                    child: Scaffold(
                      body: SingleChildScrollView(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SolarSystem3DHeader(
                              isDark: isDark,
                              width: size.width < 280 ? size.width : 240,
                              height: 160,
                            ),
                            Productivity24HourClock(
                              tasks: clockTasks,
                              dailyProgress: 0.7,
                              isDarkMode: isDark,
                              size: size.width < 340 ? 220 : 280,
                            ),
                            const TAProgressRow(
                              progress: 75,
                              color: Colors.teal,
                              isDark: true,
                              label: 'Long Responsive Task Progress Bar Label',
                            ),
                            const Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                TAOverdueBadge(),
                                TAPriorityBadge(priority: 'high'),
                                RankBadge(rank: 1),
                                CompetitionBadge(text: 'Legend'),
                                LiveStatusBadge(isLive: true),
                                StatusDot(
                                  status: AccessStatus.active,
                                  animate: true,
                                ),
                              ],
                            ),
                            ProgressGauge(
                              value: 82,
                              label: 'Completion',
                              color: Colors.purple,
                              size: 72,
                            ),
                            StackedBarChart(
                              height: 120,
                              data: [
                                StackedBarData(
                                  label: 'Empty',
                                  values: const [0, 0],
                                  colors: const [Colors.blue, Colors.orange],
                                ),
                                StackedBarData(
                                  label: 'Active',
                                  values: const [40, 60],
                                  colors: const [Colors.blue, Colors.orange],
                                ),
                              ],
                            ),
                            PieDistributionChart(
                              size: 160,
                              data: [
                                ChartDataPoint(
                                  label: '',
                                  value: 0,
                                  color: Colors.indigo,
                                ),
                                ChartDataPoint(
                                  label: 'Study',
                                  value: 50,
                                  color: Colors.teal,
                                ),
                              ],
                            ),
                            MentoringLoadingState.list(count: 2),
                            MentoringEmptyState.noResults(searchQuery: 'alex'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );

              await tester.pump();
              expect(tester.takeException(), isNull);
            }
          }
        }

        // Unmount cleanly and advance frames to confirm zero ticker/timer assertions
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        addTearDown(() => tester.view.reset());
      },
    );

    testWidgets(
      'RTL layout renders mentoring & dashboard shared cards cleanly without assertion',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.reset());

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 740),
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: Column(
                    children: [
                      TAHeroStrip(
                        children: [
                          TAHeroStat(value: '12', label: 'Tasks', icon: '✅'),
                          TAHeroStat(value: '90%', label: 'Done', icon: '🎯'),
                        ],
                      ),
                      MentoringEmptyState(type: MentoringEmptyType.noRequests),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
