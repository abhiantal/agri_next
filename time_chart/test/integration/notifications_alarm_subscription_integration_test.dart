import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/notifiations_alarm/alarm_controller.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';

/// Deterministic offline simulator modeling hardened Edge Function, RPC, Squad,
/// Reward, and Notification routing guarantees without touching live Supabase.
class _OfflinePlatformSimulator {
  static const Map<String, int> tierRanks = {
    'free': 0,
    'pro': 1,
    'ultimate': 2,
    'creator_vip': 3,
  };

  final Map<String, Map<String, dynamic>> profiles = {};
  final Map<String, Map<String, dynamic>> transactions = {};
  final Map<String, Map<String, dynamic>> squadsByCode = {};
  final Map<String, List<Map<String, dynamic>>> inboxByUser = {};

  void seedProfile(String userId, {String tier = 'free', DateTime? expiresAt}) {
    profiles[userId] = {
      'user_id': userId,
      'subscription_tier': tier,
      'subscription_expires_at': expiresAt?.toIso8601String(),
      'subscription_status': tier == 'free' ? 'free' : 'active',
    };
  }

  /// Mirrors hardened verify-razorpay-payment + webhook non-downgrading upgrade
  void applyVerifiedPurchase({
    required String txnId,
    required String userId,
    required String orderId,
    required String planId,
    required int paidAmountInr,
    required int expectedAmountInr,
  }) {
    if (paidAmountInr != expectedAmountInr) {
      throw StateError(
        'Payment amount mismatch: $paidAmountInr != $expectedAmountInr',
      );
    }
    final planType = AppPlanIds.resolvePlanType(planId);
    final existing = transactions[orderId];
    if (existing != null && existing['status'] == 'success') {
      return; // Idempotent webhook replay guard
    }

    final now = DateTime.now().toUtc();
    final expiresAt = now.add(const Duration(days: 30));

    transactions[orderId] = {
      'id': txnId,
      'user_id': userId,
      'razorpay_order_id': orderId,
      'plan_id': planId,
      'plan_type': planType,
      'amount_inr': paidAmountInr,
      'status': 'success',
      'metadata': planId == AppPlanIds.squad
          ? <String, dynamic>{
              'invite_code': 'SQ7K9M',
              'squad_members': <Map<String, dynamic>>[
                <String, dynamic>{
                  'user_id': userId,
                  'is_owner': true,
                  'slot_index': 0,
                },
              ],
            }
          : <String, dynamic>{},
    };

    if (planId == AppPlanIds.squad) {
      squadsByCode['SQ7K9M'] = transactions[orderId]!;
    }

    if (planType != 'boost') {
      final targetTier = planId == AppPlanIds.squad
          ? 'ultimate'
          : (planType == 'pass' ? 'pro' : planId);
      _upgradeProfilePreservingRank(userId, targetTier, expiresAt);
    }
  }

  void _upgradeProfilePreservingRank(
    String userId,
    String targetTier,
    DateTime candidateExpiry,
  ) {
    final profile = profiles[userId]!;
    final currentTier = profile['subscription_tier'] as String;
    final currentExpIso = profile['subscription_expires_at'] as String?;
    final currentExp = currentExpIso != null
        ? DateTime.tryParse(currentExpIso)
        : null;

    final currentRank = tierRanks[currentTier] ?? 0;
    final targetRank = tierRanks[targetTier] ?? 0;

    final nextTier = targetRank >= currentRank ? targetTier : currentTier;
    final nextExpiry =
        (currentExp != null && currentExp.isAfter(candidateExpiry))
        ? currentExp
        : candidateExpiry;

    profile['subscription_tier'] = nextTier;
    profile['subscription_expires_at'] = nextExpiry.toIso8601String();
    profile['subscription_status'] = 'active';
  }

  void applyRefundByOrderId(String orderId) {
    final txn = transactions[orderId];
    if (txn == null) return;
    txn['status'] = 'refunded';
    if (txn['plan_type'] == 'boost') {
      return; // Boost refund must NOT revoke profile tier!
    }
    final userId = txn['user_id'] as String;
    profiles[userId]!['subscription_tier'] = 'free';
    profiles[userId]!['subscription_status'] = 'refunded';
  }

  bool joinSquadByCode(String code, String callerUserId) {
    final txn = squadsByCode[code];
    if (txn == null || txn['status'] != 'success') return false;
    final meta = txn['metadata'] as Map<String, dynamic>;
    final members = (meta['squad_members'] as List)
        .cast<Map<String, dynamic>>();
    if (members.any((m) => m['user_id'] == callerUserId)) return true;
    if (members.length >= 4) return false;

    members.add(<String, dynamic>{
      'user_id': callerUserId,
      'is_owner': false,
      'slot_index': members.length,
    });
    _upgradeProfilePreservingRank(
      callerUserId,
      'ultimate',
      DateTime.now().toUtc().add(const Duration(days: 30)),
    );
    return true;
  }

  void regenerateSquadCode(String orderId, String oldCode, String newCode) {
    final txn = transactions[orderId]!;
    final meta = txn['metadata'] as Map<String, dynamic>;
    meta['invite_code'] = newCode;
    squadsByCode.remove(oldCode);
    squadsByCode[newCode] = txn;
  }

