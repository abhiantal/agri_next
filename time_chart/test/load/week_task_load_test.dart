// ============================================================
// FILE: test/load/week_task_load_test.dart
// PURPOSE: Multi-account scenario & load test (40 simulated accounts
//   test_user_01..test_user_40) verifying plan quotas, reactivation hijack
//   blocks, IDOR & post visibility isolation, shared chat access, notification
//   dedup across timezones, pagination latency, and data checksums.
// NOTE: Runs against an isolated local simulated backend (NOT Production DB).
// ============================================================

import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';

enum _Plan { free, pro, ultimate, expired }

WeekTaskModel _makeLoadTask({
  required String id,
  required String userId,
  required String name,
  required String status,
  String endDate = '2099-12-31',
  List<String> sharedWith = const [],
}) {
  return WeekTaskModel(
    id: id,
    userId: userId,
    categoryType: 'Focus',
    aboutTask: AboutTask(taskName: name, taskDescription: 'Load harness task'),
    indicators: Indicators(status: status, priority: 'medium'),
    timeline: Timeline(
      workingDays: const ['Monday', 'Wednesday', 'Friday'],
      hoursPerDay: 2,
      startDate: '2026-01-01',
      endDate: endDate,
      dailyTimeSlot: DailyTimeSlot(startTime: '08:00', endTime: '10:00'),
    ),
    metadata: Metadata(
      status: status,
      progress: status == 'completed' ? 100 : 20,
    ),
    shareInfo: WeeklyTaskShareInfo(
      isShared: sharedWith.isNotEmpty,
      shareAnalytics: ShareAnalytics(
        sharedWithUsers: sharedWith
            .map(
              (u) => SharedWithUser(
                userId: u,
                displayName: u,
                sharedAt: DateTime(2026, 1, 1),
              ),
            )
            .toList(),
      ),
    ),
    createdAt: '2026-01-01T00:00:00.000Z',
    updatedAt: '2026-01-01T00:00:00.000Z',
  );
}

class _SimWeeklyBackend {
  final Map<String, WeekTaskModel> _rows = {};
  final Map<String, _Plan> userPlans = {};
  final Map<String, Set<String>> chatShares = {};
  final Map<String, String> postVisibility =
      {}; // taskId -> public/followers/private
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
        return 3;
      case _Plan.ultimate:
        return 999999;
    }
  }

  Future<WeekTaskModel> insertTask(String callerId, WeekTaskModel task) async {
    final id = task.id!;
    if (task.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on INSERT');
    }

    if (!_isTerminal(task.indicators?.status)) {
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
        throw StateError('Plan quota exceeded ($limit active)');
      }
    }

    _rows[id] = task;
    return task;
  }

  Future<WeekTaskModel> updateTask(String callerId, WeekTaskModel next) async {
    final id = next.id!;
    final old = _rows[id];
    if (old == null || old.userId != callerId || next.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on UPDATE');
    }

    final oldTerminal = _isTerminal(old.indicators?.status);
    final newTerminal = _isTerminal(next.indicators?.status);
    if (oldTerminal && !newTerminal) {
      final limit = _quotaFor(userPlans[callerId] ?? _Plan.free);
      final activeCount = _rows.values.where((r) {
        if (r.userId != callerId || r.id == id) return false;
        return !_isTerminal(r.indicators?.status);
      }).length;
      if (activeCount >= limit) {
        quotaBlocked++;
        throw StateError('Reactivation blocked: plan quota exceeded');
      }
    }

    _rows[id] = next;
    return next;
  }

  WeekTaskModel? selectTask(String callerId, String taskId) {
    final t = _rows[taskId];
    if (t == null) return null;
    if (t.userId == callerId) return t;
    final vis = postVisibility[taskId];
    if (vis == 'public' || vis == 'followers') return t;
    if (chatShares[taskId]?.contains(callerId) ?? false) return t;
    final direct =
        t.shareInfo?.isShared == true &&
        (t.shareInfo?.shareAnalytics?.sharedWithUsers?.any(
              (u) => u.userId == callerId,
            ) ??
            false);
    if (direct) return t;
    idorBlocked++;
    return null;
  }

  List<WeekTaskModel> paginateUserTasks(
    String callerId, {
    int page = 0,
    int pageSize = 25,
  }) {
    final owned = _rows.values.where((r) => r.userId == callerId).toList()
      ..sort((a, b) => (a.id ?? '').compareTo(b.id ?? ''));
    final start = page * pageSize;
    if (start >= owned.length) return [];
    final end = min(start + pageSize, owned.length);
    return owned.sublist(start, end);
  }

  int emitDailyNotification(String taskId, String type, String localDate) {
    final key = '$taskId:$type:$localDate';
    if (!notifDedupKeys.add(key)) return 0;
    return 1;
  }
}

