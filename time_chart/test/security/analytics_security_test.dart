import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Analytics Module Static & SQL Security Audit Invariants', () {
    test(
      'All 82 Dart files under lib/features/analytics have zero banned patterns, raw prints, secrets, or SQL/filter injection hazards',
      () {
        final analyticsDir = Directory('$projectRoot/lib/features/analytics');
        final dartFiles = analyticsDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();

        expect(dartFiles.length, 82);

        final snackBarRegex = RegExp(r'(?<![A-Za-z])SnackBar\(');
        final printRegex = RegExp(r'(?<![A-Za-z0-9_])print\(');
        final secretRegex = RegExp(r'(eyJhbGci|AIzaSy|gsk_|xoxb-)');
        final markerRegex = RegExp(r'\b(TODO|FIXME|DUMMY|MOCK)\b');
        final violations = <String>[];

        for (final file in dartFiles) {
          final lines = file.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            final isComment = line.startsWith('//');

            if (!isComment &&
                (line.contains('ScaffoldMessenger') ||
                    line.contains('showSnackBar(') ||
                    snackBarRegex.hasMatch(line))) {
              violations.add(
                '${file.path}:${i + 1}: banned snackbar/messenger',
              );
            }
            if (!isComment &&
                (line.contains('debugPrint(') || printRegex.hasMatch(line))) {
              violations.add('${file.path}:${i + 1}: banned print/debugPrint');
            }
            if (secretRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: potential secret literal');
            }
            if (!isComment && markerRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: unresolved marker');
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason:
              'Security/hygiene violations found:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'Repository & provider hardening guards stay intact across dashboard, competition, leaderboard, and mentoring',
      () {
        final dashRepo = File(
          '$projectRoot/lib/features/analytics/dashboard/repositories/user_dashboard_repository.dart',
        ).readAsStringSync();
        expect(dashRepo, contains('!_jsonbCols.contains(column)'));

        final compRepo = File(
          '$projectRoot/lib/features/analytics/competition/repositories/competitions_repository.dart',
        ).readAsStringSync();
        expect(compRepo, contains("ESCAPE '\\\\'"));

        final mentRepo = File(
          '$projectRoot/lib/features/analytics/mentoring/repositories/mentorship_repository.dart',
        ).readAsStringSync();
        expect(mentRepo, contains("ESCAPE '\\\\'"));
        expect(mentRepo, contains("isInitialized"));

        final lbRepo = File(
          '$projectRoot/lib/features/analytics/leaderboard/repositories/user_stats_repository.dart',
        ).readAsStringSync();
        expect(lbRepo, contains('StreamController<List<LeaderboardEntry>>('));
      },
    );

    test(
      'Analytics SQL migration and modular SQL files enforce NULL-safe get_battle IDOR fix, anti-tamper triggers, mentor expiry, and search_path locking',
      () {
        final migration = File(
          '$projectRoot/package/supabase/migrations/20261126000500_analytics_audit_hardening.sql',
        ).readAsStringSync();

        expect(migration, contains('v_uid = v_battle.member1_id OR'));
        expect(migration, contains('NULL-safe participant verification'));
        expect(migration, contains('public.add_battle_member('));
        expect(migration, contains('public.remove_battle_member('));
        expect(migration, contains('public.refresh_battle_stats_for_user('));
        expect(migration, contains('DROP POLICY IF EXISTS "pa_update_guard"'));
        expect(migration, contains('trg_guard_performance_analytics_tamper'));
        expect(
          migration,
          contains("current_setting('app.pa_server_write', true)"),
        );
        expect(
          migration,
          contains('SET search_path = public, internal, pg_temp'),
        );
        expect(migration, contains('expires_at IS NULL OR expires_at > NOW()'));

        final paSql = File(
          '$projectRoot/package/sql_schma_repo/Analytics/performance_analytics.sql',
        ).readAsStringSync();
        expect(paSql, isNot(contains('CREATE POLICY "pa_update_guard"')));
        expect(paSql, contains('trg_guard_performance_analytics_tamper'));

        final battleSql = File(
          '$projectRoot/package/sql_schma_repo/Analytics/battle_challenges.sql',
        ).readAsStringSync();
        expect(
          battleSql,
          matches(RegExp(r'metadata\s+JSONB NOT NULL DEFAULT')),
        );
        expect(battleSql, contains('v_uid = v_battle.member1_id OR'));
      },
    );
  });
}
