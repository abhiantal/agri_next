import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/core/utils/deep_link_service.dart';
import 'package:time_chart/core/utils/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
    'Offline 45-Account Config, Core, Services & AI Load Test (Zero Live DB)',
    () {
      setUp(() {
        SharedPreferences.setMockInitialValues({});
        NovaCacheEngine().clear();
        TokenManagerService().clearCache();
      });

      test(
        'Processes 45 simulated accounts concurrently across PIN hashing, NovaCacheEngine SingleFlight, TokenManagerService quotas, and Offline AI fallback',
        () async {
          final security = SecurityService();
          final cache = NovaCacheEngine();
          final tokens = TokenManagerService();
          final offline = NovaOfflineEngine();
          await tokens.initialize();

          final latenciesUs = <int>[];
          var fetchExecutions = 0;
          var unexpectedErrors = 0;

          await Future.wait(
            List.generate(45, (i) async {
              final sw = Stopwatch()..start();
              try {
                final uid = 'load-core-user-$i';
                final moduleKey = 'vault_$i';
                final pin = '${100000 + i}';

                // 1. Per-account salted SHA-256 module PIN write + validation
                await security.setModulePin(moduleKey, pin);
                expect(
                  await security.validatePinRaw(pin, moduleKey: moduleKey),
                  isTrue,
                );
                expect(
                  await security.validatePinRaw('999999', moduleKey: moduleKey),
                  isFalse,
                );

                // 2. Per-user AI cache key isolation + SingleFlight coalescing
                final key = cache.generateKey(
                  prompt: 'Summarize deep-work goal #$i',
                  systemPrompt: 'concise',
                  contextType: 'day_task',
                  userId: uid,
                );
                final sharedKey = cache.generateKey(
                  prompt: 'shared-cohort-digest',
                  contextType: 'cohort',
                  userId: 'cohort-${i % 9}',
                );

                final sfResult = await cache.singleFlight(
                  key: sharedKey,
                  fetcher: () async {
                    fetchExecutions++;
                    await Future<void>.delayed(const Duration(milliseconds: 2));
                    return {
                      'text': 'Cohort digest for group ${i % 9}',
                      'tokens': 42,
                    };
                  },
                );
                expect(sfResult?['tokens'], 42);

                final offlinePlan = offline.generateBucketPlan(
                  bucketTitle: 'Milestone $i',
                );
                final summary = AiMarkdownCleaner.clean(
                  '<think>plan</think>**${offlinePlan['summary']}**',
                );
                cache.put(
                  key: key,
                  response: summary,
                  tokens: tokens.estimateTokensFromText(summary),
                );
                expect(cache.get(key)?.response, isNotEmpty);

                // 3. Token quota accounting & identifier cleanup
                expect(await tokens.canUseTokens(uid, 120), isTrue);
                expect(await tokens.incrementUsage(uid, 120), isTrue);
                expect(DeepLinkService.cleanIdentifier(' goal-$i '), 'goal-$i');
              } catch (_) {
                unexpectedErrors++;
              } finally {
                sw.stop();
                latenciesUs.add(sw.elapsedMicroseconds);
              }
            }),
          );

          latenciesUs.sort();
          final p50 = latenciesUs[(latenciesUs.length * 0.50).floor()];
          final p95 = latenciesUs[(latenciesUs.length * 0.95).floor()];
          final p99 =
              latenciesUs[math.min(
                latenciesUs.length - 1,
                (latenciesUs.length * 0.99).floor(),
              )];

          debugPrint(
            'Offline 45-account Config/Core/AI load benchmark: '
            'accounts=45, coalescedFetches=$fetchExecutions, cacheSize=${cache.size}, '
            'p50=${p50}us, p95=${p95}us, p99=${p99}us, errors=$unexpectedErrors',
          );

          expect(unexpectedErrors, 0);
          expect(fetchExecutions, lessThanOrEqualTo(9));
          expect(cache.size, 45);
          await security.clearPin();
        },
      );
    },
  );
}
