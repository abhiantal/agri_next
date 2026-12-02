// ============================================================
// FILE: test/system_smoke/diary_entries_smoke_test.dart
// PURPOSE: System smoke tests for Diary launch & notification paths:
//   - Deep link resolution via AppRoutes.resolveAppPathToWidget
//   - NotificationContentBuilder & NotificationType channels for all 3 diary
//     notification types + subscription_diary_limit_approach / reached
//   - EntitlementGuard / UserEntitlements tier limits for Personal Diary
//   - DiaryNotificationService empty-ID / non-positive streak smoke
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifications/services/diary_notification_service.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Diary Deep Links & Notification Smoke Tests', () {
    test(
      'AppRoutes resolves /diary/<id> deep links to DiaryDeepLinkLoader',
      () {
        final widget = AppRoutes.resolveAppPathToWidget('/diary/d-smoke-99');
        expect(widget, isA<DiaryDeepLinkLoader>());
      },
    );

    test(
      'All Diary notification types and limit alerts generate valid copy & channel',
      () {
        const types = [
          'diary_evening_reminder',
          'diary_streak_milestone',
          'diary_locked_soon',
          'subscription_diary_limit_approach',
          'subscription_diary_limit_reached',
        ];

        for (final typeValue in types) {
          final copy = NotificationContentBuilder.build(
            typeValue: typeValue,
            itemName: 'Diary',
            time: DateTime(2026, 11, 25, 19, 0),
            extra: const {'used_count': 13, 'total_limit': 15},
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

        expect(NotificationType.diaryEveningReminder.channelId, 'diary');
        expect(NotificationType.diaryStreakMilestone.channelId, 'diary');
        expect(NotificationType.diaryLockedSoon.channelId, 'diary');
      },
    );

    test(
      'UserEntitlements enforces Free/Pro/Ultimate Diary quotas accurately',
      () {
        const free = UserEntitlements(tier: SubscriptionTier.free);
        const pro = UserEntitlements(tier: SubscriptionTier.pro);
        const ultimate = UserEntitlements(tier: SubscriptionTier.ultimate);
        const vip = UserEntitlements(tier: SubscriptionTier.creatorVip);

        expect(free.maxDiaryEntriesPerMonth, 15);
        expect(free.maxDiaryMediaPerEntry, 2);
        expect(free.canDiaryAttachVideoAndAudio, isFalse);
        expect(free.maxDiaryLinkedItems, 2);
        expect(free.maxDiaryAiQuestions, 5);
        expect(free.hasDiaryVoiceOrAi, isTrue);
        expect(free.hasDiaryAiInsights, isTrue);
        expect(free.canUseAiAutoDiaryQuestionsAndBreakdown, isTrue);

        expect(pro.hasUnlimitedDiaryAccess, isTrue);
        expect(pro.maxDiaryMediaPerEntry, 4);
        expect(pro.canDiaryAttachVideoAndAudio, isTrue);
        expect(pro.maxDiaryLinkedItems, 5);
        expect(pro.maxDiaryAiQuestions, 7);
        expect(pro.hasDiaryVoiceOrAi, isTrue);
        expect(pro.hasDiaryAiInsights, isTrue);

        expect(ultimate.maxDiaryLinkedItems, greaterThan(100));
        expect(ultimate.maxDiaryAiQuestions, 8);
        expect(ultimate.hasDiaryVoiceOrAi, isTrue);
        expect(ultimate.hasDiaryAiInsights, isTrue);
        expect(vip.hasDiaryVoiceOrAi, isTrue);
        expect(vip.hasDiaryAiInsights, isTrue);
      },
    );

    test(
      'DiaryNotificationService handles uninitialized cold calls gracefully',
      () async {
        SharedPreferences.setMockInitialValues({});
        final svc = DiaryNotificationService();
        await svc.scheduleReminders('');
        await svc.cancelAllNotifications('');
        await svc.triggerStreakNotification('usr-smoke-1', 0);
      },
    );
  });
}
