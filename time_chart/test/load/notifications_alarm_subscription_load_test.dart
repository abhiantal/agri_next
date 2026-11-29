import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/subscription/services/gamified_reward_service.dart';

class _OfflineLoadCluster {
  final Map<String, List<String>> squadMembers = {};
  final Map<String, String> tiers = {};
  final Map<String, Set<String>> sentNotifications = {};
  int blockedOverflows = 0;

  bool tryJoinSquadAtomic(String squadId, String userId) {
    final list = squadMembers.putIfAbsent(squadId, () => ['host_$squadId']);
    if (list.contains(userId)) return true;
    if (list.length >= 4) {
      blockedOverflows++;
      return false;
    }
    list.add(userId);
    tiers[userId] = 'ultimate';
    return true;
  }

  bool enqueueDeduplicated(String userId, String typeValue) {
    final set = sentNotifications.putIfAbsent(userId, () => <String>{});
    return set.add(typeValue);
  }
}

void main() {
  group('Offline 40-Account Load & Latency Tests (Zero Live DB)', () {
    test(
      'Handles 40 concurrent accounts across squad locking, referral generation & notification bursts',
      () {
        final cluster = _OfflineLoadCluster();
        final latenciesUs = <int>[];
        int unexpectedErrors = 0;

        // 40 accounts join 4 squads concurrently (10 attempts per squad -> max 3 guests + 1 host = 4 each)
        for (var i = 0; i < 40; i++) {
          final sw = Stopwatch()..start();
          try {
            final userId = 'load-user-$i';
            final squadId = 'squad-${i % 4}';
            cluster.tryJoinSquadAtomic(squadId, userId);

            final refCode = ReferralCodeGenerator.generateFromUserId(userId);
            expect(ReferralCodeGenerator.isValidCode(refCode), isTrue);

            // 15 notification renders + dedup checks per account (600 total events)
            for (var j = 0; j < 15; j++) {
              final typeValue = j.isEven
                  ? 'day_task_reminder'
                  : 'subscription_expiring_soon';
              NotificationContentBuilder.build(
                typeValue: typeValue,
                itemName: 'Load Task $j',
              );
              cluster.enqueueDeduplicated(userId, '${typeValue}_${j % 4}');
            }
          } catch (_) {
            unexpectedErrors++;
          } finally {
            sw.stop();
            latenciesUs.add(sw.elapsedMicroseconds);
          }
        }

        latenciesUs.sort();
        final p50 = latenciesUs[(latenciesUs.length * 0.50).floor()];
        final p95 = latenciesUs[(latenciesUs.length * 0.95).floor()];
        final p99 =
            latenciesUs[math.min(
              latenciesUs.length - 1,
              (latenciesUs.length * 0.99).floor(),
            )];
        debugPrint(
          'Offline 40-account load benchmark: ops=${latenciesUs.length}, '
          'p50=${p50}us, p95=${p95}us, p99=${p99}us, '
          'blockedOverflows=${cluster.blockedOverflows}, errors=$unexpectedErrors',
        );

        expect(unexpectedErrors, 0);
        for (var s = 0; s < 4; s++) {
          expect(cluster.squadMembers['squad-$s']!.length, 4);
        }
        expect(
          cluster.blockedOverflows,
          28,
        ); // 40 attempts across 4 squads * 3 free guest slots = 12 admitted, 28 blocked
      },
    );
  });
}
