import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/features/social/create_post/screens/create_post_screen.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/reels/widgets/reels_feed.dart';
import 'package:time_chart/features/social/feed/widgets/feed_header.dart';

class ReelsScreen extends StatefulWidget {
  final String? currentUserId;

  const ReelsScreen({super.key, this.currentUserId});

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen>
    with AutomaticKeepAliveClientMixin {
  bool _isAppBarVisible = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadReels();
    });
  }

  Future<void> _loadReels() async {
    final provider = context.read<PostProvider>();
    // Trigger feed load so we have posts to filter
    if (provider.feedPosts.isEmpty) {
      await provider.loadHomeFeed();
    }
  }

  /// Returns all media posts (posts containing images and/or videos, excluding stories).
  List<FeedPost> _filterReelPosts(List<FeedPost> feedPosts) {
    return feedPosts
        .where(
          (f) =>
              f.post.postType != PostType.story &&
              !f.post.isStory &&
              (f.post.hasMedia ||
                  f.post.postType == PostType.video ||
                  f.post.postType == PostType.image ||
                  f.post.postType == PostType.reel),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: colorScheme.surface,
      ),
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Stack(
          children: [
            // ── Full-Screen Reels Feed with scroll detection ──
            Positioned.fill(
              child: NotificationListener<UserScrollNotification>(
                onNotification: (notification) {
                  if (notification.direction == ScrollDirection.reverse) {
                    if (_isAppBarVisible) {
                      setState(() => _isAppBarVisible = false);
                    }
                  } else if (notification.direction ==
                      ScrollDirection.forward) {
                    if (!_isAppBarVisible) {
                      setState(() => _isAppBarVisible = true);
                    }
                  }
                  return false;
                },
                child: Consumer<PostProvider>(
                  builder: (context, postProvider, _) {
                    if (postProvider.isLoadingFeed &&
                        postProvider.feedPosts.isEmpty) {
                      return Center(
                        child: FuturisticLoadingIndicator(
                          color: colorScheme.primary,
                        ),
                      );
                    }

                    final reels = _filterReelPosts(postProvider.feedPosts);

                    if (reels.isEmpty && !postProvider.isLoadingFeed) {
                      return _buildEmptyState(context);
                    }

                    return ReelsFeed(
                      currentUserId: widget.currentUserId ?? '',
                      initialReels: reels,
                    );
                  },
                ),
              ),
            ),

            // ── Floating Animated Auto-Hiding App Bar (with exact original theme color) ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                offset: _isAppBarVisible ? Offset.zero : const Offset(0, -1.2),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _isAppBarVisible ? 1.0 : 0.0,
                  child: Material(
                    color: theme.colorScheme.surfaceContainerHighest,
                    elevation: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: FeedHeader(
                          currentUserId: widget.currentUserId ?? '',
                          onSearchTap: () =>
                              context.pushNamed('profileSearchPage'),
                          onReelsTap: () {
                            if (Navigator.canPop(context)) {
                              Navigator.pop(context);
                            }
                          },
                          isReelsScreen: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.play_circle_outline,
            size: 80,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.38),
          ),
          const SizedBox(height: 20),
          Text(
            'No Reels Yet',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create your first reel or\nfollow people to see their reels here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.6),
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () => _openCreateReel(context),
            icon: const Icon(Icons.add),
            label: const Text('Create Reel'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  void _openCreateReel(BuildContext context) {
    // Navigate to CreatePostScreen with reel mode pre-selected
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CreatePostScreen(
          currentUserId: widget.currentUserId ?? '',
          initialFormatMode: SocialFormatMode.reel,
        ),
      ),
    );
  }
}
