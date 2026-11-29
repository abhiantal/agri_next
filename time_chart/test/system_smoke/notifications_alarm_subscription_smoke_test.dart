import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_tts_messages.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';

void main() {
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Notifications, Alarm & Subscription System Smoke Tests', () {
    test('All audited Dart modules & backend SQL/Edge artifacts exist', () {
      final requiredPaths = <String>[
        '$projectRoot/package/supabase/migrations/20261126000100_notifications_alarm_subscription_audit_hardening.sql',
        '$projectRoot/package/helpers_functions/subscription_helpers_sql/system/subscription_anti_tamper_guard.sql',
        '$projectRoot/package/helpers_functions/subscription_helpers_sql/system/subscription_squad_management.sql',
        '$projectRoot/package/helpers_functions/subscription_helpers_sql/system/subscription_tier_resolver.sql',
        '$projectRoot/package/helpers_functions/subscription_helpers_sql/social_chats/post_billing.sql',
        '$projectRoot/package/helpers_functions/notification_helpers_sql/system/notification_cron_jobs.sql',
        '$projectRoot/package/helpers_functions/notification_helpers_sql/system/subscription_notifications.sql',
        '$projectRoot/package/sql_schma_repo/Notification/notification_queue.sql',
        '$projectRoot/package/sql_schma_repo/Notification/notifications.sql',
        '$projectRoot/package/sql_schma_repo/Notification/fcm_tokens.sql',
        '$projectRoot/package/sql_schma_repo/Core/payment_transactions.sql',
        '$projectRoot/package/sql_schma_repo/Core/gamified_rewards.sql',
        '$projectRoot/package/supabase_edge_functions/notifications/_shared/fcm.ts',
        '$projectRoot/package/supabase_edge_functions/razorpay/create-razorpay-order/index.ts',
        '$projectRoot/package/supabase_edge_functions/razorpay/verify-razorpay-payment/index.ts',
        '$projectRoot/package/supabase_edge_functions/razorpay/razorpay-webhook/index.ts',
        '$projectRoot/lib/notifiations_alarm/alarm_manager_service.dart',
        '$projectRoot/lib/notifications/core/firebase_notification_core.dart',
        '$projectRoot/lib/subscription/services/subscription_service.dart',
        '$projectRoot/lib/subscription/services/squad_service.dart',
      ];

      for (final path in requiredPaths) {
        expect(File(path).existsSync(), isTrue, reason: 'Missing $path');
      }
    });

    test(
      'Zero banned snackbar, logger, or ErrorHandler calls in audited Flutter modules',
      () {
        final dirs = [
          Directory('$projectRoot/lib/notifiations_alarm'),
          Directory('$projectRoot/lib/notifications'),
          Directory('$projectRoot/lib/subscription'),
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
                      'Banned pattern ${pattern.pattern} in ${entity.path}:${i + 1}: $line',
                );
              }
            }
          }
        }

        expect(scannedFiles, greaterThanOrEqualTo(39));
      },
    );

    test(
      'Every NotificationType resolves copy, TTS, and alarm module without throwing',
      () {
        for (final type in NotificationType.values) {
          final copy = NotificationContentBuilder.build(
            typeValue: type.value,
            itemName: 'Smoke Test Item',
          );
          final tts = NotificationTtsMessages.getStrings(
            typeValue: type.value,
            title: 'Smoke Test Item',
            body: 'Test notification body.',
          );
          final module = AlarmController.getModuleForType(type.value);

          expect(copy.title, isNotEmpty);
          expect(tts.spokenBody, isNotEmpty);
          expect(module, isNotEmpty);
        }

        expect(PlanCardData.getAllPlans().length, greaterThanOrEqualTo(7));
        expect(GamifiedRewardInfo.getAllRewards().length, 2);
      },
    );
  });
}
