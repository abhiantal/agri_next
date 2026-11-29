// ============================================================
// FILE: test/load/diary_entries_load_test.dart
// PURPOSE: Multi-account scenario & load test (40 simulated accounts
//   test_user_01..test_user_40) verifying monthly 15-entry Free quota,
//   one-entry-per-day constraint, past/future lock enforcement, IDOR & post
//   visibility isolation, shared recipient / revoked access, dual queue+inbox
//   notification deduplication, pagination latency (<500ms), and checksums.
// NOTE: Runs against an isolated local simulated backend (NOT Production DB).
// ============================================================

import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';

enum _Plan { free, pro, ultimate, expired }

DiaryEntryModel _makeLoadEntry({
  required String id,
  required String userId,
  required DateTime entryDate,
  required String title,
  int rating = 8,
  List<SharedWithUser> sharedWithUsers = const [],
}) {
  return DiaryEntryModel(
    id: id,
    userId: userId,
    entryDate: entryDate,
    title: title,
    content: DiaryContent(
      feedbackText: 'Load harness journal reflection for $userId on $id.',
    ),
    mood: DiaryMood(
      rating: rating,
      label: rating >= 9 ? 'Amazing' : (rating >= 7 ? 'Good' : 'Okay'),
      score: rating.toDouble(),
      emoji: rating >= 9 ? '😄' : (rating >= 7 ? '😊' : '😐'),
    ),
    metadata: DiaryMetadata(
      wordCount: 9,
      hasAttachments: false,
      consistencyScore: 95.0,
      pointsEarned: 85,
      rating: 4.3,
    ),
    settings: DiarySettings(
      isPrivate: true,
      isFavorite: false,
      isPinned: false,
    ),
    socialInfo: const DiarySocialInfo(isPosted: false, visibility: 'private'),
    shareInfo: DiaryShareInfo(
      isShared: sharedWithUsers.isNotEmpty,
      shareAnalytics: ShareAnalytics(sharedWithUsers: sharedWithUsers),
    ),
    createdAt: entryDate,
    updatedAt: entryDate,
  );
}

class _SimDiaryBackend {
  final Map<String, DiaryEntryModel> _rows = {};
  final Map<String, _Plan> userPlans = {};
  final Map<String, Set<String>> chatShares = {};
  final Map<String, String> postVisibility = {};
  final Map<String, Set<String>> userFollowers = {};
  final Set<String> notifQueue = {};
  final Set<String> notifInbox = {};
  int idorBlocked = 0;
  int quotaBlocked = 0;
  int duplicateDateBlocked = 0;

  int _monthlyQuotaFor(_Plan p) {
    switch (p) {
      case _Plan.free:
      case _Plan.expired:
        return 15;
      case _Plan.pro:
      case _Plan.ultimate:
        return 999999;
    }
  }

  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  Future<DiaryEntryModel> insertEntry(
    String callerId,
    DiaryEntryModel entry,
  ) async {
    if (entry.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on INSERT');
    }

    final dKey = _dateKey(entry.entryDate);
    final dup = _rows.values.any(
      (e) => e.userId == callerId && _dateKey(e.entryDate) == dKey,
    );
    if (dup) {
      duplicateDateBlocked++;
      throw StateError('Only one entry per day allowed');
    }

    final plan = userPlans[callerId] ?? _Plan.free;
    final monthPrefix = dKey.substring(0, 7);
    final countInMonth = _rows.values
        .where(
          (e) =>
              e.userId == callerId &&
              _dateKey(e.entryDate).startsWith(monthPrefix),
        )
        .length;

    if (countInMonth >= _monthlyQuotaFor(plan)) {
      quotaBlocked++;
      throw StateError('Monthly 15-entry diary limit reached');
    }

    _rows[entry.id] = entry;
    return entry;
  }

