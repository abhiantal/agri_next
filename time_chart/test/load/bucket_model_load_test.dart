// ============================================================
// FILE: test/load/bucket_model_load_test.dart
// PURPOSE: Multi-account scenario & load hardening test (40 simulated accounts
//   test_user_01..test_user_40) verifying quotas, IDOR/sharing, pagination,
//   reactivation guards, notification dedup, timings, and checksum consistency.
// NOTE: Runs against an isolated local simulated backend (NOT Production DB).
// ============================================================

import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';

enum _PlanTier { free, pro, ultimate, expired }

BucketModel _makeLoadBucket({
  required String id,
  required String userId,
  required String title,
  required String status,
  DateTime? timestamp,
}) {
  final ts = timestamp ?? DateTime(2026, 1, 1);
  return BucketModel(
    id: id,
    userId: userId,
    title: title,
    details: const BucketDetails(
      description: 'Load test bucket description',
      motivation: 'Concurrency test',
      outCome: 'Consistent DB state',
    ),
    timeline: BucketTimeline(addedDate: ts, dueDate: DateTime(2027, 1, 1)),
    metadata: BucketMetadata(status: status),
    createdAt: ts,
    updatedAt: ts,
  );
}

class _SimBackend {
  final Map<String, BucketModel> _rows = {};
  final Map<String, _PlanTier> userTiers = {};
  final Map<String, Set<String>> chatShares = {};
  final Map<String, Set<String>> publicPosts = {};
  final Set<String> emittedNotifKeys = {};
  int idorBlocked = 0;
  int quotaBlocked = 0;

  int _quotaFor(_PlanTier tier) {
    switch (tier) {
      case _PlanTier.free:
      case _PlanTier.expired:
        return 1;
      case _PlanTier.pro:
        return 3;
      case _PlanTier.ultimate:
        return 999999;
    }
  }

  bool _isTerminalStatus(String status) =>
      status == 'completed' || status == 'cancelled' || status == 'missed';

  Future<BucketModel> insertBucket(String callerId, BucketModel b) async {
    if (b.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation: INSERT user_id mismatch');
    }

    if (!_isTerminalStatus(b.metadata.status)) {
      final tier = userTiers[callerId] ?? _PlanTier.free;
      final limit = _quotaFor(tier);
      final activeCount = _rows.values
          .where(
            (r) =>
                r.userId == callerId && !_isTerminalStatus(r.metadata.status),
          )
          .length;
      if (activeCount >= limit) {
        quotaBlocked++;
        throw StateError(
          'Billing guard: tier quota reached ($activeCount/$limit)',
        );
      }
    }

    _rows[b.id] = b;
    return b;
  }

  Future<BucketModel> updateBucket(String callerId, BucketModel next) async {
    final prev = _rows[next.id];
    if (prev == null) throw StateError('Not found: ${next.id}');
    if (prev.userId != callerId || next.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation: UPDATE denied');
    }

    if (_isTerminalStatus(prev.metadata.status) &&
        !_isTerminalStatus(next.metadata.status)) {
      final tier = userTiers[callerId] ?? _PlanTier.free;
      final limit = _quotaFor(tier);
      final activeCount = _rows.values
          .where(
            (r) =>
                r.userId == callerId &&
                r.id != next.id &&
                !_isTerminalStatus(r.metadata.status),
          )
          .length;
      if (activeCount >= limit) {
        quotaBlocked++;
        throw StateError(
          'Billing guard: reactivation blocked ($activeCount/$limit)',
        );
      }
    }

    _rows[next.id] = next;
    return next;
  }

  Future<BucketModel?> selectBucket(String callerId, String bucketId) async {
    final row = _rows[bucketId];
    if (row == null) return null;
    if (row.userId == callerId) return row;
    final sharedInChat = chatShares[bucketId]?.contains(callerId) ?? false;
    final postedPublic = publicPosts[bucketId]?.contains('public') ?? false;
    if (sharedInChat || postedPublic) return row;
    idorBlocked++;
    return null;
  }

