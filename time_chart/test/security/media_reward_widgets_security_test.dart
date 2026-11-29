import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Media Utility, Reward Tags & Shared Widgets Security Invariants', () {
    test(
      'Static scan confirms exact 37 clean Dart files, removed dead/duplicate artifacts, and zero banned patterns/secrets',
      () {
        final dirs = [
          Directory('$projectRoot/lib/media_utility'),
          Directory('$projectRoot/lib/reward_tags'),
          Directory('$projectRoot/lib/widgets'),
        ];

        final dartFiles = dirs
            .expand((d) => d.listSync(recursive: true))
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();

        // 21 in media_utility + 5 in reward_tags + 11 in widgets = 37
        expect(dartFiles.length, 37);

        // Verify unused/duplicate prototype files remain removed
        expect(
          File(
            '$projectRoot/lib/media_utility/media_creation_flow.dart',
          ).existsSync(),
          isFalse,
        );
        expect(
          File(
            '$projectRoot/lib/media_utility/bottom_sheets/media_flow_viewer_bottom_sheet.dart',
          ).existsSync(),
          isFalse,
        );
        expect(
          File('$projectRoot/lib/media_utility/media_theme.dart').existsSync(),
          isFalse,
        );
        expect(
          File(
            '$projectRoot/lib/media_utility/editor_buttons.dart',
          ).existsSync(),
          isFalse,
        );

        // Verify custom AnimatedBuilder shadowing Flutter's AnimatedBuilder was removed
        final suiteSource = File(
          '$projectRoot/lib/media_utility/media_editor_suite_screen.dart',
        ).readAsStringSync();
        expect(
          suiteSource,
          isNot(contains('class AnimatedBuilder extends StatefulWidget')),
        );

        // Verify accidental 'widgets' string-replace typos in FeatureInfo stay fixed
        final featureInfoSource = File(
          '$projectRoot/lib/widgets/feature_info_widgets.dart',
        ).readAsStringSync();
        expect(featureInfoSource, isNot(contains('entire widgets')));
        expect(
          featureInfoSource,
          isNot(contains('global widgets marketplace')),
        );
        expect(featureInfoSource, isNot(contains('Use widgets rules')));
        expect(featureInfoSource, isNot(contains('driven widgets.')));
        expect(featureInfoSource, isNot(contains('your widgets')));

        final snackBarRegex = RegExp(r'(?<![A-Za-z])SnackBar\(');
        final printRegex = RegExp(r'(?<![A-Za-z0-9_])print\(');
        final secretRegex = RegExp(r'(eyJhbGci|AIzaSy|gsk_|xoxb-)');
        final markerRegex = RegExp(r'\b(TODO|FIXME|DUMMY|MOCK)\b');
        final violations = <String>[];

        for (final file in dartFiles) {
          final lines = file.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            final noComment = line.startsWith('//');

            if (!noComment &&
                (line.contains('ScaffoldMessenger') ||
                    line.contains('showSnackBar(') ||
                    snackBarRegex.hasMatch(line))) {
              violations.add(
                '${file.path}:${i + 1}: banned snackbar/messenger',
              );
            }
            if (!noComment &&
                (line.contains('debugPrint(') || printRegex.hasMatch(line))) {
              violations.add('${file.path}:${i + 1}: banned print/debugPrint');
            }
            if (secretRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: potential secret literal');
            }
            if (!noComment && markerRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: unresolved marker');
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason: 'Security/hygiene violations:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'SQL gamified_rewards migration & storage policies enforce SECURITY DEFINER, locked search_path, auth.uid() & RLS lockdown',
      () {
        final migrationSql = File(
          '$projectRoot/package/supabase/migrations/20261126000400_media_reward_widgets_audit_hardening.sql',
        ).readAsStringSync();
        final gamifiedSql = File(
          '$projectRoot/package/sql_schma_repo/Core/gamified_rewards.sql',
        ).readAsStringSync();
        final storageSql = File(
          '$projectRoot/package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        ).readAsStringSync();

        for (final sql in [migrationSql, gamifiedSql]) {
          expect(
            sql,
            contains(
              'CREATE OR REPLACE FUNCTION public.fn_get_referral_info()',
            ),
          );
          expect(
            sql,
            contains(
              'CREATE OR REPLACE FUNCTION public.fn_check_streak_progress()',
            ),
          );
          expect(sql, contains('SECURITY DEFINER'));
          expect(sql, contains('SET search_path = public, pg_temp'));
          expect(sql, contains('v_user_id UUID := auth.uid();'));
          expect(sql, contains('IF v_user_id IS NULL THEN'));
          expect(
            sql,
            contains(
              'REVOKE ALL ON FUNCTION public.fn_get_referral_info() FROM PUBLIC, anon;',
            ),
          );
          expect(
            sql,
            contains(
              'REVOKE ALL ON FUNCTION public.fn_check_streak_progress() FROM PUBLIC, anon;',
            ),
          );
        }

        // Direct client mutations on user_gamified_rewards remain locked down
        expect(
          gamifiedSql,
          contains(
            'DROP POLICY IF EXISTS "Users can insert their own gamified rewards"',
          ),
        );
        expect(
          gamifiedSql,
          contains(
            'DROP POLICY IF EXISTS "Users can update their own gamified rewards"',
          ),
        );

        // Storage RLS checks auth.uid() prefix + UUID regex on chat-media
        expect(
          storageSql,
          contains("(string_to_array(name, '/'))[1] = auth.uid()::text"),
        );
        expect(
          storageSql,
          contains(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ),
        );
      },
    );

    test(
      'AppSnackbar overlay utility retains custom non-ScaffoldMessenger implementation',
      () {
        final snackbarSrc = File(
          '$projectRoot/lib/widgets/app_snackbar.dart',
        ).readAsStringSync();
        expect(snackbarSrc, isNot(contains('ScaffoldMessenger')));
        expect(snackbarSrc, contains('SnackbarService'));
      },
    );
  });
}
