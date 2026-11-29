// ============================================================
// FILE: test/widget/social_widget_responsive_theme_test.dart
// PURPOSE: Responsive viewport (320px/375px/768px), text scale
//   (1.0x/1.3x/1.6x), Light/Dark theme, Reduced Motion, and interactive
//   poll/reaction/follow widget tests for the Social module.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'package:time_chart/features/social/comments/repositories/comment_repository.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import 'package:time_chart/features/social/follow/repositories/follow_repository.dart';
import 'package:time_chart/features/social/follow/widgets/follow_button.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/providers/post_ui_provider.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/features/social/post/widgets/post_card/advertisement_post_card.dart';
import 'package:time_chart/features/social/post/widgets/post_card/composite_post_card.dart';
import 'package:time_chart/features/social/post/widgets/post_card/poll_post_card.dart';
import 'package:time_chart/features/social/post/widgets/post_card/task_goal_post_card.dart';
import 'package:time_chart/features/social/post/widgets/post_card/text_post_card.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/reactions/providers/reaction_provider.dart';
import 'package:time_chart/features/social/reactions/repositories/reaction_repository.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_button.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_picker.dart';
import 'package:time_chart/features/social/saves/providers/save_provider.dart';
import 'package:time_chart/features/social/saves/repositories/save_repository.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/repositories/post_view_repository.dart';
import 'package:time_chart/features/social/views/widgets/analytics_chart.dart';

class _MockPostRepo extends Mock implements PostRepository {}

class _MockCommentRepo extends Mock implements CommentRepository {}

class _MockFollowRepo extends Mock implements FollowRepository {}

class _MockReactionRepo extends Mock implements ReactionRepository {}

class _MockSaveRepo extends Mock implements SaveRepository {}

class _MockPostViewRepo extends Mock implements PostViewRepository {}

