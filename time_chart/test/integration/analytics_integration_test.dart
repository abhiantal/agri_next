import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/analytics/competition/providers/competition_provider.dart';
import 'package:time_chart/features/analytics/dashboard/providers/user_dashboard_provider.dart';
import 'package:time_chart/features/analytics/dashboard/screens/category_stats_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/mood_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/recent_activity_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/rewards_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/streaks_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/weekly_history_detail_screen.dart';
import 'package:time_chart/features/analytics/leaderboard/providers/user_stats_provider.dart';
import 'package:time_chart/features/analytics/mentoring/providers/mentorship_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall methodCall) async => ['none'],
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Analytics Providers & Screen Lifecycle Offline Integration', () {
    test(
      'Providers initialize/reset/dispose cleanly without Supabase/PowerSync network errors',
      () async {
        final dash = UserDashboardProvider();
        final battle = BattleChallengeProvider();
        final leaderboard = LeaderboardProvider();
        final mentorship = MentorshipProvider();

        expect(dash.hasData, isFalse);
        expect(battle.battles, isEmpty);
        expect(leaderboard.leaderboard, isEmpty);
        expect(mentorship.myMentors, isEmpty);

        // Verify empty/null guards and clean reset/dispose lifecycle
        await mentorship.initialize(null);
        await Future<void>.delayed(const Duration(milliseconds: 25));

        dash.reset();
        battle.reset();
        leaderboard.reset();
        mentorship.clear();

        dash.dispose();
        battle.dispose();
        leaderboard.dispose();
        mentorship.dispose();
      },
    );

    testWidgets(
      'All 6 dashboard detail screens with init animation timers mount & dispose immediately with zero pending timer exceptions',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.reset());

        final screens = <Widget>[
          const RewardsDetailScreen(),
          const MoodDetailScreen(),
          const StreaksDetailScreen(),
          const CategoryStatsDetailScreen(),
          const WeeklyHistoryDetailScreen(),
          const RecentActivityDetailScreen(),
        ];

        for (final screen in screens) {
          final dashProvider = UserDashboardProvider();
          await tester.pumpWidget(
            ChangeNotifierProvider<UserDashboardProvider>.value(
              value: dashProvider,
              child: MaterialApp(
                theme: AppTheme.getDarkTheme(),
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(412, 915),
                    disableAnimations: true,
                  ),
                  child: screen,
                ),
              ),
            ),
          );

          // Dispose IMMEDIATELY before 150ms/300ms stagger timers fire, proving cancel in dispose()
          await tester.pump(const Duration(milliseconds: 20));
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 1));
          dashProvider.dispose();
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
