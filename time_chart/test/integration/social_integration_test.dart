// ============================================================
// FILE: test/integration/social_integration_test.dart
// PURPOSE: Isolated offline integration tests for Social module
//   repositories and providers (using mocktail mocks for PowerSync
//   & Supabase so ZERO network or production DB calls occur).
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'package:time_chart/features/social/comments/repositories/comment_repository.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import 'package:time_chart/features/social/follow/repositories/follow_repository.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/features/social/reactions/providers/reaction_provider.dart';
import 'package:time_chart/features/social/reactions/repositories/reaction_repository.dart';
import 'package:time_chart/features/social/saves/repositories/save_repository.dart';
import 'package:time_chart/features/social/stories/repositories/action_story_repository.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/repositories/post_view_repository.dart';
import 'package:time_chart/services/powersync_service.dart';

class _MockPowerSyncService extends Mock implements PowerSyncService {}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

class _MockUser extends Mock implements User {}

class _MockPostRepo extends Mock implements PostRepository {}

class _MockCommentRepo extends Mock implements CommentRepository {}

class _MockFollowRepo extends Mock implements FollowRepository {}

class _MockReactionRepo extends Mock implements ReactionRepository {}

class _MockPostViewRepo extends Mock implements PostViewRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(PostVisibility.public);
    registerFallbackValue(PostType.article);
    registerFallbackValue(FollowRelationship.follow);
    registerFallbackValue(CommentSortBy.top);
  });

  late _MockPowerSyncService mockPowerSync;
  late _MockSupabaseClient mockSupabase;
  late _MockGoTrueClient mockAuth;
  late _MockUser mockUser;

  const currentUid = '11111111-1111-4111-8111-111111111111';
  const otherUid = '22222222-2222-4222-8222-222222222222';

  setUp(() {
    mockPowerSync = _MockPowerSyncService();
    mockSupabase = _MockSupabaseClient();
    mockAuth = _MockGoTrueClient();
    mockUser = _MockUser();

    when(() => mockSupabase.auth).thenReturn(mockAuth);
    when(() => mockAuth.currentUser).thenReturn(mockUser);
    when(() => mockUser.id).thenReturn(currentUid);

    when(() => mockPowerSync.isOnline).thenReturn(false);
    when(() => mockPowerSync.isInitialized).thenReturn(true);
    when(() => mockPowerSync.currentUserId).thenReturn(currentUid);
    when(() => mockPowerSync.waitForReady()).thenAnswer((_) async {});
    when(() => mockPowerSync.execute(any(), any())).thenAnswer((_) async {});
  });

  group('Repository Query & RLS Ownership Guards', () {
    test(
      'FollowRepository uses parameterized LOWER LIKE queries instead of ILIKE',
      () async {
        final followRepo = FollowRepository(
          powerSync: mockPowerSync,
          supabase: mockSupabase,
        );

        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((inv) async {
          final sql = inv.positionalArguments[0] as String;
          expect(sql, contains('LOWER(up.username) LIKE LOWER(?)'));
          expect(sql, isNot(contains('ILIKE')));
          final params = inv.namedArguments[#parameters] as List<Object?>;
          expect(params, contains('%alice%'));
          return [
            {
              'follow_id': 'f1',
              'user_id': otherUid,
              'username': 'alice',
              'display_name': 'Alice',
              'followed_at': '2026-11-25T10:00:00Z',
              'is_following_back': 1,
              'is_mutual': 1,
            },
          ];
        });

        final followers = await followRepo.getFollowers(
          userId: currentUid,
          search: 'alice',
        );
        expect(followers.users.length, equals(1));
        expect(followers.users.first.username, equals('alice'));
      },
    );

    test(
      'SaveRepository searchSavedPosts avoids invalid content_type column and uses LOWER LIKE',
      () async {
        final saveRepo = SaveRepository(
          powerSync: mockPowerSync,
          supabase: mockSupabase,
        );

        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((inv) async {
          final sql = inv.positionalArguments[0] as String;
          expect(sql, isNot(contains('p.content_type')));
          expect(sql, contains('LIKE LOWER(?)'));
          expect(sql, isNot(contains('ILIKE')));
          return [];
        });

        final results = await saveRepo.searchSavedPosts(
          query: 'flutter',
          collectionName: 'Study',
        );
        expect(results, isEmpty);
      },
    );

    test(
      'CommentRepository blocks offline cross-user mutations to protect PowerSync upload queue',
      () async {
        final commentRepo = CommentRepository(
          powerSync: mockPowerSync,
          supabase: mockSupabase,
        );

        when(
          () => mockPowerSync.querySingle(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer(
          (_) async => {
            'id': 'c-other',
            'user_id': otherUid,
            'post_author_id': otherUid,
            'is_pinned': 0,
            'liked_by_users': '[]',
            'disliked_by_users': '[]',
            'reactions_count': '{}',
          },
        );

        final delRes = await commentRepo.deleteComment(commentId: 'c-other');
        final pinRes = await commentRepo.togglePinComment(commentId: 'c-other');
        final hideRes = await commentRepo.toggleHideComment(
          commentId: 'c-other',
        );
        final likeOk = await commentRepo.likeComment('c-other');
        final dislikeOk = await commentRepo.dislikeComment('c-other');

        expect(delRes.success, isFalse);
        expect(pinRes.success, isFalse);
        expect(hideRes.success, isFalse);
        expect(likeOk, isFalse);
        expect(dislikeOk, isFalse);
        verifyNever(() => mockPowerSync.update(any(), any(), any()));
      },
    );

    test(
      'ActionStoryRepository rejects non-owner deleteStory and scopes cleanupExpiredStories to ownUid',
      () async {
        final storyRepo = ActionStoryRepository(
          powerSync: mockPowerSync,
          supabase: mockSupabase,
        );

        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((inv) async {
          final sql = inv.positionalArguments[0] as String;
          if (sql.contains('SELECT user_id, media FROM posts WHERE id = ?')) {
            return [
              {'user_id': otherUid, 'media': '[]'},
            ];
          }
          // cleanupExpiredStories query must filter strictly by user_id = ?
          expect(sql, contains('WHERE user_id = ?'));
          return [];
        });

        final deleted = await storyRepo.deleteStory('st-other');
        expect(deleted, isFalse);
        verifyNever(() => mockPowerSync.delete(any(), any()));

        await storyRepo.cleanupExpiredStories();
        verifyNever(() => mockPowerSync.execute(any(), any()));
      },
    );

    test(
      'PostRepository scopes legacy repair & pin updates strictly to own user_id',
      () async {
        final postRepo = PostRepository(
          powerSync: mockPowerSync,
          supabase: mockSupabase,
        );

        await postRepo.repairLegacyTextPostsWithMedia();
        verify(
          () => mockPowerSync.execute(
            any(that: contains('WHERE user_id = ?')),
            [currentUid],
          ),
        ).called(1);

        final pinned = await postRepo.togglePinPost('post-own', true);
        expect(pinned, isTrue);
        verify(
          () => mockPowerSync.execute(
            any(that: contains('WHERE id = ? AND user_id = ?')),
            any(
              that: containsAllInOrder([
                1,
                isA<String>(),
                'post-own',
                currentUid,
              ]),
            ),
          ),
        ).called(1);
      },
    );
  });

  group('Provider Optimistic Rollback, Sync & Pagination Contracts', () {
    test(
      'PostProvider deletePost rolls back state & returns false on repository failure',
      () async {
        final mockPostRepo = _MockPostRepo();
        final provider = PostProvider(
          repository: mockPostRepo,
          supabase: mockSupabase,
        );
        final sample = PostModel(
          id: 'p-rollback',
          userId: currentUid,
          postType: PostType.article,
          caption: 'Should roll back on error',
          media: const PostMediaList(),
          publishedAt: DateTime.utc(2026, 11, 25),
        );

        when(
          () => mockPostRepo.createPost(
            userId: any(named: 'userId'),
            id: any(named: 'id'),
            postType: any(named: 'postType'),
            caption: any(named: 'caption'),
            media: any(named: 'media'),
            visibility: any(named: 'visibility'),
            articleData: any(named: 'articleData'),
            pollData: any(named: 'pollData'),
            durationSeconds: any(named: 'durationSeconds'),
            thumbnailUrl: any(named: 'thumbnailUrl'),
            adData: any(named: 'adData'),
            includeCalendar: any(named: 'includeCalendar'),
            isPinned: any(named: 'isPinned'),
            sourceType: any(named: 'sourceType'),
            sourceId: any(named: 'sourceId'),
            repostedByUsername: any(named: 'repostedByUsername'),
          ),
        ).thenAnswer((_) async => sample);
        when(
          () => mockPostRepo.deletePost('p-rollback'),
        ).thenAnswer((_) async => false);

        final created = await provider.createPost(
          userId: currentUid,
          postType: PostType.article,
          caption: 'Should roll back on error',
        );
        expect(created, isNotNull);
        expect(provider.feedPosts.length, equals(1));

        final deleted = await provider.deletePost('p-rollback');
        expect(deleted, isFalse);
        expect(provider.feedPosts.length, equals(1));
        expect(provider.getPostById('p-rollback'), isNotNull);
      },
    );

    test(
      'PostProvider votePoll propagates bool success/failure cleanly',
      () async {
        final mockPostRepo = _MockPostRepo();
        final provider = PostProvider(
          repository: mockPostRepo,
          supabase: mockSupabase,
        );

        when(
          () => mockPostRepo.votePoll(postId: 'poll-1', optionId: 'opt-1'),
        ).thenAnswer((_) async => false);
        expect(
          await provider.votePoll(postId: 'poll-1', optionId: 'opt-1'),
          isFalse,
        );

        when(
          () => mockPostRepo.votePoll(postId: 'poll-1', optionId: 'opt-2'),
        ).thenAnswer((_) async => true);
        when(
          () => mockPostRepo.getPostById('poll-1'),
        ).thenAnswer((_) async => null);
        expect(
          await provider.votePoll(postId: 'poll-1', optionId: 'opt-2'),
          isTrue,
        );
      },
    );

    test(
      'CommentProvider rolls back optimistic likeComment when repository returns false',
      () async {
        final mockCommentRepo = _MockCommentRepo();
        final provider = CommentProvider(repository: mockCommentRepo);
        final initialComment = CommentModel(
          id: 'c-1',
          postId: 'post-1',
          userId: otherUid,
          content: 'Nice work!',
          reactionsCountRaw: const {'like': 2, 'dislike': 0},
          createdAt: DateTime.utc(2026, 11, 25),
          updatedAt: DateTime.utc(2026, 11, 25),
        );

        when(
          () => mockCommentRepo.fetchPostCommentsFromServer(
            postId: 'post-1',
            sortBy: CommentSortBy.top,
            offset: 0,
            limit: any(named: 'limit'),
            parentCommentId: any(named: 'parentCommentId'),
          ),
        ).thenAnswer(
          (_) async => CommentsList(
            postId: 'post-1',
            comments: [initialComment],
            totalCount: 1,
          ),
        );
        when(
          () => mockCommentRepo.likeComment('c-1'),
        ).thenAnswer((_) async => false);

        await provider.loadComments(postId: 'post-1', refresh: true);
        await provider.likeComment(postId: 'post-1', commentId: 'c-1');

        final after = provider.getCommentsList('post-1').comments.first;
        expect(after.likesCount, equals(2));
        expect(after.isLikedByMe, isFalse);
      },
    );

    test(
      'FollowProvider clearCache resets blocked users & PostViewProvider paginates story viewers with offset',
      () async {
        final mockFollowRepo = _MockFollowRepo();
        final followProvider = FollowProvider(repository: mockFollowRepo);

        when(() => mockFollowRepo.getBlockedUsers()).thenAnswer(
          (_) async => [
            FollowingUser(
              followId: 'blk-1',
              userId: otherUid,
              username: 'blocked_user',
              followedAt: DateTime.utc(2026, 11, 25),
            ),
          ],
        );
        await followProvider.loadBlockedUsers(refresh: true);
        expect(followProvider.blockedUsers.length, equals(1));
        followProvider.clearCache();
        expect(followProvider.blockedUsers, isEmpty);

        final mockViewRepo = _MockPostViewRepo();
        final viewProvider = PostViewProvider(repository: mockViewRepo);
        when(
          () => mockViewRepo.getStoryViewers(storyId: 'st-1', offset: 0),
        ).thenAnswer(
          (_) async => StoryViewersListModel(
            storyId: 'st-1',
            totalCount: 2,
            hasMore: true,
            viewers: [
              StoryViewer(
                viewerUserId: 'v-1',
                viewerUsername: 'viewer1',
                viewedAt: DateTime.utc(2026, 11, 25),
              ),
            ],
          ),
        );
        when(
          () => mockViewRepo.getStoryViewers(storyId: 'st-1', offset: 1),
        ).thenAnswer(
          (_) async => StoryViewersListModel(
            storyId: 'st-1',
            totalCount: 2,
            hasMore: false,
            viewers: [
              StoryViewer(
                viewerUserId: 'v-2',
                viewerUsername: 'viewer2',
                viewedAt: DateTime.utc(2026, 11, 25),
              ),
            ],
          ),
        );

        await viewProvider.loadStoryViewers(storyId: 'st-1', refresh: true);
        await viewProvider.loadMoreStoryViewers('st-1');
        expect(viewProvider.getStoryViewers('st-1')?.viewers.length, equals(2));

        viewProvider.reset();
        expect(viewProvider.getStoryViewers('st-1'), isNull);
      },
    );

    test(
      'ReactionProvider initializePostStatesBatch clears reaction when resolvedReaction is null',
      () async {
        final mockReactionRepo = _MockReactionRepo();
        final reactionProvider = ReactionProvider(repository: mockReactionRepo);

        reactionProvider.initializePostState(
          postId: 'p-1',
          reactionsCount: const {'total': 1, 'like': 1},
          userReaction: 'like',
        );
        expect(reactionProvider.hasReactedToPost('p-1'), isTrue);

        when(
          () => mockReactionRepo.batchGetUserReactions(['p-1']),
        ).thenAnswer((_) async => {});

        await reactionProvider.initializePostStatesBatch(['p-1']);
        expect(reactionProvider.hasReactedToPost('p-1'), isFalse);
        expect(
          reactionProvider.getPostReactionState('p-1').currentReaction,
          isNull,
        );
      },
    );
  });
}
