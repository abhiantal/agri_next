import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/Authentication/screens/new_password_screen.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/config/pin_entry_screen.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/utils/deep_link_service.dart';
import 'package:time_chart/core/utils/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SecurityService().lockSession();
    NovaCacheEngine().clear();
    TokenManagerService().clearCache();
  });

  group('Config, Core, Services & AI Integration Flows', () {
    test(
      'DeepLinkService normalizes schemes, punctuation, fragments, and resolves widgets end-to-end',
      () {
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse('timechart://task/dt-101,'),
          ),
          '/task/dt-101',
        );
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse('timechart://long_goal/lg-202'),
          ),
          '/goal/lg-202',
        );
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse(
              'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/timechart/bucket_model/bkt-303)',
            ),
          ),
          '/bucket/bkt-303',
        );
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse('timechart://diary_entry/d-404;'),
          ),
          '/diary/d-404',
        );
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse('timechart://join?c=comm-505'),
          ),
          '/join/comm-505',
        );
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse('https://example.com/auth#type=recovery'),
          ),
          '/reset-password-new',
        );
        expect(
          DeepLinkService.resolveUriToAppPath(
            Uri.parse('timechart://login-callback?code=abc'),
          ),
          '/login-callback',
        );

        expect(
          DeepLinkService.resolveUriToWidget(
            Uri.parse('timechart://task/dt-101'),
          ),
          isA<TaskDeepLinkLoader>(),
        );
        expect(
          DeepLinkService.resolveUriToWidget(
            Uri.parse('timechart://reset-password'),
          ),
          isA<NewPasswordScreen>(),
        );
      },
    );

    testWidgets(
      'End-to-end module PIN lifecycle: set salted hash -> verify in PinEntryScreen -> lockSession -> clear',
      (tester) async {
        final sec = SecurityService();
        await sec.setModulePin('notes_lock', '739150');
        expect(sec.isModuleUnlocked('notes_lock'), isFalse);

        var unlockedCallbackFired = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: PinEntryScreen(
              title: 'Notes Vault',
              message: 'Enter your 6-digit PIN',
              moduleKey: 'notes_lock',
              onSuccess: () => unlockedCallbackFired = true,
            ),
          ),
        );
        await tester.pump();

        // Enter wrong PIN first
        for (final digit in ['1', '1', '1', '1', '1', '1']) {
          await tester.tap(find.text(digit));
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.pump(const Duration(milliseconds: 250));
        expect(unlockedCallbackFired, isFalse);
        expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);

        // Enter correct PIN
        for (final digit in ['7', '3', '9', '1', '5', '0']) {
          await tester.tap(find.text(digit));
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.pump(const Duration(milliseconds: 250));

        expect(unlockedCallbackFired, isTrue);
        expect(sec.isModuleUnlocked('notes_lock'), isTrue);

        sec.lockSession();
        expect(sec.isModuleUnlocked('notes_lock'), isFalse);

        await sec.clearPin();
        expect(
          await sec.validatePinRaw('739150', moduleKey: 'notes_lock'),
          isFalse,
        );
      },
    );

    test(
      'AI pipeline coalesces concurrent requests via SingleFlight, isolates user caches, cleans output, and tracks quotas',
      () async {
        final cache = NovaCacheEngine();
        final tokens = TokenManagerService();
        final offline = NovaOfflineEngine();
        await tokens.initialize();

        const userA = 'integration-user-a';
        const userB = 'integration-user-b';
        final keyA = cache.generateKey(
          prompt: 'Weekly review feedback',
          contextType: 'week_task',
          userId: userA,
        );
        final keyB = cache.generateKey(
          prompt: 'Weekly review feedback',
          contextType: 'week_task',
          userId: userB,
        );

        var fetcherCalls = 0;
        Future<Map<String, dynamic>?> simulatedFetch() async {
          fetcherCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          final rawSuggestion = offline.generateWeeklySuggestion(
            taskName: 'System Design',
            completedDays: 6,
            totalDays: 7,
          );
          final cleaned = AiMarkdownCleaner.clean(
            '<think>r</think>$rawSuggestion',
          );
          return {
            'response': cleaned,
            'tokens': tokens.estimateTokensFromText(cleaned),
          };
        }

        final parallelResults = await Future.wait(
          List.generate(
            5,
            (_) => cache.singleFlight(key: keyA, fetcher: simulatedFetch),
          ),
        );

        expect(fetcherCalls, 1);
        final text = parallelResults.first!['response'] as String;
        final used = parallelResults.first!['tokens'] as int;
        cache.put(key: keyA, response: text, tokens: used);

        expect(cache.get(keyA)?.response, equals(text));
        expect(cache.get(keyB), isNull);

        await tokens.incrementUsage(userA, used);
        final statsA = await tokens.getUsageStats(userA);
        final statsB = await tokens.getUsageStats(userB);
        expect(statsA['tokensUsed'], used);
        expect(statsB['tokensUsed'], 0);

        tokens.dispose();
      },
    );
  });
}
