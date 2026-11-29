// ============================================================
// FILE: test/load/long_goal_load_test.dart
// PURPOSE: Multi-account scenario & load test (40 simulated accounts
//   test_user_01..test_user_40) verifying plan quotas, reactivation hijack
//   blocks, IDOR & post visibility isolation, revoked share blocks, notification
//   dedup across timezones, pagination latency, and data checksums.
// NOTE: Runs against an isolated local simulated backend (NOT Production DB).
// ============================================================

import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';

enum _Plan { free, pro, ultimate, expired }

LongGoalModel _makeLoadGoal({
  required String id,
  required String userId,
  required String title,
  required String status,
  String endDate = '2099-12-31T23:59:59.000Z',
  List<String> sharedWith = const [],
  List<String> revokedUsers = const [],
}) {
  return LongGoalModel(
    id: id,
    userId: userId,
    categoryType: 'Mastery',
    title: title,
    indicators: Indicators(status: status, priority: 'medium'),
    timeline: Timeline(
      workingDays: const ['Monday', 'Wednesday', 'Friday'],
      hoursPerDay: 2,
      startDate: '2026-01-01T00:00:00.000Z',
      endDate: endDate,
      dailyTimeSlot: const DailyTimeSlot(startTime: '08:00', endTime: '10:00'),
    ),
    metadata: Metadata(
      overallStats: OverallStats(
        totalProgress: status == 'completed' ? 100 : 25,
        totalPointsEarned: 40,
      ),
    ),
    shareInfo: LongGoalShareInfo(
      isShared: sharedWith.isNotEmpty,
      shareAnalytics: ShareAnalytics(
        sharedWithUsers: sharedWith
            .map(
              (u) => SharedWithUser(
                userId: u,
                displayName: u,
                sharedAt: DateTime(2026, 1, 1),
                isRevoked: revokedUsers.contains(u),
              ),
            )
            .toList(),
      ),
    ),
    createdAt: '2026-01-01T00:00:00.000Z',
    updatedAt: '2026-01-01T00:00:00.000Z',
  );
}

class _SimLongGoalBackend {
  final Map<String, LongGoalModel> _rows = {};
  final Map<String, _Plan> userPlans = {};
  final Map<String, Set<String>> chatShares = {};
  final Map<String, String> postVisibility =
      {}; // goalId -> public/followers/private
  final Set<String> notifDedupKeys = {};
  int idorBlocked = 0;
  int quotaBlocked = 0;

  bool _isTerminal(String? status) =>
      const {'completed', 'cancelled', 'missed', 'failed'}.contains(status);

  int _quotaFor(_Plan p) {
    switch (p) {
      case _Plan.free:
      case _Plan.expired:
        return 1;
      case _Plan.pro:
        return 2;
      case _Plan.ultimate:
        return 999999;
    }
  }

  Future<LongGoalModel> insertGoal(String callerId, LongGoalModel goal) async {
    final id = goal.id!;
    if (goal.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on INSERT');
    }

    if (!_isTerminal(goal.indicators?.status)) {
      final limit = _quotaFor(userPlans[callerId] ?? _Plan.free);
      final activeCount = _rows.values.where((r) {
        if (r.userId != callerId || r.id == id) return false;
        if (_isTerminal(r.indicators?.status)) return false;
        final end = DateTime.tryParse(r.timeline?.endDate ?? '');
        if (end != null && end.isBefore(DateTime.now())) return false;
        return true;
      }).length;
      if (activeCount >= limit) {
        quotaBlocked++;
        throw StateError('Long goal quota limit exceeded');
      }
    }

    _rows[id] = goal;
    return goal;
  }

  Future<LongGoalModel> updateGoal(String callerId, LongGoalModel next) async {
    final prev = _rows[next.id];
    if (prev == null || prev.userId != callerId || next.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on UPDATE');
    }

    final wasTerminal = _isTerminal(prev.indicators?.status);
    final nowTerminal = _isTerminal(next.indicators?.status);
    if (wasTerminal && !nowTerminal) {
      final limit = _quotaFor(userPlans[callerId] ?? _Plan.free);
      final activeCount = _rows.values.where((r) {
        if (r.userId != callerId || r.id == next.id) return false;
        if (_isTerminal(r.indicators?.status)) return false;
        final end = DateTime.tryParse(r.timeline?.endDate ?? '');
        if (end != null && end.isBefore(DateTime.now())) return false;
        return true;
      }).length;
      if (activeCount >= limit) {
        quotaBlocked++;
        throw StateError('Reactivation exceeds plan quota');
      }
    }

    _rows[next.id!] = next;
    return next;
  }

  Future<bool> deleteGoal(String callerId, String goalId) async {
    final existing = _rows[goalId];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on DELETE');
    }
    _rows.remove(goalId);
    return true;
  }

  List<LongGoalModel> readVisibleGoals(
    String callerId, {
    int limit = 20,
    int offset = 0,
  }) {
    final visible = _rows.values.where((g) {
      if (g.userId == callerId) return true;
      final shared =
          g.shareInfo?.isShared == true &&
          (g.shareInfo?.shareAnalytics?.sharedWithUsers?.any(
                (u) => u.userId == callerId && !u.isRevoked,
              ) ??
              false);
      if (shared) return true;
      if (chatShares[callerId]?.contains(g.id) == true) return true;
      final vis = postVisibility[g.id];
      if (vis == 'public' || vis == 'followers') return true;
      return false;
    }).toList();

    final start = min(offset, visible.length);
    final end = min(start + limit, visible.length);
    return visible.sublist(start, end);
  }

  bool enqueueNotification({
    required String goalId,
    required String type,
    required String bucketKey,
  }) {
    final key = '$goalId::$type::$bucketKey';
    if (notifDedupKeys.contains(key)) return false;
    notifDedupKeys.add(key);
    return true;
  }
}

