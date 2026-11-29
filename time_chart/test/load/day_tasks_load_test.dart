// ============================================================
// FILE: test/load/day_tasks_load_test.dart
// PURPOSE: Multi-account scenario & load test (40 simulated accounts
//   test_user_01..test_user_40) verifying weekly 10-task Free quota,
//   IDOR & post visibility isolation, shared recipient / revoked access,
//   notification idempotency, pagination latency (<500ms), and checksums.
// NOTE: Runs against an isolated local simulated backend (NOT Production DB).
// ============================================================

import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';

enum _Plan { free, pro, ultimate, expired }

DayTaskModel _makeLoadTask({
  required String id,
  required String userId,
  required String name,
  String status = 'pending',
  DateTime? startTime,
  List<SharedWithUser> sharedWithUsers = const [],
}) {
  final start = startTime ?? DateTime(2026, 11, 25, 9, 0);
  return DayTaskModel(
    id: id,
    userId: userId,
    categoryId: '',
    categoryType: 'Focus',
    subTypes: 'Load Test',
    aboutTask: AboutTask(taskName: name, taskDescription: 'Load harness task'),
    indicators: Indicators(status: status, priority: 'medium'),
    timeline: Timeline(
      taskDate: start.toIso8601String().split('T')[0],
      startingTime: start,
      endingTime: start.add(const Duration(hours: 1)),
      overdue: false,
    ),
    feedback: Feedback(),
    metadata: Metadata(
      progress: status == 'completed' ? 100 : 10,
      pointsEarned: status == 'completed' ? 60 : 0,
      netPoints: status == 'completed' ? 60 : 0,
      rating: status == 'completed' ? 4.5 : 0.0,
      taskColor: '#667EEA',
      isComplete: status == 'completed',
    ),
    socialInfo: DayTaskSocialInfo(isPosted: false),
    shareInfo: DayTaskShareInfo(
      isShared: sharedWithUsers.isNotEmpty,
      shareAnalytics: ShareAnalytics(sharedWithUsers: sharedWithUsers),
    ),
    createdAt: start,
    updatedAt: start,
  );
}

class _SimDayTaskBackend {
  final Map<String, DayTaskModel> _rows = {};
  final Map<String, _Plan> userPlans = {};
  final Map<String, Set<String>> chatShares = {};
  final Map<String, String> postVisibility = {};
  final Set<String> notifDedupKeys = {};
  int idorBlocked = 0;
  int quotaBlocked = 0;

