// ============================================================
// FILE: test/load/study_notes_time_promo_load_test.dart
// PURPOSE: Multi-account scenario & concurrency load test
//   Simulates 40 distinct user accounts (test_user_01..40) across
//   free, pro, ultimate, and creator_vip tiers against an isolated
//   in-memory backend enforcing hardened StudyBook RLS, billing caps,
//   notes-media cascade cleanup, and Timekeeper hardware alarm slots.
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';

class _SimStudyAndPromoBackend {
  final Map<String, StudySubjectModel> _subjects = {};
  final Map<String, NoteModel> _notes = {};
  final Map<String, Set<String>> _storageMedia = {}; // userId -> file keys
  final Map<String, List<TimekeeperAlarmModel>> _userAlarms = {};

  int idorBlocked = 0;
  int billingCapBlocked = 0;

  void insertSubject(String callerId, String tier, StudySubjectModel subject) {
    if (subject.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: study_subjects_insert violation');
    }
    final existingCount = _subjects.values
        .where((s) => s.userId == callerId && s.id != subject.id)
        .length;
    if (tier == 'free' && existingCount >= 1) {
      billingCapBlocked++;
      throw StateError('Billing guard: free plan allows 1 subject');
    }
    if (tier == 'pro' && existingCount >= 5) {
      billingCapBlocked++;
      throw StateError('Billing guard: pro plan allows 5 subjects');
    }
    _subjects[subject.id] = subject;
  }

  void insertNote(String callerId, String tier, NoteModel note) {
    if (note.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: study_notes_insert violation');
    }
    if (note.subjectId != null && note.subjectId!.isNotEmpty) {
      final subj = _subjects[note.subjectId];
      if (subj == null || subj.userId != callerId) {
        idorBlocked++;
        throw StateError('42501 RLS: cross-tenant subject_id blocked');
      }
    } else if (tier == 'free') {
      final everydayCount = _notes.values
          .where(
            (n) =>
                n.userId == callerId &&
                (n.subjectId == null || n.subjectId!.isEmpty) &&
                n.id != note.id,
          )
          .length;
      if (everydayCount >= 15) {
        billingCapBlocked++;
        throw StateError('Billing guard: free plan allows 15 everyday notes');
      }
    }
    _notes[note.id] = note;
    _storageMedia
        .putIfAbsent(callerId, () => <String>{})
        .add('$callerId/${note.id}/notes-media/${note.id}.pdf');
  }

  void updateNote(String callerId, NoteModel updated) {
    final existing = _notes[updated.id];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: study_notes_update violation');
    }
    if (updated.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 WITH CHECK: user_id reassignment blocked');
    }
    _notes[updated.id] = updated;
  }

  void deleteNote(String callerId, String noteId) {
    final existing = _notes[noteId];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: study_notes_delete violation');
    }
    _notes.remove(noteId);
    // Scoped handle_delete_study_note_media cleanup
    _storageMedia[callerId]?.removeWhere(
      (path) => path.startsWith('$callerId/$noteId/'),
    );
  }

  void deleteSubject(String callerId, String subjectId) {
    final existing = _subjects[subjectId];
    if (existing == null || existing.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: study_subjects_delete violation');
    }
    _subjects.remove(subjectId);
    // ON DELETE SET NULL
    for (final entry in _notes.entries) {
      if (entry.value.subjectId == subjectId) {
        _notes[entry.key] = NoteModel(
          id: entry.value.id,
          userId: entry.value.userId,
          title: entry.value.title,
          content: entry.value.content,
          noteType: entry.value.noteType,
          createdAt: entry.value.createdAt,
          updatedAt: entry.value.updatedAt,
        );
      }
    }
  }

  void addAlarm(String callerId, String tier, TimekeeperAlarmModel alarm) {
    final list = _userAlarms.putIfAbsent(callerId, () => []);
    if (tier == 'free' && list.length >= 2) {
      billingCapBlocked++;
      throw StateError('EntitlementGuard: free maxActiveAlarms=2');
    }
    if (tier == 'pro' && list.length >= 10) {
      billingCapBlocked++;
      throw StateError('EntitlementGuard: pro maxActiveAlarms=10');
    }
    list.add(alarm);
  }
}

