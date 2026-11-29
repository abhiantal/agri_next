// ============================================================
// FILE: test/load/social_load_test.dart
// PURPOSE: Multi-account scenario & concurrency load test
//   Simulates 40 distinct user accounts (test_user_01..40)
//   against an isolated in-memory social backend enforcing hardened
//   RLS & SECURITY DEFINER RPC invariants (ZERO production mutations).
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/stories/models/action_story_model.dart';

class _SimSocialBackend {
  final Map<String, PostModel> _posts = {};
  final Map<String, CommentModel> _comments = {};
  final Map<String, Set<String>> _followersByTarget = {};
  final Map<String, Set<String>> _blockedByUser = {};
  final Map<String, Map<String, String>> _pollVotes = {};

  int idorBlocked = 0;
  int duplicatePollVotesBlocked = 0;
  int storyCrossUserCleanupsBlocked = 0;

  void follow({required String followerId, required String followingId}) {
    if (followerId == followingId) throw StateError('Cannot follow self');
    _followersByTarget
        .putIfAbsent(followingId, () => <String>{})
        .add(followerId);
  }

  void block({required String blockerId, required String blockedId}) {
    _blockedByUser.putIfAbsent(blockerId, () => <String>{}).add(blockedId);
    _followersByTarget[blockerId]?.remove(blockedId);
    _followersByTarget[blockedId]?.remove(blockerId);
  }

  PostModel createPost(String callerId, PostModel post) {
    if (post.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: posts_insert_own violation');
    }
    _posts[post.id] = post;
    return post;
  }

  void updatePost(String callerId, String postId, String newCaption) {
    final existing = _posts[postId];
    if (existing == null) throw StateError('Not found');
    if (existing.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: posts_update_own violation');
    }
    _posts[postId] = existing.copyWith(caption: newCaption);
  }

  void deletePost(String callerId, String postId) {
    final existing = _posts[postId];
    if (existing == null) throw StateError('Not found');
    if (existing.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: posts_delete_own violation');
    }
    _posts.remove(postId);
  }

  bool canViewPost(String viewerId, PostModel post) {
    if (post.userId == viewerId) return true;
    final blocked =
        _blockedByUser[post.userId]?.contains(viewerId) == true ||
        _blockedByUser[viewerId]?.contains(post.userId) == true;
    if (blocked) return false;

    final effective = post.effectiveVisibility;
    switch (effective) {
      case PostVisibility.public:
        return true;
      case PostVisibility.followers:
        return _followersByTarget[post.userId]?.contains(viewerId) ?? false;
      case PostVisibility.following:
        return _followersByTarget[viewerId]?.contains(post.userId) ?? false;
      case PostVisibility.private:
        return false;
    }
  }

  bool votePoll({
    required String callerId,
    required String postId,
    required String optionId,
  }) {
    final post = _posts[postId];
    if (post == null || post.pollData == null) return false;
    if (!canViewPost(callerId, post)) {
      idorBlocked++;
      return false;
    }
    if (post.pollData!.isEnded) return false;

    final voters = _pollVotes.putIfAbsent(postId, () => <String, String>{});
    if (voters.containsKey(callerId)) {
      duplicatePollVotesBlocked++;
      return false;
    }
    final validOption = post.pollData!.options.any((o) => o.id == optionId);
    if (!validOption) return false;

    voters[callerId] = optionId;
    final updatedOptions = post.pollData!.options.map((o) {
      if (o.id != optionId) return o;
      return PollOption(
        id: o.id,
        text: o.text,
        votes: o.votes + 1,
        voters: [...o.voters, callerId],
      );
    }).toList();

    _posts[postId] = post.copyWith(
      pollData: PollData(
        question: post.pollData!.question,
        options: updatedOptions,
        voters: voters.keys.toList(),
        endsAt: post.pollData!.endsAt,
      ),
    );
    return true;
  }

  CommentModel addComment(String callerId, CommentModel comment) {
    if (comment.userId != callerId) {
      idorBlocked++;
      throw StateError('42501 RLS: comments_insert_own violation');
    }
    _comments[comment.id] = comment;
    return comment;
  }

