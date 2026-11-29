// ============================================================
// FILE: test/system_smoke/long_goal_smoke_test.dart
// PURPOSE: System smoke tests for Long Goal launch & notification paths:
//   - Deep link resolution via AppRoutes.resolveAppPathToWidget
//   - GoRouter navigation from LongGoalCard -> longGoalDetailScreen
//   - NotificationContentBuilder & NotificationType channels for all 8
//     long goal notification types + subscription_long_goal_limit_reached
//   - EntitlementGuard & UserEntitlements tier limits for long goals
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/repositories/long_goals_repository.dart';
import 'package:time_chart/features/personal/task_model/long_goal/widgets/long_goal_card.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifications/services/long_goal_notification_service.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';

class _MockRepo extends Mock implements LongGoalsRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Long Goal Deep Links, GoRouter & Notification Smoke Tests', () {
    test('AppRoutes resolves /goal/<id> deep links to GoalDeepLinkLoader', () {
      final widget = AppRoutes.resolveAppPathToWidget('/goal/lg-smoke-99');
      expect(widget, isA<GoalDeepLinkLoader>());
    });

    testWidgets('LongGoalCard uses GoRouter named route when available', (
      tester,
    ) async {
      String? navigatedGoalId;
      final goal = const LongGoalModel(
        id: 'lg-router-1',
        userId: 'usr-1',
        title: 'Router Smoke Goal',
      );
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: SingleChildScrollView(child: LongGoalCard(goal: goal)),
            ),
          ),
          GoRoute(
            path: '/LongGoalDetailScreen/:goalId',
            name: 'longGoalDetailScreen',
            builder: (_, state) {
              navigatedGoalId = state.pathParameters['goalId'];
              return const Scaffold(body: Text('Detail Route Reached'));
            },
          ),
        ],
      );

      final repo = _MockRepo();
      when(
        () => repo.watchUserGoals(
          userId: any(named: 'userId'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) => Stream.value([goal]));

      await tester.pumpWidget(
        ChangeNotifierProvider<LongGoalsProvider>(
          create: (_) => LongGoalsProvider(repository: repo),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final btn = find.text('View Full Details');
      expect(btn, findsOneWidget);
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(navigatedGoalId, 'lg-router-1');
      expect(find.text('Detail Route Reached'), findsOneWidget);
    });

    test(
      'All 8 Long Goal notification types and limit alert generate valid copy',
      () {
        const types = [
          'long_goal_deadline',
          'long_goal_milestone',
          'long_goal_reminder',
          'long_goal_started',
          'long_goal_feedback',
          'long_goal_overdue',
          'long_goal_status',
          'long_goal_week_complete',
          'subscription_long_goal_limit_reached',
        ];

        for (final typeValue in types) {
          final copy = NotificationContentBuilder.build(
            typeValue: typeValue,
            itemName: 'Become Cloud Architect',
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

        expect(NotificationType.longGoalDeadline.channelId, 'long_goals');
        expect(NotificationType.longGoalMilestone.channelId, 'long_goals');
        expect(NotificationType.longGoalReminder.channelId, 'long_goals');
        expect(NotificationType.longGoalStarted.channelId, 'long_goals');
        expect(NotificationType.longGoalFeedback.channelId, 'long_goals');
        expect(NotificationType.longGoalOverdue.channelId, 'long_goals');
        expect(NotificationType.longGoalStatus.channelId, 'long_goals');
        expect(NotificationType.longGoalWeekComplete.channelId, 'long_goals');
        expect(
          NotificationType.subscriptionLongGoalLimitReached.channelId,
          'system',
        );
      },
    );

    test('LongGoalNotificationService null/empty-ID smoke safety', () async {
      final service = LongGoalNotificationService();
      await service.scheduleNotificationsForGoal(const LongGoalModel(id: null));
      await service.rescheduleNotificationsForGoal(const LongGoalModel(id: ''));
      await service.cancelNotificationsForGoal('');
    });

    test('UserEntitlements maxLongGoals matches billing rules', () {
      expect(
        const UserEntitlements(tier: SubscriptionTier.free).maxLongGoals,
        1,
      );
      expect(
        const UserEntitlements(tier: SubscriptionTier.pro).maxLongGoals,
        2,
      );
      expect(
        const UserEntitlements(tier: SubscriptionTier.ultimate).maxLongGoals,
        greaterThan(100),
      );
      expect(
        const UserEntitlements(tier: SubscriptionTier.creatorVip).maxLongGoals,
        greaterThan(100),
      );
      expect(
        UserEntitlements.fromProfile(
          tierString: 'pro',
          expiresAt: DateTime(2020, 1, 1),
        ).maxLongGoals,
        1,
      );
      expect(EntitlementGuard.canCreateLongGoal, isA<Function>());
    });
  });
}
