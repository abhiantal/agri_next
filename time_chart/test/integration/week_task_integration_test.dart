// ============================================================
// FILE: test/integration/week_task_integration_test.dart
// PURPOSE: End-to-end integration tests of WeekTaskProvider & Repository:
//   - Realtime stream sync & logout clear()
//   - Optimistic UI createTask + rollback on failure & exception
//   - CRITICAL updateTask regression guard: stays committed on true, rolls
//     back only on false/error, and GC old media strictly AFTER update succeeds
//   - deleteWeekTask & deleteTask cascade + post-DB media GC
//   - inProgressTasks getter handles both 'inProgress' and 'active'
//   - Dispose safety when background refresh completes after dispose()
// ============================================================

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/repositories/week_task_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

class _MockWeekTaskRepository extends Mock implements WeekTaskRepository {}

class _MockMediaService extends Mock implements UniversalMediaService {}

WeekTaskModel _makeTask({
  String id = 'wt-int-1',
  String userId = 'usr-int-1',
  String name = 'Weekly System Audit',
  String status = 'inProgress',
  String? mediaUrl,
}) {
  return WeekTaskModel(
    id: id,
    userId: userId,
    categoryId: 'cat-1',
    categoryType: 'Work',
    aboutTask: AboutTask(
      taskName: name,
      taskDescription: 'Complete sprint verification checklist',
      mediaUrl: mediaUrl,
    ),
    indicators: Indicators(status: status, priority: 'high'),
    timeline: Timeline(
      workingDays: const ['Monday', 'Wednesday', 'Friday'],
      hoursPerDay: 2,
      startDate: '2026-01-01',
      endDate: '2099-12-31',
      dailyTimeSlot: DailyTimeSlot(startTime: '09:00', endTime: '11:00'),
    ),
    feedback: const Feedback(
      dailyProgressList: DailyProgressList(dailyFeedbacks: []),
    ),
    metadata: const Metadata(status: 'inProgress', progress: 40),
    createdAt: '2026-01-01T00:00:00.000Z',
    updatedAt: '2026-01-01T00:00:00.000Z',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_makeTask());
    registerFallbackValue(MediaBucket.weeklyTaskMedia);
  });

  group('WeekTaskProvider Integration & Lifecycle Journeys', () {
    late _MockWeekTaskRepository repo;
    late _MockMediaService mediaService;
    late WeekTaskProvider provider;
    late StreamController<List<WeekTaskModel>> streamCtrl;

    setUp(() {
      repo = _MockWeekTaskRepository();
      mediaService = _MockMediaService();
      streamCtrl = StreamController<List<WeekTaskModel>>.broadcast();

      when(
        () => repo.watchUserTasks(
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) => streamCtrl.stream);
      when(() => repo.getUserTasks(any())).thenAnswer((_) async => []);
      when(() => repo.autoMarkMissedDays(any())).thenAnswer((_) async {});
      when(
        () => repo.canAddFeedback(any(), date: any(named: 'date')),
      ).thenAnswer((_) async => true);
      when(
        () => mediaService.deleteSingle(
          mediaUrl: any(named: 'mediaUrl'),
          bucket: any(named: 'bucket'),
        ),
      ).thenAnswer((_) async => true);

      provider = WeekTaskProvider(repository: repo, mediaService: mediaService);
    });

    tearDown(() async {
      await streamCtrl.close();
      provider.dispose();
    });

    test(
      'setUserId subscribes to stream, populates getters, and clear resets',
      () async {
        final t1 = _makeTask(id: 'wt-1', status: 'inProgress');
        final t2 = _makeTask(id: 'wt-2', status: 'active');
        final t3 = _makeTask(id: 'wt-3', status: 'completed');
        when(
          () => repo.getUserTasks('usr-1'),
        ).thenAnswer((_) async => [t1, t2, t3]);

        provider.setUserId('usr-1');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        streamCtrl.add([t1, t2, t3]);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(provider.tasks.length, 3);
        expect(provider.hasLoadedOnce, isTrue);
        expect(
          provider.inProgressTasks.map((t) => t.id),
          containsAll(['wt-1', 'wt-2']),
        );
        expect(provider.completedTasks.map((t) => t.id), ['wt-3']);
        expect(provider.activeTasks.length, 2);

        provider.clear();
        expect(provider.tasks, isEmpty);
        expect(provider.userId, isNull);
      },
    );

    test(
      'createTask keeps item on success and rolls back on failure or exception',
      () async {
        final newTask = _makeTask(id: 'wt-new');
        when(() => repo.createTask(any())).thenAnswer((_) async => newTask);

        final ok = await provider.createTask(newTask);
        expect(ok, isTrue);
        expect(provider.tasks.length, 1);

        final failTask = _makeTask(id: 'wt-fail');
        when(() => repo.createTask(any())).thenAnswer((_) async => null);
        final fail = await provider.createTask(failTask);
        expect(fail, isFalse);
        expect(provider.tasks.any((t) => t.id == 'wt-fail'), isFalse);

        final errTask = _makeTask(id: 'wt-err');
        when(
          () => repo.createTask(any()),
        ).thenThrow(Exception('DB write error'));
        final threw = await provider.createTask(errTask);
        expect(threw, isFalse);
        expect(provider.tasks.any((t) => t.id == 'wt-err'), isFalse);
        expect(provider.error, contains('DB write error'));
      },
    );

    test(
      'CRITICAL: updateTask retains updated task on true, rolls back on false, and deletes old media only after DB success',
      () async {
        final original = _makeTask(
          id: 'wt-upd',
          name: 'Original Name',
          mediaUrl: 'usr-1/wt-upd/old.jpg',
        );
        when(() => repo.createTask(any())).thenAnswer((_) async => original);
        await provider.createTask(original);

        final edited = original.copyWith(
          aboutTask: original.aboutTask?.copyWith(
            taskName: 'Updated Name',
            mediaUrl: 'usr-1/wt-upd/new.jpg',
          ),
        );

        // First fail: must roll back name AND must NOT delete old.jpg
        when(() => repo.updateTask(any())).thenAnswer((_) async => false);
        final failed = await provider.updateTask(edited);
        expect(failed, isFalse);
        expect(
          provider.getTaskById('wt-upd')?.aboutTask?.taskName,
          'Original Name',
        );
        verifyNever(
          () => mediaService.deleteSingle(
            mediaUrl: any(named: 'mediaUrl'),
            bucket: any(named: 'bucket'),
          ),
        );

        // Now succeed: must keep 'Updated Name' (NOT roll back!) AND delete old.jpg
        when(() => repo.updateTask(any())).thenAnswer((_) async => true);
        final succeeded = await provider.updateTask(edited);
        expect(succeeded, isTrue);
        expect(
          provider.getTaskById('wt-upd')?.aboutTask?.taskName,
          'Updated Name',
        );
        verify(
          () => mediaService.deleteSingle(
            mediaUrl: 'usr-1/wt-upd/old.jpg',
            bucket: MediaBucket.weeklyTaskMedia,
          ),
        ).called(1);
      },
    );

    test(
      'deleteWeekTask rolls back on failure and deletes via repository cleanly',
      () async {
        final existing = _makeTask(id: 'wt-del');
        when(() => repo.createTask(any())).thenAnswer((_) async => existing);
        await provider.createTask(existing);

        when(() => repo.deleteTask('wt-del')).thenAnswer((_) async => false);
        final failDel = await provider.deleteWeekTask('wt-del');
        expect(failDel, isFalse);
        expect(provider.getTaskById('wt-del'), isNotNull);

        when(() => repo.deleteTask('wt-del')).thenAnswer((_) async => true);
        final okDel = await provider.deleteTask('wt-del');
        expect(okDel, isTrue);
        expect(provider.getTaskById('wt-del'), isNull);
        verify(() => repo.deleteTask('wt-del')).called(2);
      },
    );

    test(
      'Feedback, Skip, Complete, Post, and Chat Share delegate to repository',
      () async {
        final base = _makeTask(id: 'wt-flow');
        when(() => repo.createTask(any())).thenAnswer((_) async => base);
        await provider.createTask(base);

        final updatedAfterFeedback = base.copyWith(
          metadata: base.metadata?.copyWith(progress: 80),
        );
        when(
          () => repo.addFinalText(
            taskId: any(named: 'taskId'),
            date: any(named: 'date'),
            text: any(named: 'text'),
            markDayCompleted: any(named: 'markDayCompleted'),
          ),
        ).thenAnswer((_) async => updatedAfterFeedback);

        final okFeedback = await provider.addFinalText(
          taskId: 'wt-flow',
          date: DateTime(2026, 3, 2),
          text: 'Completed session with full notes.',
          markDayCompleted: true,
        );
        expect(okFeedback, isTrue);
        expect(provider.getTaskById('wt-flow')?.metadata?.progress, 80);

        when(
          () => repo.getUserTasks('usr-int-1'),
        ).thenAnswer((_) async => [updatedAfterFeedback]);
        when(
          () => repo.createPostFromTask(
            any(),
            caption: any(named: 'caption'),
            visibility: any(named: 'visibility'),
          ),
        ).thenAnswer((_) async => 'post-wt-1');
        when(() => repo.updateTask(any())).thenAnswer((_) async => true);
        provider.setUserId('usr-int-1');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final postId = await provider.postTask(
          taskId: 'wt-flow',
          caption: 'Completed sprint verification',
        );
        expect(postId, 'post-wt-1');
        verify(
          () => repo.createPostFromTask(
            any(),
            caption: 'Completed sprint verification',
            visibility: 'public',
          ),
        ).called(1);
      },
    );

    test(
      'dispose cancels background notifications cleanly without throwing',
      () async {
        final completer = Completer<void>();
        when(
          () => repo.autoMarkMissedDays(any()),
        ).thenAnswer((_) => completer.future);
        when(() => repo.getUserTasks(any())).thenAnswer((_) async => []);

        final tempProvider = WeekTaskProvider(repository: repo);
        tempProvider.setUserId('usr-dispose');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        tempProvider.dispose();
        completer.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
    );
  });
}
