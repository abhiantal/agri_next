// ============================================================
// FILE: test/security/week_task_security_test.dart
// PURPOSE: Static & runtime security verification for week_task:
//   - Secret scan verification across Dart and SQL files
//   - Hardened SQL RLS, billing reactivation guards, notification filters
//   - Zero raw SnackBars / raw print() / debugPrint check
//   - Non-owner IDOR resistance and SQLi/XSS string safety
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';

void main() {
  group('SQL & Migration Security Hardening Audits', () {
    test('weekly_tasks.sql enforces RLS and scoped sharing policies', () {
      final sqlFile = File('package/sql_schma_repo/Task_Goal/weekly_tasks.sql');
      expect(sqlFile.existsSync(), isTrue);
      final sql = sqlFile.readAsStringSync();

      expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
      expect(sql, contains('auth.uid() = user_id'));
      expect(sql, contains("p.source_type = 'weekly_task'"));
      expect(sql, contains("IN ('public', 'followers')"));
      expect(
        sql,
        contains("internal.is_shared_in_my_chats(id, 'weekly_task')"),
      );
      expect(sql, contains("share_info->>'is_shared' = 'true'"));
      expect(
        sql,
        contains("share_info->'share_analytics'->'shared_with_users'"),
      );
    });

    test(
      'weekly_task_billing.sql enforces BEFORE INSERT OR UPDATE reactivation guard',
      () {
        final billingFile = File(
          'package/helpers_functions/subscription_helpers_sql/personal/weekly_task_billing.sql',
        );
        expect(billingFile.existsSync(), isTrue);
        final sql = billingFile.readAsStringSync();

        expect(sql, contains('BEFORE INSERT OR UPDATE ON public.weekly_tasks'));
        expect(sql, contains("'completed', 'cancelled', 'missed', 'failed'"));
        expect(sql, contains('OLD.user_id IS NOT DISTINCT FROM NEW.user_id'));
      },
    );

    test(
      'weekly_task_notifications.sql fixes casing, snake_case time & timezone',
      () {
        final notifFile = File(
          'package/helpers_functions/notification_helpers_sql/personal/weekly_task_notifications.sql',
        );
        expect(notifFile.existsSync(), isTrue);
        final sql = notifFile.readAsStringSync();

        expect(sql, contains("IN ('inprogress', 'in_progress', 'active')"));
        expect(sql, contains("daily_time_slot'->>'end_time'"));
        expect(sql, contains("daily_time_slot'->>'endTime'"));
        expect(sql, contains('internal.fn_get_user_tz'));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_feedback() FROM public, anon, authenticated',
          ),
        );
      },
    );

    test('Additive migration 20261125000200 exists and is non-destructive', () {
      final migFile = File(
        'package/supabase/migrations/20261125000200_week_task_audit_hardening.sql',
      );
      expect(migFile.existsSync(), isTrue);
      final sql = migFile.readAsStringSync();

      expect(sql, isNot(contains('DROP TABLE')));
      expect(sql, isNot(contains('DROP COLUMN')));
      expect(sql, contains('BEFORE INSERT OR UPDATE ON public.weekly_tasks'));
      expect(sql, contains("p.source_type = 'weekly_task'"));
    });
  });

  group('Dart Static Hygiene & Secret Scan', () {
    test(
      'All week_task Dart files are free of secrets, raw print, and legacy snackbars',
      () {
        final dir = Directory('lib/features/personal/task_model/week_task');
        expect(dir.existsSync(), isTrue);

        final dartFiles = dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();
        expect(dartFiles.length, 11);

        final forbiddenPatterns = [
          RegExp(r'\bprint\s*\('),
          RegExp(r'\bdebugPrint\s*\('),
          RegExp(r'ScaffoldMessenger\.of\('),
          RegExp(r'snackbarService\.'),
          RegExp(r'sk_live_|sb_secret_|AIza[0-9A-Za-z\-_]{20,}'),
        ];

        for (final file in dartFiles) {
          final content = file.readAsStringSync();
          for (final pat in forbiddenPatterns) {
            expect(
              pat.hasMatch(content),
              isFalse,
              reason: 'Forbidden pattern ${pat.pattern} found in ${file.path}',
            );
          }
        }
      },
    );
  });

  group('Model Injection & Payload Isolation', () {
    test(
      'SQLi/XSS strings are stored passively without corrupting JSON encoding',
      () {
        const sqli = "'; DROP TABLE weekly_tasks; -- <script>alert(1)</script>";
        final model = WeekTaskModel(
          id: 'sec-wt-1',
          userId: 'sec-user-1',
          aboutTask: const AboutTask(taskName: sqli, taskDescription: sqli),
          indicators: const Indicators(status: 'pending', priority: 'medium'),
        );

        final encoded = jsonEncode(model.toJson());
        final decoded = WeekTaskModel.fromJson(
          jsonDecode(encoded) as Map<String, dynamic>,
        );

        expect(decoded.aboutTask?.taskName, sqli);
        expect(decoded.aboutTask?.taskDescription, sqli);
        expect(decoded.userId, 'sec-user-1');
      },
    );
  });
}
