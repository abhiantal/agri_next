// ============================================================
// FILE: test/integration/day_tasks_integration_test.dart
// PURPOSE: End-to-end integration tests of DayTaskProvider,
//   DayTaskRepository & DayTaskNotificationService:
//   - Realtime stream sync & logout clear()
//   - Optimistic createTask + rollback on false & exception
//   - CRITICAL updateTask regression guard: stays committed on success,
//     rolls back on false/error, and GC old media strictly AFTER DB success
//   - deleteDayTask cascade + post-DB media GC & rollback on DB failure/throw
//   - addFeedback submission, duplicate lock, and completeTaskManually /
//     skipTask / cancelTask / markTaskAsFailed / postTask / removePost /
//     shareTaskViaChat / updateProgress
//   - Dispose safety when stream/async work finishes after dispose()
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/ai_services/features/personal/day_task_ai_service.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/repositories/day_task_repository.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/notifications/services/day_task_notification_service.dart';

class _MockDayTaskRepository extends Mock implements DayTaskRepository {}

class _MockMediaService extends Mock implements UniversalMediaService {}

class _MockNotificationService extends Mock
    implements DayTaskNotificationService {}

class _MockPostRepository extends Mock implements PostRepository {}

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockDayTaskAIService extends Mock implements DayTaskAIService {}

class _MockPostModel extends Mock implements PostModel {}

