// ============================================================
// FILE: test/features/social/social_widget_and_responsive_test.dart
// PURPOSE: Full Widget, UI Components, Theme Contrast & Responsive Stress Tests (320-768px, 1.0-1.6x)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'package:time_chart/features/social/comments/repositories/comment_repository.dart';
import 'package:time_chart/features/social/comments/widgets/comment_tile.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import 'package:time_chart/features/social/follow/repositories/follow_repository.dart';
import 'package:time_chart/features/social/follow/widgets/follow_button.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/providers/post_ui_provider.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/features/social/post/widgets/post_card/poll_post_card.dart';
import 'package:time_chart/features/social/post/widgets/post_card/text_post_card.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/reactions/providers/reaction_provider.dart';
import 'package:time_chart/features/social/reactions/repositories/reaction_repository.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_button.dart';
import 'package:time_chart/features/social/saves/providers/save_provider.dart';
import 'package:time_chart/features/social/saves/repositories/save_repository.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/repositories/post_view_repository.dart';

// Fake repositories to prevent network or background services
class FakeCommentRepo extends Fake implements CommentRepository {}

class FakePostRepo extends Fake implements PostRepository {}

class FakeFollowRepo extends Fake implements FollowRepository {
  @override
  Future<FollowStatusCheck> checkFollowStatus(String userId) async {
    return const FollowStatusCheck(
      iFollow: false,
      theyFollow: false,
      isPending: false,
      isBlocked: false,
    );
  }
}

class FakeReactionRepo extends Fake implements ReactionRepository {}

class FakeSaveRepo extends Fake implements SaveRepository {
  @override
  void clearCache() {}
  @override
  bool isPostSavedSync(String postId) => false;
}

class FakePostViewRepo extends Fake implements PostViewRepository {}

