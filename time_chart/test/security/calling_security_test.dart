import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Calling SQL, Edge Function & Client Security Audit', () {
    test(
      'call_sessions.sql and 20261127000200 migration lock RPC grants, RLS, search_path, and IP signal purge',
      () {
        final baseSql = File(
          'package/sql_schma_repo/Chats/call_sessions.sql',
        ).readAsStringSync();
        final hardeningSql = File(
          'package/supabase/migrations/20261127000200_calling_audit_hardening.sql',
        ).readAsStringSync();

        for (final sql in [baseSql, hardeningSql]) {
          expect(sql, contains('ADD COLUMN IF NOT EXISTS last_heartbeat_at'));
          expect(sql, contains('p_receiver_id IS NULL'));
          expect(sql, contains('REVOKE ALL ON FUNCTION public.call_create'));
          expect(sql, contains('calling-cleanup-stale-calls'));
          expect(
            sql,
            contains(
              'REVOKE ALL ON FUNCTION public.cron_cleanup_stale_calls() FROM PUBLIC, anon, authenticated',
            ),
          );
          expect(
            sql,
            contains(
              'GRANT EXECUTE ON FUNCTION public.cron_cleanup_stale_calls() TO service_role',
            ),
          );
        }

        expect(baseSql, contains('ENABLE ROW LEVEL SECURITY'));
        expect(
          baseSql,
          contains('DELETE FROM public.call_signals WHERE call_id = p_call_id'),
        );
        expect(baseSql, contains('trg_validate_call_session_update'));
        expect(baseSql, contains('SET search_path = public, pg_temp'));
        expect(
          hardeningSql,
          contains('SET search_path = public, internal, pg_temp'),
        );
      },
    );

    test(
      'VoIP Edge Functions enforce JWT verification and call participant checks without exposed secrets',
      () {
        final getIce = File(
          'package/supabase_edge_functions/voip/get-ice-servers/index.ts',
        ).readAsStringSync();
        final sendPush = File(
          'package/supabase_edge_functions/voip/send-call-push/index.ts',
        ).readAsStringSync();

        expect(getIce, contains('supabase.auth.getUser()'));
        expect(getIce, contains('status: 401'));
        expect(getIce, contains('Unable to retrieve ICE configuration'));
        expect(sendPush, contains('supabase.auth.getUser(jwt)'));
        expect(sendPush, contains('authenticatedUserId !== caller_id'));
        expect(sendPush, contains('isAuthorizedParticipant'));
        expect(sendPush, contains('CALL_ALREADY_TERMINATED'));

        final secretPattern = RegExp(
          r'(eyJhbGci|AIza[0-9A-Za-z_-]{20,}|sk_live_|rzp_live_)',
        );
        for (final dirPath in [
          'lib/features/calling',
          'package/supabase_edge_functions/voip',
        ]) {
          for (final entity in Directory(dirPath).listSync(recursive: true)) {
            if (entity is File &&
                (entity.path.endsWith('.dart') ||
                    entity.path.endsWith('.ts'))) {
              final text = entity.readAsStringSync();
              expect(
                secretPattern.hasMatch(text),
                isFalse,
                reason: 'Exposed secret pattern found in ${entity.path}',
              );
            }
          }
        }
      },
    );

    test(
      'CallPermissionService uses theme color tokens and CallSession stops tracks on early dispose',
      () {
        final perm = File(
          'lib/features/calling/services/call_permission_service.dart',
        ).readAsStringSync();
        expect(perm, contains('Theme.of(ctx).colorScheme'));
        expect(perm, isNot(contains('Color(0xFF131B2B)')));

        final session = File(
          'lib/features/calling/services/call_session.dart',
        ).readAsStringSync();
        expect(session, contains('if (_isDisposed) return;'));
        expect(
          session,
          contains('(candidateMap[\'sdpMLineIndex\'] as num?)?.toInt()'),
        );
      },
    );
  });
}