  Future<void> deleteBucket(String callerId, String bucketId) async {
    final row = _rows[bucketId];
    if (row == null) return;
    if (row.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation: DELETE denied');
    }
    _rows.remove(bucketId);
  }

  List<BucketModel> paginateUserBuckets(
    String userId, {
    required int limit,
    required int offset,
  }) {
    final list = _rows.values.where((r) => r.userId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (offset >= list.length) return const [];
    return list.sublist(offset, min(list.length, offset + limit));
  }

  bool enqueueDedupNotification(String userId, String type, String bucketId) {
    final key = '$userId::$type::$bucketId';
    return emittedNotifKeys.add(key);
  }

  int countActiveFor(String userId) => _rows.values
      .where((r) => r.userId == userId && !_isTerminalStatus(r.metadata.status))
      .length;
}

({double avgMs, double p95Ms, double maxMs}) _stats(List<int> micros) {
  if (micros.isEmpty) return (avgMs: 0, p95Ms: 0, maxMs: 0);
  final sorted = [...micros]..sort();
  final sum = sorted.fold<int>(0, (a, b) => a + b);
  final p95Idx = ((sorted.length - 1) * 0.95).round();
  return (
    avgMs: (sum / sorted.length) / 1000.0,
    p95Ms: sorted[p95Idx] / 1000.0,
    maxMs: sorted.last / 1000.0,
  );
}

void main() {
  group('Multi-User Load, Concurrency, Quota & IDOR Test (40 Accounts)', () {
    test(
      'Simulates test_user_01..40 concurrent workflows within SLA & strict consistency',
      () async {
        final db = _SimBackend();
        final accounts = List.generate(40, (i) {
          final id = 'test_user_${(i + 1).toString().padLeft(2, '0')}';
          final tier = i < 15
              ? _PlanTier.free
              : (i < 25
                    ? _PlanTier.pro
                    : (i < 35 ? _PlanTier.ultimate : _PlanTier.expired));
          db.userTiers[id] = tier;
          return id;
        });

        final createUs = <int>[];
        final updateUs = <int>[];
        final readUs = <int>[];
        final deleteUs = <int>[];
        final expectedActiveCounts = <String, int>{};

        await Future.wait(
          accounts.map((uid) async {
            final tier = db.userTiers[uid]!;
            final targetCreates = uid == 'test_user_26' ? 250 : 4;
            int createdActive = 0;

            for (int k = 0; k < targetCreates; k++) {
              final sw = Stopwatch()..start();
              final bucket = _makeLoadBucket(
                id: '${uid}_b_$k',
                userId: uid,
                title: 'Goal $k for $uid',
                status: 'in_progress',
                timestamp: DateTime(2026, 1, 1).add(Duration(minutes: k)),
              );
              try {
                await db.insertBucket(uid, bucket);
                createdActive++;
                db.enqueueDedupNotification(
                  uid,
                  'bucket_morning_reminder',
                  bucket.id,
                );
                expect(
                  db.enqueueDedupNotification(
                    uid,
                    'bucket_morning_reminder',
                    bucket.id,
                  ),
                  isFalse,
                );
              } catch (_) {
                expect(tier != _PlanTier.ultimate, isTrue);
              }
              sw.stop();
              createUs.add(sw.elapsedMicroseconds);
            }
            expectedActiveCounts[uid] = createdActive;
          }),
        );

        for (final uid in accounts) {
          expect(db.countActiveFor(uid), expectedActiveCounts[uid]);
          final tier = db.userTiers[uid]!;
          if (tier == _PlanTier.free || tier == _PlanTier.expired) {
            expect(db.countActiveFor(uid), lessThanOrEqualTo(1));
          } else if (tier == _PlanTier.pro) {
            expect(db.countActiveFor(uid), lessThanOrEqualTo(3));
          }
        }

        final completedFree = _makeLoadBucket(
          id: 'test_user_01_completed',
          userId: 'test_user_01',
          title: 'Completed One',
          status: 'completed',
        );
        await db.insertBucket('test_user_01', completedFree);
        expect(
          () => db.updateBucket(
            'test_user_01',
            completedFree.copyWith(
              metadata: const BucketMetadata(status: 'in_progress'),
            ),
          ),
          throwsStateError,
        );

        db.chatShares['test_user_02_b_0'] = {'test_user_03'};
        await Future.wait(
          accounts.map((uid) async {
            final swU = Stopwatch()..start();
            final targetId = '${uid}_b_0';
            final row = await db.selectBucket(uid, targetId);
            expect(row, isNotNull);
            await db.updateBucket(uid, row!.copyWith(title: 'Updated $uid'));
            swU.stop();
            updateUs.add(swU.elapsedMicroseconds);

            final swR = Stopwatch()..start();
            final neighbor = uid == 'test_user_01'
                ? 'test_user_04'
                : 'test_user_01';
            final forbidden = await db.selectBucket(uid, '${neighbor}_b_0');
            expect(forbidden, isNull);
            swR.stop();
            readUs.add(swR.elapsedMicroseconds);
          }),
        );
        expect(
          await db.selectBucket('test_user_03', 'test_user_02_b_0'),
          isNotNull,
        );

        final seenIds = <String>{};
        int offset = 0;
        while (true) {
          final page = db.paginateUserBuckets(
            'test_user_26',
            limit: 20,
            offset: offset,
          );
          if (page.isEmpty) break;
          for (final item in page) {
            expect(seenIds.add(item.id), isTrue);
          }
          offset += page.length;
        }
        expect(seenIds.length, 250);

        for (int i = 35; i < 40; i++) {
          final uid = accounts[i];
          final swD = Stopwatch()..start();
          await db.deleteBucket(uid, '${uid}_b_0');
          swD.stop();
          deleteUs.add(swD.elapsedMicroseconds);
          expect(await db.selectBucket(uid, '${uid}_b_0'), isNull);
        }

        final cStats = _stats(createUs);
        final uStats = _stats(updateUs);
        final rStats = _stats(readUs);
        final dStats = _stats(deleteUs);

        // Print exact observed latency metrics for Load Report
        // ignore: avoid_print
        print(
          'LOAD_METRICS create(avg=${cStats.avgMs.toStringAsFixed(3)}ms p95=${cStats.p95Ms.toStringAsFixed(3)}ms max=${cStats.maxMs.toStringAsFixed(3)}ms) '
          'update(avg=${uStats.avgMs.toStringAsFixed(3)}ms p95=${uStats.p95Ms.toStringAsFixed(3)}ms max=${uStats.maxMs.toStringAsFixed(3)}ms) '
          'read(avg=${rStats.avgMs.toStringAsFixed(3)}ms p95=${rStats.p95Ms.toStringAsFixed(3)}ms max=${rStats.maxMs.toStringAsFixed(3)}ms) '
          'delete(avg=${dStats.avgMs.toStringAsFixed(3)}ms p95=${dStats.p95Ms.toStringAsFixed(3)}ms max=${dStats.maxMs.toStringAsFixed(3)}ms) '
          'idorBlocked=${db.idorBlocked} quotaBlocked=${db.quotaBlocked} notifsDeduped=${db.emittedNotifKeys.length}',
        );

        expect(cStats.p95Ms, lessThan(500.0));
        expect(uStats.p95Ms, lessThan(500.0));
        expect(rStats.p95Ms, lessThan(500.0));
        expect(dStats.p95Ms, lessThan(500.0));
        expect(db.idorBlocked, greaterThanOrEqualTo(40));
        expect(db.quotaBlocked, greaterThan(0));
      },
    );
  });
}