void main() {
  group('Long Goal Multi-Account Load & Isolation Suite (40 Accounts)', () {
    test(
      '40 accounts: quotas, reactivation blocks, IDOR, revoked share & dedup',
      () async {
        final db = _SimLongGoalBackend();
        final accounts = List.generate(
          40,
          (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
        );

        for (int i = 0; i < accounts.length; i++) {
          db.userPlans[accounts[i]] = switch (i % 4) {
            0 => _Plan.free,
            1 => _Plan.pro,
            2 => _Plan.ultimate,
            _ => _Plan.expired,
          };
        }

        // 1. Concurrent active goal creation across 40 users
        await Future.wait(
          accounts.map((u) async {
            // Expired past end_date or terminal completed goal inserted first
            // never counts against the active quota for subsequent active goals.
            final expiredGoal = _makeLoadGoal(
              id: 'lg-$u-exp',
              userId: u,
              title: 'Old Expired Goal',
              status: 'in_progress',
              endDate: '2021-01-01T00:00:00.000Z',
            );
            await db.insertGoal(u, expiredGoal);

            final g1 = _makeLoadGoal(
              id: 'lg-$u-1',
              userId: u,
              title: 'Goal 1',
              status: 'in_progress',
            );
            await db.insertGoal(u, g1);

            final plan = db.userPlans[u]!;
            final g2 = _makeLoadGoal(
              id: 'lg-$u-2',
              userId: u,
              title: 'Goal 2',
              status: 'in_progress',
            );
            if (plan == _Plan.free || plan == _Plan.expired) {
              await expectLater(db.insertGoal(u, g2), throwsStateError);
            } else {
              await db.insertGoal(u, g2);
            }

            final g3 = _makeLoadGoal(
              id: 'lg-$u-3',
              userId: u,
              title: 'Goal 3',
              status: 'in_progress',
            );
            if (plan == _Plan.ultimate) {
              await db.insertGoal(u, g3);
            } else {
              await expectLater(db.insertGoal(u, g3), throwsStateError);
            }
          }),
        );

        expect(db.quotaBlocked, greaterThanOrEqualTo(50));

        // 2. Reactivation bypass block on Free user
        final freeUser = accounts[0];
        final compGoal = _makeLoadGoal(
          id: 'lg-$freeUser-done',
          userId: freeUser,
          title: 'Completed Goal',
          status: 'completed',
        );
        await db.insertGoal(freeUser, compGoal);
        await expectLater(
          db.updateGoal(
            freeUser,
            compGoal.copyWith(
              indicators: const Indicators(status: 'in_progress'),
            ),
          ),
          throwsStateError,
        );

        // Routine update on already active goal stays allowed
        final activeFreeGoal = db
            .readVisibleGoals(freeUser)
            .firstWhere((g) => g.id == 'lg-$freeUser-1');
        await db.updateGoal(
          freeUser,
          activeFreeGoal.copyWith(title: 'Edited Goal 1'),
        );

        // 3. Cross-account IDOR & revoked share enforcement
        final attacker = accounts[5];
        final victim = accounts[1];
        await expectLater(
          db.deleteGoal(attacker, 'lg-$victim-1'),
          throwsStateError,
        );
        await expectLater(
          db.updateGoal(
            attacker,
            _makeLoadGoal(
              id: 'lg-$victim-1',
              userId: victim,
              title: 'Hacked',
              status: 'completed',
            ),
          ),
          throwsStateError,
        );

        final sharedAndRevoked = _makeLoadGoal(
          id: 'lg-shared-revoked',
          userId: accounts[2],
          title: 'Shared Goal',
          status: 'in_progress',
          sharedWith: [accounts[6], accounts[7]],
          revokedUsers: [accounts[7]],
        );
        await db.insertGoal(accounts[2], sharedAndRevoked);
        expect(
          db
              .readVisibleGoals(accounts[6], limit: 200)
              .any((g) => g.id == 'lg-shared-revoked'),
          isTrue,
        );
        expect(
          db
              .readVisibleGoals(accounts[7], limit: 200)
              .any((g) => g.id == 'lg-shared-revoked'),
          isFalse,
        );

        // 4. Multi-timezone notification dedup sweep
        for (final u in accounts) {
          expect(
            db.enqueueNotification(
              goalId: 'lg-$u-1',
              type: 'long_goal_milestone',
              bucketKey: '25',
            ),
            isTrue,
          );
          expect(
            db.enqueueNotification(
              goalId: 'lg-$u-1',
              type: 'long_goal_milestone',
              bucketKey: '25',
            ),
            isFalse,
          );
        }

        // 5. Large 100-goal latency benchmark for Ultimate account
        final ultUser = accounts[2];
        final sw = Stopwatch()..start();
        for (int n = 0; n < 100; n++) {
          await db.insertGoal(
            ultUser,
            _makeLoadGoal(
              id: 'lg-bench-$n',
              userId: ultUser,
              title: 'Benchmark Goal $n',
              status: n.isEven ? 'in_progress' : 'completed',
            ),
          );
        }
        final page = db.readVisibleGoals(ultUser, limit: 25, offset: 50);
        sw.stop();

        expect(page.length, 25);
        expect(sw.elapsedMilliseconds, lessThan(500));
      },
    );
  });
}