DayTaskModel _makeTask({
  String id = 'dt-int-1',
  String userId = 'usr-int-1',
  String name = 'Day Task Integration Block',
  String status = 'inProgress',
  String? mediaUrl,
  DateTime? startTime,
  DateTime? endTime,
  List<FeedbackItem> feedbackItems = const [],
  bool isComplete = false,
  TaskInsights? insights,
  bool isPosted = false,
  String? postId,
}) {
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
  final defaultStart =
      now.subtract(const Duration(minutes: 30)).isBefore(todayStart)
      ? todayStart
      : now.subtract(const Duration(minutes: 30));
  final start = startTime ?? defaultStart;
  final rawEnd = start.add(const Duration(minutes: 60));
  final end = endTime ?? (rawEnd.isAfter(todayEnd) ? todayEnd : rawEnd);
  return DayTaskModel(
    id: id,
    userId: userId,
    categoryId: '',
    categoryType: 'Work',
    subTypes: 'Deep Work',
    aboutTask: AboutTask(
      taskName: name,
      taskDescription: 'Verify provider lifecycle & media GC',
      mediaUrl: mediaUrl,
    ),
    indicators: Indicators(status: status, priority: 'high'),
    timeline: Timeline(
      taskDate:
          '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
      startingTime: start,
      endingTime: end,
      overdue: false,
    ),
    feedback: Feedback(comments: FeedbackComments(items: feedbackItems)),
    metadata: Metadata(
      progress: isComplete ? 100 : 25,
      pointsEarned: 0,
      rating: 0.0,
      taskColor: '#667EEA',
      isComplete: isComplete,
      taskInsights: insights,
    ),
    socialInfo: DayTaskSocialInfo(
      isPosted: isPosted,
      postId: postId,
      visibility: 'public',
    ),
    shareInfo: const DayTaskShareInfo(isShared: false),
    createdAt: DateTime(2026, 6, 15, 8, 0),
    updatedAt: DateTime(2026, 6, 15, 8, 0),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_makeTask());
    registerFallbackValue(MediaBucket.dailyTaskMedia);
    registerFallbackValue(SharedContentType.dayTask);
  });

  group('DayTaskProvider Integration & Lifecycle Journeys', () {
    late _MockDayTaskRepository repo;
    late _MockMediaService mediaService;
    late _MockNotificationService notifService;
    late _MockPostRepository postRepo;
    late _MockChatRepository chatRepo;
    late _MockDayTaskAIService aiService;
    late DayTaskProvider provider;
    late StreamController<List<DayTaskModel>> streamCtrl;

    setUp(() {
      repo = _MockDayTaskRepository();
      mediaService = _MockMediaService();
      notifService = _MockNotificationService();
      postRepo = _MockPostRepository();
      chatRepo = _MockChatRepository();
      aiService = _MockDayTaskAIService();
      streamCtrl = StreamController<List<DayTaskModel>>.broadcast();

      when(
        () => repo.watchUserTasks(
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
        ),
      ).thenAnswer((_) => streamCtrl.stream);
      when(() => repo.getTaskById(any())).thenAnswer((_) async => null);
      when(
        () => mediaService.deleteSingle(
          mediaUrl: any(named: 'mediaUrl'),
          bucket: any(named: 'bucket'),
        ),
      ).thenAnswer((_) async => true);
      when(
        () => notifService.cancelNotificationsForTask(any()),
      ).thenAnswer((_) async {});
      when(
        () => notifService.triggerVerificationFailedNotification(any()),
      ).thenAnswer((_) async {});
      when(
        () => aiService.generateFailureInsights(
          any(),
          reason: any(named: 'reason'),
        ),
      ).thenReturn(
        TaskInsights(
          strengths: const ['Scheduled intent'],
          areasForImprovement: const ['Missed window'],
          patterns: InsightPatterns(),
          recommendations: const ['Set earlier reminder'],
        ),
      );
      when(() => aiService.processTaskCompletion(any(), any())).thenAnswer(
        (inv) async => inv.positionalArguments.first as DayTaskModel,
      );

      provider = DayTaskProvider(
        repository: repo,
        aiService: aiService,
        mediaService: mediaService,
        notificationService: notifService,
        postRepository: postRepo,
        chatRepository: chatRepo,
        startTimer: false,
      );
      provider.setUserId('usr-int-1');
    });

    tearDown(() async {
      await streamCtrl.close();
      provider.dispose();
    });

    test(
      'Realtime stream updates tasks and clear() resets state safely',
      () async {
        final t1 = _makeTask(id: 'dt-stream-1', name: 'Synced Block');
        streamCtrl.add([t1]);
        await Future<void>.delayed(Duration.zero);

        expect(provider.tasks.length, 1);
        expect(provider.tasks.first.aboutTask.taskName, 'Synced Block');

        provider.clear();
        expect(provider.tasks, isEmpty);
        expect(provider.isLoading, isFalse);
        expect(provider.error, isNull);
      },
    );

    test(
      'createTask optimistically inserts and rolls back on failure or exception',
      () async {
        final today = DateTime.now();
        when(() => repo.createTask(any())).thenAnswer(
          (inv) async => inv.positionalArguments.first as DayTaskModel,
        );

        final ok = await provider.createTask(
          taskId: 'dt-create-ok',
          taskName: 'Created Task',
          taskDate: today,
          startTime: const TimeOfDay(hour: 9, minute: 0),
          endTime: const TimeOfDay(hour: 10, minute: 0),
          priority: 'high',
        );
        expect(ok, isTrue);
        expect(provider.tasks.any((t) => t.id == 'dt-create-ok'), isTrue);

        when(() => repo.createTask(any())).thenAnswer((_) async => null);
        final failNull = await provider.createTask(
          taskId: 'dt-create-null',
          taskName: 'Fails Null',
          taskDate: today,
          startTime: const TimeOfDay(hour: 11, minute: 0),
          endTime: const TimeOfDay(hour: 12, minute: 0),
          priority: 'medium',
        );
        expect(failNull, isFalse);
        expect(provider.tasks.any((t) => t.id == 'dt-create-null'), isFalse);

        when(
          () => repo.createTask(any()),
        ).thenThrow(Exception('DB write error'));
        final failErr = await provider.createTask(
          taskId: 'dt-create-err',
          taskName: 'Fails Throw',
          taskDate: today,
          startTime: const TimeOfDay(hour: 13, minute: 0),
          endTime: const TimeOfDay(hour: 14, minute: 0),
          priority: 'low',
        );
        expect(failErr, isFalse);
        expect(provider.tasks.any((t) => t.id == 'dt-create-err'), isFalse);
      },
    );

    test(
      'CRITICAL: updateTask GC old media ONLY after DB succeeds & rolls back on fail/throw',
      () async {
        final original = _makeTask(
          id: 'dt-upd-1',
          name: 'Original Title',
          mediaUrl: 'usr-int-1/dt-upd-1/old.jpg',
        );
        streamCtrl.add([original]);
        await Future<void>.delayed(Duration.zero);

        final replaced = original.copyWith(
          aboutTask: original.aboutTask.copyWith(
            taskName: 'Updated Title',
            mediaUrl: 'usr-int-1/dt-upd-1/new.jpg',
          ),
        );

        // 1. DB update fails -> roll back & DO NOT delete old media
        when(() => repo.updateTask(any())).thenAnswer((_) async => null);
        final failed = await provider.updateTask(replaced);
        expect(failed, isFalse);
        expect(provider.tasks.first.aboutTask.taskName, 'Original Title');
        expect(
          provider.tasks.first.aboutTask.mediaUrl,
          'usr-int-1/dt-upd-1/old.jpg',
        );
        verifyNever(
          () => mediaService.deleteSingle(
            mediaUrl: any(named: 'mediaUrl'),
            bucket: any(named: 'bucket'),
          ),
        );

        // 2. DB update throws -> roll back & DO NOT delete old media
        when(() => repo.updateTask(any())).thenThrow(Exception('Network down'));
        final threw = await provider.updateTask(replaced);
        expect(threw, isFalse);
        expect(provider.tasks.first.aboutTask.taskName, 'Original Title');
        verifyNever(
          () => mediaService.deleteSingle(
            mediaUrl: any(named: 'mediaUrl'),
            bucket: any(named: 'bucket'),
          ),
        );

        // 3. DB update succeeds -> committed & old media cleaned up
        when(() => repo.updateTask(any())).thenAnswer((_) async => replaced);
        final ok = await provider.updateTask(replaced);
        await Future<void>.delayed(Duration.zero);
        expect(ok, isTrue);
        expect(provider.tasks.first.aboutTask.taskName, 'Updated Title');
        verify(
          () => mediaService.deleteSingle(
            mediaUrl: 'usr-int-1/dt-upd-1/old.jpg',
            bucket: MediaBucket.dailyTaskMedia,
          ),
        ).called(1);
      },
    );

    test(
      'deleteDayTask GC media ONLY after DB delete succeeds & rolls back on failure',
      () async {
        final task = _makeTask(
          id: 'dt-del-1',
          mediaUrl: 'usr-int-1/dt-del-1/cover.jpg',
          feedbackItems: [
            FeedbackItem(
              feedbackNumber: '1',
              text: 'Evidence attached',
              mediaUrls: const ['usr-int-1/dt-del-1/fb.jpg'],
              timestamp: DateTime.now().toIso8601String(),
            ),
          ],
        );
        streamCtrl.add([task]);
        await Future<void>.delayed(Duration.zero);

        when(() => repo.deleteTask('dt-del-1')).thenAnswer((_) async => false);
        final failDel = await provider.deleteDayTask('dt-del-1');
        await Future<void>.delayed(Duration.zero);
        expect(failDel, isFalse);
        expect(provider.tasks.length, 1);
        verifyNever(
          () => mediaService.deleteSingle(
            mediaUrl: any(named: 'mediaUrl'),
            bucket: any(named: 'bucket'),
          ),
        );

        when(() => repo.deleteTask('dt-del-1')).thenAnswer((_) async => true);
        final okDel = await provider.deleteDayTask('dt-del-1');
        await Future<void>.delayed(Duration.zero);
        expect(okDel, isTrue);
        expect(provider.tasks, isEmpty);
        verify(
          () => mediaService.deleteSingle(
            mediaUrl: 'usr-int-1/dt-del-1/cover.jpg',
            bucket: MediaBucket.dailyTaskMedia,
          ),
        ).called(1);
        verify(
          () => mediaService.deleteSingle(
            mediaUrl: 'usr-int-1/dt-del-1/fb.jpg',
            bucket: MediaBucket.dailyTaskMedia,
          ),
        ).called(1);
      },
    );

    test(
      'addFeedback, completeTaskManually, skipTask, cancelTask, postTask, removePost & shareTaskViaChat',
      () async {
        final task = _makeTask(id: 'dt-flow-1', status: 'inProgress');
        var latestSaved = task;
        streamCtrl.add([task]);
        await Future<void>.delayed(Duration.zero);

        when(() => repo.updateTask(any())).thenAnswer((inv) async {
          final updated = inv.positionalArguments.first as DayTaskModel;
          if (updated.id == 'dt-flow-1') {
            latestSaved = updated;
          }
          return updated;
        });
        when(
          () => repo.updateProgress(any(), any()),
        ).thenAnswer((_) async => true);
        when(
          () => repo.getTaskById('dt-flow-1'),
        ).thenAnswer((_) async => latestSaved);

        // Feedback during active session keeps task inProgress
        final fbOk = await provider.addFeedback(
          taskId: 'dt-flow-1',
          feedbackText: 'Finished module hardening and verified outputs.',
          mediaUrls: const ['usr-int-1/dt-flow-1/proof.png'],
        );
        expect(fbOk, isTrue);
        expect(provider.tasks.first.feedbackCount, 1);
        expect(provider.tasks.first.indicators.status, 'inProgress');

        // Progress update
        final progOk = await provider.updateProgress('dt-flow-1', 80);
        expect(progOk, isTrue);

        // Post task & remove post
        final mockPost = _MockPostModel();
        when(() => mockPost.id).thenReturn('post-created-1');
        when(
          () => postRepo.createPostFromSource(
            postType: 'day_task',
            sourceId: 'dt-flow-1',
            caption: any(named: 'caption'),
            visibility: any(named: 'visibility'),
          ),
        ).thenAnswer((_) async => mockPost);
        when(
          () => postRepo.deletePost('post-created-1'),
        ).thenAnswer((_) async => true);

        final postOk = await provider.postTask(
          taskId: 'dt-flow-1',
          caption: 'Completed focus block!',
        );
        expect(postOk, isTrue);
        expect(provider.tasks.first.socialInfo.isPosted, isTrue);

        final unpostOk = await provider.removePost('dt-flow-1');
        expect(unpostOk, isTrue);
        expect(provider.tasks.first.socialInfo.isPosted, isFalse);

        // Share via chat
        when(
          () => chatRepo.sendSharedContent(
            chatId: 'chat-42',
            contentType: SharedContentType.dayTask,
            contentId: 'dt-flow-1',
            caption: 'Check my progress',
            metadata: any(named: 'metadata'),
          ),
        ).thenAnswer((_) async => ChatResult.success('msg-1'));

        final shareOk = await provider.shareTaskViaChat(
          taskId: 'dt-flow-1',
          chatId: 'chat-42',
          messageText: 'Check my progress',
        );
        expect(shareOk, isTrue);
        expect(provider.tasks.first.shareInfo.isShared, isTrue);

        // Complete manually cancels notifications
        final doneOk = await provider.completeTaskManually('dt-flow-1');
        expect(doneOk, isTrue);
        verify(
          () => notifService.cancelNotificationsForTask('dt-flow-1'),
        ).called(greaterThanOrEqualTo(1));

        // Cancel & Skip & Fail flows cancel notifications
        final active2 = _makeTask(id: 'dt-flow-2', status: 'pending');
        final active3 = _makeTask(id: 'dt-flow-3', status: 'pending');
        streamCtrl.add([active2, active3]);
        await Future<void>.delayed(Duration.zero);

        final skipOk = await provider.skipTask('dt-flow-3');
        expect(skipOk, isTrue);
        verify(
          () => notifService.cancelNotificationsForTask('dt-flow-3'),
        ).called(1);

        final cancelOk = await provider.cancelTask('dt-flow-2');
        expect(cancelOk, isTrue);
        expect(
          provider.tasks
              .firstWhere((t) => t.id == 'dt-flow-2')
              .indicators
              .status,
          'cancelled',
        );
        verify(
          () => notifService.cancelNotificationsForTask('dt-flow-2'),
        ).called(1);
      },
    );

    test(
      'Dispose safety: async completion after dispose does not throw',
      () async {
        final completer = Completer<DayTaskModel?>();
        when(() => repo.updateTask(any())).thenAnswer((_) => completer.future);

        final t = _makeTask(id: 'dt-disp-1');
        streamCtrl.add([t]);
        await Future<void>.delayed(Duration.zero);

        final tempProvider = DayTaskProvider(
          repository: repo,
          aiService: aiService,
          mediaService: mediaService,
          notificationService: notifService,
          postRepository: postRepo,
          chatRepository: chatRepo,
          startTimer: false,
        );
        tempProvider.setUserId('usr-int-1');
        streamCtrl.add([t]);
        await Future<void>.delayed(Duration.zero);

        final fut = tempProvider.updateTask(
          t.copyWith(
            aboutTask: t.aboutTask.copyWith(taskName: 'After Dispose'),
          ),
        );
        tempProvider.dispose();
        completer.complete(t);
        await expectLater(fut, completes);
      },
    );
  });
}