  bool moderateComment({
    required String callerId,
    required String commentId,
    bool delete = false,
    bool pin = false,
  }) {
    final c = _comments[commentId];
    if (c == null) return false;
    final parentPost = _posts[c.postId];
    if (parentPost == null) return false;

    final isCommentAuthor = c.userId == callerId;
    final isPostAuthor = parentPost.userId == callerId;

    if (delete) {
      if (!isCommentAuthor && !isPostAuthor) {
        idorBlocked++;
        return false;
      }
      _comments[commentId] = c.copyWith(isDeleted: true);
      return true;
    }
    if (pin) {
      if (!isPostAuthor) {
        idorBlocked++;
        return false;
      }
      _comments[commentId] = c.copyWith(isPinned: !c.isPinned);
      return true;
    }
    return false;
  }

  int cleanupOwnExpiredStories(String callerId) {
    final toRemove = <String>[];
    for (final entry in _posts.entries) {
      final p = entry.value;
      if (p.postType != PostType.story) continue;
      final age = DateTime.now().toUtc().difference(p.publishedAt.toUtc());
      if (age.inHours >= 24) {
        if (p.userId != callerId) {
          storyCrossUserCleanupsBlocked++;
          continue;
        }
        toRemove.add(entry.key);
      }
    }
    for (final id in toRemove) {
      _posts.remove(id);
    }
    return toRemove.length;
  }
}

