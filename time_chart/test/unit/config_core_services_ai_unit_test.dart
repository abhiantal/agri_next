import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/features/personal/long_goal_ai_service.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/offline_ai_upgrade_manager.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/config/database_schema.dart';
import 'package:time_chart/config/env_config.dart';
import 'package:time_chart/core/Mode/navigation_bar_type.dart';
import 'package:time_chart/core/providers/base_provider.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/core/utils/deep_link_service.dart';
import 'package:time_chart/core/utils/location_timezone_service.dart';
import 'package:time_chart/core/utils/security_service.dart';

class _TestBaseProvider extends BaseProvider {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NovaCacheEngine().clear();
    TokenManagerService().clearCache();
  });

  group('Config & Schema Unit Tests', () {
    test('EnvConfig exposes valid non-crashing defaults and boolean flags', () {
      expect(EnvConfig.appName, isA<String>());
      expect(EnvConfig.supabaseUrl, isA<String>());
      expect(EnvConfig.supabaseAnonKey, isA<String>());
      expect(EnvConfig.powerSyncUrl, isA<String>());
      expect(EnvConfig.firebaseProjectId, isA<String>());
      expect(EnvConfig.localAiEnabled, isA<bool>());
      expect(EnvConfig.mempalaceEnabled, isA<bool>());
      expect(EnvConfig.isValid, isA<bool>());
    });

    test('PowerSync schema defines unique table names and core entities', () {
      expect(schema.tables.length, greaterThanOrEqualTo(30));
      final names = schema.tables.map((t) => t.name).toList();
      expect(names.toSet().length, names.length);
      expect(
        names,
        containsAll([
          'user_profiles',
          'user_settings',
          'day_tasks',
          'weekly_tasks',
          'long_goals',
          'bucket_models',
          'chats',
          'chat_messages',
          'notifications',
        ]),
      );
    });
  });

  group('Core Theme, NavigationMode, Provider & Utils Unit Tests', () {
    test('NavigationBarType social description uses community wording', () {
      expect(NavigationBarType.personal.displayName, isNotEmpty);
      expect(
        NavigationBarType.social.description.toLowerCase(),
        contains('community'),
      );
      expect(
        NavigationBarType.social.description.toLowerCase(),
        isNot(contains('widgets')),
      );
      expect(NavigationBarType.personal.icon, isA<IconData>());
      expect(NavigationBarType.personal.getPrimaryColor(false), isA<Color>());
      expect(NavigationBarType.social.getPrimaryColor(true), isA<Color>());
    });

    test(
      'AppTheme & CardColorHelper generate valid light and dark palettes',
      () {
        final light = AppTheme.getLightTheme();
        final dark = AppTheme.getDarkTheme();
        expect(light.brightness, Brightness.light);
        expect(dark.brightness, Brightness.dark);

        expect(CardColorHelper.getPriorityColor('high'), isA<Color>());
        final rough = CardColorHelper.moodColorForValue(2);
        final amazing = CardColorHelper.moodColorForValue(10);
        expect(rough, isNot(equals(amazing)));
        expect(
          CardColorHelper.getGradientTextColor(
            CardColorHelper.lowPriorityLight.first,
          ),
          isA<Color>(),
        );
      },
    );

    test(
      'BaseProvider lifecycle tracks loading/error and no-ops after dispose',
      () {
        final provider = _TestBaseProvider();
        expect(provider.isLoading, isFalse);
        provider.setLoading(true);
        expect(provider.isLoading, isTrue);
        provider.setError('sample');
        provider.dispose();

        expect(() => provider.notifyListeners(), returnsNormally);
        expect(() => provider.setLoading(false), returnsNormally);
        expect(() => provider.setError('after dispose'), returnsNormally);
      },
    );

    test(
      'SecurityService isolates session/module locks and hashes PINs',
      () async {
        final sec = SecurityService();
        await sec.setPin('123456');
        expect(await sec.validatePinRaw('123456'), isTrue);
        expect(await sec.validatePinRaw('654321'), isFalse);

        sec.unlockModule('notes');
        expect(sec.isModuleUnlocked('notes'), isTrue);
        sec.lockSession();
        expect(sec.isModuleUnlocked('notes'), isFalse);

        sec.unlockSession();
        await sec.clearPin();
      },
    );

    test(
      'LocationTimezoneService & DeepLinkService clean helpers work safely',
      () {
        expect(LocationTimezoneService.getDeviceTimezoneSync(), isNotEmpty);
        expect(DeepLinkService.cleanIdentifier(null), isNull);
        expect(DeepLinkService.cleanIdentifier('  '), isNull);
        expect(DeepLinkService.cleanIdentifier(' item-42 '), 'item-42');
      },
    );
  });

  group('AI Cache, TokenManager, OfflineEngine & Cleaner Unit Tests', () {
    test(
      'NovaCacheEngine keys isolate by userId and evict expired entries cleanly',
      () {
        final cache = NovaCacheEngine();
        final k1 = cache.generateKey(
          prompt: 'Plan my day',
          systemPrompt: 'sys',
          contextType: 'day_task',
          userId: 'user-a',
        );
        final k2 = cache.generateKey(
          prompt: 'Plan my day',
          systemPrompt: 'sys',
          contextType: 'day_task',
          userId: 'user-b',
        );
        expect(k1.length, 64);
        expect(k1, isNot(equals(k2)));

        cache.put(
          key: k1,
          response: 'User A response',
          tokens: 25,
          ttl: const Duration(minutes: 5),
        );
        expect(cache.get(k1)?.response, 'User A response');

        cache.put(
          key: k2,
          response: 'Already expired',
          tokens: 10,
          ttl: const Duration(milliseconds: -10),
        );
        expect(cache.get(k2), isNull);
      },
    );

    test(
      'TokenManagerService initializes, counts usage, resets cleanly on dispose',
      () async {
        final tm = TokenManagerService();
        await tm.initialize();
        expect(tm.isInitialized, isTrue);

        await tm.incrementUsage('u1', 350);
        final stats = await tm.getUsageStats('u1');
        expect(stats['tokensUsed'], 350);
        expect(stats['tokenLimit'], greaterThan(0));
        expect(tm.estimateTokensFromText('12345678'), 2);
        expect(
          tm.estimateTokensFromMessages(prompt: 'abcd', systemPrompt: 'efgh'),
          12,
        );

        await tm.resetUsage('u1');
        final afterReset = await tm.getUsageStats('u1');
        expect(afterReset['tokensUsed'], 0);

        tm.dispose();
        expect(tm.isInitialized, isFalse);
      },
    );

    test(
      'NovaOfflineEngine, OfflineAiUpgradeManager, AiMarkdownCleaner & Exceptions',
      () async {
        final offline = NovaOfflineEngine();
        expect(
          offline.generateDayTaskCaption(taskName: 'Physics', progress: 90),
          contains('Physics'),
        );
        expect(
          offline.generateWeeklySuggestion(
            taskName: 'Reading',
            completedDays: 4,
            totalDays: 7,
          ),
          contains('Reading'),
        );
        expect(offline.generateDailyQuestions(dayOfWeek: 'Friday').length, 8);

        final manager = OfflineAiUpgradeManager();
        await manager.queueUpgrade(
          type: 'day_task_insights',
          recordId: 'dt-1',
          userId: 'u1',
        );
        manager.dispose();

        final cleaned = AiMarkdownCleaner.clean(
          '<think>internal</think><p>Stay <strong>focused</strong> &amp; calm.</p>',
        );
        expect(cleaned, isNot(contains('<think>')));
        expect(cleaned, contains('Stay focused & calm.'));

        expect(const AIOfflineException().toString(), isNotEmpty);
        expect(const AIQuotaExceededException().toString(), isNotEmpty);
      },
    );
  });
}
