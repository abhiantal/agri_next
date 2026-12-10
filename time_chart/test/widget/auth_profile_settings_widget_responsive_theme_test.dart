import 'package:flutter/material.dart' hide ThemeMode;
import 'package:flutter/material.dart' as material show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/Authentication/screens/forgot_password_screen.dart';
import 'package:time_chart/Authentication/screens/new_password_screen.dart';
import 'package:time_chart/Authentication/screens/signin_screen.dart';
import 'package:time_chart/Authentication/screens/signup_screen.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/view_profile/widgets/user_profile_card.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/user_settings/screens/about_screen.dart';
import 'package:time_chart/user_settings/screens/appearance_settings_screen.dart';
import 'package:time_chart/user_settings/screens/chat_settings_screen.dart';
import 'package:time_chart/user_settings/screens/feedback_screen.dart';
import 'package:time_chart/user_settings/screens/modules_settings_screen.dart';
import 'package:time_chart/user_settings/screens/terms_and_conditions_screen.dart';

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  bool get isAuthenticating => false;

  @override
  bool get isLoading => false;

  @override
  bool get isAuthenticated => false;

  @override
  String? get error => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSettingsProvider extends ChangeNotifier implements SettingsProvider {
  UserSettings _settings;

  _FakeSettingsProvider(this._settings);

  @override
  UserSettings? get settings => _settings;

  @override
  bool get isLoading => false;

  @override
  bool get isInitialized => true;

  @override
  ThemeMode get themeMode => _settings.appearance.theme;

  @override
  AppearanceSettings get appearance => _settings.appearance;

  @override
  NotificationSettings get notifications => _settings.notifications;

  @override
  PrivacySettings get privacy => _settings.privacy;

  @override
  TaskSettings get tasks => _settings.tasks;

  @override
  GoalSettings get goals => _settings.goals;

  @override
  BucketListSettings get bucketList => _settings.bucketList;

  @override
  DiarySettings get diary => _settings.diary;

  @override
  ChatSettings get chat => _settings.chat;

  @override
  SocialSettings get social => _settings.social;

  @override
  AiSettings get ai => _settings.ai;

  @override
  CompetitionSettings get competition => _settings.competition;

  @override
  SecuritySettings get security => _settings.security;

  @override
  DataStorageSettings get dataStorage => _settings.dataStorage;

  @override
  LocalizationSettings get localization => _settings.localization;

  @override
  AccessibilitySettings get accessibility => _settings.accessibility;

  @override
  ExperimentalSettings get experimental => _settings.experimental;

  @override
  WidgetSettings get widgets => _settings.widgets;

  @override
  MentoringSettings get mentoring => _settings.mentoring;

  @override
  IntegrationSettings get integrations => _settings.integrations;

  @override
  Future<bool> updateTasks(TaskSettings newTasks) async {
    _settings = _settings.copyWith(tasks: newTasks);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> updateGoals(GoalSettings newGoals) async {
    _settings = _settings.copyWith(goals: newGoals);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> updateBucketListSettings(
    BucketListSettings newBucketList,
  ) async {
    _settings = _settings.copyWith(bucketList: newBucketList);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> updateDiary(DiarySettings newDiary) async {
    _settings = _settings.copyWith(diary: newDiary);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> updateSocialSettings(SocialSettings newSocial) async {
    _settings = _settings.copyWith(social: newSocial);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> updateCompetitionSettings(CompetitionSettings newComp) async {
    _settings = _settings.copyWith(competition: newComp);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> updateMentoringSettings(MentoringSettings newMentoring) async {
    _settings = _settings.copyWith(mentoring: newMentoring);
    notifyListeners();
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatProvider extends ChangeNotifier implements ChatProvider {
  @override
  List<ChatModel> get chats => const [];

  @override
  List<ChatModel> get archivedChats => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDayTaskProvider extends ChangeNotifier implements DayTaskProvider {
  @override
  List<DayTaskModel> get completedTasks => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLongGoalsProvider extends ChangeNotifier
    implements LongGoalsProvider {
  @override
  List<LongGoalModel> get completedGoals => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWeekTaskProvider extends ChangeNotifier implements WeekTaskProvider {
  @override
  List<WeekTaskModel> get completedTasks => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapResponsiveApp({
    required Widget child,
    required double width,
    required double scale,
    required bool isDark,
    required AuthProvider authProvider,
    required SettingsProvider settingsProvider,
    required ChatProvider chatProvider,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
        ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
        ChangeNotifierProvider<DayTaskProvider>.value(
          value: _FakeDayTaskProvider(),
        ),
        ChangeNotifierProvider<LongGoalsProvider>.value(
          value: _FakeLongGoalsProvider(),
        ),
        ChangeNotifierProvider<WeekTaskProvider>.value(
          value: _FakeWeekTaskProvider(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.getLightTheme(),
        darkTheme: AppTheme.getDarkTheme(),
        themeMode: isDark ? material.ThemeMode.dark : material.ThemeMode.light,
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

  group('Auth, Profile & Settings Responsive & Theme Matrix', () {
    const widths = <double>[320, 360, 412, 768];
    const scales = <double>[1.0, 1.3, 1.6];

    final now = DateTime.utc(2026, 11, 26);
    final profile = UserProfile(
      id: 'user-widget-1',
      userId: 'user-widget-1',
      email: 'private_email@timechart.app',
      username: 'focused_student',
      displayName: 'Alex Achiever With Extended Display Name',
      about: 'Building daily execution momentum across tasks and goals.',
      subscriptionTier: 'pro',
      createdAt: now,
      updatedAt: now,
    );

    testWidgets(
      'Renders Auth, UserProfileCard, and Settings screens cleanly across widths, scales, Light and Dark themes',
      (tester) async {
        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details.exceptionAsString());
        };

        try {
          for (final isDark in [false, true]) {
            for (final width in widths) {
              for (final scale in scales) {
                await tester.binding.setSurfaceSize(Size(width, 900));
                final auth = _FakeAuthProvider();
                final settings = _FakeSettingsProvider(
                  UserSettings(id: 'user-widget-1', userId: 'user-widget-1'),
                );
                final chat = _FakeChatProvider();

                final screens = <(String, Widget)>[
                  ('SignInScreen', const SignInScreen()),
                  ('SignUpScreen', const SignUpScreen()),
                  ('ForgotPasswordScreen', const ForgotPasswordScreen()),
                  ('NewPasswordScreen', const NewPasswordScreen()),
                  (
                    'UserProfileCard',
                    Scaffold(
                      body: SingleChildScrollView(
                        child: UserProfileCard(
                          profile: profile,
                          isOwnProfile: false,
                        ),
                      ),
                    ),
                  ),
                  ('ModulesSettingsScreen', const ModulesSettingsScreen()),
                  (
                    'AppearanceSettingsScreen',
                    const AppearanceSettingsScreen(),
                  ),
                  ('ChatSettingsScreen', const ChatSettingsScreen()),
                  ('FeedbackScreen', const FeedbackScreen()),
                  ('AboutScreen', const AboutScreen()),
                  (
                    'TermsAndConditionsScreen',
                    const TermsAndConditionsScreen(),
                  ),
                ];

                for (final entry in screens) {
                  final beforeCount = errors.length;
                  await tester.pumpWidget(
                    wrapResponsiveApp(
                      child: entry.$2,
                      width: width,
                      scale: scale,
                      isDark: isDark,
                      authProvider: auth,
                      settingsProvider: settings,
                      chatProvider: chat,
                    ),
                  );
                  await tester.pump(const Duration(milliseconds: 50));
                  if (errors.length > beforeCount) {
                    errors[beforeCount] =
                        '[${entry.$1} w=$width scale=$scale dark=$isDark] ${errors[beforeCount]}';
                  }
                }
              }
            }
          }
          await tester.binding.setSurfaceSize(null);
          expect(
            errors,
            isEmpty,
            reason:
                'Unexpected Flutter layout/theme errors:\n${errors.join('\n')}',
          );
        } finally {
          FlutterError.onError = prevOnError;
        }
      },
    );

    testWidgets(
      'UserProfileCard hides private email when viewing another profile and shows it for owner',
      (tester) async {
        final settings = _FakeSettingsProvider(
          UserSettings(id: 'user-widget-1', userId: 'user-widget-1'),
        );
        final auth = _FakeAuthProvider();
        final chat = _FakeChatProvider();

        await tester.pumpWidget(
          wrapResponsiveApp(
            child: Scaffold(
              body: SingleChildScrollView(
                child: UserProfileCard(profile: profile, isOwnProfile: false),
              ),
            ),
            width: 390,
            scale: 1.0,
            isDark: false,
            authProvider: auth,
            settingsProvider: settings,
            chatProvider: chat,
          ),
        );
        await tester.pump();
        expect(find.text('private_email@timechart.app'), findsNothing);
        expect(find.text('@focused_student'), findsWidgets);

        await tester.pumpWidget(
          wrapResponsiveApp(
            child: Scaffold(
              body: SingleChildScrollView(
                child: UserProfileCard(profile: profile, isOwnProfile: true),
              ),
            ),
            width: 390,
            scale: 1.0,
            isDark: true,
            authProvider: auth,
            settingsProvider: settings,
            chatProvider: chat,
          ),
        );
        await tester.pump();
        expect(find.text('private_email@timechart.app'), findsOneWidget);
      },
    );

    testWidgets(
      'ModulesSettingsScreen toggles real persisted SettingsProvider flags on tap',
      (tester) async {
        final settings = _FakeSettingsProvider(
          UserSettings(id: 'user-widget-1', userId: 'user-widget-1'),
        );
        await tester.pumpWidget(
          wrapResponsiveApp(
            child: const ModulesSettingsScreen(),
            width: 390,
            scale: 1.0,
            isDark: false,
            authProvider: _FakeAuthProvider(),
            settingsProvider: settings,
            chatProvider: _FakeChatProvider(),
          ),
        );
        await tester.pump();

        expect(settings.bucketList.inspirationFeed, isTrue);
        await tester.scrollUntilVisible(find.text('Inspiration Feed'), 200);
        await tester.tap(find.text('Inspiration Feed'));
        await tester.pump();
        expect(settings.bucketList.inspirationFeed, isFalse);

        await tester.scrollUntilVisible(
          find.text('Allow Mentoring Requests'),
          200,
        );
        expect(settings.mentoring.allowMentoringRequests, isTrue);
        await tester.tap(find.text('Allow Mentoring Requests'));
        await tester.pump();
        expect(settings.mentoring.allowMentoringRequests, isFalse);
      },
    );

    test(
      'AppLinks legal URLs resolve to live GitHub Pages portal without dead domains',
      () {
        expect(
          AppLinks.officialWebsiteUrl,
          'https://abhiantal.github.io/timechart-web/',
        );
        expect(
          AppLinks.termsOfServiceUrl,
          'https://abhiantal.github.io/timechart-web/#terms',
        );
        expect(
          AppLinks.privacyPolicyUrl,
          'https://abhiantal.github.io/timechart-web/#terms',
        );
        expect(
          AppLinks.refundPolicyUrl,
          'https://abhiantal.github.io/timechart-web/#terms',
        );
        expect(
          AppLinks.gamifiedRulesUrl,
          'https://abhiantal.github.io/timechart-web/#billing',
        );
        expect(
          AppLinks.deleteAccountUrl,
          'https://abhiantal.github.io/timechart-web/#delete-account',
        );

        for (final url in [
          AppLinks.termsOfServiceUrl,
          AppLinks.privacyPolicyUrl,
          AppLinks.refundPolicyUrl,
          AppLinks.gamifiedRulesUrl,
          AppLinks.deleteAccountUrl,
        ]) {
          expect(url, isNot(contains('timechart.com')));
          expect(url, isNot(contains('timechart.app')));
        }
      },
    );

    testWidgets(
      'AboutScreen displays NextGen Technologies, all 16 core modules, and legal safety tile',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        try {
          await tester.pumpWidget(
            wrapResponsiveApp(
              child: const AboutScreen(),
              width: 390,
              scale: 1.0,
              isDark: true,
              authProvider: _FakeAuthProvider(),
              settingsProvider: _FakeSettingsProvider(
                UserSettings(id: 'user-widget-1', userId: 'user-widget-1'),
              ),
              chatProvider: _FakeChatProvider(),
            ),
          );
          await tester.pump();

          expect(find.textContaining('NextGen Technologies'), findsWidgets);
          expect(find.text('A. K. Antal'), findsOneWidget);

          final scrollableFinder = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(
            find.text('ALL 16 CORE MODULES'),
            250,
            maxScrolls: 60,
            scrollable: scrollableFinder,
          );
          expect(find.text('ALL 16 CORE MODULES'), findsOneWidget);

          await tester.scrollUntilVisible(
            find.text('Terms, Privacy & Data Safety'),
            250,
            maxScrolls: 60,
            scrollable: scrollableFinder,
          );
          expect(find.text('Terms, Privacy & Data Safety'), findsOneWidget);
          expect(find.text('Send Feedback & Suggestions'), findsOneWidget);
        } finally {
          await tester.binding.setSurfaceSize(null);
        }
      },
    );

    testWidgets(
      'TermsAndConditionsScreen filters Terms (18) and Privacy (8) sections under NextGen Technologies',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        try {
          await tester.pumpWidget(
            wrapResponsiveApp(
              child: const TermsAndConditionsScreen(),
              width: 390,
              scale: 1.0,
              isDark: false,
              authProvider: _FakeAuthProvider(),
              settingsProvider: _FakeSettingsProvider(
                UserSettings(id: 'user-widget-1', userId: 'user-widget-1'),
              ),
              chatProvider: _FakeChatProvider(),
            ),
          );
          await tester.pump();

          expect(find.textContaining('NextGen Technologies'), findsWidgets);
          expect(
            find.textContaining('A. K. Antal', findRichText: true),
            findsWidgets,
          );
          expect(find.text('Web Terms & Privacy'), findsOneWidget);
          expect(find.text('Web Account & Deletion Portal'), findsOneWidget);
          expect(find.textContaining('1.0.0 (Version 1)'), findsWidgets);
          expect(find.textContaining('December 2026'), findsWidgets);
          expect(find.text('All Policies (26)'), findsOneWidget);
          expect(find.text('Terms of Service (18)'), findsOneWidget);
          expect(find.text('Privacy & Permissions (8)'), findsOneWidget);
          expect(find.text('Account & Data Deletion'), findsOneWidget);
          expect(
            find.text('PART I • TERMS OF SERVICE (18 CLAUSES)'),
            findsOneWidget,
          );
          expect(
            find.text('PART II • PRIVACY POLICY & DATA SAFETY (8 CLAUSES)'),
            findsOneWidget,
          );
          expect(
            find.text(
              'PART III • ACCOUNT & DATA DELETION & RETENTION (3 SECTIONS)',
            ),
            findsOneWidget,
          );
          expect(find.text('(a)'), findsWidgets);
          expect(find.text('(b)'), findsWidgets);
          expect(find.text('Recurring Auto-Renewal'), findsOneWidget);
          expect(
            find.text('Refund Policy & Failed UPI Reversals'),
            findsOneWidget,
          );
          expect(find.text('Camera & Microphone'), findsOneWidget);

          await tester.ensureVisible(find.text('Collapse All'));
          await tester.tap(find.text('Collapse All'));
          await tester.pump();
          expect(find.text('Expand All'), findsOneWidget);
          expect(find.text('Recurring Auto-Renewal'), findsNothing);

          await tester.ensureVisible(find.text('Expand All'));
          await tester.tap(find.text('Expand All'));
          await tester.pump();
          expect(find.text('Collapse All'), findsOneWidget);
          expect(find.text('Recurring Auto-Renewal'), findsOneWidget);

          await tester.ensureVisible(find.text('Privacy & Permissions (8)'));
          await tester.tap(find.text('Privacy & Permissions (8)'));
          await tester.pump();
          expect(
            find.text('PART I • TERMS OF SERVICE (18 CLAUSES)'),
            findsNothing,
          );
          expect(
            find.text('PART II • PRIVACY POLICY & DATA SAFETY (8 CLAUSES)'),
            findsOneWidget,
          );

          await tester.ensureVisible(find.text('Terms of Service (18)'));
          await tester.tap(find.text('Terms of Service (18)'));
          await tester.pump();
          expect(
            find.text('PART I • TERMS OF SERVICE (18 CLAUSES)'),
            findsOneWidget,
          );
          expect(
            find.text('PART II • PRIVACY POLICY & DATA SAFETY (8 CLAUSES)'),
            findsNothing,
          );
          expect(
            find.text(
              'PART III • ACCOUNT & DATA DELETION & RETENTION (3 SECTIONS)',
            ),
            findsNothing,
          );

          await tester.ensureVisible(find.text('Account & Data Deletion'));
          await tester.tap(find.text('Account & Data Deletion'));
          await tester.pump();
          expect(
            find.text('PART I • TERMS OF SERVICE (18 CLAUSES)'),
            findsNothing,
          );
          expect(
            find.text('PART II • PRIVACY POLICY & DATA SAFETY (8 CLAUSES)'),
            findsNothing,
          );
          expect(
            find.text(
              'PART III • ACCOUNT & DATA DELETION & RETENTION (3 SECTIONS)',
            ),
            findsOneWidget,
          );
        } finally {
          await tester.binding.setSurfaceSize(null);
        }
      },
    );
  });
}
