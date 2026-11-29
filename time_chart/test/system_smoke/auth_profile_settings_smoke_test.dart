import 'package:flutter/material.dart' hide ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/Authentication/screens/forgot_password_screen.dart';
import 'package:time_chart/Authentication/screens/new_password_screen.dart';
import 'package:time_chart/Authentication/screens/signin_screen.dart';
import 'package:time_chart/Authentication/screens/signup_screen.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/user_settings/screens/chat_settings_screen.dart';
import 'package:time_chart/user_settings/screens/modules_settings_screen.dart';
import 'package:time_chart/user_settings/screens/social_settings_screen.dart';

class _SmokeAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  bool get isAuthenticating => false;

  @override
  bool get isLoading => false;

  @override
  bool get isAuthenticated => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SmokeSettingsProvider extends ChangeNotifier
    implements SettingsProvider {
  final UserSettings _settings = UserSettings(
    id: 'smoke-u1',
    userId: 'smoke-u1',
  );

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SmokeChatProvider extends ChangeNotifier implements ChatProvider {
  final List<String> deletedIds = [];
  final List<ChatModel> _chats = [
    ChatModel(
      id: 'chat-smoke-1',
      name: 'Study Hub',
      type: ChatType.group,
      createdBy: 'smoke-u1',
      createdAt: DateTime.utc(2026, 11, 26),
      updatedAt: DateTime.utc(2026, 11, 26),
    ),
  ];

  @override
  List<ChatModel> get chats => List.unmodifiable(_chats);

  @override
  List<ChatModel> get archivedChats => const [];

  @override
  Future<void> dissolveOrDeleteChat(String chatId) async {
    deletedIds.add(chatId);
    _chats.removeWhere((c) => c.id == chatId);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Auth, Profile & Settings Critical System Smoke Tests', () {
    testWidgets(
      'SignUp form enforces username charset and SignIn/Reset flows mount cleanly',
      (tester) async {
        final auth = _SmokeAuthProvider();
        final settings = _SmokeSettingsProvider();

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>.value(value: auth),
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(390, 844),
                  disableAnimations: true,
                ),
                child: SignUpScreen(),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextFormField).first, 'bad user!');
        await tester.ensureVisible(find.byType(ElevatedButton));
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();
        expect(
          find.text('Use only letters, numbers, and underscores'),
          findsOneWidget,
        );

        for (final screen in const [
          SignInScreen(),
          ForgotPasswordScreen(),
          NewPasswordScreen(),
          ModulesSettingsScreen(),
          SocialSettingsScreen(),
        ]) {
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>.value(value: auth),
                ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ],
              child: MaterialApp(
                theme: AppTheme.getDarkTheme(),
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(390, 844),
                    disableAnimations: true,
                  ),
                  child: screen,
                ),
              ),
            ),
          );
          await tester.pump();
        }
      },
    );

    testWidgets(
      'ChatSettingsScreen Delete All Chats invokes ChatProvider.dissolveOrDeleteChat',
      (tester) async {
        final chatProvider = _SmokeChatProvider();
        final settings = _SmokeSettingsProvider();

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: const ChatSettingsScreen(),
            ),
          ),
        );
        await tester.pump();

        await tester.scrollUntilVisible(find.text('Delete all chats'), 200);
        await tester.tap(find.text('Delete all chats'));
        await tester.pumpAndSettle();

        expect(find.text('Delete All Chats?'), findsOneWidget);
        await tester.tap(find.text('Delete All'));
        await tester.pumpAndSettle();

        expect(chatProvider.deletedIds, ['chat-smoke-1']);
        expect(chatProvider.chats, isEmpty);
      },
    );
  });
}
