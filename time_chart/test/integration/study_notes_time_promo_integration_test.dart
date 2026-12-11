// ============================================================
// FILE: test/integration/study_notes_time_promo_integration_test.dart
// PURPOSE: Isolated offline integration tests for Study Notes, StudyBook,
//   Pomodoro, and Timekeeper repositories, bridges, and providers using mocks
//   (ZERO live Supabase or PowerSync DB connections).
// ============================================================

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';
import 'package:time_chart/features/study_notes/studybook/repositories/study_subject_repository.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_ecosystem_bridge_service.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/providers/timekeeper_alarm_provider.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_storage_service.dart';
import 'package:time_chart/services/powersync_service.dart';

class _MockPowerSyncService extends Mock implements PowerSyncService {}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockTimekeeperStorageService extends Mock
    implements TimekeeperStorageService {}

class _MockTimekeeperAlarmService extends Mock
    implements TimekeeperAlarmService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = '11111111-1111-4111-8111-111111111111';
  const attackerUid = '22222222-2222-4222-8222-222222222222';

  setUpAll(() {
    registerFallbackValue(
      TimekeeperAlarmModel(
        id: 1,
        hour: 7,
        minute: 0,
        createdAt: DateTime(2026, 11, 25),
      ),
    );
  });

  group('NoteRepository & NoteProvider Integration Tests', () {
    late _MockPowerSyncService mockPowerSync;
    late _MockSupabaseClient mockSupabase;
    late NoteRepository repo;

    setUp(() {
      mockPowerSync = _MockPowerSyncService();
      mockSupabase = _MockSupabaseClient();

      when(() => mockPowerSync.currentUserId).thenReturn(uid);
      when(
        () => mockPowerSync.insert(any(), any()),
      ).thenAnswer((_) async => 'ok');
      when(
        () => mockPowerSync.update(any(), any(), any()),
      ).thenAnswer((_) async {});
      when(() => mockPowerSync.delete(any(), any())).thenAnswer((_) async {});
      when(() => mockPowerSync.execute(any(), any())).thenAnswer((_) async {});
      when(
        () => mockPowerSync.watchQuery(
          any(),
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) => Stream.value(<Map<String, dynamic>>[]));

      repo = NoteRepository.withDependencies(
        powerSync: mockPowerSync,
        supabaseClient: mockSupabase,
        pdfCompiler: ({required NoteModel note, String? subjectName}) async =>
            null,
      );
    });

    test('createNote refuses unauthenticated calls without userId', () async {
      when(() => mockPowerSync.currentUserId).thenReturn('');
      final created = await repo.createNote(
        NoteModel(
          id: 'n-no-auth',
          userId: '',
          title: 'Unauth',
          content: 'Should fail',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      expect(created, isNull);
      verifyNever(() => mockPowerSync.insert(any(), any()));
    });

    test(
      'updateNote & deleteNote enforce user_id ownership before mutating',
      () async {
        final targetNote = NoteModel(
          id: 'note-victim',
          userId: attackerUid,
          title: 'Tamper',
          content: 'IDOR attempt',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        // Mismatch between active uid and note.userId is rejected immediately
        expect(await repo.updateNote(targetNote), isFalse);

        // Empty query result for unowned id prevents delete
        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => <Map<String, dynamic>>[]);

        expect(await repo.deleteNote('note-victim'), isFalse);
        verifyNever(() => mockPowerSync.delete('study_notes', any()));

        // Owned row allows delete and togglePin scopes SQL with AND user_id = ?
        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer(
          (_) async => [
            {'id': 'note-owned'},
          ],
        );
        expect(await repo.deleteNote('note-owned'), isTrue);
        verify(
          () => mockPowerSync.delete('study_notes', 'note-owned'),
        ).called(1);

        expect(await repo.togglePin('note-owned', true), isTrue);
        verify(
          () => mockPowerSync.execute(
            'UPDATE study_notes SET is_pinned = ?, updated_at = ? WHERE id = ? AND user_id = ?',
            any(),
          ),
        ).called(1);
      },
    );

    test(
      'NoteProvider handles watch stream updates, errors, and disposal cleanly',
      () async {
        final controller = StreamController<List<Map<String, dynamic>>>();
        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => []);
        when(
          () => mockPowerSync.watchQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) => controller.stream);

        final provider = NoteProvider.withRepository(repository: repo);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        controller.add([
          NoteModel(
            id: 'stream-note-1',
            userId: uid,
            title: 'Watched Note',
            content: 'Live from mock stream',
            createdAt: DateTime(2026, 11, 25),
            updatedAt: DateTime(2026, 11, 25),
          ).toRow(),
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(provider.notes.length, equals(1));

        // Stream error must be caught by onError rather than unhandled zone crash
        controller.addError(Exception('transient sqlite error'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(provider.notes.length, equals(1));

        provider.dispose();
        expect(provider.isDisposed, isTrue);
        await controller.close();
      },
    );
  });

  group(
    'StudySubjectRepository, StudyLibraryProvider & Bridge Integration Tests',
    () {
      late _MockPowerSyncService mockPowerSync;
      late StudySubjectRepository subjectRepo;
      late StudyEcosystemBridgeService bridge;

      setUp(() {
        mockPowerSync = _MockPowerSyncService();
        when(() => mockPowerSync.currentUserId).thenReturn(uid);
        when(
          () => mockPowerSync.insert(any(), any()),
        ).thenAnswer((_) async => 'ok');
        when(
          () => mockPowerSync.update(any(), any(), any()),
        ).thenAnswer((_) async {});
        when(() => mockPowerSync.delete(any(), any())).thenAnswer((_) async {});

        subjectRepo = StudySubjectRepository.withDependencies(
          powerSync: mockPowerSync,
        );
        bridge = StudyEcosystemBridgeService.withDependencies(
          powerSync: mockPowerSync,
        );
      });

      test(
        'StudyLibraryProvider updates topic status via mocked repository',
        () async {
          final sub = StudySubjectModel(
            id: 'sub-1',
            userId: uid,
            name: 'Anatomy',
            syllabusTree: const [
              SyllabusUnit(
                unitId: 'u1',
                unitTitle: 'Thorax',
                chapters: [
                  SyllabusChapter(
                    chapterId: 'ch1',
                    title: 'Heart',
                    topics: [SyllabusTopic(topicId: 't1', name: 'Valves')],
                  ),
                ],
              ),
            ],
            totalTopicsCount: 1,
            completedTopicsCount: 0,
            createdAt: DateTime(2026, 11, 25),
            updatedAt: DateTime(2026, 11, 25),
          );

          when(
            () => mockPowerSync.watchQuery(
              any(),
              parameters: any(named: 'parameters'),
            ),
          ).thenAnswer((_) => Stream.value([sub.toRow()]));
          when(
            () => mockPowerSync.executeQuery(
              any(),
              parameters: any(named: 'parameters'),
            ),
          ).thenAnswer(
            (_) async => [
              {'id': 'sub-1'},
            ],
          );

          final libraryProvider = StudyLibraryProvider(repository: subjectRepo);
          await Future<void>.delayed(const Duration(milliseconds: 20));

          expect(libraryProvider.subjects.length, equals(1));
          final updatedOk = await libraryProvider.updateTopicStatus(
            'sub-1',
            't1',
            TopicStatus.mastered,
          );
          expect(updatedOk, isTrue);
          verify(
            () => mockPowerSync.update('study_subjects', any(), 'sub-1'),
          ).called(1);
          libraryProvider.dispose();
        },
      );

      test(
        'StudyEcosystemBridgeService preserves startTime/endTime for DayTaskModel',
        () async {
          Map<String, dynamic>? capturedRow;
          when(() => mockPowerSync.insert('day_tasks', any())).thenAnswer((
            inv,
          ) async {
            capturedRow = Map<String, dynamic>.from(
              inv.positionalArguments[1] as Map<String, dynamic>,
            );
            return 'day-task-1';
          });

          final start = DateTime(2026, 11, 26, 9, 30);
          final end = DateTime(2026, 11, 26, 11, 0);
          final createdId = await bridge.convertTopicToDayTask(
            userId: uid,
            subjectId: 'sub-1',
            subjectName: 'Physics',
            chapterTitle: 'Mechanics',
            topic: const SyllabusTopic(topicId: 'top-1', name: 'Torque'),
            scheduledDate: DateTime(2026, 11, 26),
            startTime: start,
            endTime: end,
            durationMinutes: 90,
          );

          expect(createdId, isNotNull);
          expect(capturedRow, isNotNull);
          expect(capturedRow!['category_id'], isNull);

          final parsed = DayTaskModel.fromJson(capturedRow!);
          expect(parsed.aboutTask.taskName, equals('Study: Torque'));
          expect(parsed.timeline.taskDate, equals('2026-11-26'));
          expect(parsed.timeline.startingTime.hour, equals(start.hour));
          expect(
            parsed.timeline.endingTime
                .difference(parsed.timeline.startingTime)
                .inMinutes,
            equals(90),
          );
        },
      );
    },
  );

  group('TimekeeperAlarmProvider Integration Tests', () {
    late _MockTimekeeperStorageService mockStorage;
    late _MockTimekeeperAlarmService mockAlarmSvc;
    late StreamController<TimekeeperAlarmModel> ringController;

    setUp(() {
      mockStorage = _MockTimekeeperStorageService();
      mockAlarmSvc = _MockTimekeeperAlarmService();
      ringController = StreamController<TimekeeperAlarmModel>.broadcast();

      when(() => mockAlarmSvc.initialize()).thenAnswer((_) async {});
      when(
        () => mockAlarmSvc.ringingStream,
      ).thenAnswer((_) => ringController.stream);
      when(
        () => mockAlarmSvc.alarmsChangedStream,
      ).thenAnswer((_) => const Stream<void>.empty());
      when(() => mockAlarmSvc.currentlyRingingAlarm).thenReturn(null);
      when(
        () => mockAlarmSvc.scheduleAlarm(any()),
      ).thenAnswer((_) async => true);
      when(() => mockAlarmSvc.cancelAlarm(any())).thenAnswer((_) async => true);
      when(() => mockAlarmSvc.getHardwareId(any())).thenAnswer((inv) {
        final id = inv.positionalArguments[0] as int;
        return 500000 + (id % 400000);
      });
      when(() => mockStorage.loadAlarms()).thenAnswer((_) async => []);
      when(() => mockStorage.saveAlarms(any())).thenAnswer((_) async => true);
    });

    tearDown(() async {
      await ringController.close();
    });

    test(
      'saveAlarm, duplicateAlarm collision avoidance, toggle and delete work offline',
      () async {
        final provider = TimekeeperAlarmProvider(
          storageService: mockStorage,
          alarmService: mockAlarmSvc,
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final baseAlarm = TimekeeperAlarmModel(
          id: 101,
          hour: 6,
          minute: 30,
          label: 'Morning Study',
          isEnabled: true,
          createdAt: DateTime(2026, 11, 25),
        );

        await provider.saveAlarm(baseAlarm);
        expect(provider.alarms.length, equals(1));

        await provider.duplicateAlarm(baseAlarm);
        expect(provider.alarms.length, equals(2));
        expect(provider.alarms[0].id != provider.alarms[1].id, isTrue);
        final hw0 = mockAlarmSvc.getHardwareId(provider.alarms[0].id);
        final hw1 = mockAlarmSvc.getHardwareId(provider.alarms[1].id);
        expect(hw0 != hw1, isTrue);

        await provider.toggleAlarm(101, false);
        expect(
          provider.alarms.firstWhere((a) => a.id == 101).isEnabled,
          isFalse,
        );

        await provider.deleteAlarm(101);
        expect(provider.alarms.length, equals(1));
        verify(() => mockAlarmSvc.cancelAlarm(101)).called(1);

        provider.dispose();
        expect(provider.isDisposed, isTrue);
      },
    );
  });
}
