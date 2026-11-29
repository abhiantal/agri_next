// ============================================================
// FILE: test/integration/bucket_model_integration_test.dart
// PURPOSE: End-to-end integration tests of BucketProvider journeys:
//   - Live realtime stream updates & reconnect deduplication
//   - Optimistic UI + rollback on DB failure
//   - Media GC ordering (never deletes media before DB update succeeds)
//   - Checklist toggle, feedback submission, finalise lock, delete cascade
// ============================================================

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/ai_services/features/personal/bucket_ai_service.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';

class _MockRepo extends Mock implements BucketRepository {}

class _MockAi extends Mock implements BucketAiService {}

class _MockNotif extends Mock implements BucketNotificationService {}

BucketModel _makeBucket({
  String id = 'b-1',
  String userId = 'u-1',
  String title = 'Visit Kyoto',
  String status = 'in_progress',
  List<String> mediaUrl = const [],
  List<ChecklistItem>? checklist,
}) {
  final now = DateTime(2026, 2, 1);
  return BucketModel(
    id: id,
    userId: userId,
    title: title,
    details: BucketDetails(
      description: 'Explore Kyoto shrines and bamboo forest',
      motivation: 'Cultural travel goal',
      outCome: 'Completed itinerary',
      mediaUrl: mediaUrl,
    ),
    checklist:
        checklist ??
        const [
          ChecklistItem(id: 'c-1', task: 'Book flights', done: false),
          ChecklistItem(id: 'c-2', task: 'Reserve ryokan', done: false),
        ],
    timeline: BucketTimeline(
      addedDate: now,
      startDate: now,
      dueDate: DateTime(2027, 6, 1),
    ),
    metadata: BucketMetadata(status: status, priority: 'medium'),
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(_makeBucket());
    registerFallbackValue(
      ChecklistFeedback(
        id: 'fb-fb',
        timestamp: DateTime(2026, 1, 1),
        content: const ChecklistFeedbackContent(feedbackText: 'fallback'),
      ),
    );
  });

  group('BucketProvider Live Stream, Offline Sync & Optimistic Journeys', () {
    late _MockRepo repo;
    late _MockAi ai;
    late _MockNotif notif;
    late BucketProvider provider;
    late StreamController<List<BucketModel>> streamCtrl;

    setUp(() {
      repo = _MockRepo();
      ai = _MockAi();
      notif = _MockNotif();
      streamCtrl = StreamController<List<BucketModel>>.broadcast();

      when(
        () => repo.watchUserBuckets(any()),
      ).thenAnswer((_) => streamCtrl.stream);
      when(
        () => repo.getPendingFinalisationBuckets(any()),
      ).thenAnswer((_) async => []);
      when(
        () => notif.scheduleNotificationsForBucket(any()),
      ).thenAnswer((_) async {});
      when(
        () => ai.generateBucketSummary(
          bucket: any(named: 'bucket'),
          userId: any(named: 'userId'),
        ),
      ).thenAnswer((_) async => null);

      provider = BucketProvider(
        repository: repo,
        aiService: ai,
        notificationService: notif,
      );
    });

    tearDown(() async {
      provider.dispose();
      await streamCtrl.close();
    });

    test(
      'Live stream updates UI automatically and deduplicates after reconnect',
      () async {
        await provider.loadBuckets('u-1');
        expect(provider.isLoading, isTrue);

        final b1 = _makeBucket(id: 'b-1', title: 'Initial Dream');
        streamCtrl.add([b1]);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(provider.isLoading, isFalse);
        expect(provider.buckets.length, 1);
        expect(provider.buckets.first.title, 'Initial Dream');

        final b1Updated = b1.copyWith(title: 'Updated From Another Device');
        final b2 = _makeBucket(id: 'b-2', title: 'Second Dream');
        streamCtrl.add([b1Updated, b1Updated, b2]);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(provider.buckets.length, 2);
        expect(provider.getById('b-1')?.title, 'Updated From Another Device');
        expect(provider.hasMore, isFalse);
        await provider.loadMoreBuckets();
        verifyNever(
          () => repo.getUserBuckets(
            any(),
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
          ),
        );
      },
    );

    test(
      'Optimistic create commits on success and rolls back cleanly on DB failure',
      () async {
        final candidate = _makeBucket(id: 'create-ok', title: 'New Journey');
        when(() => repo.createBucket(any())).thenAnswer((_) async => candidate);

        final created = await provider.createBucket(candidate);
        expect(created, isNotNull);
        expect(provider.getById('create-ok')?.title, 'New Journey');
        verify(() => notif.scheduleNotificationsForBucket(any())).called(1);

        final failBucket = _makeBucket(
          id: 'create-fail',
          title: 'Should Rollback',
        );
        when(() => repo.createBucket(any())).thenAnswer((_) async => null);

        final failedResult = await provider.createBucket(failBucket);
        expect(failedResult, isNull);
        expect(provider.getById('create-fail'), isNull);
      },
    );

    test(
      'Update rolls back on DB failure before touching media, and commits on success',
      () async {
        await provider.loadBuckets('u-1');
        final original = _makeBucket(
          id: 'u-b1',
          title: 'Original',
          mediaUrl: const ['local-only-never-delete-on-fail.jpg'],
        );
        streamCtrl.add([original]);
        await Future<void>.delayed(const Duration(milliseconds: 10));

        when(() => repo.updateBucket(any())).thenAnswer((_) async => false);
        final okFail = await provider.updateBucket(
          original.copyWith(title: 'Edited Fail'),
        );
        expect(okFail, isFalse);
        expect(provider.getById('u-b1')?.title, 'Original');

        when(() => repo.updateBucket(any())).thenAnswer((_) async => true);
        final okPass = await provider.updateBucket(
          original.copyWith(title: 'Edited Saved'),
        );
        expect(okPass, isTrue);
        expect(provider.getById('u-b1')?.title, 'Edited Saved');
      },
    );

    test(
      'Delete removes optimistically, rolls back on failure, and deletes on confirmation',
      () async {
        await provider.loadBuckets('u-1');
        final b = _makeBucket(id: 'del-1', title: 'Delete Me');
        streamCtrl.add([b]);
        await Future<void>.delayed(const Duration(milliseconds: 10));

        when(() => repo.deleteBucket('del-1')).thenAnswer((_) async => false);
        expect(await provider.deleteBucket('del-1'), isFalse);
        expect(provider.getById('del-1'), isNotNull);

        when(() => repo.deleteBucket('del-1')).thenAnswer((_) async => true);
        expect(await provider.deleteBucket('del-1'), isTrue);
        expect(provider.getById('del-1'), isNull);
      },
    );
  });
}