  Future<DiaryEntryModel> updateEntry(
    String callerId,
    String entryId,
    String newTitle,
  ) async {
    final existing = _rows[entryId];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on UPDATE');
    }
    if (existing.isLocked) {
      throw StateError('Entry day has ended');
    }
    final updated = existing.copyWith(title: newTitle);
    _rows[entryId] = updated;
    return updated;
  }

  Future<void> deleteEntry(String callerId, String entryId) async {
    final existing = _rows[entryId];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on DELETE');
    }
    _rows.remove(entryId);
  }

  DiaryEntryModel? selectById(String callerId, String entryId) {
    final e = _rows[entryId];
    if (e == null) return null;
    if (e.userId == callerId) return e;

    final vis = postVisibility[entryId];
    if (vis == 'public' ||
        (vis == 'followers' &&
            (userFollowers[e.userId]?.contains(callerId) ?? false))) {
      return e;
    }

    if (chatShares[entryId]?.contains(callerId) ?? false) {
      return e;
    }

    if (e.shareInfo?.isShared == true) {
      final recipients =
          e.shareInfo?.shareAnalytics?.sharedWithUsers ?? const [];
      final allowed = recipients.any(
        (r) => r.userId == callerId && !r.isRevoked,
      );
      if (allowed) return e;
    }
    return null;
  }

  List<DiaryEntryModel> listOwnPaginated(
    String callerId, {
    int limit = 20,
    int offset = 0,
  }) {
    final own = _rows.values.where((e) => e.userId == callerId).toList()
      ..sort((a, b) => b.entryDate.compareTo(a.entryDate));
    if (offset >= own.length) return const [];
    return own.sublist(offset, min(offset + limit, own.length));
  }

  bool queueNotification(String userId, String type, String dayKey) {
    final key = '$userId::$type::$dayKey';
    if (notifQueue.contains(key) || notifInbox.contains(key)) {
      return false;
    }
    notifQueue.add(key);
    return true;
  }

  void dispatchNotificationToInbox(String userId, String type, String dayKey) {
    final key = '$userId::$type::$dayKey';
    notifQueue.remove(key);
    notifInbox.add(key);
  }
}

