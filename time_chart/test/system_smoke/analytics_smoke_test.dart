import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart'
    hide LeaderboardEntry;
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/features/analytics/dashboard/providers/user_dashboard_provider.dart';
import 'package:time_chart/features/analytics/dashboard/screens/rewards_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/services/performance_report_service.dart';
import 'package:time_chart/features/analytics/leaderboard/models/user_stats_model.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';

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

  group('Analytics Module System Smoke Tests', () {
    test(
      'Core dashboard, competition, leaderboard & mentoring models instantiate & serialize offline',
      () {
        final dash = UserDashboard.empty('smoke-user');
        expect(UserDashboard.fromJson(dash.toJson()).userId, 'smoke-user');

        final battle = BattleChallenge.fromJson({
          'id': 'smoke-b1',
          'user_id': 'smoke-user',
          'title': 'Smoke Sprint',
          'status': 'active',
          'starts_at': DateTime.utc(2026, 11, 26).toIso8601String(),
        });
        expect(battle.isActive, isTrue);

        final lb = LeaderboardEntry.fromRow(
          {
            'id': 'pa-1',
            'user_id': 'smoke-user',
            'overview': {
              'summary': {'total_points': 100},
            },
          },
          rank: 1,
          totalParticipants: 5,
        );
        expect(lb.rankLabel, '🥇');

        final conn = MentorshipConnection.empty().copyWith(
          allowedScreens: AllowedScreens.fromJson(
            jsonEncode(['dashboard', 'today']),
          ),
        );
        expect(conn.allowedScreens.length, 2);
      },
    );

    test(
      'PerformanceReportService PDF generation completes offline via fallback Helvetica fonts',
      () async {
        final dash = UserDashboard.empty('pdf-smoke-user');
        final Uint8List pdfBytes = await PerformanceReportService.generate(
          dashboard: dash,
          userName: 'Smoke Auditor',
          userEmail: 'smoke@timechart.app',
          generateAiAnalysis: false,
          singlePageName: 'Executive Summary',
        );
        expect(pdfBytes, isNotEmpty);
        // PDF magic bytes %PDF
        expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
      },
    );

    testWidgets(
      'Smoke UI mounts core dashboard detail screen cleanly under dark theme',
      (tester) async {
        final dash = UserDashboardProvider();
        addTearDown(dash.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<UserDashboardProvider>.value(
            value: dash,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(412, 915),
                  disableAnimations: true,
                ),
                child: RewardsDetailScreen(),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(RewardsDetailScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
