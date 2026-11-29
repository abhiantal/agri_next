import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/config/database_schema.dart';
import 'package:time_chart/config/env_config.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/features/nova_chat_bot/screens/ai_chat_screen.dart';
import 'package:time_chart/user_settings/screens/all_plans_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NovaCacheEngine().clear();
    TokenManagerService().clearCache();
  });

  group('Config, Core, Services & AI System Smoke Tests', () {
    test(
      'EnvConfig, PowerSync schema & AppRoutes configuration mount safely',
      () {
        expect(EnvConfig.appName, isNotEmpty);
        expect(schema.tables.length, greaterThanOrEqualTo(30));

        final taskWidget = AppRoutes.resolveAppPathToWidget('/task/smoke-1');
        final goalWidget = AppRoutes.resolveAppPathToWidget('/goal/smoke-2');
        final bucketWidget = AppRoutes.resolveAppPathToWidget(
          '/bucket/smoke-3',
        );
        final diaryWidget = AppRoutes.resolveAppPathToWidget('/diary/smoke-4');
        final aiWidget = AppRoutes.resolveAppPathToWidget('/ai');
        final squadWidget = AppRoutes.resolveAppPathToWidget('/squad');

        expect(taskWidget, isA<TaskDeepLinkLoader>());
        expect(goalWidget, isA<GoalDeepLinkLoader>());
        expect(bucketWidget, isA<BucketDeepLinkLoader>());
        expect(diaryWidget, isA<DiaryDeepLinkLoader>());
        expect(aiWidget, isA<AiChatScreen>());
        expect(squadWidget, isA<AllPlansScreen>());
        expect(AppRoutes.router, isNotNull);
      },
    );

    test('AppLinks templates match canonical hosts and custom URI schemes', () {
      final sharedUrl = AppLinks.sharedItemUrl('long_goal', 'g-77');
      final sharedDeep = AppLinks.sharedItemDeepLink('day_task', 't-88');

      expect(sharedUrl, startsWith(AppLinks.webBaseUrl));
      expect(sharedUrl, endsWith('/g-77'));
      expect(sharedDeep, startsWith('${AppLinks.appScheme}://'));
      expect(sharedDeep, endsWith('/t-88'));

      final msg = AppLinks.goalShareMessage(
        title: 'Finish Compiler Project',
        goalId: 'g-77',
        progress: 75,
      );
      expect(msg, contains('Finish Compiler Project'));
      expect(msg, contains('75% Completed'));
    });

    test(
      'UniversalAIService batch verification & offline engine execute end-to-end without network',
      () async {
        final ai = UniversalAIService();
        final results = await ai.batchVerifyFeedbacks(
          taskDescription: 'Complete chapter 4 algorithms notes',
          expectedOutcome: 'Detailed summary uploaded',
          timeline: const {'minutes': 45},
          feedbacks: const [
            {'text': 'Completed full algorithmic proof notes and diagrams'},
            {'text': 'short'},
            {
              'text': '',
              'mediaUrls': ['https://example.com/evidence.png'],
            },
          ],
        );

        expect(results.length, 3);
        expect(results[0]['isPass'], isTrue);
        expect(results[1]['isPass'], isFalse);
        expect(results[2]['isPass'], isTrue);

        final plan = NovaOfflineEngine().generateBucketPlan(
          bucketTitle: 'Read 12 Systems Books',
        );
        expect(plan['summary'], isNotNull);
      },
    );
  });
}
