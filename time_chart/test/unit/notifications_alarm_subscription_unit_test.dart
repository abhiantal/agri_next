import 'dart:async';
import 'dart:convert';
import 'package:alarm/alarm.dart' as native_alarm;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/user_settings/models/settings_model.dart'
    hide Priority, NotificationChannels;
import 'package:time_chart/notifications/notification_setup.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_tts_messages.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifications/presentation/models/notification_model.dart';
import 'package:time_chart/notifications/presentation/providers/notification_provider.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';
import 'package:time_chart/subscription/services/gamified_reward_service.dart';
import 'package:time_chart/subscription/services/squad_service.dart';

void main() {
  group('Subscription Models & Entitlements Unit Tests', () {
    test('SubscriptionTier parses canonical values and aliases safely', () {
      expect(SubscriptionTier.fromString('free'), SubscriptionTier.free);
      expect(SubscriptionTier.fromString('pro'), SubscriptionTier.pro);
      expect(SubscriptionTier.fromString('PRO'), SubscriptionTier.pro);
      expect(
        SubscriptionTier.fromString('ultimate'),
        SubscriptionTier.ultimate,
      );
      expect(SubscriptionTier.fromString('elite'), SubscriptionTier.ultimate);
      expect(
        SubscriptionTier.fromString('creator_vip'),
        SubscriptionTier.creatorVip,
      );
      expect(
        SubscriptionTier.fromString('creatorvip'),
        SubscriptionTier.creatorVip,
      );
      expect(SubscriptionTier.fromString('vip'), SubscriptionTier.creatorVip);
      expect(SubscriptionTier.fromString(null), SubscriptionTier.free);
      expect(
        SubscriptionTier.fromString('unknown_tier'),
        SubscriptionTier.free,
      );

      expect(SubscriptionTier.creatorVip.dbValue, 'creator_vip');
      expect(SubscriptionTier.ultimate.dbValue, 'ultimate');
      expect(SubscriptionTier.pro.dbValue, 'pro');
      expect(SubscriptionTier.free.dbValue, 'free');
    });

    test(
      'BillingCycle, SachetPassType, BoostPackage & AppPlanIds map cleanly',
      () {
        expect(BillingCycle.monthly.code, 'monthly');
        expect(BillingCycle.annual.code, 'annual');

        expect(SachetPassType.crunch24h.id, 'pass_24h');
        expect(SachetPassType.sprint7d.id, 'pass_7d');
        expect(SachetPassType.squad.id, 'study_squad');
        expect(SachetPassType.studySquad, SachetPassType.squad);

        expect(BoostPackage.basicBoost3d.id, 'boost_basic_3d');
        expect(BoostPackage.basicBoost3d.priceINR, 29);
        expect(BoostPackage.basicBoost3d.duration, const Duration(days: 3));
        expect(BoostPackage.weeklyBoost7d.id, 'boost_weekly_7d');
        expect(BoostPackage.weeklyBoost7d.priceINR, 59);
        expect(BoostPackage.weeklyBoost7d.duration, const Duration(days: 7));
        expect(BoostPackage.superBoost15d.id, 'boost_super_15d');
        expect(BoostPackage.superBoost15d.priceINR, 99);
        expect(BoostPackage.superBoost15d.duration, const Duration(days: 15));

        expect(AppPlanIds.resolvePlanType('pass_24h'), 'pass');
        expect(AppPlanIds.resolvePlanType('sprint_pass'), 'pass');
        expect(AppPlanIds.resolvePlanType('boost_weekly_7d'), 'boost');
        expect(AppPlanIds.resolvePlanType('study_squad'), 'study_squad');
        expect(AppPlanIds.resolvePlanType('pro'), 'subscription');
      },
    );

    test('PlanCardData resolves aliases and computes annual savings', () {
      expect(PlanCardData.getById('crunch')?.id, AppPlanIds.crunchPass);
      expect(PlanCardData.getById('sprint')?.id, AppPlanIds.sprintPass);
      expect(PlanCardData.getById('achiever')?.id, AppPlanIds.pro);
      expect(PlanCardData.getById('elite')?.id, AppPlanIds.ultimate);
      expect(PlanCardData.getById('vip')?.id, AppPlanIds.vip);
      expect(PlanCardData.getById('family_pack')?.id, AppPlanIds.squad);
      expect(PlanCardData.getById('non_existent'), isNull);

      final pro = PlanCardData.getById('pro')!;
      expect(pro.annualSavingsPercent, isNotNull);
      expect(pro.annualSavingsPercent!, greaterThan(20));
    });

    test(
      'UserEntitlements enforces expiry fail-closed degradation to Free',
      () {
        final past = DateTime.now().subtract(const Duration(minutes: 5));
        final future = DateTime.now().add(const Duration(days: 10));

        final expiredPaid = UserEntitlements.fromProfile(
          tierString: 'ultimate',
          expiresAt: past,
        );
        expect(expiredPaid.tier, SubscriptionTier.free);
        expect(expiredPaid.isProOrHigher, isFalse);
        expect(expiredPaid.isPassActive, isFalse);

        final missingExpiryPaid = UserEntitlements.fromProfile(
          tierString: 'pro',
          expiresAtIso: '',
        );
        expect(missingExpiryPaid.tier, SubscriptionTier.free);
        expect(missingExpiryPaid.maxDayTasksPerWeek, 10);

        final activeUltimate = UserEntitlements.fromProfile(
          tierString: 'ultimate',
          expiresAt: future,
        );
        expect(activeUltimate.tier, SubscriptionTier.ultimate);
        expect(activeUltimate.isUltimateOrHigher, isTrue);
        expect(activeUltimate.canUseAiDeepReasoningAndVision, isTrue);
        expect(activeUltimate.canUseAiMenteeAnalysisAndChallenges, isFalse);
        expect(activeUltimate.dailyAITokenQuota, 150000);
        expect(activeUltimate.communityMemberLimit, 100);

        final activeVip = UserEntitlements.fromProfile(
          tierString: 'creator_vip',
          expiresAt: future,
        );
        expect(activeVip.isCreatorVip, isTrue);
        expect(activeVip.canUseAiMenteeAnalysisAndChallenges, isTrue);
        expect(activeVip.dailyAITokenQuota, 500000);

        const free = UserEntitlements(tier: SubscriptionTier.free);
        final activePro = UserEntitlements.fromProfile(
          tierString: 'pro',
          expiresAt: future,
        );
        for (final ent in [free, activePro, activeUltimate, activeVip]) {
          expect(ent.hasDiaryAiInsights, isTrue);
          expect(ent.hasDiaryVoiceOrAi, isTrue);
          expect(ent.canUseAiDiaryQuestions, isTrue);
          expect(ent.canUseAiAutoDiaryQuestionsAndBreakdown, isTrue);
        }
      },
    );

    test('Squad and SquadMember parse JSON safely including billingCycle', () {
      final now = DateTime.now().toUtc().toIso8601String();
      final squad = Squad.fromJson({
        'id': 'txn-squad-1',
        'owner_id': 'u-owner',
        'owner_name': 'Alice Host',
        'invite_code': 'SQ7K9M',
        'created_at': now,
        'expires_at': now,
        'billing_cycle': 'annual',
        'members': [
          {
            'user_id': 'u-owner',
            'name': 'Alice Host',
            'username': 'alice',
            'role': 'owner',
            'joined_at': now,
            'slot_index': 0,
          },
          {
            'user_id': 'u-member-1',
            'display_name': 'Bob Member',
            'username': 'bob',
            'is_owner': false,
            'joined_at': now,
            'slot_index': 1,
          },
        ],
      });

      expect(squad.id, 'txn-squad-1');
      expect(squad.billingCycle, 'annual');
      expect(squad.members.length, 2);
      expect(squad.members.first.isOwner, isTrue);
      expect(squad.members.last.name, 'Bob Member');
      expect(squad.members.last.isOwner, isFalse);

      final defaultCycleSquad = Squad.fromJson({
        'id': 'txn-squad-2',
        'owner_id': 'u-owner',
        'invite_code': 'AB12CD',
        'billing_cycle': 'unexpected',
        'members': const [],
      });
      expect(defaultCycleSquad.billingCycle, 'monthly');
    });

    test('ReferralCodeGenerator generates valid uppercase 6-char codes', () {
      final randomCode = ReferralCodeGenerator.generateRandomCode();
      expect(ReferralCodeGenerator.isValidCode(randomCode), isTrue);

      final seeded1 = ReferralCodeGenerator.generateFromUserId('user-uuid-123');
      final seeded2 = ReferralCodeGenerator.generateFromUserId('user-uuid-123');
      expect(seeded1, equals(seeded2));
      expect(ReferralCodeGenerator.isValidCode(seeded1), isTrue);

      expect(
        ReferralCodeGenerator.isValidCode('ABHI99', username: 'abhi99'),
        isFalse,
      );
      expect(ReferralCodeGenerator.isValidCode('ONLYAB'), isFalse);
      expect(ReferralCodeGenerator.isValidCode('123456'), isFalse);
      expect(ReferralCodeGenerator.isValidCode('SHORT'), isFalse);
    });
  });

  group('Notifications & Alarm Unit Tests', () {
    test(
      'NotificationType parses aliases and channels are uniquely defined',
      () {
        expect(
          NotificationType.fromString('leaderboard_top100'),
          NotificationType.leaderboardTop100,
        );
        expect(
          NotificationType.fromString('subscription_limit_approach'),
          NotificationType.subscriptionDayTaskLimitApproach,
        );
        expect(
          NotificationType.fromString('subscription_limit_reached'),
          NotificationType.subscriptionDayTaskLimitReached,
        );

        final channelIds = NotificationChannels.channels
            .map((c) => c.id)
            .toList();
        expect(channelIds.length, channelIds.toSet().length);
        expect(
          channelIds,
          containsAll(['calls', 'tasks', 'chats', 'likes', 'system']),
        );
      },
    );

    test(
      'NotificationModel.fromJson handles SQLite ints, JSON string data, and missing title',
      () {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final model = NotificationModel.fromJson({
          'id': 'notif-1',
          'user_id': 'user-1',
          'notification_type': 'day_task_reminder',
          'title': '',
          'body': '',
          'data': '{"task_id":"task-42","task_name":"Morning Calculus"}',
          'opened': 1,
          'sent_at': nowIso,
        });

        expect(model.id, 'notif-1');
        expect(model.isRead, isTrue);
        expect(model.title, isNotEmpty);
        expect(model.body, isNotEmpty);
        expect(model.targetId, 'task-42');

        final unreadBadPayload = NotificationModel.fromJson({
          'id': 'notif-2',
          'user_id': 'user-1',
          'notification_type': 'chat_new_message',
          'title': 'notification',
          'body': 'Hey there',
          'data': '{not valid json',
          'is_read': 0,
        });
        expect(unreadBadPayload.isRead, isFalse);
        expect(unreadBadPayload.title, isNotEmpty);
      },
    );

    test(
      'NotificationData.fromRemoteMessage extracts dual-cased keys cleanly',
      () {
        final msg = NotificationData.fromRemoteMessage({
          'type': 'social_new_comment',
          'title': 'New Comment',
          'body': 'Alice commented on your post',
          'user_id': 'u-recipient',
          'target_id': 'post-99',
        });

        expect(msg.type, 'social_new_comment');
        expect(msg.userId, 'u-recipient');
        expect(msg.targetId, 'post-99');
      },
    );

    test(
      'NotificationContentBuilder & NotificationTtsMessages handle representative types',
      () {
        const sampleTypes = [
          'day_task_reminder',
          'weekly_task_week_complete',
          'long_goal_milestone',
          'bucket_completed',
          'diary_evening_reminder',
          'dashboard_streak_lost',
          'chat_new_message',
          'social_new_comment',
          'subscription_expiry_warning',
        ];

        for (final type in sampleTypes) {
          final copy = NotificationContentBuilder.build(
            typeValue: type,
            itemName: 'Calculus Set',
            content: 'Finish problems 1 to 10.',
            time: DateTime(2026, 11, 26, 9, 30),
          );
          expect(
            copy.title.trim(),
            isNotEmpty,
            reason: 'Empty title for $type',
          );
          expect(copy.body.trim(), isNotEmpty, reason: 'Empty body for $type');

          final tts = NotificationTtsMessages.getStrings(
            typeValue: type,
            title: 'Calculus Set',
            body: 'Finish problems 1 to 10.',
            assistantName: 'Nova',
          );
          expect(tts.spokenBody.trim(), isNotEmpty);
        }
      },
    );

    test(
      'AlarmController.getModuleForType maps all notification prefixes cleanly',
      () {
        expect(
          AlarmController.getModuleForType('pomodoro_complete'),
          'pomodoro',
        );
        expect(
          AlarmController.getModuleForType('day_task_reminder'),
          'day_task',
        );
        expect(
          AlarmController.getModuleForType('weekly_task_week_complete'),
          'weekly_task',
        );
        expect(
          AlarmController.getModuleForType('long_goal_milestone'),
          'long_goal',
        );
        expect(
          AlarmController.getModuleForType('bucket_reward_tier_earned'),
          'bucket',
        );
        expect(AlarmController.getModuleForType('diary_locked_soon'), 'diary');
        expect(
          AlarmController.getModuleForType('dashboard_streak_lost'),
          'dashboard',
        );
        expect(
          AlarmController.getModuleForType('leaderboard_top100'),
          'leaderboard',
        );
        expect(
          AlarmController.getModuleForType('competition_new_follower'),
          'competitions',
        );
        expect(
          AlarmController.getModuleForType('mentorship_request'),
          'mentorship',
        );
        expect(AlarmController.getModuleForType('chat_new_message'), 'chat');
        expect(
          AlarmController.getModuleForType('social_new_reaction'),
          'social',
        );
        expect(AlarmController.getModuleForType('mention'), 'social');
        expect(AlarmController.getModuleForType('ai_daily_brief'), 'ai');
        expect(
          AlarmController.getModuleForType('subscription_expiring_soon'),
          'system',
        );
        expect(AlarmController.coreOfflineModules.length, 5);
      },
    );

    test(
      'AlarmController.cancelAlertsBatch deduplicates IDs and stops ONLY scheduled alarms',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        AndroidFlutterLocalNotificationsPlugin.registerWith();
        addTearDown(AlarmManagerService.resetForTesting);

        final channelCalls = <String>[];
        const channel = MethodChannel(
          'dexterous.com/flutter/local_notifications',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              channelCalls.add(call.method);
              if (call.method == 'pendingNotificationRequests') {
                return <Map<String, dynamic>>[
                  {
                    'id': 42,
                    'title': 'Goal',
                    'body': 'Reminder',
                    'payload': '{}',
                  },
                  {
                    'id': 999999,
                    'title': 'Payload Match',
                    'body': 'By targetId',
                    'payload': '{"goalId":"goal-1"}',
                  },
                ];
              }
              if (call.method == 'getActiveNotifications') {
                return <Map<String, dynamic>>[];
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final stoppedIds = <int>[];
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.getAlarmsHandler = () async => [
          native_alarm.AlarmSettings(
            id: 42,
            dateTime: DateTime.now().add(const Duration(minutes: 10)),
            assetAudioPath: 'assets/sounds/gentle_chime.mp3',
            loopAudio: true,
            vibrate: true,
            volumeSettings: native_alarm.VolumeSettings.fixed(volume: 0.5),
            notificationSettings: const native_alarm.NotificationSettings(
              title: 'Goal',
              body: 'Reminder',
            ),
          ),
        ];

        final plugin = FlutterLocalNotificationsPlugin();
        final candidateIds = <int>[42, 42, for (int i = 1000; i < 1900; i++) i];

        await AlarmController.cancelAlertsBatch(
          candidateIds,
          plugin,
          targetId: 'goal-1',
        );

        // Only ID 42 was registered in native Alarm storage — never 900+ unscheduled IDs
        expect(stoppedIds, equals([42]));
        // Only ID 42 (matched set) + 999999 (matched targetId payload) were cancelled via local notifications
        final cancelCount = channelCalls.where((m) => m == 'cancel').length;
        expect(cancelCount, equals(2));

        // When no native alarms are scheduled, even 900 candidate IDs trigger ZERO Alarm.stop calls
        stoppedIds.clear();
        AlarmManagerService.getAlarmsHandler = () async =>
            const <native_alarm.AlarmSettings>[];
        await AlarmController.cancelAlertsBatch(candidateIds, plugin);
        expect(stoppedIds, isEmpty);

        // Single cancelAlert & scheduleAlert(useAlarm: false) must also skip unscheduled Alarm.stop calls
        await AlarmController.cancelAlert(
          999,
          plugin,
          knownScheduledAlarmIds: const <int>{42},
        );
        expect(stoppedIds, isEmpty);

        await AlarmController.cancelAlert(
          42,
          plugin,
          knownScheduledAlarmIds: const <int>{42},
        );
        expect(stoppedIds, equals([42]));

        stoppedIds.clear();
        tz_data.initializeTimeZones();
        await AlarmController.scheduleAlert(
          id: 999,
          title: 'Task',
          body: 'Starting',
          scheduledTime: DateTime.now().add(const Duration(minutes: 15)),
          payload: '{"type":"day_task_reminder"}',
          notificationsSettings: null,
          localNotifications: plugin,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('tasks', 'Tasks'),
          ),
          location: tz.UTC,
          knownScheduledAlarmIds: const <int>{42},
        );
        expect(stoppedIds, isEmpty);

        await AlarmController.scheduleAlert(
          id: 42,
          title: 'Task',
          body: 'Starting',
          scheduledTime: DateTime.now().add(const Duration(minutes: 15)),
          payload: '{"type":"day_task_reminder"}',
          notificationsSettings: null,
          localNotifications: plugin,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('tasks', 'Tasks'),
          ),
          location: tz.UTC,
          knownScheduledAlarmIds: const <int>{42},
        );
        expect(stoppedIds, equals([42]));
      },
    );

    test(
      'NotificationSetup.forceRescheduleSweep serializes overlapping calls cleanly',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final previousHook = notificationSetup.onRescheduleNeeded;
        addTearDown(() => notificationSetup.onRescheduleNeeded = previousHook);

        int concurrentCount = 0;
        int maxConcurrentCount = 0;
        int totalRuns = 0;
        final firstStarted = Completer<void>();
        final releaseFirst = Completer<void>();

        notificationSetup.onRescheduleNeeded = () async {
          concurrentCount++;
          totalRuns++;
          if (concurrentCount > maxConcurrentCount) {
            maxConcurrentCount = concurrentCount;
          }
          if (totalRuns == 1) {
            firstStarted.complete();
            await releaseFirst.future;
          }
          concurrentCount--;
        };

        final f1 = notificationSetup.forceRescheduleSweep();
        await firstStarted.future;
        final f2 = notificationSetup.forceRescheduleSweep();
        releaseFirst.complete();
        await Future.wait([f1, f2]);

        expect(maxConcurrentCount, equals(1));
        expect(totalRuns, equals(2));
      },
    );

    test(
      'NotificationProvider.groupChronologically keeps Today newest-first and isolates future rows',
      () {
        final refNow = DateTime(2026, 12, 2, 13, 30);
        NotificationModel item(String id, DateTime createdAt) =>
            NotificationModel(
              id: id,
              userId: 'u1',
              title: '🗓️ Task $id',
              body: 'Day Task · Reminder\nStarts soon.',
              payload: const {},
              type: 'day_task_reminder',
              isRead: false,
              createdAt: createdAt,
            );

        final grouped = NotificationProvider.groupChronologically([
          item('future_dec31', DateTime(2026, 12, 31, 19, 0)),
          item('future_dec30', DateTime(2026, 12, 30, 19, 0)),
          item('today_6h', DateTime(2026, 12, 2, 7, 30)),
          item('today_now', DateTime(2026, 12, 2, 13, 30)),
          item('today_5m', DateTime(2026, 12, 2, 13, 25)),
          item('yesterday_1', DateTime(2026, 12, 1, 18, 0)),
          item('earlier_1', DateTime(2026, 11, 25, 10, 0)),
        ], now: refNow);

        expect(
          grouped.keys.toList(),
          equals(['Today', 'Yesterday', 'Earlier', 'Upcoming']),
        );
        expect(
          grouped['Today']!.map((e) => e.id).toList(),
          equals(['today_now', 'today_5m', 'today_6h']),
        );
        expect(
          grouped['Upcoming']!.map((e) => e.id).toList(),
          equals(['future_dec30', 'future_dec31']),
        );
      },
    );

    test(
      'NotificationContentBuilder & NotificationModel never self-quote formatted headers in body',
      () {
        final corruptedNoName = NotificationContentBuilder.buildFromRemoteData(
          typeValue: 'day_task_reminder',
          rawTitle: '📅 Day Task · Reminder',
          rawBody:
              "'📅 Day Task • Reminder' starts in 10 minutes. Get ready to begin!",
          data: const {'type': 'day_task_reminder'},
        );
        expect(corruptedNoName.title, '🗓️ Day Task · Reminder');
        expect(corruptedNoName.body, isNot(contains("'📅 Day Task")));
        expect(corruptedNoName.body, isNot(contains("'Reminder'")));
        expect(corruptedNoName.body, contains('starts in 10 minutes'));

        final namedTask = NotificationContentBuilder.buildFromRemoteData(
          typeValue: 'day_task_reminder',
          rawTitle: '📅 Day Task · Reminder',
          rawBody:
              "'📅 Day Task • Reminder' starts in 10 minutes. Get ready to begin!",
          data: const {
            'type': 'day_task_reminder',
            'task_name': 'Data Science Mastery',
          },
        );
        expect(namedTask.title, '🗓️ Data Science Mastery');
        expect(namedTask.body, contains('Day Task · Reminder'));
        expect(namedTask.body, isNot(contains("'📅 Day Task")));

        final repairedRow = NotificationModel.fromSyncedTable({
          'id': 'row-1',
          'user_id': 'u1',
          'type': 'day_task_reminder',
          'notification_info': {
            'type': 'day_task_reminder',
            'title': '📅 Day Task · Reminder',
            'body':
                "'📅 Day Task • Reminder' starts in 10 minutes. Get ready to begin!",
            'data': {'task_name': 'Morning Calculus'},
          },
          'is_read': 0,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        expect(repairedRow.title, '🗓️ Morning Calculus');
        expect(repairedRow.body, isNot(contains("'📅 Day Task")));

        expect(
          NotificationContentBuilder.sanitizeContent(
            '‘🗓️ Day Task · Reminder’ starts in 10 minutes. Get ready to begin!',
          ),
          isEmpty,
        );
        expect(
          NotificationContentBuilder.sanitizeContent("'Reminder' starts soon."),
          isEmpty,
        );
      },
    );

    test(
      'AlarmController falls back deleted custom tones and AlarmManagerService.snoozeAlarm reschedules +10m cleanly',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        AndroidFlutterLocalNotificationsPlugin.registerWith();
        addTearDown(AlarmManagerService.resetForTesting);
        tz_data.initializeTimeZones();

        const channel = MethodChannel(
          'dexterous.com/flutter/local_notifications',
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'pendingNotificationRequests' ||
                  call.method == 'getActiveNotifications') {
                return <Map<String, dynamic>>[];
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        native_alarm.AlarmSettings? capturedSet;
        final stoppedIds = <int>[];
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.setAlarmHandler = (settings) async {
          capturedSet = settings;
          return true;
        };
        AlarmManagerService.getAlarmsHandler = () async =>
            const <native_alarm.AlarmSettings>[];

        final customSettings = NotificationSettings(
          enabled: true,
          sound: true,
          useAlarm: true,
          useTTS: false,
          alarmSoundType: 'custom',
          customAlarmSound: '/nonexistent/evicted_cache/tone.mp3',
          alarmModules: const <String>['day_task'],
        );

        await AlarmController.scheduleAlert(
          id: 314,
          title: 'Deep Work',
          body: 'Starts soon',
          scheduledTime: DateTime.now().add(const Duration(minutes: 20)),
          payload: '{"type":"day_task_reminder","targetId":"t-314"}',
          notificationsSettings: customSettings,
          localNotifications: FlutterLocalNotificationsPlugin(),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('tasks', 'Tasks'),
          ),
          location: tz.UTC,
          knownScheduledAlarmIds: const <int>{},
        );

        expect(capturedSet, isNotNull);
        expect(capturedSet!.assetAudioPath, 'assets/sounds/gentle_chime.mp3');

        // Snooze preserves payload, adds is_snoozed=true, stops original, re-arms +10m
        final beforeSnooze = DateTime.now();
        final snoozeOk = await AlarmManagerService.snoozeAlarm(capturedSet!);
        expect(snoozeOk, isTrue);
        expect(stoppedIds, contains(314));
        expect(
          capturedSet!.dateTime.isAfter(
            beforeSnooze.add(const Duration(minutes: 9)),
          ),
          isTrue,
        );
        final decodedPayload =
            jsonDecode(capturedSet!.payload!) as Map<String, dynamic>;
        expect(decodedPayload['is_snoozed'], isTrue);
        expect(decodedPayload['snooze_minutes'], 10);
        expect(decodedPayload['targetId'], 't-314');
      },
    );

    test(
      'AlarmManagerService.triggerPomodoroAlarm & snoozeAlarm preserve selected tune when TTS enabled',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        addTearDown(AlarmManagerService.resetForTesting);

        native_alarm.AlarmSettings? armedAlarm;
        AlarmManagerService.currentUserIdResolver = () async => null;
        AlarmManagerService.setAlarmHandler = (settings) async {
          armedAlarm = settings;
          return true;
        };
        AlarmManagerService.alarmStopHandler = (_) async => true;

        final presented = await AlarmManagerService.triggerPomodoroAlarm(
          id: 950001,
          assetAudioPath: 'assets/sounds/digital_bell.mp3',
          title: 'Focus Sprint Complete',
          body: 'Tap to continue your momentum.',
          volume: 0.85,
          payload: jsonEncode(<String, dynamic>{
            'type': 'pomodoro',
            'mode': 'deepFocus',
            'isTts': true,
            'isMuted': false,
            'tonePath': 'assets/sounds/digital_bell.mp3',
          }),
        );

        // Headless test has no navigatorContextResolver -> returns false cleanly
        expect(presented, isFalse);
        expect(armedAlarm, isNotNull);
        expect(armedAlarm!.id, 950001);
        expect(armedAlarm!.assetAudioPath, 'assets/sounds/digital_bell.mp3');

        final snoozed = await AlarmManagerService.snoozeAlarm(armedAlarm!);
        expect(snoozed, isTrue);
        expect(armedAlarm!.assetAudioPath, 'assets/sounds/digital_bell.mp3');
        expect(armedAlarm!.volumeSettings.volume, 0.85);
      },
    );
  });
}
