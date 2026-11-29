import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/media_utility/drawing_painter.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/widgets/error_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall methodCall) async => ['wifi'],
      );

  group('Offline 45-Account Media Utility, Reward Tags & Shared Widgets Load Test', () {
    setUp(() {
      RewardManager.clearCache();
    });

    test(
      'Handles 45 concurrent accounts across RewardManager tiers, canonical media paths, drawing strokes & error formatting',
      () async {
        final service = UniversalMediaService();
        final latenciesUs = <int>[];
        var unexpectedErrors = 0;

        await Future.wait(
          List.generate(45, (i) async {
            final sw = Stopwatch()..start();
            try {
              final uid =
                  '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}';

              // 1. Reward calculations (task + dashboard summary, verifying unranked == rankBonus 0)
              final taskPkg = RewardManager.calculate(
                progress: (50 + (i % 50)).toDouble(),
                rating: 3.0 + ((i % 20) / 10.0),
                pointsEarned: 20 + i * 2,
                completedDays: 5 + (i % 25),
                totalDays: 30,
                hoursPerDay: 2,
                taskStack: 1 + (i % 5),
                source: RewardSource.values[i % RewardSource.values.length],
                onTimeCompletion: i.isEven,
              );
              final rt = RewardPackage.fromJson(taskPkg.toJson());
              expect(rt.tier, taskPkg.tier);

              final dashPkg = RewardManager.forDashboardSummary(
                globalRank: i == 0 ? 0 : i,
                pointsToday: 10 + i,
                totalPoints: 100 + i * 10,
                totalRewards: 1 + (i % 12),
                averageRating: 4.0,
                currentStreak: i % 30,
                longestStreak: 15,
                averageProgress: 70,
                pointsThisWeek: 120,
                bestTierAchieved: 'blaze',
                completionRateAll: 65,
                completionRateWeek: 75,
                completionRateToday: 80,
                dailyTasksPoints: 40,
                weeklyTasksPoints: 30,
                longGoalsPoints: 20,
                bucketListPoints: 10,
              );
              expect(dashPkg.points, greaterThan(0));

              // 2. Canonical path isolation across all 9 buckets + URL conversion
              final paths = <String>[];
              for (final bucket in MediaBucket.values) {
                final canonical = service.getCanonicalStoragePath(
                  userId: uid,
                  bucket: bucket,
                  customPath: 'rec-$i',
                  uniqueName: 'asset_$i.jpg',
                );
                expect(canonical, startsWith('$uid/'));
                paths.add(canonical);
                service.primeLocalCache(
                  canonical,
                  '/tmp/$i/${bucket.bucketName}.jpg',
                );
              }
              final enhanced = convertUrlsToEnhancedMedia(paths);
              expect(enhanced.length, MediaBucket.values.length);

              // 3. Per-account drawing strokes burst + undo
              final painterCtrl = DrawingOverlayController();
              painterCtrl.startStroke(Offset(i.toDouble(), i.toDouble()));
              painterCtrl.addPoint(Offset(i + 20.0, i + 15.0));
              painterCtrl.endStroke();
              expect(painterCtrl.strokes.length, 1);
              painterCtrl.undo();
              expect(painterCtrl.isEmpty, isTrue);
              painterCtrl.dispose();

              // 4. Error sanitization under burst
              final msg = ErrorHandler.formatErrorMessage(
                i.isEven ? 'SocketException: host fail' : 'TimeoutException',
              );
              expect(msg, isNotEmpty);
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
          'Offline 45-account Media/Rewards/Widgets load benchmark: '
          'accounts=45, p50=${p50}us, p95=${p95}us, p99=${p99}us, errors=$unexpectedErrors',
        );

        expect(unexpectedErrors, 0);
      },
    );
  });
}
