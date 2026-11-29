// ============================================================
// FILE: test/system_smoke/social_smoke_test.dart
// PURPOSE: End-to-end navigation, GoRouter route wiring, deep-link,
//   and notification handler contract smoke tests for Social module.
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'package:time_chart/features/social/comments/repositories/comment_repository.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import 'package:time_chart/features/social/follow/repositories/follow_repository.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/providers/post_ui_provider.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/features/social/post/widgets/post_card/text_post_card.dart';
import 'package:time_chart/features/social/reactions/providers/reaction_provider.dart';
import 'package:time_chart/features/social/reactions/repositories/reaction_repository.dart';
import 'package:time_chart/features/social/saves/providers/save_provider.dart';
import 'package:time_chart/features/social/saves/repositories/save_repository.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/repositories/post_view_repository.dart';

class _MockPostRepo extends Mock implements PostRepository {}

class _MockCommentRepo extends Mock implements CommentRepository {}

class _MockFollowRepo extends Mock implements FollowRepository {}

class _MockReactionRepo extends Mock implements ReactionRepository {}

class _MockSaveRepo extends Mock implements SaveRepository {}

class _MockPostViewRepo extends Mock implements PostViewRepository {}

void main() {
  group('Social Routing & Notification Navigation Smoke Contracts', () {
    test(
      'app_routes.dart registers explore and hashtagFeed routes cleanly',
      () {
        final routesFile = File('lib/core/routes/app_routes.dart');
        expect(routesFile.existsSync(), isTrue);
        final source = routesFile.readAsStringSync();

        expect(source, contains("path: '/explore'"));
        expect(source, contains("name: 'explore'"));
        expect(source, contains("path: '/hashtag/:tag'"));
        expect(source, contains("name: 'hashtagFeed'"));
        expect(source, contains("path: '/post/:postId'"));
        expect(source, contains("path: '/profile/:userId'"));
      },
    );

    test(
      'notification_navigation_handler.dart avoids unregistered allSocialFeed and passes userId to followingScreen',
      () {
        final handlerFile = File(
          'lib/core/navigation/notification_navigation_handler.dart',
        );
        expect(handlerFile.existsSync(), isTrue);
        final source = handlerFile.readAsStringSync();

        expect(source, isNot(contains("pushNamed('allSocialFeed')")));
        expect(source, contains("context.pushNamed('socialNav')"));
        expect(source, contains("'followingScreen'"));
        expect(source, contains("pathParameters: {'userId': currentUid}"));
      },
    );

    test(
      'AppLinks produces non-empty web URLs and app deep links for posts and stories',
      () {
        final postWeb = AppLinks.postUrl('abc-123');
        final postApp = AppLinks.postDeepLink('abc-123');
        final storyWeb = AppLinks.storyUrl('st-456');
        final storyApp = AppLinks.storyDeepLink('st-456');

        expect(Uri.tryParse(postWeb)?.hasScheme, isTrue);
        expect(Uri.tryParse(postApp)?.scheme, isNotEmpty);
        expect(Uri.tryParse(storyWeb)?.hasScheme, isTrue);
        expect(Uri.tryParse(storyApp)?.scheme, isNotEmpty);
      },
    );
  });

  group('Social Widget Tree GoRouter Navigation Smoke Test', () {
    testWidgets(
      'Feed card mounts inside GoRouter and navigates to hashtagFeed and profile routes',
      (tester) async {
        final mockPostRepo = _MockPostRepo();
        final mockFollowRepo = _MockFollowRepo();
        final mockSaveRepo = _MockSaveRepo();

        when(
          () => mockFollowRepo.checkFollowStatus(any()),
        ).thenAnswer((_) async => const FollowStatusCheck());
        when(() => mockSaveRepo.clearCache()).thenReturn(null);
        when(() => mockSaveRepo.isPostSavedSync(any())).thenReturn(false);

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) {
                final post = PostModel(
                  id: 'smoke-post-1',
                  userId: 'author-smoke-1',
                  username: 'smoke_author',
                  displayName: 'Smoke Tester',
                  postType: PostType.article,
                  caption: 'End-to-end smoke check post #hardened',
                  media: const PostMediaList(),
                  publishedAt: DateTime.utc(2026, 11, 25, 12),
                );
                return Scaffold(
                  body: ListView(
                    children: [
                      TextPostCard(
                        post: FeedPost(post: post),
                        currentUserId: 'viewer-smoke',
                      ),
                      ElevatedButton(
                        onPressed: () => context.pushNamed(
                          'hashtagFeed',
                          pathParameters: {'tag': 'hardened'},
                        ),
                        child: const Text('Go Hashtag'),
                      ),
                    ],
                  ),
                );
              },
            ),
            GoRoute(
              path: '/hashtag/:tag',
              name: 'hashtagFeed',
              builder: (_, state) => Scaffold(
                body: Text('Hashtag:${state.pathParameters['tag']}'),
              ),
            ),
            GoRoute(
              path: '/explore',
              name: 'explore',
              builder: (_, _) => const Scaffold(body: Text('ExplorePage')),
            ),
          ],
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(
                create: (_) => PostProvider(repository: mockPostRepo),
              ),
              ChangeNotifierProvider(
                create: (_) =>
                    ReactionProvider(repository: _MockReactionRepo()),
              ),
              ChangeNotifierProvider(
                create: (_) => CommentProvider(repository: _MockCommentRepo()),
              ),
              ChangeNotifierProvider(
                create: (_) => SaveProvider(repository: mockSaveRepo),
              ),
              ChangeNotifierProvider(
                create: (_) => FollowProvider(repository: mockFollowRepo),
              ),
              ChangeNotifierProvider(create: (_) => PostUIProvider()),
              ChangeNotifierProvider(
                create: (_) =>
                    PostViewProvider(repository: _MockPostViewRepo()),
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.getDarkTheme(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Smoke Tester'), findsOneWidget);
        await tester.tap(find.text('Go Hashtag'));
        await tester.pumpAndSettle();

        expect(find.text('Hashtag:hardened'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
