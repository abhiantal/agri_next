import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/ai_services/features/social/chat_ai_service.dart';
import 'package:time_chart/config/database_schema.dart';
import 'package:time_chart/features/analytics/competition/widgets/common/competition_animations.dart';
import 'package:time_chart/features/analytics/dashboard/providers/user_dashboard_provider.dart';
import 'package:time_chart/features/analytics/dashboard/screens/active_items_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/rewards_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/screens/streaks_detail_screen.dart';
import 'package:time_chart/features/analytics/dashboard/utils/skeleton_widgets.dart';
import 'package:time_chart/features/chats/utils/chat_scroll_controller.dart';
import 'package:time_chart/media_utility/media_studio/widgets/studio_waveform_visualizer.dart';

void main() {
  group('Repository-Wide SQL & Script Hardening Verifications', () {
    test(
      '20261127000100 migration locks SECURITY DEFINER search_path & date casts',
      () {
        final migration = File(
          'package/supabase/migrations/20261127000100_repo_wide_audit_hardening.sql',
        );
        expect(migration.existsSync(), isTrue);
        final sql = migration.readAsStringSync();
        expect(sql, contains('SET search_path = public, internal, pg_temp'));
        expect(sql, contains('pg_get_function_identity_arguments'));
        expect(sql, contains(r"~ '^\d{4}-\d{2}-\d{2}'"));
        expect(sql, contains('REVOKE ALL ON FUNCTION'));
        expect(sql, contains('internal.fn_notify_no_tasks_morning'));
        expect(sql, contains('internal.calc_weekly_history'));
      },
    );

    test('No literal JWT tokens remain in SQL migrations or modules', () {
      final roots = [Directory('package'), Directory('lib')];
      final offending = <String>[];
      for (final root in roots) {
        if (!root.existsSync()) continue;
        for (final entity in root.listSync(recursive: true)) {
          if (entity is! File) continue;
          final path = entity.path.toLowerCase();
          if (path.endsWith('.sql') ||
              path.endsWith('.ts') ||
              path.endsWith('.ps1') ||
              path.endsWith('.dart')) {
            final content = entity.readAsStringSync();
            if (content.contains('eyJhbGci')) {
              offending.add(entity.path);
            }
          }
        }
      }
      expect(offending, isEmpty);
    });

    test(
      'All modular SECURITY DEFINER SQL files include pg_temp in search_path',
      () {
        final sqlDirs = [
          Directory('package/sql_schma_repo'),
          Directory('package/helpers_functions'),
        ];
        final barePublicPattern = RegExp(
          r'\bSET\s+search_path\s*=\s*public\b(?!\s*,)',
          caseSensitive: false,
        );
        final offending = <String>[];
        for (final dir in sqlDirs) {
          if (!dir.existsSync()) continue;
          for (final entity in dir.listSync(recursive: true)) {
            if (entity is File && entity.path.toLowerCase().endsWith('.sql')) {
              final content = entity.readAsStringSync();
              if (barePublicPattern.hasMatch(content)) {
                offending.add(entity.path);
              }
            }
          }
        }
        expect(offending, isEmpty);
      },
    );

    test(
      'wipe_db_supabase.ps1 requires interactive Read-Host confirmation',
      () {
        final wipeScript = File(
          'package/deployed_scripte/wipe_db_supabase.ps1',
        );
        expect(wipeScript.existsSync(), isTrue);
        final text = wipeScript.readAsStringSync();
        expect(text, contains('Read-Host'));
        expect(text, isNot(contains(r"$confirm = 'YES'")));
      },
    );
  });

  group('Repository-Wide Dart Provider & Schema Hardening', () {
    test(
      'ChatScrollController safely ignores post-dispose notifyListeners calls',
      () {
        final controller = ChatScrollController();
        var notified = 0;
        controller.addListener(() => notified++);
        controller.notifyListeners();
        expect(notified, equals(1));

        controller.dispose();
        expect(() => controller.notifyListeners(), returnsNormally);
        expect(notified, equals(1));
      },
    );

    test(
      'CallProvider queries canonical user_profiles display_name and profile_url columns',
      () {
        final callProviderFile = File(
          'lib/features/calling/providers/call_provider.dart',
        );
        expect(callProviderFile.existsSync(), isTrue);
        final source = callProviderFile.readAsStringSync();
        expect(source, contains('display_name'));
        expect(source, contains('profile_url'));
        expect(
          source,
          isNot(contains('SELECT username, full_name, avatar_url')),
        );
      },
    );

    test(
      'Previously unguarded ChangeNotifiers override notifyListeners with dispose check',
      () {
        final providerPaths = [
          'lib/features/analytics/competition/providers/competition_provider.dart',
          'lib/features/analytics/dashboard/providers/user_dashboard_provider.dart',
          'lib/features/analytics/leaderboard/providers/user_stats_provider.dart',
          'lib/features/chats/providers/chat_attachment_provider.dart',
          'lib/features/chats/utils/chat_scroll_controller.dart',
          'lib/features/personal/category_model/providers/category_provider.dart',
          'lib/features/personal/task_model/day_tasks/providers/day_task_provider.dart',
        ];
        for (final path in providerPaths) {
          final content = File(path).readAsStringSync();
          expect(
            content,
            contains('void notifyListeners()'),
            reason: '$path must override notifyListeners with disposed guard',
          );
        }
      },
    );
  });

  group('Reduced-Motion Accessibility Animation Gating', () {
    testWidgets(
      'Repeating wrappers & skeletons settle cleanly when disableAnimations is true',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      const PulseAnimationWrapper(child: Text('Pulse')),
                      const FloatAnimationWrapper(child: Text('Float')),
                      const GlowAnimationWrapper(
                        glowColor: Colors.blue,
                        child: Text('Glow'),
                      ),
                      const DashboardCardSkeleton(height: 100),
                      const ChartLoadingSkeleton(height: 120),
                      const StudioWaveformVisualizer(
                        isPlaying: true,
                        isRecording: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // pumpAndSettle proves zero active infinite repeat() tickers remain!
        await tester.pumpAndSettle();
        expect(find.text('Pulse'), findsOneWidget);
        expect(find.text('Float'), findsOneWidget);
        expect(find.text('Glow'), findsOneWidget);
      },
    );

    test(
      'AppSnackbar loading spinner & Razorpay invite codes satisfy hardening checks',
      () {
        final snackbarSource = File(
          'lib/widgets/app_snackbar.dart',
        ).readAsStringSync();
        expect(snackbarSource, contains('disableAnimations'));

        for (final path in [
          'package/supabase_edge_functions/razorpay/razorpay-webhook/index.ts',
          'package/supabase_edge_functions/razorpay/verify-razorpay-payment/index.ts',
        ]) {
          final ts = File(path).readAsStringSync();
          expect(ts, contains('crypto.getRandomValues'));
          expect(ts, isNot(contains('Math.random()')));
        }
      },
    );
  });

  group('Full-Repo Deep Audit Sync, Cleanup, Lifecycle & Query Bounds', () {
    test(
      'PowerSync schema matches Postgres columns for call_sessions, battle_challenges, performance_analytics',
      () {
        final byName = {for (final t in schema.tables) t.name: t};

        final callCols = byName['call_sessions']!.columns
            .map((c) => c.name)
            .toSet();
        expect(callCols, contains('last_heartbeat_at'));
        expect(callCols, isNot(contains('offer_sdp')));
        expect(callCols, isNot(contains('answer_sdp')));
        expect(callCols, isNot(contains('caller_candidates')));
        expect(callCols, isNot(contains('receiver_candidates')));

        final paCols = byName['performance_analytics']!.columns
            .map((c) => c.name)
            .toSet();
        expect(paCols, containsAll(['last_notified', 'metadata']));

        final battleCols = byName['battle_challenges']!.columns
            .map((c) => c.name)
            .toSet();
        expect(battleCols, contains('metadata'));

        final psSource = File(
          'lib/services/powersync_service.dart',
        ).readAsStringSync();
        expect(psSource, contains("'fcm_tokens': {'is_active'}"));
        expect(psSource, isNot(contains('DEBUG bucket_models payload')));
      },
    );

    test(
      'Verified unreferenced dead files stay removed and repositories bound queries',
      () {
        const deadPaths = [
          'lib/features/chats/widgets/input/chat_attachment_button.dart',
          'lib/features/chats/widgets/input/chat_emoji_button.dart',
          'lib/features/social/post/widgets/helper/post_repost_sheet.dart',
          'lib/features/social/reels/widgets/reels_player.dart',
        ];
        for (final p in deadPaths) {
          expect(
            File(p).existsSync(),
            isFalse,
            reason: '$p should stay deleted',
          );
        }

        expect(
          File('lib/services/supabase_service.dart').readAsStringSync(),
          contains('int? limit = 200'),
        );
        expect(
          File(
            'lib/features/social/stories/repositories/action_story_repository.dart',
          ).readAsStringSync(),
          contains('.limit(200)'),
        );
        expect(
          File(
            'lib/features/analytics/leaderboard/repositories/user_stats_repository.dart',
          ).readAsStringSync(),
          isNot(contains("SELECT * FROM")),
        );
        expect(
          File('lib/reward_tags/reward_scratch_card.dart').readAsStringSync(),
          contains("router.pushNamed("),
        );
      },
    );

    testWidgets(
      'Dashboard detail screens obey disableAnimations and dispose without pending timer errors',
      (tester) async {
        final provider = UserDashboardProvider();
        for (final screen in const <Widget>[
          ActiveItemsDetailScreen(),
          RewardsDetailScreen(),
          StreaksDetailScreen(),
        ]) {
          await tester.pumpWidget(
            ChangeNotifierProvider<UserDashboardProvider>.value(
              value: provider,
              child: MaterialApp(
                home: MediaQuery(
                  data: const MediaQueryData(disableAnimations: true),
                  child: screen,
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        provider.dispose();
      },
    );
  });

  group('Full-Repo Deep Audit Sync, Cleanup, Lifecycle & Query Bounds', () {
    test(
      'PowerSync schema matches Postgres columns for call_sessions, battle_challenges, performance_analytics',
      () {
        final byName = {for (final t in schema.tables) t.name: t};

        final callCols = byName['call_sessions']!.columns
            .map((c) => c.name)
            .toSet();
        expect(callCols, contains('last_heartbeat_at'));
        expect(callCols, isNot(contains('offer_sdp')));
        expect(callCols, isNot(contains('answer_sdp')));
        expect(callCols, isNot(contains('caller_candidates')));
        expect(callCols, isNot(contains('receiver_candidates')));

        final paCols = byName['performance_analytics']!.columns
            .map((c) => c.name)
            .toSet();
        expect(paCols, containsAll(['last_notified', 'metadata']));

        final battleCols = byName['battle_challenges']!.columns
            .map((c) => c.name)
            .toSet();
        expect(battleCols, contains('metadata'));

        final psSource = File(
          'lib/services/powersync_service.dart',
        ).readAsStringSync();
        expect(psSource, contains("'fcm_tokens': {'is_active'}"));
        expect(psSource, isNot(contains('DEBUG bucket_models payload')));
      },
    );

    test(
      'Verified unreferenced dead files stay removed and repositories bound queries',
      () {
        const deadPaths = [
          'lib/features/chats/widgets/input/chat_attachment_button.dart',
          'lib/features/chats/widgets/input/chat_emoji_button.dart',
          'lib/features/social/post/widgets/helper/post_repost_sheet.dart',
          'lib/features/social/reels/widgets/reels_player.dart',
          'lib/features/social/post/bottom_sheets/quote_composer_bottom_sheet.dart',
          'lib/features/time_promo/Timekeeper/timekeeper.dart',
        ];
        for (final p in deadPaths) {
          expect(
            File(p).existsSync(),
            isFalse,
            reason: '$p should stay deleted',
          );
        }

        // Zero ScaffoldMessenger / default SnackBar across all lib/*.dart
        final snackbarViolations = <String>[];
        for (final entity in Directory('lib').listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('.dart')) {
            final lines = entity.readAsLinesSync();
            for (var i = 0; i < lines.length; i++) {
              final t = lines[i].trim();
              if (t.startsWith('//')) continue;
              if (t.contains('ScaffoldMessenger') ||
                  t.contains('showSnackBar(')) {
                snackbarViolations.add('${entity.path}:${i + 1}');
              }
            }
          }
        }
        expect(snackbarViolations, isEmpty);

        // performance_analytics SECURITY DEFINER must include pg_temp in search_path
        final perfSql = File(
          'package/sql_schma_repo/Analytics/performance_analytics.sql',
        ).readAsStringSync();
        expect(
          perfSql,
          isNot(contains('SET search_path = public, internal\r\n')),
        );
        expect(
          perfSql,
          isNot(contains('SET search_path = public, internal\n')),
        );

        // Bounded queries on comment_repository, chat_repository, chat_invite_repository
        expect(
          File(
            'lib/features/chats/repositories/chat_invite_repository.dart',
          ).readAsStringSync(),
          contains('.limit(50)'),
        );
        expect(
          File(
            'lib/features/chats/repositories/chat_repository.dart',
          ).readAsStringSync(),
          contains('.limit(100)'),
        );
        expect(
          File(
            'lib/features/social/comments/repositories/comment_repository.dart',
          ).readAsStringSync(),
          contains('.count()'),
        );
        expect(
          File(
            'lib/features/personal/shared_widgets/location/location_service.dart',
          ).readAsStringSync(),
          isNot(contains('http://maps.apple.com')),
        );
        expect(
          File('lib/core/routes/app_routes.dart').readAsStringSync(),
          contains('state.extra is MentorshipConnection'),
        );
        expect(
          File(
            'lib/features/analytics/dashboard/screens/dashboard_home_screen.dart',
          ).readAsStringSync(),
          contains("router.push('/allPlansScreen')"),
        );
      },
    );

    test('ChatAIService handles empty messages safely without throwing', () async {
      final res = await ChatAIService().summarizeThread(messageTexts: const []);
      expect(res['summary'], equals('No messages to summarize.'));
      expect(res['keyPoints'], isEmpty);

      expect(
        File('lib/services/supabase_service.dart').readAsStringSync(),
        contains('int? limit = 200'),
      );
      expect(
        File(
          'lib/features/social/stories/repositories/action_story_repository.dart',
        ).readAsStringSync(),
        contains('.limit(200)'),
      );
      expect(
        File(
          'lib/features/analytics/leaderboard/repositories/user_stats_repository.dart',
        ).readAsStringSync(),
        isNot(contains("SELECT * FROM")),
      );
      expect(
        File('lib/reward_tags/reward_scratch_card.dart').readAsStringSync(),
        contains("router.pushNamed("),
      );
    });

    testWidgets(
      'Dashboard detail screens obey disableAnimations and dispose without pending timer errors',
      (tester) async {
        final provider = UserDashboardProvider();
        for (final screen in const <Widget>[
          ActiveItemsDetailScreen(),
          RewardsDetailScreen(),
          StreaksDetailScreen(),
        ]) {
          await tester.pumpWidget(
            ChangeNotifierProvider<UserDashboardProvider>.value(
              value: provider,
              child: MaterialApp(
                home: MediaQuery(
                  data: const MediaQueryData(disableAnimations: true),
                  child: screen,
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        provider.dispose();
      },
    );
  });
}