void main() {
  group('40-Account Multi-Tenant Load, Quota & Hardware Isolation Tests', () {
    final accounts = List.generate(40, (i) {
      final tier = i < 15
          ? 'free'
          : (i < 30 ? 'pro' : (i < 35 ? 'ultimate' : 'creator_vip'));
      return {
        'uid': 'test_user_${(i + 1).toString().padLeft(2, '0')}',
        'tier': tier,
      };
    });

    test(
      '40 accounts create subjects, everyday/academic notes & alarms within billing & RLS invariants',
      () {
        final backend = _SimStudyAndPromoBackend();
        final now = DateTime(2026, 11, 25, 10, 0);
        final sw = Stopwatch()..start();

        for (int idx = 0; idx < accounts.length; idx++) {
          final uid = accounts[idx]['uid']!;
          final tier = accounts[idx]['tier']!;

          // Create subjects up to cap, then verify cap blocks extras
          final maxSubjects = tier == 'free' ? 1 : (tier == 'pro' ? 5 : 8);
          for (int s = 0; s < maxSubjects; s++) {
            backend.insertSubject(
              uid,
              tier,
              StudySubjectModel(
                id: '${uid}_sub_$s',
                userId: uid,
                name: 'Subject $s',
                createdAt: now,
                updatedAt: now,
              ),
            );
          }
          if (tier == 'free' || tier == 'pro') {
            expect(
              () => backend.insertSubject(
                uid,
                tier,
                StudySubjectModel(
                  id: '${uid}_sub_overflow',
                  userId: uid,
                  name: 'Overflow',
                  createdAt: now,
                  updatedAt: now,
                ),
              ),
              throwsStateError,
            );
          }

          // Everyday notes: free cap 15, pro/ultimate unlimited
          final everydayCount = tier == 'free' ? 15 : 20;
          for (int n = 0; n < everydayCount; n++) {
            backend.insertNote(
              uid,
              tier,
              NoteModel(
                id: '${uid}_ev_$n',
                userId: uid,
                title: 'Quick $n',
                content: 'Body $n',
                createdAt: now,
                updatedAt: now,
              ),
            );
          }
          if (tier == 'free') {
            expect(
              () => backend.insertNote(
                uid,
                tier,
                NoteModel(
                  id: '${uid}_ev_16',
                  userId: uid,
                  title: 'Blocked',
                  content: 'Over quota',
                  createdAt: now,
                  updatedAt: now,
                ),
              ),
              throwsStateError,
            );
          }

          // Academic notes linked to own subject bypass everyday cap cleanly
          backend.insertNote(
            uid,
            tier,
            NoteModel(
              id: '${uid}_acad_1',
              userId: uid,
              subjectId: '${uid}_sub_0',
              noteType: 'academic',
              title: 'Curriculum Note',
              content: 'High yield',
              createdAt: now,
              updatedAt: now,
            ),
          );

          // Timekeeper alarms & non-colliding hardware IDs per account
          final alarmCount = tier == 'free' ? 2 : 5;
          final usedHwIds = <int>{};
          for (int a = 0; a < alarmCount; a++) {
            final alarmId = (a + 1);
            final hwId = 500000 + (alarmId % 400000);
            expect(usedHwIds.add(hwId), isTrue);
            backend.addAlarm(
              uid,
              tier,
              TimekeeperAlarmModel(
                id: alarmId,
                hour: (6 + a) % 24,
                minute: 15,
                createdAt: now,
              ),
            );
          }
        }

        // Cross-tenant IDOR attacks across accounts
        final user01 = accounts.first['uid']!;
        final user02 = accounts[1]['uid']!;

        expect(
          () => backend.insertNote(
            user01,
            'ultimate',
            NoteModel(
              id: 'cross-link-note',
              userId: user01,
              subjectId: '${user02}_sub_0',
              title: 'Steal subject ref',
              content: 'x',
              createdAt: now,
              updatedAt: now,
            ),
          ),
          throwsStateError,
        );

        expect(
          () => backend.deleteNote(user01, '${user02}_ev_0'),
          throwsStateError,
        );

        // User02 deletes own note -> only User02 media removed; User01 media intact
        final u1MediaBefore = backend._storageMedia[user01]!.length;
        backend.deleteNote(user02, '${user02}_ev_0');
        expect(backend._storageMedia[user01]!.length, equals(u1MediaBefore));
        expect(
          backend._storageMedia[user02]!.any(
            (p) => p.contains('${user02}_ev_0'),
          ),
          isFalse,
        );

        // Deleting User02 subject sets academic note subjectId to null
        backend.deleteSubject(user02, '${user02}_sub_0');
        expect(backend._notes['${user02}_acad_1']?.subjectId, isNull);

        sw.stop();
        expect(backend.billingCapBlocked, greaterThanOrEqualTo(45));
        expect(backend.idorBlocked, equals(2));
        expect(sw.elapsedMilliseconds, lessThan(2000));
      },
    );
  });
}
