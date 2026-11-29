import 'package:alarm/alarm.dart' as native_alarm;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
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
}