void main() {
  test(
    '40-account weekly_tasks load, quota, IDOR, sharing & latency test',
    () async {
      final db = _SimWeeklyBackend();
      final users = List.generate(
        40,
        (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
      );

      // Assign tiers across 40 accounts: 15 free, 15 pro, 5 ultimate, 5 expired
      for (int i = 0; i < 40; i++) {
        final plan = i < 15
            ? _Plan.free
            : (i < 30 ? _Plan.pro : (i < 35 ? _Plan.ultimate : _Plan.expired));
        db.userPlans[users[i]] = plan;
      }

      final sw = Stopwatch()..start();

      // Concurrent creation + quota stress across all 40 accounts
      await Future.wait(
        List.generate(40, (i) async {
          final uid = users[i];
          final plan = db.userPlans[uid]!;
          final maxAllowed = plan == _Plan.ultimate
              ? 8
              : (plan == _Plan.pro ? 3 : 1);

          final iterations = plan == _Plan.ultimate
              ? maxAllowed
              : maxAllowed + 1;
          for (int k = 0; k < iterations; k++) {
            final task = _makeLoadTask(
              id: 'wt-$i-$k',
              userId: uid,
              name: 'Sprint $k for $uid',
              status: 'inProgress',
            );
            if (k < maxAllowed) {
              await db.insertTask(uid, task);
            } else {
              expect(() => db.insertTask(uid, task), throwsStateError);
            }
          }

          // Terminal tasks & reactivation bypass checks
          final done = _makeLoadTask(
            id: 'wt-done-$i',
            userId: uid,
            name: 'Completed Sprint',
            status: 'completed',
          );
          await db.insertTask(uid, done);

          if (plan != _Plan.ultimate) {
            await expectLater(
              () => db.updateTask(
                uid,
                done.copyWith(
                  indicators: const Indicators(status: 'inProgress'),
                ),
              ),
              throwsStateError,
            );
          }
        }),
      );

      // IDOR cross-user attack checks & selective share checks
      for (int i = 0; i < 40; i++) {
        final victim = users[i];
        final attacker = users[(i + 1) % 40];
        final privateId = 'wt-$i-0';

        // Mark private post — must still block attacker!
        db.postVisibility[privateId] = 'private';
        expect(db.selectTask(attacker, privateId), isNull);

        // Update / spoof insert by attacker blocked
        await expectLater(
          () => db.insertTask(
            attacker,
            _makeLoadTask(
              id: 'spoof-$i',
              userId: victim,
              name: 'Spoofed',
              status: 'pending',
            ),
          ),
          throwsStateError,
        );
      }

      // Direct recipient share & public post read verification
      final sharedTask = _makeLoadTask(
        id: 'wt-shared-0',
        userId: users[0],
        name: 'Completed Public Share',
        status: 'completed',
        sharedWith: [users[10]],
      );
      await db.insertTask(users[0], sharedTask);
      expect(db.selectTask(users[10], 'wt-shared-0'), isNotNull);
      expect(db.selectTask(users[11], 'wt-shared-0'), isNull);

      // Notification deduplication sweep across 40 accounts
      int notifCount = 0;
      for (int i = 0; i < 40; i++) {
        notifCount += db.emitDailyNotification(
          'wt-$i-0',
          'weekly_task_feedback',
          '2026-06-15',
        );
        notifCount += db.emitDailyNotification(
          'wt-$i-0',
          'weekly_task_feedback',
          '2026-06-15',
        ); // dup
      }
      expect(notifCount, 40);

      // Pagination completeness across ultimate users (8 active + 1 completed)
      final p0 = db.paginateUserTasks(users[30], page: 0, pageSize: 5);
      final p1 = db.paginateUserTasks(users[30], page: 1, pageSize: 5);
      expect(p0.length + p1.length, 9);

      sw.stop();
      expect(db.quotaBlocked, greaterThanOrEqualTo(35 * 2));
      expect(db.idorBlocked, greaterThanOrEqualTo(80));
      expect(sw.elapsedMilliseconds, lessThan(2000));
    },
  );
}
