// ============================================================
// FILE: test/system_smoke/week_task_smoke_test.dart
// PURPOSE: System smoke tests for Weekly Task launch & notification paths:
//   - Deep link resolution via AppRoutes.resolveAppPathToWidget
//   - NotificationContentBuilder & NotificationType channels for all 6 weekly
//     task notification types + subscription_weekly_task_limit_reached
//   - EntitlementGuard tier limits for weekly sprints
//   - WeeklyTaskNotificationService null-safety smoke
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifications/services/weekly_task_notification_service.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Weekly Task Deep Links & Notification Smoke Tests', () {
    test('AppRoutes resolves /task/<id> deep links to TaskDeepLinkLoader', () {
      final widget = AppRoutes.resolveAppPathToWidget('/task/wt-smoke-99');
      expect(widget, isA<TaskDeepLinkLoader>());
    });

    test(
      'All Weekly Task notification types and limit alert generate valid copy',
      () {
        const types = [
          'weekly_task_reminder',
          'weekly_task_started',
          'weekly_task_feedback',
          'weekly_task_deadline',
          'weekly_task_status',
          'weekly_task_week_complete',
          'subscription_weekly_task_limit_reached',
        ];

        for (final typeValue in types) {
          final copy = NotificationContentBuilder.build(
            typeValue: typeValue,
            itemName: 'Deep Work Sprint',
            time: DateTime(2026, 6, 15, 9, 0),
          );
          expect(
            copy.title.trim(),
            isNotEmpty,
            reason: 'Empty title for $typeValue',
          );
          expect(
            copy.body.trim(),
            isNotEmpty,
            reason: 'Empty body for $typeValue',
          );
        }

        expect(NotificationType.weeklyTaskReminder.channelId, 'tasks');
        expect(NotificationType.weeklyTaskStarted.channelId, 'tasks');
        expect(NotificationType.weeklyTaskFeedback.channelId, 'tasks');
        expect(NotificationType.weeklyTaskDeadline.channelId, 'tasks');
        expect(NotificationType.weeklyTaskStatus.channelId, 'tasks');
        expect(NotificationType.weeklyTaskWeekComplete.channelId, 'tasks');
      },
    );

    test(
      'WeeklyTaskNotificationService handles null ID/timeline gracefully',
      () async {
        final service = WeeklyTaskNotificationService();
        await service.scheduleNotificationsForTask(
          const WeekTaskModel(id: null),
        );
        await service.rescheduleNotificationsForTask(
          const WeekTaskModel(id: ''),
        );
      },
    );

    test('UserEntitlements maxWeeklyTasks matches billing rules', () {
      expect(
        const UserEntitlements(tier: SubscriptionTier.free).maxWeeklyTasks,
        1,
      );
      expect(
        const UserEntitlements(tier: SubscriptionTier.pro).maxWeeklyTasks,
        3,
      );
      expect(
        const UserEntitlements(tier: SubscriptionTier.ultimate).maxWeeklyTasks,
        greaterThan(100),
      );
      expect(
        const UserEntitlements(
          tier: SubscriptionTier.creatorVip,
        ).maxWeeklyTasks,
        greaterThan(100),
      );
      expect(
        UserEntitlements.fromProfile(
          tierString: 'pro',
          expiresAt: DateTime(2020, 1, 1),
        ).maxWeeklyTasks,
        1,
      );

      // Smoke reference to EntitlementGuard API signature
      expect(EntitlementGuard.canCreateWeeklyTask, isA<Function>());
    });
  });
}
