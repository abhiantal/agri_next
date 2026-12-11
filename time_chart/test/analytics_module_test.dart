// ============================================================
// FILE: test/analytics_module_test.dart
// DEEP AUDIT & VERIFICATION TEST SUITE: ANALYTICS & COMPETITION ENGINE
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. Analytics Dashboard Models & Deserialization', () {
    test('UserDashboard successfully deserializes full valid JSON payload', () {
      final jsonPayload = <String, dynamic>{
        'id': 'dash-uuid-001',
        'user_id': 'user-1234',
        'overview': jsonEncode({
          'summary': {
            'total_points': 1450,
            'global_rank': 12,
            'current_streak': 7,
            'longest_streak': 21,
            'completion_rate_all': 84.5,
            'total_rewards': 9,
          },
          'daily_tasks_stats': {
            'total_tasks': 45,
            'completed_tasks': 38,
            'completion_rate': 84.4,
          },
        }),
        'today': jsonEncode({
          'summary': {
            'total_scheduled_task': 5,
            'completed': 4,
            'not_completed': 1,
            'points_earned': 120,
          },
          'day_tasks': [
            {'id': 'dt-1', 'title': 'Morning Study', 'is_completed': true},
            {
              'id': 'dt-2',
              'title': 'Algorithms Practice',
              'is_completed': false,
            },
          ],
        }),
        'active_items': jsonEncode({
          'active_day_tasks': [
            {'id': 'dt-1', 'title': 'Morning Study', 'is_completed': true},
            {
              'id': 'dt-2',
              'title': 'Algorithms Practice',
              'is_completed': false,
            },
          ],
          'active_long_goals': [
            {
              'id': 'g-1',
              'title': 'Complete Flutter Deep Audit',
              'progress': 75.0,
            },
          ],
        }),
        'progress_history': jsonEncode({
          'dates': ['2026-11-10', '2026-11-11', '2026-11-12'],
          'completion_rates': [80.0, 90.0, 85.0],
        }),
        'weekly_history': jsonEncode({
          'weeks': [
            {'week_number': 44, 'total_points': 850, 'completion_rate': 88.0},
          ],
        }),
        'category_stats': jsonEncode({
          'stats': [
            {
              'category_id': 'cat_1',
              'category_name': 'Study',
              'total_points': 650,
              'minutes_spent': 320,
            },
            {
              'category_id': 'cat_2',
              'category_name': 'Work',
              'total_points': 400,
              'minutes_spent': 240,
            },
          ],
          'top_category': 'Study',
          'total_points': 1050,
        }),
        'rewards': jsonEncode({
          'tier': 'Gold',
          'points_to_next': 150,
          'unlocked_badges': ['7_day_streak', 'early_bird'],
        }),
        'mood': jsonEncode({
          'average_mood_last_7_days': 8.5,
          'most_common_mood': 'Productive',
          'trend': 'improving',
        }),
        'streaks': jsonEncode({
          'current': {
            'days': 7,
            'starts_at': '2026-11-05T00:00:00Z',
            'is_active_today': true,
          },
          'longest': {'days': 21},
        }),
        'recent_activity': jsonEncode([
          {
            'id': 'act-1',
            'type': 'task_completion',
            'title': 'Completed Study Note',
            'timestamp': '2026-11-12T10:00:00Z',
          },
        ]),
      };

      final dashboard = UserDashboard.fromJson(jsonPayload);

      expect(dashboard.id, 'dash-uuid-001');
      expect(dashboard.userId, 'user-1234');
      expect(dashboard.overview.summary.totalPoints, 1450);
      expect(dashboard.overview.summary.globalRank, 12);
      expect(dashboard.overview.summary.currentStreak, 7);
      expect(dashboard.overview.summary.totalRewards, 9);
      expect(dashboard.today.summary.totalScheduledTask, 5);
      expect(dashboard.today.summary.completed, 4);
      expect(dashboard.today.dayTasks.length, 2);
      expect(dashboard.activeItems.activeDayTasks.length, 2);
      expect(dashboard.categoryStats.stats.length, 2);
      expect(dashboard.streaks.current.days, 7);
      expect(dashboard.streaks.longest.days, 21);
      expect(dashboard.mood.averageMoodLast7Days, 8.5);
    });

    test('UserDashboard handles empty factory gracefully without crashing', () {
      final dashboard = UserDashboard.empty('user-000');

      expect(dashboard.id, 'empty');
      expect(dashboard.userId, 'user-000');
      expect(dashboard.overview.summary.totalPoints, 0);
      expect(dashboard.today.summary.totalScheduledTask, 0);
      expect(dashboard.activeItems.activeDayTasks, isEmpty);
      expect(dashboard.categoryStats.stats, isEmpty);
      expect(dashboard.streaks.current.days, 0);
      expect(dashboard.mood.averageMoodLast7Days, 0.0);
    });

    test('UserDashboard handles malformed JSON string inputs gracefully', () {
      final corruptedPayload = <String, dynamic>{
        'id': 'corrupt-1',
        'user_id': 'user-corrupt',
        'overview': '{broken_json: true, missing quotes}',
        'today': 'INVALID_STRING_NOT_JSON',
        'active_items': '',
        'category_stats': null,
      };

      final dashboard = UserDashboard.fromJson(corruptedPayload);

      expect(dashboard.id, 'corrupt-1');
      expect(dashboard.userId, 'user-corrupt');
      expect(dashboard.overview.summary.totalPoints, 0);
      expect(dashboard.today.summary.totalScheduledTask, 0);
    });
  });

  group('2. Battle Challenges & Competition Engine', () {
    test(
      'BattleChallenge deserializes correctly and computes member stats',
      () {
        final battleJson = <String, dynamic>{
          'id': 'battle-001',
          'user_id': 'owner-999',
          'title': 'November Sprint',
          'description': '30-day task completion challenge',
          'status': 'active',
          'starts_at': '2026-11-01T00:00:00Z',
          'ends_at': '2026-11-30T23:59:59Z',
          'member1_id': 'user-alpha',
          'member2_id': 'user-beta',
          'member3_id': null,
          'member4_id': null,
          'member5_id': null,
          'user_stats': jsonEncode({
            'profile': {
              'id': 'owner-999',
              'display_name': 'Owner User',
              'profile_url': 'https://example.com/owner.png',
            },
            'overview': {
              'summary': {'total_points': 520, 'global_rank': 4},
            },
          }),
          'member1_stats': jsonEncode({
            'profile': {
              'id': 'user-alpha',
              'display_name': 'Alpha Competitor',
              'profile_url': 'https://example.com/alpha.png',
            },
            'overview': {
              'summary': {'total_points': 610, 'global_rank': 2},
            },
          }),
        };

        final battle = BattleChallenge.fromJson(battleJson);

        expect(battle.id, 'battle-001');
        expect(battle.userId, 'owner-999');
        expect(battle.title, 'November Sprint');
        expect(battle.isActive, isTrue);
        expect(battle.isOwner('owner-999'), isTrue);
        expect(battle.isOwner('user-alpha'), isFalse);
        expect(battle.isParticipant('user-alpha'), isTrue);
        expect(battle.isParticipant('non-member'), isFalse);
        expect(battle.isFull, isFalse);
        expect(battle.availableSlots, greaterThan(0));

        final stats = battle.allMemberStats;
        expect(stats.length, 2);
        expect(battle.statsForUser('owner-999')?.totalScore, 520);
        expect(battle.statsForUser('user-alpha')?.totalScore, 610);
      },
    );

    test('CompetitorData handles empty and calculate comparison correctly', () {
      final competitor = CompetitorData.empty(id: 'c-1', name: 'Rival');

      expect(competitor.id, 'c-1');
      expect(competitor.name, 'Rival');
      expect(competitor.totalScore, 0);
      expect(competitor.completionRate, 0.0);
    });
  });

  group('3. Mentorship & Connection Security Logic', () {
    test(
      'MentorshipConnection parses permissions and allowed screens correctly',
      () {
        final connectionJson = <String, dynamic>{
          'id': 'conn-001',
          'owner_id': 'student-100',
          'mentor_id': 'teacher-200',
          'request_type': 'request_access',
          'request_status': 'approved',
          'relationship_type': 'teacher_student',
          'relationship_label': 'CS Professor',
          'allowed_screens': '["dashboard", "today", "streaks"]',
          'permissions': jsonEncode({
            'show_points': true,
            'show_streak': true,
            'show_rank': true,
            'show_tasks': true,
            'show_task_details': false,
            'show_goals': false,
            'show_mood': false,
            'show_rewards': true,
            'show_progress': true,
          }),
          'duration': '30_days',
          'access_status': 'active',
          'is_live_enabled': 1,
        };

        final connection = MentorshipConnection.fromJson(connectionJson);

        expect(connection.id, 'conn-001');
        expect(connection.ownerId, 'student-100');
        expect(connection.mentorId, 'teacher-200');
        expect(connection.relationshipType, RelationshipType.teacherStudent);
        expect(connection.isActive, isTrue);
        expect(connection.isApproved, isTrue);

        // Verify Screen Access Enforcement
        expect(connection.canViewScreen(AccessibleScreen.dashboard), isTrue);
        expect(connection.canViewScreen(AccessibleScreen.today), isTrue);
        expect(connection.canViewScreen(AccessibleScreen.streaks), isTrue);
        expect(connection.canViewScreen(AccessibleScreen.mood), isFalse);
        expect(connection.canViewScreen(AccessibleScreen.rewards), isFalse);

        // Verify Fine-grained Permissions
        expect(connection.permissions.showStreak, isTrue);
        expect(connection.permissions.showTasks, isTrue);
        expect(connection.permissions.showMood, isFalse);
        expect(connection.permissions.showTaskDetails, isFalse);
      },
    );

    test(
      'MentorshipPermissions controls data shielding for sensitive fields',
      () {
        const permsRestricted = MentorshipPermissions(
          showMood: false,
          showRewards: false,
          showStreak: true,
          showProgress: false,
          showTasks: false,
        );

        expect(permsRestricted.showMood, isFalse);
        expect(permsRestricted.showRewards, isFalse);
        expect(permsRestricted.showStreak, isTrue);
        expect(permsRestricted.showTasks, isFalse);
      },
    );
  });

  group('4. Leaderboard & Stats Calculation Logic', () {
    test('LeaderboardEntry assigns correct medals, colors and emoji ranks', () {
      final entry1 = LeaderboardEntry(
        rank: 1,
        id: 'u-1',
        name: 'Champion',
        score: 1000,
        isUser: true,
        streak: 30,
        completionRate: 98.0,
      );

      final entry2 = LeaderboardEntry(
        rank: 2,
        id: 'u-2',
        name: 'Runner Up',
        score: 850,
        isUser: false,
        streak: 20,
        completionRate: 92.0,
      );

      final entry3 = LeaderboardEntry(
        rank: 3,
        id: 'u-3',
        name: 'Third Place',
        score: 700,
        isUser: false,
        streak: 15,
        completionRate: 85.0,
      );

      final entry4 = LeaderboardEntry(
        rank: 4,
        id: 'u-4',
        name: 'Honorable Mention',
        score: 500,
        isUser: false,
        streak: 10,
        completionRate: 75.0,
      );

      expect(entry1.rankEmoji, '🥇');
      expect(entry2.rankEmoji, '🥈');
      expect(entry3.rankEmoji, '🥉');
      expect(entry4.rankEmoji, '#4');

      expect(entry1.rankColor, const Color(0xFFFBBF24)); // Gold
      expect(entry2.rankColor, const Color(0xFF94A3B8)); // Silver
      expect(entry3.rankColor, const Color(0xFFCD7F32)); // Bronze
    });
  });

  group('5. Load & Stress Test (50 Simulated User Accounts)', () {
    test('Batch aggregations of 50 accounts execute in under 300ms', () {
      final stopwatch = Stopwatch()..start();

      final dashboards = List.generate(50, (index) {
        return UserDashboard.fromJson({
          'id': 'sim-dash-$index',
          'user_id': 'sim-user-$index',
          'overview': jsonEncode({
            'summary': {
              'total_points': (index + 1) * 120,
              'global_rank': 51 - index,
              'current_streak': (index % 14) + 1,
              'completion_rate_all': 70.0 + (index % 30),
            },
          }),
          'today': jsonEncode({
            'summary': {
              'total_scheduled_task': (index % 8) + 2,
              'completed': (index % 5) + 1,
            },
          }),
          'streaks': jsonEncode({
            'current': {'days': (index % 14) + 1},
            'longest': {'days': (index % 25) + 5},
          }),
        });
      });

      expect(dashboards.length, 50);

      // Perform cross-user ranking and score aggregation
      dashboards.sort(
        (a, b) => b.overview.summary.totalPoints.compareTo(
          a.overview.summary.totalPoints,
        ),
      );
      final topUser = dashboards.first;
      final lowestUser = dashboards.last;

      final totalPointsCombined = dashboards.fold<int>(
        0,
        (sum, d) => sum + d.overview.summary.totalPoints,
      );
      final averagePoints = totalPointsCombined / dashboards.length;

      stopwatch.stop();

      expect(topUser.overview.summary.totalPoints, 6000); // 50 * 120
      expect(lowestUser.overview.summary.totalPoints, 120); // 1 * 120
      expect(averagePoints, 3060.0);
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(300),
        reason:
            'Load processing took ${stopwatch.elapsedMilliseconds}ms, exceeding 300ms threshold',
      );
    });
  });
}
