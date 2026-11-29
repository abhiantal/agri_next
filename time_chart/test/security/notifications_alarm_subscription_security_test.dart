import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Notifications, Alarm & Subscription Security Invariants', () {
    test(
      'Hardened migration & modular SQL lock down profiles, payments, rewards, and notifications',
      () {
        final migrationSql = File(
          '$projectRoot/package/supabase/migrations/20261126000100_notifications_alarm_subscription_audit_hardening.sql',
        ).readAsStringSync();

        expect(migrationSql, contains('fn_subscription_tier_rank'));
        expect(
          migrationSql,
          contains('fn_guard_user_profile_protected_fields'),
        );
        expect(migrationSql, contains('SECURITY INVOKER'));
        expect(
          migrationSql,
          contains('trg_guard_user_profile_protected_fields'),
        );
        expect(migrationSql, contains('fn_add_squad_member'));
        expect(migrationSql, contains('fn_regenerate_squad_code'));
        expect(migrationSql, isNot(contains('notification_logs')));
        expect(migrationSql, contains('OWNER TO postgres'));
        expect(
          migrationSql,
          contains(
            "vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt'",
          ),
        );

        final cronSql = File(
          '$projectRoot/package/helpers_functions/notification_helpers_sql/system/notification_cron_jobs.sql',
        ).readAsStringSync();
        expect(cronSql, isNot(contains('eyJhbGci')));
        expect(cronSql, contains('supabase_service_role_jwt'));

        final paymentsSql = File(
          '$projectRoot/package/sql_schma_repo/Core/payment_transactions.sql',
        ).readAsStringSync();
        expect(
          paymentsSql,
          contains(
            'DROP POLICY IF EXISTS "Users can find active squad by invite code"',
          ),
        );
        expect(
          paymentsSql,
          contains(
            'DROP POLICY IF EXISTS "Squad owner can revert removed member subscription"',
          ),
        );
        expect(
          paymentsSql,
          contains(
            'REVOKE ALL ON TABLE public.payment_transactions FROM PUBLIC, anon',
          ),
        );

        final rewardsSql = File(
          '$projectRoot/package/sql_schma_repo/Core/gamified_rewards.sql',
        ).readAsStringSync();
        expect(
          rewardsSql,
          contains(
            'DROP POLICY IF EXISTS "Authenticated users can lookup referral rewards"',
          ),
        );
        expect(
          rewardsSql,
          contains(
            'DROP POLICY IF EXISTS "Referral reward can upgrade referrer profile"',
          ),
        );
        expect(rewardsSql, contains("daily_progress_list'->'daily_feedbacks"));
        expect(rewardsSql, contains('fn_subscription_tier_rank'));

        final notifsSql = File(
          '$projectRoot/package/sql_schma_repo/Notification/notifications.sql',
        ).readAsStringSync();
        expect(notifsSql, contains('IS DISTINCT FROM'));

        final fcmSql = File(
          '$projectRoot/package/sql_schma_repo/Notification/fcm_tokens.sql',
        ).readAsStringSync();
        expect(fcmSql, contains('IS DISTINCT FROM'));
        expect(fcmSql, contains('TO authenticated'));

        final dummyJson = File(
          '$projectRoot/package/helpers_functions/subscription_helpers_sql/dummy_subscription_data.json',
        ).readAsStringSync();
        expect(dummyJson, isNot(contains('@gmail.com')));
      },
    );

    test(
      'Notification Edge Functions enforce service_role JWT & constant-time comparison',
      () {
        final fcmShared = File(
          '$projectRoot/package/supabase_edge_functions/notifications/_shared/fcm.ts',
        ).readAsStringSync();
        expect(fcmShared, contains('constantTimeEqual'));
        expect(fcmShared, contains('isAuthorizedServiceRole'));

        for (final fn in [
          'send-notification/index.ts',
          'task-scheduler/index.ts',
          'test-fcm/index.ts',
        ]) {
          final ts = File(
            '$projectRoot/package/supabase_edge_functions/notifications/$fn',
          ).readAsStringSync();
          expect(ts, contains('isAuthorizedServiceRole'));
          expect(ts, contains('403'));
        }
      },
    );

    test(
      'Razorpay Edge Functions enforce caller JWT, catalog prices, order/payment checks, & deploy JWT verification',
      () {
        final createTs = File(
          '$projectRoot/package/supabase_edge_functions/razorpay/create-razorpay-order/index.ts',
        ).readAsStringSync();
        expect(createTs, contains('auth.getUser'));
        expect(createTs, contains('canonicalUserId'));
        expect(createTs, contains('.gt("amount_inr", 0)'));

        final verifyTs = File(
          '$projectRoot/package/supabase_edge_functions/razorpay/verify-razorpay-payment/index.ts',
        ).readAsStringSync();
        expect(verifyTs, contains('auth.getUser'));
        expect(verifyTs, contains('timingSafeEqual'));
        expect(verifyTs, contains('EXPECTED_PRICES'));
        expect(verifyTs, contains('/v1/orders/'));
        expect(verifyTs, contains('/v1/payments/'));
        expect(verifyTs, contains('paymentData.order_id'));

        final webhookTs = File(
          '$projectRoot/package/supabase_edge_functions/razorpay/razorpay-webhook/index.ts',
        ).readAsStringSync();
        expect(webhookTs, contains('timingSafeEqual'));
        expect(webhookTs, contains('EXPECTED_PRICES'));
        expect(webhookTs, contains('order.notes'));
        expect(webhookTs, contains('existingTx.plan_type !== "boost"'));

        final deployPs1 = File(
          '$projectRoot/package/deployed_scripte/deploy_all_edge_functions.ps1',
        ).readAsStringSync();
        expect(
          deployPs1,
          contains('Name = "create-razorpay-order"; NoJwt = \$false'),
        );
        expect(
          deployPs1,
          contains('Name = "verify-razorpay-payment"; NoJwt = \$false'),
        );
      },
    );

    test(
      'Dart services avoid email lookup, direct privilege writes, anonKey checkouts, and unsafe avatar URIs',
      () {
        final squadDart = File(
          '$projectRoot/lib/subscription/services/squad_service.dart',
        ).readAsStringSync();
        expect(squadDart, isNot(contains('_provisionMemberUltimateAccess')));
        expect(squadDart, isNot(contains(".ilike('email'")));
        expect(squadDart, contains("'fn_add_squad_member'"));
        expect(squadDart, contains("'fn_regenerate_squad_code'"));

        final subDart = File(
          '$projectRoot/lib/subscription/services/subscription_service.dart',
        ).readAsStringSync();
        expect(
          subDart,
          isNot(contains('session?.accessToken ?? EnvConfig.supabaseAnonKey')),
        );
        expect(subDart, contains('has_used_starter_passes_\$userId'));

        final avatarHelper = File(
          '$projectRoot/lib/notifications/core/notification_avatar_helper.dart',
        ).readAsStringSync();
        expect(
          avatarHelper,
          contains("uri.scheme != 'http' && uri.scheme != 'https'"),
        );

        final notifItem = File(
          '$projectRoot/lib/notifications/presentation/widgets/notification_item.dart',
        ).readAsStringSync();
        expect(
          notifItem,
          contains("uri.scheme == 'http' || uri.scheme == 'https'"),
        );

        final alarmScreen = File(
          '$projectRoot/lib/notifiations_alarm/alarm_screen.dart',
        ).readAsStringSync();
        expect(
          alarmScreen,
          contains("uri.scheme == 'http' || uri.scheme == 'https'"),
        );
      },
    );
  });
}
