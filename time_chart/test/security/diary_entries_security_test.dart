// ============================================================
// FILE: test/security/diary_entries_security_test.dart
// PURPOSE: Static & runtime security verification for diary_entries:
//   - Secret scan & static hygiene across all 10 diary_model Dart files,
//     diary_notification_service.dart & diary_ai_service.dart
//   - Hardened SQL RLS, empty word_count guard, notification idempotency,
//     billing timezone alignment, storage bucket path length guard
//   - Additive migration non-destructive verification
//   - SQLi/XSS string safety across JSON serialization
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';

void main() {
  group('SQL & Migration Security Hardening Audits', () {
    test(
      'diary_entries.sql enforces RLS, scoped sharing, and empty word_count guard',
      () {
        final sqlFile = File(
          'package/sql_schma_repo/Task_Goal/diary_entries.sql',
        );
        expect(sqlFile.existsSync(), isTrue);
        final sql = sqlFile.readAsStringSync();

        expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
        expect(sql, contains('DROP POLICY IF EXISTS'));
        expect(sql, contains('auth.uid() = user_id'));
        expect(sql, contains("p.post_type = 'diary_entry'"));
        expect(sql, contains("IN ('public', 'followers')"));
        expect(
          sql,
          contains("internal.is_shared_in_my_chats(id, 'diary_entry')"),
        );
        expect(
          sql,
          contains("share_info->'share_analytics'->'shared_with_users'"),
        );
        expect(sql, contains("recipient->>'is_revoked'"));
        expect(
          sql,
          contains('IF v_trimmed_text = \'\' OR NEW.content IS NULL THEN'),
        );
        expect(sql, contains('6 RLS policies'));
      },
    );

    test(
      'diary_billing.sql enforces Free 15/month trigger guard using user TZ',
      () {
        final billingFile = File(
          'package/helpers_functions/subscription_helpers_sql/personal/diary_billing.sql',
        );
        expect(billingFile.existsSync(), isTrue);
        final sql = billingFile.readAsStringSync();

        expect(sql, contains('BEFORE INSERT ON public.diary_entries'));
        expect(sql, contains('internal.fn_get_user_tz(NEW.user_id)'));
        expect(sql, contains('v_entry_count >= 15'));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() FROM PUBLIC, anon',
          ),
        );
      },
    );

    test(
      'diary_notifications.sql enforces dual queue+inbox dedup & regex cast guards',
      () {
        final notifFile = File(
          'package/helpers_functions/notification_helpers_sql/personal/diary_notifications.sql',
        );
        expect(notifFile.existsSync(), isTrue);
        final sql = notifFile.readAsStringSync();

        expect(sql, contains('FROM public.notification_queue'));
        expect(sql, contains('FROM public.notifications'));
        expect(sql, contains(r"~ '^\d+$'"));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_evening_reminder() FROM public, anon, authenticated',
          ),
        );
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_locked_soon() FROM public, anon, authenticated',
          ),
        );
      },
    );

    test(
      'storage_buckets_policies.sql guards diary-media path depth before array indexing',
      () {
        final storageFile = File(
          'package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        );
        expect(storageFile.existsSync(), isTrue);
        final sql = storageFile.readAsStringSync();

        expect(sql, contains("bucket_id = 'diary-media'"));
        expect(
          sql,
          contains("array_length(string_to_array(name, '/'), 1) >= 2"),
        );
      },
    );

    test(
      'Additive migration 20261125000400 exists and is strictly non-destructive',
      () {
        final migFile = File(
          'package/supabase/migrations/20261125000400_diary_entries_audit_hardening.sql',
        );
        expect(migFile.existsSync(), isTrue);
        final sql = migFile.readAsStringSync();

        expect(sql, isNot(contains('DROP TABLE')));
        expect(sql, isNot(contains('DROP COLUMN')));
        expect(sql, isNot(contains('TRUNCATE')));
        expect(sql, isNot(contains('DELETE FROM')));
        expect(sql, contains("p.post_type = 'diary_entry'"));
        expect(sql, contains('FROM public.notifications'));
      },
    );
  });

  group('Dart Static Hygiene & Secret Scan', () {
    test(
      'All Diary Dart files are free of secrets, raw print, and legacy snackbars',
      () {
        final dir = Directory('lib/features/personal/diary_model');
        expect(dir.existsSync(), isTrue);

        final dartFiles = <File>[
          ...dir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')),
          File('lib/notifications/services/diary_notification_service.dart'),
          File('lib/ai_services/features/personal/diary_ai_service.dart'),
        ];
        expect(dartFiles.length, 12);

        final forbiddenPatterns = [
          RegExp(r'\bprint\s*\('),
          RegExp(r'\bdebugPrint\s*\('),
          RegExp(r'ScaffoldMessenger\.of\('),
          RegExp(r'snackbarService\.'),
          RegExp(r'ErrorHandler\.show(Error|Success|Warning|Info)Snackbar'),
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
    test('SQLi/XSS payloads remain inert strings through JSON round-trip', () {
      const malicious =
          "'; DROP TABLE diary_entries; -- <script>alert('xss')</script>";
      final entry = DiaryEntryModel(
        id: 'sec-diary-1',
        userId: 'sec-user-1',
        entryDate: DateTime(2026, 11, 25),
        title: malicious,
        content: DiaryContent(
          feedbackText: malicious,
          keyLearnings: const [malicious],
        ),
        createdAt: DateTime(2026, 11, 25),
        updatedAt: DateTime(2026, 11, 25),
      );

      final encoded = jsonEncode(entry.toJson());
      final decoded = DiaryEntryModel.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );

      expect(decoded.title, malicious);
      expect(decoded.content?.feedbackText, malicious);
      expect(decoded.content?.keyLearnings, [malicious]);
    });
  });
}
