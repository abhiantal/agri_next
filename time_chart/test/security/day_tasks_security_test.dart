// ============================================================
// FILE: test/security/day_tasks_security_test.dart
// PURPOSE: Static & runtime security verification for day_tasks:
//   - Secret scan verification across Dart files
//   - Hardened SQL RLS, billing limits, notification idempotency & penalty
//   - Performance analytics unguarded task_date cast regression guard
//   - Additive migration non-destructive check
//   - Zero legacy snackbars / raw print() / debugPrint check
//   - SQLi/XSS string safety across JSON serialization
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';

void main() {
  group('SQL & Migration Security Hardening Audits', () {
    test('day_tasks.sql enforces RLS and scoped sharing policies', () {
      final sqlFile = File('package/sql_schma_repo/Task_Goal/day_tasks.sql');
      expect(sqlFile.existsSync(), isTrue);
      final sql = sqlFile.readAsStringSync();

      expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
      expect(sql, contains('DROP POLICY IF EXISTS'));
      expect(sql, contains('auth.uid() = user_id'));
      expect(sql, contains("p.source_type = 'day_task'"));
      expect(sql, contains("IN ('public', 'followers')"));
      expect(sql, contains("internal.is_shared_in_my_chats(id, 'day_task')"));
      expect(
        sql,
        contains("share_info->'share_analytics'->'shared_with_users'"),
      );
      expect(sql, contains("recipient->>'is_revoked'"));
    });

    test('day_task_billing.sql enforces Free 10/week trigger guard', () {
      final billingFile = File(
        'package/helpers_functions/subscription_helpers_sql/personal/day_task_billing.sql',
      );
      expect(billingFile.existsSync(), isTrue);
      final sql = billingFile.readAsStringSync();

      expect(sql, contains('BEFORE INSERT ON public.day_tasks'));
      expect(sql, contains("date_trunc('week'"));
      expect(sql, contains('fn_get_user_tz'));
      expect(sql, contains('v_tasks_this_week >= 10'));
    });

    test(
      'day_task_notifications.sql enforces idempotency, 5pt/hr overdue & AI penalty check',
      () {
        final notifFile = File(
          'package/helpers_functions/notification_helpers_sql/personal/day_task_notifications.sql',
        );
        expect(notifFile.existsSync(), isTrue);
        final sql = notifFile.readAsStringSync();

        expect(sql, contains('FROM public.notifications'));
        expect(sql, contains('FROM public.notification_queue'));
        expect(sql, contains('v_hours_overdue * 5'));
        expect(
          sql,
          contains(
            r"COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'",
          ),
        );
        expect(sql, contains("metadata->'penalty'->>'ai_penalty_applied'"));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_feedback() FROM public, anon, authenticated',
          ),
        );
      },
    );

    test(
      'performance_analytics.sql has zero unguarded direct task_date::date casts',
      () {
        final perfFile = File(
          'package/sql_schma_repo/Analytics/performance_analytics.sql',
        );
        expect(perfFile.existsSync(), isTrue);
        final sql = perfFile.readAsStringSync();

        expect(sql.contains("task_date')::date"), isFalse);
        expect(
          sql,
          contains("(SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date"),
        );
      },
    );

    test('Additive migration 20261125000300 exists and is non-destructive', () {
      final migFile = File(
        'package/supabase/migrations/20261125000300_day_tasks_audit_hardening.sql',
      );
      expect(migFile.existsSync(), isTrue);
      final sql = migFile.readAsStringSync();

      expect(sql, isNot(contains('DROP TABLE')));
      expect(sql, isNot(contains('DROP COLUMN')));
      expect(sql, isNot(contains('TRUNCATE')));
      expect(sql, contains("p.source_type = 'day_task'"));
      expect(sql, contains("metadata->'penalty'->>'ai_penalty_applied'"));
    });
  });

  group('Dart Static Hygiene & Secret Scan', () {
    test(
      'All day_tasks Dart files are free of secrets, raw print, and legacy snackbars',
      () {
        final dir = Directory('lib/features/personal/task_model/day_tasks');
        expect(dir.existsSync(), isTrue);

        final dartFiles = dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();
        expect(dartFiles.length, 10);

        final forbiddenPatterns = [
          RegExp(r'\bprint\s*\('),
          RegExp(r'\bdebugPrint\s*\('),
          RegExp(r'ScaffoldMessenger\.of\('),
          RegExp(r'snackbarService\.'),
          RegExp(r'ErrorHandler\.showErrorSnackbar'),
          RegExp(r'sk_live_|sb_secret_|AIza[0-9A-Za-z\-_]{20,}|eyJhbGci'),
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
        const sqli = "'; DROP TABLE day_tasks; -- <script>alert(1)</script>";
        final model = DayTaskModel(
          id: 'sec-dt-1',
          userId: 'sec-user-1',
          categoryId: '',
          categoryType: 'Work',
          subTypes: 'Security',
          aboutTask: AboutTask(taskName: sqli, taskDescription: sqli),
          indicators: Indicators(status: 'pending', priority: 'medium'),
          timeline: Timeline(
            taskDate: '2026-06-15',
            startingTime: DateTime(2026, 6, 15, 9, 0),
            endingTime: DateTime(2026, 6, 15, 10, 0),
            overdue: false,
          ),
          feedback: Feedback(),
          metadata: Metadata(
            progress: 0,
            pointsEarned: 0,
            rating: 0.0,
            taskColor: '#667EEA',
            isComplete: false,
          ),
          socialInfo: DayTaskSocialInfo(isPosted: false),
          shareInfo: const DayTaskShareInfo(isShared: false),
          createdAt: DateTime(2026, 6, 15),
          updatedAt: DateTime(2026, 6, 15),
        );

        final encoded = jsonEncode(model.toJson());
        final decoded = DayTaskModel.fromJson(
          jsonDecode(encoded) as Map<String, dynamic>,
        );

        expect(decoded.aboutTask.taskName, sqli);
        expect(decoded.aboutTask.taskDescription, sqli);
        expect(decoded.userId, 'sec-user-1');
      },
    );
  });
}
