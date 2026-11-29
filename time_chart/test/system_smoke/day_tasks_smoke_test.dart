// ============================================================
// FILE: test/system_smoke/day_tasks_smoke_test.dart
// PURPOSE: System smoke tests for Day Tasks launch & notification paths:
//   - Deep link resolution via AppRoutes.resolveAppPathToWidget
//   - NotificationContentBuilder & NotificationType channels for all 6 day task
//     notification types + subscription_day_task_limit_approach / reached
//   - EntitlementGuard / UserEntitlements tier limits for day tasks
//   - DayTaskNotificationService empty-ID / empty-name / finished-task smoke
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifications/services/day_task_notification_service.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';

DayTaskModel _smokeTask({
  String id = 'dt-smoke-1',
  String name = 'Deep Work Morning Block',
  bool isComplete = false,
  String status = 'pending',
}) {
  final start = DateTime.now().add(const Duration(hours: 2));
  return DayTaskModel(
    id: id,
    userId: 'usr-smoke-1',
    categoryId: '',
    categoryType: 'Focus',
    subTypes: 'Deep Work',
    aboutTask: AboutTask(taskName: name),
    indicators: Indicators(status: status, priority: 'medium'),
    timeline: Timeline(
      taskDate: start.toIso8601String().split('T')[0],
      startingTime: start,
      endingTime: start.add(const Duration(hours: 1)),
      overdue: false,
    ),
    feedback: Feedback(),
    metadata: Metadata(
      progress: 0,
      pointsEarned: 0,
      rating: 0.0,
      taskColor: '#667EEA',
      isComplete: isComplete,
    ),
    socialInfo: DayTaskSocialInfo(isPosted: false),
    shareInfo: const DayTaskShareInfo(isShared: false),
    createdAt: DateTime(2026, 6, 1),
    updatedAt: DateTime(2026, 6, 1),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Day Tasks Deep Links & Notification Smoke Tests', () {
    test('AppRoutes resolves /task/<id> deep links to TaskDeepLinkLoader', () {
      final widget = AppRoutes.resolveAppPathToWidget('/task/dt-smoke-99');
      expect(widget, isA<TaskDeepLinkLoader>());
    });

    test(
      'All Day Task notification types and limit alerts generate valid copy',
      () {
        const types = [
          'day_task_reminder',
          'day_task_started',
          'day_task_feedback_window',
          'day_task_overdue',
          'day_task_status',
          'day_task_verification_failed',
          'subscription_day_task_limit_approach',
          'subscription_day_task_limit_reached',
        ];

        for (final typeValue in types) {
          final copy = NotificationContentBuilder.build(
            typeValue: typeValue,
            itemName: 'Algorithms Practice Block',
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

        expect(NotificationType.dayTaskReminder.channelId, 'tasks');
        expect(NotificationType.dayTaskStarted.channelId, 'tasks');
        expect(NotificationType.dayTaskFeedbackWindow.channelId, 'tasks');
        expect(NotificationType.dayTaskOverdue.channelId, 'tasks');
        expect(NotificationType.dayTaskStatus.channelId, 'tasks');
        expect(NotificationType.dayTaskVerificationFailed.channelId, 'tasks');
      },
    );

    test(
      'DayTaskNotificationService handles empty ID/name & finished task safely',
      () async {
        final service = DayTaskNotificationService();
        await service.scheduleNotificationsForTask(_smokeTask(id: ''));
        await service.scheduleNotificationsForTask(_smokeTask(name: '   '));
        await service.rescheduleNotificationsForTask(
          _smokeTask(isComplete: true, status: 'completed'),
        );
        await service.cancelNotificationsForTask('');
      },
    );

    test('UserEntitlements maxDayTasksPerWeek matches billing rules', () {
      expect(
        const UserEntitlements(tier: SubscriptionTier.free).maxDayTasksPerWeek,
        10,
      );
      expect(
        const UserEntitlements(tier: SubscriptionTier.pro).maxDayTasksPerWeek,
        greaterThan(100),
      );
      expect(
        const UserEntitlements(
          tier: SubscriptionTier.ultimate,
        ).maxDayTasksPerWeek,
        greaterThan(100),
      );
      expect(
        const UserEntitlements(
          tier: SubscriptionTier.creatorVip,
        ).maxDayTasksPerWeek,
        greaterThan(100),
      );
    });
  });
}
