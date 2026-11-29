import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/providers/post_ui_provider.dart';
import 'package:time_chart/features/social/post/widgets/post_card.dart';
import 'package:time_chart/features/social/feed/widgets/feed_skeleton.dart';
import 'package:time_chart/features/social/reels/screens/reels_screen.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';

import '../controllers/feed_controller.dart';
import '../widgets/feed_header.dart';
import '../widgets/feed_filter_chips.dart';
import '../widgets/feed_empty_state.dart';
import '../widgets/feed_error_state.dart';

import '../widgets/feed_bottom_loader.dart';
import '../widgets/feed_refresh_indicator.dart';
import '../../stories/widgets/stories_tray.dart';

enum FeedType { home, trending, media, articles, tasks }

class FeedScreen extends StatefulWidget {
  final String currentUserId;
  final FeedType initialFeedType;

  const FeedScreen({
    super.key,
    required this.currentUserId,
    this.initialFeedType = FeedType.home,
  });

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late TabController _tabController;
  late FeedController _feedController;
  final ScrollController _scrollController = ScrollController();
  final Map<String, bool> _postViewRecorded = {};
  bool _isRefreshing = false;
  bool _showScrollToTop = false;

  final List<_FeedTab> _tabs = const [
    _FeedTab(label: 'For You', type: FeedType.home, icon: Icons.explore),
    _FeedTab(
      label: 'Trending',
      type: FeedType.trending,
      icon: Icons.trending_up,
    ),
    _FeedTab(label: 'Media', type: FeedType.media, icon: Icons.video_library),
    _FeedTab(label: 'Articles', type: FeedType.articles, icon: Icons.article),
    _FeedTab(label: 'Tasks', type: FeedType.tasks, icon: Icons.task_alt),
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: _tabs.indexWhere(
        (tab) => tab.type == widget.initialFeedType,
      ),
    );
    _tabController.addListener(_onTabChanged);
    _scrollController.addListener(_onScroll);
    _feedController = FeedController(
      postProvider: context.read<PostProvider>(),
      currentUserId: widget.currentUserId,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialFeed();
    });
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _feedController.dispose();

    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    HapticFeedback.selectionClick();
    _feedController.changeFeedType(_tabs[_tabController.index].type);
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      // Check if should show scroll to top button
      final showButton = _scrollController.position.pixels > 800;
      if (showButton != _showScrollToTop) {
        setState(() => _showScrollToTop = showButton);
      }

      // Load more when near bottom
      if (_scrollController.position.extentAfter < 500) {
        _feedController.loadMorePosts();
      }
    }
  }

  Future<void> _loadInitialFeed() async {
    await _feedController.loadInitialPosts();
  }

  Future<void> _refreshFeed() async {
    setState(() => _isRefreshing = true);
    HapticFeedback.mediumImpact();
    await _feedController.refreshFeed();
    if (mounted) setState(() => _isRefreshing = false);
  }

  void _scrollToTop() {
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final postProvider = Provider.of<PostProvider>(context);
    final uiProvider = Provider.of<PostUIProvider>(context);

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: FeedRefreshIndicator(
          onRefresh: _refreshFeed,
          isRefreshing: _isRefreshing,
          child: CustomScrollView(
            controller: _scrollController,
            slivers: [
              // App Bar with stories
              SliverAppBar(
                floating: true,
                snap: true,
                elevation: 0,
                surfaceTintColor: Colors.transparent,
                title: FeedHeader(
                  currentUserId: widget.currentUserId,
                  onSearchTap: () => _navigateToSearch(),
                  onReelsTap: () => _navigateToReels(),
                ),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(56),
                  child: Column(
                    children: [
                      // Filter chips
                      FeedFilterChips(
                        currentUserId: widget.currentUserId,
                        selectedType: _tabs[_tabController.index].type,
                        onTypeSelected: (type) {
                          final index = _tabs.indexWhere(
                            (tab) => tab.type == type,
                          );
                          if (index != -1) {
                            _tabController.animateTo(index);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Proof-of-Action Stories Tray (24h life & task milestones)
              SliverToBoxAdapter(
                child: StoriesTray(currentUserId: widget.currentUserId),
              ),

              // Feed content — reels/vlogs are excluded here (they live on ReelsScreen)
              _buildFeedContent(postProvider, uiProvider),

              // Bottom loader (only for paginated feed tabs, not static trending)
              if (_tabs[_tabController.index].type != FeedType.trending &&
                  postProvider.hasMoreFeed)
                SliverToBoxAdapter(
                  child: FeedBottomLoader(
                    isLoading: postProvider.isLoadingFeed,
                  ),
                ),
            ],
          ),
        ),
        floatingActionButton: _showScrollToTop
            ? FloatingActionButton.small(
                onPressed: _scrollToTop,
                backgroundColor: theme.colorScheme.primary,
                heroTag: 'feed_scroll_to_top_fab',
                child: const Icon(Icons.arrow_upward),
              )
            : null,
      ),
    );
  }

  Widget _buildFeedContent(
    PostProvider postProvider,
    PostUIProvider uiProvider,
  ) {
    final currentFeedType = _tabs[_tabController.index].type;

    final List<FeedPost> rawPosts;
    if (currentFeedType == FeedType.trending) {
      rawPosts = postProvider.explorePosts
          .map(
            (ep) => FeedPost(
              post: ep.post,
              username: ep.post.username,
              displayName: ep.post.displayName,
              profileUrl: ep.post.profileUrl,
            ),
          )
          .toList();
    } else {
      rawPosts = postProvider.feedPosts;
    }

    final allPosts = rawPosts
        .where((f) => f.post.postType != PostType.story && !f.post.isStory)
        .toList();

    final posts = allPosts.where((f) {
      final postType = f.post.postType;
      switch (currentFeedType) {
        case FeedType.media:
          return postType == PostType.image ||
              postType == PostType.video ||
              postType == PostType.reel ||
              postType == PostType.audio ||
              f.post.hasMedia;
        case FeedType.articles:
          return postType == PostType.article || f.post.articleData != null;
        case FeedType.tasks:
          return postType == PostType.day_task ||
              postType == PostType.weekly_task ||
              postType == PostType.long_goal ||
              postType == PostType.bucket_model ||
              postType == PostType.diary_entry;
        default:
          return true;
      }
    }).toList();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.08);

    if (postProvider.isLoadingFeed && posts.isEmpty) {
      return SliverList.separated(
        itemCount: 5,
        itemBuilder: (context, index) => const FeedSkeleton(),
        separatorBuilder: (context, index) =>
            Divider(height: 1, thickness: 1, color: dividerColor),
      );
    }

    if (postProvider.error != null && posts.isEmpty) {
      return SliverToBoxAdapter(
        child: FeedErrorState(
          error: postProvider.error!,
          onRetry: _refreshFeed,
        ),
      );
    }

    if (posts.isEmpty) {
      return SliverToBoxAdapter(
        child: FeedEmptyState(
          currentUserId: widget.currentUserId,
          feedType: _tabs[_tabController.index].type,
        ),
      );
    }

    return SliverList.separated(
      itemCount: posts.length,
      itemBuilder: (context, index) {
        return _buildPostCard(posts[index], index);
      },
      separatorBuilder: (context, index) =>
          Divider(height: 1, thickness: 1, color: dividerColor),
    );
  }

  Widget _buildPostCard(FeedPost post, int index) {
    // Record view when post becomes visible
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_postViewRecorded.containsKey(post.post.id)) {
        _postViewRecorded[post.post.id] = true;
        context.read<PostViewProvider>().recordViewWithDebounce(
          postId: post.post.id,
          source: ViewSource.feed,
        );
      }
    });

    return PostCard(
      post: post,
      currentUserId: widget.currentUserId,
      onTap: () {
        context.pushNamed(
          'userPostFeed',
          extra: {
            'userId': post.post.userId,
            'initialPostId': post.post.id,
            'preloadedPosts': [post.post],
          },
        );
      },
    );
  }

  void _navigateToSearch() {
    context.pushNamed('profileSearchPage');
  }

  void _navigateToReels() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReelsScreen(currentUserId: widget.currentUserId),
      ),
    );
  }
}

class _FeedTab {
  final String label;
  final FeedType type;
  final IconData icon;

  const _FeedTab({required this.label, required this.type, required this.icon});
}