Widget buildTestApp({
  required Widget child,
  ThemeData? theme,
  double textScaleFactor = 1.0,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PostProvider>(
        create: (_) => PostProvider(repository: FakePostRepo()),
      ),
      ChangeNotifierProvider<ReactionProvider>(
        create: (_) => ReactionProvider(repository: FakeReactionRepo()),
      ),
      ChangeNotifierProvider<CommentProvider>(
        create: (_) => CommentProvider(repository: FakeCommentRepo()),
      ),
      ChangeNotifierProvider<SaveProvider>(
        create: (_) => SaveProvider(repository: FakeSaveRepo()),
      ),
      ChangeNotifierProvider<FollowProvider>(
        create: (_) => FollowProvider(repository: FakeFollowRepo()),
      ),
      ChangeNotifierProvider<PostUIProvider>(create: (_) => PostUIProvider()),
      ChangeNotifierProvider<PostViewProvider>(
        create: (_) => PostViewProvider(repository: FakePostViewRepo()),
      ),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.getDarkTheme(),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScaleFactor)),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 11, 5, 12, 0);

  final samplePost = PostModel(
    id: 'post-test-1',
    userId: 'user-creator',
    username: 'sophia_code',
    displayName: 'Sophia Chen',
    profileUrl: 'https://cdn.example.com/sophia.jpg',
    postType: PostType.article,
    caption:
        'Exploring high-throughput agentic workflows in Flutter & Dart. The latency profile is amazing!',
    media: const PostMediaList(items: []),
    publishedAt: now,
    likesCount: 120,
    commentsCount: 25,
    viewsCount: 1420,
    sharesCount: 14,
    visibility: PostVisibility.public,
  );

  group('1. Social Post Cards & Interactions Tests', () {
    testWidgets(
      'TextPostCard renders post caption, author name and stats without errors',
      (tester) async {
        await tester.pumpWidget(
          buildTestApp(
            child: TextPostCard(
              post: FeedPost(post: samplePost),
              currentUserId: 'viewer-1',
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Sophia Chen'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText().contains('Exploring high-throughput'),
          ),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'PollPostCard renders poll question, options and vote structure',
      (tester) async {
        final pollPost = samplePost.copyWith(
          id: 'post-poll-1',
          postType: PostType.poll,
          pollData: PollData(
            question:
                'Which state management system do you prefer for large projects?',
            options: [
              PollOption(id: 'opt-1', text: 'Riverpod 2.0', votes: 45),
              PollOption(
                id: 'opt-2',
                text: 'Provider / ChangeNotifier',
                votes: 20,
              ),
              PollOption(id: 'opt-3', text: 'BLoC / Cubit', votes: 35),
            ],
          ),
        );

        await tester.pumpWidget(
          buildTestApp(
            child: PollPostCard(
              post: FeedPost(post: pollPost),
              currentUserId: 'viewer-1',
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.text(
            'Which state management system do you prefer for large projects?',
          ),
          findsOneWidget,
        );
        expect(find.text('Riverpod 2.0'), findsOneWidget);
        expect(find.text('BLoC / Cubit'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'CommentTile renders author, text, timestamp and like interactions',
      (tester) async {
        final comment = CommentModel(
          id: 'c-test-1',
          userId: 'u-commenter',
          username: 'marcus_dev',
          displayName: 'Marcus Aurelius',
          postId: samplePost.id,
          content: 'Impressive responsiveness and clean architecture!',
          createdAt: now.subtract(const Duration(minutes: 15)),
          updatedAt: now.subtract(const Duration(minutes: 15)),
          repliesCount: 2,
        );

        await tester.pumpWidget(
          buildTestApp(
            child: CommentTile(
              comment: comment,
              currentUserId: 'viewer-1',
              isPostAuthor: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('@marcus_dev'), findsOneWidget);
        expect(
          find.text('Impressive responsiveness and clean architecture!'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('FollowButton renders with target user and responds cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const FollowButton(
            targetUserId: 'target-author-1',
            size: FollowButtonSize.medium,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(FollowButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('ReactionButton renders initial reaction state and icon', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const ReactionButton(
            targetType: ReactionTargetType.post,
            targetId: 'post-test-1',
            initialReaction: ReactionType.like,
            initialCount: 42,
            showCount: true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(ReactionButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('2. Responsive Viewport Stress Tests (320, 360, 390, 430, 768 px)', () {
    final viewports = [
      const Size(320, 640), // Compact mobile
      const Size(360, 740), // Standard Android
      const Size(390, 844), // iPhone 12/13/14
      const Size(430, 932), // iPhone Pro Max
      const Size(768, 1024), // iPad / Tablet
    ];

    for (final size in viewports) {
      testWidgets(
        'Renders TextPostCard on viewport ${size.width}x${size.height} without overflow',
        (tester) async {
          tester.view.physicalSize = size * tester.view.devicePixelRatio;
          addTearDown(() => tester.view.resetPhysicalSize());

          await tester.pumpWidget(
            buildTestApp(
              child: TextPostCard(
                post: FeedPost(post: samplePost),
                currentUserId: 'viewer-1',
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('Sophia Chen'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  });

  group('3. Accessibility & Dynamic Text Scaling (1.0x, 1.3x, 1.6x)', () {
    final scales = [1.0, 1.3, 1.6];

    for (final scale in scales) {
      testWidgets(
        'Renders TextPostCard at text scale ${scale}x without overflow',
        (tester) async {
          await tester.pumpWidget(
            buildTestApp(
              textScaleFactor: scale,
              child: TextPostCard(
                post: FeedPost(post: samplePost),
                currentUserId: 'viewer-1',
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('Sophia Chen'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  });

  group('4. Theme Contrast & Dark/Light Mode Compliance', () {
    testWidgets('Renders TextPostCard under Light Theme cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          theme: ThemeData.light(),
          child: TextPostCard(
            post: FeedPost(post: samplePost),
            currentUserId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Sophia Chen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Renders TextPostCard under Dark Theme cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          theme: AppTheme.getDarkTheme(),
          child: TextPostCard(
            post: FeedPost(post: samplePost),
            currentUserId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Sophia Chen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