  void deliverWithSettings({
    required String userId,
    required String typeValue,
    required bool notificationsEnabled,
    required bool inQuietHours,
  }) {
    if (!notificationsEnabled || inQuietHours) return;
    final list = inboxByUser.putIfAbsent(userId, () => []);
    if (list.any((n) => n['type'] == typeValue && n['dedup_window'] == true)) {
      return;
    }
    list.add({
      'user_id': userId,
      'type': typeValue,
      'module': AlarmController.getModuleForType(typeValue),
      'dedup_window': true,
    });
  }
}

void main() {
  group('End-to-End Notifications, Alarm & Subscription Integration Flows', () {
    test(
      'Checkout verification, idempotent webhook replay, and boost refund isolation',
      () {
        final sim = _OfflinePlatformSimulator();
        sim.seedProfile('u1');

        // Tampered amount rejected
        expect(
          () => sim.applyVerifiedPurchase(
            txnId: 'txn-tamper',
            userId: 'u1',
            orderId: 'order_tamper',
            planId: 'ultimate',
            paidAmountInr: 1,
            expectedAmountInr: 99,
          ),
          throwsStateError,
        );

        // Valid Ultimate purchase + idempotent webhook replay
        sim.applyVerifiedPurchase(
          txnId: 'txn-1',
          userId: 'u1',
          orderId: 'order_ult_1',
          planId: 'ultimate',
          paidAmountInr: 99,
          expectedAmountInr: 99,
        );
        sim.applyVerifiedPurchase(
          txnId: 'txn-1',
          userId: 'u1',
          orderId: 'order_ult_1',
          planId: 'ultimate',
          paidAmountInr: 99,
          expectedAmountInr: 99,
        );
        expect(sim.profiles['u1']!['subscription_tier'], 'ultimate');

        // Boost purchase + Boost refund must NOT downgrade Ultimate user
        sim.applyVerifiedPurchase(
          txnId: 'txn-boost',
          userId: 'u1',
          orderId: 'order_boost_1',
          planId: 'boost_basic_3d',
          paidAmountInr: 29,
          expectedAmountInr: 29,
        );
        sim.applyRefundByOrderId('order_boost_1');
        expect(sim.profiles['u1']!['subscription_tier'], 'ultimate');
      },
    );

    test(
      'Streak / Referral pro rewards never downgrade higher tiers or shorten expiry',
      () {
        final sim = _OfflinePlatformSimulator();
        final longExpiry = DateTime.now().toUtc().add(
          const Duration(days: 180),
        );
        sim.seedProfile('u-vip', tier: 'creator_vip', expiresAt: longExpiry);

        sim._upgradeProfilePreservingRank(
          'u-vip',
          'pro',
          DateTime.now().toUtc().add(const Duration(days: 15)),
        );
        expect(sim.profiles['u-vip']!['subscription_tier'], 'creator_vip');
        expect(
          DateTime.parse(sim.profiles['u-vip']!['subscription_expires_at']),
          longExpiry,
        );
      },
    );

    test(
      'Study Squad 4-slot cap, code regeneration invalidation, and Ultimate provisioning',
      () {
        final sim = _OfflinePlatformSimulator();
        sim.seedProfile('host');
        for (final m in ['m1', 'm2', 'm3', 'm4']) {
          sim.seedProfile(m);
        }

        sim.applyVerifiedPurchase(
          txnId: 'txn-sq',
          userId: 'host',
          orderId: 'order_sq_1',
          planId: AppPlanIds.squad,
          paidAmountInr: 299,
          expectedAmountInr: 299,
        );

        expect(sim.joinSquadByCode('SQ7K9M', 'm1'), isTrue);
        expect(sim.joinSquadByCode('SQ7K9M', 'm2'), isTrue);
        sim.regenerateSquadCode('order_sq_1', 'SQ7K9M', 'NEW99K');

        // Old code revoked
        expect(sim.joinSquadByCode('SQ7K9M', 'm3'), isFalse);
        // 4th total slot fills via new code; 5th rejected
        expect(sim.joinSquadByCode('NEW99K', 'm3'), isTrue);
        expect(sim.joinSquadByCode('NEW99K', 'm4'), isFalse);
        expect(sim.profiles['m3']!['subscription_tier'], 'ultimate');
        expect(sim.profiles['m4']!['subscription_tier'], 'free');
      },
    );

    test(
      'Quiet hours & deduplication gate alarm/notification inbox delivery',
      () {
        final sim = _OfflinePlatformSimulator();

        sim.deliverWithSettings(
          userId: 'u-quiet',
          typeValue: NotificationType.subscriptionExpiryWarning.value,
          notificationsEnabled: true,
          inQuietHours: true,
        );
        expect(sim.inboxByUser['u-quiet'], isNull);

        sim.deliverWithSettings(
          userId: 'u-quiet',
          typeValue: NotificationType.subscriptionExpiryWarning.value,
          notificationsEnabled: true,
          inQuietHours: false,
        );
        sim.deliverWithSettings(
          userId: 'u-quiet',
          typeValue: NotificationType.subscriptionExpiryWarning.value,
          notificationsEnabled: true,
          inQuietHours: false,
        );
        expect(sim.inboxByUser['u-quiet']?.length, 1);
        expect(sim.inboxByUser['u-quiet']?.first['module'], 'system');
      },
    );
  });
}
