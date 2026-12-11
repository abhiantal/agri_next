// ============================================================
// FILE: test/social_module_test.dart
// PURPOSE: Full Test Suite for Social & Posts Module
// INCLUDES: Unit Tests, Model Serialization, Reaction Engine,
//           Threaded Comments, and UI Widget Tests.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 1. POST MODEL SERIALIZATION TESTS
  // ============================================================
  group('PostModel Tests', () {
    test('PostModel serialization round-trip', () {
      final now = DateTime.now();
      final post = PostModel(
        id: 'post_test_101',
        userId: 'user_social_01',
        username: 'alice_w',
        displayName: 'Alice Walker',
        postType: PostType.article,
        caption: 'Excited to announce the new feature launch! 🚀',
        media: const PostMediaList(items: []),
        likesCount: 14,
        commentsCount: 3,
        viewsCount: 120,
        repostsCount: 2,
        savesCount: 5,
        sharesCount: 1,
        hasReacted: true,
        userReaction: 'celebrate',
        hasSaved: false,
        hasReposted: false,
        allowReposts: true,
        publishedAt: now,
        visibility: PostVisibility.public,
      );

      final json = post.toJson();
      expect(json['id'], equals('post_test_101'));
      expect(json['user_id'], equals('user_social_01'));
      expect(json['post_type'], equals('article'));
      expect(
        json['caption'],
        equals('Excited to announce the new feature launch! 🚀'),
      );
      expect(json['visibility'], equals('public'));

      final restored = PostModel.fromJson(json);
      expect(restored.id, equals(post.id));
      expect(restored.userId, equals(post.userId));
      expect(restored.postType, equals(PostType.article));
      expect(restored.caption, equals(post.caption));
    });

    test('PostModel copyWith handles updates safely', () {
      final now = DateTime.now();
      final post = PostModel(
        id: 'p1',
        userId: 'u1',
        postType: PostType.article,
        caption: 'Initial',
        media: const PostMediaList(items: []),
        likesCount: 0,
        commentsCount: 0,
        viewsCount: 0,
        repostsCount: 0,
        savesCount: 0,
        sharesCount: 0,
        hasReacted: false,
        hasSaved: false,
        hasReposted: false,
        allowReposts: true,
        publishedAt: now,
      );

      final updated = post.copyWith(
        caption: 'Edited Caption',
        likesCount: 1,
        hasReacted: true,
      );

      expect(updated.id, equals('p1'));
      expect(updated.caption, equals('Edited Caption'));
      expect(updated.likesCount, equals(1));
      expect(updated.hasReacted, isTrue);
    });
  });

  // ============================================================
  // 2. REACTION SYSTEM TESTS
  // ============================================================
  group('ReactionsModel Tests', () {
    test('ReactionType enum mapping and emoji verification', () {
      expect(ReactionType.fromString('like'), equals(ReactionType.like));
      expect(ReactionType.fromString('love'), equals(ReactionType.love));
      expect(
        ReactionType.fromString('celebrate'),
        equals(ReactionType.celebrate),
      );
      expect(ReactionType.fromString('invalid'), equals(ReactionType.like));

      expect(ReactionType.like.emoji, equals('👍'));
      expect(ReactionType.love.emoji, equals('❤️'));
      expect(ReactionType.celebrate.emoji, equals('🎉'));

      expect(ReactionType.like.isPositive, isTrue);
      expect(ReactionType.angry.isPositive, isFalse);
    });

    test('ReactionModel serialization round-trip', () {
      final now = DateTime.now();
      final reaction = ReactionModel(
        id: 'rx_01',
        userId: 'user_01',
        targetType: ReactionTargetType.post,
        targetId: 'post_101',
        reactionType: ReactionType.celebrate,
        createdAt: now,
        updatedAt: now,
      );

      final json = reaction.toJson();
      expect(json['id'], equals('rx_01'));
      expect(json['target_type'], equals('post'));
      expect(json['reaction_type'], equals('celebrate'));

      final restored = ReactionModel.fromJson(json);
      expect(restored.id, equals(reaction.id));
      expect(restored.reactionType, equals(ReactionType.celebrate));
      expect(restored.isOnPost, isTrue);
      expect(restored.isOnComment, isFalse);
    });
  });

  // ============================================================
  // 3. THREADED COMMENTS TESTS
  // ============================================================
  group('CommentsModel Tests', () {
    test('CommentModel serialization and thread depth', () {
      final now = DateTime.now();
      final comment = CommentModel(
        id: 'comment_top_1',
        postId: 'post_101',
        userId: 'user_commenter',
        content: 'Great insight, totally agree!',
        threadDepth: 0,
        threadPath: 'comment_top_1',
        createdAt: now,
        updatedAt: now,
      );

      final map = comment.toJson();
      expect(map['id'], equals('comment_top_1'));
      expect(map['post_id'], equals('post_101'));
      expect(map['thread_depth'], equals(0));

      final restored = CommentModel.fromJson(map);
      expect(restored.id, equals(comment.id));
      expect(restored.content, equals(comment.content));
      expect(restored.threadDepth, equals(0));
    });
  });

  // ============================================================
  // 4. UI WIDGET TESTS (ReactionPicker)
  // ============================================================
  group('ReactionPicker Widget Tests', () {
    testWidgets('renders reaction picker and handles selection', (
      tester,
    ) async {
      ReactionType? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ReactionPicker(
                anchorOffset: const Offset(100, 100),
                anchorSize: const Size(40, 40),
                onReactionSelected: (reaction) {
                  selected = reaction;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the celebrate reaction emoji
      final celebrateFinder = find.text('🎉');
      expect(celebrateFinder, findsOneWidget);

      await tester.tap(celebrateFinder);
      await tester.pumpAndSettle();

      expect(selected, equals(ReactionType.celebrate));
    });
  });
}
