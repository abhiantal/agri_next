import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart'
    hide LeaderboardEntry;
import 'package:time_chart/features/analytics/dashboard/models/dashboard_model.dart';
import 'package:time_chart/features/analytics/leaderboard/models/user_stats_model.dart';
import 'package:time_chart/features/analytics/mentoring/models/mentorship_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Offline 50-Account Analytics Pipeline Load & Isolation Test', () {
    test(
      'Processes 50 concurrent accounts across Dashboard, Battle, Leaderboard & Mentorship models within strict latency bounds with zero cross-user leakage',
      () async {
        final latenciesUs = <int>[];
        final seenUserIds = <String>{};

        final results = await Future.wait(
          List.generate(50, (i) async {
            final sw = Stopwatch()..start();
            final uid =
                '00000000-0000-4000-9000-${i.toString().padLeft(12, '0')}';

            final dashboard = UserDashboard.fromJson({
              'id': 'dash-$i',
              'user_id': uid,
              'overview': jsonEncode({
                'summary': {
                  'total_points': 500 + i * 25,
                  'points_today': 20 + i,
                  'current_streak': i % 30,
                  'longest_streak': 30,
                  'completion_rate_all': 75.5 + (i % 20),
                },
              }),
              'recent_activity': jsonEncode([
                {
                  'id': 'act-$i',
                  'type': 'task',
                  'action': 'task_completed',
                  'category': 'study',
                  'message': 'Completed block $i',
                  'points': 15 + i,
                  'is_milestone': i % 5 == 0,
                  'created_at': DateTime.now()
                      .subtract(Duration(hours: i % 48))
                      .toIso8601String(),
                },
              ]),
            });

            final battle = BattleChallenge.fromJson({
              'id': 'battle-$i',
              'user_id': uid,
              'title': 'Sprint #$i',
              'status': 'active',
              'starts_at': DateTime.utc(2026, 11, 20).toIso8601String(),
              'member1_id': uid,
              'member2_id': 'peer-${(i + 1) % 50}',
            });

            final lbEntry = LeaderboardEntry.fromRow(
              {
                'id': 'pa-$i',
                'user_id': uid,
                'overview': {
                  'summary': {
                    'total_points': 500 + i * 25,
                    'points_today': 20 + i,
                    'current_streak': i % 25,
                    'completion_rate_all': 80.0,
                  },
                },
              },
              displayName: 'User $i',
              rank: i + 1,
              totalParticipants: 50,
            );

            final mentorship = MentorshipConnection.empty().copyWith(
              id: 'mc-$i',
              ownerId: uid,
              mentorId: 'mentor-${(i + 1) % 50}',
              allowedScreens: AllowedScreens.fromJson(
                jsonEncode(['dashboard', 'today', 'streaks']),
              ),
            );

            expect(dashboard.userId, uid);
            expect(battle.isOwner(uid), isTrue);
            expect(battle.isParticipant(uid), isTrue);
            expect(battle.members.length, 2);
            expect(lbEntry.userId, uid);
            expect(mentorship.ownerId, uid);
            expect(mentorship.allowedScreens.length, 3);

            sw.stop();
            return (uid: uid, latencyUs: sw.elapsedMicroseconds);
          }),
        );

        for (final r in results) {
          expect(seenUserIds.add(r.uid), isTrue);
          latenciesUs.add(r.latencyUs);
        }

        latenciesUs.sort();
        final p95 =
            latenciesUs[(latenciesUs.length * 0.95).floor().clamp(
              0,
              latenciesUs.length - 1,
            )];
        final maxUs = latenciesUs.reduce(math.max);

        expect(seenUserIds.length, 50);
        expect(p95, lessThan(250000), reason: 'p95 exceeded 250ms ($p95 us)');
        expect(maxUs, lessThan(1000000), reason: 'max exceeded 1s ($maxUs us)');
      },
    );
  });
}