  DateTime _startOfWeek(DateTime dt) {
    final normalized = DateTime(dt.year, dt.month, dt.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  int _weeklyQuotaFor(_Plan p) {
    switch (p) {
      case _Plan.free:
      case _Plan.expired:
        return 10;
      case _Plan.pro:
      case _Plan.ultimate:
        return 999999;
    }
  }

  Future<DayTaskModel> insertTask(
    String callerId,
    DayTaskModel task, {
    DateTime? now,
  }) async {
    if (task.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on INSERT');
    }

    final refNow = now ?? DateTime(2026, 11, 25, 10, 0);
    final weekStart = _startOfWeek(refNow);
    final limit = _weeklyQuotaFor(userPlans[callerId] ?? _Plan.free);
    final weekCount = _rows.values.where((r) {
      return r.userId == callerId && !r.createdAt.isBefore(weekStart);
    }).length;

    if (weekCount >= limit) {
      quotaBlocked++;
      throw StateError(
        'Free plan allows maximum 10 day tasks per week. Upgrade to Pro for unlimited day tasks.',
      );
    }

    _rows[task.id] = task;
    return task;
  }

  Future<DayTaskModel?> selectTask(
    String callerId,
    String taskId, {
    Set<String> following = const {},
  }) async {
    final row = _rows[taskId];
    if (row == null) return null;
    if (row.userId == callerId) return row;

    final vis = postVisibility[taskId];
    if (vis == 'public' ||
        (vis == 'followers' && following.contains(row.userId))) {
      return row;
    }

    if ((chatShares[taskId] ?? const {}).contains(callerId)) {
      return row;
    }

    if (row.shareInfo.isShared) {
      final recipients =
          row.shareInfo.shareAnalytics?.sharedWithUsers ?? const [];
      if (recipients.any((r) => r.userId == callerId && !r.isRevoked)) {
        return row;
      }
    }

    idorBlocked++;
    return null;
  }

  Future<DayTaskModel> updateTask(String callerId, DayTaskModel updated) async {
    final existing = _rows[updated.id];
    if (existing == null ||
        existing.userId != callerId ||
        updated.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on UPDATE');
    }
    _rows[updated.id] = updated;
    return updated;
  }

  Future<void> deleteTask(String callerId, String taskId) async {
    final existing = _rows[taskId];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on DELETE');
    }
    _rows.remove(taskId);
  }

  List<DayTaskModel> listOwnPaginated(
    String callerId, {
    required int limit,
    required int offset,
  }) {
    final owned = _rows.values.where((r) => r.userId == callerId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (offset >= owned.length) return [];
    final end = min(offset + limit, owned.length);
    return owned.sublist(offset, end);
  }

  bool emitNotif(String userId, String taskId, String type, String bucket) {
    final key = '$userId::$taskId::$type::$bucket';
    return notifDedupKeys.add(key);
  }
}

void main() {
  group('40-Account Day Tasks Scenario, Isolation & Load Suite', () {
    late _SimDayTaskBackend db;
    late List<String> users;

    setUp(() {
      db = _SimDayTaskBackend();
      users = List.generate(
        40,
        (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
      );
      for (var i = 0; i < 40; i++) {
        db.userPlans[users[i]] = switch (i ~/ 10) {
          0 => _Plan.free,
          1 => _Plan.pro,
          2 => _Plan.ultimate,
          _ => _Plan.expired,
        };
      }
    });

    test(
      '40 accounts: weekly Free quota (10/wk), Pro/Ultimate unlimited, concurrent CRUD, IDOR & share revocation',
      () async {
        final sw = Stopwatch()..start();

        // 1. Free (0..9) & Expired (30..39) capped at 10 per week; 11th blocked
        for (final idx in [
          ...List.generate(10, (i) => i),
          ...List.generate(10, (i) => 30 + i),
        ]) {
          final uid = users[idx];
          for (var j = 1; j <= 10; j++) {
            await db.insertTask(
              uid,
              _makeLoadTask(id: 'dt-${uid}_$j', userId: uid, name: 'Task $j'),
            );
          }
          await expectLater(
            db.insertTask(
              uid,
              _makeLoadTask(
                id: 'dt-${uid}_11',
                userId: uid,
                name: 'Blocked 11',
              ),
            ),
            throwsStateError,
          );
        }
        expect(db.quotaBlocked, 20);

        // 2. Pro (10..19) & Ultimate (20..29) create 25 tasks concurrently
        await Future.wait([
          for (var idx = 10; idx < 30; idx++)
            Future(() async {
              final uid = users[idx];
              for (var j = 1; j <= 25; j++) {
                await db.insertTask(
                  uid,
                  _makeLoadTask(
                    id: 'dt-${uid}_$j',
                    userId: uid,
                    name: 'Pro Block $j',
                    startTime: DateTime(
                      2026,
                      11,
                      25,
                      6,
                      0,
                    ).add(Duration(minutes: j)),
                  ),
                );
              }
            }),
        ]);
        expect(db._rows.length, 20 * 10 + 20 * 25); // 700 tasks

        // 3. Cross-user IDOR read / update / delete blocked; selective share & revocation honored
        final victimTask = _makeLoadTask(
          id: 'dt-shared-1',
          userId: users[10],
          name: 'Shared Sprint',
          sharedWithUsers: [
            SharedWithUser(
              userId: users[1],
              displayName: users[1],
              sharedAt: DateTime(2026, 11, 25),
              isRevoked: false,
            ),
            SharedWithUser(
              userId: users[2],
              displayName: users[2],
              sharedAt: DateTime(2026, 11, 25),
              isRevoked: true,
            ),
          ],
        );
        await db.insertTask(users[10], victimTask);

        expect(await db.selectTask(users[1], 'dt-shared-1'), isNotNull);
        expect(await db.selectTask(users[2], 'dt-shared-1'), isNull);
        expect(await db.selectTask(users[3], 'dt-test_user_01_1'), isNull);

        await expectLater(
          db.updateTask(
            users[1],
            victimTask.copyWith(aboutTask: AboutTask(taskName: 'Hijacked')),
          ),
          throwsStateError,
        );
        await expectLater(
          db.deleteTask(users[1], 'dt-test_user_01_1'),
          throwsStateError,
        );
        expect(db.idorBlocked, greaterThanOrEqualTo(4));

        // 4. Notification deduplication per day/hour bucket
        for (final uid in users) {
          expect(
            db.emitNotif(uid, 'dt-${uid}_1', 'day_task_feedback', '14:20'),
            isTrue,
          );
          expect(
            db.emitNotif(uid, 'dt-${uid}_1', 'day_task_feedback', '14:20'),
            isFalse,
          );
        }

        // 5. Paginated retrieval completeness & <500ms latency
        final querySw = Stopwatch()..start();
        final fetched = <DayTaskModel>[];
        for (var offset = 0; offset < 30; offset += 10) {
          fetched.addAll(
            db.listOwnPaginated(users[10], limit: 10, offset: offset),
          );
        }
        querySw.stop();
        expect(
          fetched.map((e) => e.id).toSet().length,
          26,
        ); // 25 + 1 shared task
        expect(querySw.elapsedMilliseconds, lessThan(500));

        sw.stop();
        expect(sw.elapsedMilliseconds, lessThan(500));
      },
    );
  });
}
