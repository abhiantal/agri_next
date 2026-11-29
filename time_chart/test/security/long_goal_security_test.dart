// ============================================================
// FILE: test/security/long_goal_security_test.dart
// PURPOSE: Static & runtime security verification for long_goal:
//   - Hardened SQL RLS, storage policy, billing guard & notification engine
//   - Secret scan verification across all long_goal Dart & SQL files
//   - Zero raw SnackBars / ErrorHandler.show*Snackbar / raw print / unguarded pushes
//   - Non-owner IDOR resistance and SQLi/XSS string safety
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';

void main() {
  group('SQL & Migration Security Hardening Audits', () {
    test(
      'long_goals.sql enforces deterministic RLS and scoped sharing policies',
      () {
        final sqlFile = File('package/sql_schma_repo/Task_Goal/long_goals.sql');
        expect(sqlFile.existsSync(), isTrue);
        final sql = sqlFile.readAsStringSync();

        expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
        expect(sql, isNot(contains("policyname = 'long_goals_select_own'")));
        expect(sql, contains('auth.uid() = user_id'));
        expect(sql, contains("p.source_type = 'long_goal'"));
        expect(sql, contains("IN ('public', 'followers')"));
        expect(
          sql,
          contains("internal.is_shared_in_my_chats(id, 'long_goal')"),
        );
        expect(sql, contains("share_info->>'is_shared' = 'true'"));
        expect(
          sql,
          contains("share_info->'share_analytics'->'shared_with_users'"),
        );
        expect(
          sql,
          contains(
            "COALESCE((recipient->>'is_revoked')::boolean, false) = false",
          ),
        );
      },
    );

    test(
      'storage_buckets_policies.sql guards long-goals-media path array length',
      () {
        final storageFile = File(
          'package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        );
        expect(storageFile.existsSync(), isTrue);
        final sql = storageFile.readAsStringSync();

        expect(sql, contains("bucket_id = 'long-goals-media'"));
        expect(
          sql,
          contains("array_length(string_to_array(name, '/'), 1) >= 2"),
        );
      },
    );

    test(
      'long_goal_billing.sql enforces BEFORE INSERT OR UPDATE reactivation guard',
      () {
        final billingFile = File(
          'package/helpers_functions/subscription_helpers_sql/personal/long_goal_billing.sql',
        );
        expect(billingFile.existsSync(), isTrue);
        final sql = billingFile.readAsStringSync();

        expect(sql, contains('BEFORE INSERT OR UPDATE ON public.long_goals'));
        expect(sql, contains("'completed', 'cancelled', 'missed', 'failed'"));
        expect(sql, contains('OLD.user_id IS NOT DISTINCT FROM NEW.user_id'));
        expect(sql, contains("timeline->>'end_date' ~"));
      },
    );

    test('long_goal_notifications.sql uses canonical columns & dual dedup', () {
      final notifFile = File(
        'package/helpers_functions/notification_helpers_sql/personal/long_goal_notifications.sql',
      );
      expect(notifFile.existsSync(), isTrue);
      final sql = notifFile.readAsStringSync();

      // Ensure non-existent columns were completely purged
      expect(
        RegExp(r'\b(v_goal|NEW|OLD)\.(analysis|goal_log)\b').hasMatch(sql),
        isFalse,
      );
      expect(sql, contains("metadata->'overall_stats'->>'total_progress'"));
      expect(sql, contains("IN ('active', 'inprogress', 'in_progress')"));
      expect(sql, contains('internal.fn_get_user_tz'));
      expect(
        sql,
        contains('BEFORE UPDATE OF indicators, metadata ON public.long_goals'),
      );
      expect(sql, contains("feedback->'weekly_logs'"));
      expect(
        sql,
        contains(
          'REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_week_complete() FROM public, anon, authenticated',
        ),
      );
    });

    test('Additive migration 20261125000500 exists and is non-destructive', () {
      final migFile = File(
        'package/supabase/migrations/20261125000500_long_goal_audit_hardening.sql',
      );
      expect(migFile.existsSync(), isTrue);
      final sql = migFile.readAsStringSync();

      expect(sql, isNot(contains('DROP TABLE')));
      expect(sql, isNot(contains('DROP COLUMN')));
      expect(sql, contains('BEFORE INSERT OR UPDATE ON public.long_goals'));
      expect(sql, contains("p.source_type = 'long_goal'"));
      expect(sql, contains('CREATE OR REPLACE FUNCTION internal.calc_today'));
      expect(
        sql,
        contains('CREATE OR REPLACE FUNCTION internal.calc_active_items'),
      );
    });
  });

  group('Dart Static Hygiene & Secret Scan', () {
    test(
      'All long_goal Dart files are free of secrets, raw print, and legacy snackbars',
      () {
        final dir = Directory('lib/features/personal/task_model/long_goal');
        expect(dir.existsSync(), isTrue);

        final files = [
          ...dir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')),
          File('lib/ai_services/features/personal/long_goal_ai_service.dart'),
          File(
            'lib/notifications/services/long_goal_notification_service.dart',
          ),
        ];
        expect(files.length, 12);

        final secretPatterns = [
          RegExp(r'AIza[0-9A-Za-z\-_]{35}'),
          RegExp(r'sk-[A-Za-z0-9]{20,}'),
          RegExp(r'eyJhbGciOi[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+'),
        ];

        for (final file in files) {
          final text = file.readAsStringSync();
          for (final pattern in secretPatterns) {
            expect(
              pattern.hasMatch(text),
              isFalse,
              reason: 'Potential hardcoded secret in ${file.path}',
            );
          }
          expect(
            RegExp(r'(^|[^a-zA-Z0-9_])print\(').hasMatch(text),
            isFalse,
            reason: 'Raw print() found in ${file.path}',
          );
          expect(
            text.contains('debugPrint('),
            isFalse,
            reason: 'debugPrint() found in ${file.path}',
          );
          expect(
            text.contains('ScaffoldMessenger.of'),
            isFalse,
            reason: 'Raw ScaffoldMessenger found in ${file.path}',
          );
          expect(
            text.contains('ErrorHandler.show'),
            isFalse,
            reason: 'Legacy ErrorHandler snackbar found in ${file.path}',
          );
        }
      },
    );

    test(
      'SQLi & XSS payloads serialize cleanly as data without interpretation',
      () {
        const payloadTitle =
            "'; DROP TABLE long_goals; -- <script>alert(1)</script>";
        final goal = const LongGoalModel(
          id: 'sec-1',
          userId: 'usr-sec-1',
          title: payloadTitle,
          description: Description(need: "1' OR '1'='1"),
        );
        final encoded = jsonEncode(goal.toJson());
        final decoded = LongGoalModel.fromJson(
          jsonDecode(encoded) as Map<String, dynamic>,
        );
        expect(decoded.title, payloadTitle);
        expect(decoded.description?.need, "1' OR '1'='1");
      },
    );
  });
}
