import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart'
    hide LeaderboardEntry;
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/features/analytics/dashboard/services/pages/active_portfolio.dart';
import 'package:time_chart/features/analytics/leaderboard/models/user_stats_model.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';
import 'package:time_chart/features/analytics/mentoring/widgets/mentoring_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DashboardModel Hardening & Parsing', () {
    test(
      'UserDashboard coerces NaN, infinity, numeric strings and malformed JSON',
      () {
        final dashboard = UserDashboard.fromJson({
          'id': 'dash-1',
          'user_id': 'usr-1',
          'overview': {
            'summary': {
              'total_points': '420',
              'points_today': double.nan,
              'average_rating': double.infinity,
              'completion_rate_all': '88.5',
              'current_streak': 'not-a-number',
              'longest_streak': 14.0,
            },
          },
          'today': '{bad-json',
          'active_items': jsonEncode({
            'active_day_tasks': [
              {
                'id': 't-1',
                'title': 'Normalized dates task',
                'starting_date': '2026-11-26T08:00:00Z',
                'ending_date': '2026-11-26T10:00:00Z',
                'progress': '75',
                'priority': 'high',
              },
            ],
          }),
        });

        expect(dashboard.overview.summary.totalPoints, 420);
        expect(dashboard.overview.summary.pointsToday, 0);
        expect(dashboard.overview.summary.averageRating, 0.0);
        expect(dashboard.overview.summary.completionRateAll, 88.5);
        expect(dashboard.overview.summary.currentStreak, 0);
        expect(dashboard.overview.summary.longestStreak, 14);
        expect(dashboard.today.dayTasks, isEmpty);
        expect(dashboard.activeItems.activeDayTasks.length, 1);
        expect(
          dashboard.activeItems.activeDayTasks.first.title,
          'Normalized dates task',
        );
      },
    );

    test(
      'RecentActivityItem and ActivityGroup handle grouping and edge labels safely',
      () {
        final now = DateTime.now();
        final items = [
          RecentActivityItem(
            id: 'a-1',
            type: 'task',
            action: 'task_completed',
            category: 'study',
            message: 'Finished chapter',
            points: 25,
            isMilestone: true,
            createdAt: now.subtract(const Duration(minutes: 5)),
          ),
          RecentActivityItem(
            id: 'a-2',
            type: 'goal',
            action: 'goal_created',
            category: 'work',
            message: 'Created sprint goal',
            points: 0,
            isMilestone: false,
            createdAt: now.subtract(const Duration(days: 3)),
          ),
        ];

        expect(items.first.hasPoints, isTrue);
        expect(items.first.pointsLabel, '+25 pts');
        expect(items.last.hasPoints, isFalse);
        expect(items.last.pointsLabel, '');

        final grouped = ActivityGroup.groupByDate(items);
        expect(grouped.length, 2);
        expect(grouped.first.label, 'Today');
        expect(grouped.last.label, 'This Week');
      },
    );

    test(
      'ActivePortfolioData safely ignores invalid dates without crashing',
      () {
        final portfolio = ActivePortfolioData.fromJson({
          'active_items': {
            'active_long_goals': {
              'items': [
                {
                  'title': 'Malformed due date',
                  'progress': 50,
                  'ending_date': 'not-a-date',
                },
              ],
            },
          },
        });
        expect(portfolio.items.length, 1);
        expect(portfolio.items.first.dueDate, isNull);
        expect(portfolio.items.first.progress, 50.0);
      },
    );
  });

  group('CompetitionModel Hardening & Parsing', () {
    test(
      'BattleChallenge.fromJson populates members, stats map, and survives invalid dates',
      () {
        final battle = BattleChallenge.fromJson({
          'id': 'b-1',
          'user_id': 'owner-1',
          'title': 'Audit Sprint',
          'status': 'active',
          'starts_at': 'corrupted-date-string',
          'ends_at': '2026-12-01T00:00:00Z',
          'member1_id': 'm-1',
          'member2_id': 'm-2',
          'member1_stats': jsonEncode({
            'profile': {'id': 'm-1', 'display_name': 'Alex'},
            'overview': {
              'summary': {'total_points': 320, 'global_rank': 4},
            },
          }),
        });

        expect(battle.isActive, isTrue);
        expect(battle.isOwner('owner-1'), isTrue);
        expect(battle.isParticipant('m-1'), isTrue);
        expect(battle.isParticipant('m-2'), isTrue);
        expect(battle.isParticipant('stranger'), isFalse);
        expect(battle.members.length, 2);
        expect(battle.availableSlots, 3);
        expect(battle.isFull, isFalse);
        expect(battle.statsForUser('m-1')?.totalPoints, 320);
        expect(battle.endsAt, isNotNull);
      },
    );

    test('CompetitorData defaults emoji and creates chart models safely', () {
      final empty = CompetitorData.empty(id: 'u-1', name: 'Tester');
      expect(empty.lastMoodEmoji, isNotEmpty);

      final bar = StackedBarData(
        label: 'Week 1',
        values: [0, 0, 0],
        colors: [Colors.blue, Colors.green, Colors.orange],
      );
      expect(bar.values.fold<double>(0, (s, v) => s + v), 0.0);
    });
  });

  group('LeaderboardEntry Hardening & Formatting', () {
    test(
      'LeaderboardEntry.fromRow supports legacy keys, short userId, and non-finite numbers',
      () {
        final entry = LeaderboardEntry.fromRow(
          {
            'id': 'pa-1',
            'user_id': 'u9',
            'overview': {
              'summary': {
                'total_points': double.infinity,
                'points_today': 20,
                'total_day_tasks_points': 80,
                'total_week_tasks_points': 40,
                'total_long_goals_points': 30,
                'total_bucket_points': 10,
                'average_rating': double.nan,
                'current_streak': 7,
                'longest_streak': 14,
                'completion_rate_all': 92.4,
              },
            },
            'updated_at': 'invalid',
          },
          displayName: '',
          rank: 2,
          totalParticipants: 50,
        );

        expect(entry.name, 'User u9');
        expect(entry.initials, 'UU');
        expect(entry.totalPoints, 0);
        expect(entry.averageRating, 0.0);
        expect(entry.dailyTasksPoints, 80);
        expect(entry.weeklyTasksPoints, 40);
        expect(entry.longGoalsPoints, 30);
        expect(entry.bucketListPoints, 10);
        expect(entry.rankLabel, '🥈');
        expect(entry.streakEmoji, '🔥');
        expect(entry.completionLabel, '92.4%');
      },
    );
  });

  group('Mentoring Model & Helper Hardening', () {
    test(
      'AllowedScreens deduplicates screens and MentoringHelpers handles whitespace/empty names',
      () {
        final deduped = AllowedScreens.fromJson(
          jsonEncode(['dashboard', 'dashboard', 'today', 'unknown_screen']),
        );
        expect(deduped.length, 2);
        expect(MentoringHelpers.hasAllScreens(deduped.screens), isFalse);

        final allScreens = AllowedScreens.fromJson('["all"]');
        expect(MentoringHelpers.hasAllScreens(allScreens.screens), isTrue);
        expect(allScreens.length, AccessibleScreen.values.length);

        expect(MentoringHelpers.formatScreensList(const []), 'No screens');
        expect(
          MentoringHelpers.formatScreensList(deduped.screens),
          contains('&'),
        );
        expect(
          MentoringHelpers.formatScreensList(allScreens.screens),
          'All Screens',
        );

        expect(MentoringHelpers.getInitials(null), '?');
        expect(MentoringHelpers.getInitials('   '), '?');
        expect(MentoringHelpers.getInitials('  Ada   Lovelace '), 'AL');
        expect(MentoringHelpers.getInitials('Single'), 'S');
      },
    );

    test(
      'MentorshipPermissions presets and enum string conversions are round-trip safe',
      () {
        expect(RequestType.fromString('offer_share'), RequestType.offerShare);
        expect(RequestType.fromString('invalid'), RequestType.requestAccess);

        const p = MentorshipPermissions();
        final minimal = p.copyWith(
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
      },
    );
  });
}
