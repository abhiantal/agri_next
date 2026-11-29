// ============================================================
// FILE: test/unit/social_unit_test.dart
// PURPOSE: Exhaustive offline unit tests for hardened Social module models,
//   serialization coercions, edge-case guards, and AppLinks deep links.
// ============================================================

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/saves/models/saves_model.dart';
import 'package:time_chart/features/social/stories/models/action_story_model.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';

void main() {
  group('PostModel & PollData Unit Tests', () {
    test('PostModel supports all 13 PostType variants and quota rules', () {
      expect(PostType.values.length, equals(13));
      expect(PostType.text, equals(PostType.article));

      for (final type in PostType.values) {
        final p = PostModel.fromJson({
          'id': 'p-${type.name}',
          'user_id': 'u-1',
          'post_type': type.name,
          'published_at': '2026-11-25T10:00:00Z',
        });
        expect(p.postType, equals(type));
      }

      // Legacy 'text' string normalizes to article
      final legacy = PostModel.fromJson({
        'id': 'p-legacy',
        'user_id': 'u-1',
        'post_type': 'text',
      });
      expect(legacy.postType, equals(PostType.article));

      expect(PostType.day_task.isBGDW, isTrue);
      expect(PostType.day_task.isCountedInDailyQuota, isFalse);
      expect(PostType.story.isCountedInDailyQuota, isFalse);
      expect(PostType.article.isCountedInDailyQuota, isTrue);
      expect(PostType.reel.isCountedInDailyQuota, isTrue);
    });

    test(
      'PostModel copyWith preserves sourceData and fromJson coerces num/String JSONB',
      () {
        final post = PostModel.fromJson({
          'id': 'p-jsonb',
          'user_id': 'u-1',
          'post_type': 'poll',
          'likes_count': 12.0,
          'comments_count': 3,
          'source_data': jsonEncode({
            'task_name': 'Ship hardening',
            'priority': 'high',
          }),
          'poll_data': jsonEncode({
            'question': 'Preferred schedule?',
            'options': [
              {
                'id': 1,
                'text': 'Morning',
                'votes': 4.0,
                'voters': ['u-1'],
              },
              {'id': 2, 'text': 'Evening', 'votes': 2, 'voters': []},
            ],
            'voters': {
              'items': ['u-1'],
            },
          }),
        });

        expect(post.likesCount, equals(12));
        expect(post.sourceData?['task_name'], equals('Ship hardening'));
        expect(post.pollData, isNotNull);
        expect(post.pollData!.options.first.id, equals('1'));
        expect(post.pollData!.options.first.votes, equals(4));
        expect(post.pollData!.hasUserVoted('u-1'), isTrue);

        final copied = post.copyWith(caption: 'Updated caption');
        expect(copied.caption, equals('Updated caption'));
        expect(copied.sourceData?['task_name'], equals('Ship hardening'));
        expect(copied.sourceData?['priority'], equals('high'));
      },
    );

    test(
      'AdData expiry automatically demotes effectiveVisibility to private',
      () {
        final expired = PostModel(
          id: 'ad-1',
          userId: 'u-ad',
          postType: PostType.advertisement,
          media: const PostMediaList(),
          publishedAt: DateTime.utc(2026, 11, 1),
          visibility: PostVisibility.public,
          adData: AdData(
            id: 'ad-d-1',
            title: 'Expired Promo',
            expiresAt: DateTime.now().toUtc().subtract(
              const Duration(minutes: 5),
            ),
          ),
        );

        expect(expired.isAdExpired, isTrue);
        expect(expired.effectiveVisibility, equals(PostVisibility.private));

        final active = expired.copyWith(
          adData: AdData(
            id: 'ad-d-2',
            title: 'Active Promo',
            expiresAt: DateTime.now().toUtc().add(const Duration(days: 3)),
          ),
        );
        expect(active.isAdExpired, isFalse);
        expect(active.effectiveVisibility, equals(PostVisibility.public));
      },
    );
  });

  group('FollowsModel Display Name & Serialization Unit Tests', () {
    test(
      'FollowingUser, FollowSuggestion & FollowRequest prioritize serverDisplayName',
      () {
        final following = FollowingUser.fromJson({
          'follow_id': 'f-1',
          'user_id': 'u-2',
          'username': 'dev_jane',
          'display_name': 'Jane Architect',
          'relationship': 'close_friend',
          'show_in_feed': 1,
          'followed_at': '2026-11-25T10:00:00Z',
          'is_mutual': 1,
        });
        expect(following.serverDisplayName, equals('Jane Architect'));
        expect(following.displayName, equals('Jane Architect'));
        expect(following.toJson()['display_name'], equals('Jane Architect'));
        expect(
          following.copyWith(serverDisplayName: 'Jane A.').displayName,
          equals('Jane A.'),
        );

        final suggestion = FollowSuggestion.fromJson({
          'user_id': 'u-3',
          'username': 'builder_sam',
          'display_name': 'Sam Builder',
          'mutual_followers_count': 4,
        });
        expect(suggestion.serverDisplayName, equals('Sam Builder'));
        expect(
          suggestion.copyWith(serverDisplayName: 'Sam B.').serverDisplayName,
          equals('Sam B.'),
        );

        final req = FollowRequest.fromJson({
          'id': 'req-1',
          'follower_id': 'u-4',
          'username': 'req_alex',
          'display_name': 'Alex Req',
          'created_at': '2026-11-25T10:00:00Z',
        });
        expect(req.followId, equals('req-1'));
        expect(req.userId, equals('u-4'));
        expect(req.displayName, equals('Alex Req'));

        const btn = FollowButtonState(targetUserId: 'u-2', isFollowing: true);
        final updatedBtn = btn.copyWith(
          relationship: FollowRelationship.favorite,
        );
        expect(updatedBtn.relationship, equals(FollowRelationship.favorite));
      },
    );
  });

  group('SavesModel & PostAnalytics Unit Tests', () {
    test(
      'SavedPost normalizes legacy text postType and resolves thumbnail keys',
      () {
        final saved = SavedPost.fromJson({
          'save_id': 's-1',
          'post_id': 'p-9',
          'user_id': 'u-author',
          'post_username': 'author1',
          'post_type': 'text',
          'comments_count': 5.0,
          'media': jsonEncode([
            {
              'url': 'https://cdn.example.com/video.mp4',
              'thumbnail': 'https://cdn.example.com/thumb.jpg',
            },
          ]),
        });

        expect(saved.thumbnailUrl, equals('https://cdn.example.com/thumb.jpg'));
        expect(saved.commentsCount, equals(5));
        expect(saved.toPostModel().postType, equals(PostType.article));

        final col = SaveCollection.fromJson({
          'collection_name': 'Study Notes',
          'post_count': 3.0,
          'latest_post_thumbnail': jsonEncode({
            'thumbnail': 'https://cdn.example.com/c_thumb.jpg',
          }),
        });
        expect(col.postCount, equals(3));
        expect(col.thumbnailUrl, equals('https://cdn.example.com/c_thumb.jpg'));
      },
    );

    test(
      'PostAnalytics avoids double-counting total/count and guards zero repeat rate',
      () {
        final analytics = PostAnalytics.fromJson({
          'post_id': 'p-1',
          'total_views': 0,
          'unique_views': 0,
          'reactions_count': {'total': 10, 'like': 6, 'love': 4},
          'comments_count': {'count': 5},
          'shares_count': 2,
        });

        expect(analytics.reactionsTotal, equals(10));
        expect(analytics.commentsCount, equals(5));
        expect(analytics.sharesCount, equals(2));
        expect(analytics.formattedRepeatRate, equals('0%'));

        final withViews = PostAnalytics.fromJson({
          'post_id': 'p-2',
          'total_views': 100,
          'unique_views': 75,
        });
        expect(withViews.formattedRepeatRate, equals('25%'));
      },
    );

    test(
      'AppLinks and ReactionState produce expected links and state transitions',
      () {
        expect(AppLinks.postUrl('p-1'), contains('/post/p-1'));
        expect(AppLinks.postDeepLink('p-1'), contains('post/p-1'));
        expect(AppLinks.storyUrl('st-1'), contains('/story/st-1'));
        expect(AppLinks.storyDeepLink('st-1'), contains('story/st-1'));
        expect(AppLinks.profileUrl('u-1'), contains('/profile/u-1'));
        expect(
          AppLinks.postShareMessage(postId: 'p-1', authorName: 'Alice'),
          contains('/post/p-1'),
        );

        final state = ReactionState(
          targetId: 'p-1',
          targetType: ReactionTargetType.post,
          totalCount: 1,
          counts: const {'like': 1},
          currentReaction: ReactionType.like,
        );
        final removed = state.copyWith(
          clearReaction: true,
          totalCount: 0,
          counts: const {},
        );
        expect(removed.hasReacted, isFalse);
        expect(removed.currentReaction, isNull);

        final story = ActionStoryItem(
          id: 'st-1',
          userId: 'u-1',
          type: StoryType.taskMilestone,
          mediaUrl: 'story.jpg',
          createdAt: DateTime.now().toUtc(),
        );
        expect(story.isExpired, isFalse);
      },
    );
  });
}
