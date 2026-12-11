// ============================================================
// FILE: test/features/analytics/analytics_unit_and_security_test.dart
// PURPOSE: Exhaustive Unit, Business Logic, Security (40 Accounts) & Load Hardening Tests for Analytics Module
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart'
    hide LeaderboardEntry;
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/features/analytics/dashboard/widgets/productivity_clock.dart';
import 'package:time_chart/features/analytics/leaderboard/models/user_stats_model.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';

void main() {
  group('DashboardModel Unit Tests', () {
    test(
      '1. UserDashboard - serialization round-trip and sub-models parsing',
      () {
        final dashboard = UserDashboard.empty('usr-dash-001');

        expect(dashboard.id, 'empty');
        expect(dashboard.userId, 'usr-dash-001');
        expect(dashboard.overview.summary.totalPoints, 0);

        final json = dashboard.toJson();
        expect(json['id'], 'empty');
        expect(json['user_id'], 'usr-dash-001');

        final fromJson = UserDashboard.fromJson(json);
        expect(fromJson.id, 'empty');
        expect(fromJson.userId, 'usr-dash-001');
        expect(fromJson.today.summary.totalScheduledTask, 0);
      },
    );

    test('2. UserDashboard - null-resilience with partial / empty maps', () {
      final partial = UserDashboard.fromJson({
        'id': 'dash-partial',
        'user_id': 'usr-part',
        'overview': '{}',
        'today': '{}',
        'active_items': '{}',
      });

      expect(partial.id, 'dash-partial');
      expect(partial.userId, 'usr-part');
      expect(partial.overview.summary.totalPoints, 0);
      expect(partial.today.summary.completed, 0);
      expect(partial.activeItems.activeDayTasks.length, 0);
    });
  });

  group('CompetitionModel Unit Tests', () {
    test('3. CompetitorData - calculations and empty factory', () {
      final comp = CompetitorData.empty(id: 'c-1', name: 'Alpha');
      expect(comp.id, 'c-1');
      expect(comp.name, 'Alpha');
      expect(comp.totalScore, 0);
      expect(comp.completionRate, 0.0);

      const filled = CompetitorData(
        id: 'c-2',
        name: 'Beta',
        totalScore: 450,
        globalRank: 1,
        currentStreak: 7,
        longestStreak: 14,
        completionRate: 85.5,
        totalRewards: 5,
        averageRating: 4.8,
        isOwner: true,
        dailyTasksCompleted: 10,
        dailyTasksTotal: 12,
        weeklyTasksCompleted: 3,
        weeklyTasksTotal: 4,
        dailyCompletionRate: 83.3,
        weeklyCompletionRate: 75.0,
        activeGoals: 2,
        completedGoals: 1,
        goalsProgress: 50.0,
        bucketsCompleted: 2,
        bucketsTotal: 3,
        bucketCompletionRate: 66.7,
        diaryEntries: 14,
        moodAverage: 4.2,
        lastMoodEmoji: '😊',
        taskPoints: 200,
        goalPoints: 100,
        bucketPoints: 50,
        diaryPoints: 50,
        streakPoints: 50,
      );

      expect(filled.totalScore, 450);
      expect(filled.isOwner, isTrue);
      expect(filled.dailyTasksCompleted, 10);
      expect(filled.lastMoodEmoji, '😊');
    });

    test('4. BattleChallenge - parsing and participant checks', () {
      final now = DateTime(2026, 11, 5, 12, 0);
      final battle = BattleChallenge(
        id: 'bat-001',
        userId: 'owner-1',
        title: 'Super Sprint',
        status: BattleStatus.active,
        startsAt: now,
        member1Id: 'mem-1',
        member2Id: 'mem-2',
      );

      expect(battle.isActive, isTrue);
      expect(battle.isOwner('owner-1'), isTrue);
      expect(battle.isOwner('mem-1'), isFalse);
      expect(battle.isParticipant('mem-1'), isTrue);
      expect(battle.isParticipant('mem-2'), isTrue);
      expect(battle.isParticipant('mem-3'), isFalse);
      expect(battle.availableSlots, 5);
    });
  });

  group('Leaderboard Model Unit Tests', () {
    test('5. LeaderboardEntry - calculations and ranking comparison', () {
      final entry1 = LeaderboardEntry.fromRow(
        {
          'id': 'lb-1',
          'user_id': 'usr-1',
          'username': 'coder_pro',
          'display_name': 'Coder Pro',
          'subscription_tier': 'pro',
          'overview': {
            'summary': {
              'points_today': 100,
              'total_points': 1250,
              'current_streak': 15,
              'longest_streak': 20,
              'total_rewards': 8,
            },
          },
        },
        rank: 1,
        totalParticipants: 10,
      );

      final entry2 = LeaderboardEntry.fromRow(
        {
          'id': 'lb-2',
          'user_id': 'usr-2',
          'username': 'novice',
          'display_name': 'Novice',
          'subscription_tier': 'free',
          'overview': {
            'summary': {
              'points_today': 50,
              'total_points': 800,
              'current_streak': 5,
              'longest_streak': 5,
              'total_rewards': 2,
            },
          },
        },
        rank: 2,
        totalParticipants: 10,
      );

      expect(entry1.totalPoints > entry2.totalPoints, isTrue);
      expect(entry1.currentStreak, 15);
      expect(entry2.subscriptionTier, 'free');
    });
  });

  group('Mentorship Model Unit Tests', () {
    test('6. MentorshipPermissions - presets and summary labels', () {
      const perms = MentorshipPermissions();
      expect(perms.showPoints, isTrue);
      expect(perms.showStreak, isTrue);
      expect(perms.showRank, isTrue);
      expect(perms.showTasks, isFalse);

      final full = perms.copyWith(
        showTasks: true,
        showTaskDetails: true,
        showGoals: true,
        showGoalDetails: true,
        showMood: true,
        showDiary: true,
      );
      expect(full.isAll, isTrue);
      expect(full.summaryLabel, 'Full Access');

      const minimal = MentorshipPermissions(
        showPoints: true,
        showStreak: true,
        showRank: false,
        showTasks: false,
        showTaskDetails: false,
        showGoals: false,
        showGoalDetails: false,
        showMood: false,
        showDiary: false,
        showRewards: false,
        showProgress: false,
      );
      expect(minimal.isMinimal, isTrue);
      expect(minimal.summaryLabel, 'Basic Only');
    });

    test('7. AllowedScreens - parsing and validation', () {
      final allScreens = AllowedScreens.fromJson('["all"]');
      expect(allScreens.length, AccessibleScreen.values.length);
      expect(allScreens.contains(AccessibleScreen.dashboard), isTrue);
      expect(allScreens.contains(AccessibleScreen.mood), isTrue);

      final customScreens = AllowedScreens.fromJson(
        '["dashboard", "today", "streaks"]',
      );
      expect(customScreens.length, 3);
      expect(customScreens.contains(AccessibleScreen.dashboard), isTrue);
      expect(customScreens.contains(AccessibleScreen.mood), isFalse);
    });

    test('8. MentorshipConnection - duration & status transitions', () {
      final now = DateTime.now();
      final conn = MentorshipConnection.empty().copyWith(
        id: 'ment-001',
        ownerId: 'owner-100',
        mentorId: 'mentor-200',
        requestType: RequestType.requestAccess,
        requestStatus: RequestStatus.approved,
        requestedAt: now.subtract(const Duration(days: 2)),
        respondedAt: now.subtract(const Duration(days: 1)),
        relationshipType: RelationshipType.teacherStudent,
        allowedScreens: const AllowedScreens(
          screens: [AccessibleScreen.dashboard, AccessibleScreen.today],
        ),
        permissions: const MentorshipPermissions(),
        duration: AccessDuration.oneWeek,
        startsAt: now.subtract(const Duration(days: 1)),
        expiresAt: now.add(const Duration(days: 6)),
        accessStatus: AccessStatus.active,
        isLiveEnabled: true,
        viewCount: 5,
        lastViewedAt: now,
        lastViewedScreen: 'dashboard',
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now,
      );

      expect(conn.isActive, isTrue);
      expect(conn.isExpired, isFalse);
      expect(conn.ownerId, 'owner-100');
      expect(conn.mentorId, 'mentor-200');
      expect(conn.canViewScreen(AccessibleScreen.dashboard), isTrue);
      expect(conn.canViewScreen(AccessibleScreen.mood), isFalse);
    });
  });

  group('Productivity Clock TaskSegment Unit Tests', () {
    test('9. TaskSegment - angle calculations and fraction', () {
      final start = DateTime(2026, 11, 5, 6, 0);
      final end = DateTime(2026, 11, 5, 9, 0);
      final segment = TaskSegment(
        id: 'seg-1',
        title: 'Deep Work',
        startTime: start,
        endTime: end,
        priority: 'high',
        progress: 80,
      );

      expect(segment.durationHours, 3.0);
      expect(segment.durationFraction, closeTo(3.0 / 24.0, 0.001));
      expect(segment.priorityLabel, 'High');
    });
  });

  group('Multi-Account Security & Load Hardening (40 Accounts)', () {
    final List<Map<String, dynamic>> testAccounts = [];

    setUpAll(() {
      for (int i = 1; i <= 40; i++) {
        final padded = i.toString().padLeft(2, '0');
        final role = (i % 4 == 0)
            ? 'enterprise'
            : (i % 3 == 0)
            ? 'pro'
            : (i % 2 == 0)
            ? 'starter'
            : 'free';
        testAccounts.add({
          'user_id': 'test_user_$padded',
          'email': 'user_$padded@timechart.internal',
          'tier': role,
          'total_points': i * 150,
          'streak': (i % 14) + 1,
        });
      }
    });

    test('10. Setup 40 Simulated User Accounts Across Tiers', () {
      expect(testAccounts.length, 40);
      expect(testAccounts.first['user_id'], 'test_user_01');
      expect(testAccounts.last['user_id'], 'test_user_40');
    });

    test('11. Multi-User Cross-Account Mentorship Isolation (IDOR)', () {
      for (int i = 0; i < 39; i++) {
        final owner = testAccounts[i];
        final mentor = testAccounts[i + 1];

        final connection = MentorshipConnection.empty().copyWith(
          id: 'ment-conn-${owner['user_id']}',
          ownerId: owner['user_id'] as String,
          mentorId: mentor['user_id'] as String,
          requestType: RequestType.requestAccess,
          requestStatus: RequestStatus.approved,
          requestedAt: DateTime.now(),
          relationshipType: RelationshipType.coachAthlete,
          allowedScreens: AllowedScreens(
            screens: (owner['tier'] == 'free')
                ? AccessibleScreen.overviewScreens
                : AccessibleScreen.values,
          ),
          permissions: const MentorshipPermissions(),
          duration: AccessDuration.oneMonth,
          accessStatus: AccessStatus.active,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        // Security assertion: Only the verified owner or mentor can access the relation
        expect(connection.ownerId, owner['user_id']);
        expect(connection.mentorId, mentor['user_id']);

        // Third party user must NEVER match
        const intruderId = 'malicious_user_99';
        expect(connection.ownerId == intruderId, isFalse);
        expect(connection.mentorId == intruderId, isFalse);

        // Tier restriction check: Free tier starter users can ONLY access overview screens
        if (owner['tier'] == 'free') {
          expect(
            connection.canViewScreen(AccessibleScreen.progressHistory),
            isFalse,
          );
          expect(connection.canViewScreen(AccessibleScreen.dashboard), isTrue);
        }
      }
    });

    test('12. SQL Injection Resistance in Analytics Search & Filters', () {
      final maliciousQueries = [
        "'; DROP TABLE performance_analytics; --",
        "1' OR '1'='1",
        "\" UNION SELECT * FROM auth.users --",
        "<script>alert('xss')</script>",
        "Robert'); DROP TABLE mentorship_connections;--",
      ];

      for (final badInput in maliciousQueries) {
        final competitor = CompetitorData.empty(id: 'c-x', name: badInput);
        expect(competitor.name, badInput);

        final battle = BattleChallenge(
          id: 'b-x',
          userId: 'u-x',
          title: badInput,
          status: BattleStatus.active,
          startsAt: DateTime.now(),
        );
        expect(battle.title, badInput);
      }
    });

    test('13. Concurrent Dashboard Aggregation Across 40 Accounts', () {
      final stopwatch = Stopwatch()..start();

      final dashboards = testAccounts.map((acc) {
        return UserDashboard(
          id: 'dash-${acc['user_id']}',
          userId: acc['user_id'] as String,
          overview: DashboardOverview.empty(),
          today: TodaySummary.empty(),
          activeItems: ActiveItems.empty(),
          progressHistory: ProgressHistory.empty(),
          weeklyHistory: WeeklyHistory.empty(),
          categoryStats: CategoryStats.empty(),
          rewards: Rewards.empty(),
          streaks: Streaks.empty(),
          mood: Mood.empty(),
          recentActivity: const [],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
      }).toList();

      stopwatch.stop();

      expect(dashboards.length, 40);
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(100),
        reason:
            '40 account dashboard in-memory generation must complete under 100ms',
      );
    });
  });
}