void main() {
  late _MockPostRepo mockPostRepo;
  late _MockCommentRepo mockCommentRepo;
  late _MockFollowRepo mockFollowRepo;
  late _MockReactionRepo mockReactionRepo;
  late _MockSaveRepo mockSaveRepo;
  late _MockPostViewRepo mockViewRepo;

  final now = DateTime.utc(2026, 11, 25, 12, 0);

  setUp(() {
    mockPostRepo = _MockPostRepo();
    mockCommentRepo = _MockCommentRepo();
    mockFollowRepo = _MockFollowRepo();
    mockReactionRepo = _MockReactionRepo();
    mockSaveRepo = _MockSaveRepo();
    mockViewRepo = _MockPostViewRepo();

    when(
      () => mockFollowRepo.checkFollowStatus(any()),
    ).thenAnswer((_) async => const FollowStatusCheck());
    when(() => mockSaveRepo.clearCache()).thenReturn(null);
    when(() => mockSaveRepo.isPostSavedSync(any())).thenReturn(false);
    when(
      () => mockPostRepo.votePoll(
        postId: any(named: 'postId'),
        optionId: any(named: 'optionId'),
      ),
    ).thenAnswer((_) async => true);
    when(() => mockPostRepo.getPostById(any())).thenAnswer((_) async => null);
  });

  Widget wrapWidget({
    required Widget child,
    ThemeData? theme,
    double textScale = 1.0,
    bool disableAnimations = false,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => PostProvider(repository: mockPostRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => ReactionProvider(repository: mockReactionRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => CommentProvider(repository: mockCommentRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => SaveProvider(repository: mockSaveRepo),
        ),
        ChangeNotifierProvider(
          create: (_) => FollowProvider(repository: mockFollowRepo),
        ),
        ChangeNotifierProvider(create: (_) => PostUIProvider()),
        ChangeNotifierProvider(
          create: (_) => PostViewProvider(repository: mockViewRepo),
        ),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.getDarkTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      ),
    );
  }

  PostModel makePollPost() => PostModel(
    id: 'poll-widget-1',
    userId: 'creator-1',
    username: 'alex_dev',
    displayName: 'Alex VeryLongDisplayNameForResponsiveOverflowChecks',
    postType: PostType.poll,
    caption: 'What matters most in your daily routine?',
    media: const PostMediaList(),
    publishedAt: now,
    visibility: PostVisibility.public,
    pollData: PollData(
      question: 'What matters most in your daily routine?',
      options: [
        PollOption(id: 'o1', text: 'Morning deep focus sprints', votes: 12),
        PollOption(id: 'o2', text: 'Evening reflection journal', votes: 8),
      ],
      endsAt: DateTime.now().toUtc().add(const Duration(days: 1)),
    ),
  );

  group('Responsive Viewport, Theme & Text Scaling Matrix', () {
    const viewports = [Size(320, 568), Size(375, 812), Size(768, 1024)];
    const scales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in scales) {
        testWidgets(
          'Social cards & analytics render without overflow at ${size.width}x${size.height} @ ${scale}x',
          (tester) async {
            tester.view.devicePixelRatio = 1.0;
            tester.view.physicalSize = size;
            addTearDown(() {
              tester.view.resetPhysicalSize();
              tester.view.resetDevicePixelRatio();
            });

            final articlePost = PostModel(
              id: 'art-1',
              userId: 'creator-1',
              username: 'creator_handle',
              displayName: 'Creator Long Name Testing Overflow Behavior',
              postType: PostType.article,
              caption: 'Audit test post with #flutter and @creator_handle.',
              media: const PostMediaList(),
              publishedAt: now,
              likesCount: 25,
              commentsCount: 4,
              viewsCount: 150,
            );

            final adPost = PostModel(
              id: 'ad-w-1',
              userId: 'creator-1',
              username: 'sponsor',
              displayName: 'Sponsor Brand',
              postType: PostType.advertisement,
              caption: 'Boost productivity cleanly.',
              media: const PostMediaList(),
              publishedAt: now,
              adData: AdData(
                id: 'ad-1',
                title: 'Boost productivity',
                advertiserName:
                    'Nova Pro ExtremelyLongPartnerNameThatEllipsizes',
                ctaText: 'Start Free 14 Day Pro Trial Now',
                ctaUrl: 'https://example.com/pro',
                expiresAt: DateTime.now().toUtc().add(const Duration(days: 5)),
              ),
            );

            final taskPost = PostModel(
              id: 'task-w-1',
              userId: 'creator-1',
              username: 'achiever',
              displayName: 'Achiever',
              postType: PostType.weekly_task,
              caption: 'Finish full stack security audit',
              media: const PostMediaList(),
              publishedAt: now,
            );

            final compositePost = PostModel(
              id: 'comp-w-1',
              userId: 'creator-1',
              username: 'hybrid',
              displayName: 'Hybrid Creator',
              postType: PostType.poll,
              caption: 'Combined showcase card',
              media: const PostMediaList(),
              publishedAt: now,
              articleData: ArticleData(
                content: 'Editorial notes on architecture.',
              ),
              pollData: makePollPost().pollData,
              adData: adPost.adData,
            );

            await tester.pumpWidget(
              wrapWidget(
                theme: scale > 1.0
                    ? AppTheme.getLightTheme()
                    : AppTheme.getDarkTheme(),
                textScale: scale,
                disableAnimations: true,
                child: Column(
                  children: [
                    TextPostCard(
                      post: FeedPost(post: articlePost),
                      currentUserId: 'viewer-1',
                    ),
                    PollPostCard(
                      post: FeedPost(post: makePollPost()),
                      currentUserId: 'viewer-1',
                    ),
                    AdvertisementPostCard(
                      post: FeedPost(post: adPost),
                      currentUserId: 'viewer-1',
                    ),
                    TaskGoalPostCard(
                      post: FeedPost(post: taskPost),
                      currentUserId: 'viewer-1',
                    ),
                    CompositePostCard(
                      post: FeedPost(post: compositePost),
                      currentUserId: 'viewer-1',
                    ),
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Row(
                        children: [
                          FollowButton(targetUserId: 'creator-1'),
                          SizedBox(width: 8),
                          ReactionButton(
                            targetType: ReactionTargetType.post,
                            targetId: 'art-1',
                            initialCount: 25,
                          ),
                        ],
                      ),
                    ),
                    const AnalyticsMetricCard(
                      label: 'Total Views',
                      value: '1.2K',
                      subtitle: 'Last 30 days',
                      icon: Icons.visibility_rounded,
                      color: Color(0xFF00F0FF),
                      trend: 14.5,
                    ),
                    NovaAiInsightCard(
                      insight: NovaAiPostInsight(
                        hookRetentionScore: 84,
                        viralityDiagnosis:
                            'Strong retention through the 3s hook window.',
                        keyStrength:
                            'Clear headline and engaging visual pacing.',
                        dropOffPointDescription:
                            'Minor taper after 75% watch time.',
                        actionableRecommendations: const [
                          'Pin a prompt in comments',
                        ],
                        suggestedNextAction: 'Share a follow-up sprint update',
                        analyzedAt: now,
                      ),
                    ),
                  ],
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('Interactive Social Widgets & Reduced Motion', () {
    testWidgets('PollPostCard tap triggers PostRepository.votePoll cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWidget(
          disableAnimations: true,
          child: PollPostCard(
            post: FeedPost(post: makePollPost()),
            currentUserId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final optionFinder = find.text('Morning deep focus sprints');
      expect(optionFinder, findsOneWidget);
      await tester.tap(optionFinder);
      await tester.pump();

      verify(
        () => mockPostRepo.votePoll(postId: 'poll-widget-1', optionId: 'o1'),
      ).called(1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ReactionPicker stays within viewport bounds on edge anchors', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      ReactionType? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getDarkTheme(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Scaffold(
                body: ReactionPicker(
                  anchorOffset: const Offset(305, 5),
                  anchorSize: const Size(32, 32),
                  onReactionSelected: (r) => picked = r,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('🎉'));
      await tester.pumpAndSettle();

      expect(picked, equals(ReactionType.celebrate));
      expect(tester.takeException(), isNull);
    });
  });
}
