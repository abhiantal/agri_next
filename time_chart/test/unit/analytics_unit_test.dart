import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart'
    hide LeaderboardEntry;
import 'package:time_chart/features/analytics/competition/providers/competition_provider.dart';
import 'package:time_chart/features/analytics/competition/repositories/competitions_repository.dart';
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/features/analytics/dashboard/services/pages/active_portfolio.dart';
import 'package:time_chart/features/analytics/leaderboard/models/user_stats_model.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';
import 'package:time_chart/features/analytics/mentoring/widgets/mentoring_utils.dart';

class _SpyForceRemoteRepo extends BattleChallengeRepository {
  _SpyForceRemoteRepo() : super.forTesting();

  final List<bool> forceRemoteCalls = [];

  @override
  Future<List<BattleChallenge>> getBattlesForUser(
    String userId, {
    bool forceRemote = false,
  }) async {
    forceRemoteCalls.add(forceRemote);
    if (!forceRemote) {
      return [
        BattleChallenge(
          id: 'battle-cached',
          userId: 'abhi-auth-1',
          title: 'Sprint',
          status: BattleStatus.active,
          startsAt: DateTime.utc(2026, 12, 1),
          member1Id: userId,
        ),
      ];
    }
    return const [];
  }

  @override
  Stream<List<BattleChallenge>> watchBattlesForUser(String userId) {
    return const Stream.empty();
  }
}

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

    test(
      'extractBattlesAddingUser matches Followers direction (Abhi adds Nimit -> Nimit sees Abhi, Abhi does not see Nimit)',
      () {
        final abhiBattleAddingNimitAndCharlie = BattleChallenge(
          id: 'battle-abhi',
          userId: 'abhi-auth-1',
          title: 'Daily Arena',
          status: BattleStatus.active,
          startsAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 2, 1, 0),
          member1Id: 'nimit-auth-2',
          member2Id: 'charlie-auth-3',
        );
        final inactiveCancelledBattle = BattleChallenge(
          id: 'battle-dave-old',
          userId: 'dave-auth-4',
          title: 'Old Arena',
          status: BattleStatus.cancelled,
          startsAt: DateTime.utc(2026, 11, 20),
          member1Id: 'nimit-auth-2',
        );

        final nimitChallengers =
            BattleChallengeRepository.extractBattlesAddingUser([
              abhiBattleAddingNimitAndCharlie,
              inactiveCancelledBattle,
            ], 'nimit-auth-2');
        expect(nimitChallengers.map((b) => b.userId).toList(), ['abhi-auth-1']);

        final abhiChallengersBeforeReciprocation =
            BattleChallengeRepository.extractBattlesAddingUser([
              abhiBattleAddingNimitAndCharlie,
              inactiveCancelledBattle,
            ], 'abhi-auth-1');
        expect(abhiChallengersBeforeReciprocation, isEmpty);

        // Once Nimit adds Abhi back, Abhi sees Nimit too
        final nimitBattleAddingAbhi = BattleChallenge(
          id: 'battle-nimit',
          userId: 'nimit-auth-2',
          title: 'Return Battle',
          status: BattleStatus.active,
          startsAt: DateTime.utc(2026, 12, 2, 2, 0),
          member1Id: 'abhi-auth-1',
        );
        final abhiChallengersAfterReciprocation =
            BattleChallengeRepository.extractBattlesAddingUser([
              abhiBattleAddingNimitAndCharlie,
              nimitBattleAddingAbhi,
            ], 'abhi-auth-1');
        expect(
          abhiChallengersAfterReciprocation.map((b) => b.userId).toList(),
          ['nimit-auth-2'],
        );
      },
    );

    test(
      'buildRealChallengersFromBattles hydrates genuine profiles & analytics without placeholder defaults',
      () async {
        final repo = BattleChallengeRepository.forTesting();
        final joinedAt = DateTime.utc(2026, 12, 1, 20, 0);
        final battleWithNullStats = BattleChallenge(
          id: 'battle-1',
          userId: 'abhi-auth-1',
          title: 'Focus Battle',
          status: BattleStatus.active,
          startsAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 2),
          member1Id: 'nimit-auth-2',
          member1Stats: BattleMemberStats(
            profile: BattleMemberProfile(id: 'nimit-auth-2', name: 'Nimit'),
            joinedAt: joinedAt,
            diaryStats: DiaryStatsMock(),
          ),
        );
        final ghostBattleWithoutIdentity = BattleChallenge(
          id: 'battle-ghost',
          userId: 'ghost-auth-9',
          title: 'Ghost Battle',
          status: BattleStatus.active,
          startsAt: DateTime.utc(2026, 12, 1),
          member1Id: 'nimit-auth-2',
        );

        final abhiProfile = UserProfile(
          id: 'abhi-profile-row',
          userId: 'abhi-auth-1',
          email: 'abhi@example.com',
          username: 'abhi_k',
          displayName: 'Abhi Kumar',
          badgeType: 'verified',
          score: 540,
          globalRank: 3,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 12, 2),
        );

        final items = await repo.buildRealChallengersFromBattles(
          battles: [battleWithNullStats, ghostBattleWithoutIdentity],
          targetAuthUserId: 'nimit-auth-2',
          preloadedProfiles: {'abhi-auth-1': abhiProfile},
          preloadedAnalytics: {'abhi-auth-1': (progress: 82, points: 910)},
          allowRemoteLookup: false,
        );

        expect(items.length, 1);
        expect(items.first.userId, 'abhi-auth-1');
        expect(items.first.profileId, 'abhi-profile-row');
        expect(items.first.displayName, 'Abhi Kumar');
        expect(items.first.username, 'abhi_k');
        expect(items.first.isVerified, isTrue);
        expect(items.first.averageProgress, 82);
        expect(items.first.totalPoints, 910);
        expect(items.first.addedAt, joinedAt);
      },
    );

    test(
      'BattleChallengeProvider forwards forceRemote on initialize(force: true) and guards uninitialized Supabase in isCompetingWith',
      () async {
        final fakeRepo = _SpyForceRemoteRepo();
        final provider = BattleChallengeProvider(repository: fakeRepo);

        expect(provider.isCompetingWith('target-1'), isFalse);

        await provider.initialize('nimit-auth-2');
        expect(fakeRepo.forceRemoteCalls, [false]);
        expect(provider.battlingMeCount, 1);

        await provider.initialize('nimit-auth-2', force: true);
        expect(fakeRepo.forceRemoteCalls, [false, true]);
        expect(provider.battlingMeCount, 0);

        provider.dispose();
      },
    );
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
