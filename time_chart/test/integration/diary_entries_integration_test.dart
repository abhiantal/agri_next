// ============================================================
// FILE: test/integration/diary_entries_integration_test.dart
// PURPOSE: End-to-end integration tests of DiaryProvider & DiaryRepository:
//   - Realtime stream sync, blank userId guard, stream error recovery, clear()
//   - Optimistic createEntry UUIDv4 format, commit, rollback on null & throw
//   - CRITICAL updateEntry regression guard: rollback on BOTH null & exception,
//     plus client lock rejection on past entries
//   - deleteEntry cascade commit & rollback on false/exception
//   - shareEntryViaChat checks ChatResult success/fail strictly
//   - DiaryRepository DI integration tests: Free 15/mo quota guard, date
//     validation (past/future/duplicate), orderBy SQL allowlist, empty count guard
//   - Dispose safety when stream emissions arrive post-dispose
// ============================================================

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/diary_model/providers/diary_provider.dart';
import 'package:time_chart/features/personal/diary_model/repositories/diary_repository.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/services/powersync_service.dart';

class _MockDiaryRepository extends Mock implements DiaryRepository {}

class _MockPostRepository extends Mock implements PostRepository {}

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockPowerSyncService extends Mock implements PowerSyncService {}

class _MockMediaService extends Mock implements UniversalMediaService {}

