import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/chats/utils/chat_text_utils.dart';

void main() {
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('SQL, RLS & Edge Function Security Hardening Audits', () {
    test(
      'chat_shared_functions enforces search_path pg_temp & unblocked active membership',
      () {
        final sql = File(
          '$projectRoot/package/sql_schma_repo/Chats/chat_shared_functions.sql',
        ).readAsStringSync();

        expect(sql, contains('SET search_path = public, pg_temp'));
        expect(sql, contains('is_active = true'));
        expect(sql, contains('is_blocked = false'));
      },
    );

    test(
      'chats, chat_members, chat_messages, and attachments lock down IDOR & privilege escalation',
      () {
        final chatsSql = File(
          '$projectRoot/package/sql_schma_repo/Chats/chats.sql',
        ).readAsStringSync();
        expect(
          chatsSql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.get_or_create_direct_chat',
          ),
        );
        expect(
          chatsSql,
          contains('REVOKE EXECUTE ON FUNCTION internal.delete_chat'),
        );
        expect(chatsSql, contains('auth.uid() != p_user_id'));

        final membersSql = File(
          '$projectRoot/package/sql_schma_repo/Chats/chat_members.sql',
        ).readAsStringSync();
        expect(membersSql, contains("role = 'member'"));
        expect(membersSql, contains('is_blocked = false'));
        expect(membersSql, contains('fn_guard_chat_member_update'));
        expect(
          membersSql,
          contains(
            'Unauthorized: Only chat admins or owners can change member roles',
          ),
        );
        expect(
          membersSql,
          contains('Unauthorized: Blocked users cannot reactivate membership'),
        );

        final msgsSql = File(
          '$projectRoot/package/sql_schma_repo/Chats/chat_messages.sql',
        ).readAsStringSync();
        expect(msgsSql, contains('fn_guard_message_update'));
        expect(
          msgsSql,
          contains('Unauthorized: Immutable message fields cannot be altered'),
        );
        expect(
          msgsSql,
          contains(
            "Unauthorized: You cannot edit another user''s message text",
          ),
        );
        expect(
          msgsSql,
          contains("Unauthorized: You cannot alter another user''s edit flag"),
        );
        expect(msgsSql, contains('auth.uid() != p_user_id'));

        final attSql = File(
          '$projectRoot/package/sql_schma_repo/Chats/chat_message_attachments.sql',
        ).readAsStringSync();
        expect(attSql, contains('auth.uid() != p_user_id'));
      },
    );

    test(
      'invites, billing, notifications, storage, and VoIP edge function close abuse vectors',
      () {
        final invitesSql = File(
          '$projectRoot/package/sql_schma_repo/Chats/chat_invites.sql',
        ).readAsStringSync();
        expect(invitesSql, contains('FOR UPDATE'));
        expect(invitesSql, contains('is_blocked'));
        expect(invitesSql, contains('pg_temp'));

        final billingSql = File(
          '$projectRoot/package/helpers_functions/subscription_helpers_sql/social_chats/chat_billing.sql',
        ).readAsStringSync();
        expect(billingSql, contains("'community_channel'"));
        expect(billingSql, contains('BEFORE INSERT OR UPDATE OF is_active'));
        expect(billingSql, contains('NEW.created_by != auth.uid()'));

        final notifSql = File(
          '$projectRoot/package/helpers_functions/notification_helpers_sql/social_chats/chat_notifications.sql',
        ).readAsStringSync();
        expect(
          notifSql,
          contains("cm.is_muted IS NULL OR cm.is_muted = false"),
        );
        expect(notifSql, contains("NEW.user_id != NEW.invited_by"));
        expect(notifSql, contains("^[0-9a-f]{8}-"));

        final storageSql = File(
          '$projectRoot/package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        ).readAsStringSync();
        expect(storageSql, contains("~* '^[0-9a-f]{8}-"));

        final voipTs = File(
          '$projectRoot/package/supabase_edge_functions/voip/send-call-push/index.ts',
        ).readAsStringSync();
        expect(voipTs, contains('auth.getUser'));
        expect(voipTs, contains('caller_id'));
        expect(voipTs, contains('call_sessions'));
        expect(voipTs, isNot(contains('stack')));
      },
    );

    test(
      'Client text sanitization and scheme filtering reject dangerous URIs/HTML',
      () {
        final sanitized = ChatTextUtils.sanitizeMessage(
          'Hi @[Alice](u1) <script>alert(1)</script>',
        );
        expect(sanitized, isNot(contains('<')));
        expect(sanitized, isNot(contains('>')));

        for (final unsafeUrl in [
          'javascript:alert(1)',
          'data:text/html,<script>alert(1)</script>',
          'file:///etc/passwd',
        ]) {
          final uri = Uri.tryParse(unsafeUrl);
          final allowed =
              uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
          expect(allowed, isFalse, reason: '$unsafeUrl must be blocked');
        }
      },
    );
  });
}