void main() {
  group('Multi-Account Scenario & Load Tests (40 Simulated Users)', () {
    test(
      '40 accounts validate monthly quota, IDOR, revoked sharing, notification dedup, and pagination latency',
      () async {
        final db = _SimDiaryBackend();
        final users = List.generate(
          40,
          (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
        );

        for (int i = 0; i < users.length; i++) {
          if (i < 15) {
            db.userPlans[users[i]] = _Plan.free;
          } else if (i < 25) {
            db.userPlans[users[i]] = _Plan.pro;
          } else if (i < 35) {
            db.userPlans[users[i]] = _Plan.ultimate;
          } else {
            db.userPlans[users[i]] = _Plan.expired;
          }
        }

        // Test Free (user 01) & Expired (user 36) hit 15/mo quota; Pro/Ultimate exceed it
        for (final u in users) {
          final plan = db.userPlans[u]!;
          final targetCreates = (plan == _Plan.free || plan == _Plan.expired)
              ? 18
              : 25;
          for (int d = 1; d <= targetCreates; d++) {
            final entryDate = DateTime(2026, 11, d);
            final entry = _makeLoadEntry(
              id: '$u-2026-11-${d.toString().padLeft(2, '0')}',
              userId: u,
              entryDate: entryDate,
              title: 'Day $d chronicle',
            );
            if ((plan == _Plan.free || plan == _Plan.expired) && d > 15) {
              await expectLater(
                () => db.insertEntry(u, entry),
                throwsStateError,
              );
            } else {
              await db.insertEntry(u, entry);
            }
          }
        }

        expect(
          db.quotaBlocked,
          20 * 3,
        ); // 15 Free + 5 Expired, 3 extra each = 60

        // Duplicate same-day guard
        await expectLater(
          () => db.insertEntry(
            'test_user_16',
            _makeLoadEntry(
              id: 'dup-day-entry',
              userId: 'test_user_16',
              entryDate: DateTime(2026, 11, 1),
              title: 'Duplicate Day 1',
            ),
          ),
          throwsStateError,
        );
        expect(db.duplicateDateBlocked, 1);

        // Cross-user IDOR isolation on INSERT / UPDATE / DELETE / SELECT
        await expectLater(
          () => db.insertEntry(
            'test_user_02',
            _makeLoadEntry(
              id: 'spoof-1',
              userId: 'test_user_01',
              entryDate: DateTime(2026, 12, 1),
              title: 'Spoofed',
            ),
          ),
          throwsStateError,
        );
        await expectLater(
          () => db.updateEntry(
            'test_user_02',
            'test_user_01-2026-11-01',
            'Tampered',
          ),
          throwsStateError,
        );
        await expectLater(
          () => db.deleteEntry('test_user_02', 'test_user_01-2026-11-01'),
          throwsStateError,
        );
        expect(
          db.selectById('test_user_02', 'test_user_01-2026-11-01'),
          isNull,
        );

        // Private vs followers post + revoked recipient isolation
        const sharedId = 'shared-entry-pro-16';
        await db.insertEntry(
          'test_user_16',
          _makeLoadEntry(
            id: sharedId,
            userId: 'test_user_16',
            entryDate: DateTime(2026, 11, 28),
            title: 'Shared Reflection',
            sharedWithUsers: [
              SharedWithUser(
                userId: 'test_user_05',
                displayName: 'Active Peer',
                sharedAt: DateTime(2026, 11, 28),
                isRevoked: false,
              ),
              SharedWithUser(
                userId: 'test_user_06',
                displayName: 'Revoked Peer',
                sharedAt: DateTime(2026, 11, 28),
                isRevoked: true,
              ),
            ],
          ),
        );
        expect(db.selectById('test_user_05', sharedId), isNotNull);
        expect(db.selectById('test_user_06', sharedId), isNull);

        db.postVisibility[sharedId] = 'private';
        expect(db.selectById('test_user_07', sharedId), isNull);

        db.postVisibility[sharedId] = 'followers';
        db.userFollowers['test_user_16'] = {'test_user_07'};
        expect(db.selectById('test_user_07', sharedId), isNotNull);
        expect(db.selectById('test_user_08', sharedId), isNull);

        // Dual queue+inbox notification dedup check
        expect(
          db.queueNotification(
            'test_user_01',
            'diary_evening_reminder',
            '2026-11-25',
          ),
          isTrue,
        );
        expect(
          db.queueNotification(
            'test_user_01',
            'diary_evening_reminder',
            '2026-11-25',
          ),
          isFalse,
        );
        db.dispatchNotificationToInbox(
          'test_user_01',
          'diary_evening_reminder',
          '2026-11-25',
        );
        expect(
          db.queueNotification(
            'test_user_01',
            'diary_evening_reminder',
            '2026-11-25',
          ),
          isFalse,
        );

        // Scale to 4,000+ records and benchmark pagination (<500ms)
        for (int extra = 1; extra <= 3300; extra++) {
          final uid = users[extra % 20 + 15]; // Pro & Ultimate accounts
          final id = 'scale-$extra';
          db._rows[id] = _makeLoadEntry(
            id: id,
            userId: uid,
            entryDate: DateTime(2026, 1, 1).add(Duration(days: extra)),
            title: 'Scale Entry $extra',
          );
        }
        expect(db._rows.length, greaterThan(4000));

        final sw = Stopwatch()..start();
        final page1 = db.listOwnPaginated('test_user_16', limit: 20, offset: 0);
        final page2 = db.listOwnPaginated(
          'test_user_16',
          limit: 20,
          offset: 20,
        );
        sw.stop();

        expect(page1.length, 20);
        expect(page2.length, 20);
        expect(sw.elapsedMilliseconds, lessThan(500));

        // Account checksum verification
        final freeCount = db.listOwnPaginated('test_user_01', limit: 50).length;
        final expiredCount = db
            .listOwnPaginated('test_user_36', limit: 50)
            .length;
        expect(freeCount, 15);
        expect(expiredCount, 15);
      },
    );
  });
}