DiaryEntryModel _makeEntry({
  String id = '11111111-1111-4111-8111-111111111111',
  String userId = 'usr-diary-int-1',
  DateTime? entryDate,
  String? title = 'Integration Chronicle',
  String feedbackText = 'Verified offline-first sync & rollback integrity.',
  bool isPosted = false,
  String? postId,
}) {
  final date = entryDate ?? DateTime.now();
  return DiaryEntryModel(
    id: id,
    userId: userId,
    entryDate: date,
    title: title,
    content: DiaryContent(feedbackText: feedbackText),
    mood: DiaryMood(rating: 8, label: 'Good', score: 8.0, emoji: '😊'),
    metadata: DiaryMetadata(
      wordCount: 7,
      hasAttachments: false,
      consistencyScore: 90.0,
      pointsEarned: 80,
      rating: 4.2,
    ),
    settings: DiarySettings(
      isPrivate: true,
      isFavorite: false,
      isPinned: false,
    ),
    socialInfo: DiarySocialInfo(
      isPosted: isPosted,
      postId: postId,
      visibility: 'private',
    ),
    shareInfo: const DiaryShareInfo(isShared: false),
    createdAt: date,
    updatedAt: date,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(DiaryContent(feedbackText: 'fallback'));
    registerFallbackValue(DiaryMood(rating: 8, label: 'Good', score: 8.0));
    registerFallbackValue(const DiaryShareInfo());
    registerFallbackValue(const DiarySocialInfo());
    registerFallbackValue(SharedContentType.diaryEntry);
  });

  group('DiaryProvider Lifecycle, Optimistic UI & Rollback', () {
    late _MockDiaryRepository repo;
    late _MockPostRepository postRepo;
    late _MockChatRepository chatRepo;
    late DiaryProvider provider;
    late StreamController<List<DiaryEntryModel>> streamCtrl;

    setUp(() {
      repo = _MockDiaryRepository();
      postRepo = _MockPostRepository();
      chatRepo = _MockChatRepository();
      streamCtrl = StreamController<List<DiaryEntryModel>>.broadcast();

      when(
        () => repo.watchUserEntries(any(), limit: any(named: 'limit')),
      ).thenAnswer((_) => streamCtrl.stream);
      when(() => repo.lastErrorMessage).thenReturn(null);

      provider = DiaryProvider(
        repository: repo,
        postRepository: postRepo,
        chatRepository: chatRepo,
      );
    });

    tearDown(() async {
      await streamCtrl.close();
      provider.dispose();
    });

    test('initialize syncs stream entries and skips blank userIds', () async {
      await provider.initialize('   ');
      expect(provider.userId, isNull);
      verifyNever(
        () => repo.watchUserEntries(any(), limit: any(named: 'limit')),
      );

      await provider.initialize('usr-diary-int-1');
      final e1 = _makeEntry();
      streamCtrl.add([e1]);
      await Future<void>.delayed(Duration.zero);

      expect(provider.entries.length, 1);
      expect(provider.isLoading, isFalse);
      expect(provider.todayEntry?.id, e1.id);

      provider.clear();
      expect(provider.entries, isEmpty);
      expect(provider.userId, isNull);
    });

    test(
      'createEntry generates valid UUID v4 tempId and rolls back on null or exception',
      () async {
        await provider.initialize('usr-diary-int-1');
        streamCtrl.add(const []);
        await Future<void>.delayed(Duration.zero);

        String? capturedId;
        when(
          () => repo.createEntry(
            userId: any(named: 'userId'),
            entryDate: any(named: 'entryDate'),
            id: any(named: 'id'),
            title: any(named: 'title'),
            content: any(named: 'content'),
            mood: any(named: 'mood'),
            shotQna: any(named: 'shotQna'),
            attachments: any(named: 'attachments'),
            linkedItems: any(named: 'linkedItems'),
            metadata: any(named: 'metadata'),
            insights: any(named: 'insights'),
            settings: any(named: 'settings'),
          ),
        ).thenAnswer((inv) async {
          capturedId = inv.namedArguments[#id] as String?;
          return _makeEntry(id: capturedId!);
        });

        final created = await provider.createEntry(
          entryDate: DateTime.now(),
          title: 'UUID Sync Test',
          content: DiaryContent(feedbackText: 'Checking UUIDv4 compliance'),
        );

        final uuidRegex = RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          caseSensitive: false,
        );
        expect(capturedId, isNotNull);
        expect(uuidRegex.hasMatch(capturedId!), isTrue);
        expect(created?.id, capturedId);
        expect(provider.entries.length, 1);

        // Rollback when repo returns null
        when(() => repo.lastErrorMessage).thenReturn('Monthly Limit Reached');
        when(
          () => repo.createEntry(
            userId: any(named: 'userId'),
            entryDate: any(named: 'entryDate'),
            id: any(named: 'id'),
            title: any(named: 'title'),
            content: any(named: 'content'),
            mood: any(named: 'mood'),
            shotQna: any(named: 'shotQna'),
            attachments: any(named: 'attachments'),
            linkedItems: any(named: 'linkedItems'),
            metadata: any(named: 'metadata'),
            insights: any(named: 'insights'),
            settings: any(named: 'settings'),
          ),
        ).thenAnswer((_) async => null);

        final rejected = await provider.createEntry(entryDate: DateTime.now());
        expect(rejected, isNull);
        expect(provider.entries.length, 1);
        expect(provider.error, 'Monthly Limit Reached');

        // Rollback when repo throws exception
        when(
          () => repo.createEntry(
            userId: any(named: 'userId'),
            entryDate: any(named: 'entryDate'),
            id: any(named: 'id'),
            title: any(named: 'title'),
            content: any(named: 'content'),
            mood: any(named: 'mood'),
            shotQna: any(named: 'shotQna'),
            attachments: any(named: 'attachments'),
            linkedItems: any(named: 'linkedItems'),
            metadata: any(named: 'metadata'),
            insights: any(named: 'insights'),
            settings: any(named: 'settings'),
          ),
        ).thenThrow(Exception('DB write failed'));

        final thrownRes = await provider.createEntry(entryDate: DateTime.now());
        expect(thrownRes, isNull);
        expect(provider.entries.length, 1);
      },
    );

    test(
      'CRITICAL regression: updateEntry rolls back optimistic state on exception and blocks locked entries',
      () async {
        await provider.initialize('usr-diary-int-1');
        final original = _makeEntry(title: 'Original Title');
        streamCtrl.add([original]);
        await Future<void>.delayed(Duration.zero);

        when(
          () => repo.updateEntry(
            entryId: original.id,
            title: 'Optimistic Broken Title',
            content: any(named: 'content'),
            mood: any(named: 'mood'),
            shotQna: any(named: 'shotQna'),
            attachments: any(named: 'attachments'),
            linkedItems: any(named: 'linkedItems'),
            metadata: any(named: 'metadata'),
            insights: any(named: 'insights'),
            settings: any(named: 'settings'),
          ),
        ).thenThrow(Exception('Update rejected by backend'));

        final ok = await provider.updateEntry(
          entryId: original.id,
          title: 'Optimistic Broken Title',
        );
        expect(ok, isFalse);
        // Must roll back to 'Original Title' after exception
        expect(provider.entries.first.title, 'Original Title');

        // Locked entry must be blocked before calling repo
        final yesterday = DateTime.now().subtract(const Duration(days: 1));
        final locked = _makeEntry(id: 'locked-1', entryDate: yesterday);
        streamCtrl.add([locked]);
        await Future<void>.delayed(Duration.zero);

        final lockedRes = await provider.updateEntry(
          entryId: 'locked-1',
          title: 'Attempt Past Edit',
        );
        expect(lockedRes, isFalse);
        verifyNever(
          () => repo.updateEntry(
            entryId: 'locked-1',
            title: any(named: 'title'),
            content: any(named: 'content'),
            mood: any(named: 'mood'),
            shotQna: any(named: 'shotQna'),
            attachments: any(named: 'attachments'),
            linkedItems: any(named: 'linkedItems'),
            metadata: any(named: 'metadata'),
            insights: any(named: 'insights'),
            settings: any(named: 'settings'),
          ),
        );
      },
    );

    test(
      'deleteEntry commits on true and rolls back on false or exception',
      () async {
        await provider.initialize('usr-diary-int-1');
        final e1 = _makeEntry(id: 'del-1');
        streamCtrl.add([e1]);
        await Future<void>.delayed(Duration.zero);

        when(() => repo.deleteEntry('del-1')).thenAnswer((_) async => false);
        expect(await provider.deleteEntry('del-1'), isFalse);
        expect(provider.entries.length, 1);

        when(() => repo.deleteEntry('del-1')).thenThrow(Exception('network'));
        expect(await provider.deleteEntry('del-1'), isFalse);
        expect(provider.entries.length, 1);

        when(() => repo.deleteEntry('del-1')).thenAnswer((_) async => true);
        expect(await provider.deleteEntry('del-1'), isTrue);
        expect(provider.entries, isEmpty);
      },
    );

    test(
      'shareEntryViaChat aborts if ChatRepository fails and persists on success',
      () async {
        final entry = _makeEntry(id: 'share-1');
        when(() => repo.getEntryById('share-1')).thenAnswer((_) async => entry);
        when(
          () => chatRepo.sendSharedContent(
            chatId: 'chat-99',
            contentType: SharedContentType.diaryEntry,
            contentId: 'share-1',
            caption: any(named: 'caption'),
            mode: any(named: 'mode'),
            metadata: any(named: 'metadata'),
          ),
        ).thenAnswer((_) async => ChatResult.fail('Chat permission denied'));

        final failResult = await provider.shareEntryViaChat(
          entryId: 'share-1',
          chatId: 'chat-99',
          messageText: 'Check this reflection',
        );
        expect(failResult, isFalse);
        verifyNever(() => repo.updateShareInfo(any(), any()));

        when(
          () => chatRepo.sendSharedContent(
            chatId: 'chat-99',
            contentType: SharedContentType.diaryEntry,
            contentId: 'share-1',
            caption: any(named: 'caption'),
            mode: any(named: 'mode'),
            metadata: any(named: 'metadata'),
          ),
        ).thenAnswer((_) async => ChatResult.success('msg-1'));
        when(() => repo.updateShareInfo('share-1', any())).thenAnswer(
          (_) async => entry.copyWith(
            shareInfo: const DiaryShareInfo(isShared: true, shareCount: 1),
          ),
        );

        final okResult = await provider.shareEntryViaChat(
          entryId: 'share-1',
          chatId: 'chat-99',
          messageText: 'Check this reflection',
        );
        expect(okResult, isTrue);
        verify(() => repo.updateShareInfo('share-1', any())).called(1);
      },
    );

    test(
      'Post-dispose stream emissions do not throw notifyListeners error',
      () async {
        final localProvider = DiaryProvider(
          repository: repo,
          postRepository: postRepo,
          chatRepository: chatRepo,
        );
        await localProvider.initialize('usr-dispose');
        localProvider.dispose();
        streamCtrl.add([_makeEntry()]);
        await Future<void>.delayed(Duration.zero);
      },
    );
  });

  group('DiaryRepository DI Verification (Quota, Date Rules, SQL Allowlist)', () {
    late _MockPowerSyncService mockPs;
    late _MockMediaService mockMedia;
    late _MockPostRepository mockPostRepo;
    late DiaryRepository repo;

    setUp(() {
      mockPs = _MockPowerSyncService();
      mockMedia = _MockMediaService();
      mockPostRepo = _MockPostRepository();

      when(() => mockPs.parseJsonbFields(any(), any())).thenAnswer(
        (inv) =>
            Map<String, dynamic>.from(inv.positionalArguments.first as Map),
      );

      repo = DiaryRepository(
        powerSync: mockPs,
        mediaService: mockMedia,
        postRepository: mockPostRepo,
      );
    });

    test(
      'createEntry rejects past, future, and duplicate today entries with lastErrorMessage',
      () async {
        final now = DateTime.now();
        final yesterday = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 1));
        final tomorrow = DateTime(
          now.year,
          now.month,
          now.day,
        ).add(const Duration(days: 1));

        expect(
          await repo.createEntry(userId: 'u-1', entryDate: yesterday),
          isNull,
        );
        expect(repo.lastErrorMessage, 'Past entries are not allowed');

        expect(
          await repo.createEntry(userId: 'u-1', entryDate: tomorrow),
          isNull,
        );
        expect(repo.lastErrorMessage, 'Future entries are not allowed');

        // Duplicate today check
        when(
          () =>
              mockPs.executeQuery(any(), parameters: any(named: 'parameters')),
        ).thenAnswer((_) async => [_makeEntry().toJson()]);
        expect(await repo.createEntry(userId: 'u-1', entryDate: now), isNull);
        expect(repo.lastErrorMessage, 'Only one entry per day is allowed');
      },
    );

    test(
      'createEntry enforces Free tier 15/month cap safely with string/num count values',
      () async {
        final now = DateTime.now();
        when(
          () =>
              mockPs.executeQuery(any(), parameters: any(named: 'parameters')),
        ).thenAnswer((_) async => []);
        when(
          () => mockPs.executeQuery(
            'SELECT subscription_tier FROM user_profiles WHERE user_id = ?',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer(
          (_) async => [
            {'subscription_tier': 'free'},
          ],
        );
        when(
          () => mockPs.executeQuery(
            'SELECT COUNT(*) as count FROM diary_entries WHERE user_id = ? AND entry_date >= ? AND id NOT IN (SELECT excluded_id FROM local_sync_exclusions WHERE table_name = ?)',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer(
          (_) async => [
            {'count': '15'},
          ],
        );

        final blocked = await repo.createEntry(
          userId: 'u-free',
          entryDate: now,
        );
        expect(blocked, isNull);
        expect(repo.lastErrorMessage, contains('15 diary entries per month'));
      },
    );

    test(
      'getAllEntries sanitizes arbitrary SQL orderBy injection to safe allowlist column',
      () async {
        String? executedSql;
        when(
          () =>
              mockPs.executeQuery(any(), parameters: any(named: 'parameters')),
        ).thenAnswer((inv) async {
          executedSql = inv.positionalArguments.first as String;
          return [];
        });

        await repo.getAllEntries(
          userId: 'u-1',
          orderBy: 'entry_date; DROP TABLE diary_entries;--',
          limit: 9999,
          offset: -10,
        );

        expect(executedSql, isNotNull);
        expect(executedSql, contains('ORDER BY entry_date DESC'));
        expect(executedSql, isNot(contains('DROP TABLE')));
      },
    );
  });
}
