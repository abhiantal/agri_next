import 'package:alarm/alarm.dart' as native_alarm;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/notifiations_alarm/alarm_screen.dart';
import 'package:time_chart/notifications/notifications_screen.dart';
import 'package:time_chart/notifications/presentation/models/notification_model.dart';
import 'package:time_chart/notifications/presentation/providers/notification_provider.dart';
import 'package:time_chart/notifications/presentation/widgets/notification_item.dart';
import 'package:time_chart/subscription/bottom_sheets/paywall_bottom_sheet.dart';
import 'package:time_chart/subscription/screens/gamified_rewards_plan_screen.dart';
import 'package:time_chart/subscription/screens/manage_squad_screen.dart';
import 'package:time_chart/subscription/screens/post_advertisement_plan_screen.dart';
import 'package:time_chart/subscription/screens/subscription_plan_screen.dart';
import 'package:time_chart/subscription/widgets/join_squad_card.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';

class _FakeProfileProvider extends ChangeNotifier implements ProfileProvider {
  final UserProfile _profile;
  _FakeProfileProvider(this._profile);

  @override
  UserProfile? get currentProfile => _profile;

  @override
  UserProfile? get myProfile => _profile;

  @override
  String get subscriptionTier => _profile.subscriptionTier;

  @override
  String get displayName => _profile.displayName;

  @override
  String get username => _profile.username;

  @override
  String? get currentUserId => _profile.userId;

  @override
  Future<void> loadProfile({
    bool forceRefresh = false,
    bool silent = false,
  }) async {}