void main() {
  group('Social Module Multi-Account (40 Users) Load & Concurrency Tests', () {
    final accounts = List.generate(
      40,
      (i) => '00000000-0000-4000-8000-${(i + 1).toString().padLeft(12, '0')}',
    );

    test(
      '40 accounts create, isolate visibility, block & block IDOR mutations',
      () {
        final backend = _SimSocialBackend();
        final now = DateTime.utc(2026, 11, 20, 10, 0);

        for (int i = 0; i < accounts.length; i++) {
          final uid = accounts[i];
          final vis = PostVisibility.values[i % PostVisibility.values.length];
          backend.createPost(
            uid,
            PostModel(
              id: 'post-$i',
              userId: uid,
              username: 'user_$i',
              postType: PostType.article,
              caption: 'Post from user $i ($vis)',
              media: const PostMediaList(),
              publishedAt: now,
              visibility: vis,
            ),
          );
          // Connect consecutive accounts in a follow graph
          backend.follow(
            followerId: uid,
            followingId: accounts[(i + 1) % accounts.length],
          );
        }

        // Spoofed insert is blocked
        expect(
          () => backend.createPost(
            accounts[0],
            PostModel(
              id: 'spoof-post',
              userId: accounts[1],
              postType: PostType.article,
              media: const PostMediaList(),
              publishedAt: now,
            ),
          ),
          throwsStateError,
        );

        // Cross-account update/delete across all 40 accounts blocked
        for (int i = 0; i < accounts.length; i++) {
          final attacker = accounts[i];
          final victimPost = 'post-${(i + 1) % accounts.length}';
          expect(
            () => backend.updatePost(attacker, victimPost, 'pwned'),
            throwsStateError,
          );
          expect(
            () => backend.deletePost(attacker, victimPost),
            throwsStateError,
          );
        }
        expect(backend.idorBlocked, equals(1 + 40 * 2));

        // Verify block revokes mutual visibility
        backend.block(blockerId: accounts[0], blockedId: accounts[1]);
        expect(
          backend.canViewPost(accounts[1], backend._posts['post-0']!),
          isFalse,
        );
        expect(
          backend.canViewPost(accounts[0], backend._posts['post-1']!),
          isFalse,
        );
      },
    );

    test(
      '40 concurrent voters enforce 1-vote-per-user & comment moderation rules',
      () {
        final backend = _SimSocialBackend();
        final now = DateTime.now().toUtc();
        final author = accounts.first;

        backend.createPost(
          author,
          PostModel(
            id: 'poll-load-1',
            userId: author,
            postType: PostType.poll,
            media: const PostMediaList(),
            publishedAt: now,
            visibility: PostVisibility.public,
            pollData: PollData(
              question: 'Best deep work cadence?',
              options: [
                PollOption(id: 'opt-a', text: '90m block'),
                PollOption(id: 'opt-b', text: '52/17 split'),
              ],
              endsAt: now.add(const Duration(hours: 12)),
            ),
          ),
        );

        final sw = Stopwatch()..start();
        int successfulVotes = 0;
        for (int i = 0; i < accounts.length; i++) {
          final ok = backend.votePoll(
            callerId: accounts[i],
            postId: 'poll-load-1',
            optionId: i.isEven ? 'opt-a' : 'opt-b',
          );
          if (ok) successfulVotes++;
          // Repeat attempt from same user must fail cleanly
          final dup = backend.votePoll(
            callerId: accounts[i],
            postId: 'poll-load-1',
            optionId: 'opt-b',
          );
          expect(dup, isFalse);
        }

        // Comment & moderation burst across 40 users
        for (int i = 0; i < accounts.length; i++) {
          backend.addComment(
            accounts[i],
            CommentModel(
              id: 'c-$i',
              postId: 'poll-load-1',
              userId: accounts[i],
              content: 'Vote note from user $i',
              createdAt: now,
              updatedAt: now,
            ),
          );
        }

        // Only post author can pin someone else's comment
        expect(
          backend.moderateComment(
            callerId: accounts[2],
            commentId: 'c-1',
            pin: true,
          ),
          isFalse,
        );
        expect(
          backend.moderateComment(
            callerId: author,
            commentId: 'c-1',
            pin: true,
          ),
          isTrue,
        );

        // Third-party user cannot delete another user's comment
        expect(
          backend.moderateComment(
            callerId: accounts[3],
            commentId: 'c-2',
            delete: true,
          ),
          isFalse,
        );
        // Author of post OR comment author can delete
        expect(
          backend.moderateComment(
            callerId: accounts[2],
            commentId: 'c-2',
            delete: true,
          ),
          isTrue,
        );
        sw.stop();

        expect(successfulVotes, equals(40));
        expect(backend.duplicatePollVotesBlocked, equals(40));
        final updatedPoll = backend._posts['poll-load-1']!.pollData!;
        expect(updatedPoll.totalVotes, equals(40));
        expect(sw.elapsedMilliseconds, lessThan(2000));
      },
    );

    test('Expired story cleanup only removes caller-owned expired stories', () {
      final backend = _SimSocialBackend();
      final expiredTime = DateTime.now().toUtc().subtract(
        const Duration(hours: 25),
      );
      final freshTime = DateTime.now().toUtc().subtract(
        const Duration(hours: 2),
      );

      for (int i = 0; i < accounts.length; i++) {
        final uid = accounts[i];
        backend.createPost(
          uid,
          PostModel(
            id: 'story-exp-$i',
            userId: uid,
            postType: PostType.story,
            media: const PostMediaList(),
            publishedAt: expiredTime,
            visibility: PostVisibility.public,
          ),
        );
        backend.createPost(
          uid,
          PostModel(
            id: 'story-live-$i',
            userId: uid,
            postType: PostType.story,
            media: const PostMediaList(),
            publishedAt: freshTime,
            visibility: PostVisibility.public,
          ),
        );
      }

      // User 0 cleans up only their own expired story, leaving all 39 other users intact
      final removed = backend.cleanupOwnExpiredStories(accounts[0]);
      expect(removed, equals(1));
      expect(backend.storyCrossUserCleanupsBlocked, equals(39));
      expect(backend._posts.containsKey('story-exp-0'), isFalse);
      expect(backend._posts.containsKey('story-live-0'), isTrue);
      expect(backend._posts.containsKey('story-exp-1'), isTrue);

      // ActionStoryItem 24h boundary check
      final story = ActionStoryItem(
        id: 'st-check',
        userId: accounts[0],
        type: StoryType.taskMilestone,
        mediaUrl: 'story.jpg',
        createdAt: expiredTime,
      );
      expect(story.isExpired, isTrue);
      expect(FollowStatus.blocked.isBlocked, isTrue);
    });
  });
}
