import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const webRootPath = r'D:\time_chart_websit\NextGen_TimeChart';
  const backendRootPath = r'D:\flutter_projects\time_chart\package';

  final webRoot = Directory(webRootPath);
  final backendRoot = Directory(backendRootPath);

  group('NextGen_TimeChart <-> Backend SQL & Edge Function Sync', () {
    test('web and backend directories exist', () {
      expect(webRoot.existsSync(), isTrue);
      expect(backendRoot.existsSync(), isTrue);
    });

    test('public web RPCs match SQL schema and post-sync grants', () {
      final accountJs = File('$webRootPath/src/js/pages/account.js').readAsStringSync();
      final feedbackJs = File('$webRootPath/src/js/pages/feedback.js').readAsStringSync();
      final deleteJs = File('$webRootPath/src/js/pages/delete-account.js').readAsStringSync();

      final publicWebGrants = File('$backendRootPath/sql_schma_repo/Data/public_web_grants.sql').readAsStringSync();
      final appFeedbackSql = File('$backendRootPath/sql_schma_repo/feedback_categories/app_feedback.sql').readAsStringSync();
      final userProfilesSql = File('$backendRootPath/sql_schma_repo/Core/user_profiles.sql').readAsStringSync();
      final rewardsSql = File('$backendRootPath/sql_schma_repo/Core/gamified_rewards.sql').readAsStringSync();
      final clearDataSql = File('$backendRootPath/sql_schma_repo/Data/clear_user_data.sql').readAsStringSync();
      final deleteOwnSql = File('$backendRootPath/sql_schma_repo/Data/delete_own_account.sql').readAsStringSync();

      // Feedback RPC name & exact parameter keys
      expect(feedbackJs, contains('/rest/v1/rpc/submit_web_feedback'));
      expect(feedbackJs, contains('p_category'));
      expect(feedbackJs, contains('p_rating'));
      expect(feedbackJs, contains('p_description'));
      expect(appFeedbackSql, contains('CREATE OR REPLACE FUNCTION public.submit_web_feedback'));
      expect(publicWebGrants, contains('GRANT EXECUTE ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) TO anon, authenticated'));

      // Username availability RPC & grants
      expect(accountJs, contains('/rest/v1/rpc/check_username_available'));
      expect(userProfilesSql, contains('CREATE OR REPLACE FUNCTION public.check_username_available'));
      expect(publicWebGrants, contains('GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO anon, authenticated'));

      // Referral RPCs
      expect(accountJs, contains('/rest/v1/rpc/fn_get_referral_info'));
      expect(accountJs, contains('/rest/v1/rpc/fn_apply_referral_code'));
      expect(rewardsSql, contains("'fn_get_referral_info'"));
      expect(rewardsSql, contains('CREATE OR REPLACE FUNCTION public.fn_apply_referral_code'));

      // Data clear & account delete RPCs (restricted from anon)
      expect(deleteJs, contains('/rest/v1/rpc/clear_user_data'));
      expect(deleteJs, contains('/rest/v1/rpc/delete_own_account'));
      expect(clearDataSql, contains('GRANT EXECUTE ON FUNCTION public.clear_user_data() TO authenticated'));
      expect(deleteOwnSql, contains('GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated'));
    });

    test('Razorpay web checkout enforces authenticated JWT order creation and verification', () {
      final linksJs = File('$webRootPath/src/js/core/links.js').readAsStringSync();
      final pricingJs = File('$webRootPath/src/js/components/pricing.js').readAsStringSync();
      final createOrderTs = File('$backendRootPath/supabase_edge_functions/razorpay/create-razorpay-order/index.ts').readAsStringSync();
      final verifyPaymentTs = File('$backendRootPath/supabase_edge_functions/razorpay/verify-razorpay-payment/index.ts').readAsStringSync();

      expect(linksJs, contains('/functions/v1/create-razorpay-order'));
      expect(linksJs, contains('/functions/v1/verify-razorpay-payment'));
      expect(pricingJs, contains('ensureFreshSession'));
      expect(pricingJs, contains('supabaseHeaders(session.access_token)'));
      expect(pricingJs, isNot(contains('falling back to direct checkout')));
      expect(createOrderTs, contains('auth.getUser'));
      expect(verifyPaymentTs, contains('auth.getUser'));
    });

    test('zero service_role or private secrets are present inside web repository', () {
      final secretPattern = RegExp(
        r'(eyJhbGci[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]*InJvbGUiOiJzZXJ2aWNlX3JvbGUi|rzp_live_[A-Za-z0-9]{6,}|-----BEGIN (?:RSA |EC )?PRIVATE KEY-----|POSTGRES_PASSWORD\s*=)',
      );
      for (final sub in ['src', 'pages']) {
        final dir = Directory('$webRootPath/$sub');
        for (final entity in dir.listSync(recursive: true).whereType<File>()) {
          if (entity.path.endsWith('.js') || entity.path.endsWith('.html') || entity.path.endsWith('.css')) {
            final content = entity.readAsStringSync();
            expect(secretPattern.hasMatch(content), isFalse, reason: 'Unexpected secret string in ${entity.path}');
          }
        }
      }
      final indexHtml = File('$webRootPath/index.html').readAsStringSync();
      expect(secretPattern.hasMatch(indexHtml), isFalse);
    });

    test('website uses Google Play Store redirect without shipping any APK files', () {
      final downloadsDir = Directory('$webRootPath/downloads');
      expect(downloadsDir.existsSync(), isFalse);

      final linksJs = File('$webRootPath/src/js/core/links.js').readAsStringSync();
      final appLinksDart = File(r'D:\flutter_projects\time_chart\lib\core\constants\app_links.dart').readAsStringSync();
      final playStoreUrl = 'https://play.google.com/store/apps/details?id=com.timechart.app';
      expect(linksJs, contains(playStoreUrl));
      expect(appLinksDart, contains(playStoreUrl));

      for (final file in webRoot.listSync(recursive: true).whereType<File>()) {
        if (file.path.contains(r'\.git\')) continue;
        expect(file.path.toLowerCase().endsWith('.apk'), isFalse, reason: 'APK file found in web root: ${file.path}');
        if (file.path.endsWith('.html')) {
          expect(RegExp(r'\.apk', caseSensitive: false).hasMatch(file.readAsStringSync()), isFalse, reason: 'APK reference in ${file.path}');
        }
      }

      final agriEnvFile = File(r'D:\flutter_projects\agri_next\.env');
      if (agriEnvFile.existsSync()) {
        final agriEnv = agriEnvFile.readAsStringSync();
        expect(RegExp(r'(gsk_[0-9A-Za-z]{20,}|sk-proj-[0-9A-Za-z_-]{20,}|AQ\.Ab[0-9A-Za-z_-]{15,})').hasMatch(agriEnv), isFalse);
      }
    });
  });
}