  @override
  Future<void> refreshProfile() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotificationProvider extends ChangeNotifier
    implements NotificationProvider {
  final List<NotificationModel> _items;
  _FakeNotificationProvider(this._items);

  @override
  List<NotificationModel> get notifications => _items;

  @override
  bool get isLoading => false;

  @override
  String? get error => null;

  @override
  bool get hasNotifications => _items.isNotEmpty;

  @override
  int get unreadCount => _items.where((n) => !n.isRead).length;

  @override
  bool get hasUnread => unreadCount > 0;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> markAllAsRead({List<String>? specificIds}) async {}

  @override
  Future<void> deleteNotification(String id) async {}

  @override
  Future<void> handleTap(BuildContext context, NotificationModel notif) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (call) async => null,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.timechart.app/alarm_permissions'),
          (call) async => true,
        );
  });

  Widget wrapWithApp({
    required Widget child,
    required double width,
    required double scale,
    required bool isDark,
    required ProfileProvider profileProvider,
    required NotificationProvider notificationProvider,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider),
        ChangeNotifierProvider<NotificationProvider>.value(
          value: notificationProvider,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.getLightTheme(),
        darkTheme: AppTheme.getDarkTheme(),
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 900),
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child,
        ),
      ),
    );
  }

  group('Notifications, Alarm & Subscription Responsive & Theme Matrix', () {
    const widths = <double>[320, 360, 390, 430, 768];
    const textScales = <double>[1.0, 1.3, 1.6];

    final now = DateTime.now();
    final sampleProfile = UserProfile(
      id: 'u-test-1',
      userId: 'u-test-1',
      email: 'tester@example.com',
      username: 'tester_achiever',
      displayName: 'Test Achiever With Longer Name',
      subscriptionTier: 'free',
      createdAt: now,
      updatedAt: now,
    );

    final sampleNotifications = <NotificationModel>[
      NotificationModel(
        id: 'n-1',
        userId: 'u-test-1',
        title: '📝 Calculus Exam Review & Practice Set With Long Title',
        body: 'Day Task · Reminder · Scheduled session starts soon.',
        payload: const {'task_id': 't-1'},
        type: 'day_task_reminder',
        isRead: false,
        createdAt: now.subtract(const Duration(minutes: 5)),
      ),
      NotificationModel(
        id: 'n-2',
        userId: 'u-test-1',
        title: '💬 Alice Engineering commented on your weekly sprint post',
        body: 'Social · Comment · Looks awesome, keep pushing!',
        payload: const {
          'sender_name': 'Alice Engineering',
          'sender_avatar': 'javascript:alert(1)',
        },
        type: 'social_new_comment',
        isRead: true,
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
      NotificationModel(
        id: 'n-3',
        userId: 'u-test-1',
        title: '📔 Evening Diary Reflection Window',
        body: 'Diary · Reminder · Capture your daily highlights before lock.',
        payload: const {'entry_date': '2026-11-26'},
        type: 'diary_evening_reminder',
        isRead: false,
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    testWidgets(
      'NotificationsScreen & NotificationItem render across viewports, scales, and Light/Dark themes with zero overflow',
      (tester) async {
        final profileProvider = _FakeProfileProvider(sampleProfile);
        final notifProvider = _FakeNotificationProvider(sampleNotifications);

        for (final isDark in [false, true]) {
          for (final width in widths) {
            for (final scale in textScales) {
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: const NotificationsScreen(),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'NotificationsScreen exception at width=$width, scale=$scale, dark=$isDark',
              );

              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: Scaffold(
                    body: NotificationItem(
                      notification: sampleNotifications[1],
                      onTap: () {},
                      onDelete: () {},
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 20));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'NotificationItem exception at width=$width, scale=$scale, dark=$isDark',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'Subscription screens & cards (Paywall, JoinSquad, PostBoost, PlanCarousel, Gamified, ManageSquad) render cleanly across Light/Dark & narrow viewports',
      (tester) async {
        final profileProvider = _FakeProfileProvider(sampleProfile);
        final notifProvider = _FakeNotificationProvider(const []);

        for (final isDark in [false, true]) {
          for (final width in [320.0, 390.0, 768.0]) {
            for (final scale in [1.0, 1.6]) {
              // 1. PaywallBottomSheet
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: const Scaffold(
                    body: PaywallBottomSheet(
                      featureName: 'Deep Analytics & Unlimited Tasks',
                      description:
                          'Unlock full analytics, unlimited tasks, and study squad collaboration.',
                      currentTier: 'free',
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'PaywallBottomSheet exception at width=$width, scale=$scale, dark=$isDark',
              );

              // 2. JoinSquadCard
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: JoinSquadCard(onJoined: () {}, onCancel: () {}),
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'JoinSquadCard exception at width=$width, scale=$scale, dark=$isDark',
              );

              // 3. PostAdvertisementPlanScreen
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: const PostAdvertisementPlanScreen(
                    targetId: 'post-boost-1',
                    targetTitle:
                        'Comprehensive Data Structures & Algorithms Revision Blueprint',
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'PostAdvertisementPlanScreen exception at width=$width, scale=$scale, dark=$isDark',
              );

              // 4. Plan3dCardCarouselDialog (SubscriptionPlanScreen)
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: const Plan3dCardCarouselDialog(currentTier: 'free'),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'SubscriptionPlanScreen exception at width=$width, scale=$scale, dark=$isDark',
              );

              // 5. GamifiedRewardsPlanScreen
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: const GamifiedRewardsPlanScreen(),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'GamifiedRewardsPlanScreen exception at width=$width, scale=$scale, dark=$isDark',
              );

              // 6. ManageSquadScreen (gracefully falls back when offline)
              await tester.pumpWidget(
                wrapWithApp(
                  width: width,
                  scale: scale,
                  isDark: isDark,
                  profileProvider: profileProvider,
                  notificationProvider: notifProvider,
                  child: const ManageSquadScreen(),
                ),
              );
              await tester.pump(const Duration(milliseconds: 50));
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'ManageSquadScreen exception at width=$width, scale=$scale, dark=$isDark',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'AlarmScreen renders across narrow & tablet viewports with disableAnimations and unsafe avatar URL rejected',
      (tester) async {
        final profileProvider = _FakeProfileProvider(sampleProfile);
        final notifProvider = _FakeNotificationProvider(const []);

        final alarmSettings = native_alarm.AlarmSettings(
          id: 901,
          dateTime: DateTime.now().add(const Duration(minutes: 5)),
          assetAudioPath: 'assets/sounds/gentle_chime.mp3',
          loopAudio: true,
          vibrate: true,
          payload:
              '{"type":"day_task_reminder","sender_avatar":"file:///etc/passwd","title":"Focus Block"}',
          androidFullScreenIntent: true,
          volumeSettings: native_alarm.VolumeSettings.fixed(volume: 0.0),
          notificationSettings: const native_alarm.NotificationSettings(
            title: 'Complete Linear Algebra Practice Set Before Study Group',
            body: 'Scheduled task reminder starting now.',
            stopButton: 'Stop',
            icon: 'ic_notification',
          ),
        );

        for (final width in [320.0, 390.0, 768.0]) {
          for (final scale in [1.0, 1.6]) {
            await tester.pumpWidget(
              wrapWithApp(
                width: width,
                scale: scale,
                isDark: true,
                profileProvider: profileProvider,
                notificationProvider: notifProvider,
                child: AlarmScreen(alarmSettings: alarmSettings),
              ),
            );
            await tester.pump(const Duration(milliseconds: 50));
            expect(
              tester.takeException(),
              isNull,
              reason: 'AlarmScreen exception at width=$width, scale=$scale',
            );
          }
        }
      },
    );
  });

  group('Alarm Duplicate-Presentation & Lifecycle Regression Tests', () {
    tearDown(() {
      AlarmManagerService.resetForTesting();
    });

    native_alarm.AlarmSettings makeAlarm(int id) => native_alarm.AlarmSettings(
      id: id,
      dateTime: DateTime.now(),
      assetAudioPath: 'assets/sounds/gentle_chime.mp3',
      loopAudio: true,
      vibrate: true,
      payload: '{"type":"day_task_reminder","taskId":"task-$id"}',
      androidFullScreenIntent: true,
      volumeSettings: native_alarm.VolumeSettings.fixed(volume: 0.0),
      notificationSettings: native_alarm.NotificationSettings(
        title: 'Task Alarm $id',
        body: 'Scheduled task starting now',
        stopButton: 'Stop',
        icon: 'ic_notification',
      ),
    );

    Widget buildHostApp({
      required GlobalKey<NavigatorState> navKey,
      required UserProfile profile,
    }) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<ProfileProvider>.value(
            value: _FakeProfileProvider(profile),
          ),
          ChangeNotifierProvider<NotificationProvider>.value(
            value: _FakeNotificationProvider(const []),
          ),
        ],
        child: MaterialApp(
          navigatorKey: navKey,
          theme: AppTheme.getLightTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(body: Center(child: Text('HomeHost'))),
        ),
      );
    }

    void configurePortraitPhoneView(WidgetTester tester) {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
    }

    final testProfile = UserProfile(
      id: 'u-test-1',
      userId: 'u-test-1',
      email: 'tester@example.com',
      username: 'tester_achiever',
      displayName: 'Test Achiever',
      subscriptionTier: 'free',
      createdAt: DateTime(2026, 11, 26),
      updatedAt: DateTime(2026, 11, 26),
    );

    testWidgets(
      'Concurrent triggers push only one AlarmScreen and Dismiss closes cleanly without re-opening',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final navKey = GlobalKey<NavigatorState>();
        final stoppedIds = <int>[];
        final inboxRecordedIds = <int>[];
        final alarm = makeAlarm(777);

        AlarmManagerService.navigatorContextResolver = () =>
            navKey.currentContext;
        AlarmManagerService.currentUserIdResolver = () async {
          await Future.delayed(const Duration(milliseconds: 15));
          return 'u-test-1';
        };
        AlarmManagerService.shouldShowAlarmOverride = (_) async {
          await Future.delayed(const Duration(milliseconds: 15));
          return true;
        };
        AlarmManagerService.bringToForegroundHandler = () async => true;
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.getAlarmsHandler = () async => [alarm];
        AlarmManagerService.isRingingHandler = (id) async => id == 777;
        AlarmManagerService.inboxRecorderForTesting = (settings, _) async {
          inboxRecordedIds.add(settings.id);
        };

        await tester.pumpWidget(
          buildHostApp(navKey: navKey, profile: testProfile),
        );

        // Simulate race between ringStream, foreground checkAndPresentActiveAlarm, and duplicate init.
        final f1 = AlarmManagerService.presentAlarmForTesting(alarm);
        final f2 = AlarmManagerService.presentAlarmForTesting(alarm);
        final f3 = AlarmManagerService.checkAndPresentActiveAlarm();

        await tester.pump(const Duration(milliseconds: 40));
        await Future.wait([f1, f2, f3]);
        await tester.pump();

        expect(find.byType(AlarmScreen), findsOneWidget);
        expect(inboxRecordedIds, equals([777]));
        expect(AlarmManagerService.activeAlarmId, 777);
        expect(AlarmManagerService.pendingAlarmSettings, isNull);

        // Simulate AppLifecycleState.resumed calling checkAndPresentActiveAlarm while AlarmScreen is open.
        await AlarmManagerService.checkAndPresentActiveAlarm();
        await AlarmManagerService.presentAlarmForTesting(alarm);
        await tester.pump();
        expect(find.byType(AlarmScreen), findsOneWidget);
        expect(AlarmManagerService.pendingAlarmSettings, isNull);

        // Tap Dismiss: must stop alarm, pop once, and never show a second AlarmScreen.
        await tester.tap(find.text('Dismiss'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(stoppedIds, contains(777));
        expect(find.byType(AlarmScreen), findsNothing);
        expect(find.text('HomeHost'), findsOneWidget);
        expect(AlarmManagerService.isShowingAlarm, isFalse);
        expect(AlarmManagerService.activeAlarmId, isNull);
        expect(AlarmManagerService.isAlarmActiveNotifier.value, isFalse);
      },
    );

    testWidgets(
      'Tapping Open stops alarm cleanly and subsequent resume checks never re-open it',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final navKey = GlobalKey<NavigatorState>();
        final stoppedIds = <int>[];
        final alarm = makeAlarm(778);

        AlarmManagerService.navigatorContextResolver = () =>
            navKey.currentContext;
        AlarmManagerService.currentUserIdResolver = () async => 'u-test-1';
        AlarmManagerService.shouldShowAlarmOverride = (_) async => true;
        AlarmManagerService.bringToForegroundHandler = () async => true;
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.getAlarmsHandler = () async => [alarm];
        AlarmManagerService.isRingingHandler = (id) async => id == 778;
        AlarmManagerService.inboxRecorderForTesting = (_, _) async {};

        await tester.pumpWidget(
          buildHostApp(navKey: navKey, profile: testProfile),
        );

        await AlarmManagerService.presentAlarmForTesting(alarm);
        await tester.pump();
        expect(find.byType(AlarmScreen), findsOneWidget);

        await tester.tap(find.text('Open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(stoppedIds, contains(778));
        expect(find.byType(AlarmScreen), findsNothing);
        expect(find.text('HomeHost'), findsOneWidget);
        expect(AlarmManagerService.isShowingAlarm, isFalse);
        expect(AlarmManagerService.activeAlarmId, isNull);

        // Subsequent ringStream / resume check for same alarm must stay suppressed.
        await AlarmManagerService.presentAlarmForTesting(alarm);
        await AlarmManagerService.checkAndPresentActiveAlarm();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(AlarmScreen), findsNothing);
      },
    );

    testWidgets(
      'Android back button via PopScope dismisses and stops alarm without re-pushing it',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final navKey = GlobalKey<NavigatorState>();
        final stoppedIds = <int>[];
        final alarm = makeAlarm(779);

        AlarmManagerService.navigatorContextResolver = () =>
            navKey.currentContext;
        AlarmManagerService.currentUserIdResolver = () async => 'u-test-1';
        AlarmManagerService.shouldShowAlarmOverride = (_) async => true;
        AlarmManagerService.bringToForegroundHandler = () async => true;
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.getAlarmsHandler = () async => [alarm];
        AlarmManagerService.isRingingHandler = (id) async => id == 779;
        AlarmManagerService.inboxRecorderForTesting = (_, _) async {};

        await tester.pumpWidget(
          buildHostApp(navKey: navKey, profile: testProfile),
        );

        await AlarmManagerService.presentAlarmForTesting(alarm);
        await tester.pump();
        expect(find.byType(AlarmScreen), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(stoppedIds, contains(779));
        expect(find.byType(AlarmScreen), findsNothing);
        expect(AlarmManagerService.isShowingAlarm, isFalse);
        expect(AlarmManagerService.isAlarmActiveNotifier.value, isFalse);
      },
    );

    testWidgets(
      'stopAlarm and stopAlarmAudio invoke native stop even when saved list is empty, and triggerImmediateAlarm respects active/dismissed guards',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final navKey = GlobalKey<NavigatorState>();
        final stoppedIds = <int>[];
        final setSettings = <native_alarm.AlarmSettings>[];

        AlarmManagerService.navigatorContextResolver = () =>
            navKey.currentContext;
        AlarmManagerService.currentUserIdResolver = () async => 'u-test-1';
        AlarmManagerService.shouldShowAlarmOverride = (_) async => true;
        AlarmManagerService.bringToForegroundHandler = () async => true;
        AlarmManagerService.getAlarmsHandler = () async =>
            const <native_alarm.AlarmSettings>[];
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.setAlarmHandler = (settings) async {
          setSettings.add(settings);
          return true;
        };
        AlarmManagerService.inboxRecorderForTesting = (_, _) async {};

        await AlarmManagerService.stopAlarmAudio(880);
        await AlarmManagerService.stopAlarm(881);
        expect(stoppedIds, equals([880, 881]));

        await tester.pumpWidget(
          buildHostApp(navKey: navKey, profile: testProfile),
        );

        await AlarmManagerService.triggerImmediateAlarm(
          id: 882,
          title: 'Immediate Task',
          body: 'Starting right now',
          payload: '{"type":"day_task_reminder","taskId":"task-882"}',
        );
        await tester.pump();

        expect(setSettings.length, 1);
        expect(
          setSettings.first.dateTime.difference(DateTime.now()).inMilliseconds,
          lessThanOrEqualTo(500),
        );
        expect(find.byType(AlarmScreen), findsOneWidget);

        // Duplicate immediate trigger for same active alarm must be ignored.
        await AlarmManagerService.triggerImmediateAlarm(
          id: 882,
          title: 'Immediate Task',
          body: 'Starting right now',
          payload: '{"type":"day_task_reminder","taskId":"task-882"}',
        );
        expect(setSettings.length, 1);
        expect(find.byType(AlarmScreen), findsOneWidget);

        // Dismiss by user, then ensure immediate delayed FCM replay within cooldown is suppressed.
        await tester.tap(find.text('Dismiss'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(AlarmScreen), findsNothing);

        await AlarmManagerService.triggerImmediateAlarm(
          id: 882,
          title: 'Immediate Task',
          body: 'Starting right now',
          payload: '{"type":"day_task_reminder","taskId":"task-882"}',
        );
        await tester.pump();
        expect(setSettings.length, 1);
        expect(find.byType(AlarmScreen), findsNothing);
      },
    );

    testWidgets(
      'NotificationsScreen orders Today above Earlier/Upcoming and NotificationItem sanitizes legacy quotes cleanly',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final profileProvider = _FakeProfileProvider(testProfile);
        final current = DateTime.now();
        final disorderedItems = <NotificationModel>[
          NotificationModel(
            id: 'future-status',
            userId: 'u-test-1',
            title: '📊 Long Goal · Status Summary',
            body:
                "Long goal session for 'data science' ended. Great focus today!",
            payload: const {'goal_id': 'g-1'},
            type: 'long_goal_status',
            isRead: false,
            createdAt: current.add(const Duration(days: 28)),
          ),
          NotificationModel(
            id: 'today-now',
            userId: 'u-test-1',
            title: '📅 Day Task · Reminder',
            body:
                "'📅 Day Task • Reminder' starts in 10 minutes. Get ready to begin!",
            payload: const {'task_name': 'Morning Calculus Sprint'},
            type: 'day_task_reminder',
            isRead: false,
            createdAt: current.subtract(const Duration(seconds: 20)),
          ),
          NotificationModel(
            id: 'today-5m',
            userId: 'u-test-1',
            title: '✅ Analytics · Streak Status',
            body: 'Streak status update: You are building strong consistency.',
            payload: const {'streak_days': 6},
            type: 'dashboard_streak_status',
            isRead: false,
            createdAt: current.subtract(const Duration(minutes: 5)),
          ),
        ];

        await tester.pumpWidget(
          wrapWithApp(
            width: 360,
            scale: 1.0,
            isDark: true,
            profileProvider: profileProvider,
            notificationProvider: _FakeNotificationProvider(disorderedItems),
            child: const NotificationsScreen(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(tester.takeException(), isNull);
        expect(find.text('TODAY'), findsOneWidget);
        expect(find.text('UPCOMING'), findsOneWidget);
        expect(find.text('Morning Calculus Sprint'), findsOneWidget);
        expect(find.text('data science'), findsOneWidget);

        // Today header and current notification appear strictly above Upcoming future item
        final todayDy = tester
            .getTopLeft(find.text('Morning Calculus Sprint'))
            .dy;
        final futureDy = tester.getTopLeft(find.text('data science')).dy;
        expect(todayDy, lessThan(futureDy));
      },
    );

    testWidgets(
      'AlarmScreen sanitizes legacy quoted headers, shows mode/snooze controls, and Snooze reschedules +10m',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(AlarmManagerService.resetForTesting);

        final stoppedIds = <int>[];
        native_alarm.AlarmSettings? rescheduledAlarm;

        final navKey = GlobalKey<NavigatorState>();
        AlarmManagerService.navigatorContextResolver = () =>
            navKey.currentContext;
        AlarmManagerService.currentUserIdResolver = () async => 'u-test-1';
        AlarmManagerService.shouldShowAlarmOverride = (_) async => true;
        AlarmManagerService.bringToForegroundHandler = () async => true;
        AlarmManagerService.getAlarmsHandler = () async =>
            const <native_alarm.AlarmSettings>[];
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };
        AlarmManagerService.setAlarmHandler = (settings) async {
          rescheduledAlarm = settings;
          return true;
        };
        AlarmManagerService.inboxRecorderForTesting = (_, _) async {};

        final legacyCorruptedAlarm = native_alarm.AlarmSettings(
          id: 992,
          dateTime: DateTime.now(),
          assetAudioPath: 'assets/sounds/gentle_chime.mp3',
          loopAudio: true,
          vibrate: true,
          payload:
              '{"type":"day_task_reminder","targetId":"task-992","is_snoozed":true,"isTts":false}',
          androidFullScreenIntent: true,
          volumeSettings: native_alarm.VolumeSettings.fixed(volume: 0.0),
          notificationSettings: const native_alarm.NotificationSettings(
            title: '🗓️ Day Task · Reminder',
            body:
                "'🗓️ Day Task · Reminder' starts in 10 minutes. Get ready to begin!",
            stopButton: 'Stop',
            icon: 'ic_notification',
          ),
        );

        await tester.pumpWidget(
          buildHostApp(navKey: navKey, profile: testProfile),
        );
        await tester.pump();

        await AlarmManagerService.presentAlarmForTesting(legacyCorruptedAlarm);
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byType(AlarmScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(find.text('ALARM SOUND'), findsOneWidget);
        expect(find.text('SNOOZED'), findsOneWidget);
        expect(find.text('Open'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);
        expect(find.text('Snooze · 10 mins'), findsOneWidget);
        // Legacy self-quoted header must not render verbatim on AlarmScreen
        expect(find.textContaining("'🗓️ Day Task · Reminder'"), findsNothing);

        await tester.tap(find.text('Snooze · 10 mins'));
        await tester.pumpAndSettle();

        expect(find.byType(AlarmScreen), findsNothing);
        expect(stoppedIds, contains(992));
        expect(rescheduledAlarm, isNotNull);
        expect(rescheduledAlarm!.id, 992);
      },
    );

    testWidgets(
      'triggerPomodoroAlarm shows AlarmScreen and keeps Pomodoro selected tune playing when isTts=true',
      (tester) async {
        configurePortraitPhoneView(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(AlarmManagerService.resetForTesting);

        final navKey = GlobalKey<NavigatorState>();
        final stoppedIds = <int>[];
        AlarmManagerService.navigatorContextResolver = () =>
            navKey.currentContext;
        AlarmManagerService.currentUserIdResolver = () async => null;
        AlarmManagerService.setAlarmHandler = (_) async => true;
        AlarmManagerService.alarmStopHandler = (id) async {
          stoppedIds.add(id);
          return true;
        };

        await tester.pumpWidget(
          buildHostApp(navKey: navKey, profile: testProfile),
        );
        await tester.pump();

        final presented = await AlarmManagerService.triggerPomodoroAlarm(
          id: 950001,
          assetAudioPath: 'assets/sounds/digital_bell.mp3',
          title: 'Focus Sprint Complete',
          body: 'Tap to continue your momentum.',
          volume: 0.85,
          payload:
              '{"type":"pomodoro","mode":"deepFocus","isTts":true,"isMuted":false,"tonePath":"assets/sounds/digital_bell.mp3"}',
        );
        expect(presented, isTrue);
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byType(AlarmScreen), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);
        // Selected Pomodoro tune must NOT be stopped immediately for TTS
        expect(stoppedIds, isEmpty);

        await tester.tap(find.text('Dismiss'));
        await tester.pumpAndSettle();
        expect(find.byType(AlarmScreen), findsNothing);
        expect(stoppedIds, contains(950001));
      },
    );
  });
}
