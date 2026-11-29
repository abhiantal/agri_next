import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Nova Chat Bot & Chats System Smoke Tests', () {
    test('All hardened SQL and Edge Function artifacts exist offline', () {
      final requiredBackendFiles = <String>[
        '$projectRoot/package/supabase/migrations/20261125000900_nova_chat_bot_chats_audit_hardening.sql',
        '$projectRoot/package/sql_schma_repo/Chats/chat_shared_functions.sql',
        '$projectRoot/package/sql_schma_repo/Chats/chats.sql',
        '$projectRoot/package/sql_schma_repo/Chats/chat_members.sql',
        '$projectRoot/package/sql_schma_repo/Chats/chat_messages.sql',
        '$projectRoot/package/sql_schma_repo/Chats/chat_message_attachments.sql',
        '$projectRoot/package/sql_schma_repo/Chats/chat_invites.sql',
        '$projectRoot/package/sql_schma_repo/Chats/community_reports.sql',
        '$projectRoot/package/helpers_functions/subscription_helpers_sql/social_chats/chat_billing.sql',
        '$projectRoot/package/helpers_functions/notification_helpers_sql/social_chats/chat_notifications.sql',
        '$projectRoot/package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        '$projectRoot/package/supabase_edge_functions/voip/send-call-push/index.ts',
      ];

      for (final path in requiredBackendFiles) {
        expect(File(path).existsSync(), isTrue, reason: 'Missing $path');
      }

      final migrationSql = File(requiredBackendFiles.first).readAsStringSync();
      expect(migrationSql, contains('community_channel'));
      expect(migrationSql, contains('FOR UPDATE'));
      expect(migrationSql, contains('pg_temp'));
      expect(migrationSql, contains('is_blocked = false'));

      final edgeTs = File(requiredBackendFiles.last).readAsStringSync();
      expect(edgeTs, contains('auth.getUser'));
      expect(edgeTs, contains('call_sessions'));
    });

    test(
      'Zero banned snackbar, logger, or ErrorHandler calls in module code',
      () {
        final dirs = [
          Directory('$projectRoot/lib/features/nova_chat_bot'),
          Directory('$projectRoot/lib/features/chats'),
        ];
        final banned = [
          RegExp(r'\bErrorHandler\b'),
          RegExp(r'\bScaffoldMessenger\b'),
          RegExp(r'\bshowSnackBar\b'),
          RegExp(r'\bSnackBar\('),
          RegExp(r'\bsnackbarService\b'),
          RegExp(r'(^|[^\w.])print\('),
          RegExp(r'\bdebugPrint\('),
        ];

        int scannedFiles = 0;
        for (final dir in dirs) {
          expect(dir.existsSync(), isTrue);
          for (final entity in dir.listSync(recursive: true)) {
            if (entity is! File || !entity.path.endsWith('.dart')) continue;
            scannedFiles++;
            final lines = entity.readAsLinesSync();
            for (var i = 0; i < lines.length; i++) {
              final line = lines[i].trim();
              if (line.startsWith('//') || line.startsWith('///')) continue;
              for (final pattern in banned) {
                expect(
                  pattern.hasMatch(line),
                  isFalse,
                  reason:
                      'Banned pattern ${pattern.pattern} found in ${entity.path}:${i + 1}: $line',
                );
              }
            }
          }
        }
        expect(scannedFiles, greaterThanOrEqualTo(117));
      },
    );
  });
}
